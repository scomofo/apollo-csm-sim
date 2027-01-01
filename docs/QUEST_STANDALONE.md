# Quest 3 standalone

Slice 8d of `ROADMAP.md`: the simulator on a Meta Quest 3 by itself, with
no PC. Adapted from gemini-capsule's `docs/QUEST_STANDALONE_EXPORT.md`.
CI builds the APK. The headset pass at the end of this page is still to
be run: until it has been, the standalone headset is prepared but not
verified.

## The export preset

`Quest 3 Standalone` in `export_presets.cfg` is deliberately narrow:

- Android, Gradle build, APK, ARM64 only;
- OpenXR, with the Meta OpenXR Vendors plugin as the only loader;
- Quest 3 only (Quest 1, 2 and Pro are off for this target);
- no hand tracking and no passthrough: the cabins are worked with the
  controllers, as on a PC;
- `--xr-mode on` among its command-line arguments, so OpenXR starts on
  the headset as it does on a PC run with that flag, while the project
  keeps OpenXR off for desktop runs;
- the Compatibility renderer (`gl_compatibility`), which
  `project.godot` sets for mobile, where a PC uses Forward+;
- textures imported for mobile GPUs too (ETC2/ASTC,
  `textures/vram_compression/import_etc2_astc` in `project.godot`),
  without which Godot refuses an Android export;
- the Meta plugin's starting color space at REC709
  (`xr/openxr/extensions/meta/color_space/starting_color_space` in
  `project.godot`), which its export requires. Without the plugin, a
  desktop run ignores the setting.

## Getting the APK

CI's `quest` job builds a debug APK on every push. A push to `main`
keeps it as the run's `ApolloVR-quest3` artifact, and a tag's release
has it attached. With the Quest in developer mode and plugged in:

```
adb install -r ApolloVR-quest3-debug.apk
```

It appears as *Apollo VR* under *Unknown sources* in the app library.
It opens on the flight menu, on your left wrist (`README.md`, Running).

## Building it yourself

Install JDK 17 and the Android SDK packages Godot 4.4 builds with:

```text
platform-tools
build-tools;34.0.0
platforms;android-34
cmdline-tools;latest
cmake;3.10.2.4988404
ndk;23.2.8568313
```

Then:

- Point Godot's editor settings at them (*Editor Settings → Export →
  Android*: the Java SDK path and the Android SDK path).
- Install Godot 4.4.1's export templates (*Editor → Manage Export
  Templates*).
- Install **Godot OpenXR Vendors 4.3.1-stable** under
  `addons/godotopenxrvendors`, copied from `asset/addons/godotopenxrvendors`
  in the release's `godotopenxrvendorsaddon.zip`. The v4 plugin line
  supports Godot 4.4; v5 needs Godot 4.6 or newer.

The addon and the `android/` directory the export makes are build-time
dependencies, not committed (`.gitignore`). Then:

```bash
godot --headless --path . --import
godot --headless --path . \
  --install-android-build-template \
  --export-debug "Quest 3 Standalone" build/android-quest/ApolloVR.apk
```

A release APK takes the editor's signing workflow; CI builds only a debug
one.

## What CI checks, and what it can't

The `quest` job:

- draws Columbia's cabin, the chase view in lunar orbit and the Moon from
  Eagle's descent orbit with the Compatibility renderer on software GL. A
  shader that doesn't compile for the headset's renderer fails the job,
  and the pictures are kept as the run's `compatibility-renders`
  artifact;
- builds the APK: the preset's options, the Gradle template, the OpenXR
  Vendors plugin and Android's compile, link and package steps.

It can't tell whether the frames keep up on the headset. The procedural
Earth, Moon and sky and the lunar terrain have never been timed on a
mobile GPU. They are cut to the headset's budget only where the pass
below finds them over it.

## Comparing panel rendering costs

The [panel batcher](../src/cabin/cabin_batches.gd) groups identical fixed
bezels, switch sockets, breaker collars and fasteners within each panel.
In Columbia it also groups handles by panel and mesh. Changing a selector,
toggle or breaker updates that instance from its own pivot, including when
a trip or a saved flight moves the handle. No frame loop polls the controls.
The hit areas, switch guards, keycaps and lamp lenses stay independent.

[Fixed panel lettering](../src/cabin/cm_print.gd) uses the same glyphs,
line breaks and mounting depths as the individual labels. Fourteen panels
share a font atlas. ORDEAL retains its dimmer and the instruments keep
their own legends and live digits. Unsupported fonts and styles fall back
to individual labels. The wall follows the same cone, with axial cuts
only at window boundaries. Each sidewall has three cached meshes. The
forward liner and its rails use two more.

The four 128 × 128 surface finishes share colour and roughness in RGBA
and store the two normal components in RG. Together the images occupy
512 KiB with mipmaps, excluding font data and driver overhead. The sky
shader approximates the reflected light without a local reflection probe.

Use the [capture command](CABIN_FIDELITY.md#repeat-the-comparison) twice,
adding `--unbatched` after the argument separator on one run. Compare
the visible draw and primitive counts logged for the same view. The
1600 × 900 Columbia overview on Godot 4.4.1 with Mesa software OpenGL
gave the following results with the same camera and frozen GET.

| Configuration | Draw calls | Primitives |
| --- | ---: | ---: |
| Phase 9, fixed hardware batched | 1,980 | 160,054 |
| Phase 10, unbatched | 3,125 | 155,634 |
| Phase 10, fixed hardware batched | 2,405 | 156,906 |
| Phase 11, unbatched | 3,165 | 176,272 |
| Phase 11, hardware and lettering batched | 1,804 | 179,814 |
| Phase 12, unbatched | 2,968 | 220,352 |
| Phase 12, hardware and lettering batched | 1,711 | 224,428 |

Batching saves 1,257 visible draws (42.4%) in the Phase 12 overview.
Of 1,440,000 pixels, 466 differ between the two renders. Only 43 differ
by more than four levels in any 8-bit channel. Grouped geometry can
submit parts outside the camera frustum.

Relative to Phase 11, the overview uses 5.2% fewer visible draws and
24.8% more primitives. Across all 30 poses, 24 use more draws and six
use fewer. Counting each pose once gives 18,219 draws compared with
15,612 in Phase 11, an increase of 16.7%. Submitted primitives rise by
22.8% across those same poses. The commander close-up goes from 368
draws to 601. The three
couches share a fabric mesh and a hardware mesh and add up to 28,974
triangles. The bay has six stationary surfaces totalling 25,528
triangles. The six local lamps remain unshadowed. Both cabins use
a 3 m solar shadow range. Check the top of each wing, the star card and
the couch shadows while turning your head on the device. Desktop counts
alone cannot establish headset frame times or compositing quality.

## The headset pass

Hardware acceptance is open. Use a Quest 3 with controllers and the
debug APK. Keep both flights in one app session so the recorder can
carry the evidence across the flight change. Record the commit, APK,
headset, controllers, date and OpenXR runtime in
[VR acceptance](VR_ACCEPTANCE.md).

1. **Q1.** Start the installed APK with no PC connected. Confirm both
   eyes see the cabin and that the flight menu opens on the wrist.
2. **Q2.** Choose Apollo 11, LUNAR ORBIT and START. Stay in Columbia
   for at least five continuous minutes at 1x. Look at the panels and
   through the windows at the Moon and Earth. Allow a few extra seconds
   after focus and refresh settle.
3. **R7.** In Columbia, use SEAT and a controller fingertip to operate
   one control per panel from its assigned couch. Restore each control
   before moving on. Record any strain, clipping or unintended touches,
   even if every crossing registers.

   | Couch | Required panels |
   |---|---|
   | CDR, left | MDC7, MDC8, MDC9, MDC13, MDC15 |
   | CMP, centre | MDC10, MDC12 |
   | LMP, right | MDC4, MDC5, MDC6, MDC16 |

4. **Q3.** Use the wrist flight menu to start LUNAR DESCENT. Remain
   aboard Eagle at 1x for at least five continuous minutes, watching
   the terrain and the instruments. This start is 20 minutes before PDI,
   so the five-minute sample covers descent orbit. A powered descent
   requires a separate flight check.
5. **Q4.** Compare the Earth, Moon, sky and terrain with a PC run.
   Confirm stereo readability and note visible judder or discomfort.
6. Quit normally from the headset menu to write both files. Reconnect
   the USB cable and list the debug app's records.

   ```sh
   adb shell run-as com.scomofo.apollocsmsim ls files/vr_acceptance
   ```

## Checking the record

Use the checkout matching the APK. Replace `YYYY-MM-DD_hh-mm-ss` with
the timestamp of the run, without the extension.

```sh
run=YYYY-MM-DD_hh-mm-ss
adb exec-out run-as com.scomofo.apollocsmsim cat "files/vr_acceptance/$run.json" > quest_run.json
adb exec-out run-as com.scomofo.apollocsmsim cat "files/vr_acceptance/$run.md" > quest_run.md
python3 tools/quest_cabin_check.py quest_run.json
```

Exit code 0 means Q2, Q3 and R7 have the required recorded evidence.
Code 1 identifies missed limits or missing cabin or panel coverage.
Code 2 indicates missing, malformed, inconsistent or unsupported evidence.
A version 1 file has only phase totals and cannot establish continuity.
Attach the JSON and completed Markdown table to the review. Confirm Q1,
Q4, comfort, legibility and reach yourself. The tool checks reported
metadata and arithmetic and cannot authenticate the device or the file.

The version 2 recorder uses a monotonic clock between application frames.
It polls the runtime refresh once a second while focused. Each
`pacing_stretches` entry keeps start and end times in microseconds,
the measured refresh, the frame budget, counts and worst frame. The
first frame establishes the baseline. Focus loss, session stop, pause,
a change of vehicle, phase, time rate or refresh, a new flight, or a
gap of at least one second ends an interval. An unknown refresh cannot
qualify. The older `frames` and `frames_by` totals remain diagnostic.

For each cabin, use the longest uninterrupted stretch, taking the first
if tied. It must last at least 300 seconds at 1x. The budget is 1000 ms
divided by refresh in Hz. No more than 1% of frames may take strictly
longer than 1.5 budgets. At 72 Hz this gives a 13.89 ms budget and
a 20.83 ms threshold. At 90 Hz the corresponding times are 11.11 ms
and 16.67 ms. These are application intervals. Headset compositing and
reprojection require observation on the device.

R7 checks the focused XR crossings in `panel_touches` against the
[assigned seats](../data/cockpit/quest_reach.csv) and installed controls
from that build. Repeated touches of one control, touches in Eagle and
desktop clicks cannot fill another panel's row.

The evaluator's synthetic regression tests run without Godot.

```sh
python3 -B -m unittest discover -s tests -p test_quest_cabin_check.py
```
