## Keep surface effects in the physical frame across desktop, chase and XR.
extends GutTest

const Surface := preload("res://src/presentation/lm_surface.gd")
const View := preload("res://src/presentation/space_view.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_power_and_clearance_govern_dust() -> void:
	assert_eq(Surface.intensity(0.0, 0.0, false, -1.0), 0.0)
	assert_eq(Surface.intensity(50.0, 45000.0, false, -1.0), 0.0)
	assert_eq(Surface.intensity(0.0, 45000.0, false, -1.0), 1.0)
	assert_almost_eq(Surface.intensity(Surface.DUST_M / 2, 6250.0, false, -1.0), 0.25, 0.0001)
	assert_eq(Surface.intensity(0.0, 0.0, true, 0.0), 0.0, "no exhaust on an unpowered landing")
	assert_eq(Surface.intensity(0.0, 12500.0, true, -1.0), 0.0, "no hit in a surface start")
	assert_eq(Surface.intensity(0.0, 12500.0, true, Surface.TRAIL_S), 0.0)
	assert_almost_eq(Surface.intensity(0.0, 12500.0, true, Surface.TRAIL_S / 2), 0.5, 0.0001)


func test_shadow_and_exhaust_stay_fixed_when_moving_the_eye() -> void:
	var terrain := LunarGround.new()
	add_child_autofree(terrain)
	var fx := Surface.new()
	var body := Frames.LM_BODY_TO_GODOT
	var grid := Basis(Vector3.RIGHT, 0.73)
	var centre := Vector3(-1736.0, 0.45, 0.82)
	Bus.set_value("lm.dps.thrust_n", 12500.0)
	for scale in [1.0, 3.7, 0.003]:
		var eye := Vector3(-0.5, 1.7, -1.21)
		# Moving the camera scales the scene about the eye.
		terrain.transform = Transform3D(body * grid * scale, eye * (1.0 - scale) - body * grid * centre * scale)
		fx.update(terrain, eye, scale, body * Vector3.RIGHT, 0.6, 5.0, 0.0, 3.0)
		assert_almost_eq(fx.origin, centre, Vector3.ONE * 0.001)
		assert_almost_eq(fx.body_from_grid * Vector3.BACK, grid.z, Vector3.ONE * 0.00001)
		assert_almost_eq(fx.shadow, 0.6, 0.0001)
		assert_gt(fx.dust, 0.9)
	fx.update(terrain, Vector3.ZERO, 1.0, Vector3.DOWN, 1.0, 5.0, 0.0, 3.0)
	assert_eq(fx.shadow, 0.0, "Sun below the horizon")
	fx.update(terrain, Vector3.ZERO, 1.0, Vector3.UP, 0.0, 5.0, 0.0, 3.0)
	assert_eq(fx.shadow, 0.0, "eclipse")
	fx.update(terrain, Vector3.ZERO, 1.0, Vector3.UP, 1.0, Surface.LIMIT_M, 0.0, 3.0)
	assert_eq(fx.shadow, 0.0, "fade before leaving the near field")


func test_saved_impact_replays_the_same_decay_with_the_engine_off() -> void:
	var terrain := LunarGround.new()
	add_child_autofree(terrain)
	terrain.basis = Frames.LM_BODY_TO_GODOT
	var fx := Surface.new()
	Bus.set_value("lm.dyn.landed", true)
	Bus.set_value("lm.touchdown", {"get_s": 250.0, "dps_thrust_n": 6250.0})
	Bus.set_value("lm.dps.thrust_n", 0.0)
	for t in [250.0, 252.0, 250.0, 250.0]:
		fx.update(terrain, Vector3.ZERO, 1.0, Vector3.UP, 1.0, 3.6, 0.0, t)
		assert_eq(fx.dust, 0.0 if t > 251.0 else 0.5)
	fx.clear(terrain)
	assert_eq(fx.dust, 0.0)
	assert_eq(fx.shadow, 0.0)
	assert_eq(terrain._material.get_shader_parameter("lm_light"), Vector4.ZERO)
	assert_eq(terrain._material.get_shader_parameter("lm_plume"), Vector4.ZERO)


func test_liftoff_separates_shadows_and_leaves_the_dust_at_the_site() -> void:
	var terrain := LunarGround.new()
	add_child_autofree(terrain)
	var stage := Surface.Departure.new()
	add_child_autofree(stage)
	stage.show()
	var fx := Surface.new()
	var arm := Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent")
	var axes := Frames.LM_BODY_TO_GODOT
	stage.grid_origin = Vector3(3.6, 0.0, 0.0)
	Bus.set_value("lm.dyn.config", "lm_ascent")
	Bus.set_value("lm.aps.thrust_n", SpacecraftData.section("aps")["thrust_n"])
	for rise: float in [0.0, 4.0, 21.0]:
		var centre := stage.grid_origin + Vector3.RIGHT * (arm + rise)
		terrain.transform = Transform3D(axes, -(axes * centre))
		fx.update(terrain, Vector3.ZERO, 1.0, axes.x, 0.8, centre.x, 0.0, 5.0, stage)
		var mat := terrain._material
		assert_true(mat.get_shader_parameter("lm_staged"))
		assert_eq(mat.get_shader_parameter("lm_parked"), stage.grid_origin)
		assert_almost_eq(mat.get_shader_parameter("lm_centre"), stage.grid_origin + Vector3.RIGHT * rise, Vector3.ONE * 0.001)
		for channel in ["lm_light", "lm_parked_light"]:
			var light: Vector4 = mat.get_shader_parameter(channel)
			assert_almost_eq(light.w, 0.8, 0.0001)
		assert_eq(fx.dust > 0.0, rise < 20.0)
	fx.clear(terrain)
	assert_false(terrain._material.get_shader_parameter("lm_staged"))
	assert_eq(terrain._material.get_shader_parameter("lm_parked_light"), Vector4.ZERO)


func test_close_chase_uses_full_scale_and_staging_clears_effects() -> void:
	var view := View.new()
	add_child_autofree(view)
	view.ground.threaded = false
	var site := Bodies.selenographic_to_fixed(0.67416, 23.47314, Bodies.R_MOON + Terrain.height(0.67416, 23.47314) + 3.6)
	var r := Bodies.moon_fixed(0.0) * site
	var up := r.normalized()
	Bus.set_value("dyn.primary", "moon")
	Bus.set_value("dyn.r_m", [r.x, r.y, r.z + 100000.0])
	Bus.set_value("dyn.config", "csm")
	Bus.set_value("dock.state", "free")
	Bus.set_value("lm.dyn.primary", "moon")
	Bus.set_value("lm.dyn.config", "lm")
	Bus.set_value("lm.dyn.r_m", [r.x, r.y, r.z])
	Bus.set_value("lm.dyn.landed", true)
	Bus.set_value("lm.dyn.landed_pos_m", [site.x, site.y, site.z])
	Bus.set_value("lm.dyn.att_q", Quaternion(Vector3.RIGHT, up))
	Bus.set_value("lm.touchdown", {"get_s": -0.2, "vertical_mps": 0.8, "dps_thrust_n": 12500.0})
	view.vehicle = "lm"
	view.view_mode = 1
	view.chase_pitch = -1.2
	view._process(0.0)
	assert_true(view.surface_chase)
	assert_true(view.lm_free.visible)
	assert_eq(view.ground_scale, 1.0)
	assert_gt(view.camera.position.y, -3.0)
	assert_gt(view.gear_stroke, 0.08)
	for leg: Node3D in view.lm_free.get_node("Descent/Gear").get_children():
		var pad: Vector3 = leg.get_node("Pad").global_position
		var local := view.ground.to_local(pad)
		assert_almost_eq(local.x, view.ground.soil_height(Vector2(local.y, local.z)), 0.015, "sole on soil")
	assert_gt(view.surface.dust, 0.5)
	view.view_mode = 2
	view._process(0.0)
	assert_false(view.surface_chase)
	assert_false(view.lm_free.visible)
	assert_lt(view.ground_scale, 1.0)
	assert_gt(view.surface.dust, 0.5)
	Bus.set_value("lm.dyn.config", "lm_ascent")
	view._process(0.0)
	assert_eq(view.surface.dust, 0.0)
	assert_eq(view.surface.shadow, 0.0)
	assert_eq(view.gear_stroke, 0.0)
