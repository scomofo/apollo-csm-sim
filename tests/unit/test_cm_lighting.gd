## Check the visible lamps as well as the lights they represent.
extends GutTest

const Lighting := preload("res://src/cabin/cm_lighting.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func _lens(cabin: CmCabin, key: String) -> StandardMaterial3D:
	var panel := cabin.panel_node(Lighting.FIXTURES[key][0])
	var lens: MeshInstance3D = panel.get_node(key + "Hood/Diffuser")
	return lens.material_override


func test_lenses_track_dimmer_independent_feeds_and_brownout_recovery() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var peak := _lens(cabin, "FloodLeft").emission_energy_multiplier
	assert_gt(peak, 0.0)
	for i in 4:
		cabin.items.P2_FLOOD.position_index = i
		var fraction: float = [0.0, 0.20, 0.55, 1.0][i]
		for key in ["FloodLeft", "FloodRight", "FloodNavigation", "FloodCentre"]:
			var glass := _lens(cabin, key)
			assert_almost_eq(glass.emission_energy_multiplier, fraction * peak, 0.0001, key)
			assert_eq(glass.emission, cabin.get_node(key).light_color)
	for key in ["UtilityLeft", "UtilityRight"]:
		assert_eq(_lens(cabin, key).emission_energy_multiplier, 0.0)
	cabin.items.P15_UTILITY.actuate(1)
	assert_eq(_lens(cabin, "UtilityLeft").emission_energy_multiplier, peak)
	assert_eq(_lens(cabin, "UtilityRight").emission_energy_multiplier, 0.0)
	cabin.items.P16_UTILITY.actuate(1)
	Bus.set_value("eps.bus_b_v", 0.0)
	Bus.set_value("eps.bus_a_v", 14.0)
	for key: String in Lighting.FIXTURES:
		var expected := peak / 4 if key in ["FloodLeft", "FloodCentre", "FloodNavigation"] else 0.0
		assert_almost_eq(_lens(cabin, key).emission_energy_multiplier, expected, 0.0001, key)
	Bus.set_value("eps.bus_a_v", 0.0)
	for key: String in Lighting.FIXTURES:
		assert_eq(_lens(cabin, key).emission_energy_multiplier, 0.0, key)
		assert_eq(cabin.get_node(key).light_energy, 0.0, key)
	Bus.set_value("eps.bus_b_v", 28.0)
	for key in ["FloodRight", "UtilityRight", "FloodCentre", "FloodNavigation"]:
		assert_eq(_lens(cabin, key).emission_energy_multiplier, peak, key)


func test_fixtures_clear_the_controls_and_keep_the_six_light_budget() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	assert_eq(cabin.find_children("*", "Light3D", true, false).size(), 6)
	for key: String in Lighting.FIXTURES:
		var id: String = Lighting.FIXTURES[key][0]
		var panel := cabin.panel_node(id)
		var hood: MeshInstance3D = panel.get_node(key + "Hood")
		var bounds := hood.transform * hood.get_aabb()
		assert_gte(bounds.position.y, float(cabin.panels()[id].size.y) / 2 - 0.005, key)
		assert_false(cabin.get_node(key).shadow_enabled, key)
		assert_eq(hood.find_children("*", "CollisionObject3D", true, false).size(), 0)
		assert_true(_lens(cabin, key).emission_enabled)
		var offset: Vector3 = panel.transform * hood.position - cabin.get_node(key).position
		assert_lt(offset.length(), cabin.get_node(key).omni_range, key)


func test_scan_dimensions_and_exposed_toggle_returns() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	assert_almost_eq(CmCabin.TUNNEL_R, 0.3792, 0.005)
	for id in ["MDC4", "MDC5", "MDC6", "MDC7", "MDC8", "MDC9", "MDC13"]:
		var normal: Vector3 = cabin.panel_node(id).basis.z
		var turn := rad_to_deg(CmCabin.FACE_BASIS.z.signed_angle_to(normal, CmCabin.FACE_BASIS.y))
		assert_almost_eq(turn, -60.86 if normal.y < 0 else 60.67, 0.5, id)
	var keeper: MeshInstance3D = cabin.items.P1_GMBL_P1.get_node("Bushing")
	assert_between(keeper.get_aabb().end.z, 0.014, 0.015)
	assert_same(keeper.mesh, cabin.items.P1_GMBL_P2.get_node("Bushing").mesh)
	for key in ["P1_DV_THRUST_A", "LEB_OPTICS_MODE"]:
		var socket: MeshInstance3D = cabin.items[key].get_node("Bushing")
		assert_lt(socket.get_aabb().end.z, 0.008)
