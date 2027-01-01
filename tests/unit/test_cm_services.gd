## Inspect the visible surfaces, including the flexible parts. No control or
## powered indication should be attached to any of the parked connections.
extends GutTest

const Services := preload("res://src/cabin/cm_services.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_static_services_clear_the_crew_and_stay_inside_the_shell() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	Services.new().build(root)
	var gear := root.get_node("CrewServices")
	assert_eq(gear.get_child_count(), 4)
	assert_eq(gear.find_children("*", "CollisionObject3D", true, false).size(), 0)
	var triangles := 0
	var eye := INF
	var grip := INF
	var legs := INF
	for item: MeshInstance3D in gear.get_children():
		assert_eq(item.mesh.get_surface_count(), 1)
		var faces := item.mesh.get_faces()
		triangles += faces.size() / 3
		var shell := INF
		for i in range(0, faces.size(), 3):
			# A conservative bound on the whole triangle, including
			# the space between the vertices of the couplings.
			var lo := faces[i].min(faces[i + 1]).min(faces[i + 2])
			var hi := faces[i].max(faces[i + 1]).max(faces[i + 2])
			for p: Vector3 in CmCabin.SEATS.values():
				eye = minf(eye, p.distance_to(p.clamp(lo, hi)))
			for side: float in [-1.0, 1.0]:
				var hand := Vector3(0.707, CmCabin.EYE_CDR.y + 0.29 * side, 0.12)
				grip = minf(grip, hand.distance_to(hand.clamp(lo, hi)))
			if hi.z > 0.33 and lo.z < 0.86 and hi.x > 0.57 and lo.x < 1.03:
				for y: float in CmCabin.COUCH_Y:
					legs = minf(legs, absf(y - clampf(y, lo.y, hi.y)))
		for point in faces:
			shell = minf(shell, CmCabin.wall_radius(point.x) - Vector2(point.y, point.z).length())
		assert_gt(shell, 0.0, item.name)
	assert_gt(eye, 0.18)
	assert_gt(grip, 0.11)
	assert_gt(legs, 0.216)
	gut.p("%d triangles, clearances %.0f mm eye, %.0f mm grip, %.0f mm leg" % [
		triangles, 1000 * eye, 1000 * grip, 1000 * legs])
	assert_lt(triangles, 26000)


func test_services_clear_every_control_from_its_station() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var meshes := {}
	for batch: MeshInstance3D in cabin.get_node("CrewServices").get_children():
		meshes[batch.mesh] = batch.mesh.get_faces()
	var seats := {"MDC1": "CDR", "MDC2": "CMP", "MDC3": "LMP", "LEB122": "LEB"}
	for panel in CmCabin.AUX:
		seats[panel] = CmCabin.AUX[panel].seat
	for item: Node3D in cabin.items.values():
		var eye: Vector3 = CmCabin.SEATS[seats[item.get_meta("row").panel]]
		var target := cabin.to_local(item.global_position)
		for side: float in [-0.032, 0.032]:
			assert_false(_barrier(meshes, eye + side * Vector3.UP, target), item.name)


func _barrier(meshes: Dictionary, start: Vector3, target: Vector3) -> bool:
	for mesh: Mesh in meshes:
		if mesh.get_aabb().intersects_segment(start, target) == null:
			continue
		var v: PackedVector3Array = meshes[mesh]
		for i in range(0, v.size(), 3):
			if Geometry3D.segment_intersects_triangle(start, target, v[i], v[i + 1], v[i + 2]) != null:
				return true
	return false


# A tube is an unbroken strip of indexed rings. Read the *rendered*
# centreline to detect missing connections, detached ends or flattened coils.
func _routes(mesh: Mesh, sides: int) -> Array[PackedVector3Array]:
	var data := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var joined := {}
	for i in range(0, indices.size(), 3):
		var ring := maxi(indices[i], maxi(indices[i + 1], indices[i + 2])) / sides
		joined[ring] = true
	var paths: Array[PackedVector3Array] = []
	for i in points.size() / sides:
		if not joined.has(i):
			paths.append(PackedVector3Array())
		var centre := Vector3.ZERO
		for j in sides:
			centre += points[i * sides + j]
		paths[-1].append(centre / sides)
	return paths


func test_paired_hoses_and_coiled_lead_terminate_in_fittings() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	Services.new().build(root)
	var gear := root.get_node("CrewServices")
	var jackets := _routes(gear.get_node("Sleeves").mesh, Services.HOSE_SIDES)
	var leads := _routes(gear.get_node("Leads").mesh, 6)
	assert_eq(jackets.size(), 6, "one supply and return per seat")
	assert_eq(leads.size(), 10, "three headset leads, a coiled cord and two three-wire runs")
	var fittings: PackedVector3Array = gear.get_node("CouchFittings").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	fittings.append_array(gear.get_node("BayFittings").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var coiled := 0
	for path in jackets + leads:
		var length := 0.0
		var longest := 0.0
		for i in range(1, path.size()):
			var chord: float = path[i].distance_to(path[i - 1])
			length += chord
			longest = maxf(longest, chord)
		assert_lt(longest, 0.03, "continuous bends")
		if length > 1.7 and path[0].distance_to(path[-1]) < 0.3:
			coiled += 1
		for p: Vector3 in [path[0], path[-1]]:
			var nearest := INF
			for v in fittings:
				nearest = minf(nearest, v.distance_to(p))
			assert_lt(nearest, 0.025, "ends in the cuff or strain relief")
	assert_eq(coiled, 1)
	for i in range(0, jackets.size(), 2):
		assert_eq(jackets[i].size(), jackets[i + 1].size())
		var error := 0.0
		for j in jackets[i].size():
			var gap := jackets[i][j].distance_to(jackets[i + 1][j])
			error = maxf(error, absf(gap - Services.SPACING * 2))
		assert_lt(error, 0.001)
