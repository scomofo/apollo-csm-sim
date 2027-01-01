## Inspect installed surfaces, including the real scale and location of
## each instrument. The optical test reads two views on a real renderer.
extends GutTest

const Glass := preload("res://src/cabin/cm_instrument_glass.gd")
const Batches := preload("res://src/cabin/cabin_batches.gd")


func before_each() -> void:
	Bus.reset()


## Measure from a local point (mm) normal to the panel to the glass in
## front of it. A ray that misses the cover entirely is also a failure.
func _clearance(item: Node3D, sample: Vector3, faces: PackedVector3Array) -> float:
	var start := (item.transform * (sample * 0.001)) * 1000.0
	var end := start + Vector3.BACK * 80.0
	for i in range(0, faces.size(), 3):
		var p: Variant = Geometry3D.segment_intersects_triangle(
			start, end, faces[i], faces[i + 1], faces[i + 2])
		if p != null:
			return start.distance_to(p) / item.scale.z
	return -1.0


func test_actual_glass_clears_the_wings_pointer_travel_and_digit_plane() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	Batches.build(cabin)
	var checked := 0
	var count := 0
	var triangles := 0
	for key in cabin.panels():
		var panel := cabin.panel_node(key)
		var lens := panel.get_node_or_null("InstrumentGlass") as MeshInstance3D
		if not lens:
			continue
		count += 1
		assert_eq(lens.mesh.get_surface_count(), 1)
		assert_eq(lens.get_child_count(), 0)
		assert_eq(lens.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		assert_eq(lens.layers, 1)
		assert_eq(lens.material_override.render_priority, 1)
		assert_true(lens.material_override.get_shader_parameter("panel_to_body").is_equal_approx(panel.transform))
		# Millimetres keep tiny facets above the intersection tolerance.
		var faces := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1000), Vector3.ZERO) * lens.mesh.get_faces()
		triangles += faces.size() / 3
		for item: Node3D in panel.get_children():
			if not item.has_meta("row"):
				continue
			match item.get_meta("row").type:
				"fdai":
					for x in [-19.9, 0.0, 19.9]:
						assert_gt(_clearance(item, Vector3(x, 1.0, 31.9), faces), 0.25, item.name)
					assert_lt(_clearance(item, Vector3(36, 0, 22.9), faces), 0.0, "exposed roll scale")
				"gauge":
					assert_gt(_clearance(item, Vector3(0.1, 0, 11.25), faces), 0.4, "hub")
					for i in 8:
						var p := Vector2.from_angle(i * TAU / 8.0) * 23.0
						assert_gt(_clearance(item, Vector3(p.x, p.y, 8.5), faces), 0.1, item.name)
				"strip":
					for y in [-39.65, -1.0, 35.35]:
						assert_gt(_clearance(item, Vector3(-14.4, y, 9.0), faces), 0.08, item.name)
				"clock", "numeric":
					assert_gt(_clearance(item, Vector3(20.0, 4.5, 4.5), faces), 0.3, item.name)
					assert_lt(_clearance(item, Vector3(0, 12.0, 0), faces), 0.0, "scale above window")
				_:
					continue
			checked += 1
	assert_eq(checked, 27)
	assert_eq(count, 5)
	assert_lt(triangles, 4500)
	gut.p("%d fitted windows, %d surfaces, %d triangles" % [checked, count, triangles])


func _brightness(cabin: CmCabin, panel: String) -> float:
	var lens: MeshInstance3D = cabin.panel_node(panel).get_node("InstrumentGlass")
	var rgb: Vector3 = lens.material_override.get_shader_parameter("light_colour")
	return rgb.length()


func test_glass_picks_up_the_local_fixture_and_respects_power_loss() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var full := _brightness(cabin, "MDC1")
	assert_gt(full, 1.0)
	Bus.set_value("ctl.cabin.flood", 1)
	var dim := _brightness(cabin, "MDC1")
	assert_between(dim, 0.01, full * 0.30)
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_eq(_brightness(cabin, "MDC1"), 0.0)
	assert_gt(_brightness(cabin, "MDC2"), 0.0)
	assert_gt(_brightness(cabin, "MDC3"), 0.0)
	assert_eq(cabin.items.P2_MISSION_TIMER.get_node("Label").text, "---:--:--")
	assert_lt(cabin.items.P2_RCS_A_METER.get_node("ResourcePointer").position.y, -0.033)
	Bus.set_value("eps.bus_b_v", 0.0)
	for key in Glass.FIXTURES:
		assert_eq(_brightness(cabin, key), 0.0, key)


## Observe the same physical locations on the FDAI from both sides. The
## specular image must move independently of the sphere and its silhouette.
func test_reflections_shift_under_parallax_and_preserve_contrast() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var source := cabin.panel_node("MDC1").get_node("InstrumentGlass") as MeshInstance3D
	var dial: Node3D = cabin.items.P1_FDAI
	var samples := PackedVector3Array()
	for point: Vector3 in source.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var local := dial.transform.affine_inverse() * point
		if Vector2(local.x, local.y).length() < 0.028:
			samples.append(point)
	assert_gt(samples.size(), 200, "smooth crown across the central 56 mm")
	if DisplayServer.get_name() == "headless":
		return # The dummy renderer has no colour buffer.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	add_child_autofree(viewport)
	viewport.add_child(source.duplicate())
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.fov = 19.0
	camera.current = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var left_eye := PackedFloat32Array()
	var changed := 0
	var peak := 0.0
	var centre := dial.transform * Vector3.BACK * 0.030
	for offset in [-0.055, 0.055]:
		# Camera and glass share panel-local coordinates.
		camera.look_at_from_position(centre + Vector3(offset, -0.15, 0.46), centre, Vector3.UP)
		await get_tree().process_frame
		# Offline OpenGL draws the viewport after its parent on the
		# initial frame. Let the subviewport resolve before readback.
		RenderingServer.force_draw()
		RenderingServer.force_draw()
		var image := viewport.get_texture().get_image()
		for i in samples.size():
			var pixel := Vector2i(camera.unproject_position(samples[i]))
			var value := image.get_pixelv(pixel).a
			peak = maxf(peak, value)
			if offset < 0:
				left_eye.append(value)
			elif absf(left_eye[i] - value) > 0.025:
				changed += 1
	gut.p("%d of %d samples shifted by >2.5%%, peak alpha %.3f" % [changed, samples.size(), peak])
	assert_between(peak, 0.10, 0.31, "the dial stays readable through the highlight")
	assert_gt(changed, 12, "angle-dependent reflection")


## Glass is at the existing pressure seat. COAS and the stereo sightline
## checks in test_cm_window_alignment trace the same geometry.
func test_window_border_is_one_pass_with_separate_solar_and_flood_inputs() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var windows := cabin.get_node("WindowGlazing") as MeshInstance3D
	assert_eq(windows.mesh.get_surface_count(), 1)
	assert_eq(windows.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_eq(windows.get_child_count(), 0)
	assert_between(windows.mesh.get_faces().size() / 3, 500, 640)
	var finish := windows.material_override as ShaderMaterial
	var dial := cabin.panel_node("MDC1").get_node("InstrumentGlass") as MeshInstance3D
	for fraction in [1.0, 0.42, 0.0]:
		Glass.update_sun(cabin, fraction, Vector3(0, 0, -2))
		var solar: Vector4 = finish.get_shader_parameter("solar")
		assert_eq(solar, Vector4(0, 0, -1, fraction))
		assert_eq(solar, dial.material_override.get_shader_parameter("solar"))
		assert_ne(finish.get_shader_parameter("lamp_left"), Vector3.ZERO)
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_eq(finish.get_shader_parameter("lamp_left"), Vector3.ZERO)
	assert_ne(finish.get_shader_parameter("lamp_centre"), Vector3.ZERO)
	assert_ne(finish.get_shader_parameter("lamp_right"), Vector3.ZERO)
	Bus.set_value("ctl.cabin.flood", 0)
	if DisplayServer.get_name() == "headless":
		return
	# Isolate the real border. With no other geometry, alpha measures
	# its optical contribution independently of the stars or sky behind.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	add_child_autofree(viewport)
	viewport.add_child(windows.duplicate())
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	camera.fov = 28.0
	camera.look_at_from_position(CmCabin.EYE_CDR, CmCabin.window_point("LeftRendezvous", Vector2.ZERO), Vector3.FORWARD)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await get_tree().process_frame
	var amount := PackedFloat32Array()
	var normal := Vector3(0.46, -0.54, -0.84).normalized()
	for scene in [[1.0, normal], [1.0, -normal], [0.5, normal], [0.0, normal], [0.0, normal]]:
		if amount.size() == 4:
			Bus.set_value("eps.bus_a_v", 28.0)
			Bus.set_value("ctl.cabin.flood", 3)
		Glass.update_sun(cabin, scene[0], scene[1])
		RenderingServer.force_draw()
		RenderingServer.force_draw()
		var image := viewport.get_texture().get_image()
		var alpha := 0.0
		var peak := 0.0
		for y in range(0, 192, 2):
			for x in range(0, 192, 2):
				var a := image.get_pixel(x, y).a
				alpha += a
				peak = maxf(a, peak)
		assert_lt(peak, 0.17, "even the strongest return remains transparent")
		assert_eq(image.get_pixel(96, 96).a, 0.0, "the centre is clear")
		amount.append(alpha)
	gut.p("Window reflection totals, lit, facing away, partial sun, umbra, lamps %s" % [amount])
	assert_gt(amount[0], amount[1] * 2.0)
	assert_between(amount[2], amount[0] * 0.44, amount[0] * 0.56)
	assert_eq(amount[3], 0.0)
	assert_gt(amount[4], 0.1, "a powered work lamp is still reflected in eclipse")
