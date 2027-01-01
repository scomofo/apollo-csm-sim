## Soft contact shading on Columbia's fixed switch plates. The six broad
## cabin lights do not cast individual shadows. Estimate how much light a
## fitting blocks at its foot, then sample that mask in panel space (UV2).
## The normal and roughness maps still use their own millimetre scale.
extends RefCounted

## Half-width, half-height and penumbra in mm. Only the fixed base is
## included. A turned lever, needle or guard must leave no imprint.
const PROFILES := {
	"toggle": Vector3(9, 9, 7), "rotary": Vector3(14, 14, 11),
	"breaker": Vector3(8, 8, 7), "pushbutton": Vector3(13, 10, 6),
	"numeric": Vector3(25, 7, 4), "gauge": Vector3(30, 30, 6),
	"fdai": Vector3(51, 51, 10), "dsky": Vector3(100, 120, 10),
	"lamp": Vector3(14, 9, 4), "strip": Vector3(19, 51, 5),
	"flag": Vector3(11, 7, 4), "clock": Vector3(35, 8, 5),
}
const ROUND := ["toggle", "rotary", "breaker", "gauge", "fdai"]
const PITCH_MM := 1.5
static var _cache := {}


## Only the shipped, immutable layout uses this cache. Never keep references
## to the controls or their parent cabin between flights.
static func build(cabin: CmCabin) -> void:
	for name: String in cabin.panels():
		if not name.begins_with("MDC"):
			continue
		var panel := cabin.panel_node(name)
		if not _cache.has(name):
			_cache[name] = _bake(panel)
		var faces: Dictionary = _cache[name]
		for key: StringName in faces:
			var part: MeshInstance3D = panel.get_node(NodePath(key))
			part.mesh = faces[key][0]
			part.material_override = faces[key][1]


static func _bake(panel: Node3D) -> Dictionary:
	var span: Vector2 = panel.get_meta("size_m") * 1000.0
	var dim := Vector2i((span / PITCH_MM).ceil())
	var mask := Image.create(dim.x, dim.y, false, Image.FORMAT_R8)
	mask.fill(Color.WHITE)
	var parts := [panel.get_node(str(panel.name) + "Equipment")]
	for child in panel.get_children():
		if child.has_meta("row"):
			var kind: String = child.get_meta("row").type
			if PROFILES.has(kind):
				var p: Vector3 = PROFILES[kind] * child.scale.x
				var at := Vector2(child.position.x, child.position.y) * 1000.0
				_stamp(mask, span, at, Vector2(p.x, p.y), p.z, kind in ROUND)
		elif child is MeshInstance3D and (child.name == &"Plate" or child.name.ends_with("Face")):
			parts.append(child)
	mask.generate_mipmaps()
	var texture := ImageTexture.create_from_image(mask)
	var surfaces := {}
	for part: MeshInstance3D in parts:
		var material := part.material_override.duplicate() as StandardMaterial3D
		material.ao_enabled = true
		material.ao_on_uv2 = true
		material.ao_texture = texture
		material.ao_light_affect = 0.80
		# UV2 is on the receiver only. Leave letters, luminous indicators,
		# moving hardware and their shared mesh resources alone.
		var arrays := part.mesh.surface_get_arrays(0)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var coords := PackedVector2Array()
		coords.resize(positions.size())
		for i in positions.size():
			var point := part.transform * positions[i]
			coords[i] = Vector2(0.5, 0.5) + Vector2(point.x, point.y) * 1000.0 / span
		arrays[Mesh.ARRAY_TEX_UV2] = coords
		var mapped := ArrayMesh.new()
		mapped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		surfaces[part.name] = [mapped, material]
	return surfaces


## A short, dense contact edge and a softer falloff out to the penumbra.
## Take the darker sample where adjacent fittings overlap so narrow gaps
## between meters retain some reflected light.
static func _stamp(mask: Image, span: Vector2, centre: Vector2, half_size: Vector2, blur: float, round_base: bool) -> void:
	var dim := mask.get_size()
	var pitch := span / Vector2(dim)
	var at := centre + span * 0.5
	var extent := half_size + Vector2.ONE * blur
	var lo := Vector2i(((at - extent) / pitch).floor()).max(Vector2i.ZERO)
	var hi := Vector2i(((at + extent) / pitch).ceil()).min(dim)
	for y in range(lo.y, hi.y):
		var dy := absf((y + 0.5) * pitch.y - at.y)
		for x in range(lo.x, hi.x):
			var dx := absf((x + 0.5) * pitch.x - at.x)
			var gap := sqrt(dx * dx + dy * dy) - half_size.x if round_base else maxf(dx - half_size.x, dy - half_size.y)
			if gap >= blur:
				continue
			var t := clampf(gap / blur, 0.0, 1.0)
			var light := 1.0 - 0.76 * (1.0 - t) * (1.0 - t)
			if light < mask.get_pixel(x, y).r:
				mask.set_pixel(x, y, Color(light, 0, 0))
