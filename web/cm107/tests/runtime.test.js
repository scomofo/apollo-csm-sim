import test from 'node:test';
import assert from 'node:assert/strict';
import { ApolloRuntime, CHECKPOINT_SCHEMA, CHECKPOINT_VERSION } from '../src/runtime.js';
import { PARAMETERS, SOURCES, PARAMETER_DATA_VERSION } from '../src/parameters.js';
import { CHECKLISTS } from '../src/checklists.js';

function advance(runtime, steps) {
  for (let i = 0; i < steps; i += 1) runtime.advance(1 / 60);
}

function comparableTruth(runtime) {
  return { ...runtime.captureTruth(), paused: true };
}

test('recorded commands reproduce the exact truth state during replay', () => {
  const runtime = new ApolloRuntime();
  runtime.command('setPhase', { phase: 'launch' });
  advance(runtime, 120);
  runtime.command('rcs');
  advance(runtime, 180);
  runtime.command('view', { view: 'xray' });
  runtime.command('rate', { value: 2 });
  advance(runtime, 60);
  const expected = comparableTruth(runtime);

  assert.equal(runtime.startReplay(), true);
  let guard = 0;
  while (runtime.replaying && guard < 1000) {
    advance(runtime, 1);
    guard += 1;
  }
  assert.ok(guard < 1000, 'replay must terminate');
  assert.deepEqual(runtime.captureTruth(), expected);
  assert.equal(runtime.state.rcsPulseCount, 1);
});

test('checkpoint restore preserves truth, command log, and state object identity', () => {
  const runtime = new ApolloRuntime();
  const stateReference = runtime.state;
  runtime.command('setPhase', { phase: 'entry' });
  runtime.command('checklistNext');
  advance(runtime, 240);
  runtime.command('rcs');
  const snapshot = runtime.snapshot();
  const expected = runtime.captureTruth();

  runtime.command('setPhase', { phase: 'splash' });
  advance(runtime, 60);
  runtime.restore(snapshot);

  assert.equal(runtime.state, stateReference);
  assert.deepEqual(runtime.captureTruth(), expected);
  assert.deepEqual(runtime.events, snapshot.events);
  assert.equal(runtime.origin.tick, 0);
  assert.equal(runtime.startReplay(), true);
  let guard = 0;
  while (runtime.replaying && guard < 1000) {
    advance(runtime, 1);
    guard += 1;
  }
  assert.ok(guard < 1000, 'restored replay must terminate');
  assert.deepEqual(runtime.captureTruth(), { ...expected, paused: true });
});

test('checkpoint validation rejects incompatible or malformed data', () => {
  const runtime = new ApolloRuntime();
  assert.throws(() => runtime.restore(null), /Unsupported checkpoint/);
  assert.throws(() => runtime.restore({ schema: CHECKPOINT_SCHEMA, version: 999 }), /Unsupported checkpoint/);
  assert.throws(() => runtime.restore({
    schema: CHECKPOINT_SCHEMA,
    version: CHECKPOINT_VERSION,
    mission: 'other-mission',
    parameterDataVersion: PARAMETER_DATA_VERSION,
    truth: { phase: 'coast' },
    origin: {},
    events: [],
  }), /mission or parameter data version/);
});

test('checklist notes require continuation and observable actions advance once', () => {
  const runtime = new ApolloRuntime();
  assert.equal(runtime.state.checklist.index, 0);
  runtime.command('checklistAdvance', { step: 'return-intro' });
  assert.equal(runtime.state.checklist.index, 0, 'notes cannot auto-advance');

  runtime.command('checklistNext');
  assert.equal(runtime.state.checklist.index, 1);
  runtime.command('checklistAdvance', { step: 'select-coast' });
  runtime.command('checklistAdvance', { step: 'select-coast' });
  assert.equal(runtime.state.checklist.index, 2);
  assert.deepEqual(runtime.state.checklist.completed, ['return-intro', 'select-coast']);

  runtime.command('rcs');
  runtime.command('checklistAdvance', { step: 'fire-rcs' });
  assert.equal(runtime.state.checklist.index, 3);
});

test('parameter registry has valid confidence and source metadata', () => {
  const allowed = new Set(['sourced', 'derived', 'estimated']);
  for (const [id, entry] of Object.entries(PARAMETERS)) {
    assert.ok(allowed.has(entry.confidence), `${id} confidence`);
    assert.ok(SOURCES[entry.source], `${id} source must exist`);
    assert.ok(Number.isFinite(entry.value), `${id} value`);
    assert.ok(entry.unit && entry.note && entry.label, `${id} display metadata`);
  }
});

test('every observable checklist step has a condition and valid target when needed', () => {
  for (const guide of Object.values(CHECKLISTS)) {
    assert.ok(guide.steps.length > 0);
    for (const step of guide.steps) {
      if (step.kind === 'note') continue;
      assert.equal(typeof step.when, 'function', `${step.id} condition`);
      assert.ok(step.target, `${step.id} target`);
      assert.equal(typeof step.when(new ApolloRuntime().state), 'boolean');
    }
  }
});

test('a checkpoint saved during replay can branch without inheriting future commands', () => {
  const run = new ApolloRuntime();
  run.command('view', { view: 'xray' });
  advance(run, 100);
  run.command('rcs');
  advance(run, 100);
  run.startReplay();
  advance(run, 20);

  const checkpoint = JSON.parse(JSON.stringify(run.snapshot()));
  assert.deepEqual(checkpoint.events.map((event) => event.type), ['view']);
  const branch = new ApolloRuntime();
  // A checkpoint written by an older release could include the original tick-100 command.
  checkpoint.events.push(run.events[1]);
  branch.restore(checkpoint);
  branch.command('view', { view: 'systems' });
  advance(branch, 140);
  const expected = comparableTruth(branch);
  assert.equal(expected.rcsPulseCount, 0);
  branch.startReplay();
  advance(branch, 160);
  assert.deepEqual(branch.captureTruth(), expected);
});

test('a damaged checkpoint leaves the active flight, replay and clock untouched', () => {
  const active = new ApolloRuntime();
  active.command('view', { view: 'systems' });
  advance(active, 120);
  active.startReplay();
  active.advance(0.025);
  const before = structuredClone(active);
  const source = new ApolloRuntime();
  source.command('checklistNext');
  source.command('setPhase', { phase: 'entry' });
  advance(source, 30);
  source.command('rcs');

  for (const damage of [
    s => delete s.truth.tick,
    s => { s.truth.tick = 3.5; },
    s => { s.truth.phaseTime = 13; },
    s => { s.truth.rcsPulseCount = -1; },
    s => { s.truth.checklist.completed = ['wrong-step']; },
    s => { s.origin.checklist.guide = 'constructor'; },
    s => { s.origin.tick = s.truth.tick + 1; },
    s => { s.origin.playbackRate = Infinity; },
    s => { s.origin.paused = 'no'; },
    s => { s.events[0] = null; },
    s => { s.events[1].payload = null; },
    s => { s.events[1].payload.phase = 'unknown'; },
    s => { s.events[1].type = 'unknown'; },
    s => { s.events[1].tick = -1; },
    s => { s.events[1].seq = s.events[0].seq; },
    s => { s.eventSeq = 1; },
  ]) {
    const bad = source.snapshot();
    damage(bad);
    assert.throws(() => active.restore(bad), /malformed/, String(damage));
    assert.deepEqual(structuredClone(active), before);
  }
  advance(active, 150);
  assert.equal(active.replaying, null);
  assert.equal(active.tick, 120);
  assert.equal(active.state.view, 'systems');
});

test('a legacy checkpoint without eventSeq resumes after the last recorded sequence', () => {
  const runtime = new ApolloRuntime();
  runtime.command('seek', { time: 12 });
  const snapshot = runtime.snapshot();
  delete snapshot.eventSeq;
  snapshot.events[0].seq = 3;
  runtime.restore(snapshot);
  assert.equal(runtime.state.phaseTime, 12);
  runtime.command('setPaused', { value: false });
  assert.equal(runtime.events.at(-1).seq, 4);
  advance(runtime, 1);
  assert.equal(runtime.state.phase, 'entry');
});

test('a URL start is part of the replay origin, including time zero and paused seeks', () => {
  for (const [phase, time] of [['coast', null], ['entry', null], ['mains', '0'], ['entry', '4.5']]) {
    const runtime = new ApolloRuntime({ phase, time });
    assert.equal(runtime.origin.phase, phase);
    assert.equal(runtime.origin.phaseTime, Number(time));
    assert.equal(runtime.origin.paused, time !== null);
    assert.equal(runtime.events.length, 0);
    if (time !== null) runtime.command('setPaused', { value: false });
    advance(runtime, 60);
    runtime.command('view', { view: 'xray' });
    advance(runtime, 30);
    runtime.command('view', { view: 'systems' });
    const saved = runtime.snapshot();
    const player = new ApolloRuntime();
    player.restore(saved);
    assert.equal(player.startReplay(), true);
    advance(player, 90);
    assert.deepEqual(player.captureTruth(), { ...saved.truth, paused: true });
    assert.deepEqual(player.events, saved.events);
  }
});
