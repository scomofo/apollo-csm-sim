## Small fittings shared by Columbia and Eagle. Profiles are estimated, in millimetres in the panel
## frame (+Z towards the crew). Batch fixed detail into one coloured surface
## per moving part. No collision geometry, input state or signal bindings.
extends RefCounted

const DARK := Color("181b1d")
const ENAMEL := Color("303638")
const ALLOY := Color("a6a69f")
const STEEL := Color("656966")
const IVORY := Color("f4efd9")
const SAFETY := Color("b73621")

static var _finish: StandardMaterial3D
static var _cache := {}
const CORNERS := [Vector2.ONE, Vector2(-1, 1), -Vector2.ONE, Vector2(1, -1)]
var _surface := SurfaceTool.new()


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


static func installed(node: Node) -> bool:
	var row: Dictionary = node.get_meta("row", {})
	return str(row.get("panel", "")).begins_with("MDC") or row.get("panel") == "LEB122" or in_eagle(node)


static func in_eagle(node: Node) -> bool:
	var row: Dictionary = node.get_meta("row", {})
	return row.get("panel", "") in ["P1", "P2", "P3", "P4", "P5", "P6", "AOT"]


static func finish() -> StandardMaterial3D:
	if _finish == null:
		_finish = StandardMaterial3D.new()
		_finish.vertex_color_use_as_albedo = true
		_finish.vertex_color_is_srgb = true
		_finish.metallic = 0.28
		_finish.roughness = 0.36
	return _finish


## Vertex colours can be ignored for parts with a changing lamp material.
func mesh() -> ArrayMesh:
	_surface.index()
	return _surface.commit()


func _triangle(a: Vector3, b: Vector3, c: Vector3) -> void:
	# Preserve the crease between adjacent machined faces.
	_surface.set_normal((c - a).cross(b - a).normalized())
	_surface.add_vertex(a * 0.001)
	_surface.add_vertex(b * 0.001)
	_surface.add_vertex(c * 0.001)


func _join(lower: PackedVector3Array, upper: PackedVector3Array, colour: Color) -> void:
	_surface.set_color(colour)
	for i in lower.size():
		var j := (i + 1) % lower.size()
		_triangle(lower[i], upper[i], upper[j])
		_triangle(lower[i], upper[j], lower[j])


func _lid(points: PackedVector3Array, colour: Color) -> void:
	_surface.set_color(colour)
	for i in range(1, points.size() - 1):
		_triangle(points[0], points[i + 1], points[i])


## [radius, height, colour of the strip from the preceding ring].
func turned(profile: Array, sides: int = 12, centre := Vector2.ZERO, cap := true) -> void:
	var last := PackedVector3Array()
	for row in profile:
		var ring := PackedVector3Array()
		for i in sides:
			var p := centre + Vector2.from_angle(TAU * i / sides) * float(row[0])
			ring.append(Vector3(p.x, p.y, row[1]))
		if not last.is_empty():
			_join(last, ring, row[2])
		last = ring
	if cap:
		_lid(last, profile.back()[2])


## Octagonal plan with a small chamfer at the top edge.
func block(centre: Vector3, size: Vector3, colour: Color, bevel := 0.0, angle := 0.0) -> void:
	var last := PackedVector3Array()
	var h := size * 0.5
	for stage in (3 if bevel > 0.0 else 2):
		var inset := bevel if stage == 2 else 0.0
		var z := -h.z if stage == 0 else h.z - bevel + inset
		var ring := PackedVector3Array()
		var p := Vector2(h.x, h.y) - Vector2.ONE * inset
		var cut := bevel - inset * 0.5
		var offsets := [Vector2(0, cut), Vector2(cut, 0)]
		for i in 4:
			# Traverse the two ends of each clipped corner in perimeter order.
			for j in (2 if bevel > 0.0 else 1):
				var point: Vector2 = CORNERS[i] * (p - offsets[(i + j) % 2])
				var xy := point.rotated(angle)
				ring.append(centre + Vector3(xy.x, xy.y, z))
		if stage > 0:
			_join(last, ring, colour)
		else:
			var bottom := ring.duplicate()
			bottom.reverse()
			_lid(bottom, colour)
		last = ring
	_lid(last, colour)


func screw(at: Vector3, angle: float) -> void:
	turned([[2.7, at.z], [2.7, at.z + 0.5, DARK], [2.1, at.z + 1.0, ALLOY]], 12, Vector2(at.x, at.y))
	block(at + Vector3.BACK * 1.05, Vector3(3.4, 0.6, 0.1), DARK, 0.0, angle)


## Shared parts keep their original nodes, including all moving pivots.
func fit(target: MeshInstance3D, cache_key: String = "") -> void:
	if cache_key.is_empty():
		target.mesh = mesh()
	else:
		if not _cache.has(cache_key):
			_cache[cache_key] = mesh()
		target.mesh = _cache[cache_key]
	target.material_override = finish()
	target.transform = Transform3D.IDENTITY


func mount(parent: Node3D, part: String, shared := false) -> MeshInstance3D:
	var target := MeshInstance3D.new()
	target.name = part
	fit(target, part if shared else "")
	parent.add_child(target)
	return target


func bushing() -> void:
	turned([[9, 0], [9, 1.5, DARK], [8.5, 2, STEEL]])
	turned([[8, 2], [8, 4.8, ALLOY], [7.2, 5.6, STEEL]], 6)
	turned([[5.6, 5.6], [4.4, 7.4, DARK], [3.6, 7.6, STEEL]])


func lever() -> void:
	turned([[2.4, 0], [2.1, 5, STEEL], [2.8, 17, ALLOY], [3.7, 19, STEEL],
		[3.7, 21, ALLOY], [3.95, 21.5, STEEL], [4.2, 27.5, IVORY],
		[3.8, 29, IVORY], [2.5, 30, IVORY]])


func guard() -> void:
	# Pivot at the top. Side returns let the lever clear the cover at full throw.
	for side in [-1, 1]:
		block(Vector3(side * 9.5, -18, 17), Vector3(2, 36, 34), SAFETY, 0.7)
	block(Vector3(0, -18, 35), Vector3(22, 38, 4), SAFETY, 1.6)
	block(Vector3(0, -2, 2), Vector3(22, 4, 4), STEEL, 1.0)
	for i in 3:
		block(Vector3(0, -32 + 3 * i, 37.5), Vector3(17, 1.2, 1.3), SAFETY, 0.4)


func selector() -> void:
	turned([[14.6, 0], [14.6, 2, DARK], [13, 3, STEEL], [12, 4, DARK],
		[12, 13, ENAMEL], [11, 14, STEEL], [10, 14.4, DARK]], 24)
	block(Vector3(0, 0, 16), Vector3(9, 21, 8), ENAMEL, 2)
	for i in 12:
		var a := i * TAU / 12.0
		block(Vector3(sin(a), cos(a), 0) * 12 + Vector3.BACK * 8.5, Vector3(2, 1.6, 9), ENAMEL, 0.6, -a)


static func switch_part(target: MeshInstance3D, part: String) -> void:
	var shape := new()
	if not _cache.has(part):
		match part:
			"Socket": shape.bushing()
			"Bat": shape.lever()
			"Cover": shape.guard()
			"Selector": shape.selector()
	shape.fit(target, part)


static func chamfer(target: MeshInstance3D, bevel: float) -> void:
	var size: Vector3 = (target.mesh as BoxMesh).size * 1000.0
	var key := str(size) + str(bevel)
	if not _cache.has(key):
		var shape := new()
		shape.block(Vector3.ZERO, size, Color.WHITE, bevel)
		_cache[key] = shape.mesh()
	target.mesh = _cache[key]


static func readout(window: MeshInstance3D, digits: Label3D) -> void:
	chamfer(window, 1.0)
	var trim := new()
	var w := window.mesh.get_aabb().size.x * 500.0
	for side in [-1, 1]:
		trim.block(Vector3(0, side * 7, 3.6), Vector3(2 * w, 2, 3), STEEL, 0.6)
		trim.block(Vector3(side * (w - 1), 0, 3.6), Vector3(2, 12, 3), STEEL, 0.6)
	trim.mount(window, "ReadoutTrim" + str(w), true).position.z = -window.position.z
	digits.shaded = false
	digits.modulate = Color("f6e4c2")
