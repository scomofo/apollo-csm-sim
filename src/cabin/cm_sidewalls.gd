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
const LOOM_RADIUS := 0.0105
const RADIAL_SIDES := 6
const FINISH := {"Liners": "liner", "Equipment": "bare_alloy", "Harness": "cable"}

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
	_air_outlet(_frame(0.575, 34, 0.022))
	_access(_frame(0.447, 20, 0.021), 189, 261)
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
		# Recessed circular grille with seven horizontal vanes.
		var centre := Vector2(0, -_side * 26)
		part.turned([[83, 58], [83, 61, EDGE], [80, 66, CAST], [74, 66, METAL],
			[70, 63, EDGE], [67, 60, SEAL]], 36, centre)
		for i in range(-3, 4):
			var y := 17.0 * i
			var width := 2.0 * sqrt(68.0 * 68.0 - y * y)
			part.block(Vector3(0, centre.y + y, 63), Vector3(width, 6, 6), CAST)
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


func _air_outlet(pose: Transform3D) -> void:
	var part := Fittings.new()
	part.block(Vector3(0, 0, 4), Vector3(303, 315, 24), EDGE, 8)
	part.block(Vector3(0, 0, 24), Vector3(288, 303, 37), CAST, 12)
	part.block(Vector3(0, 0, 45), Vector3(251, 237, 9), SEAL, 3)
	for i in range(-6, 7):
		part.block(Vector3(0, 17 * i, 52), Vector3(244, 6, 10), EDGE)
	for side in [-1, 1]:
		part.block(Vector3(67 * side, 0, 57), Vector3(6, 241, 10), COVER, 2)
		for x in [-108, 108]:
			_screw(part, Vector3(x, side * 130, 42.5), side)
	_metal.append_from(part.mesh(), 0, pose)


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
	# Refine the two bends to about 8 degrees per chord. Long straight
	# sections need only a few cross-sections for the gentle twist.
	var steps := ceili(length / 0.007)
	var last := 0
	for i in steps + 1:
		var pose := _on_path(path, length * i / steps)
		if i == 0 or i == steps or i - last >= 5 or pose.basis.z.dot(frames[-1].basis.z) < 0.993:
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
