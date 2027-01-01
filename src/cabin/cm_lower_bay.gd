## LEB 122, millimetres in the navigator's frame. NASM2013-02663 shows
## the bronze oval around the paired eyepieces, flanking supports, ribbed
## port cover and starboard equipment racks. Dimensions, colours and trim
## are estimates. Each instrument has its own live circular focal plane.
## CockpitLayout retains the instruments, switches, DSKY and touch areas.
extends RefCounted

const Eyepiece := preload("res://scenes/instruments/optics_eyepiece.gd")
const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const BLACK := Color("101217")
const RUBBER := Color("28262a")
const IRON := Color("434b4d")
const CAST := Color("818f8e")
const PANEL := Color("94a3a0")
const ALLOY := Color("bbbfb7")
const BRASS := Color("b38b50")
const BUFF := Color("ded2b7")
const TAPE := Color("b79866")

static var _meshes := {}
static var _casting: StandardMaterial3D
var _face: Fittings
var _frame := Fittings.new()
var _hardware := Fittings.new()


func build(console) -> void:
	var mount: Node3D = console._panel
	_face = console._parts
	# Relocate the four stock fasteners to the two cheek rails.
	for i in 4:
		var screw: MeshInstance3D = mount.get_node("Fastener%d" % i)
		screw.position = Vector3(-0.287 if i % 2 == 0 else 0.287, -0.206 if i < 2 else 0.206, 0.014)
	_controls(console)
	# Each repeated cabin reuses these five surfaces. The original
	# panel hardware remains in the console's LEB122Equipment batch.
	if _meshes.is_empty():
		_optics()
		_structure()
		_meshes = {"NavigationFrame": _frame.mesh(), "OpticsHardware": _hardware.mesh(),
			"PortBay": _rack(-1).mesh(), "StarboardBay": _rack(1).mesh(),
			"StowagePocket": _pocket()}
	_star_card(_install(mount, "NavigationFrame"))
	# The anodized casting is less reflective than the bare rails.
	# Keep the panel light from washing out the marks between the bores.
	if _casting == null:
		_casting = CabinMaterials.get_material("bare_alloy").duplicate()
		_casting.roughness = 0.68
		_casting.metallic = 0.53
	_install(mount, "OpticsHardware").material_override = _casting
	_install(mount, "StowagePocket", "liner")
	for side in [-1, 1]:
		var batch := _install(mount, "PortBay" if side < 0 else "StarboardBay")
		# Turn the racks towards the navigator and follow the cone up.
		batch.transform = Transform3D(Basis(Vector3.UP, -side * 0.46) * Basis(Vector3.RIGHT, 0.15),
			Vector3(side * 0.355, -0.030, 0.025))


func _install(mount: Node3D, key: String, finish := "cm_fittings") -> MeshInstance3D:
	var batch := MeshInstance3D.new()
	batch.name = key
	batch.mesh = _meshes[key]
	batch.material_override = CabinMaterials.get_material(finish)
	mount.add_child(batch)
	batch.set_meta("visual_only", true)
	return batch


func _controls(console) -> void:
	for y in [19.8, 220]:
		_face.block(Vector3(-90, y, 4), Vector3(353, 6, 4), IRON, 1.1, 0, ALLOY)
	for x in [-265, 85]:
		_face.block(Vector3(x, 120, 4), Vector3(6, 205, 4), IRON, 1.1, 0, ALLOY)
	console._field(177, 124, 174, 203)
	console._title("OPTICS", 219, 209, 65)
	# A raised divider and protective returns by the two MARK buttons.
	_face.block(Vector3(178, 124, 2), Vector3(5, 181, 5), IRON, 1, 0, ALLOY)
	for y in [128, 183]:
		_face.block(Vector3(232, y, 0.6), Vector3(46, 27, 0.4), RUBBER)
		for side in [-1, 1]:
			_face.block(Vector3(232 + side * 21, y, 5), Vector3(3, 26, 12), CAST, 1.2, 0, ALLOY)
	for y in [124, 190]:
		for x in [106, 155]:
			_face.block(Vector3(x, y, 2), Vector3(3, 29, 4), CAST, 0.9, 0, ALLOY)
	# Three-sided DSKY cradle. The keyboard extends to the bottom rail.
	for x in [55, 267]:
		_face.block(Vector3(x, -104, 2.5), Vector3(7, 233, 6), CAST, 1.2, 0, ALLOY)
		for y in [-199, -115, -10]:
			_face.screw(Vector3(x, y, 5.5), 0.038 * y)
	_face.block(Vector3(179, 18.5, 2.5), Vector3(179, 5, 5), CAST, 1.5)
	console._field(-107, -106, 310, 212)
	console._title("GUIDANCE   AND   NAVIGATION", -107, -16, 271, 1, 6)
	# Two groups of sealed blanks retained from the original power banks.
	# Keep them back from the operable pushbuttons and rocker guards.
	for row in 2:
		var y := -61 - 63 * row
		console._covered_bank(["OPTICS   /   POWER", "IMU   /   COUPLING"][row], -107, y, 276, 7 - row)
		for s in [-1, 1]:
			_face.block(Vector3(-107, y - 5 + 12 * s, 4), Vector3(249, 2, 9), CAST, 0.75, 0, ALLOY)
		for i in range(1, 7 - row):
			var x := -235.0 + i * 256.0 / (7 - row)
			_face.block(Vector3(x, y - 5, 4), Vector3(2, 22, 8), IRON, 0.65, 0, ALLOY)
	# Fixed instrument identification, separate from the live windows.
	_face.block(Vector3(-107, -178, 1.5), Vector3(95, 38, 2.5), RUBBER, 1)
	console._title("122", -107, -178, 72, 3, 10)
	for i in 2:
		var x := -201 + 188 * i
		_face.block(Vector3(x, -178, 1.5), Vector3(80, 38, 2.5), IRON, 1)
		console._title(["TELESCOPE", "SEXTANT"][i], x, -171, 67, 3, 4.5)
		console._title(["SCT    1X", "SXT    28X"][i], x, -186, 62, 3, 4)
		for s in [-1, 1]:
			_face.screw(Vector3(x + 34 * s, -178, 2.8), 0.71 * s)
	for side: int in [-1, 1]:
		var x := -90 + side * 85
		_face.block(Vector3(x, 200, 11), Vector3(66, 14, 5), RUBBER, 1)
		console._title("SCT   60°" if side < 0 else "SXT   1.8°", x, 200, 38, 13.8, 5.2)


func _optics() -> void:
	# The bronze casting sits on a dark perimeter gasket. Wrap the
	# chamfer around both semicircular ends in one continuous profile.
	var last := PackedVector3Array()
	for step in [[90, 0], [90, 4, BLACK], [88, 6, IRON], [85, 6, IRON],
			[85, 8, BRASS], [83, 10, BRASS, BUFF]]:
		var ring := PackedVector3Array()
		for side: int in [1, -1]:
			for j in 21:
				var d := Vector2.from_angle(PI * (j / 20.0 - 0.5)) * side
				ring.append(Vector3(-90 + side * 82 + d.x * step[0], 120 + d.y * step[0], step[1]))
		if not last.is_empty():
			_hardware._join(last, ring, step[2], step[3] if step.size() > 3 else Color.TRANSPARENT)
		last = ring
	_hardware._lid(last, BRASS)
	for i in Eyepiece.ROWS_MM.size():
		var y: float = 120 + Eyepiece.ROWS_MM[i]
		_hardware.block(Vector3(-90, y + 5.5, 11), Vector3(60, 34, 5), RUBBER, 2)
		_hardware.block(Vector3(-90, y, 13), Vector3(54, 17, 2), BLACK)
	for side: int in [-1, 1]:
		for j in range(1, 8):
			var a := PI * (j / 8.0 - 0.5)
			var point := Vector2(-90, 120) + side * (Vector2(82, 0) + Vector2.from_angle(a) * 80.5)
			_fastener(point, 10, 2.2)
		for i in 2:
			_fastener(Vector2(-90 + side * 35, 120 + (2 * i - 1) * 67), 10, 3.1)
	for x: float in Eyepiece.CENTRES_MM:
		var p := Vector2(-90 + x, 120)
		# Wide mounting feet, a stepped seal, and two radial hold-downs.
		_hardware.turned([[52, 9], [52, 11, IRON], [51, 13, ALLOY, BUFF],
			[48, 13, IRON], [48, 10, BLACK]], 40, p, false)
		for side: int in [-1, 1]:
			var lug := p + Vector2(0, side * 59).rotated(0.27 if x < 0 else -0.27)
			_hardware.turned([[10, 9.5], [10, 14, IRON], [8, 16, BRASS]], 12, lug)
			_fastener(lug, 16, 5)


func _fastener(at: Vector2, z: float, radius: float) -> void:
	_hardware.turned([[radius, z - 0.3], [radius * 0.86, z + 1.2, BUFF]], 8, at)
	_hardware.stroke(Vector3(at.x, at.y, z + 1.24), Vector2(radius * 1.3, 0.75), IRON, 0.12 * at.x)


func _structure() -> void:
	# Hood backing at y=272, z=32, clear of the separate task light.
	_frame.block(Vector3(0, 271, 20), Vector3(596, 51, 24), IRON, 4)
	_frame.block(Vector3(0, 326, 45), Vector3(568, 76, 14), CAST, 4)
	_frame.block(Vector3(0, 332, 54), Vector3(438, 64, 7), BLACK, 3)
	_frame.block(Vector3(0, 408, 101), Vector3(612, 94, 25), PANEL, 6)
	for s in [-1, 1]:
		for y in [271, 328]:
			var z := 35 if y == 271 else 54
			_frame.block(Vector3(s * 253, y, z), Vector3(47, 41, 9), CAST, 3)
			_frame.screw(Vector3(s * 253, y, z + 4.5), y * 0.04 * s)
		_frame.block(Vector3(0, s * 237, -3), Vector3(551, 24, 32), CAST, 4, 0, ALLOY)
		_frame.block(Vector3(0, s * 237, 14), Vector3(537, 10, 4), IRON, 1.5)
		for i in [-247, -193, -90, 90, 193, 247]:
			_frame.screw(Vector3(i, s * 237, 16), i * 0.1)
		_frame.block(Vector3(s * 287, 0, -1), Vector3(24, 492, 28), CAST, 4, 0, ALLOY)
		_frame.block(Vector3(s * 336, -39, 11), Vector3(76, 538, 21), IRON, 4)
		for y in [-260, 251]:
			_frame.block(Vector3(s * 316, y, 42), Vector3(53, 74, 52), CAST, 6, 0, ALLOY)
			_frame.block(Vector3(s * 316, y, 65), Vector3(46, 62, 19), IRON, 4)
			for dy in [-23, 23]:
				_frame.screw(Vector3(s * 316, y + dy, 74.5), 0.4 * s)
		# Continuous black tubular grip with split collars and ferrules.
		_tube(s * 316, 59, [[-259, 12], [-210, 12, IRON], [-208, 17, ALLOY],
			[-186, 17, CAST], [-184, 15, ALLOY], [-135, 15, BLACK], [-130, 18, RUBBER],
			[145, 18, RUBBER], [150, 15, BLACK], [187, 15, BLACK], [189, 17, ALLOY],
			[209, 17, CAST], [211, 12, ALLOY], [249, 12, IRON]])
		# Pale protective jackets and split clamps follow the rails.
		_tube(s * 300, 30, [[-230, 8], [-112, 8, BUFF], [-111, 9, IRON],
			[-99, 9, TAPE], [-98, 8, IRON], [98, 8, BUFF], [99, 9, IRON],
			[111, 9, TAPE], [112, 8, IRON], [229, 8, BUFF]])
		for y in [-105, 105]:
			_frame.block(Vector3(s * 296, y, 23), Vector3(26, 12, 16), CAST, 2)
			_frame.screw(Vector3(s * 287, y, 31), 0.45)
		for row in 5:
			_frame.turned([[4, 13], [3, 14, ALLOY], [2.2, 14, BLACK]], 8, Vector2(287 * s, row * 80 - 160))
	_frame.block(Vector3(0, -362, -10), Vector3(696, 230, 39), IRON, 3)
	_frame.block(Vector3(0, -356, 11), Vector3(566, 201, 19), PANEL, 3)
	for x in [-247, 247]:
		_latch(_frame, x, -294, 21)
		for y in [-310, -385]:
			var pin := Vector2(signf(x) * 214, y)
			_frame.turned([[6, 21], [5, 25, IRON], [4, 26, ALLOY]], 10, pin)


func _tube(x: float, z: float, profile: Array) -> void:
	var last := PackedVector3Array()
	for row in profile:
		var ring := PackedVector3Array()
		for i in 14:
			var offset := Vector2.from_angle(TAU * i / 14) * float(row[1])
			ring.append(Vector3(x + offset.x, row[0], z - offset.y))
		if not last.is_empty():
			_hardware._join(last, ring, row[2])
		last = ring


## The museum photograph shows a dark reference plate above the optics.
## The contents here use the simulator's own 37 star names and codes.
func _star_card(parent: Node3D) -> void:
	var card := Label3D.new()
	card.name = "StarCodes"
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "Courier New", "monospace"])
	card.font = mono
	card.font_size = 48
	card.pixel_size = 0.000139
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	card.outline_size = 0
	card.modulate = Color("e3cb94")
	card.position = Vector3(-0.182, 0.330, 0.058)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var codes := Stars.codes()
	var lines := PackedStringArray()
	for row in 7:
		var line := ""
		for col in 6:
			var i := col * 7 + row
			if i < codes.size():
				var code: int = codes[i]
				line += "%02d %-12s" % [code, Stars.name_of(code).to_upper()]
			else:
				line += " ".repeat(15)
		lines.append(line)
	card.text = "\n".join(lines)
	parent.add_child(card)


## The left bay has a ribbed cover. The right has a bank of capped
## feeder ports. Closed covers share struck edges and recessed latches.
func _rack(s: int) -> Fittings:
	var rack := Fittings.new()
	var x := s * 207
	rack.block(Vector3(x, 0, -10), Vector3(418, 727, 20), IRON, 3)
	for y in [-162, 198]:
		rack.block(Vector3(x, y, 5), Vector3(408, 353 if y < 0 else 317, 12), PANEL, 4)
		for dx in [-184, 184]:
			for dy in [-131, 131]:
				rack.screw(Vector3(x + dx, y + dy, 11), 1.2 * dx)
	rack.block(Vector3(s * 15, 0, 13), Vector3(19, 713, 22), CAST, 3, 0, ALLOY)
	for i in 10:
		rack.screw(Vector3(s * 15, -320 + i * 70, 24), 0.61 * i)
	for i in 3:
		for j in 2:
			rack.block(Vector3(s * (99 + 91 * i), 66 + 198 * j, 12), Vector3(17, 16, 3), TAPE, 1)
	if s < 0:
		_access(rack, x, -146, true)
		_access(rack, x, 160, false)
	else:
		_feeders(rack, x, 160)
		_access(rack, x, -146, false)
	return rack


func _access(rack: Fittings, x: float, y: float, ribbed: bool) -> void:
	var h := 274 if ribbed else 153
	rack.block(Vector3(x, y, 12), Vector3(329, h, 8), IRON, 3)
	rack.block(Vector3(x, y, 19), Vector3(316, h - 10, 14), CAST, 4)
	rack.block(Vector3(x, y, 26), Vector3(304, h - 26, 7), PANEL, 2)
	if ribbed:
		for i in 9:
			rack.block(Vector3(x + 25 * (i - 4), y, 35), Vector3(15, 227, 17), CAST, 6, 0, PANEL)
	else:
		rack.block(Vector3(x, y + 15, 30), Vector3(106, 45, 7), CAST, 3)
		rack.block(Vector3(x, y + 15, 34), Vector3(93, 35, 5), IRON, 3)
		rack.block(Vector3(x, y + 22, 38), Vector3(103, 16, 16), ALLOY, 4)
	for side in [-1, 1]:
		_latch(rack, x + side * 132, y, 29.5)
		for sy in [-1, 1]:
			rack.screw(Vector3(x + side * 137, y + sy * (h * 0.5 - 22), 29.5), 0.04 * x)


func _latch(rack: Fittings, x: float, y: float, z: float) -> void:
	var at := Vector2(x, y)
	rack.turned([[16, z], [16, z + 3, IRON], [14, z + 5, ALLOY], [12, z + 5, RUBBER]], 16, at)
	rack.turned([[8, z + 5], [8, z + 9, CAST], [7, z + 10, ALLOY]], 8, at)
	rack.stroke(Vector3(x, y, z + 10.25), Vector2(10, 2), RUBBER, x * 0.03)


func _feeders(rack: Fittings, x: float, y: float) -> void:
	rack.block(Vector3(x, y, 13), Vector3(330, 169, 9), IRON, 4)
	for i in 3:
		var row := y + (i - 1) * 50
		rack.block(Vector3(x, row, 18), Vector3(310, 43, 5), CAST, 2)
		rack.block(Vector3(x, row, 21), Vector3(293, 30, 3), IRON, 1)
		for j in 8:
			var at := Vector2(x + (j - 3.5) * 36, row)
			rack.turned([[11, 22], [11, 26, CAST], [9, 28, ALLOY]], 6, at)
			rack.turned([[7, 28], [7, 38, RUBBER], [6, 40, BLACK]], 8, at)
		for s in [-1, 1]:
			rack.screw(Vector3(x + s * 151, row, 20.5), i * 1.2)


## Gathered fabric pocket below the navigator, as in the CM-107 scan.
## Across each of its three bays the mouth sags between the stitched
## dividers. Vary the loft along the folds, pinching both ends to the wall.
func _pocket() -> ArrayMesh:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	var seam := Color("a4967f")
	# Height, fullness and face colour from the open mouth to the bottom.
	for step in [[-298, 0, IRON], [-309, 0.32, RUBBER], [-295, 0.58, BUFF],
			[-300, 0.78, BUFF], [-307, 0.76, seam], [-309, 0.65, BUFF],
			[-334, 1.0, BUFF], [-362, 0.85, BUFF], [-380, 0.47, BUFF],
			[-385, 0.42, seam], [-392, 0.34, BUFF], [-398, 0.0, seam]]:
		var row := PackedVector3Array()
		for i in 55:
			var x := (i - 27) * 8
			var u := (i % 18) / 18.0
			var belly := sin(PI * u)
			var sag := 10.0 * belly * float(step[1])
			var gather := cos(x * 0.20 + step[0] * 0.04) * 4 + sin(x * 0.09 - step[0] * 0.06) * 3
			var bulge: float = (20.0 + (17.0 + gather) * belly) * step[1]
			if i == 0 or i == 54:
				bulge = 0
			row.append(Vector3(x, step[0] - sag, 20.9 + bulge) * 0.001)
			if previous.is_empty() or i == 0:
				continue
			var colour: Color = seam if i % 18 <= 1 else step[2]
			cloth.set_color(colour)
			for p in [previous[i - 1], previous[i], row[i], previous[i - 1], row[i], row[i - 1]]:
				cloth.add_vertex(p)
		previous = row
	cloth.index()
	cloth.generate_normals()
	return cloth.commit()
