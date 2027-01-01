# Measuring Columbia

The Smithsonian's [Apollo 11 command module](https://3d.si.edu/object/3d/command-module-apollo-11%3Ad8c63e8a-4ebc-11ea-b77f-2e728ce88125)
provides two useful kinds of evidence. Its exterior locates the recesses
around the pressure vessel. Its interior gives the angles between control
surfaces and the spacing of installed equipment. The two models use
different origins. The measurements below keep those frames separate.

The cabin uses a **61°** wing turn and **38 cm** tunnel radius. The three
couch centrelines at **−62, 0, +62 cm** also agree with the scanned foot
supports to within half a centimetre. The [interactive cabin](CABIN_FIDELITY.md)
has its own crew eyes, control positions and reach constraints. A survey
of the installed cabin would be needed to infer exact mounting coordinates
or clearances. The extra digits below help check a repeat run.

## Reproduce the measurements

The [reader](../tools/cm107_calibration.py) uses Python, NumPy and DracoPy
to decode the compressed surfaces. These are offline analysis dependencies.
Godot runs without them. From the repository root with Python 3.12 on Linux,
run the following commands.

```sh
work=$(mktemp -d)
python3 -m venv "$work/venv"
. "$work/venv/bin/activate"
python -m pip install numpy==2.3.5 DracoPy==2.2.0
python tools/cm107_calibration.py "$work/scan" --download
CM107_SCAN_DIR="$work/scan" python -m unittest discover -s tests -p test_cm107_calibration.py -v
```

The first command that reads a scan downloads about 21 MiB. A rerun with
`python tools/cm107_calibration.py "$work/scan"` uses only cached files and
writes JSON to standard output. Each file must match the SHA-256 digest
pinned in the reader. A differing file is left untouched. The unit tests
also run without the scans and skip the museum regression in that case.

* The [exterior package](https://3d-api.si.edu/content/document/3d_package:d8c6457e-4ebc-11ea-b77f-2e728ce88125/scene.svx.json)
  supplies `multi-mesh2-100k-2048_std_draco.glb`, the same file as
  [the browser simulator](../web/cm107/scripts/prepare-assets.mjs).
* The [interior package](https://3d-api.si.edu/content/document/3d_package:d8c63e8a-4ebc-11ea-b77f-2e728ce88125/scene.svx.json)
  supplies the **High** Web3D derivatives of Hull, Panel and Seats.
  Its scene and models specify centimetres. All three have the same
  translation under the Interior node, so relative distances are preserved
  in their local coordinates. For visual context the viewer also displays
  Graffiti, a separate surface that fills gaps around the navigation station.

## Exterior openings

The [web viewer](../web/cm107/src/scene.js) scales the larger transverse
span to [391.2 cm](../web/cm107/src/parameters.js). After this scale the
decoded mesh spans 389.53 × 391.20 cm transversely and **273.41 cm**
axially. The separate 271.8 cm body-height parameter is not used here.
These extents include details retained in the simplified surface.

In the exterior mesh's stored coordinates, +Z points aft and +Y points
toward the hatch. Axial station increases from the furthest aft vertex
toward the apex. Azimuth uses [CmCabin](../src/cabin/cm_cabin.gd)'s
convention, with zero to the crew's right, −90° overhead and −180° to
the left. The radial axis passes through the mesh's original X,Y origin.

| Outer shell feature | Mean station | Mean azimuth | Sampled station range | Sampled azimuth range |
| --- | ---: | ---: | ---: | ---: |
| Left side | 138.9 cm | −150.4° | 127–151 cm | −156° to −144.5° |
| Left rendezvous | 176.4 cm | −122.8° | 155–193 cm | −130° to −117° |
| Side hatch opening | 156.5 cm | −90.0° | 125–188 cm | −110° to −70° |
| Right rendezvous | 176.1 cm | −57.2° | 155–192 cm | −63° to −50° |
| Right side | 138.4 cm | −29.8° | 126–151 cm | −35.5° to −24° |

The reader slices triangles every centimetre from 110 through 200 cm.
At each slice it finds the outermost intersection every half degree.
It takes the median radius of two strips beyond the windows, at 15–20.5°
and 159.5–165.5° above the right horizontal. Within each feature's sector
it averages the grid positions recessed by more than 2 cm below this local
reference. Missing intersections count as open space. These are grid
means, so the taper of each opening affects the reported centre.

The threshold, surface simplification and retained bevels affect the
extents. For example, changing the threshold from 2 to 1.5 cm moves
the right rendezvous mean from 176.1 to about 176.5 cm. The scan shows
the large hatch opening with the door absent. It cannot establish the
hatch window's centre, pane shape or pressure-seal depth. Use the
[News Reference and handbook](CABIN_FIDELITY.md#windows-hatch-and-crew-equipment)
for the window envelopes and hatch construction.

## Interior measurements

Look forward from the couches. In this scan **X** increases toward crew
right, **Y** toward the docking tunnel and **Z** toward the crew's heads.
For relative displacements in Godot body axes use
`(ΔY, ΔX, −ΔZ) / 100` metres. The numerical procedure merges identical
positions split by texture seams. It makes no use of the viewer's
annotation pins, which describe regions and can be offset from the hardware.

| Feature | Measured geometry | How to interpret it |
| --- | --- | --- |
| Main console | Y ≈ 195.55 + 0.30034 Z cm | The top recedes about 16.72° from a transverse face. |
| Left wing | −X ≈ 218.49 − 0.56185 Y cm | Turns 60.67° toward the commander. |
| Right wing | X ≈ 217.92 − 0.55752 Y cm | Turns 60.86° toward the lunar module pilot. |
| Three foot supports | Median X = −62.41, +0.06, +62.40 cm | Centre spacing is about 62 cm. Each central 90% of samples spans about 31 cm. |
| Docking tunnel | Median radius 37.92 cm | The 5th and 95th percentiles are 37.36 and 38.83 cm. |
| Lower bay eyepieces | Median XYZ = (−8.12, 215.55, −69.89) and (+15.50, 216.20, −69.49) cm | Lateral spacing is about 24 cm. The eyepieces protrude from a rounded, gold-toned plate. |

For the console, the reader fits a straight line through equal-weight
medians in 2 cm slices. This reduces the influence of knobs and toggles.
The main fit uses vertices within 85 cm of centre, Y between 190 and
230 cm, and slice centres at Z = 22, 24, …, 78 cm. Wing slices run from
Y = 162 through 202 cm, with |X| above 98 cm and Z between 25 and 47 cm.
The root mean square residuals of the three fits are 0.32, 0.29 and
0.32 cm respectively. These measure scatter among the medians. They
cannot account for systematic errors in a museum mesh.

The other estimates use isolated regions. Foot supports use Y = 154–199 cm
and Z = −45 to −28 cm, with separate 50 cm bands around X = −65, 0 and
+65 cm. The tunnel estimate uses the distance to the Y axis between
Y = 261 and 277 cm. The two optics samples come from 20 cm bands around
X = −9 and +14 cm, Y = 205–227 cm and Z = −72 to −10 cm. A median of
surface samples only approximates an optical axis. In the simulator the
two bases sit 22 cm apart on the existing LEB122 mounting plate. The
difference from the 23.62 cm lateral sample spacing leaves space for the
nearby controls. Both tubes point toward the nominal navigator eye, so the
spacing narrows at the lips. The 70 mm clear diameters and lip contours
are estimates.

On the interior Hull and Graffiti meshes, compare the two doors aft of
the side windows. The port assembly has a perforated strip and a central
lock. The starboard assembly has a stepped edge and dark placards. The
model uses these differences to distinguish the stations. The lettering,
latch mechanisms and mounting depths are estimates.

For a visual check, inspect Seats looking from +Y toward −Y with +Z up.
The three cream slings, dark arched supports, ochre restraints and pale
hoses are distinguishable. To inspect the lower bay, hide Seats and Panel
and look down from +Z with +Y up. The lower DSKY sits to the viewer's
right of the paired optics. Folded fabrics, hose routes and the condition
of the displayed spacecraft are evidence of its preserved configuration.
They do not determine how the crew arranged loose equipment in flight.

## Installation in the simulator

The front panel fit gives an inclination of atan(0.30034) = 16.72°.
In the [cabin model](../src/cabin/cm_cabin.gd) this is a rotation about
the crew's left-to-right axis through the original outer panel centres
at body X = 1.35 m, Z = −0.30 m. It moves the upper edge forward.
After rotation the whole front assembly moves 24 mm toward the crew
to keep the upper row within the simulator's reach limit. That adjustment
is a design choice. The wings retain their own 61° turn and the lower
equipment bay keeps its own mounting plane.

For the windows, apply the exterior **azimuths** and estimate the
**axial offsets** inside the cabin separately. Mirror the two side
recesses about the overhead centreline and round to 29.7° above the
horizontal on each side. The rendezvous pair lies 32.8° to either side
of that centreline. The following axial estimates use the interior
Hull model in its own coordinate system.

| Opening | Interior Y estimate | Body X used | Body azimuths |
| --- | ---: | ---: | --- |
| Side windows | 179 cm | 1.04 m | −150.3°, −29.7° |
| Rendezvous windows | 201 cm | 1.26 m | −122.8°, −57.2° |
| Hatch | 186 cm | 1.11 m | −90° |

To check the estimates visually, look along X with Z up. At Z around
70 cm, the side seals extend from roughly Y = 166 to 192 cm. Looking
along Z, the ochre rims of the triangular windows lie around Y = 192
to 210 cm for |X| between 48 and 85 cm. At the shoulders of the empty
hatch opening, |X| around 30–35 cm, the edges lie near Y = 169 and
203–204 cm. The position of the round glass within the missing door
remains an estimate. These are manual readings. The automated reader
reports the exterior recesses and panel fits.

Taking the scan face at Z ≈ 48 cm gives Y ≈ 210 cm. Subtract 75 cm
to place this reference at the original 135 cm panel station. Apply
that translation to the three interior readings. The subsequent reach
adjustment only moves the console. Neither translation registers the
outer heat shield to the inner vessel.

The apertures, overhead lining and sidewall fittings share the updated
shell cuts. The triangular recess follows the sightline from the design
eye. Each optical sight aims 38 mm aft and 10 mm outboard of the socket
centre, toward the broad part of the triangle. These are simulator
clearances for a finite-distance reticle. The [stereo checks](../tests/unit/test_cm_window_alignment.gd)
use eye positions 64 mm apart, with the checklist in place.
