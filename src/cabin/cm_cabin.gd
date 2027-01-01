## The CM cabin (docs/ROADMAP.md, slice 2c): the pressure vessel
## with its five windows, the three couches, the hand controllers, the
## fourteen panels of the main display console, and the lower equipment bay's
## guidance and navigation panel beyond the couches' feet, with the optics'
## eyepieces, their switches and the second DSKY (slice 4c), which
## CockpitLayout fills from the tables in data/cockpit/.
##
## Built in body axes (+X toward the apex, +Y right, +Z toward the crew's
## feet) with x = 0 at the heat-shield base, as in the space view's CSM
## model. The node's own basis is Frames.BODY_TO_GODOT, so at the render
## origin it sits where the space view draws the CM. Panel assignments are
## based on AOH Vol 1 §3. Console and station dimensions are
## [estimated]. For the sourced window and hatch dimensions and layout
## assumptions see docs/CABIN_FIDELITY.md.
class_name CmCabin
extends Cabin

const Console := preload("res://src/cabin/cm_console.gd")
const TransferTunnel := preload("res://src/cabin/transfer_tunnel.gd")
const Glass := preload("res://src/cabin/cm_instrument_glass.gd")

## Commander's (left couch) design eye point, m.
const EYE_CDR := Vector3(0.75, -0.62, -0.30)
## Centre couch design eye point, m: the command module pilot's seat for
## launch and entry, and where the main DSKY is straight ahead.
const EYE_CMP := Vector3(0.75, 0.0, -0.30)
## Right couch design eye point, m: the lunar module pilot's station. The
## couches run CDR-CMP-LMP left to right (AOH Vol 1 §3; TN D-7440).
const EYE_LMP := Vector3(0.75, 0.62, -0.30)
## At the lower equipment bay, m: the command module pilot beyond the
## couches' feet, head toward the apex, facing the navigation panel, away
## from the couch.
const EYE_LEB := Vector3(1.05, 0.0, 0.72)
## Where the player can be.
const SEATS := {"CDR": EYE_CDR, "CMP": EYE_CMP, "LEB": EYE_LEB, "LMP": EYE_LMP}
## Axes of a panel face and of the player anchor, in body axes: +X to the
## crew's right, +Y the crew's up (body -Z), +Z toward the crew (body -X).
const FACE_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0))
## The same at the lower equipment bay: the right is body +Y, the up body
## +X (the apex) and toward the crew body -Z.
const LEB_BASIS := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
## Main console installation. The old upright drawings still define all
## local dimensions. Incline the front assembly about its mid-height line
## and bring that line 24 mm toward the crew to keep the top row in reach.
## The independent wing and LEB reference planes stay in body coordinates.
const CONSOLE_RAKE_DEG := 16.72
const CONSOLE_PIVOT := Vector3(1.35, 0, -0.30)
const CONSOLE_OFFSET := Vector3(-0.024, 0, 0)
const FRONT := ["MDC1", "MDC2", "MDC3", "MDC10", "MDC12", "MDC15", "MDC16"]
## Main display console: drawing centre (m, body) and face size (m).
## MDC1/MDC2/MDC3 are AOH Main Display Console Panels 1/2/3 (left/centre/
## right as the crew sees them; AOH Vol 1 §3 p. 3-2). The real MDC is a
## ~2.1 x 0.91 m crescent of 14 subpanels (Panels 1-10, 12, 13, 15, 16);
## each has live controls. See AUX below for the smaller mounts.
## Main display console, plus the lower-equipment-bay navigation panel carrying
## the optics, the DSKY and the third master alarm (AOH C&W §2.10: the MASTER
## ALARM switchlight on LEB-122; the bay's nav station is the same physical
## panel). Face centre (m, body) and face size (m). LEB-122's coordinates
## are [estimated]: the bay sits below the MDC, forward of the couches, where
## the navigator works the optics; panel identity, type and bay are sourced.
const PANELS := {
	"MDC1": {"centre": Vector3(1.35, -0.66, -0.30), "size": Vector2(0.60, 0.50)},
	"MDC2": {"centre": Vector3(1.37, 0.0, -0.30), "size": Vector2(0.62, 0.56)},
	"MDC3": {"centre": Vector3(1.35, 0.66, -0.30), "size": Vector2(0.60, 0.50)},
	"LEB122": {"centre": Vector3(1.05, 0.0, 1.20), "size": Vector2(0.55, 0.45)},
}
## AOH Fig 3-1 foldout, sheets 1 and 2, pp. 3-299 through 3-302.
## Positions and size in metres. Yaw turns the wings toward their couch.
## Panel 13 is the commander's ORDEAL. Panel 12 adjoins the centre audio rack.
## Rounded mean of the two scan fits, see docs/CM107_CALIBRATION.md.
const WING_DEG := 61.0
const AUX := {
	"MDC9": {"seat": "CDR", "centre": Vector3(1.268, -0.984, -0.46), "size": Vector2(0.165, 0.173), "yaw": WING_DEG},
	"MDC8": {"seat": "CDR", "centre": Vector3(1.186, -1.030, -0.215), "size": Vector2(0.372, 0.310), "yaw": WING_DEG},
	"MDC7": {"seat": "CDR", "centre": Vector3(1.179, -1.025, 0.024), "size": Vector2(0.304, 0.156), "yaw": WING_DEG},
	"MDC13": {"seat": "CDR", "centre": Vector3(1.078, -1.090, -0.46), "size": Vector2(0.250, 0.168), "yaw": WING_DEG},
	"MDC15": {"seat": "CDR", "centre": Vector3(1.324, -0.846, -0.517), "size": Vector2(0.170, 0.092)},
	"MDC12": {"seat": "CMP", "centre": Vector3(1.323, -0.184, 0.080), "size": Vector2(0.146, 0.190), "pitch": -31},
	"MDC10": {"seat": "CMP", "centre": Vector3(1.323, 0, 0.080), "size": Vector2(0.205, 0.190), "pitch": -31},
	"MDC4": {"seat": "LMP", "centre": Vector3(1.179, 1.025, 0.024), "size": Vector2(0.304, 0.156), "yaw": -WING_DEG},
	"MDC5": {"seat": "LMP", "centre": Vector3(1.186, 1.030, -0.215), "size": Vector2(0.372, 0.310), "yaw": -WING_DEG},
	"MDC6": {"seat": "LMP", "centre": Vector3(1.268, 0.984, -0.46), "size": Vector2(0.165, 0.173), "yaw": -WING_DEG},
	"MDC16": {"seat": "LMP", "centre": Vector3(1.324, 0.846, -0.517), "size": Vector2(0.170, 0.092)},
}
## Pressure vessel: inner radius VESSEL_R0 - VESSEL_SLOPE * x between the
## aft and forward bulkheads, then the tunnel to the docking ring.
## VESSEL_R0 is ~3.7 m inner diameter at the base, the working
## estimate derived from the wall stack (see the cabin research notes).
const VESSEL_R0 := 1.85
const VESSEL_SLOPE := 0.46
const AFT_X := 0.25
const FORWARD_X := 2.3
## Rounded scan radius, see docs/CM107_CALIBRATION.md.
const TUNNEL_R := 0.38
const TUNNEL_X := TransferTunnel.RING_X
## Window openings in the wall: axial extent (m) and the angle about +X of
## their centre (deg; 0 is +Y, the crew's right, and -90 is -Z, the crew's
## up), with their angular half width. The five crew windows (AOH §2.12.4.1.1):
## side 1/5 (square), rendezvous 2/4 (triangular), hatch 3. The left
## rendezvous window serves the commander (AOH §2.12.4.1.5).
## Azimuths are mirrored means of Columbia's exterior recesses, see
## docs/CM107_CALIBRATION.md. Axial stations are [estimated] from the
## interior at Y ≈ 179, 201 and 186 cm, relative to the main panel at
## Y ≈ 210 cm here mounted at 135 cm. The hatch is absent in the scan.
const WINDOWS := {
	"LeftRendezvous": {"x": Vector2(1.06, 1.46), "phi_deg": -122.8, "half_deg": 8.0},
	"RightRendezvous": {"x": Vector2(1.06, 1.46), "phi_deg": -57.2, "half_deg": 8.0},
	"LeftSide": {"x": Vector2(0.84, 1.24), "phi_deg": -150.3, "half_deg": 7.5},
	"RightSide": {"x": Vector2(0.84, 1.24), "phi_deg": -29.7, "half_deg": 7.5},
	"Hatch": {"x": Vector2(0.935, 1.285), "phi_deg": -90.0, "half_deg": 7.5},
}
## How far the desktop rig's pointer reaches from the commander's eye (m):
## the whole console, including the right-hand panel the commander can't
## touch from the couch.
const CLICK_RANGE := 2.0
## Centre of the checklist card, by the commander's left shoulder, 0.5 m
## from the eye (body, m).
## Lift it clear of ORDEAL and the audio rack at all stations.
const CARD_CENTRE := EYE_CDR + Vector3(0.03, -0.235, -0.458)
## Couch centrelines, y (m): commander, centre, right.
const COUCH_Y := [-0.62, 0.0, 0.62]
## Facets every 2.5 degrees, split axially at the window edges.
const AROUND_STEPS := 144

var transfer := TransferTunnel.new(false, FORWARD_X, TUNNEL_R)
var _lighting := preload("res://src/cabin/cm_lighting.gd").new()


func _init() -> void:
	name = "CmCabin"
	basis = Frames.BODY_TO_GODOT
	_build_vessel()
	_build_window_reveals()
	preload("res://src/cabin/cm_overhead.gd").new().build(self)
	_build_couches()
	preload("res://src/cabin/cm_services.gd").new().build(self)
	_build_panels()
	Console.new().build(self)
	_build_lights()
	_build_anchor()


## A cabin with the shipped layout built onto its panels. Layout errors are
## reported and the rows that can be built still are.
static func create() -> CmCabin:
	var cabin := CmCabin.new()
	var layout := CockpitLayout.load_default()
	if not layout.validate():
		for e in layout.errors:
			push_error("controls.csv: " + e)
	cabin.items = layout.build(cabin)
	preload("res://src/cabin/cm_panel_finish.gd").build(cabin)
	Glass.build(cabin)
	return cabin


## Apply the same rigid transform to the hardware, control areas,
## lighting hoods and structural supports. Positive body Z is down.
static func console_installation() -> Transform3D:
	var turn := Basis(Vector3.UP, -deg_to_rad(CONSOLE_RAKE_DEG))
	return Transform3D(turn, CONSOLE_PIVOT + CONSOLE_OFFSET - turn * CONSOLE_PIVOT)


## Installed panel reference planes in body axes.
func panels() -> Dictionary:
	var all := PANELS.merged(AUX)
	var installation := console_installation()
	for key in all:
		var p: Dictionary = all[key]
		var axes := LEB_BASIS if key == "LEB122" else FACE_BASIS
		axes *= Basis(Vector3.UP, deg_to_rad(p.get("yaw", 0))) * Basis(Vector3.RIGHT, deg_to_rad(p.get("pitch", 0)))
		var pose := Transform3D(axes, p.centre)
		if key in FRONT:
			pose = installation * pose
		all[key] = p.merged({"basis": pose.basis, "centre": pose.origin}, true)
	return all


func _build_plate(mount: Node3D, size: Vector2) -> void:
	if AUX.has(str(mount.name)):
		return # Console builds the entire enclosure as one surface.
	if Console.OUTLINES.has(str(mount.name)):
		Console.plate(mount)
	else:
		super._build_plate(mount, size)


func seats() -> Dictionary:
	return SEATS


func eye_basis() -> Basis:
	return FACE_BASIS


func seat_basis(seat_name: String) -> Basis:
	return LEB_BASIS if seat_name == "LEB" else FACE_BASIS


## By the seat's left shoulder: the card keeps its place from the eye as
## the seat moves, and at the lower equipment bay it turns with the eye.
func card_centre(seat_name: String) -> Vector3:
	var off := FACE_BASIS.inverse() * (CARD_CENTRE - EYE_CDR)
	return SEATS[seat_name] + seat_basis(seat_name) * off


## The inner wall radius at station x.
static func wall_radius(x: float) -> float:
	return VESSEL_R0 - VESSEL_SLOPE * x


## Rectangular socket for each window insert. The insert closes the
## corners around the triangular, round and rounded-square apertures.
static func window_at(x: float, phi_deg: float) -> String:
	for w in WINDOWS:
		var win: Dictionary = WINDOWS[w]
		var ext: Vector2 = win["x"]
		if x > ext.x and x < ext.y and absf(wrapf(phi_deg - float(win["phi_deg"]), -180.0, 180.0)) < float(win["half_deg"]):
			return w
	return ""


func _build_vessel() -> void:
	var wall := CabinMaterials.get_material("wall")
	var bulkhead := CabinMaterials.get_material("bulkhead")
	var r_aft := wall_radius(AFT_X)
	var r_fwd := wall_radius(FORWARD_X)
	# A generator of the cone is straight. Split it only at the
	# window stations, sharing every ring across adjacent spans.
	var cuts := [AFT_X, FORWARD_X]
	for window: Dictionary in WINDOWS.values():
		for edge: float in [window.x.x, window.x.y]:
			if not cuts.has(edge):
				cuts.append(edge)
	cuts.sort()
	var profile: Array[Vector2] = []
	for x: float in cuts:
		profile.append(Vector2(x, wall_radius(x)))
	var aft := Vector2(AFT_X, r_aft)
	var forward := Vector2(FORWARD_X, r_fwd)
	var tunnel := Vector2(FORWARD_X, TUNNEL_R)
	var ring := Vector2(TUNNEL_X, TUNNEL_R)
	_revolve("AftBulkhead", [Vector2(AFT_X, 0), aft], bulkhead)
	_revolve("Wall", profile, wall, true)
	_revolve("ForwardBulkhead", [forward, tunnel], bulkhead)
	_revolve("Tunnel", [tunnel, ring], bulkhead)
	add_child(transfer)


func _build_window_reveals() -> void:
	for window_name in WINDOWS:
		preload("res://src/cabin/cm_window.gd").new().build(self, window_name)


## Side access hatch frame and skin share the same rounded perimeter.
## Apollo Command Module News Reference p. 45 gives about 29 by 34 in.
## Height follows the shell generator, width is a chord. The coordinate
## choice, location and corner radius are [estimated].
static func hatch_rim(ray: Vector2, depth: float) -> Vector3:
	var uv := ray / pow(pow(ray.x, 6) + pow(ray.y, 6), 1.0 / 6.0)
	var centre := window_point("Hatch", Vector2.ZERO)
	var x := centre.x + uv.x * (14.5 * 0.0254) / sqrt(1.0 + VESSEL_SLOPE * VESSEL_SLOPE)
	var y := uv.y * (17.0 * 0.0254)
	var radius := wall_radius(x) + depth
	return Vector3(x, y, -sqrt(radius * radius - y * y))


## A point on a window loop. uv runs -1..1 around the socket, margin
## expands it in metres, and depth is radial (positive out of the cabin).
static func window_point(window_name: String, uv: Vector2, margin: float = 0.0, depth: float = 0.0) -> Vector3:
	var w: Dictionary = WINDOWS[window_name]
	var ext: Vector2 = w["x"]
	var centre_x := (ext.x + ext.y) * 0.5
	var x := centre_x + uv.x * ((ext.y - ext.x) * 0.5 + margin)
	var phi := deg_to_rad(float(w["phi_deg"])) + uv.y * (deg_to_rad(float(w["half_deg"])) + margin / wall_radius(centre_x))
	return Vector3(x, 0, 0) + Vector3(0, cos(phi), sin(phi)) * (wall_radius(x) + depth)


## A surface of revolution about +X between profile points (x, r), cut
## where the windows are when [param cut].
func _revolve(node_name: String, profile: Array[Vector2], mat: Material, cut := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Insert the actual socket edges into the nominal 2.5° facets.
	# Rounding to a facet would intrude into the recess or leave a gap.
	var angles: Array[float] = []
	for j in AROUND_STEPS + 1:
		angles.append(-180.0 + j * (360.0 / AROUND_STEPS))
	if cut:
		for window: Dictionary in WINDOWS.values():
			for side in [-1, 1]:
				var edge: float = window.phi_deg + side * window.half_deg
				if not angles.has(edge):
					angles.append(edge)
		angles.sort()
	for i in profile.size() - 1:
		var p0 := profile[i]
		var p1 := profile[i + 1]
		for j in angles.size() - 1:
			var f0 := angles[j]
			var f1 := angles[j + 1]
			if cut and window_at((p0.x + p1.x) * 0.5, (f0 + f1) * 0.5) != "":
				continue
			var q := [_ring(p0, f0), _ring(p0, f1), _ring(p1, f1), _ring(p1, f0)]
			# A ring of radius 0 is the centre of a disc: one triangle there.
			var tris := []
			if p0.y > 1e-6:
				tris.append_array([0, 1, 2])
			if p1.y > 1e-6:
				tris.append_array([0, 2, 3])
			for k in tris:
				st.add_vertex(q[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	# Both faces cast: with the default setting the shell let the Sun
	# through onto the far side of its own interior.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(mi)


static func _ring(p: Vector2, phi_deg: float) -> Vector3:
	var f := deg_to_rad(phi_deg)
	return Vector3(p.x, p.y * cos(f), p.y * sin(f))


func _build_couches() -> void:
	preload("res://src/cabin/cm_crew.gd").new().build(self)


func _build_lights() -> void:
	_lighting.build(self)
	_build_sight("Left", EYE_CDR)
	_build_sight("Right", EYE_LMP)
	_update_floods(null)


## COAS proxy at finite distance. The reticle is fixed to the spacecraft
## and aligned from the associated design eye. Aim 38 mm aft of the
## socket centre and 10 mm outboard to clear the taper for both eyes.
func _build_sight(side: String, eye: Vector3) -> void:
	var centre := window_point(side + "Rendezvous", Vector2.ZERO)
	var radial := Vector3(0, centre.y, centre.z).normalized()
	var along := (Vector3.RIGHT - radial * VESSEL_SLOPE).normalized()
	var across := Vector3.RIGHT.cross(radial)
	var target := centre - along * 0.038 + across * (-0.010 if side == "Left" else 0.010)
	var reticle := Console.Fittings.new()
	for r in [18.0, 36.0]:
		reticle.turned([[r, 0], [r - 1.1, 0, Color.WHITE]], 64, Vector2.ZERO, false)
	for i in 36:
		var a := i * TAU / 36
		var major := i % 9 == 0
		var tick := Vector3(sin(a), cos(a), 0) * (25 if major else 39)
		reticle.block(tick, Vector3(1, 40 if major else 4, 0.15), Color.WHITE, 0, -a)
	var sight := reticle.mount(self, "COAS" + side, true)
	sight.transform = Transform3D(Basis.looking_at(target - eye, FACE_BASIS.y), eye.lerp(target, 0.94))
	sight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("ff733d")
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	sight.material_override = ink


func _ready() -> void:
	for channel in ["ctl.cabin.flood", "eps.bus_a_v", "eps.bus_b_v", "ctl.cabin.coas_left",
			"ctl.cabin.coas_right", "ctl.cabin.utility_left", "ctl.cabin.utility_right"]:
		Bus.subscribe(channel, _update_floods)
	for channel in ["ctl.ordeal.light", "eps.bus_a_v"]:
		Bus.subscribe(channel, _ordeal_lighting)
	preload("res://src/cabin/cm_backlight.gd").install(self)


func set_sun(visibility: float, sun_body: Vector3) -> void:
	Glass.update_sun(self, visibility, sun_body)


## White printing remains readable by ambient light with the backlight
## off. Keep this dimmer independent of the pitch reference and floods.
func _ordeal_lighting(_change: Variant) -> void:
	var setting := int(Bus.get_value("ctl.ordeal.light", 2))
	if float(Bus.get_value("eps.bus_a_v", 28.0)) <= 20.0:
		setting = 1
	var ink: Color = [Color("ceb799"), Color("898f8c"), CabinMaterials.lettering_colour()][clampi(setting, 0, 2)]
	for label in panel_node("MDC13").get_children():
		if label is Label3D:
			label.modulate = ink
			var rules: MeshInstance3D = label.get_node_or_null("Rules")
			if rules:
				rules.material_override.albedo_color = ink


## Estimated split feeds and dimmer curve. A centre fixture can use
## either bus. Brownouts warm and dim the lamps before they go dark.
func _update_floods(_change: Variant) -> void:
	var detent := clampi(int(Bus.get_value("ctl.cabin.flood", 3)), 0, 3)
	var setting := [0.0, 0.20, 0.55, 1.0]
	var a := clampf(float(Bus.get_value("eps.bus_a_v", 28.0)) / 28.0, 0.0, 1.0)
	var b := clampf(float(Bus.get_value("eps.bus_b_v", 28.0)) / 28.0, 0.0, 1.0)
	for side in ["Left", "Right"]:
		var live := (a if side == "Left" else b) > 20.0 / 28.0
		get_node("COAS" + side).visible = live and Bus.get_value("ctl.cabin.coas_" + side.to_lower(), false)
		var utility := get_node("Utility" + side) as OmniLight3D
		utility.visible = live and Bus.get_value("ctl.cabin.utility_" + side.to_lower(), false)
		var supply := a if side == "Left" else b
		_lighting.drive(utility, supply * supply if utility.visible else 0.0, Color("ffdbad"), 0.46)
	for lamp in [$FloodLeft, $FloodRight, $FloodCentre, $FloodNavigation]:
		var feed := a if lamp == $FloodLeft else (b if lamp == $FloodRight else maxf(a, b))
		var level := float(setting[detent]) * feed * feed
		var bright := Color("e0edff") if lamp == $FloodCentre else Color("fff4df")
		var colour := Color("ffae6b").lerp(bright, sqrt(level))
		_lighting.drive(lamp, level, colour, 0.51 if lamp == $FloodNavigation else 0.39)
	Glass.update_lights(self)
