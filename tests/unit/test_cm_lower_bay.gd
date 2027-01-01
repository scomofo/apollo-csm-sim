## Check the actual render triangles. Passive fittings have no physics shapes.
extends GutTest

const Eyepiece := preload("res://scenes/instruments/optics_eyepiece.gd")
const ImageView := preload("res://src/presentation/cm_optics_view.gd")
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
func _triangles(mount: Node3D, optics: Node3D) -> Dictionary:
	var batches := {}
	var parts := [optics.get_node("Eyecups")]
	for key in BATCHES:
		parts.append(mount.get_node(key))
	for part: MeshInstance3D in parts:
		var pose := mount.global_transform.affine_inverse() * part.global_transform
		var vertices: PackedVector3Array = pose * part.mesh.get_faces()
		for i in vertices.size():
			vertices[i] *= 1000
		var bounds := pose * part.mesh.get_aabb()
		batches[AABB(bounds.position * 1000, bounds.size * 1000)] = vertices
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


func test_both_optical_fields_and_readouts_clear_the_eyecups() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.set_seat("LEB")
	var mount := cabin.panel_node("LEB122")
	var optics := cabin.items.LEB_OPTICS as Node3D
	var samples := PackedVector3Array()
	for x: float in Eyepiece.CENTRES_MM:
		var pose := Eyepiece.axis_mm(x)
		samples.append(pose * Vector3(0, 0, Eyepiece.GLASS_DEPTH_MM))
		for i in Eyepiece.SEGMENTS:
			var p := Vector2.from_angle(TAU * i / Eyepiece.SEGMENTS) * (Eyepiece.FIELD_MM - 0.3)
			samples.append(pose * Vector3(p.x, p.y, Eyepiece.GLASS_DEPTH_MM))
	for y in Eyepiece.ROWS_MM:
		for sx: float in [-1, 1]:
			for sy: float in [-1, 1]:
				samples.append(Vector3(sx * Eyepiece.WINDOW_MM.x / 2, y + sy * Eyepiece.WINDOW_MM.y / 2, 14.5))
	# Check the legends separately against the actual hollow eyecups.
	# One convex hull around both barrels would fill their centre gap.
	for i in Eyepiece.ROWS_MM.size():
		var label: Label3D = optics.get_node("Window" + str(i))
		var font := label.font if label.font else ThemeDB.fallback_font
		var size := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size) * label.pixel_size
		var offset: float = label.position.y * 1000 - Eyepiece.ROWS_MM[i]
		assert_lt(size.x, 0.058)
		assert_gt(offset - size.y * 500, 8.5, "above the inset")
		assert_lt(offset + size.y * 500, 22.5, "below the top of the frame")
		for sx: float in [-0.5, 0.5]:
			for sy: float in [-0.5, 0.5]:
				samples.append((label.position + Vector3(sx * size.x, sy * size.y, 0)) * 1000)
	var batches := _triangles(mount, optics)
	for offset in [-32, 32]:
		var eye: Vector3 = mount.to_local(cabin.anchor.global_position) * 1000 + Vector3.RIGHT * offset
		var obscured := PackedVector3Array()
		for p in samples:
			if _blocked(batches, eye, optics.transform.origin * 1000 + p):
				obscured.append(p)
		assert_true(obscured.is_empty(), "blocked focal plane at %d mm: %s" % [offset, obscured])
		var keyboard: CabinDsky = cabin.items.LEB_DSKY
		for key: Node3D in keyboard.keys.values():
			assert_false(_blocked(batches, eye, mount.to_local(key.global_position) * 1000), key.name)
		for field: Label3D in keyboard.fields.values():
			assert_false(_blocked(batches, eye, mount.to_local(field.global_position) * 1000), field.name)
		for item: Node3D in cabin.items.values():
			if item.get_parent() == mount and item is ControlBase:
				assert_false(_blocked(batches, eye, item.position * 1000 + Vector3.BACK * 3), item.name)


func test_live_mesh_has_two_disjoint_registered_fields_and_three_windows() -> void:
	var instrument := Eyepiece.new()
	add_child_autofree(instrument)
	var face: MeshInstance3D = instrument.get_node("Face")
	assert_eq(face.material_override.albedo_texture, instrument.viewport.get_texture())
	var cups: MeshInstance3D = instrument.get_node("Eyecups")
	assert_gt(cups.get_aabb().size.z, 0.055, "formed lip above its mounting flange")
	assert_lt(cups.mesh.get_faces().size() / 3, 4000)
	var data := face.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var counts := [0, 0, 0, 0, 0]
	var largest_error := 0.0
	var spans_gap := false
	for i in range(0, indices.size(), 3):
		var patch := -1
		for j in 3:
			var ix := indices[i + j]
			var pixel := uv[ix] * Vector2(ImageView.PIXELS)
			var p := positions[ix] * 1000
			var region := -1
			if pixel.y < 320:
				region = 0 if pixel.x < 384 else 1
				var local := Eyepiece.axis_mm(Eyepiece.CENTRES_MM[region]).inverse() * p
				var projected := Vector2(local.x, -local.y) * (ImageView.RADIUS / Eyepiece.FIELD_MM)
				var expected: Vector2 = ImageView.CENTRES[region] + projected
				largest_error = maxf(largest_error, expected.distance_to(pixel))
				largest_error = maxf(largest_error, absf(local.z - Eyepiece.GLASS_DEPTH_MM))
				largest_error = maxf(largest_error, maxf(0, projected.length() - ImageView.RADIUS))
			else:
				for k in ImageView.WINDOWS.size():
					if ImageView.WINDOWS[k].grow(0.01).has_point(pixel):
						region = 2 + k
			if region < 0 or (j > 0 and region != patch):
				spans_gap = true
			patch = region
		if patch >= 0:
			counts[patch] += 1
	assert_false(spans_gap, "no triangle joins the two fields or any two readouts")
	assert_eq(counts, [Eyepiece.SEGMENTS, Eyepiece.SEGMENTS, 2, 2, 2])
	assert_lt(largest_error, 0.01, "circle, reticle axes and texture agree to subpixel precision")


func test_optics_drive_and_live_windows_respond_to_power_loss() -> void:
	var optics := Optics.new()
	add_child_autofree(optics)
	Bus.set_value("ctl.optics.mode", 0)
	Bus.set_value("ctl.optics.hc", Vector3(1, 0.5, 0))
	Bus.set_value("ctl.optics.speed", 2)
	Bus.set_value("sys.powered", true)
	optics.tick(1)
	assert_eq(ImageView.readings(), PackedStringArray(["005.00", "02.500", "MANUAL"]))
	var before := ImageView.view_axes_eci()
	Bus.set_value("sys.powered", false)
	optics.tick(1)
	assert_eq(ImageView.readings(), PackedStringArray(["", "", ""]))
	assert_eq(ImageView.view_axes_eci(), before, "locked shafts preserve the star line")
	Bus.set_value("sys.powered", true)
	Bus.set_value("ctl.optics.zero", true)
	optics.tick(1)
	assert_eq(ImageView.readings(), PackedStringArray(["000.00", "00.000", "ZERO"]))
