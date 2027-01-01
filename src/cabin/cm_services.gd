## Columbia's unoccupied crew stations. NASM2013-02663 and the Smithsonian
## CM-107 scan show paired pale sleeves with a dark lead and a coiled cord
## to port of the optics. Here the hoses are parked on the frames instead
## of loose across the cushions. Routes, fittings and sizes are estimates.
## Static, no collision or signals. Coordinates in body metres, fittings mm.
extends RefCounted

const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const STEEL := Color("666b6d")
const SILVER := Color("d6d3c4")
const SEAL := Color("242421")
const CLAMP := Color("a99b80")
const BRASS := Color("b08b4f")
const CLOTH := Color("e9e4d1")
const HOSE_SIDES := 10
const SPACING := 0.026
const SIDES := [-1.0, 1.0]

static var _cache := {}
static var _weave: StandardMaterial3D
var _metal := SurfaceTool.new()
var _sleeve := SurfaceTool.new()
var _cable := SurfaceTool.new()
var _index := {}


func build(cabin: Node3D) -> void:
	if _cache.is_empty():
		_weave = CabinMaterials.fabric(Color.WHITE)
		_weave.vertex_color_use_as_albedo = true
		_weave.vertex_color_is_srgb = true
		_generate()
	var root := Node3D.new()
	root.name = "CrewServices"
	root.set_meta("visual_only", true)
	cabin.add_child(root)
	for key in _cache:
		var batch := MeshInstance3D.new()
		batch.name = key
		batch.mesh = _cache[key]
		match key:
			"Sleeves":
				batch.material_override = _weave
			"Leads":
				batch.material_override = CabinMaterials.get_material("cable")
			_:
				batch.material_override = CabinMaterials.get_material("bare_alloy")
		root.add_child(batch)


func _generate() -> void:
	for tool: SurfaceTool in [_metal, _sleeve, _cable]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_index[tool] = 0
	# Keep the left pair clear of both the translation handle and the
	# forearm. The centre pair uses the channel between the two right seats.
	_pair(-0.860, -1.046, 0.937)
	_pair(0.240, 0.310, 0.821)
	_pair(0.860, 0.973, 0.891)
	_cache["Sleeves"] = _sleeve.commit()
	_cache["CouchFittings"] = _metal.commit()
	_metal = SurfaceTool.new()
	_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cord()
	for side: float in SIDES:
		_lower_loom(side)
	_cache["Leads"] = _cable.commit()
	_cache["BayFittings"] = _metal.commit()


# Transport the section around the bends. The sleeves have alternating
# compressed and raised rings with a wandering crease around the jacket.
# Shade those folds with the actual change in radius along the tube.
func _tube(points: PackedVector3Array, radius: float, colour: Color, sleeved := false) -> void:
	var tool := _sleeve if sleeved else _cable
	var count := HOSE_SIDES if sleeved else 6
	var across := Vector3.UP
	if absf((points[1] - points[0]).normalized().dot(across)) > 0.9:
		across = Vector3.RIGHT
	var base: int = _index[tool]
	for i in points.size():
		var along := (points[mini(i + 1, points.size() - 1)] - points[maxi(0, i - 1)]).normalized()
		var up := along.cross(across).normalized()
		across = up.cross(along)
		for j in count:
			var phi := TAU * j / count
			var normal := across * cos(phi) + up * sin(phi)
			var r := radius
			var offset := 0.0
			var slope := 0.0
			var shade := 1.0
			if sleeved:
				var angle := i * PI * 0.5 + 0.40 * sin(i * 0.63 + phi)
				r += 0.0016 * cos(angle) + 0.0006 * cos(i * 1.1 - phi * 2)
				offset = 0.0013 * sin(0.5 * i + 2 * phi)
				slope = 0.30 * sin(angle)
				shade = 0.932 + 0.068 * cos(angle)
			tool.set_color(colour.darkened(1.0 - shade))
			tool.set_normal((normal + along * slope).normalized())
			tool.add_vertex(points[i] + normal * r + along * offset)
			if i > 0:
				var a := base + j
				var b := base + (j + 1) % count
				for k in [a - count, a, b, a - count, b, b - count]:
					tool.add_index(k)
		base += count
	_index[tool] = base


func _pair(rail: float, y: float, reach: float) -> void:
	var shoulder := Vector3(0.536, y, -0.169)
	var hip := Vector3(0.536, y, 0.334)
	_manifold(rail, shoulder, -16)
	_manifold(rail, hip, 16)
	var run := Curve3D.new()
	run.bake_interval = 0.004
	run.add_point(shoulder, Vector3.ZERO, Vector3.RIGHT * 0.100)
	run.add_point(Vector3(reach - 0.087, y, 0.036), Vector3(-0.059, 0, -0.084), Vector3(0.068, 0, 0.097))
	run.add_point(Vector3(reach, y, 0.215), Vector3.FORWARD * 0.069, Vector3.BACK * 0.184)
	run.add_point(hip, Vector3.RIGHT * 0.141)
	var length := run.get_baked_length()
	var steps := ceili(length / 0.0125)
	var path := PackedVector3Array()
	var wire := PackedVector3Array()
	for i in steps + 1:
		var distance := length * i / steps
		var p := run.sample_baked(distance, true)
		var along := (run.sample_baked(distance + 0.002, true) - run.sample_baked(distance - 0.002, true)).normalized()
		var away := Vector3.UP.cross(along)
		path.append(p)
		if i % 2 == 0 or i == steps:
			wire.append(p + away * 0.016)
		if i in [roundi(0.21 * steps), roundi(0.55 * steps), roundi(0.85 * steps)]:
			_wrap(Transform3D(Basis(away, Vector3.UP, along), p))
	for side: float in SIDES:
		_tube(Transform3D(Basis.IDENTITY, Vector3.UP * side * SPACING) * path,
			0.022, CLOTH if side > 0 else Color("d9d2be"), true)
	_tube(wire, 0.0056, SEAL)


func _manifold(rail: float, end: Vector3, jack_z: float) -> void:
	var block := Fittings.new()
	var dy := 1000.0 * (rail - end.y)
	block.block(Vector3(dy * 0.5, 0, -80), Vector3(absf(dy) + 25, 28, 28), STEEL, 3)
	block.block(Vector3(0, 0, -66), Vector3(113, 68, 42), STEEL, 6)
	block.block(Vector3(0, 0, -44), Vector3(107, 61, 6), SILVER, 2)
	block.turned([[7, -42], [7, -12, SEAL], [8, -11, BRASS], [8, -4, BRASS],
		[6, 3, SEAL]], 8, Vector2(0, jack_z))
	for side: float in SIDES:
		var centre := Vector2(side * SPACING * 1000, 0)
		var paint := Color("a04132") if side < 0 else Color("376587")
		block.turned([[23, -42], [23, -34, SEAL], [25, -32, STEEL],
			[25, -23, SILVER], [23, -21, STEEL], [23, -12, paint],
			[24, -10, SILVER], [24, 1, CLAMP], [23, 3, SILVER]], 12, centre)
		for z in [-23, 23]:
			block.turned([[3, -42], [3, -38, SEAL]], 6, Vector2(side * 46, z))
	_metal.append_from(block.mesh(), 0, Transform3D(Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), end))


func _wrap(pose: Transform3D) -> void:
	# Rounded strap enclosing both hoses and the smaller lead in their valley.
	var clip := Fittings.new()
	var last := PackedVector3Array()
	for z in [-9, -7, 7, 9]:
		var ring := PackedVector3Array()
		for side: float in SIDES:
			for i in 7:
				var a := PI * i / 6.0
				var radius := 24 if absi(z) == 9 else 25
				ring.append(Vector3(side * radius * cos(a), side * (26 + radius * sin(a)), z))
		if not last.is_empty():
			clip._join(last, ring, CLAMP if z == 7 else SILVER)
		last = ring
	clip.block(Vector3(25, 0, 0), Vector3(4, 19, 13), STEEL, 1)
	_metal.append_from(clip.mesh(), 0, pose)


# Same canted rack pose as cm_lower_bay.gd. The cord's plugs seat in the
# strip above the port access door. The two leads turn into a real helix.
func _cord() -> void:
	var rack := Transform3D(CmCabin.LEB_BASIS, CmCabin.PANELS.LEB122.centre) * Transform3D(
		Basis(Vector3.UP, 0.46) * Basis(Vector3.RIGHT, 0.15), Vector3(-0.355, -0.030, 0.025))
	var wire := PackedVector3Array()
	for side: float in SIDES:
		var plug := Fittings.new()
		plug.block(Vector3(0, 0, 6), Vector3(41, 42, 14), STEEL, 3)
		plug.turned([[18, 12], [18, 22, SILVER], [15, 25, STEEL],
			[15, 34, BRASS], [10, 36, SEAL], [8, 46, SEAL]], 10)
		_metal.append_from(plug.mesh(), 0, rack.translated_local(Vector3(-0.200 + side * 0.142, 0.294, 0.011)))
	# Tangents at the first and last turns point along +Y in the rack.
	var a := Vector3(-0.342, 0.294, 0.055)
	var b := Vector3(-0.058, 0.294, 0.055)
	var first := Vector3(-0.262, 0.294, 0.082)
	var last := Vector3(-0.138, 0.294, 0.082)
	for i in 10:
		wire.append(a.bezier_interpolate(a + Vector3.BACK * 0.044, first - Vector3.UP * 0.088, first, i / 10.0))
	for i in 113:
		var angle := TAU * i / 14.0
		var centre := first.lerp(last, i / 112.0)
		wire.append(centre + Vector3(0, 0.036 * sin(angle), 0.036 * (1.0 - cos(angle))))
	for i in range(1, 11):
		wire.append(last.bezier_interpolate(last + Vector3.UP * 0.088, b + Vector3.BACK * 0.044, b, i / 10.0))
	_tube(rack * wire, 0.005, Color("b28a57"))


# The cable trunk follows the cone below the stowage, from a junction
# box aft of the seats to a second box outboard of the bay. The local
# frame has +Z into the cabin, +X running forward along a generator.
func _station(side: float, x: float, angle: float, gap: float) -> Transform3D:
	var radial := Vector3(0, side * cos(angle), sin(angle))
	var axis := (Vector3.RIGHT - radial * CmCabin.VESSEL_SLOPE).normalized()
	var front := -(radial + Vector3.RIGHT * CmCabin.VESSEL_SLOPE).normalized()
	var p := Vector3.RIGHT * x + radial * (CmCabin.wall_radius(x) - gap)
	return Transform3D(Basis(axis, front.cross(axis), front), p)


func _lower_loom(side: float) -> void:
	var start := _junction(_station(side, 0.484, 0.75, 0.006), 1)
	var end := _junction(_station(side, 1.138, 0.685, 0.006), -1)
	var curve := Curve3D.new()
	curve.add_point(start.origin, Vector3.ZERO, start.basis.z * 0.110)
	curve.add_point(end.origin, end.basis.z * 0.110)
	var length := curve.get_baked_length()
	var wires := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in 25:
		var d := length * i / 24.0
		var p := curve.sample_baked(d, true)
		var tangent := (curve.sample_baked(d + 0.002, true) - curve.sample_baked(d - 0.002, true)).normalized()
		var normal := -Vector3(0, p.y, p.z).normalized()
		var x := normal.cross(tangent).normalized()
		var frame := Transform3D(Basis(x, tangent.cross(x), tangent), p)
		for j in 3:
			var angle := 3.0 * d + TAU * j / 3.0
			wires[j].append(frame * Vector3(0.007 * cos(angle), 0.007 * sin(angle), 0))
		if i in [3, 6, 9, 12, 15, 18, 21]:
			var tie := Fittings.new()
			tie.turned([[14, -4], [14, 4, CLAMP]], 8, Vector2.ZERO, false)
			if i in [6, 18]:
				tie.block(Vector3(0, -20, 0), Vector3(18, 29, 14), STEEL, 2)
				tie.block(Vector3(0, -33, 0), Vector3(51, 9, 21), STEEL, 2)
			_metal.append_from(tie.mesh(), 0, frame)
	for j in 3:
		_tube(wires[j], 0.0063, [SEAL, Color("47443c"), Color("a99f87")][j])


func _junction(pose: Transform3D, direction: float) -> Transform3D:
	var box := Fittings.new()
	box.block(Vector3(0, 0, 1), Vector3(151, 185, 6), SEAL, 1.5)
	box.block(Vector3(0, 0, 33), Vector3(171, 208, 59), STEEL, 7)
	box.block(Vector3(0, 0, 65), Vector3(168, 204, 10), SILVER, 3)
	box.block(Vector3(0, 0, 71), Vector3(142, 168, 8), Color("929d98"), 3)
	for side: float in SIDES:
		for sign_y: float in SIDES:
			box.screw(Vector3(73 * side, 91 * sign_y, 70), 0.5 * side)
		box.block(Vector3(0, 53 * side, 75), Vector3(116, 11, 9), STEEL, 2)
	_metal.append_from(box.mesh(), 0, pose)
	var jack := Fittings.new()
	jack.turned([[24, 0], [24, 8, SEAL], [22, 9, STEEL], [22, 15, BRASS],
		[19, 17, SILVER], [17, 26, STEEL], [18, 29, SILVER], [14, 42, SEAL]], 12)
	var mount := pose * Transform3D(Basis(Vector3.UP, direction * PI / 2), Vector3(direction * 0.085, 0, 0.035))
	_metal.append_from(jack.mesh(), 0, mount)
	return mount.translated_local(Vector3.BACK * 0.041)
