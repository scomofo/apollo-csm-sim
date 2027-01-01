## Outboard liners and service fittings in CM body axes. The side windows
## and taper come from CmCabin. Equipment arrangement, wire runs, colours
## and dimensions are estimated. No switches or instrument readings.
extends RefCounted

const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const SEAL := Color("222624")
const EDGE := Color("676b65")
const CAST := Color("929992")
const COVER := Color("b4b5aa")
const METAL := Color("c5c5b7")
const LINER := Color("d8d5bf")
const COLLAR := Color("967847")
const IVORY := Color("e0e0ce")
const INK := Color("313538")
const MARK := Color("b83220")
const BRONZE := Color("be9361")
const BUCKLE := Color("406556")
const COVER_X := 0.545
const COVER_ANGLE := 26.7
const SHELF_ANGLE := 39.35
const LOOM_RADIUS := 0.0105
const RADIAL_SIDES := 5
const FINISH := {"Liners": "liner", "Equipment": "bare_alloy", "Harness": "cable"}

## Estimated legends on the worn plates. The stroke paths use grid
## points 0,1,2 on the top row through 6,7,8 on the bottom row.
const LETTERS := {
	"A": ["630258", "35"], "C": ["2068"], "E": ["2068", "35"],
	"F": ["602", "35"], "G": ["206854"], "I": ["02", "17", "68"],
	"K": ["06", "23", "38"], "L": ["068"], "N": ["6082"],
	"O": ["02860"], "P": ["60253"], "S": ["203586"], "T": ["02", "17"],
	"U": ["0682"], "W": ["06482"],
}

# Two static assemblies shared by all cabin instances. Three surfaces
# per side let the wall lining, metal fittings and jackets be culled
# independently, without one draw call per screw, strand or tie.
static var _cache := {}

var _side: float
var _skin := SurfaceTool.new()
var _metal := SurfaceTool.new()
var _wire := SurfaceTool.new()
var _index := 0


func build(cabin: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		_side = side
		if not _cache.has(side):
			_cache[side] = _make_wall()
		var root := Node3D.new()
		root.name = "LeftSidewall" if side < 0 else "RightSidewall"
		root.set_meta("visual_only", true)
		cabin.add_child(root)
		for key in _cache[side]:
			var batch := MeshInstance3D.new()
			batch.name = key
			batch.mesh = _cache[side][key]
			batch.material_override = CabinMaterials.get_material(FINISH[key])
			root.add_child(batch)


func _make_wall() -> Dictionary:
	for surface: SurfaceTool in [_skin, _metal, _wire]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_index = 0
	_liners()
	# Port pairs face one another across the lower aft corner of
	# the reveal. Both bundles terminate in metal strain reliefs.
	var lower := _frame(0.462, -5.5, 0.022)
	var upper := _frame(0.912, 13.3, 0.022)
	_junction(lower, 226, 266, true)
	_junction(upper, 306, 184, false)
	for i in 2:
		var u := -0.029 if i == 0 else 0.029
		var start := _port(lower, u, 0.133)
		var end := _port(upper, u, -0.092)
		_loom(start, end, i)
	_equipment_bay()
	_access(_frame(1.074, -4.1, 0.021), 305, 220)
	_skin.index()
	return {"Liners": _skin.commit(), "Equipment": _metal.commit(), "Harness": _wire.commit()}


## X is the axial station in metres. Angle rises from the lateral axis
## towards the hatch on either wall. Depth is measured radially inward.
func _point(x: float, angle: float, depth: float) -> Vector3:
	var a := deg_to_rad(angle)
	var r := CmCabin.wall_radius(x) - depth
	return Vector3(x, _side * cos(a) * r, -sin(a) * r)


func _inward(p: Vector3) -> Vector3:
	return -(Vector3(0, p.y, p.z).normalized() + Vector3.RIGHT * CmCabin.VESSEL_SLOPE).normalized()


## X follows the shell generator. Local Z points towards the crew.
func _frame(x: float, angle: float, depth: float) -> Transform3D:
	var p := _point(x, angle, depth)
	var normal := _inward(p)
	var across := normal.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(across.cross(normal), across, normal), p)


func _liners() -> void:
	# The 65 mm side skirt spans x=0.775..1.305 and 19.5°..39.9°.
	# Leave the upper strip clear of the forward window at 47.1°.
	_panel(0.295, 0.626, -12.2, 5.2, 0.010, COVER)
	_panel(0.631, 1.168, -12.2, 5.2, 0.012, LINER)
	_panel(1.173, 1.347, -12.2, 5.2, 0.010, COVER)
	_panel(0.295, 0.654, 5.38, 19.3, 0.011, LINER)
	_panel(0.659, 1.058, 5.38, 19.3, 0.011, COVER)
	_panel(1.063, 1.347, 5.38, 19.3, 0.011, LINER)
	_panel(0.295, 0.46, 19.48, 40.2, 0.012, COVER)
	_panel(0.465, 0.769, 19.48, 40.2, 0.012, LINER)
	_panel(1.311, 1.347, 19.48, 40.2, 0.012, EDGE)
	_panel(0.295, 1.347, 40.38, 45.2, 0.012, COVER)
	_panel(0.283, 0.303, -12.2, 46.5, 0.026, EDGE)
	_panel(0.292, 1.347, 45.35, 46.6, 0.023, EDGE)
	for x in [0.324, 0.604, 0.687, 1.027, 1.101, 1.318]:
		for angle in [4.3, 18.4, 44.3]:
			var head := Fittings.new()
			head.turned([[5, 0], [4, 2, METAL]], 8)
			head.block(Vector3(0, 0, 2), Vector3(6, 0.9, 0.4), SEAL, 0, x * angle)
			_metal.append_from(head.mesh(), 0, _frame(x, angle, 0.012))


## Radial strips follow the tapered wall. The narrow bevel returns to
## the pressure shell rather than leaving a gap at oblique viewpoints.
func _panel(x0: float, x1: float, a0: float, a1: float, depth: float, colour: Color) -> void:
	var n := ceili((a1 - a0) / 2.5)
	var prev := PackedVector3Array()
	for i in n + 3:
		var a := lerpf(a0 + 0.14, a1 - 0.14, clampf(float(i - 1) / n, 0, 1))
		var edge := i == 0 or i == n + 2
		if edge:
			a = a0 if i == 0 else a1
		var d := 0.001 if edge else depth
		var rim := PackedVector3Array([_point(x0, a, 0.001), _point(x0 + 0.003, a, d),
			_point(x1 - 0.003, a, d), _point(x1, a, 0.001)])
		if i > 0:
			for j in 3:
				var paint := colour if j == 1 and i > 1 and not edge else EDGE
				var p := prev[j]
				var q := prev[j + 1]
				var r := rim[j + 1]
				var s := rim[j]
				var normal := (q - p).cross(s - p).normalized() * -_side
				_skin.set_color(paint)
				_skin.set_normal(normal)
				for v in ([p, q, r, p, r, s] if _side > 0 else [p, r, q, p, s, r]):
					_skin.add_vertex(v)
		prev = rim


## Flat equipment is built in its own tangent plane, in millimetres.
## A lower mounting flange spans the small gap to the curved liner.
func _junction(pose: Transform3D, w: float, h: float, tall: bool) -> void:
	var part := Fittings.new()
	part.block(Vector3(0, 0, -2), Vector3(w + 18, h + 18, 14), EDGE, 5)
	part.block(Vector3(0, 0, 24), Vector3(w, h, 46), CAST, 5)
	part.block(Vector3(0, 0, 48), Vector3(w + 3, h + 3, 5), SEAL, 1.5)
	part.block(Vector3(0, 0, 54), Vector3(w, h, 9), COVER, 3)
	for sign_x in [-1, 1]:
		for sign_y in [-1, 1]:
			_screw(part, Vector3(sign_x * (w / 2 - 13), sign_y * (h / 2 - 13), 58.5), sign_x * 0.4)
	if tall:
		# Six-spoke circular cover visible on both Smithsonian side bays.
		var centre := Vector2(0, -_side * 26)
		part.turned([[66, 58], [66, 63, EDGE], [62, 69, INK],
			[57, 69, EDGE], [56, 61, INK], [54, 61, CAST]], 20, centre)
		for i in 6:
			var a := TAU * i / 6 + 0.18
			var spoke := centre + Vector2.from_angle(a) * 34
			part.block(Vector3(spoke.x, spoke.y, 65), Vector3(45, 8, 8), INK, 0, a)
		part.turned([[21, 61], [19, 69, INK], [8, 70, EDGE]], 12, centre)
		for x in [-43, 43]:
			var at := Vector2(x, _side * 82)
			part.turned([[26, 58], [26, 62, EDGE], [23, 64, METAL], [19, 64, SEAL]], 18, at)
			part.turned([[17, 64], [17, 79, EDGE], [14, 82, CAST]], 10, at)
			part.block(Vector3(at.x, at.y, 82), Vector3(18, 3, 1), SEAL, 0.0, 0.3)
	else:
		# Removable cover with cast stiffening ribs and two captive clips.
		for i in range(-4, 5):
			part.block(Vector3(i * 23, 0, 63), Vector3(11, 131, 11), CAST, 3)
		for x in [-125, 125]:
			_clip(part, x, 0, 59)
	_metal.append_from(part.mesh(), 0, pose)


static func _screw(part: Fittings, p: Vector3, angle: float) -> void:
	part.turned([[3.0, p.z], [2.6, p.z + 1.2, METAL]], 8, Vector2(p.x, p.y))
	part.block(p + Vector3.BACK * 1.2, Vector3(3.8, 0.7, 0.3), SEAL, 0.0, angle)


static func _clip(part: Fittings, x: float, y: float, z: float) -> void:
	part.block(Vector3(x, y, z + 1), Vector3(28, 55, 4), EDGE, 1)
	part.block(Vector3(x, y, z + 6), Vector3(17, 38, 9), METAL, 2)
	part.block(Vector3(x, y + 8, z + 10), Vector3(22, 9, 4), SEAL, 1)
	for dy in [-22, 22]:
		_screw(part, Vector3(x, y + dy, z + 3), 1.3)


func _access(pose: Transform3D, w: float, h: float) -> void:
	var part := Fittings.new()
	part.block(Vector3(0, 0, 1), Vector3(w, h, 16), EDGE, 5)
	part.block(Vector3(0, 0, 11), Vector3(w - 11, h - 11, 12), LINER, 4)
	for side in [-1, 1]:
		_clip(part, (w / 2 - 29) * side, 0, 17)
		part.block(Vector3(0, side * (h / 2 - 35), 18), Vector3(w - 50, 18, 13), COVER, 6)
	_metal.append_from(part.mesh(), 0, pose)


## Rotate the right drawing so that markings stay upright when facing
## the outboard wall. Both assemblies use +Z toward their respective seats.
func _bay_mount(x: float, angle: float, depth: float) -> Transform3D:
	var mount := _frame(x, angle, depth)
	if _side > 0:
		mount.basis = Basis(-mount.basis.x, -mount.basis.y, mount.basis.z)
	return mount


## The Smithsonian Hull and Graffiti meshes show different doors at
## the crew's shoulders, a vent strip on the left, dark plates and red
## fasteners. See docs/CM107_CALIBRATION.md. Mechanisms, inscriptions
## and mounting points on the simulator's cone are estimates.
func _equipment_bay() -> void:
	var plate := Fittings.new()
	var gear := Fittings.new()
	var shelf := Fittings.new()
	var foot := Fittings.new()
	var pose := _bay_mount(COVER_X, COVER_ANGLE, 0.037)
	# The dark return and pale pressed rim make the edge visible along
	# the taper. Keep the larger painted covers in the liner batch.
	plate.block(Vector3(0, 0, -4), Vector3(458, 438, 15), EDGE, 5)
	plate.block(Vector3(0, 0, 4), Vector3(451, 430, 9), SEAL, 3)
	if _side < 0:
		_port_door(plate, gear)
		_perforated_rail(shelf)
		_recessed_plug(foot)
	else:
		_starboard_door(plate, gear)
		_locker(shelf)
		_socket_row(foot)
	_skin.append_from(plate.mesh(), 0, pose)
	_metal.append_from(gear.mesh(), 0, pose)
	_metal.append_from(shelf.mesh(), 0, _bay_mount(COVER_X, SHELF_ANGLE, 0.023))
	_metal.append_from(foot.mesh(), 0, _bay_mount(COVER_X, 12.9, 0.023))


## Centre-retained hatches on the port wall have a broad leaf and
## regularly spaced fasteners on their aft hinge strip.
static func _port_door(plate: Fittings, gear: Fittings) -> void:
	plate.block(Vector3(0, 0, 12), Vector3(443, 422, 13), IVORY, 6)
	gear.block(Vector3(-208, 0, 20), Vector3(24, 401, 7), EDGE, 2)
	for i in range(-4, 5):
		gear.block(Vector3(-213, i * 43, 25), Vector3(10, 38, 11), CAST if i % 2 else METAL)
		_screw(gear, Vector3(-202, i * 43, 23.5), 0.47 * i)
	# Raised inspection plug in the upper forward corner.
	gear.block(Vector3(155, 142, 20), Vector3(91, 92, 6), EDGE, 3)
	gear.block(Vector3(155, 142, 24), Vector3(85, 86, 5), COVER, 2)
	_keyhole(gear, Vector3(154, 143, 27), false)
	_folded_pull(gear, Vector3(-63, 130, 18.5))
	gear.block(Vector3(-25, 16, 19), Vector3(162, 84, 4), METAL, 2)
	_keyhole(gear, Vector3(-56, 16, 21), true)
	_word(gear, "OPEN", Vector3(16, 26, 21.6), 10, INK)
	_word(gear, "LOCK", Vector3(16, 6, 21.6), 10, INK)
	_keyhole(gear, Vector3(69, 172, 19), true)
	_keyhole(gear, Vector3(-136, -153, 19), false)
	# Dark instruction plates step around the lower access point.
	_badge(gear, Vector3(123, -141, 19), Vector2(153, 77), "STOWAGE")
	_badge(gear, Vector3(150, -71, 19), Vector2(99, 52), "LOCK")
	for x in [-130, 10, 120]:
		_screw(gear, Vector3(x, -191, 18.5), 0.6)
	_screw(gear, Vector3(-141, 180, 18.5), 1.5)


## Starboard shows a stepped door return between a narrow connector
## strip and a pair of dark nameplates beside a green folding catch.
static func _starboard_door(plate: Fittings, gear: Fittings) -> void:
	plate.block(Vector3(53, 0, 13), Vector3(336, 422, 18), LINER, 3)
	plate.block(Vector3(53, 159, 24), Vector3(329, 93, 5), IVORY, 2)
	plate.block(Vector3(-145, 0, 18), Vector3(50, 429, 34), IVORY, 5)
	gear.block(Vector3(-196, 4, 11), Vector3(47, 377, 13), CAST, 3)
	for u in [-1, 1]:
		for i in 6:
			var at := Vector2(-196 + u * 10, 149 - 20 * i if i < 3 else -33 - 20 * i)
			gear.turned([[7.3, 17], [6.7, 20, METAL], [5, 20, INK], [4, 18, SEAL]], 8, at)
	_keyhole(gear, Vector3(-145, 12, 35), true)
	_folded_pull(gear, Vector3(52, 158, 26.5))
	_badge(gear, Vector3(-74, 27, 22), Vector2(52, 102), "LIFT")
	_badge(gear, Vector3(-14, 27, 22), Vector2(52, 102), "PULL")
	gear.block(Vector3(83, 27, 25), Vector3(98, 69, 8), EDGE, 4)
	gear.block(Vector3(83, 27, 33), Vector3(90, 63, 12), CAST, 5)
	for side in [-1, 1]:
		gear.block(Vector3(83, 27 + side * 17, 49), Vector3(79, 11, 32), BUCKLE, 3)
		_screw(gear, Vector3(54, 27 + side * 17, 65), 0.45)
	gear.block(Vector3(119, 27, 56), Vector3(21, 41, 19), BUCKLE, 4, 0, METAL)
	gear.block(Vector3(56, 27, 46), Vector3(11, 32, 11), BRONZE)
	for x in [-54, 158]:
		_screw(gear, Vector3(x, 158, 26.5), 1.1)
		gear.block(Vector3(x, -170, 26), Vector3(72, 26, 9), EDGE, 2)
		gear.block(Vector3(x, -170, 33), Vector3(63, 13, 10), METAL, 2)


## The four rows have open slots between the pressed webs. Faces of
## the backplate remain visible through them at oblique angles.
static func _perforated_rail(part: Fittings) -> void:
	part.block(Vector3(0, 0, 3), Vector3(450, 110, 18), EDGE, 6)
	part.block(Vector3(0, 0, 12), Vector3(432, 102, 4), SEAL)
	for j in range(-2, 3):
		part.block(Vector3(0, j * 20, 19), Vector3(402, 9, 13), METAL)
	for i in range(-10, 11):
		part.block(Vector3(i * 20, 0, 19), Vector3(9, 89, 12), METAL)
	for s in [-1, 1]:
		part.block(Vector3(s * 213, 0, 18), Vector3(21, 98, 19), CAST, 2)
		_screw(part, Vector3(s * 213, 0, 27.5), s * 0.6)
	part.block(Vector3(-60, 0, 26), Vector3(45, 87, 7), CAST, 1)
	_keyhole(part, Vector3(-60, 0, 30), true)


static func _locker(part: Fittings) -> void:
	part.block(Vector3(0, 0, 1), Vector3(448, 114, 15), EDGE, 4)
	part.block(Vector3(0, 0, 25), Vector3(415, 103, 48), Color("676e58"), 9)
	part.block(Vector3(0, 0, 48), Vector3(415, 101, 9), SEAL, 3)
	part.block(Vector3(0, 0, 60), Vector3(410, 99, 16), Color("8a9076"), 6)
	for s in [-1, 1]:
		var x: float = s * 127
		part.block(Vector3(x, 0, 69), Vector3(26, 94, 8), INK, 2)
		part.block(Vector3(x, -5, 73), Vector3(32, 42, 7), BRONZE, 2)
		part.block(Vector3(x, 6, 79), Vector3(18, 35, 9), METAL, 2)
		part.stroke(Vector3(x, 0, 84), Vector2(10, 3), SEAL)
	_word(part, "STOWAGE", Vector3(0, 0, 68.5), 13, IVORY)


static func _recessed_plug(part: Fittings) -> void:
	part.block(Vector3(0, 0, 6), Vector3(387, 138, 16), EDGE, 4)
	part.block(Vector3(0, 0, 14), Vector3(368, 130, 7), CAST, 2)
	part.block(Vector3(100, 0, 18), Vector3(151, 112, 9), INK, 3)
	for s in [-1, 1]:
		part.block(Vector3(100 + s * 72, 0, 34), Vector3(8, 109, 29), METAL)
	for x in [70, 130]:
		part.turned([[24, 22], [24, 31, EDGE], [19, 36, BRONZE],
			[16, 36, INK], [15, 29, SEAL]], 12, Vector2(x, -14))
	part.block(Vector3(96, 31, 43), Vector3(73, 16, 17), IVORY, 4, 0.27)
	_badge(part, Vector3(-68, 0, 18), Vector2(121, 72), "ACCESS")


static func _socket_row(part: Fittings) -> void:
	part.block(Vector3(0, 0, 3), Vector3(391, 134, 16), EDGE, 3)
	part.block(Vector3(0, 0, 15), Vector3(376, 120, 17), INK, 3)
	for row in [-1, 1]:
		for i in range(-4, 5):
			var at := Vector2(i * 38, row * 25)
			part.turned([[14, 23], [12, 28, CAST], [10, 28, SEAL], [9, 36, EDGE]], 8, at)
			part.stroke(Vector3(at.x, at.y, 36.6), Vector2(10, 1.7), METAL, 0.22)
	for s in [-1, 1]:
		part.block(Vector3(0, s * 54, 26), Vector3(365, 6, 13), METAL)


## Folded pull on two pivots. The open space under the bar and the
## two recesses in the keeper are visible when viewed from the couch.
static func _folded_pull(part: Fittings, p: Vector3) -> void:
	part.block(p + Vector3(0, 0, 2), Vector3(144, 70, 6), CAST, 3)
	part.block(p + Vector3(0, 1, 5), Vector3(94, 57, 3), EDGE, 1)
	part.block(p + Vector3(0, 1, 7), Vector3(86, 51, 2), INK)
	for s in [-1, 1]:
		var lug := p + Vector3(s * 54, 15, 0)
		part.block(lug + Vector3.BACK * 10, Vector3(28, 27, 14), COVER, 4, 0, METAL)
		part.block(lug + Vector3(0, -14, 20), Vector3(11, 40, 9), METAL, 2)
		part.turned([[7, p.z + 23], [7, p.z + 26, EDGE], [4, p.z + 27, BRONZE]], 8,
			Vector2(lug.x, lug.y))
		_screw(part, p + Vector3(s * 60, -22, 5), s * 0.7)
	part.block(p + Vector3(0, -17, 20), Vector3(115, 12, 10), METAL, 3, 0, IVORY)
	part.block(p + Vector3(0, -17, 20), Vector3(73, 14, 13), EDGE, 3, 0, METAL)


static func _keyhole(part: Fittings, centre: Vector3, red: bool) -> void:
	var c := MARK if red else EDGE
	var p := Vector2(centre.x, centre.y)
	var z := centre.z
	part.turned([[18, z - 1], [18, z + 1, EDGE], [14, z + 4, c],
		[10, z + 4, c], [9, z + 1, SEAL]], 12, p)
	part.stroke(centre + Vector3.BACK * 1.4, Vector2(12, 2), CAST, -0.38)
	if not red:
		for j in 10:
			var a := (-0.4 + 0.08 * j) * PI
			part.stroke(centre + Vector3(cos(a) * 27, sin(a) * 27, 0.5), Vector2(7.5, 2), INK, a + PI / 2)
		part.stroke(centre + Vector3(15, 23, 0.5), Vector2(9, 2), INK, 0.22)
		part.stroke(centre + Vector3(12, 20, 0.5), Vector2(9, 2), INK, 1.3)
	for s in [-1, 1]:
		part.stroke(centre + Vector3(19 * s, 0, 0.5), Vector2(2, 36), c)
		part.stroke(centre + Vector3(0, 19 * s, 0.5), Vector2(36, 2), c)


static func _word(part: Fittings, word: String, p: Vector3, h: float, colour: Color) -> void:
	var w := h * 0.65
	for i in word.length():
		var origin := Vector3(w * 1.47 * (i - (word.length() - 1) * 0.5) - w * 0.5, h * 0.5, 0)
		for path: String in LETTERS[word[i]]:
			var last := Vector3.ZERO
			for j in path.length():
				var digit := int(path[j])
				var next := p + origin + Vector3((digit % 3) * w * 0.5, -(digit / 3) * h * 0.5, 0)
				var delta := next - last
				if j:
					part.stroke((next + last) / 2, Vector2(delta.length() + h * 0.12, h * 0.14), colour, atan2(delta.y, delta.x))
				last = next


static func _badge(part: Fittings, p: Vector3, size: Vector2, word: String) -> void:
	part.block(p + Vector3.BACK, Vector3(size.x, size.y, 4), EDGE, 1)
	part.stroke(p + Vector3.BACK * 3.3, size - Vector2.ONE * 4, INK)
	_word(part, word, p + Vector3.BACK * 3.8, minf(12, size.x * 0.78 / word.length()), LINER)
	for s in [-1, 1]:
		part.stroke(p + Vector3(0, s * size.y * 0.33, 3.8), Vector2(size.x * 0.76, 1.3), LINER)


## Turn the stepped receptacle, knurled locking ring and rubber boot on
## the side of the enclosure. Return the outlet frame for the cable run.
func _port(pose: Transform3D, x: float, y: float) -> Transform3D:
	var axis := pose.basis.y * (-_side * signf(y))
	var socket := Transform3D(Basis(pose.basis.x, axis.cross(pose.basis.x), axis),
		pose * Vector3(x, -_side * y, 0.024))
	var part := Fittings.new()
	part.block(Vector3(0, 0, 2), Vector3(44, 41, 6), EDGE, 2)
	part.turned([[19, 4], [19, 9, METAL], [17, 11, EDGE], [17, 15, EDGE],
		[21, 16, COLLAR], [21, 26, COLLAR], [18, 28, METAL], [16, 28, SEAL],
		[14, 38, SEAL], [16, 40, EDGE], [16, 43, METAL], [13, 44, SEAL],
		[12, 51, SEAL]], 12)
	for i in 12:
		var a := i * TAU / 12.0
		part.block(Vector3(20.6 * cos(a), 20.6 * sin(a), 21), Vector3(2, 2, 8), EDGE, 0.0, a)
	_metal.append_from(part.mesh(), 0, socket)
	return socket.translated_local(Vector3.BACK * 0.050)


## The first and last tangents come from the backshells. The two bends
## straddle a section parallel to a generator on the conical shell.
func _loom(start: Transform3D, end: Transform3D, index: int) -> void:
	var path := Curve3D.new()
	path.bake_interval = 0.006
	var angle := 6.2 if index == 0 else 4.6
	var turn := _frame(start.origin.x + 0.124, angle, 0.052)
	var heel := _frame(end.origin.x - 0.066, angle, 0.052)
	path.add_point(start.origin, Vector3.ZERO, start.basis.z * 0.093)
	path.add_point(turn.origin, turn.basis.x * -0.096, turn.basis.x * 0.074)
	path.add_point(heel.origin, heel.basis.x * -0.074, heel.basis.x * 0.046)
	path.add_point(end.origin, end.basis.z * 0.040)
	var length := path.get_baked_length()
	var frames: Array[Transform3D] = []
	# Refine the two bends to about 11 degrees per chord. Long straight
	# sections need only a few cross-sections for the gentle twist.
	var steps := ceili(length / 0.007)
	var last := 0
	for i in steps + 1:
		var pose := _on_path(path, length * i / steps)
		if i == 0 or i == steps or i - last >= 5 or pose.basis.z.dot(frames[-1].basis.z) < 0.982:
			frames.append(pose)
			last = i
	# Six insulated conductors touch along their lengths. Omit the
	# hidden core and vary the lay through the elbows.
	var colours := [LINER, COVER, Color("897755"), LINER, METAL, Color("b39e73")]
	if index == 1:
		colours = [Color("60645f"), EDGE, SEAL, Color("515e60"), EDGE, SEAL]
	for i in 6:
		_strand(frames, i, colours[i])
	var ties := floori(length / 0.041)
	for i in range(1, ties):
		var at := _on_path(path, length * i / ties)
		if i % 5 == 3:
			_saddle(at)
		else:
			var band := Fittings.new()
			var thread := SEAL if index == 0 else LINER
			band.turned([[11.1, -1.7], [11.1, 1.7, thread]], 10, Vector2.ZERO, false)
			band.block(Vector3(0, 11.1, 0), Vector3(4, 1.7, 5), thread)
			_metal.append_from(band.mesh(), 0, at)


## Align every cross-section with the local wall normal, so that a
## changing tangent cannot flip the bundle or the clamp feet over.
func _on_path(path: Curve3D, distance: float) -> Transform3D:
	var p := path.sample_baked(distance, true)
	var tangent := (path.sample_baked(distance + 0.002, true) - path.sample_baked(distance - 0.002, true)).normalized()
	var x := _inward(p).cross(tangent).normalized()
	return Transform3D(Basis(x, tangent.cross(x), tangent), p)


func _strand(frames: Array[Transform3D], strand: int, colour: Color) -> void:
	_wire.set_color(colour)
	for i in frames.size():
		var pose := frames[i]
		var angle := TAU * strand / 6.0 + 2.8 * pose.origin.distance_to(frames[0].origin)
		pose.origin += (pose.basis.x * cos(angle) + pose.basis.y * sin(angle)) * 0.0064
		for j in RADIAL_SIDES:
			var phi := TAU * j / RADIAL_SIDES
			var normal := pose.basis.x * cos(phi) + pose.basis.y * sin(phi)
			_wire.set_normal(normal)
			_wire.add_vertex(pose.origin + normal * 0.0037)
			if i > 0:
				var a := _index + j
				var b := _index + (j + 1) % RADIAL_SIDES
				for k in [a - RADIAL_SIDES, a, b, a - RADIAL_SIDES, b, b - RADIAL_SIDES]:
					_wire.add_index(k)
		_index += RADIAL_SIDES


## A rubber-lined split clamp, screwed into a raised saddle. Each foot
## extends back to the liner at its own station along the bend.
func _saddle(pose: Transform3D) -> void:
	var p := pose.origin
	var inset := CmCabin.wall_radius(p.x) - Vector2(p.y, p.z).length()
	var depth := (inset - 0.009) / _inward(p).dot(pose.basis.y) / sqrt(1.0 + CmCabin.VESSEL_SLOPE ** 2)
	var h := (depth - LOOM_RADIUS) * 1000.0
	var part := Fittings.new()
	part.block(Vector3(0, -11 - h / 2, 0), Vector3(42, h, 21), EDGE, 2)
	part.turned([[10, -9], [12, -9, SEAL], [12, -6, SEAL], [14, -6, METAL],
		[14, 6, METAL], [12, 6, EDGE], [12, 9, SEAL], [10, 9, SEAL]], 10, Vector2.ZERO, false)
	_metal.append_from(part.mesh(), 0, pose)
	var feet := Fittings.new()
	feet.block(Vector3(0, 0, -10), Vector3(48, 15, 3), METAL, 0.75)
	for x in [-18, 18]:
		_screw(feet, Vector3(x, 0, -8.5), 0.5)
	_metal.append_from(feet.mesh(), 0, pose * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO))
