## Inspect the actual resources bound to the cabin surfaces. No renderer
## required. Coverage includes both sides of the texture tile boundary.
extends GutTest

const Finish := preload("res://src/presentation/cabin_finish.gd")
const FAMILIES := {"cm_enamel": "paint", "couch": "weave", "bare_alloy": "metal", "wall": "liner"}


func _mat(role: String) -> StandardMaterial3D:
	return CabinMaterials.get_material(role) as StandardMaterial3D


func test_shared_srgb_and_linear_maps_fit_the_cabin_texture_budget() -> void:
	var maps := {}
	for role in CabinMaterials.roles():
		var mat := _mat(role)
		if not mat.albedo_texture:
			continue
		assert_true(mat.uv1_triplanar)
		assert_true(mat.normal_enabled)
		assert_eq(mat.texture_filter, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
		assert_same(mat.albedo_texture, mat.roughness_texture)
		assert_eq(mat.roughness_texture_channel, BaseMaterial3D.TEXTURE_CHANNEL_ALPHA)
		assert_eq(mat.transparency, BaseMaterial3D.TRANSPARENCY_DISABLED)
		maps[mat.normal_texture] = true
		maps[mat.albedo_texture] = true
	assert_eq(maps.size(), 8, "four colour + roughness maps and four XY normal maps")
	var bytes := 0
	for texture: Texture2D in maps:
		var img := texture.get_image()
		assert_eq(img.get_size(), Vector2i(128, 128))
		assert_eq(img.get_mipmap_count(), 7)
		bytes += img.get_data_size()
	assert_lte(bytes, 512 * 1024, "CPU image payload including the last 1 × 1 mip")
	assert_same(_mat("cm_enamel").normal_texture, _mat("cm_fittings").normal_texture)
	assert_same(_mat("couch").normal_texture, CabinMaterials.fabric(Color.RED).normal_texture)
	assert_same(_mat("bare_alloy").normal_texture, _mat("window_frame").normal_texture)
	assert_same(_mat("wall").normal_texture, _mat("liner").normal_texture)
	assert_ne(_mat("wall").normal_texture, _mat("cm_enamel").normal_texture)


func test_rebuilding_the_tile_preserves_every_byte_and_the_grain_scale() -> void:
	for role in FAMILIES:
		var family: String = FAMILIES[role]
		var tile := Finish.new(family)
		var mat := _mat(role)
		assert_true(tile.colour_roughness.get_image().get_data() == mat.albedo_texture.get_image().get_data(), family)
		assert_true(tile.normal.get_image().get_data() == mat.normal_texture.get_image().get_data(), family)
		assert_almost_eq(1000.0 / mat.uv1_scale.x, float(Finish.SPAN_MM[family]), 0.001)
		assert_false(mat.uv1_world_triplanar, "texture stays on the moving cabin or control")


func test_distinct_surface_response_and_vertex_colour_batching() -> void:
	for role in ["bare_alloy", "cm_fittings", "cable", "liner"]:
		var mat := _mat(role)
		assert_true(mat.vertex_color_use_as_albedo)
		assert_true(mat.vertex_color_is_srgb)
		assert_eq(mat.albedo_color, Color.WHITE)
	assert_gt(_mat("bare_alloy").metallic, _mat("cm_enamel").metallic)
	assert_gt(_mat("cable").roughness, _mat("bare_alloy").roughness)
	assert_gt(_mat("couch").roughness, _mat("cm_enamel").roughness)
	for role in FAMILIES:
		var mat := _mat(role)
		var colour := mat.albedo_texture.get_image()
		var slopes := mat.normal_texture.get_image()
		var xy := Vector2.ZERO
		var low := 1.0
		var high := 0.0
		for y in Finish.SIZE:
			for x in Finish.SIZE:
				var p := colour.get_pixel(x, y)
				low = minf(low, p.a)
				high = maxf(high, p.a)
				var n := slopes.get_pixel(x, y)
				xy += Vector2(n.r - 0.5, n.g - 0.5).abs()
		assert_gt(high - low, 0.06, role + " has roughness variation")
		assert_gt(xy.length(), 100.0, role + " has physical relief")
		if role == "bare_alloy":
			assert_gt(xy.y, 2.0 * xy.x, "brush marks run predominantly along the stock")


func test_normals_wrap_across_both_axes_and_preserve_tangent_sign() -> void:
	var height := PackedFloat32Array()
	height.resize(Finish.SIZE * Finish.SIZE)
	height[Finish.SIZE - 1] = 0.5
	height[(Finish.SIZE - 1) * Finish.SIZE] = 0.5
	var corner := Finish._normals(height, 1.0).get_image().get_pixel(0, 0)
	var expected := Vector3(0.5, -0.5, 2.0).normalized()
	assert_almost_eq(corner.r * 2.0 - 1.0, expected.x, 0.01)
	assert_almost_eq(corner.g * 2.0 - 1.0, expected.y, 0.01)
