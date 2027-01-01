## Check the actual render triangles. Passive fittings have no physics shapes.
extends GutTest

const BATCHES := ["LEB122Equipment", "NavigationFrame", "OpticsHardware", "PortBay", "StarboardBay", "StowagePocket"]


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_racks_fit_the_pressure_vessel_and_add_no_controls() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	var mount := cabin.panel_node("LEB122")
	var total := 0
	var nearest := INF
	for key in BATCHES:
		var part: MeshInstance3D = mount.get_node(key)
		assert_true(part.get_meta("visual_only"))
		assert_eq(part.mesh.get_surface_count(), 1)
		assert_eq(part.find_children("*", "CollisionObject3D", true, false).size(), 0)
		var arrays := part.mesh.surface_get_arrays(0)
		var count: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		total += count
		var clearance := INF
		for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var p := mount.transform * (part.transform * vertex)
			nearest = minf(nearest, p.z)
			clearance = minf(clearance, CmCabin.wall_radius(p.x) - Vector2(p.y, p.z).length())
		gut.p("%s %d triangles, %.1f mm shell clearance" % [key, count, clearance * 1000])
		assert_gt(clearance, 0.0, key)
	assert_lt(total, 26000)
	var feet := 0.0
	for part: MeshInstance3D in cabin.get_node("CrewCouches").get_children():
		for vertex: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			feet = maxf(feet, (part.transform * vertex).z)
	gut.p("Couch to bay separation at least %.1f mm" % ((nearest - feet) * 1000))
	assert_gt(nearest, feet, "forwardmost footplate clears the nearest rack fitting")
	var card: Label3D = mount.get_node("NavigationFrame/StarCodes")
	for code in Stars.codes():
		assert_true(card.text.contains("%02d %s" % [code, Stars.name_of(code).to_upper()]))


## Work in mm to avoid the collision-mesh quantization of sub-mm detail.
func _triangles(mount: Node3D) -> Dictionary:
	var batches := {}
	for key in BATCHES:
		var part: MeshInstance3D = mount.get_node(key)
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = part.transform * arrays[Mesh.ARRAY_VERTEX]
		var triangles := PackedVector3Array()
		for i in arrays[Mesh.ARRAY_INDEX]:
			triangles.append(vertices[i] * 1000)
		var bounds := part.transform * part.mesh.get_aabb()
		batches[AABB(bounds.position * 1000, bounds.size * 1000)] = triangles
	return batches


func _blocked(batches: Dictionary, eye: Vector3, point: Vector3) -> bool:
	for bounds: AABB in batches:
		if bounds.intersects_segment(eye, point) == null:
			continue
		var v: PackedVector3Array = batches[bounds]
		for i in range(0, v.size(), 3):
			if Geometry3D.segment_intersects_triangle(eye, point, v[i], v[i + 1], v[i + 2]) != null:
				return true
	return false


func test_both_optical_fields_and_angle_strip_clear_the_eyecups() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.set_seat("LEB")
	var mount := cabin.panel_node("LEB122")
	var optics := cabin.items.LEB_OPTICS as Node3D
	var face := optics.get_node("Face") as MeshInstance3D
	var size: Vector2 = face.mesh.size
	var samples := PackedVector3Array()
	# Outer edges of the two 152 px radii plus the SCT / SXT identifiers
	# and the shaft, trunnion and mode strip on the common viewport.
	for x in [160, 480]:
		for i in 36:
			samples.append(Vector3(x + 152 * cos(TAU * i / 36), 174 + 152 * sin(TAU * i / 36), 0))
		for i in [8, 44, 80]:
			samples.append(Vector3(x - 160 + i, 14, 0))
	for x in range(8, 464, 24):
		samples.append(Vector3(x, 342, 0))
	var batches := _triangles(mount)
	for offset in [-32, 32]:
		var eye: Vector3 = mount.to_local(cabin.anchor.global_position) * 1000 + Vector3.RIGHT * offset
		var obscured := PackedVector3Array()
		for uv in samples:
			var local := Vector3((uv.x / 640 - 0.5) * size.x, (0.5 - uv.y / 360) * size.y, 0)
			if _blocked(batches, eye, mount.to_local(face.to_global(local)) * 1000):
				obscured.append(uv)
		assert_true(obscured.is_empty(), "obscured optics pixels at %d mm: %s" % [offset, obscured])
		var keyboard: CabinDsky = cabin.items.LEB_DSKY
		for key: Node3D in keyboard.keys.values():
			assert_false(_blocked(batches, eye, mount.to_local(key.global_position) * 1000), key.name)
		for field: Label3D in keyboard.fields.values():
			assert_false(_blocked(batches, eye, mount.to_local(field.global_position) * 1000), field.name)
		for item: Node3D in cabin.items.values():
			if item.get_parent() == mount and item is ControlBase:
				assert_false(_blocked(batches, eye, item.position * 1000 + Vector3.BACK * 3), item.name)
