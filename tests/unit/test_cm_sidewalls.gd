## Check the actual render meshes, including the two routed bundles.
extends GutTest

const Wall := preload("res://src/cabin/cm_sidewalls.gd")
const Insert := preload("res://src/cabin/cm_window.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_sidewall_triangles_clear_the_panel_controls_and_window_views() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var faces := {}
	for side in ["LeftSidewall", "RightSidewall"]:
		for batch: MeshInstance3D in cabin.get_node(side).get_children():
			faces[batch.mesh] = batch.mesh.get_faces()
	var seats := {"MDC1": "CDR", "MDC2": "CMP", "MDC3": "LMP", "LEB122": "LEB"}
	for panel in CmCabin.AUX:
		seats[panel] = CmCabin.AUX[panel].seat
	for item: Node3D in cabin.items.values():
		var eye: Vector3 = CmCabin.SEATS[seats[item.get_meta("row").panel]]
		for offset: float in [-0.032, 0.0, 0.032]:
			assert_false(_blocked(faces, eye + Vector3.UP * offset, cabin.to_local(item.global_position)), item.name)
	for side in ["Left", "Right"]:
		var eye := CmCabin.EYE_CDR if side == "Left" else CmCabin.EYE_LMP
		for offset in [-0.032, 0.032]:
			for u in [-0.60, 0.0, 0.60]:
				for v in [-0.60, 0.0, 0.60]:
					var window := CmCabin.window_point(side + "Side", Vector2(u, v))
					assert_false(_blocked(faces, eye + Vector3.UP * offset, window), side)
			var rendezvous := CmCabin.window_point(side + "Rendezvous", Vector2.ZERO)
			assert_false(_blocked(faces, eye + Vector3.UP * offset, rendezvous), side)


func _blocked(faces: Dictionary, eye: Vector3, target: Vector3) -> bool:
	for mesh: Mesh in faces:
		if mesh.get_aabb().intersects_segment(eye, target) == null:
			continue
		var vertices: PackedVector3Array = faces[mesh]
		for i in range(0, vertices.size(), 3):
			if Geometry3D.segment_intersects_triangle(eye, target, vertices[i], vertices[i + 1], vertices[i + 2]) != null:
				return true
	return false


func test_outboard_hardware_follows_the_cone_and_leaves_the_socket_clear() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	for sign_y: float in [-1.0, 1.0]:
		var root := cabin.get_node("LeftSidewall" if sign_y < 0 else "RightSidewall")
		assert_eq(root.find_children("*", "CollisionObject3D", true, false).size(), 0)
		assert_eq(root.find_children("*", "MeshInstance3D", true, false).size(), 3)
		var triangles := 0
		var min_depth := INF
		var max_depth := 0.0
		var skirt_clear := true
		var window := "LeftSide" if sign_y < 0 else "RightSide"
		var start := CmCabin.window_point(window, Vector2(-1, -1), Insert.SIDE_SKIRT)
		var end := CmCabin.window_point(window, Vector2(1, 1), Insert.SIDE_SKIRT)
		var min_angle := atan2(start.z, start.y)
		var max_angle := atan2(end.z, end.y)
		for batch: MeshInstance3D in root.get_children():
			assert_eq(batch.mesh.get_surface_count(), 1)
			assert_true(batch.material_override.vertex_color_use_as_albedo)
			var arrays := batch.mesh.surface_get_arrays(0)
			triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
			for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var depth := CmCabin.wall_radius(v.x) - Vector2(v.y, v.z).length()
				min_depth = minf(min_depth, depth)
				max_depth = maxf(max_depth, depth)
				var angle := atan2(v.z, v.y)
				if v.x > start.x and v.x < end.x and angle > min_angle and angle < max_angle:
					skirt_clear = false
		assert_true(skirt_clear, "retainer and liner unobstructed")
		assert_gt(min_depth, 0.0, "inside pressure wall")
		assert_lt(max_depth, 0.125, "clear of crew and console")
		gut.p("%s  %d triangles  %.1f–%.1f mm inboard" % [root.name, triangles, min_depth * 1000, max_depth * 1000])
		assert_lt(triangles, 15000)


func test_cable_tubes_run_between_sockets_and_turn_below_the_relocated_window() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	for side in ["Left", "Right"]:
		var root := cabin.get_node(side + "Sidewall")
		var gear: PackedVector3Array = root.get_node("Equipment").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var cables: Mesh = root.get_node("Harness").mesh
		var points: PackedVector3Array = cables.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		# Each sweep adds connected rings. Start a new tube whenever
		# a ring has no triangles in common with its predecessor.
		var connected := {}
		var n := Wall.RADIAL_SIDES
		var indices: PackedInt32Array = cables.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		for j in range(0, indices.size(), 3):
			var lo := mini(indices[j], mini(indices[j + 1], indices[j + 2]))
			var hi := maxi(indices[j], maxi(indices[j + 1], indices[j + 2]))
			connected[hi / n] = lo / n
		var joins := []
		for ring in points.size() / n:
			if not connected.has(ring):
				joins.append(ring * n)
		assert_eq(joins.size(), 12, "two looms of six wires")
		joins.append(points.size())
		for i in joins.size() - 1:
			var first := _centre(points, joins[i], n)
			var last := _centre(points, joins[i + 1] - n, n)
			assert_lt(first.x, 0.63, "aft of reveal")
			assert_gt(last.x, 0.75, "forward bend")
			assert_lt(last.z, -0.14, "upper strain relief")
			var opening := CmCabin.window_point(side + "Side", Vector2.ZERO)
			assert_gt(last.z, opening.z + 0.25, "below the side reveal")
			var bend := 0.0
			var previous := first
			var max_chord := 0.0
			for j in range(joins[i] + n, joins[i + 1], n):
				var p := _centre(points, j, n)
				bend = maxf(bend, p.distance_to(Geometry3D.get_closest_point_to_segment(p, first, last)))
				max_chord = maxf(max_chord, previous.distance_to(p))
				previous = p
			assert_lt(max_chord, 0.038, "sweeps have no long gaps")
			assert_gt(bend, 0.035, "swept elbows")
			for end: Vector3 in [first, last]:
				var nearest := INF
				for bolt in gear:
					nearest = minf(nearest, end.distance_to(bolt))
				assert_lt(nearest, 0.014, "termination in a strain relief")


func _centre(points: PackedVector3Array, first: int, n: int) -> Vector3:
	var p := Vector3.ZERO
	for i in range(first, first + n):
		p += points[i]
	return p / n


## The hose assembly and walls are all in body axes. A box per face
## also tests panel corners with a long edge straddling the hose run.
func test_both_outboard_bays_clear_the_parked_suit_hoses() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	var hoses := cabin.get_node("CrewServices/Sleeves") as MeshInstance3D
	var zone := hoses.get_aabb().grow(0.05)
	for side in ["LeftSidewall", "RightSidewall"]:
		for batch: MeshInstance3D in cabin.get_node(side).get_children():
			var points := batch.mesh.get_faces()
			var overlaps := 0
			for i in range(0, points.size(), 3):
				var box := AABB(points[i], Vector3.ZERO).expand(points[i + 1]).expand(points[i + 2])
				if zone.intersects(box):
					overlaps += 1
			assert_eq(overlaps, 0, "%s %s leaves 50 mm around the sleeves" % [side, batch.name])


## Return the visible height in the tangent frame, in mm. Work in mm
## so small holes and latch tips survive the triangle hit tolerance.
func _visible_height(points: PackedVector3Array, mount: Transform3D, x: float, y: float) -> float:
	var front := mount * (Vector3(x, y, 100) * 0.001)
	var back := mount * (Vector3(x, y, -10) * 0.001)
	var highest := -INF
	for i in range(0, points.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(front * 1000, back * 1000,
			points[i] * 1000, points[i + 1] * 1000, points[i + 2] * 1000)
		if hit != null:
			highest = maxf(highest, 100 - (front * 1000).distance_to(hit))
	return highest


func test_port_slots_and_starboard_lockers_have_real_depth() -> void:
	var root := Node3D.new()
	add_child_autofree(root)
	var walls := Wall.new()
	walls.build(root)
	for side in ["Left", "Right"]:
		var surface := root.get_node(side + "Sidewall/Equipment") as MeshInstance3D
		var faces := surface.mesh.get_faces()
		walls._side = -1 if side == "Left" else 1
		var shelf := walls._bay_mount(Wall.COVER_X, Wall.SHELF_ANGLE, 0.023)
		var door := walls._bay_mount(Wall.COVER_X, Wall.COVER_ANGLE, 0.037)
		if side == "Left":
			for y in [-30, -10, 10, 30]:
				var web := _visible_height(faces, shelf, 0, y)
				var hole := _visible_height(faces, shelf, 10, y)
				assert_between(hole, 13.9, 14.1)
				assert_gt(web - hole, 10.0, "perforated strip returns to a darker back")
			assert_gt(_visible_height(faces, door, -56, 28), _visible_height(faces, door, -56, 16) + 2,
				"recessed centre of the fastener")
		else:
			var lid := _visible_height(faces, shelf, 10, 30)
			assert_between(lid, 67.9, 68.1)
			assert_gt(_visible_height(faces, shelf, 127, 6), lid + 12, "retaining clip over the lid")
			assert_gt(_visible_height(faces, door, 83, 44), 64.9, "folded catch stands proud of the door")
			assert_lt(_visible_height(faces, door, 83, 27), 40.0, "space between its arms")
