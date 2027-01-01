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
	if OUTLINES.has(str(_panel.name)):
		_edge_trim(PackedVector2Array(OUTLINES[str(_panel.name)]))
	var mesh := _parts.mount(_panel, str(_panel.name) + "Equipment", true)
	mesh.set_meta("visual_only", true)
	# All equipment on this face shares one surface and casts one shadow.
	mesh.material_override = CabinMaterials.get_material("cm_fittings")


## A narrow rolled lip inside the dark joint. Leave clearance at each
## step, with the strongest rub along the exposed lower edge.
func _edge_trim(outline: PackedVector2Array) -> void:
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var direction := (b - a).normalized()
		var inner := (a + b) * 0.5 + Vector2(-direction.y, direction.x) * 3.6
		_parts.block(Vector3(inner.x, inner.y, 0.8), Vector3(a.distance_to(b) - 9, 2.2, 2.2),
			GRAPHITE, 0.85, direction.angle(), LIGHT if i == 0 else FRAME)


func _title(text: String, x: float, y: float, w: float, z := 1.0, h := 5.0) -> void:
	CockpitLayout.heading(_panel, "Title%d" % _panel.get_child_count(), text, Vector2(x, y), w, z, h)


## Rim and recessed field. The face is 0.45 mm above the datum, under
## the 1 mm legend plane. Keep all trim out of the usable switch field.
func _field(x: float, y: float, w: float, h: float, paint := INSET) -> void:
	# A 1.2 mm compressed gasket is visible just inside the raised rim.
	_parts.block(Vector3(x, y, 0.1), Vector3(w, h, 0.35), Fittings.RUBBER)
	_parts.block(Vector3(x, y, 0.3), Vector3(w - 6.4, h - 6.4, 0.3), paint)
	for side in [-1, 1]:
		var ry: float = y + side * (h / 2 - 1)
		_parts.block(Vector3(x, ry, 1), Vector3(w, 2, 2), FRAME, 0.68, 0, LIGHT)
		_parts.block(Vector3(x + side * (w / 2 - 1), y, 1), Vector3(2, h - 4, 2), FRAME, 0.68, 0, LIGHT)
		for sx in [-1, 1]:
			_parts.screw(Vector3(x + sx * (w / 2 - 6), ry - side * 5, 0.45), x * 0.023 + ry * 0.035 + side * sx * 0.64)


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
	_field(-207, -190, 179, 122)
	_title("CABIN", -245, -133, 66)
	_field(206, -18, 177, 137)
	_title("CRYOGENIC TANKS", 206, 36, 149)
	_field(206, -138, 177, 100)
	_field(206, -235, 177, 78)
	for x in [143, 269]:
		_parts.block(Vector3(x, -235, 1.2), Vector3(26, 48, 2), FRAME)
		for slot in 8:
			_parts.block(Vector3(x, -252.5 + slot * 5, 2.4), Vector3(20, 2, 1), DARK)
	_title("2", 0, -249, 172, 1, 11)


func _electrical() -> void:
	# Sheet 5. Fuel cell controls, DC instruments and communications.
	_field(-159, 168, 249, 125)
	_title("SPS", -229, 222, 79)
	_title("FUEL CELLS", -107, 222, 117)
	_field(-142, 62, 283, 80)
	_title("FUEL CELLS", -199, 12, 151)
	_field(-164, -51, 239, 96)
	_field(10, -125, 69, 73)
	_field(157, -86, 212, 158, GRAPHITE)
	_title("DC VOLTS", 157, -16, 184)
	_covered_bank("VOICE    /    S-BAND", -156, -137, 254, 8)
	# Estimated feeder groups, with a white stem band visible when pulled.
	_field(-156, -202, 254, 66)
	_title("FUEL CELL FEEDS", -156, -180, 220)
	_field(124, -202, 272, 66)
	_title("MAIN BUS FEEDS", 124, -180, 238)
	# The two unused AC instrument places have graduation marks and
	# sealed sockets only. There are no simulated AC readings.
	_field(90, 55, 146, 99)
	_title("AC VOLTS      /      AMPS", 90, 93, 120)
	for x in [57, 123]:
		_parts.turned([[28, 1], [28, 5, GRAPHITE], [26, 7, FRAME, LIGHT], [23, 7, GRAPHITE], [22, 6, DARK, FRAME]], 40, Vector2(x, 46))
		for j in 21:
			var angle := (j - 10) * 0.194
			var r := Vector2.DOWN.rotated(-angle) * 19.0
			_parts.block(Vector3(x + r.x, 46 + r.y, 6.2), Vector3(0.65, 3.9 if j % 5 == 0 else 1.9, 0.2), LIGHT, 0.0, -angle)
	_parts.turned([[28, 0], [28, 3, GRAPHITE], [26, 5, FRAME, LIGHT], [21, 5, DARK]], 24, Vector2(5, -51))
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
		_parts.turned([[84, 3.9], [84, 8, GRAPHITE], [83, 10, FRAME, LIGHT], [82, 10, DARK],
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
func _module(mount: Node3D) -> void:
	_panel = mount
	var size: Vector2 = mount.get_meta("size_m") * 1000.0
	var w := size.x
	var h := size.y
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
		_lower_rail(root, s, face)
		_locker(root, s, face)
	Cabin._box(root, "AudioSupport", Vector3(1.415, -0.073, 0.007), Vector3(0.378, 0.053, 0.063), face, frame)
	# Small boxes are working mounts with the same local datum as 1–3.
	# Reduce the lower console to the two racks shown in Fig 3-1, leaving
	# space beside the CMP for transfer to the lower equipment bay.
	for key in CmCabin.AUX:
		_module(cabin.panel_node(key))
		match key:
			"MDC9", "MDC10", "MDC6":
				preload("res://src/cabin/cm_audio_panels.gd").build(self, key)
			"MDC8", "MDC5":
				preload("res://src/cabin/cm_power_panels.gd").build(self, key)
			"MDC4":
				_field(-73, 0, 135, 131)
				_field(69, 0, 138, 131)
				_title("4    GAUGING    /    PUMPS", -73, 50, 112)
				_title("SUIT COMPRESSORS", 69, 50, 112)
				_bank_guard([-106, -40, 35, 101], 3)
			"MDC7":
				_field(-84, 0, 110, 131)
				_field(57, 0, 162, 131)
				_title("7    INDICATORS", -84, 48, 92)
				_title("TVC SERVO POWER", 57, 48, 136)
				_bank_guard([13, 91], -3)
			"MDC12":
				_field(0, 0, 125, 176)
				_title("12   LM TUNNEL VENT", 0, 75, 94)
				_title("LM / CM PRESSURE", 0, -4, 98, 1, 4.4)
			"MDC13":
				_field(0, 0, 233, 156)
				_title("13     ORDEAL", 0, 69, 192)
				_bank_guard([-92, -41, 11], 24)
				_bank_guard([-92, -41, 11], -39)
				# Knurled ALT SET wheel, with longer strokes at the detents.
				for i in 31:
					var a := deg_to_rad(i * 6.0 - 90)
					var pos := Vector3(78, 1, 1) + Vector3(sin(a), cos(a), 0) * 21
					_parts.block(pos, Vector3(0.8, 6 if i % 5 == 0 else 3, 0.45), LIGHT, 0, -a)
			"MDC15", "MDC16":
				_field(0, 0, 155, 79)
				_bank_guard([-48, 42] if key == "MDC15" else [-42, 48], -3)
				_title(key.trim_prefix("MDC"), 0, 24, 16, 1, 7)
				_parts.turned([[11, 1], [11, 4, GRAPHITE], [9, 6, FRAME], [7, 7, DARK]], 24, Vector2(0, -4))
				_parts.block(Vector3(0, -16, 8), Vector3(5, 21, 3), FRAME, 1)
		_finish()


func _bank_guard(xs: Array, y: float) -> void:
	for x in xs:
		for sign_x in [-1, 1]:
			_parts.block(Vector3(x + sign_x * 13, y, 3), Vector3(2, 27, 5), FRAME, 0.8, 0, LIGHT)


## Estimated angled lower support with recessed louvres. Use one mesh per
## side. The vent boxes end on either side of the two real centre racks.
func _lower_rail(root: Node3D, side: int, face: Basis) -> void:
	var width := 658.0 if side < 0 else 810.0
	var count := 5 if side < 0 else 6
	var pitch := (width - 48) / count
	var rail := Fittings.new()
	rail.block(Vector3(0, 0, -31), Vector3(width, 121, 61), GRAPHITE, 5)
	rail.block(Vector3(0, 0, -3), Vector3(width - 6, 112, 8), PANEL, 3)
	for sign_y in [-1, 1]:
		rail.block(Vector3(0, sign_y * 52, 1), Vector3(width - 18, 3, 5), FRAME, 0.5)
	for i in count:
		var x := (i - (count - 1) * 0.5) * pitch
		rail.block(Vector3(x, 0, 1), Vector3(pitch - 12, 85, 4), INSET, 1)
		rail.block(Vector3(x, 0, 3), Vector3(pitch - 28, 68, 2), DARK, 0.5)
		for j in 7:
			rail.block(Vector3(x, (j - 3) * 10, 5), Vector3(pitch - 28, 5, 5), FRAME, 0.9)
		for k in [-1, 1]:
			rail.screw(Vector3(x - k * (pitch / 2 - 13), k * 36, 3), 0.72 * i)
	for k in [-1, 1]:
		rail.block(Vector3(k * (width / 2 - 13), 0, 2), Vector3(11, 100, 8), FRAME, 1.5)
	var mount := rail.mount(root, "LowerRail%d" % side)
	mount.set_meta("visual_only", true)
	mount.material_override = CabinMaterials.get_material("cm_fittings")
	mount.transform = Transform3D(face * Basis(Vector3.RIGHT, -0.37),
		Vector3(1.338, side * (0.944 - width * 0.0005), 0.041))


## Recessed stowage behind the lower louvres. The two outboard cases
## support the console and leave the centre passage to LEB 122 clear.
## Arrangement, dimensions and the closed, recessed handles are estimates.
func _locker(root: Node3D, side: int, face: Basis) -> void:
	var box := Fittings.new()
	var paint := Color("969990")
	var lid := Color("b3b2a5")
	box.block(Vector3(0, 0, -45), Vector3(588, 542, 104), GRAPHITE, 8)
	for sign_x in [-1, 1]:
		# The posts extend up behind the plenum. A return ties each
		# post into the sill above it, behind the instrument faces.
		var x: int = sign_x * 285
		box.block(Vector3(x, 15, 14), Vector3(23, 575, 34), FRAME, 3)
		box.block(Vector3(x, 279, 35), Vector3(24, 55, 80), PANEL, 3)
		for y in [-255, 6, 225]:
			box.screw(Vector3(x, y, 31), y * 0.15)
	for row in 2:
		var y := 131 - row * 262
		var columns := 2 if (side < 0) == (row == 0) else 1
		var pitch := 540.0 / columns
		for i in columns:
			var x := (i - (columns - 1) * 0.5) * pitch
			box.block(Vector3(x, y, 11), Vector3(pitch - 4, 255, 15), paint, 4)
			box.block(Vector3(x, y, 19), Vector3(pitch - 21, 234, 8), lid, 3)
			box.block(Vector3(x, y + 58, 24), Vector3(108, 49, 4), FRAME, 2)
			box.block(Vector3(x, y + 58, 26), Vector3(94, 35, 3), GRAPHITE, 1)
			box.block(Vector3(x, y + 65, 28), Vector3(100, 12, 10), LIGHT, 3)
			for s in [-1, 1]:
				box.block(Vector3(x + s * (pitch * 0.5 - 39), y - 112, 24),
					Vector3(46, 18, 7), FRAME, 2)
				box.screw(Vector3(x + s * (pitch * 0.5 - 39), y + 95, 23), s * 0.42)
	var mount := box.mount(root, "Locker%d" % side)
	mount.set_meta("visual_only", true)
	mount.material_override = CabinMaterials.get_material("cm_fittings")
	mount.transform = Transform3D(face, Vector3(1.45, side * 0.591, 0.344))
