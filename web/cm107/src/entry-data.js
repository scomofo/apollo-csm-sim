import recording from './data/entry.json' with { type: 'json' };

// Each animation covers an entire flight phase. Its final frame is also
// the first frame of the next phase, even when the last interval is short.
const samples = recording.samples;
const phases = ['entry', 'drogue', 'mains', 'splash'];
const starts = phases.map(phase => samples.findIndex(row => row[4] === phase));

export function flightReading(phase, progress) {
  const index = phases.indexOf(phase);
  if (index < 0 || !Number.isFinite(progress)) return null;
  let low = starts[index];
  let high = starts[index + 1] ?? samples.length - 1;
  const start = samples[low][0];
  const end = samples[high][0];
  const elapsed = start + (end - start) * Math.max(0, Math.min(1, progress));
  while (high - low > 1) {
    const mid = Math.floor((low + high) / 2);
    if (samples[mid][0] <= elapsed) low = mid;
    else high = mid;
  }
  const a = samples[low];
  const b = samples[high];
  const f = low === high ? 0 : (elapsed - a[0]) / (b[0] - a[0]);
  const read = column => a[column] + (b[column] - a[column]) * f;
  return { elapsed, altitude: read(1), inertialSpeed: read(2), load: read(3) };
}
