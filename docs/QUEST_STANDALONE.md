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

- draws both cabins, the chase view in lunar orbit and the Moon from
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
Both cabins also group handles, unlit button caps, panel joints and
readout trim. A selector, toggle or breaker updates its own instance
when the control moves, including after a trip or a saved flight loads.
The hit areas, switch guards and lamp lenses stay independent.

[Panel lettering](../src/cabin/cm_print.gd) shares one font atlas across
Columbia's 14 panels and a second across Eagle's panels. It preserves
glyphs, line breaks and mounting depths. Each DSKY keyboard has a set of 19 caps and a shared lettering
mesh. Eagle's DEDA groups its 16 keys separately. A key press updates
only the moving cap and its letters, which travel 3 mm together. The pressure and quantity scales use two cached
faces per bank. ORDEAL keeps its own dimmer. Live digits, pointers and
unsupported fonts or styles still draw separately.

The sidewalls use three cached meshes apiece and the overhead liner
and rails use two more. Both cabins use a 3 m solar shadow range.
Both use one orthographic shadow map while any part of the Sun is
visible and skip that pass during totality. The distant spheres and
Eagle's terrain use their own solar lighting in the cabin views.
External cameras retain four cascades and scene lighting.

The four 128 × 128 surface finishes share colour and roughness in RGBA
and store the two normal components in RG. Together the images occupy
512 KiB with mipmaps, excluding font data and driver overhead. The sky
shader approximates the reflected light without a local reflection probe.

The 14 fixed panel assemblies use two contact textures each. A
single-channel ambient occlusion map and a luminance and alpha tint
share the same secondary UV coordinates. The tint makes the recesses
visible under direct light in Compatibility. With mipmaps the two sets
use less than 3 MiB in total, sampled at 1.5 mm or finer. The three
back cushions share one additional 272 × 348 mask. The transparent instrument covers
estimate reflections from the window openings and floodlights in the
fragment shader, with no scene copy or extra camera. One additional
surface covers the reflective edges of all five cabin windows. The
interior of each opening stays clear. One 768 × 384 viewport feeds both optical fields and all three readouts in the lower
equipment bay.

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
| Phase 13, unbatched | 1,679 | 253,386 |
| Phase 13, hardware and lettering batched | 617 | 257,478 |
| Phase 14, unbatched | 1,684 | 263,206 |
| Phase 14, hardware and lettering batched | 622 | 267,298 |
| Phase 15, unbatched | 1,694 | 264,298 |
| Phase 15, hardware and lettering batched | 621 | 268,390 |

The Phase 15 overview uses 0.2% fewer visible draws and 0.4% more
submitted primitives than Phase 14. Batching alone saves 1,073 draws
(63.3%) compared with the same Phase 15 scene without batching. Of
1,440,000 overview pixels, 466 differ between the two Phase 15 renders.
58 differ by more than four levels in any 8-bit colour channel.

With equal weight for all 53 poses, visible draws went from 12,984 to
11,194 (13.8% fewer). The renderer submitted 0.5% more primitives. Draw
counts fell in 21 views, rose in 23 and stayed the same in 9. The centre
station went from 335 draws to 338.

The full-shadow shots account for the reduction. Across the 40
original views the total rose from 8,343 to 8,354 draws (0.1%).
Across the eleven totality views it fell from 3,867 to 2,066 draws.
For example, the overview with dim floods uses 621 draws in full
sunlight and 358 in eclipse in Phase 15.

The first 40 Phase 14 views use the existing reference captures. The
additional 13 views use the same camera and lighting script on both
revisions. Phase 14 has no INTEGRAL control. The night views reposition
the observer at constant orbital radius and attitude. The overview
captures use the same full daylight, pose and flood setting.

The five reflective window borders share one draw. A combined mesh can
still be submitted when only a small part of its bounds is visible. The
new dimmer and its markings fit the existing panel and hardware batches.
The six local lamps do not cast shadows. In total eclipse the renderer
skips the direct solar shadow pass. The table reports the main
viewport's `RENDER_INFO_TYPE_VISIBLE` counters. These desktop counts
do not establish headset frame time or compositing quality.

### Eagle on the descent orbit

Use the [Eagle capture command](CABIN_FIDELITY.md#repeat-the-comparison)
twice, adding `--unbatched` on the second run with a separate output
folder. Each pose waits for the terrain mesh. Measurements below use
Godot 4.4.1 Compatibility on Mesa llvmpipe at 1600 × 900.

| Phase 16 pose | Unbatched draws | Batched draws | Visible primitives after batching |
| --- | ---: | ---: | ---: |
| Descent overview | 699 | 300 | 103,412 |
| Commander | 684 | 286 | 101,858 |
| Pilot | 608 | 281 | 99,798 |
| Power instruments | 454 | 228 | 78,245 |
| Telescope | 147 | 99 | 48,718 |
| Eclipse, both selectors at MED | 457 | 178 | 103,412 |

Grouping shared panel hardware, keyboard caps and lettering saved 399
draw calls (57.1%) in the overview. It submitted eight extra primitives.
Across all 14 poses the total dropped from 5,541 to 2,476 draws. The
largest pixel difference by area was in the power close-up, where 676
of 1,440,000 pixels changed in at least one RGB channel. Check scale
edges, cap travel and lighting under stereo rendering on the device.

### Landing instruments

Eagle shares one 688 × 840 2D viewport across the two landing
instruments. It redraws on changed instrument data when Eagle's cabin
is visible. The needles sit at separate depths over each dial. Include
the offscreen viewport when profiling powered descent. The main view
draw counter alone excludes that work.

### Ascent and docking

Use the [rendezvous checkpoints](CABIN_FIDELITY.md#ascent-and-rendezvous).
At `clear`, check that the legs remain planted and the two shadows
separate. At `station`, look for Columbia through the commander's
forward window. Compare range and rate from each seat. The radar
tapes reuse the landing instrument viewport.

At `aligned` and `probe`, lean naturally under the overhead window.
Check both eyes for clipping and double images of the amber rings.
Move your head sideways and confirm the target moves relative to the
sight. Verify panel dimming and the removal of the training readout
in Authentic mode. Check frame time as the two detailed hulls draw
together. The desktop sight shortcuts must leave the headset pose alone.

### Return docking and crew transfer

Use the [transfer checkpoints](CABIN_FIDELITY.md#docked-transfer).
At `hard`, bring up the wrist menu. Check Crew Transfer with each
controller ray and fingertip, including at the enlarged menu size.
Check that the CM hatch stays locked while pressure builds. At
`passage`, look through both open hatches. Choose **TO LM** while
seated. The viewpoint should stay at the departure seat until it
switches to the arrival seat. Check head tracking throughout.

At `aboard`, inspect the case and pass the samples. Return to Columbia,
close both hatches and vent. Check that **CONFIRM** expires after five
seconds and that a single press never releases the ascent stage.
Measure frame time and inspect both eyes for seams in the bore, hand
occlusion and near clipping with both cabins visible. These checks
still need a physical headset.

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
   after focus and refresh settle. Lean slightly sideways while watching
   the commander's attitude ball. Check the highlight in each eye, then
   read the voltmeters from the right couch. At LEB, check the reticles
   and shaft digits. Compare full and dim floods, then turn the floods
   off and vary INTEGRAL through all four detents. Check the COAS marks
   against the window reflections. Record shimmer, doubled images,
   unreadable scale markings and frame-time spikes at shadow entry
   or exit. Restore INTEGRAL to MED and FLOOD LIGHTS to BRT.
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
   requires a separate flight check. At both crew stations, check the
   forward sightlines with each eye. From the commander position look
   up, turn PANEL and FLOOD separately, then look through the telescope.
   At the pilot station compare LOAD A with the ammeter. Confirm the
   window reflections leave the landing scale legible. On a separate
   powered descent check both eyes at the P64 window chevron, read ALT
   and RATE as the scales change, and watch the cross-pointers in P66.
   Check the probe indication before the footpads touch. Watch the
   shadow grow in the landing scale and the surface detail fade under
   the dust. Pause and lean left and right. Check that rocks stay put
   in both eyes, the dust stops moving and neither effect covers cabin
   hardware. Resume through touchdown and check the small settling
   motion for comfort. From LUNAR SURFACE, look through the overhead
   window at the commander station. Try a slight lean inboard and aft
   only if comfortable. U and the exterior orbit are desktop controls.
   Record frame time and any hitches as terrain updates near the site.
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
