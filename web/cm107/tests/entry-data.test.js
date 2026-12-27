import assert from 'node:assert/strict';
import test from 'node:test';
import recording from '../src/data/entry.json' with { type: 'json' };
import { flightReading } from '../src/entry-data.js';

const { samples } = recording;
const phases = ['entry', 'drogue', 'mains', 'splash'];

test('Godot recording has a traceable source and ordered samples through landing', () => {
  assert.equal(recording.schema, 'apollo-entry-v1');
  assert.equal(recording.mission, 'apollo_11');
  assert.match(recording.source, /^[0-9a-f]{40}$/);
  assert.match(recording.engine, /^\d+\.\d+\.\d+$/);
  const changes = [];
  let previous = -1;
  for (const row of samples) {
    assert.equal(row.length, 5);
    assert.ok(row.slice(0, 4).every(n => Number.isFinite(n) && n >= 0));
    assert.ok(row[0] > previous && row[0] - previous <= 2.02);
    previous = row[0];
    if (changes.at(-1) !== row[4]) changes.push(row[4]);
  }
  assert.deepEqual(changes, phases);
  assert.equal(samples[0][0], 0);
  assert.equal(samples.at(-2)[4], 'mains');
  assert.equal(samples.at(-1)[1], 0);
});

test('phase boundaries meet at recorded deployment and landing samples', () => {
  for (const [i, phase] of phases.entries()) {
    const [elapsed, altitude, inertialSpeed, load] = samples.find(row => row[4] === phase);
    const expected = { elapsed, altitude, inertialSpeed, load };
    assert.deepEqual(flightReading(phase, 0), expected);
    if (i > 0) assert.deepEqual(flightReading(phases[i - 1], 1), expected);
  }
  assert.deepEqual(flightReading('splash', 1), flightReading('splash', 0));
  assert.ok(flightReading('splash', 0).inertialSpeed > 400);
});

test('scrubbing interpolates by simulation time and never extrapolates', () => {
  const end = flightReading('entry', 1).elapsed;
  const midpoint = flightReading('entry', samples[1][0] / (2 * end));
  assert.equal(midpoint.altitude, (samples[0][1] + samples[1][1]) / 2);
  assert.deepEqual(flightReading('entry', -1), flightReading('entry', 0));
  assert.deepEqual(flightReading('mains', 2), flightReading('splash', 0));
  assert.equal(flightReading('entry', NaN), null);
  assert.equal(flightReading('coast', 0.5), null);
  assert.equal(flightReading('launch', 0), null);
});
