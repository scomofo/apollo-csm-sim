# Record an Apollo 11 return

This manual, offline tool runs the simulator’s nominal Apollo 11 entry from the
entry start phase. It uses the same `SimTest.fly_entry()` procedure as the
entry scenarios. The recorder listens to completed simulation ticks and writes
a replay for the CM-107 viewer. No headset, network service or user save is
needed.

## Generate a recording

From the project root, use Godot 4.4.1 and a clean checkout of the simulator
revision you want to record. Set `APOLLO_ENTRY_SOURCE` to its full commit ID.
The source identifies the simulator that produced the data. The recorder
does not infer a revision from a directory name or contact GitHub.

```sh
godot --headless --path . --import
export APOLLO_ENTRY_SOURCE="$(git rev-parse HEAD)"
export APOLLO_ENTRY_OUTPUT="$PWD/entry.json"
godot --headless --path . -s addons/gut/gut_cmdln.gd \
  -gdir= -gtest=res://tools/entry_replay/export_entry.gd -gexit
```

The output path must be absolute and its parent directory must exist. Choose
a new path to avoid overwriting an existing recording. Only use the file after
the run passes with no script errors. The tool is outside the normal test
directories. Its manual command selects only the recorder and retains the
project’s manual-clock setup.

## Reading the file

The JSON object has `schema` set to `apollo-entry-v1`, `mission` set to
`apollo_11`, the `source` commit, the actual Godot `engine` version, and
`samples`. Each row has five values in this order.

| Field | Meaning |
| --- | --- |
| elapsed_s | Seconds since the first tick at or below 121,920 m, rounded to 0.01 s |
| alt_m | Altitude in metres, rounded to 0.1 m, with sea level at touchdown |
| speed_mps | Earth-centred inertial speed in m/s, rounded to 0.1 m/s |
| g | Felt load in g, rounded to 0.01 g |
| phase | `entry`, `drogue`, `mains` or `splash` |

The tool records every two simulated seconds and immediately on a phase
change. The next interval starts at that transition. The last sample is the
first landed tick. Inertial speed includes Earth’s rotation, so it can remain
substantial at splashdown. Use the phase, not a zero-speed threshold, to detect
landing. All values describe a simulated flight, not historical telemetry.
