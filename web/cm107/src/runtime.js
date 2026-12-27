import { parameter, PARAMETER_DATA_VERSION } from './parameters.js';
import { CHECKLISTS, checklistStep } from './checklists.js';

export const CHECKPOINT_SCHEMA = 'apollo-cm107-checkpoint';
export const CHECKPOINT_VERSION = 1;
export const RUNTIME_STEP = 1 / 60;
export const PHASE_ORDER = ['launch', 'coast', 'entry', 'drogue', 'mains', 'splash'];

const INITIAL_STATE = {
  phase: 'coast',
  phaseTime: 0,
  paused: false,
  playbackRate: 1,
  rcsRemaining: 0,
  rcsPulseCount: 0,
  view: 'exterior',
  checklist: { guide: 'return', index: 0, completed: [] },
};

const clone = (value) => structuredClone(value);
const RATES = [0.5, 1, 2, 4];
const VIEWS = ['exterior', 'xray', 'systems'];
const counter = n => Number.isSafeInteger(n) && n >= 0;
const inRange = (n, max) => Number.isFinite(n) && n >= 0 && n <= max;
const validGuide = guide => typeof guide === 'string' && Object.hasOwn(CHECKLISTS, guide);

function validTruth(s) {
  if (!counter(s?.tick) || !PHASE_ORDER.includes(s.phase) || !VIEWS.includes(s.view)
      || !inRange(s.phaseTime, parameter('presentation.phaseDuration'))
      || !inRange(s.rcsRemaining, parameter('rcs.pulseDuration')) || !counter(s.rcsPulseCount)
      || typeof s.paused !== 'boolean' || !RATES.includes(s.playbackRate)) return false;
  const list = s.checklist;
  if (!validGuide(list?.guide) || !Array.isArray(list.completed) || list.completed.length !== list.index) return false;
  const steps = CHECKLISTS[list.guide].steps;
  return list.index <= steps.length && list.completed.every((id, i) => id === steps[i].id);
}

function validCommand({ type, payload }) {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return false;
  switch (type) {
    case 'setPhase': return PHASE_ORDER.includes(payload.phase);
    case 'setPaused': return typeof payload.value === 'boolean';
    case 'rate': return RATES.includes(payload.value);
    case 'seek': return Number.isFinite(payload.time);
    case 'view': return VIEWS.includes(payload.view);
    case 'checklistGuide': return validGuide(payload.guide);
    case 'checklistAdvance':
      return Object.values(CHECKLISTS).some(guide => guide.steps.some(step => step.id === payload.step));
    case 'checklistNext':
    case 'restart':
    case 'rcs': return true;
    default: return false;
  }
}

export class ApolloRuntime {
  constructor({ phase, time } = {}) {
    this.state = clone(INITIAL_STATE);
    this.tick = 0;
    this.eventSeq = 0;
    this.accumulator = 0;
    this.events = [];
    // Establish URL defaults before the first tick and before any user commands.
    if (phase) this.apply('setPhase', { phase });
    if (time != null) this.apply('seek', { time });
    this.origin = this.captureTruth();
    this.replaying = null;
  }

  captureTruth() {
    return { ...clone(this.state), tick: this.tick };
  }

  assignTruth(truth) {
    // Keep the state object's identity stable: the renderer holds a reference,
    // but it can never advance or mutate simulation truth itself.
    const copy = clone(truth);
    for (const key of Object.keys(INITIAL_STATE)) this.state[key] = copy[key];
    this.tick = truth.tick;
    this.accumulator = 0;
  }

  apply(type, payload = {}) {
    const s = this.state;
    if (type === 'setPhase' && PHASE_ORDER.includes(payload.phase)) {
      s.phase = payload.phase;
      s.phaseTime = 0;
      s.rcsRemaining = 0;
    } else if (type === 'setPaused') {
      s.paused = Boolean(payload.value);
    } else if (type === 'rate' && RATES.includes(Number(payload.value))) {
      s.playbackRate = Number(payload.value);
    } else if (type === 'seek') {
      const value = Number(payload.time);
      s.phaseTime = Number.isFinite(value) ? Math.max(0, Math.min(parameter('presentation.phaseDuration'), value)) : 0;
      s.paused = true;
      s.rcsRemaining = 0;
    } else if (type === 'restart') {
      s.phaseTime = 0;
      s.rcsRemaining = 0;
    } else if (type === 'rcs') {
      if (s.phase !== 'coast' && s.phase !== 'entry') {
        s.phase = 'coast';
        s.phaseTime = 0;
      }
      s.rcsRemaining = parameter('rcs.pulseDuration');
      s.rcsPulseCount += 1;
    } else if (type === 'view' && VIEWS.includes(payload.view)) {
      s.view = payload.view;
    } else if (type === 'checklistGuide' && validGuide(payload.guide)) {
      s.checklist = { guide: payload.guide, index: 0, completed: [] };
    } else if (type === 'checklistNext') {
      const step = checklistStep(s);
      if (step?.kind === 'note') {
        s.checklist.completed.push(step.id);
        s.checklist.index += 1;
      }
    } else if (type === 'checklistAdvance') {
      const step = checklistStep(s);
      if (step && step.kind !== 'note' && step.id === payload.step) {
        s.checklist.completed.push(step.id);
        s.checklist.index += 1;
      }
    }
  }

  command(type, payload = {}, record = true) {
    if (this.replaying && record) return false;
    this.apply(type, payload);
    if (record) this.events.push({ tick: this.tick, seq: this.eventSeq++, type, payload: clone(payload) });
    return true;
  }

  integrate(dt) {
    const s = this.state;
    s.phaseTime += dt;
    s.rcsRemaining = Math.max(0, s.rcsRemaining - dt);
    const duration = parameter('presentation.phaseDuration');
    if (s.phaseTime >= duration) {
      const index = PHASE_ORDER.indexOf(s.phase);
      if (s.phase !== 'splash' && index < PHASE_ORDER.length - 1) {
        s.phase = PHASE_ORDER[index + 1];
        s.phaseTime = 0;
        s.rcsRemaining = 0;
      } else {
        s.phaseTime %= duration;
      }
    }
  }

  advance(realDt) {
    if (this.state.paused || !Number.isFinite(realDt) || realDt <= 0) return;
    this.accumulator += realDt * this.state.playbackRate;
    while (this.accumulator >= RUNTIME_STEP) {
      this.accumulator -= RUNTIME_STEP;
      this.tick += 1;
      // Commands are recorded between fixed steps. An event recorded at tick N
      // therefore affects the following step, except tick-0 events applied at
      // replay initialization.
      if (this.replaying) this.applyReplayEvents(this.tick - 1);
      this.integrate(RUNTIME_STEP);
      if (this.replaying && this.tick >= this.replaying.targetTick) {
        // Commands recorded at the target tick happened after that tick's
        // integration. Apply them without advancing time a second time.
        this.applyReplayEvents(this.tick);
        this.finishReplay();
        break;
      }
    }
  }

  applyReplayEvents(tick) {
    if (!this.replaying) return;
    while (this.replaying.index < this.replaying.events.length) {
      const event = this.replaying.events[this.replaying.index];
      if (event.tick > tick) break;
      if (event.tick === tick) this.apply(event.type, event.payload);
      this.replaying.index += 1;
    }
  }

  startReplay() {
    if (this.replaying || (this.tick === 0 && this.events.length === 0)) return false;
    const replay = {
      origin: clone(this.origin),
      events: clone(this.events),
      targetTick: this.tick,
      index: 0,
    };
    this.assignTruth(replay.origin);
    this.replaying = replay;
    this.applyReplayEvents(replay.origin.tick);
    if (this.tick >= replay.targetTick) this.finishReplay();
    else this.state.paused = false;
    return true;
  }

  finishReplay() {
    this.replaying = null;
    this.state.paused = true;
    this.accumulator = 0;
  }

  snapshot() {
    return {
      schema: CHECKPOINT_SCHEMA,
      version: CHECKPOINT_VERSION,
      mission: 'apollo-11-return',
      parameterDataVersion: PARAMETER_DATA_VERSION,
      truth: this.captureTruth(),
      origin: clone(this.origin),
      // A save made during playback starts a new branch at the displayed tick.
      events: clone(this.replaying ? this.replaying.events.slice(0, this.replaying.index) : this.events),
      eventSeq: this.eventSeq,
    };
  }

  restore(snapshot) {
    if (!snapshot || snapshot.schema !== CHECKPOINT_SCHEMA || snapshot.version !== CHECKPOINT_VERSION) {
      throw new Error('Unsupported checkpoint schema or version');
    }
    if (snapshot.mission !== 'apollo-11-return' || snapshot.parameterDataVersion !== PARAMETER_DATA_VERSION) {
      throw new Error('Checkpoint mission or parameter data version does not match');
    }
    // Validate the entire replay before changing the live flight or stopping playback.
    const { truth, origin, events } = clone(snapshot);
    if (!validTruth(truth) || !validTruth(origin) || origin.tick > truth.tick || !Array.isArray(events)) {
      throw new Error('Checkpoint is incomplete or malformed');
    }
    let lastTick = origin.tick;
    let nextSeq = 0;
    for (const event of events) {
      if (!counter(event?.tick) || event.tick < lastTick || !counter(event.seq)
          || event.seq < nextSeq || !validCommand(event)) {
        throw new Error('Checkpoint command log is malformed');
      }
      lastTick = event.tick;
      nextSeq = event.seq + 1;
    }
    const eventSeq = snapshot.eventSeq === undefined ? nextSeq : snapshot.eventSeq;
    if (!counter(eventSeq) || eventSeq < nextSeq) throw new Error('Checkpoint event sequence is malformed');

    this.assignTruth(truth);
    this.origin = origin;
    // Older versions also saved future events when saving during replay.
    this.events = events.filter(event => event.tick <= truth.tick);
    this.eventSeq = eventSeq;
    this.replaying = null;
  }
}
