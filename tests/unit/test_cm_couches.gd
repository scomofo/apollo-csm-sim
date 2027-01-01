## Check the installed meshes in body coordinates. The seat angles, clearances
## and contours are estimates, not an anthropometric certification.
extends GutTest

const Couches := preload("res://src/cabin/cm_couches.gd")


func _installed() -> Node3D:
	var cabin := Node3D.new()
	add_child_autofree(cabin)
	Couches.new().build(cabin)
	return cabin.get_node("CrewCouches")


func test_couches_share_static_surfaces_inside_the_shell() -> void:
	var root := _installed()
	assert_eq(root.get_child_count(), 6)
	assert_eq(root.find_children("*", "CollisionObject3D", true, false).size(), 0)
	var triangles := 0
	for role in ["Hardware", "Fabric"]:
		for i in CmCabin.COUCH_Y.size():
			var item: MeshInstance3D = root.get_node(role + str(i))
			assert_eq(item.mesh, root.get_node(role + "0").mesh)
			assert_eq(item.mesh.get_surface_count(), 1)
			assert_eq(item.position, Vector3.UP * CmCabin.COUCH_Y[i])
			var mesh := item.mesh.surface_get_arrays(0)
			triangles += mesh[Mesh.ARRAY_INDEX].size() / 3
			var margin := INF
			for local: Vector3 in mesh[Mesh.ARRAY_VERTEX]:
				var p := item.transform * local
				margin = minf(margin, p.x - CmCabin.AFT_X)
				margin = minf(margin, CmCabin.wall_radius(p.x) - Vector2(p.y, p.z).length())
			assert_gte(margin, -0.0001, "mounting flanges sit against the aft wall")
	gut.p("All three couches: %d triangles" % triangles)
	assert_lt(triangles, 30000)


func test_crew_eyes_grips_and_leb_have_room() -> void:
	var min_eye := INF
	var min_grip := INF
	var min_bay := INF
	for item: MeshInstance3D in _installed().get_children():
		# A conservative lower bound on the distance to the whole
		# triangle, even if its vertices are far from the crew.
		var faces: PackedVector3Array = item.transform * item.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var lo := faces[i].min(faces[i + 1]).min(faces[i + 2])
			var hi := faces[i].max(faces[i + 1]).max(faces[i + 2])
			var eye := CmCabin.EYE_CMP + item.position
			min_eye = minf(min_eye, eye.distance_to(eye.clamp(lo, hi)))
			min_bay = minf(min_bay, CmCabin.EYE_LEB.distance_to(CmCabin.EYE_LEB.clamp(lo, hi)))
			for side: float in [-1.0, 1.0]:
				var grip := Vector3(0.707, CmCabin.EYE_CDR.y + 0.29 * side, 0.12)
				min_grip = minf(min_grip, grip.distance_to(grip.clamp(lo, hi)))
	assert_gt(min_eye, 0.16, "room for head movement")
	assert_gt(min_grip, 0.11, "room to reach the hand controllers")
	assert_gt(min_bay, 0.14, "clear of the navigator")


# Nearest visible surface when facing the empty couch.
func _front(mesh: Mesh, y: float, z: float) -> float:
	var faces := mesh.get_faces()
	var front := 0.0
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(Vector3(1, y, z), Vector3(0, y, z),
			faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			front = maxf(front, hit.x)
	return front


func test_open_arch_and_curved_sling_support_the_restraints() -> void:
	var root := _installed()
	var cloth: Mesh = root.get_node("Fabric1").mesh
	var metal: Mesh = root.get_node("Hardware1").mesh
	# The arch is open between the helmet pad and the shoulder reels.
	assert_eq(_front(cloth, 0.09, -0.45), 0.0)
	assert_gt(_front(metal, 0.21, -0.45), 0.43)
	var pad := _front(cloth, 0.0, -0.60)
	assert_gt(pad, 0.53)
	var centre := _front(cloth, 0.0, -0.10)
	assert_between(centre, 0.49, 0.53)
	for side: float in [-1.0, 1.0]:
		assert_gt(_front(cloth, side * 0.095, -0.60), pad + 0.015)
		assert_gt(_front(cloth, side * 0.225, -0.10), centre + 0.01)
		assert_between(_front(cloth, side * 0.075, -0.10), centre + 0.003, centre + 0.025)
		assert_gt(_front(metal, side * 0.08, 0.85), 0.75)
	assert_gt(_front(metal, 0.0, 0.18), _front(cloth, 0.0, 0.18) + 0.03)
