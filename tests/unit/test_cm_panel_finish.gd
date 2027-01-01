## The contact masks follow fixed hardware in panel space. The shoulders
## of a round nut should be lighter than the corners of a square flange.
extends GutTest

const Finish := preload("res://src/cabin/cm_panel_finish.gd")


func test_contact_edge_and_overlaps() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_R8)
	img.fill(Color.WHITE)
	var span := Vector2(64, 64)
	var centre := Vector2(0.5, 0.5)
	var half_size := Vector2(9, 9)
	Finish._stamp(img, span, centre, half_size, 7.0, true)
	var edge := img.get_pixel(41, 32).r
	var corner := img.get_pixel(41, 41).r
	assert_between(edge, 0.23, 0.25)
	assert_eq(edge, img.get_pixel(32, 32).r)
	assert_between(img.get_pixel(44, 32).r, 0.70, 0.79)
	assert_eq(img.get_pixel(48, 32).r, 1.0)
	Finish._stamp(img, span, centre, half_size, 7.0, false)
	assert_lt(img.get_pixel(41, 41).r, corner)
	assert_eq(img.get_pixel(41, 41).r, edge)
	Finish._stamp(img, span, Vector2(14, 0), half_size, 7.0, true)
	assert_eq(img.get_pixel(32, 32).r, edge)


func test_detail_contact_falls_off_across_the_gasket_and_clears_the_nut_crown() -> void:
	var img := Image.create(65, 65, false, Image.FORMAT_LA8)
	img.fill(Color(1, 1, 1, 0))
	var span := Vector2(65, 65)
	Finish._recess(img, span, Rect2(-25, -25, 50, 50))
	var seam := img.get_pixel(54, 32)
	assert_between(seam.r, 0.49, 0.51)
	assert_gt(seam.a, 0.40)
	assert_lt(img.get_pixel(51, 32).a, seam.a)
	assert_eq(img.get_pixel(47, 32).a, 0.0)
	Finish._stamp(img, span, Vector2.ZERO, Vector2(8, 8), 6, true, 0.66, true)
	assert_eq(img.get_pixel(32, 32).a, 0.0)
	assert_gt(img.get_pixel(40, 32).a, 0.5)
	assert_eq(img.get_pixel(46, 32).a, 0.0)


func test_installed_masks_are_shared_and_projected_in_panel_space() -> void:
	Bus.reset()
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var masks := {}
	var bytes := 0
	for key: String in cabin.panels():
		var panel := cabin.panel_node(key)
		var paint: StandardMaterial3D = panel.get_node(key + "Equipment").material_override
		if key == "LEB122":
			assert_false(paint.ao_enabled)
			continue
		var span: Vector2 = panel.get_meta("size_m")
		var mask := paint.ao_texture
		assert_not_null(mask, key)
		assert_not_null(paint.detail_albedo, key)
		assert_eq(paint.detail_albedo.get_size(), mask.get_size())
		assert_false(masks.has(mask))
		masks[mask] = true
		assert_eq(mask.get_size(), (span * 1000.0 / Finish.PITCH_MM).ceil())
		bytes += Image.create(mask.get_width(), mask.get_height(), true, Image.FORMAT_R8).get_data_size()
		for part in panel.get_children():
			if part is not MeshInstance3D or not (part.name.ends_with("Equipment") or part.name.ends_with("Face") or part.name == &"Plate"):
				continue
			var mat: StandardMaterial3D = part.material_override
			assert_true(mat.ao_enabled and mat.ao_on_uv2, part.name)
			assert_same(mat.ao_texture, mask)
			assert_true(mat.detail_enabled, part.name)
			assert_eq(mat.detail_uv_layer, BaseMaterial3D.DETAIL_UV_2)
			assert_eq(mat.detail_blend_mode, BaseMaterial3D.BLEND_MODE_MUL)
			assert_same(mat.detail_albedo, paint.detail_albedo)
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var error := 0.0
			for i in positions.size():
				var p: Vector3 = part.transform * positions[i]
				var expected := Vector2(0.5, 0.5) + Vector2(p.x, p.y) / span
				error = maxf(error, uv[i].distance_to(expected))
			assert_lt(error, 0.001, part.name)
	assert_eq(masks.size(), 14)
	assert_lt(bytes, 1024 * 1024)
	assert_false(CabinMaterials.get_material("panel_face").ao_enabled)
	assert_false(CabinMaterials.get_material("cm_fittings").ao_enabled)
	var bank: MeshInstance3D = cabin.panel_node("MDC1").get_node("ThrustFace")
	var original: Texture2D = bank.material_override.ao_texture
	var toggle = cabin.items.P1_DV_THRUST_A
	toggle.guard_open = true
	toggle.actuate(1)
	assert_same(bank.material_override.ao_texture, original)
	if DisplayServer.get_name() != "headless":
		var img := original.get_image()
		assert_true(img.has_mipmaps())
		assert_eq(img.get_format(), Image.FORMAT_R8)
		var at := Vector2(toggle.position.x, toggle.position.y)
		var span: Vector2 = toggle.get_parent().get_meta("size_m")
		var uv := at / span + Vector2(0.5, 0.5)
		var pixel := Vector2i(uv * Vector2(img.get_size()))
		var detail: Image = bank.material_override.detail_albedo.get_image()
		assert_true(detail.has_mipmaps())
		assert_gt(detail.get_pixelv(pixel).a, 0.50)
		assert_lt(img.get_pixelv(pixel).r, 0.3)
		assert_gt(img.get_pixelv(pixel + Vector2i(15, 0)).r, 0.95)
