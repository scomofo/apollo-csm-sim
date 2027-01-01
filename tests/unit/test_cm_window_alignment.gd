## See docs/CM107_CALIBRATION.md. Compare against the measured angles
## before mirroring. The axial offsets use the interior panel datum.
extends GutTest

const WINDOWS := {
	"LeftSide": [-150.4, 1.04, "CDR"],
	"LeftRendezvous": [-122.8, 1.26, "CDR"],
	"Hatch": [-90.0, 1.11, "CMP"],
	"RightRendezvous": [-57.2, 1.26, "LMP"],
	"RightSide": [-29.8, 1.04, "LMP"],
}


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_mirrored_sockets_match_scan_azimuths_and_share_the_panel_datum() -> void:
	for key in WINDOWS:
		var centre := CmCabin.window_point(key, Vector2.ZERO)
		var azimuth := rad_to_deg(atan2(centre.z, centre.y))
		assert_almost_eq(azimuth, WINDOWS[key][0], 0.11, key)
		assert_almost_eq(centre.x, WINDOWS[key][1], 0.00001, key)
		assert_eq(CmCabin.window_at(centre.x, azimuth), key)
		if key.begins_with("Left"):
			var other := CmCabin.window_point(key.replace("Left", "Right"), Vector2.ZERO)
			assert_almost_eq(centre, other * Vector3(1, -1, 1), Vector3.ONE * 0.00001)


func test_wall_facets_end_at_all_four_corners_of_each_socket() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	var wall: Mesh = cabin.get_node("Wall").mesh
	var vertices: PackedVector3Array = wall.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for key in WINDOWS:
		for u in [-1, 1]:
			for v in [-1, 1]:
				var corner := CmCabin.window_point(key, Vector2(u, v))
				var distance := INF
				for vertex in vertices:
					distance = minf(distance, vertex.distance_to(corner))
				assert_lt(distance, 0.00001, key)


func test_card_corners_remain_inside_the_cone_at_every_seat() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	for seat in CmCabin.SEATS:
		cabin.set_seat(seat)
		for u in [-0.5, 0.5]:
			for v in [-0.5, 0.5]:
				var corner := Vector3(ChecklistCard.SIZE.x * u, ChecklistCard.SIZE.y * v, -0.003)
				var p := cabin.card_mount.transform * corner
				assert_between(p.x, CmCabin.AFT_X, CmCabin.FORWARD_X, seat)
				assert_lt(Vector2(p.y, p.z).length(), CmCabin.wall_radius(p.x), seat)


## Sample the visible interior of each pane, beyond the centre-ray test.
## Trace through the actual meshes, including the adjacent wing controls,
## from both eyes of the nearest station. The lit reticles are optional.
func test_both_eyes_see_the_glass_past_the_console_and_new_linings() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.card_mount.add_child(ChecklistCard.new())
	var meshes := cabin.find_children("*", "MeshInstance3D", true, false)
	var cache := {}
	for key in WINDOWS:
		var face: Mesh = cabin.get_node(key + "Retainer/PaneEdges").mesh
		var vertices: PackedVector3Array = face.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		# First vertex of each quad around the inner glass edge.
		var points := PackedVector3Array()
		var centre := Vector3.ZERO
		for i in range(0, vertices.size() / 3, 6):
			points.append(vertices[i])
			centre += vertices[i]
		centre /= points.size()
		var samples := PackedVector3Array()
		if key.ends_with("Side"):
			# 5 x 5 equal cells in the nominal 13-inch glass plane. This
			# catches the ORDEAL housing at the lower forward corner.
			var radial := Vector3(0, centre.y, centre.z).normalized()
			var across := Vector3.RIGHT.cross(radial)
			var along := across.cross(radial + Vector3.RIGHT * CmCabin.VESSEL_SLOPE).normalized()
			for u in range(-2, 3):
				for v in range(-2, 3):
					samples.append(centre + (along * u + across * v) * (13 * 0.0254 / 5))
		else:
			# Check the triangular tips and the sides of the hatch pane.
			for i in range(0, points.size(), 8):
				samples.append(centre.lerp(points[i], 0.76))
		cabin.set_seat(WINDOWS[key][2])
		var eye: Vector3 = CmCabin.SEATS[WINDOWS[key][2]]
		for offset in [-0.032, 0.032]:
			var start := cabin.to_global(eye + Vector3.UP * float(offset))
			var shaded := 0
			for sample in samples:
				var aim := cabin.to_global(sample)
				var end := aim + (aim - start).normalized() * 0.10
				var obstacle := _obstruction(meshes, cache, start, end)
				if key == "LeftSide" and obstacle.contains("/MDC13/") and sample.z > centre.z:
					shaded += 1
				else:
					assert_eq(obstacle, "", "%s eye %.0f mm, point %s" % [key, offset * 1000, sample])
			if key == "LeftSide":
				gut.p("ORDEAL shades %d/%d sampled cells" % [shaded, samples.size()])
				assert_lte(shaded, 4, "at least 84% of sampled glass visible from the commander")


## The sight is a finite-distance mesh. Follow the ray from each
## eye through all 36 outer tick marks and beyond both panes.
func test_coas_cardinal_marks_fit_the_glass_from_both_eyes() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.card_mount.add_child(ChecklistCard.new())
	var meshes := cabin.find_children("*", "MeshInstance3D", true, false)
	var cache := {}
	for side in ["Left", "Right"]:
		var sight := cabin.get_node("COAS" + side) as MeshInstance3D
		assert_false(sight.visible)
		cabin.set_seat("CDR" if side == "Left" else "LMP")
		var eye := cabin.anchor.position
		# Group actual reticle vertices by bearing. The longest
		# projection in each 10° slice is the outer tip of a mark.
		var radii := PackedFloat32Array()
		radii.resize(36)
		for vertex: Vector3 in sight.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var k := posmod(roundi(atan2(vertex.x, vertex.y) * 36.0 / TAU), 36)
			var a := k * TAU / 36.0
			radii[k] = maxf(radii[k], vertex.dot(Vector3(sin(a), cos(a), 0)))
		for k in 36:
			var a := k * TAU / 36.0
			var axis := Vector3(sin(a), cos(a), 0)
			assert_gt(radii[k], 0.044 if k % 9 == 0 else 0.040, "outer tick present")
			var aim := sight.to_global(axis * radii[k])
			for offset in [-0.032, 0.032]:
				var start := cabin.to_global(eye + Vector3.UP * float(offset))
				var end := aim + (aim - start).normalized() * 0.30
				assert_eq(_obstruction(meshes, cache, start, end), "",
					"%s eye %.0f mm, tick %s" % [side, offset * 1000, axis])


func _obstruction(meshes: Array, cache: Dictionary, start: Vector3, end: Vector3) -> String:
	for part: MeshInstance3D in meshes:
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var a := part.to_local(start)
		var b := part.to_local(end)
		if part.get_aabb().intersects_segment(a, b) == null:
			continue
		if not cache.has(part.mesh):
			cache[part.mesh] = part.mesh.get_faces()
		var f: PackedVector3Array = cache[part.mesh]
		for i in range(0, f.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, f[i], f[i + 1], f[i + 2]) != null:
				return str(part.get_path())
	return ""
