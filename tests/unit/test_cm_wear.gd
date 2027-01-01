## Inspect installed geometry and vertex colours independently of lighting.
## Raised edges may catch the crew's hands. Printed faces and clear apertures
## stay unchanged, and all wear goes into the existing batches.
extends GutTest

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const Console := preload("res://src/cabin/cm_console.gd")


func before_each() -> void:
	Bus.reset()


## Highest visible facet under a panel-local coordinate. Inputs and results
## in millimetres, so the checks can use the same datum as the drawings.
func _height_mm(mesh: Mesh, point: Vector2) -> float:
	# get_faces() snaps tiny details to the collision mesh grid. Sample
	# the rendered vertices in mm so sub-mm facets retain their area.
	var from := Vector3(point.x, point.y, 50)
	var to := from + Vector3.FORWARD * 55
	var top := -INF
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(from, to, vertices[indices[i]] * 1000,
			vertices[indices[i + 1]] * 1000, vertices[indices[i + 2]] * 1000)
		if hit != null:
			top = maxf(top, hit.z)
	return top


func _sample(contact: Color) -> ArrayMesh:
	var piece := Hardware.new()
	piece.block(Vector3.ZERO, Vector3(36, 10, 4), Hardware.ENAMEL, 1.0, 0, contact)
	return piece.mesh()


func test_contact_polish_is_deterministic_and_only_on_the_bevel() -> void:
	var sample := _sample(Hardware.POLISH)
	var plain := _sample(Color.TRANSPARENT)
	assert_eq(sample.get_surface_count(), 1)
	assert_eq(sample.get_faces(), plain.get_faces(), "polish adds no geometry")
	var arrays := sample.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_eq(colours, _sample(Hardware.POLISH).surface_get_arrays(0)[Mesh.ARRAY_COLOR])
	var highlights := 0
	var on_flat := 0
	var strongest := 0.0
	var weakest := 1.0
	for i in colours.size():
		if colours[i].r > Hardware.ENAMEL.r + 0.01:
			highlights += 1
			strongest = maxf(strongest, colours[i].r)
			weakest = minf(weakest, colours[i].r)
			if normals[i].z < 0.1 or normals[i].z > 0.99 or vertices[i].z < 0.00199:
				on_flat += 1
	assert_gt(highlights, 0)
	assert_eq(on_flat, 0, "neither the label face nor the recess has a wear pattern")
	assert_gt(strongest - weakest, 0.3, "concentrated contact patches")


func test_slotted_fastener_has_a_real_recess_at_each_angle() -> void:
	for angle in [0.0, 0.57, -1.3]:
		var screw := Hardware.new()
		screw.screw(Vector3.ZERO, angle)
		var mesh := screw.mesh()
		assert_lt(mesh.get_faces().size() / 3, 80)
		assert_almost_eq(_height_mm(mesh, Vector2.from_angle(angle) * 0.84), 0.59, 0.01)
		for side in [-1.0, 1.0]:
			assert_almost_eq(_height_mm(mesh, Vector2.from_angle(angle + PI / 2) * side), 1.0, 0.01)


func test_field_gasket_is_recessed_and_clear_of_lettering() -> void:
	var console := Console.new()
	console._parts = Hardware.new()
	console._field(0, 0, 110, 58)
	var mesh := console._parts.mesh()
	assert_eq(mesh.get_surface_count(), 1)
	assert_almost_eq(_height_mm(mesh, Vector2(3, 2)), 0.45, 0.01, "below the 1 mm ink plane")
	assert_almost_eq(_height_mm(mesh, Vector2(52.4, 0)), 0.275, 0.01, "compressed gasket")
	assert_almost_eq(_height_mm(mesh, Vector2(54, 0)), 2.0, 0.01, "raised rim")


func test_worn_parts_keep_shared_geometry_and_existing_switch_envelopes() -> void:
	for part in ["Socket", "Bat", "Cover", "Selector"]:
		var a := MeshInstance3D.new()
		var b := MeshInstance3D.new()
		add_child_autofree(a)
		add_child_autofree(b)
		Hardware.switch_part(a, part)
		Hardware.switch_part(b, part)
		assert_same(a.mesh, b.mesh)
		assert_same(a.material_override, b.material_override)
		assert_eq(a.mesh.get_surface_count(), 1)
		var limit_triangles: int = {"Socket": 175, "Bat": 250, "Cover": 400, "Selector": 620}[part]
		assert_lte(a.mesh.surface_get_array_index_len(0) / 3, limit_triangles, part)
		assert_eq(a.get_child_count(), 0, "no extra mesh or hit target")
		var bounds := a.mesh.get_aabb()
		var limit_mm: float = {"Socket": 7.6, "Bat": 30.0, "Cover": 38.2, "Selector": 20.72}[part]
		assert_lte(bounds.end.z * 1000, limit_mm + 0.001, part)
		if part == "Socket":
			assert_same(a.material_override, CabinMaterials.get_material("bare_alloy"))


func test_fdai_retainer_leaves_the_opening_and_scale_clear() -> void:
	var dial: Node3D = preload("res://scenes/instruments/fdai.tscn").instantiate()
	add_child_autofree(dial)
	var mesh: Mesh = dial.get_node("Bezel").mesh
	assert_eq(mesh.get_surface_count(), 1)
	assert_lt(mesh.get_faces().size() / 3, 3500)
	assert_eq(_height_mm(mesh, Vector2(15, 16)), -INF, "unobstructed ball")
	assert_almost_eq(_height_mm(mesh, Vector2(41, 0.2)), 23.0, 0.01, "roll scale datum")
	assert_almost_eq(_height_mm(mesh, Vector2(38, 0.2)), 23.4, 0.01, "printed index above the face")
	assert_gt(_height_mm(mesh, Vector2(35.8, 35.8)), 7.4, "retainer outside the scale")
