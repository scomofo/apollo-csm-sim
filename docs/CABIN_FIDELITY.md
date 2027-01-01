# Inside Columbia

From a flight in Godot, press **C** to enter the cabin. **M → SEAT**
moves between the commander, centre couch and lower equipment bay.
**Z** inspects the control under the cursor. **F2** opens the walkthrough.

![Commander looking across the Apollo 11 main display console in lunar orbit](images/cabin_lunar_orbit.png)

## What works

The [control table](../data/cockpit/controls.csv) has 93 rows. All 91
previous IDs keep their control types, full labels and channels. The two
new DC voltmeters repeat the existing bus voltages. Each DSKY has its own
19 keys. Both keyboards talk to the same command module computer.

| Station | What to try | Fidelity limits |
| --- | --- | --- |
| Commander, MDC1 | Inspect the five launch lamps. Lift each red ΔV THRUST cover, then move its lever. Watch the pitch and yaw indices over the gimbal readouts. | The gimbal scales use the simulator's ±4.5° stops. The trim switches stand in for thumbwheels. |
| Centre, MDC2 | Key V16 N62 on the DSKY. Compare both attitude indicators as the vehicle turns. | The second FDAI keeps its original ID `P3_FDAI`. Both balls show the selected attitude reference. The rate tracks use the HUD's ±2°/s range. |
| Right, MDC3 | Compare the two DC needles with their numeric readings. The CM POWER selector can blank both DSKYs. | The 0–40 V meters are proxies for the original selectable instruments. The desktop pointer reaches the right bank. The right couch remains a reference eye only. |
| Lower equipment bay, LEB122 | Use MODE, ZERO, MARK and MARK REJECT. Read the same V16 N62 on the second DSKY. | The eyepiece rims surround the existing telescope and sextant display. The simulator still renders both fields on one surface. |

![Commander station with the entry monitor above the FDAI](images/cabin_commander.png)

The launch lamps read **4, 1** across the top, **5** in the middle
and **3, 2** below, as seen from the commander. Each lens retains its own
`lv.eng_light_*` channel. A switch bank can own a shared heading and
mounting depth. A row's `caption` controls printed text only. An empty
caption suppresses the duplicate on the face. Find control, the checklist
and the gaze tooltip use the full name.

![The service propulsion system switches with both covers raised](images/cabin_material_detail.png)

### Console construction

The three live main panels use extruded outlines. Eleven passive
sections complete the crescent. The sloped lower boxes, side banks,
seams, caps, unconnected meter cases and fasteners have no input
volumes. Cases without a simulated signal have no moving pointer.
Side-bank legends and the arrangement of individual caps are illustrative.
The navigation station retains the original eye, 48 cm from its face.

![The lower equipment bay with both optics fields and the second DSKY](images/cabin_navigation_station.png)

[Figure 3-1 of the Block II Operations Handbook](../reference/nasa-history-diagrams/cm-main-control-panel.gif)
guides the arrangement. The individual sheets cover the
[left wing](../reference/nasa-history-diagrams/mdc-fig3-1-sheet1.gif),
[commander](../reference/nasa-history-diagrams/mdc-fig3-1-sheet2.gif),
[centre](../reference/nasa-history-diagrams/mdc-fig3-1-sheet3.gif),
[centre right](../reference/nasa-history-diagrams/mdc-fig3-1-sheet4.gif),
[electrical panel](../reference/nasa-history-diagrams/mdc-fig3-1-sheet5.gif)
and [right wing](../reference/nasa-history-diagrams/mdc-fig3-1-sheet6.gif).
All control coordinates remain **confidence D**. Panel depths, label
sizes and spacing are estimates chosen for visibility and the existing
touch volumes. The drawings do not supply measured mounting coordinates.

## Windows, hatch and crew equipment

![The commander's triangular rendezvous window](images/cabin_window_detail.png)

The [Apollo Command Module News Reference, pp. 45–47](https://apollojournals.org/alsj/CSM06_Command_Module_Overview_pp39-52.pdf#page=9)
gives approximate dimensions. We use 13 inches square for each side
window, 8 × 13 inches for each triangular rendezvous window, 9 inches
across the hatch window and 29 × 34 inches for the hatch. Using these
envelopes at the clear glass and placing the long axis of each triangle
along the vessel are modelling choices. The five pressure-pane seat planes, the 35 mm
centre recess, corner radii, seal widths and screw placement are estimates.

[Block II handbook, vol. I, §§1.3.2.6.1–3, pp. 1-38 to 1-40](https://apollojournals.org/afj/aoh/aoh-v1-1-sc-config.pdf#page=49)
specifies **15 hatch latches** and two 0.25 in pressure panes with a
0.10 in gap. The model follows that handbook latch count where the News
Reference lists 12. Only the pressure-pane edges are drawn. The centre
stays clear. The separate 0.70 in heat-shield pane has no verified offset
here. Refraction and contamination are outside this model.

[Handbook §2.12.4.1.1](https://apollojournals.org/afj/aoh/aoh-v1-2-12-crew.pdf#page=40)
identifies the windows. [NASA TN D-6721, pp. 3–4](https://ntrs.nasa.gov/citations/19720012257)
shows the separate frames and black anti-glare treatment. The shell
openings are sockets behind the contoured retainers. Each window uses
eight material surfaces including two batches for the twelve slotted
fasteners.

![Looking back at the three couches, harnesses and hand controllers](images/cabin_crew.png)

The couches have tubular supports, separate pads, restraints and buckles.
The rotation and translation grips, four stowage bags, hatch fittings
and restraints are static. Their shapes, fabric, paint and lighting are
estimates. The existing keyboard, controller and headset inputs are unchanged.

## Repeat the comparison

Use an imported Godot 4.4.1 checkout with a display. The CI
`compatibility-renders` artifact uses the same poses.

```sh
mkdir -p /tmp/columbia
godot --path . --resolution 1600x900 --rendering-driver opengl3 \
  --rendering-method gl_compatibility --audio-driver Dummy \
  tools/screenshot.tscn -- --phase=lunar_orbit --view=2 --hud=0 \
  --yaw=-0.3 --pitch=-0.12 --out=/tmp/columbia/cabin.png \
  --cabin-set=/tmp/columbia
```

The [capture list](../tools/screenshot.gd) specifies seat, yaw and pitch
in radians and zoom. Apollo 11 stays in lunar orbit with V16 N62 on the
computer and the simulation clock frozen. The normal and raised guard
views change only the covers. The electrical shot uses the right eye
point. The crew shot looks aft from just in front of the console.
The card is hidden for unobstructed fixture and bay views. The final
`dim` view reduces the four local floodlights to 20% for a contrast
check. It does not simulate an eclipse.

### Regression checks

- `python3 tools/cabin_csv_check.py` checks row types, footprints,
  signal names and mission data.
- [Lettering tests](../tests/unit/test_cm_lettering.gd) project panel
  captions, headings and position legends against each other and the
  live hardware at the design eye and 32 mm to either side. They exercise
  raised and lowered switches and both guard states. Text printed inside
  an instrument still needs a visual check.
- [Hardware tests](../tests/unit/test_cm_hardware.gd) exercise the live
  rate and gimbal markers, scale calibration, lever clearances and key
  travel. [Layout tests](../tests/unit/test_cockpit_layout.gd) check
  both powered and blank DSKYs, plate outlines, desktop picking, sightlines
  and the pressure panes. They also check 12 cm of head motion forward,
  up, down and to each side at all four reference eyes. Run the window
  cases without `--headless` under
  OpenGL Compatibility to read back the 60 fastener orientations.
- [Cabin scenarios](../tests/scenarios/test_cabin_checklists.gd) exercise
  launch, parking orbit, TLI, P52 alignment, P30/P40 burns, TEI and entry
  through the cockpit controls.

To rerun the focused cabin checks, run the following from the imported
project root. The scenario tests fly complete mission segments and can
take several minutes.

```sh
python3 tools/cabin_csv_check.py
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cockpit_layout.gd,res://tests/unit/test_cm_hardware.gd,res://tests/unit/test_cm_lettering.gd,res://tests/unit/test_cabin_instruments.gd -gexit
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/scenarios/test_cabin_checklists.gd,res://tests/scenarios/test_cabin_mcc.gd -gexit
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
  --audio-driver Dummy -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cockpit_layout.gd -gunit_test_name=window -gexit
```

**Hardware acceptance remains open.** Follow [VR acceptance](VR_ACCEPTANCE.md)
and [the headset run procedure](HEADSET_RUN.md) to check fingertip reach,
legibility through the lenses, leaning clearance and Quest frame pacing.
A synthetic binocular baseline and desktop render cannot establish those results.
