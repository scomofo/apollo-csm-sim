# Inside Columbia and Eagle

From a flight in Godot, press **C** to enter the cabin. **M → SEAT**
moves through CDR (commander), CMP (centre couch), LEB (lower equipment
bay) and LMP (right couch) in Columbia. Eagle has CDR and LMP stations.
**Z** inspects the control under the cursor. **F2** opens the walkthrough.

![Commander looking across the Apollo 11 main display console in lunar orbit](images/cabin_lunar_orbit.png)

## Comparing Columbia with the museum spacecraft

![Looking down from the hatch at the main console, navigation bay and three couches](images/cabin_hatch_down.png)

Compare this view with [Smithsonian photograph NASM2013-02663](https://ids.si.edu/ids/deliveryService?id=NASM-NASM2013-02663&max=1600).
The photograph guides the warm canvas, red-brown belts, split foot
supports and gold-toned surround on the optics. [SI-98-16043](https://ids.si.edu/ids/deliveryService?id=NASM-SI-98-16043&max=1600)
shows the cooler grey panel paint, pale bat tips and folded metal keepers
beside the exposed switches. The red hinged guards need their full travel.
The lower bay has separate protective returns.

The [scan measurements](CM107_CALIBRATION.md) put the top of the console
farther from the crew. The front panels lean **16.72°**, a difference of
14.4 cm over a 50 cm face. The support frame, flood housings, utility
panels and lower centre racks follow that slope. The locker doors remain
vertical. Each wing turns 61° toward its couch. The tunnel radius is
38 cm and the seat spacing is 62 cm.

To keep the upper switches in reach, the installation brings the front
assembly 24 mm toward the original crew eyes at mid-height. The longest
eye-to-target distance is now 69.5 cm on panel 2. Eye distance is a
geometric check. From the commander's couch, a steep viewing angle
can also put one control behind another. The CM POWER, LM POWER and
SCE POWER centres now have 75 mm spacing so that the desktop pointer
can select each one from that couch. Arm reach and reading comfort
still need a headset trial.

The documentation camera sits below the hatch. The photo and render have
different lenses and framing. Colours and exposure are visual estimates.

## What works

Columbia has 185 control and instrument rows across the [main console and
navigation bay](../data/cockpit/controls.csv), [audio racks](../data/cockpit/audio_controls.csv),
[power banks](../data/cockpit/power_controls.csv) and [auxiliary controls](../data/cockpit/aux_controls.csv).
The 161 touch targets include two 19-key DSKYs connected to the same computer.
The [Eagle table](../data/cockpit/lm_controls.csv) supplies another 66
touch targets including the LGC and DEDA keyboards.

| Station | What to try | Fidelity limits |
| --- | --- | --- |
| Commander, MDC1 | Inspect the five launch lamps. Lift each red ΔV THRUST cover, then move its lever. Watch the pitch and yaw indices over the gimbal readouts. | The gimbal scales use the simulator's ±4.5° stops. The trim switches stand in for thumbwheels. |
| Centre, MDC2 | Key V16 N62 on the DSKY. Compare both attitude indicators as the vehicle turns. | The second FDAI keeps its original ID `P3_FDAI`. Both balls show the selected attitude reference. The rate tracks use the HUD's ±2°/s range. |
| Right, MDC3 | Compare the two DC needles with their numeric readings. The CM POWER selector can blank both DSKYs. | The 0–40 V meters are proxies for the original selectable instruments. Use SEAT for the right couch. The guide identifies this station as LMP. |
| Lower equipment bay, LEB122 | Use MODE, ZERO, MARK and MARK REJECT. Read the same V16 N62 on the second DSKY. | The eyepiece rims surround the existing telescope and sextant display. The simulator still renders both fields on one surface. |

![Commander station with the entry monitor above the FDAI](images/cabin_commander.png)

The launch lamps read **4, 1** across the top, **5** in the middle
and **3, 2** below, as seen from the commander. Each lens retains its own
`lv.eng_light_*` channel. A switch bank can own a shared heading and
mounting depth. A row's `caption` controls printed text only. An empty
caption suppresses the duplicate on the face. Find control, the checklist
and the gaze tooltip use the full name.

![The service propulsion system switches with both covers raised](images/cabin_material_detail.png)

### Power distribution and the right couch

![Panel 3 at the right couch with fuel-cell output, contactor flags and five feed breakers](images/cabin_electrical.png)

On a normal lunar orbit start, note the three kW readings. Pull **FC 1**
in the lower left bank. A white band appears, the contactor shutter
uncovers stripes, output falls to zero and FC 2 and FC 3 share the load.
Push it back in to reconnect. A tripped contactor is different. In Apollo
12's launch the first lightning strike trips the contactors. Cycle each
FC switch OFF and ON to reset it. Cycling the breaker cannot clear a trip.

The three fuel-cell feeds and two main feeds group multiple circuits
into five controls. They model isolation and load sharing. The original
A/B contactor pair on each cell remains a single switch. Individual
thermal trip curves, exact wire routing and AC meter readings are outside
this model. The SPS strips show remaining propellant as a fraction of
mission loading and chamber pressure as a percentage of rated pressure.

### Resources and environmental controls

![Centre couch with four RCS and four cryogenic meters flanking the DSKY](images/cabin_resources.png)

* **RCS** and **CRYO** change their respective banks between pressure
  in psia and quantity as a percentage of loaded mass. A pointer below
  its scale indicates an unpowered meter or a detached service module.
* **FAN** on main A controls CO₂ removal. **PUMP** on main B controls
  heat removal. Switching either off sheds its estimated 40 W or 60 W
  load. The corresponding lamp lights while either bus can power it.
  The instruments change over simulation time. With both mains isolated,
  the failure lamps go dark.
* The [News Reference, p. 41](https://apollojournals.org/alsj/CSM06_Command_Module_Overview_pp39-52.pdf#page=3)
  gives a nominal 75°F. [The simplified ECS](../src/systems/ecs.gd) uses
  estimated time constants and CO₂ rates. It does not model suit loops,
  scrubber exhaustion or crew physiology. Older saves of the current
  schema start with nominal values and account for a vented cabin.

### Cabin lighting

![Separate integral and flood dimmers at the right of the centre panel](images/cabin_lighting.png)

At **CMP**, look below the cabin fan and pump switches on Panel 2.
The left knob sets **INTEGRAL** lighting on the legends, instrument
scales and attitude balls. The right knob sets **FLOOD LIGHTS** over
the working surfaces. Both have OFF, DIM, MED and BRT detents. They
start at MED and BRT respectively. The integral control is a simplified
model of the lighting circuits. The positions, colour and response of
both knobs are estimates. They add no separate load to the power budget.

| Try this in Columbia | What to look for |
| --- | --- |
| Set FLOOD LIGHTS to OFF and turn INTEGRAL from DIM to BRT. | The scale marks, needles and headings change from amber to warm white. The DSKY digits and warning lamps keep their own supplies. |
| Set INTEGRAL to OFF and restore the floods. | Light falling on the white paint makes the legends visible. The ORDEAL dimmer remains independent. |
| With INTEGRAL at MED, open AC1 or AC2 on Panel 5, one at a time. | The left or right group loses its backlight. The centre group and lower bay can use either live branch. Restore each breaker after the check. |

![The centre station during lunar eclipse with dim floods and medium integral lighting](images/cabin_night_centre.png)

The [backlight circuit](../src/cabin/cm_backlight.gd) models the left
group on main A and AC1, the right on main B and AC2. Above 20 V the
corresponding voltage controls the brightness, reaching full output at
28 V. The two groups share the selected detent. The batched markings
on a panel follow their own supply, including both faces of each
pressure and quantity scale.

![The commander’s work area with dim floods and the left utility lamp on](images/cabin_task.png)

At the centre panel set **FLOOD LIGHTS** to **DIM**. Return to the left
couch and switch **UTILITY** on at panel 15. The short lamp above the switch
warms the commander's instruments. The right utility lamp has its own switch
at panel 16. The four longer diffusers follow the flood selector and their
own supplies. The left and right lamps use buses A and B respectively.
Either bus can supply the centre and navigation lamps. Losing both
buses extinguishes all six.

Six unshadowed point lights approximate the wash across the work
surfaces. The illuminated diffusers follow the same circuits. The hood
profiles and lamp ranges are estimates.

### Entering shadow

![Columbia with the Sun behind the Moon and the floods at DIM](images/cabin_night.png)

The [space view](../src/presentation/space_view.gd) compares the Sun's
angular radius of 0.267° with the apparent Earth and Moon discs. As the
limb crosses the Sun, the visible area controls direct light, window
reflections and instrument glints. The simulator estimates indirect
light from the projected area of the five windows facing the Sun.
During totality it skips the solar shadow map. A low blue ambient level
and the crew's own lamps remain. The distant Earth and Moon receive
their own diffuse solar term throughout the CM cabin view.

These are visual estimates. The model assumes spherical bodies and
uniform brightness across the Sun. In a simultaneous transit it takes
the larger occultation. It omits atmospheric refraction, terrain at the
limb and eye adaptation. The lighting change only affects rendering.

To watch the transition, start Apollo 11 in lunar orbit at GET
80:11:54. Use `]` to speed up and `[` to return to 1× before
GET 81:07. On the default trajectory, the Moon covers the Sun at
about GET 81:07:02–81:07:12 and reveals it at 81:53:07–81:53:17.
Set FLOOD LIGHTS to DIM and INTEGRAL to MED to see the markings
stay lit as the sunlight fades. Manoeuvres can change these times.

### Auxiliary panels

Press **F2** and choose **CM auxiliary panels**. In the headset choose
**WALKTHRU** and cycle to that lesson. Find control locates a working
device on each of the eleven smaller mounts. The lesson leaves all switch
settings alone. Pause to read, then return to 1× for changes in pressure,
electrical load and attitude.

![ORDEAL and the commander's audio controls](images/cabin_ordeal.png)

| Couch | Panel | What to try | Model limits |
| --- | --- | --- | --- |
| CDR | 13 | Set REF to EARTH or LUNAR and one FDAI to ORB. Compare its pitch with the other ball. HOLD stops the drive. SLEW adjusts its offset. | The circular rate is √(μ/r³) using the selected body and one of seven altitudes in nautical miles. One estimated slew speed. Guidance is unchanged. LIGHTING dims this panel's print. |
| CDR | 8 | Follow each AUTO RCS SELECT feed to its main and logic breaker. The separate DIRECT breakers feed the rotation axes. | Four selectors group the sixteen individual jet positions by SM quad. Translation uses automatic coils. The existing quad valves still isolate propellant. |
| CDR | 7 | Use FDAI / GPI to power either instrument or both. Either feed can power the gimbal display. Cut the selected servo supply to disconnect its loop while its motor runs. | The ball freezes and the rate pointers disappear on loss of feed. Each servo requires the corresponding AC branch and main. |
| CDR, CMP, LMP | 9, 10, 6 | Each station has its own power switch, master level and four receiver switches. The lower bay uses CMP audio. | PAD and S-band give short ground-call cues before and after liftoff. VHF carries selected LM event cues and intercom monitors breathing. Master alarms and CAPCOM text remain available. |
| CMP | 12 | Look left of panel 10. When docked, LM charges the simulated tunnel, ΔP reads its pressure relative to the CM, VENT discharges it and OFF isolates it. | The LM and unvented CM each supply a nominal 5 psi reference. The tunnel has an estimated 16 s time constant. On return, pressure interlocks protect [the hatches and separation](#docked-transfer). The model leaves docking impulse, cabin venting and oxygen inventory unchanged. |
| LMP | 5 | Select a fuel-cell pump supply, then open its AC branch. Check the kW strips and the fan and pump circuits. | AC availability uses two branch breakers. Losing a pump takes that cell off load. This does not trip its contactor. |
| LMP | 4 | Change the glycol feed or suit compressor selection. The counter reports running compressors. OFF at SPS GAUGE parks the propellant indicator. | The compressor count is a simulator readout. Electrical load changes by an estimated 70 W per compressor, with one running in the baseline. |
| CDR, LMP | 15, 16 | Switch COAS on and look through the corresponding rendezvous window. UTILITY lights the local work area. Left uses main A, right main B. | The sight is a fixed, finite-distance reticle aligned to the wider part of the opening. The utility socket drives an estimated lamp. The light and reticle have no separate electrical load. |

![The tunnel valve and gauge alongside centre audio](images/cabin_tunnel.png)

The recorder checks touches from the [assigned couches](../data/cockpit/quest_reach.csv).
The panel settings, ORDEAL angle and tunnel pressure survive a save and
reload. Older schema 36 saves start missing settings at their defaults,
with the orbital offset and tunnel pressure at zero.

### Console construction

The three main panels use extruded outlines. Each of the eleven small
panels has a separate face, fixed hardware mesh and live controls. The
louvred supports, seams, caps, unused instrument cases and fasteners are
fixed. Only installed controls have input volumes. The navigation station
retains the original eye, 48 cm from its face.

The [complete Block II foldout, Figure 3-1, sheets 1–2, pp. 3-299 to 3-302](https://apollojournals.org/afj/aoh/aoh-v1-3-cont-disp.pdf#page=293)
shows the relative positions of the ORDEAL unit, tunnel selector and
audio racks. This edition combines what the NASA site divides into
separate enlarged sheets. The lower louvres and support structure are
estimates. The model includes a subset of the devices on each panel.

![Navigation station with the star card, task light, angled equipment racks and stowage pocket](images/cabin_bay.png)

At **LEB**, look above the lamp for the 37 navigation star codes. The
card uses the same names and octal codes as the guidance software.
The surrounding racks, handholds, retaining rings and pleated pocket
are fixed. The operator uses the existing MODE and ZERO toggles, MARK
buttons, optics drive and DSKY. The telescope and sextant have separate
rubber eyecups on a common metal plate. The bases sit 22 cm apart, close
to the 23.62 cm lateral spacing between samples from the museum scan.
The two bores angle toward the navigator. Each field is 70 mm across.

![Telescope and sextant trained on Mirfak near the Moon](images/cabin_eyepieces.png)

The left field spans **60°**. The right spans **1.8°** and includes the
fainter landmark image. The shot above places Mirfak at the crosshairs
with the lunar limb close to the star. The two fields share a single
768 × 384 texture with the SHAFT, TRUNNION and OPTICS readouts. If power
fails, the drive stops and the three readouts go dark. The sky remains
visible. Focus, eye relief and optical collimation are simplified.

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

The side and rendezvous windows use angles from the exterior scan.
[Placement along the hull](CM107_CALIBRATION.md#installation-in-the-simulator)
uses the interior console as a reference. Because the hatch door is
missing from the scan, its window position is an estimate. The checklist
sits above the commander's left shoulder. Through the left side window,
the ORDEAL housing covers the lower forward corner, three of 25 sample
points from either eye. Both eyes see all 36 tick tips on each optical
sight at the design stations.

![Looking back at the three couches, harnesses and hand controllers](images/cabin_crew.png)

Each couch has a shaped fabric sling, a padded headrest inside an open
arch, stitched shoulder belts and a waist release. Pivot fittings join the
thigh and calf sections. Each foot rests on its own slotted plate.
The museum photograph shows loose hoses. In this unoccupied cabin the
supply and return hoses park against each couch frame. The cloth jackets
share three retaining straps with a dark communications lead. Coloured
collars distinguish the hose couplings.

![Paired suit hoses beside the right seat with a wiring harness below the sidewall](images/cabin_suit_hoses.png)

Two lower wiring harnesses follow the shell to the sides of the equipment
bay. At **LEB**, look up and left of the optics for a coiled lead between
two sockets on the port rack. These are static details. Routing, colours,
cuffs and stowage are estimates. They add no control targets, gas flow
or electrical loads.

![Coiled lead and connectors on the port navigation rack](images/cabin_bay_wiring.png)

![Looking back at the knee pivots, shin supports and individual footplates](images/cabin_footrests.png)

The rotation and translation grips, four stowage bags, hatch fittings
and restraints are static. Their shapes, fabric, paint and lighting are
estimates. The existing keyboard, controller and headset inputs are unchanged.

### Sidewalls and overhead

![The commander's side window, paired cable bundles, junction boxes and vents](images/cabin_sidewall.png)

Look left from **CDR** or right from **LMP**. Two bundles of six wires
run from the housing aft of each side window to the case below the glass.
Follow the lacing past the hold-downs to the knurled connector shells.
The bends follow the taper of the cabin and clear the window hardware.
Turn farther aft to compare the equipment beside each shoulder.

![Port bay with a perforated strip and central lock](images/cabin_port_detail.png)

On the **port** side, follow the perforated strip down to the pressed
rim, hinged pull and centre lock. The recessed plug sits below the door.

![Starboard bay with the stowage locker and stepped cover](images/cabin_starboard_detail.png)

On the **starboard** side, look below the stowage locker for the stepped
door, dark instruction plates and two rows of fittings. The side bays
are fixed scenery. The labels and latches are estimates. They add no
controls, electrical paths or air flow to the simulation.

![Looking up from the centre couch between the rendezvous windows](images/cabin_overhead.png)

From **CMP**, look up past the caution lights. The padded covers run
between the hatch and the forward bulkhead. The hems follow the shell,
with mounting strips between the covers and a handhold by each window.
The stowage cases below the console leave an opening for access to the
lower equipment bay. The housings, cable paths, liner pattern, handholds
and stowage layout are estimates.

### Surface finishes

Satin enamel, brushed alloy, woven upholstery and soft liner use four
shared, repeating [surface samples](../src/presentation/cabin_finish.gd).
Each combines a colour and roughness map with a height-derived normal map.
On the panel, look for compressed gaskets, the slots in the fasteners
and the rubbed edges of the switch fittings and attitude indicator rims.
Wear is illustrative. The patterns do not reproduce particular marks on
the museum spacecraft.

![Curved glass over the commander's attitude indicator](images/cabin_fdai.png)

Move sideways while looking at the commander's attitude indicator. A
highlight crosses the curved glass while the pitch marks stay on the ball.
The voltmeters have shallower domes. The strip gauges, clocks and number
windows have almost flat covers. Together the 27 covers use five meshes.

![DC instrument glass on the right panel](images/cabin_volts.png)

The [glass shader](../src/cabin/cm_instrument_glass.gdshader) uses the
view direction for each eye, the approximate shapes of the windows and
the position and colour of the local floodlight. The reflections are
estimates. They cannot show passing terrain or the actual cabin interior.
A 29% opacity limit protects the contrast of fine lettering. A single
[reflective surface](../src/cabin/cm_window.gdshader) follows the edges
of all five pressure panes. Its opacity is capped at 16%. Both eyes
retain a clear view through the middle of the panes and the COAS marks.
Contact masks darken the screw seats, recessed edges and fixed control
bases on the enamel. The canvas has a separate mask beneath the
harnesses. Lifting a guard leaves the shadow at its stationary mount.
Raised seams and softer folds follow the sides of the cushions.

Brushed metal responds to the view direction through the sky radiance
map, with cabin and window light estimated separately from the visible sky. The reflection carries
no live image of the crew or console. See the
[draw call comparison](QUEST_STANDALONE.md#comparing-panel-rendering-costs).

## Eagle

![Eagle on the descent orbit, looking toward the commander's flight instruments](images/eagle_cabin.png)

Start in **Lunar descent**. Look left of the commander's attitude
indicator for the landing scale on the window. On Panel 1 the thrust
tape follows the descent engine indication. Panel 3 shows normalized
rendezvous radar signal strength. Both attitude instruments use the LM
crew axes. Look down to use the LGC keyboard and switch to LMP to reach
the DEDA on Panel 6. Look up between the stations for the alignment
optical telescope.

![LM pilot’s voltage, load current and attitude instruments](images/eagle_power.png)

On Panel 2, compare **DC VOLTS** and **LOAD A** with the LM electrical
system. The moving index stops at 60 A. The digits continue to report
the underlying load. When bus voltage disappears the index switches
off and both readouts show dashes.

![Overhead telescope, reticle and cabin lighting selectors](images/eagle_overhead.png)

Under the telescope, set **FLOOD** to OFF and **PANEL** to MED to read
the scales in shadow. The latter lights the lettering, both attitude
instruments, thrust, radar signal and ammeter scales. Turn FLOOD up
to illuminate the hardware from two forward lamps and one aft. Each
selector has OFF, DIM, MED and BRT stops. Both restore from a saved
flight and default to MED in older saves. The lamps need LM power.
The estimated 20–28 V dimming curve draws no extra simulated current.

![View from the commander’s station at Tranquility Base](images/eagle_surface.png)

The window reveals follow the forward triangles and curved docking
aperture. Reflections fade at the edges of the landing scale corridor.
Sunlight follows the LM attitude and the visible fraction of the Sun
past Earth and the Moon. Near the surface the horizon uses eye height
over terrain, blending to the mean lunar radius from 5 to 10 km.
Reflected light depends on the Sun's elevation and the Moon's apparent
size. The ground receives its own sunlight, independent of the floods.
Its estimated reflectance blends Lambert and Lommel–Seeliger terms
to account for grazing light on the lunar soil.

The panel shapes, mountings, window hardware, stowage and restraints
are estimates. The electrical displays and overhead light controls
are simulator aids. Their locations, finishes and light levels have
not been measured against the flight vehicle.

### Landing instruments

![Eagle approaching the site in P64 with the landing point beside the window scale](images/eagle_approach.png)

Start **Lunar descent** and fly the PDI checklist. From either station,
look just above the attitude indicator. The two instrument cases share
the same radar measurements. They add no switches or touch targets.
The placement, ranges, colour coding and combination of readouts in
these cases are estimates for the simulator.

![Landing radar instruments and P64 guidance at the commander’s station](images/eagle_landing.png)

| Indication | How to read it |
| --- | --- |
| SEARCH, ALT ONLY, VEL ONLY, TRACK | Neither, one or both measurements are valid. ALT ONLY means altitude is available. Without velocity, the rate tape and both cross-pointers disappear behind flags. |
| ANT 1 / 2, HIGH / LOW SCALE | The radar reports its antenna position and tracking range. Its low scale engages below 2,500 ft of slant range and high scale returns above 2,800 ft. |
| ALT | Beam range projected along the local vertical, less the distance from the centre of mass to the footpads. This approximates clearance over a tangent plane. Sloping terrain can give a different result from height directly under Eagle. |
| RATE | Surface-relative vertical speed in ft/s. Positive is up. The amber lines bracket the current value. DIV gives the minor graduation on each tape. Tape spacing changes independently of radar range scale. |
| HORIZ VEL | The horizontal needle moves up for forward motion. The vertical needle moves right for motion to the right. FWD and RGT give signed rates. Both axes share the indicated full scale of 10, 50, 200, 1,000 or 6,000 ft/s. |
| LR OFF | Check the LDG RDR breaker on Panel 3. After a power cycle, velocity can return after 20 s and altitude after 22 s if the beams are in range. |
| P64 | The LGC provides the N64 landing point angle and remaining redesignation time, displayed up to 99 s. In AUTO, use the hand controller to move the target. The gold window chevron follows the unrounded angle while it lies on the 0°–65° scale. |
| P66 | DES RATE changes the commanded vertical speed by 1 ft/s per click. SET and the blue index show that command. The index stops at the tape edge. A radar outage removes measured speed while the LGC can still supply SET. |

![Probe contact while the vehicle is still descending](images/eagle_contact.png)

Blue CONTACT repeats the existing probe signal. At touchdown the
radar stops returning data and the instrument reads LANDED. The probes
remain in contact. The instrument uses Eagle's electrical bus and the
PANEL selector. The radar and the computer have independent validity
checks. The tape and cross-pointer inputs come from measured radar
returns even if the crew has not enabled navigation updates.

### Replaying a powered descent

Run the [landing exercise](../tools/landing_review.gd) in an imported
Godot 4.4.1 source checkout. Use a new output directory for each flight.
The first command uses the test pilot's hand-controller and rate-switch
inputs. It records eight save files from P63 through P68 and a separate
`landing.json` telemetry log. The second command uses a display to
render the saved moments at both stations, plus a separate LDG RDR
breaker check at low altitude.

```sh
godot --headless --path . tools/landing_review.tscn -- --out-dir=/tmp/eagle17
godot --path . --disable-render-loop --fixed-fps 60 --resolution 1600x900 \
  --rendering-driver opengl3 --rendering-method gl_compatibility \
  --audio-driver Dummy tools/landing_review.tscn -- --out-dir=/tmp/eagle17 --replay
```

Use `--replay=approach` for a single checkpoint. To fly a save, copy its
JSON file into `user://saves/` and open SAVES from the flight menu.
The recorded pilot inputs stop at the checkpoint. Pause with P if you
need to inspect the controls before continuing. Older saves without radar
measurements start with invalid flags until the next radar step.

### Surface and touchdown

![Eagle and its long shadow after landing, seen from the sunlit side](images/eagle_shadow.png)

Start **Lunar surface** for a daylight inspection. On desktop, use **C**
to cycle to chase view and right-drag around Eagle. Below 300 m the
camera orbits 11.8 m from the centre of mass. Look for the four
telescoping legs, three folded probes, ladder, porch and descent engine.
On liftoff the legs and descent engine stay at the landing site.

![A sheet of dust under Eagle at probe contact, before touchdown](images/eagle_probe.png)

From a powered approach, watch the shadow move across the ground as
the distance to the surface decreases. Sun direction, eclipse, height
and attitude determine the projection. Small craters and stones
stay in Moon-fixed coordinates as you change views. The rocks have
geometry and cast local shadows. Smaller craters use shading. The
radar and gear still use the mission height maps.

Below 45 m of footpad clearance, descent thrust raises a shallow
sheet of dust. Look for streaks sweeping outward and a loss of contrast
behind the landing scale. Pause to freeze both the motion and the gear.
The contact light comes on before the pads reach the ground. At impact
the simulator records the remaining descent thrust. The dust fades
over 0.85 s, with no exhaust sheet for an unpowered touchdown.

![The commander's view in P68 after the dust clears](images/eagle_landed.png)

The landing legs settle according to the recorded vertical speed at
touchdown. In the example Apollo 11 flight the pads touched 2.10 s after
the contact light. A 0.780 m/s descent gave 8.7 cm of compression over
0.22 s. The viewpoint remains under player control as the terrain rises
relative to the cabin. The model assumes constant deceleration of
3.5 m/s² up to 36 cm of travel. A separate allowance of up to 60 cm per
pad fits local slopes. These are visual estimates, as are the exterior
dimensions, projected silhouette, soil detail and dust. They do not
predict stability, rock strikes, damage or dust transport.

![Earth through Eagle's overhead docking window](images/eagle_earth.png)

In the landed **CDR** cabin, press **U** to lean toward the overhead
docking window. Shift-scroll to magnify, then press **U**, **Z** or
**Esc** to return. This points at the same Earth already in the scene.
The lean requires a clear centreline within 50 cm of the design eye.
In a headset, look up and move naturally. On this flight the centreline
passes about 15 cm inboard and 41 cm aft of the commander.

To reproduce these frames from the eight checkpoints above, run the
[surface review](../tools/surface_review.gd) with a renderer.

```sh
godot --path . --disable-render-loop --fixed-fps 60 --resolution 1600x900 \
  --rendering-driver opengl3 --rendering-method gl_compatibility \
  --audio-driver Dummy tools/surface_review.tscn -- \
  --saves=/tmp/eagle17 --out-dir=/tmp/eagle18
```

Add `--movie` after the output path for a sequence of 91 PNGs from probe
contact at 25 frames per second. Each frame advances two physics ticks.
Use a separate directory for the sequence.

### Ascent and rendezvous

![Eagle lifting clear of its descent stage at Tranquility Base](images/eagle_liftoff.png)

In **Lunar ascent**, follow the P12 checklist. Press **C** to cycle to
chase view. At staging the landing gear stays on the Moon. The camera
pulls back as the ascent engine lifts the cabin away. Watch the two
shadows separate. In this flight the first thrust came 4.72 seconds
after staging. The image shows Eagle 1.70 seconds into the burn.

The save retains the stage's Moon-fixed position, attitude and touchdown
data. It draws on the close terrain grid within 600 m of the site.
An airborne abort or an older save without the pose leaves no landmark.
Exhaust, dust and shadows are visual approximations.

![Rendezvous radar tracking Columbia before the CSI burn](images/eagle_radar.png)

After staging the landing instruments at both stations show rendezvous
radar data. The example above reads 163.0 nmi with range decreasing at
107 ft/s. The tapes use feet below 10,000 ft. A negative rate means the
vehicles are closing. Watch signal strength, shaft and trunnion angles
during acquisition. Loss of valid tracking blanks the range and rate.
Radar noise and delay can be significant at close range.

![Columbia in the commander's forward window at stationkeeping](images/eagle_acquisition.png)

At stationkeeping, use **L** to fly Eagle if necessary. Select the
**CDR** cabin. **B** aims once at Columbia at 5× if its bearing passes
through that window. The Moon can block the view. Shift-scroll changes
magnification. **B**, **Z** or **Esc** returns to the previous view.
The spacecraft continues to drift with its actual relative motion.

![Columbia's raised target in the overhead sight at a one-metre gap](images/eagle_docking.png)

Once Eagle turns its docking axis toward Columbia, the radar may lose
track. Within 2 nmi, press **U** to look through the overhead alignment
sight at 1.85×. In a headset, move about 16 cm inboard and 12 cm aft
of the commander's design eye and look up along Eagle's +X axis.
Use the panel light control to set the brightness of the 2.5° and 5°
rings. Centre the small raised target on Columbia's cone. The docking
probe itself sits well above the crosshair when correctly indexed.
Roll changes where the target falls in the window. The sight leaves
all vehicle control to the crew.

Inside 100 m, a training display shows axial gap, closing speed and
alignment from the simulated ports. Here **positive** speed means
closing. Check for offset, drift, rotation and excessive speed before
contact. **Authentic** hides this display. The sight mounting, target
geometry, tape scales and automatic selection are simulator estimates.
After capture, switch to chase view and press **U** to watch the
probe retract. The crew can open the tunnel after hard dock and
pressure equalization.

#### Replay a flight

The [test crew](../tools/rendezvous_flight.gd) flies from the Apollo 11
ascent start through the coelliptic burns and docking. In an imported
Godot 4.4.1 checkout, record 20 simulator saves and `flight.json`,
then run the [camera review](../tools/rendezvous_review.gd) with a display.

```sh
APOLLO_REVIEW_DIR=/tmp/eagle19 godot --headless --path . \
  -s addons/gut/gut_cmdln.gd -gdir= -gtest=res://tools/rendezvous_flight.gd -gexit
godot --path . --disable-render-loop --fixed-fps 60 --resolution 1600x900 \
  --rendering-driver opengl3 --rendering-method gl_compatibility \
  --audio-driver Dummy tools/rendezvous_review.tscn -- \
  --saves=/tmp/eagle19 --out-dir=/tmp/views19
```

Add `--only=clear,csi,station,probe` to render just the four moments
above. Use a separate output directory for each movie option.

- `--movie` renders 126 frames from ignition at 25 frames per second.
- `--movie=approach` resumes the flight at `final`, flies the last four
  metres and checks capture. It takes five frames per second of coast
  between hand-controller corrections. Play at 25 fps for about 5× speed.

In `flight.json`, `range_m` is distance between ports and `closing_mps`
is the approach component along Columbia's axis. Read `contact` for
the actual instant of capture. Radar measurements require `radar_lock`.
Each save resumes under player control.

### Docked transfer

![The twelve latches around Columbia's docking ring](images/eagle_hard_dock.png)

This sequence starts when Eagle's **ascent stage** returns to Columbia.
Use **I** to open Crew Transfer from any desktop view. In the cabin,
**M** or the headset wrist menu opens the same controls. **BACK** gives
access to the normal menu. Use 1× for the passage. The controls show
latches, pressure in psi, both hatch positions and where the case is.

| Step | What to do | What to check |
| --- | --- | --- |
| Capture | Press **U** in chase view for the collar. | The probe draws the rings together. All 12 latches engage by 4.9 s after contact. |
| Equalize | Choose **EQUALIZE**. | Panel 12 charges the tunnel from the LM. At 4.90 psi the differential is within 0.10 psi of cabin pressure. |
| Open | Choose **OPEN CM**, then **OPEN LM**. | Each hatch takes 1.6 s. The valve returns to differential. **U** in the cabin or **INSPECT** looks down the bore. |
| Enter Eagle | Choose **TO LM** or press **L** in the cabin. | The crossing takes 7 s. Flight control stays with Columbia. In a headset you stay seated until arrival. |
| Transfer the case | Inspect the engine cover and choose **SAMPLES**. | In 5 s the case passes through both rings to the rack in Columbia. The indicator changes from LM through TRANSIT to CM. |
| Return | Choose **TO CM** or press **L**, then **CLOSE LM** and **CLOSE CM**. | The LM hatch cannot close behind someone still in Eagle. The overboard vent stays isolated while either hatch is open. |
| Release | Choose **VENT**. At Houston's GO, choose **JETTISON**, then **CONFIRM** within five seconds. | Both hatches must be shut with the crew back, the fill valve off and tunnel pressure at or below 0.10 psi. Inspect separation in chase view. |

![Looking from Columbia through both open hatches at Eagle's engine cover](images/eagle_transfer.png)

![The sample case in Columbia to the left of the tunnel](images/eagle_samples.png)

The case is available after a surface launch with a recorded descent
stage. It stays in the CM after jettison. Airborne staging and old
flights without a saved landing site have no case. The wrist menu
requires stowage when a case is present. The physical **LM JETT**
control retains manual authority over cargo. Both release paths and
undocking check the tunnel interlocks. Houston's GO is a crew cue.

![Columbia and Eagle 37 seconds after jettison](images/eagle_jettison.png)

The flight model combines momenta at contact. The subsequent ring
travel and latch sequence affect access to the tunnel. The pressure
model uses fixed 5 psi cabins and a 16 s tunnel time constant. The
geometry, door paths, crew and case times are estimates. Probe and
drogue removal, individual astronauts, case mass and gas consumption
are omitted. For two minutes after jettison the exterior view estimates
Eagle's drift at 0.52 m/s along the release axis. It does not propagate
a separate orbit for the discarded stage.

#### Replay the transfer

Use `ring.json` from the [rendezvous flight](#ascent-and-rendezvous).
The [transfer flight](../tools/transfer_flight.gd) follows the final
approach through capture, both crossings, Houston's GO and jettison.
It writes 20 playable saves plus `transfer.json` with the measurements.
Copy just the desired saves into `user://saves/` and choose **F1 → SAVES**.
Try `hard` for the whole procedure, `passage` for the open tunnel,
`aboard` for samples or `go` for release. Mid-motion saves resume in place.

```sh
APOLLO_REVIEW_DIR=/tmp/eagle19 APOLLO_TRANSFER_DIR=/tmp/eagle20 \
  godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tools/transfer_flight.gd -gexit
godot --path . --disable-render-loop --fixed-fps 60 --resolution 1600x900 \
  --rendering-driver opengl3 --rendering-method gl_compatibility \
  --audio-driver Dummy tools/transfer_review.tscn -- \
  --saves=/tmp/eagle20 --out-dir=/tmp/views20
```

Add `--only=capture,hard,passage,aboard,away` for a short review.
The `aboard` and `passing` views include additional camera angles.
Use `--movie` with a separate output directory for 176 frames from
the CM to the LM. Play at 25 fps. The [headset
checks](QUEST_STANDALONE.md#return-docking-and-crew-transfer) are open.

## Repeat the comparison

Use an imported Godot 4.4.1 checkout with a display. The CI
`compatibility-renders` artifact uses the same poses.

```sh
mkdir -p /tmp/columbia /tmp/eagle
godot --path . --resolution 1600x900 --rendering-driver opengl3 \
  --disable-render-loop --fixed-fps 60 \
  --rendering-method gl_compatibility --audio-driver Dummy \
  tools/screenshot.tscn -- --phase=lunar_orbit --view=2 --hud=0 \
  --yaw=-0.3 --pitch=-0.12 --out=/tmp/columbia/cabin.png \
  --cabin-set=/tmp/columbia
godot --path . --resolution 1600x900 --rendering-driver opengl3 \
  --disable-render-loop --fixed-fps 60 \
  --rendering-method gl_compatibility --audio-driver Dummy \
  tools/screenshot.tscn -- --phase=lunar_descent --view=2 --hud=0 \
  --yaw=-0.75 --pitch=-0.75 --out=/tmp/eagle/eagle.png \
  --eagle-set=/tmp/eagle
```

The [capture list](../tools/screenshot.gd) specifies seat, yaw and pitch
in radians and zoom. Apollo 11 stays in lunar orbit with V16 N62 on the
computer and the simulation clock frozen. The normal and raised guard
views change only the covers. The electrical and isolated shots compare
a closed and open FC 1 feed at the right couch. The resources and quantity
shots use the RCS selector. Compare window and coas for the alignment
sight. The rcs-select, ordeal, right, compressors and tunnel poses show
the wing and centre racks. The `sidewall-left`, `sidewall-right` and
`overhead` views show the window equipment, cable runs and handholds.
The `crew` shot looks aft from the console. Use `suit-hoses` for the right
seat and `bay-wiring` for the cord on the port rack. Compare `hatch-down` with
the museum photo and `footrests` with the scanned supports. Use `bay`
for the complete station and `navigation` for the DSKY and optics.
The `eyepieces` close-up temporarily aims at star 10 (Mirfak) and restores
the previous setting before the next view. Compare `fdai` with `fdai-lean`
for a 100 mm shift to the right, then inspect the meter covers in `volts`.
Use `port` and `starboard` for the side bays and add `-detail` to either
name for the lock and door hardware.
The checklist card is hidden for fixture and bay views. The `task` view
uses the commander close-up with the left utility lamp on and floods
at 20%. The `dim` view returns to the overview with the utility lamp
off and the floods at 20%. Both keep the same sunlight.

The `lighting` close-up shows both knobs. The final twelve poses are
controlled lighting comparisons. The capture tool changes the observer's
position at fixed radius, time and attitude, with the solar centre on
the limb for `limb` and two degrees below it for the others. These
are staged views, separate from a flown orbital sequence.

| Poses | FLOOD LIGHTS | INTEGRAL |
| --- | --- | --- |
| `dim`, `limb`, `night` | DIM | MED |
| `integral`, `blackout` | OFF | MED, OFF |
| `night-centre`, `night-crew`, `night-coas`, `night-volts`, `night-bay` | DIM | MED |
| `night-low`, `night-bright` | OFF | DIM, BRT |
| `night-task` | DIM plus left utility lamp | MED |

The `blackout` pose only turns off the two lighting controls. The
spacecraft remains powered.

For a single named pose, replace `--cabin-set=/tmp/columbia` with
`--shot=bay` and use `--out=/tmp/columbia/bay.png`. When using
`--disable-render-loop`, the capture tool primes the optics viewport
so that the recorded fields include the reticles and shaft angle.

For Eagle, inspect `eagle-power`, `eagle-dimmers` and `eagle-docking`
for the pilot's instruments, light selectors and overhead window.
With the descent start, the last four views move the frozen observer
behind the Moon at the same radius. In `eagle-shadow` both lights
are at MED. In `eagle-panel` only the panel lighting stays on.
In `eagle-dark` both are off and in `eagle-bright` both are at BRT.
These comparisons keep the LM powered. To check the landed view,
use `--phase=lunar_surface --yaw=-0.27 --pitch=-0.35` in the Eagle
command, set `--out=/tmp/eagle/eagle-surface.png` and omit `--eagle-set`.

### Regression checks

- [Ground](../tests/unit/test_lunar_ground.gd),
  [surface effects](../tests/unit/test_lm_surface.gd),
  [landing gear](../tests/unit/test_lm_gear.gd) and
  [Earth sightline](../tests/unit/test_earth_sightline.gd) check rock
  placement, sunlight, scale changes, probe motion, terrain fit, dust
  decay, save replay and desktop inspection. Use OpenGL for pixel checks.

- [Landing data](../tests/unit/test_lm_landing_data.gd),
  [instrument geometry](../tests/unit/test_lm_landing_display.gd),
  [radar](../tests/unit/test_landing_radar.gd) and
  [LGC outputs](../tests/unit/test_lgc_landing_outputs.gd) check beam
  acquisition, tilt, signs, scale changes, the P64 and P66 handoff,
  probe contact, loss of power and restored samples.

- `python3 tools/cabin_csv_check.py` checks row types, footprints,
  signal names and mission data.
- [Electrical](../tests/unit/test_cm_electrical.gd) and
  [resource tests](../tests/unit/test_cm_resources.gd) cover load transfer,
  lightning recovery, the oxygen leak, power loss, venting and saved flights.
  [Station checks](../tests/unit/test_cabin_stations.gd) check the light
  selector, panel instancing and all 161 CM touch targets. Run with a
  renderer for the instance transforms. [Eagle checks](../tests/unit/test_lm_detail.gd)
  cover key travel, instrument response, light settings, save compatibility
  and stereo window clearance.
- [Auxiliary systems](../tests/unit/test_cm_aux_panels.gd), [power controls](../tests/unit/test_cm_power_panels.gd)
  and [station audio](../tests/unit/test_cm_audio_panels.gd) cover the
  instrument supplies, jet routing, communications and circuit interactions.
- [Console alignment](../tests/unit/test_cm_console_alignment.gd) checks
  the installed slope and its support frame. [Window tests](../tests/unit/test_cm_window_alignment.gd)
  trace rays from both eyes through the glass and sight markings.
  [Hose and wiring tests](../tests/unit/test_cm_services.gd) check routing,
  fittings, leg and hand clearance and visibility of the controls.
- [Sidewall tests](../tests/unit/test_cm_sidewalls.gd) trace both ends of
  each wire and check the views through the windows and to the panels.
  [Finish](../tests/unit/test_cabin_finishes.gd) and [wear](../tests/unit/test_cm_wear.gd)
  tests check texture seams, material sharing, fasteners and clearances.
  [Rendering tests](../tests/unit/test_cm_rendering.gd) check the liner,
  print depth, ORDEAL dimmer, selector scales, key travel and handle motion. Run under OpenGL to
  verify the transforms sent to the renderer.
- [Backlight tests](../tests/unit/test_cm_backlight.gd) exercise the
  two supply branches, brownouts, independent dimmers and scale changes.
  [Space view tests](../tests/unit/test_space_view.gd) sample the solar
  disc across both horizons and check the return to chase or Eagle.
- [Glass tests](../tests/unit/test_cm_instrument_glass.gd) check lens
  clearance and powered lighting. Under OpenGL they sample the same
  points on the glass from two different eye positions. [Panel finish
  tests](../tests/unit/test_cm_panel_finish.gd) check the contact masks.
  [Lower bay tests](../tests/unit/test_cm_lower_bay.gd) check both fields
  and the three readouts from the centre and both eyes.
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
python3 -B -m unittest discover -s tests -p test_quest_cabin_check.py
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cm_console_alignment.gd,res://tests/unit/test_cm_window_alignment.gd,res://tests/unit/test_cm_services.gd -gexit
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cm_aux_panels.gd,res://tests/unit/test_cm_power_panels.gd,res://tests/unit/test_cm_audio_panels.gd -gexit
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cm_electrical.gd,res://tests/unit/test_cm_resources.gd,res://tests/unit/test_cabin_stations.gd,res://tests/unit/test_lm_detail.gd -gexit
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cockpit_layout.gd,res://tests/unit/test_cm_hardware.gd,res://tests/unit/test_cm_lettering.gd,res://tests/unit/test_cabin_instruments.gd -gexit
godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/scenarios/test_cabin_checklists.gd,res://tests/scenarios/test_cabin_mcc.gd -gexit
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
  --audio-driver Dummy -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cockpit_layout.gd -gunit_test_name=window -gexit
godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
  --audio-driver Dummy -s addons/gut/gut_cmdln.gd -gdir= \
  -gtest=res://tests/unit/test_cm_backlight.gd,res://tests/unit/test_cm_rendering.gd,res://tests/unit/test_cm_instrument_glass.gd,res://tests/unit/test_cm_panel_finish.gd,res://tests/unit/test_cm_sidewalls.gd,res://tests/unit/test_cabin_finishes.gd,res://tests/unit/test_cm_wear.gd -gexit
```

**Hardware acceptance remains open.** Follow [VR acceptance](VR_ACCEPTANCE.md)
and [the headset run procedure](HEADSET_RUN.md) to check fingertip reach,
legibility through the lenses, leaning clearance and Quest frame pacing.
A synthetic binocular baseline and desktop render cannot establish those results.
