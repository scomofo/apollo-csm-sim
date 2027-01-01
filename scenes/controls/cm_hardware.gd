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
const POLISH := Color("d6d1bc")
const RIM := Color("9d9b8c")
const GRIP := Color("747875")
const RUBBER := Color("0e1113")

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


func _vertex(point: Vector3, colour: Color) -> void:
	_surface.set_color(colour)
	_surface.add_vertex(point * 0.001)


## Fixed, localized wear on the crest of a bevel. Maximum polish at two
## opposing contact patches. Interpolate toward the undisturbed lower rim
## without adding another surface, a decal, or variation to the flat faces.
func _join(lower: PackedVector3Array, upper: PackedVector3Array, colour: Color,
		contact := Color.TRANSPARENT, phase := 0.0) -> void:
	var crest := PackedColorArray()
	if contact.a > 0.0:
		for i in lower.size():
			var bearing := cos(i * TAU / lower.size() - phase)
			var rub := pow(absf(bearing), 6.0) * (0.88 if bearing > 0 else 0.56)
			crest.append(colour.lerp(contact, 0.12 + rub))
	_surface.set_color(colour)
	for i in lower.size():
		var j := (i + 1) % lower.size()
		if crest.is_empty():
			_triangle(lower[i], upper[i], upper[j])
			_triangle(lower[i], upper[j], lower[j])
		else:
			# The upper profile may flatten the grip's flutes.
			_surface.set_normal((upper[j] - lower[i]).cross(upper[i] - lower[i]).normalized())
			_vertex(lower[i], colour)
			_vertex(upper[i], crest[i])
			_vertex(upper[j], crest[j])
			_surface.set_normal((lower[j] - lower[i]).cross(upper[j] - lower[i]).normalized())
			_vertex(lower[i], colour)
			_vertex(upper[j], crest[j])
			_vertex(lower[j], colour)


func _lid(points: PackedVector3Array, colour: Color) -> void:
	_surface.set_color(colour)
	for i in range(1, points.size() - 1):
		_triangle(points[0], points[i + 1], points[i])


## [radius, height, colour of the strip from the preceding ring,
## optional colour at the high points of that lip].
func turned(profile: Array, sides: int = 12, centre := Vector2.ZERO, cap := true) -> void:
	var last := PackedVector3Array()
	for row in profile:
		var ring := PackedVector3Array()
		for i in sides:
			var p := centre + Vector2.from_angle(TAU * i / sides) * float(row[0])
			ring.append(Vector3(p.x, p.y, row[1]))
		if not last.is_empty():
			_join(last, ring, row[2], row[3] if row.size() > 3 else Color.TRANSPARENT,
				0.67 + centre.x * 0.021 + centre.y * 0.031)
		last = ring
	if cap:
		_lid(last, profile.back()[2])


## Octagonal plan with a small chamfer at the top edge.
func block(centre: Vector3, size: Vector3, colour: Color, bevel := 0.0, angle := 0.0,
		contact := Color.TRANSPARENT) -> void:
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
			_join(last, ring, colour, contact if stage == 2 else Color.TRANSPARENT,
				angle + centre.x * 0.021 + centre.y * 0.031)
		else:
			var bottom := ring.duplicate()
			bottom.reverse()
			_lid(bottom, colour)
		last = ring
	_lid(last, colour)


## Flat printed graduations. One quad replaces a closed box per mark.
func stroke(centre: Vector3, size: Vector2, colour: Color, angle := 0.0) -> void:
	var points := PackedVector3Array()
	for corner in CORNERS:
		var xy: Vector2 = (corner * size * 0.5).rotated(angle)
		points.append(centre + Vector3(xy.x, xy.y, 0))
	_lid(points, colour)


## Recess the slot into two machined flats. The dark cut lies below the
## top face even when viewed from the corner of the panel.
func screw(at: Vector3, angle: float) -> void:
	var base := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crest := PackedVector3Array()
	var axis := Vector3(cos(angle), sin(angle), 0)
	var across := Vector3(-axis.y, axis.x, 0)
	for side in [-1, 1]:
		var flat := PackedVector3Array()
		for i in 7:
			var a := lerpf(0.16, PI - 0.16, i / 6.0)
			var direction: Vector3 = (axis * cos(a) + across * sin(a)) * side
			base.append(at + direction * 2.7)
			shoulder.append(at + Vector3.BACK * 0.5 + direction * 2.7)
			flat.append(at + Vector3.BACK + direction * 2.1)
		crest.append_array(flat)
		_lid(flat, ALLOY)
		var left := flat[0]
		var right := flat[-1]
		var drop := Vector3.FORWARD * 0.41
		_surface.set_color(STEEL)
		_triangle(left, left + drop, right + drop)
		_triangle(left, right + drop, right)
	_join(base, shoulder, DARK)
	_join(shoulder, crest, ALLOY, POLISH, angle)
	stroke(at + Vector3.BACK * 0.59, Vector2.from_angle(0.16) * 4.2, RUBBER, angle)


## Shared parts keep their original nodes, including all moving pivots.
func fit(target: MeshInstance3D, cache_key: String = "") -> void:
	if cache_key.is_empty():
		target.mesh = mesh()
	else:
		if not _cache.has(cache_key):
			_cache[cache_key] = mesh()
		target.mesh = _cache[cache_key]
	if cache_key in ["Socket", "ChannelSocket", "BreakerNut", "EngineRing"] or cache_key.begins_with("Fastener"):
		target.material_override = CabinMaterials.get_material("bare_alloy")
	else:
		target.material_override = finish()
	target.transform = Transform3D.IDENTITY


func mount(parent: Node3D, part: String, shared := false) -> MeshInstance3D:
	var target := MeshInstance3D.new()
	target.name = part
	fit(target, part if shared else "")
	parent.add_child(target)
	return target


func bushing() -> void:
	# Compressed gasket, lock washer, hex nut and recessed pivot socket.
	turned([[9, 0], [9, 1.25, RUBBER], [8.6, 2, STEEL, ALLOY]])
	turned([[8, 2], [8, 4.6, ALLOY], [7.1, 5.6, STEEL, POLISH]], 6)
	turned([[5.95, 5.6], [5.5, 6, ENAMEL], [4.4, 7.4, DARK], [3.6, 7.6, STEEL, ALLOY]])


## Thin folded keepers flank the exposed bats in NASM SI-98-16043.
## Leave the spring travel open along Y and the hinged covers clear.
func channel_socket() -> void:
	bushing()
	for side in [-1, 1]:
		var x: float = side * 9.5
		block(Vector3(x, 0, 7.5), Vector3(1.5, 15, 14), STEEL, 0.55, 0, POLISH)
		block(Vector3(x, 0, 1.7), Vector3(3, 17, 2.2), DARK, 0.6, 0, ALLOY)


func lever() -> void:
	# Worn edge of the ferrule, warm ivory grip with a pale rubbed crown.
	turned([[2.4, 0], [2.1, 5, STEEL], [2.8, 17, ALLOY, POLISH], [3.7, 19, STEEL],
		[3.7, 20.8, ALLOY], [3.95, 21.4, ENAMEL], [4.1, 22, Color("ad9d7e")],
		[4.2, 27.5, Color("d4cab2"), IVORY], [3.8, 29, IVORY, Color.WHITE],
		[2.5, 30, Color("e8e2cf"), IVORY]])


func guard() -> void:
	# Pivot at the top. Side returns let the lever clear the cover at full throw.
	var worn := Color("dc8864")
	for side in [-1, 1]:
		block(Vector3(side * 9.5, -18, 17), Vector3(2, 36, 34), SAFETY, 0.7, 0, worn)
	block(Vector3(0, -18, 35), Vector3(22, 38, 4), SAFETY, 1.6, 0, worn)
	block(Vector3(0, -2, 2), Vector3(22, 4, 4), STEEL, 1.0, 0, POLISH)
	for side in [-1, 1]:
		block(Vector3(side * 6, -2.4, 2.5), Vector3(6, 4.8, 5), ENAMEL, 1.1, 0, RIM)
	for i in 3:
		block(Vector3(0, -32 + 3 * i, 37.5), Vector3(17, 1.3, 1.3), SAFETY, 0.48, 0, POLISH)


func selector() -> void:
	turned([[14.6, 0], [14.6, 2, RUBBER], [13.4, 3, STEEL, POLISH], [13, 4, DARK]], 24)
	# Extrude the twelve flutes as one continuous grip. The crests
	# taper into the upper shoulder without hidden faces inside the knob.
	var foot := PackedVector3Array()
	var grip := PackedVector3Array()
	var lip := PackedVector3Array()
	var face := PackedVector3Array()
	for i in 12:
		for offset: float in [-0.12, -0.06, 0.06, 0.12]:
			var a := i * TAU / 12.0 + offset
			var direction := Vector3(cos(a), sin(a), 0)
			var radius := 12.8 if absf(offset) < 0.1 else 12.0
			foot.append(direction * radius + Vector3.BACK * 4)
			grip.append(direction * radius + Vector3.BACK * 13)
			lip.append(direction * 11.2 + Vector3.BACK * 14)
			face.append(direction * 10 + Vector3.BACK * 14.4)
	_join(foot, grip, ENAMEL, GRIP, 0.8)
	_join(grip, lip, STEEL, RIM, 0.8)
	_join(lip, face, DARK)
	_lid(face, DARK)
	block(Vector3(0, 0, 16), Vector3(9, 21, 8), ENAMEL, 2, 0, GRIP)
	# Small retainer opposite the white index.
	turned([[1.8, 20], [1.55, 20.25, DARK], [1.2, 20.4, STEEL, ALLOY]], 12, Vector2(0, -5))
	stroke(Vector3(0, -5, 20.48), Vector2(2, 0.5), DARK, -0.45)


static func switch_part(target: MeshInstance3D, part: String) -> void:
	var shape := new()
	if not _cache.has(part):
		match part:
			"Socket": shape.bushing()
			"ChannelSocket": shape.channel_socket()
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
		trim.block(Vector3(0, side * 7, 3.6), Vector3(2 * w, 2, 3), STEEL, 0.6, 0, RIM)
		trim.block(Vector3(side * (w - 1), 0, 3.6), Vector3(2, 12, 3), STEEL, 0.6, 0, RIM)
	trim.mount(window, "ReadoutTrim" + str(w), true).position.z = -window.position.z
	digits.shaded = false
	digits.modulate = Color("f6e4c2")
