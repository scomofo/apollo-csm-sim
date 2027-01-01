## Columbia's display console. All drawings are in mm, +X right, +Y up,
## +Z towards the crew. AOH vol I Fig 3-1 sheets 1-6 establish the groups
## and relative positions, not dimensions. See docs/CABIN_FIDELITY.md.
## This layer has no inputs or indications. All operable devices and live
## scales belong to CockpitLayout, including the DC meters.
extends RefCounted

const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const GRAPHITE := Color("212529")
const PANEL := Color("555f63")
const INSET := Color("3f494e")
const FRAME := Color("707a7c")
const LIGHT := Color("bdc1b9")
const DARK := Color("11161a")

## Corners run counterclockwise from the lower left. The diagonal wings
## leave room for the inboard returns of the rendezvous windows.
const OUTLINES := {
	"MDC1": [Vector2(-300, -250), Vector2(300, -250), Vector2(300, 250),
		Vector2(-129, 250), Vector2(-207, 191), Vector2(-300, 89)],
	"MDC2": [Vector2(-310, -280), Vector2(310, -280), Vector2(310, 250),
		Vector2(133, 250), Vector2(133, 280), Vector2(-74, 280),
		Vector2(-74, 250), Vector2(-310, 250)],
	"MDC3": [Vector2(-300, -250), Vector2(300, -250), Vector2(278, -2),
		Vector2(110, 154), Vector2(-50, 250), Vector2(-300, 250)],
}

var _panel: Node3D
var _parts: Fittings


## Replace the generic rectangular backing only on the three main mounts.
## Extrude the whole perimeter so the edge remains solid at grazing angles.
static func plate(mount: Node3D) -> void:
	var outline := PackedVector2Array(OUTLINES[str(mount.name)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(outline)
	for z in [0.0, -62.0]:
		for i in range(0, tris.size(), 3):
			for j in ([0, 2, 1] if z == 0 else [0, 1, 2]):
				var v := outline[tris[i + j]]
				st.add_vertex(Vector3(v.x, v.y, z) * 0.001)
	var edge := CabinMaterials.get_material("panel_edge")
	var names := ["RevealBottom", "RevealRight", "RevealTop"]
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var front := Vector3(a.x, a.y, 0)
		var next := Vector3(b.x, b.y, 0)
		var back := Vector3.FORWARD * 62
		for v: Vector3 in [front, next, next + back, front, next + back, front + back]:
			st.add_vertex(v * 0.001)
		var key: String = names[i] if i < 3 else "RevealLeft" if i == outline.size() - 1 else "Rim%d" % i
		Cabin._box(mount, key, (front + next) * 0.0005, Vector3(a.distance_to(b) + 2, 5, 6) * 0.001,
			Basis(Vector3.BACK, (b - a).angle()), edge)
	st.generate_normals()
	var face := MeshInstance3D.new()
	face.name = "Plate"
	face.mesh = st.commit()
	face.material_override = CabinMaterials.get_material("cm_enamel")
	mount.add_child(face)
	var bolts := [Vector2(-287, -238), Vector2(287, -238), Vector2(287, 238), Vector2(-113, 238)]
	if mount.name == "MDC2":
		bolts = [Vector2(-297, -267), Vector2(297, -267), Vector2(297, 238), Vector2(-297, 238)]
	elif mount.name == "MDC3":
		bolts = [Vector2(-287, -238), Vector2(287, -238), Vector2(-65, 238), Vector2(-287, 238)]
	for i in bolts.size():
		var head := Fittings.new()
		head.screw(Vector3.ZERO, 0.5)
		var screw := head.mount(mount, "Fastener%d" % i, true)
		screw.position = Vector3(bolts[i].x, bolts[i].y, 0) * 0.001
		screw.scale = Vector3.ONE * 1.9
		screw.rotation.z = float(i)


func build(cabin: Cabin) -> void:
	for key in ["MDC1", "MDC2", "MDC3", "LEB122"]:
		_panel = cabin.panel_node(key)
		_parts = Fittings.new()
		match key:
			"MDC1": _commander()
			"MDC2": _centre()
			"MDC3": _electrical()
			"LEB122": _navigation()
		_finish()
	_surround(cabin)


func _finish() -> void:
	var mesh := _parts.mount(_panel, str(_panel.name) + "Equipment", true)
	mesh.set_meta("visual_only", true)
	# All equipment on this face shares one surface and casts one shadow.
	mesh.material_override = CabinMaterials.get_material("cm_fittings")


func _title(text: String, x: float, y: float, w: float, z := 1.0, h := 5.0) -> void:
	CockpitLayout.heading(_panel, "Title%d" % _panel.get_child_count(), text, Vector2(x, y), w, z, h)


## Rim and recessed field. The face is 0.45 mm above the datum, under
## the 1 mm legend plane. Keep all trim out of the usable switch field.
func _field(x: float, y: float, w: float, h: float, paint := INSET) -> void:
	_parts.block(Vector3(x, y, 0.1), Vector3(w, h, 0.35), GRAPHITE)
	_parts.block(Vector3(x, y, 0.3), Vector3(w - 5, h - 5, 0.3), paint)
	for side in [-1, 1]:
		var ry: float = y + side * (h / 2 - 1)
		_parts.block(Vector3(x, ry, 1), Vector3(w, 2, 2), FRAME, 0.35)
		_parts.block(Vector3(x + side * (w / 2 - 1), y, 1), Vector3(2, h, 2), FRAME, 0.35)
		for sx in [-1, 1]:
			_parts.screw(Vector3(x + sx * (w / 2 - 6), ry - side * 5, 0.5), side * sx * 0.64)


## Passive blanks and cap nuts are visibly different from moving levers.
## No made-up scale readings or operational flags on unmodelled systems.
func _breakers(x: float, y: float, n: int, pitch: float) -> void:
	for i in n:
		var xy := Vector2(x + (i - (n - 1) * 0.5) * pitch, y)
		if i % 4 == 0 and n >= 6:
			_parts.block(Vector3(xy.x, xy.y, 1.2), Vector3(20, 22, 1.6), FRAME, 0.65)
		_parts.turned([[8, 0.5], [8, 3, GRAPHITE], [7, 4, LIGHT]], 6, xy)
		_parts.turned([[5.6, 4], [5.6, 8, DARK], [5.2, 9, GRAPHITE], [4.7, 10, DARK]], 10, xy)


func _covered_bank(text: String, x: float, y: float, w: float, n: int) -> void:
	_field(x, y, w, 49)
	_title(text, x, y + 15, w - 28, 1, 4.3)
	_breakers(x, y - 5, n, (w - 20) / n)


## Black instrument slots and engraved edge ticks. The channels which
## would drive pointers for these quantities are not modelled.
func _meter_case(x: float, y: float, w: float, h: float, count: int) -> void:
	_parts.block(Vector3(x, y, 3), Vector3(w, h, 6), FRAME, 2.0)
	var step := (w - 6) / count
	for i in count:
		var cx := x + (i - (count - 1) * 0.5) * step
		_parts.block(Vector3(cx, y, 6.2), Vector3(step - 2, h - 9, 1.8), DARK, 0.6)
		for j in 13:
			var len_mm := 5.0 if j % 3 == 0 else 2.5
			_parts.block(Vector3(cx - step * 0.5 + 3 + len_mm / 2.0, y + (j - 6) * (h - 21) / 12, 7.2),
				Vector3(len_mm, 0.9, 0.2), LIGHT)
		_parts.block(Vector3(cx + 2, y, 7.2), Vector3(2, h - 18, 0.2), GRAPHITE)
		for side in [-1, 1]:
			_parts.block(Vector3(cx + step * 0.5 - 5, y + side * (h * 0.5 - 16), 7.2),
				Vector3(1.7, 12, 0.3), Color("a66846"))


func _commander() -> void:
	# Sheet 2. The two guarded banks and their lettering use the live
	# switch extents in CockpitLayout. Leave clearance for both throws.
	_field(0, 190, 221, 93)
	_title("ENTRY MONITOR", 0, 229, 178)
	_field(-2, 36, 214, 207, GRAPHITE)
	_field(-196, 15, 170, 190)
	_field(-200, -113, 164, 59)
	_field(201, 188, 155, 80)
	_field(201, 75, 155, 148, GRAPHITE)
	_title("LV ENGINES", 202, 86, 117)
	_field(201, -40, 155, 65)
	_title("SEPARATION", 201, -16, 122)
	_field(221, -158, 122, 151)
	_title("EARTH LANDING", 221, -145, 98)
	_title("1", 108, -103, 56, 1, 11)
	# Panel joint beside the central annunciator strip.
	for y in range(-190, 230, 67):
		_parts.screw(Vector3(289, y, 0), y * 0.03)


func _centre() -> void:
	# Sheets 3 and 4. The DSKY stays within reach of the centre couch.
	_field(-188, 137, 210, 201, GRAPHITE)
	_field(24, 218, 187, 90, GRAPHITE)
	_title("CAUTION   /   WARNING", 24, 270, 174)
	_field(211, 211, 144, 54, GRAPHITE)
	_field(13, 111, 179, 91)
	_title("SM RCS QUADS", 13, 149, 157)
	_field(210, 111, 181, 91)
	_title("PROBE", 233, 147, 86)
	_field(0, -94, 215, 250, GRAPHITE)
	_title("GUIDANCE   /   NAVIGATION", 12, 47, 171)
	_field(-207, -55, 179, 141)
	_title("SM RCS     PRESS   /   QTY", -207, 3, 152)
	_meter_case(-207, -59, 152, 102, 4)
	_covered_bank("HELIUM   1", -207, -157, 179, 5)
	_covered_bank("HELIUM   2", -207, -212, 179, 5)
	_field(206, -18, 177, 137)
	_title("CRYOGENIC TANKS", 206, 36, 149)
	_meter_case(206, -25, 154, 103, 4)
	_covered_bank("CABIN FAN    /    HEATERS", 206, -119, 177, 6)
	_covered_bank("GLYCOL PUMP", 206, -175, 177, 5)
	_covered_bank("HIGH GAIN ANTENNA", 206, -231, 177, 4)
	_title("2", 0, -249, 172, 1, 11)


func _electrical() -> void:
	# Sheet 5. Fuel cell controls, DC instruments and communications.
	_field(-159, 168, 249, 125)
	_title("SPS PROPELLANT       FUEL CELL", -159, 216, 218)
	_meter_case(-159, 157, 226, 86, 5)
	_field(-142, 62, 283, 80)
	_title("FUEL CELLS", -199, 12, 151)
	_field(-164, -51, 239, 96)
	_field(10, -125, 69, 73)
	_field(157, -86, 212, 158, GRAPHITE)
	_title("DC VOLTS", 157, -16, 184)
	_covered_bank("VOICE    /    S-BAND", -156, -137, 254, 8)
	_covered_bank("TAPE RECORDER     /     PCM", -156, -200, 254, 8)
	_covered_bank("AC INVERTER", 124, -200, 272, 7)
	# The two unused AC instrument places have graduation marks and
	# sealed sockets only. There are no simulated AC readings.
	_field(90, 55, 146, 99)
	_title("AC VOLTS      /      AMPS", 90, 93, 120)
	for x in [57, 123]:
		_parts.turned([[28, 1], [28, 5, GRAPHITE], [26, 7, FRAME], [23, 7, GRAPHITE], [22, 6, DARK]], 40, Vector2(x, 46))
		for j in 21:
			var angle := (j - 10) * 0.194
			var r := Vector2.DOWN.rotated(-angle) * 19.0
			_parts.block(Vector3(x + r.x, 46 + r.y, 6.2), Vector3(0.65, 3.9 if j % 5 == 0 else 1.9, 0.2), LIGHT, 0.0, -angle)
	_parts.turned([[28, 0], [28, 3, GRAPHITE], [26, 5, FRAME], [21, 5, DARK]], 24, Vector2(5, -51))
	# Recessed capped connector, with its contact pattern and key.
	for i in 8:
		var pin := Vector2(5, -51) + Vector2.from_angle(TAU * i / 8) * 12.0
		_parts.turned([[2.6, 5], [2.6, 5.6, FRAME], [1.9, 5.8, DARK]], 8, pin)
	_parts.block(Vector3(5, -34, 5.6), Vector3(5, 5, 1.5), FRAME)
	_title("3", 13, 138, 56, 1, 11)


func _navigation() -> void:
	# Relocate the plain template screws onto the side rails, leaving
	# the telescope legend and the lower DSKY keys fully in view.
	for i in 4:
		var screw: MeshInstance3D = _panel.get_node("Fastener%d" % i)
		screw.position = Vector3(-0.287 if i % 2 == 0 else 0.287, -0.206 if i < 2 else 0.206, 0.014)
	# The dual eyepiece view has 152-pixel clear radii on the original
	# 640 by 360 texture (OpticsView). Retain the full field and legends.
	for x in [-175, -5]:
		_parts.turned([[84, 3.9], [84, 8, GRAPHITE], [83, 10, FRAME], [82, 10, DARK],
			[82, 4, DARK]], 80, Vector2(x, 123.2), false)
		for sign_y in [-1, 1]:
			for sign_x in [-1, 1]:
				_parts.screw(Vector3(x + sign_x * 68, 123.2 + sign_y * 65, 4.1), 0.5 * sign_x)

	_field(177, 124, 174, 203)
	_field(-102, -105, 304, 195)
	_title("GUIDANCE   AND   NAVIGATION", -102, -24, 272, 1, 6)
	_covered_bank("OPTICS   /   POWER", -102, -66, 275, 7)
	_covered_bank("IMU   /   COUPLING", -102, -123, 275, 6)
	_title("122", -102, -174, 133, 1, 10)
	for side in [-1, 1]:
		_parts.block(Vector3(side * 287, 0, -27), Vector3(24, 480, 80), FRAME, 5)
		_parts.block(Vector3(0, side * 237, -27), Vector3(554, 24, 80), FRAME, 5)
		for i in 8:
			_parts.block(Vector3(side * 287, 45 + i * 13, 13.1), Vector3(14, 6, 1), GRAPHITE)


## Local datum is the front of the enclosure in the crew's frame.
func _module(root: Node3D, node_name: String, origin: Vector3, basis: Basis, w: float, h: float) -> void:
	_panel = Node3D.new()
	_panel.name = node_name
	_panel.set_meta("visual_only", true)
	_panel.transform = Transform3D(basis, origin)
	root.add_child(_panel)
	_parts = Fittings.new()
	_parts.block(Vector3(0, 0, -23), Vector3(w, h, 44), GRAPHITE, 4)
	_parts.block(Vector3(0, 0, -4), Vector3(w - 7, h - 7, 8), PANEL, 2)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			_parts.screw(Vector3(sx * (w / 2 - 11), sy * (h / 2 - 11), 0.0), sx * sy)


func _surround(cabin: Cabin) -> void:
	var root := Node3D.new()
	root.name = "ConsoleStructure"
	root.set_meta("visual_only", true)
	cabin.add_child(root)
	var face := cabin.eye_basis()
	var frame := CabinMaterials.get_material("cm_enamel")
	var seam := CabinMaterials.get_material("panel_edge")
	# Fill the gaps between the three backs. The continuous lip below
	# returns towards the feet at either side of the central access well.
	for s in [-1, 1]:
		Cabin._box(root, "Spine%d" % s, Vector3(1.397, s * 0.335, -0.30), Vector3(0.061, 0.50, 0.088), face, frame)
		Cabin._box(root, "Joint%d" % s, Vector3(1.354, s * 0.346, -0.30), Vector3(0.007, 0.50, 0.006), face, seam)
		Cabin._box(root, "Sill%d" % s, Vector3(1.387, s * 0.64, -0.032), Vector3(0.65, 0.034, 0.092), face, frame)
		# Outboard returns behind the diagonal trim, including the top
		# utility boxes. Keep them behind all the crew-facing hardware.
		Cabin._box(root, "Return%d" % s, Vector3(1.399, s * 0.868, -0.27), Vector3(0.195, 0.554, 0.058), face, frame)
		Cabin._box(root, "Skirt%d" % s, Vector3(1.424, s * 0.943, 0.063), Vector3(0.117, 0.218, 0.070), face, frame)
		var left: bool = s < 0
		# The outboard banks turn in towards their crews. AOH sheets
		# 1 and 6 show the audio, lighting, breaker and lower panels.
		var wing := face * Basis(Vector3.UP, -s * deg_to_rad(66.0))
		_module(root, "MDC8" if left else "MDC5", Vector3(1.186, 1.030 * s, -0.215), wing, 372, 310)
		_covered_bank("AUTO RCS SELECT" if left else "FUEL CELL PUMPS", 0, 111, 338, 12)
		_covered_bank("STABILIZATION CONTROL" if left else "INVERTER CONTROL", 0, 55, 338, 11)
		_covered_bank("INTERIOR LIGHTS" if left else "BATTERY CHARGER", 0, 0, 338, 9)
		_covered_bank("SERVICE PROPULSION" if left else "ENVIRONMENTAL CONTROL", 0, -55, 338, 12)
		_covered_bank("EARTH LANDING" if left else "GUIDANCE   /   NAVIGATION", 0, -111, 338, 10)
		_finish()
		_module(root, "MDC9" if left else "MDC6", Vector3(1.272, 0.99 * s, -0.46), wing, 165, 173)
		_covered_bank("MASTER AUDIO", 0, 52, 134, 4)
		_covered_bank("S-BAND", 0, 0, 134, 4)
		_covered_bank("VHF AM", 0, -52, 134, 4)
		_finish()
		_module(root, "MDC7" if left else "MDC4", Vector3(1.179, 1.025 * s, 0.024), wing, 304, 156)
		_covered_bank("AUDIO CONTROL", 0, 33, 270, 8)
		_covered_bank("SUIT POWER", 0, -28, 270, 6)
		_finish()
		_module(root, "MDC15" if left else "MDC16", Vector3(1.34, 0.877 * s, -0.517), face, 148, 68)
		_covered_bank("UTILITY    /    COAS POWER", 0, 0, 132, 4)
		_finish()
		# Sloped equipment boxes follow the lower edge of the crescent.
		# They represent the visible bays, not additional switch inputs.
		_module(root, "MDC12" if left else "MDC13", Vector3(1.344, s * 0.62, 0.082),
			face * Basis(Vector3.RIGHT, -0.37), 639, 202)
		_covered_bank("INSTRUMENTS", -153, 51, 288, 10)
		_covered_bank("FLOOD LIGHTS", 153, 51, 288, 8)
		for i in 6:
			var x := -250 + i * 100
			_field(x, -32, 90, 89, PANEL)
			for j in 6:
				_parts.block(Vector3(x, -55 + j * 9, 1.5), Vector3(63, 4, 2.5), GRAPHITE, 0.8)
		_finish()
	# Central panel and transfer aisle. Leave room for the navigation
	# station behind the crew's feet and the optical line of sight.
	_module(root, "MDC10", Vector3(1.355, 0, 0.079), face * Basis(Vector3.RIGHT, -0.35), 590, 199)
	for x in [-122, 122]:
		_field(x, 0, 185, 167)
		_parts.block(Vector3(x, 0, 5), Vector3(72, 136, 11), GRAPHITE, 3)
		_parts.block(Vector3(x, 0, 12), Vector3(33, 112, 6), DARK, 1.4)
		for i in 8:
			_parts.block(Vector3(x, -49 + i * 14, 15.4), Vector3(24, 4, 1), FRAME)
	_finish()
