## A lifted-off ascent stage and a descent stage at rest use different
## frames. Their relative pose must survive a save and terrain rescaling.
extends GutTest

const Departure := preload("res://src/presentation/lm_departure.gd")
const Gear := preload("res://src/presentation/lm_gear.gd")
const Hull := preload("res://src/presentation/lm_hull.gd")
const AT := 212.0
const LAT := 0.67416
const LON := 23.47314
var dynamics: Dynamics


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	Bus.set_value("time.get_s", AT)
	dynamics = Dynamics.new()
	add_child_autofree(dynamics)
	dynamics.initialize("moon", AT, Vector3(Bodies.R_MOON + 112000, 0, 0), Vector3(0, 1630, 0), "csm_lm")
	assert_true(dynamics.undock())


func _park() -> void:
	var lm := dynamics.lm
	lm.landed_pos = Bodies.selenographic_to_fixed(LAT, LON,
		Bodies.R_MOON + Terrain.height(LAT, LON) + Dynamics.lm_cm_height("lm"))
	lm.landed_q = Quaternion(Vector3.RIGHT, lm.landed_pos.normalized())
	lm.landed = true
	lm.touchdown = {"get_s": AT - 30.0, "vertical_mps": 0.78}
	lm.hold_on_surface(AT)
	dynamics.publish_state()
	Bus.set_value("lm.touchdown", lm.touchdown)


func test_staging_preserves_the_landing_site_and_survives_reload() -> void:
	_park()
	var lm := dynamics.lm
	var site := lm.landed_pos
	var q := lm.landed_q
	var before := lm.traj.s.duplicate()
	assert_true(dynamics.stage_lm())
	var stage: Dictionary = Bus.get_value("lm.descent_stage")
	assert_eq(stage.landed_pos, [site.x, site.y, site.z])
	assert_eq(stage.landed_q, [q.x, q.y, q.z, q.w])
	assert_eq(stage.get_s, AT)
	assert_eq(stage.touchdown, lm.touchdown)
	# Staging shifts only the centre of mass, leaving the docking port in place.
	var offset := Basis(lm.attitude.q).x * (Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent"))
	for i in 3:
		assert_almost_eq(lm.traj.s[i], before[i] + offset[i], 0.0001)
	assert_false(dynamics.stage_lm())
	var save: Dictionary = JSON.parse_string(JSON.stringify(dynamics.snapshot()))
	var lm_save: Dictionary = JSON.parse_string(JSON.stringify(lm.snapshot()))
	dynamics.initialize("moon", AT, Vector3(Bodies.R_MOON + 112000, 0, 0), Vector3(0, 1630, 0), "csm")
	assert_eq(Bus.get_value("lm.descent_stage"), {})
	dynamics.restore(save, lm_save)
	var loaded: Dictionary = Bus.get_value("lm.descent_stage")
	assert_eq(loaded.landed_pos, stage.landed_pos)
	assert_almost_eq(loaded.touchdown.vertical_mps, 0.78, 0.00001)
	# A legacy checkpoint without this optional record must clear the landmark.
	save.erase("descent_stage")
	dynamics.restore(save, lm_save)
	assert_eq(Bus.get_value("lm.descent_stage"), {})


func test_an_airborne_abort_does_not_plant_a_descent_stage_on_the_moon() -> void:
	assert_false(dynamics.lm.landed)
	assert_true(dynamics.stage_lm())
	assert_eq(Bus.get_value("lm.descent_stage"), {})


func test_parked_pose_and_crush_follow_the_soil_across_camera_scales() -> void:
	_park()
	var stage := Departure.new()
	add_child_autofree(stage)
	var ground := LunarGround.new()
	ground.threaded = false
	add_child_autofree(ground)
	var stroke := stage.eye_drop(AT)
	assert_gt(stroke, 0.08)
	assert_true(dynamics.stage_lm())
	assert_eq(stage.eye_drop(AT), stroke)
	var p := LunarGround.lm_moon_fixed()
	var up := dynamics.lm.landed_pos.normalized()
	var turn := Frames.LM_BODY_TO_GODOT * Basis(dynamics.lm.landed_q).transposed()
	for scale: float in [1.0, 0.65, 0.001]:
		var eye := Vector3.ZERO if scale == 1.0 else Vector3(-0.5, 0.8, -1.3)
		var off := turn.inverse() * eye - up * stroke
		var at := PackedFloat64Array([p[0] + off.x, p[1] + off.y, p[2] + off.z])
		assert_true(ground.follow(at, LunarGround.height_over_ground(at), turn, scale, eye))
		stage.update_pose(ground, true, AT)
		assert_true(stage.visible)
		assert_eq(stage.stroke_m, stroke)
		var vehicle := (stage.position - eye) / scale + eye
		var seated := Vector3.DOWN * (Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent"))
		assert_almost_eq(vehicle, seated, Vector3.ONE * 0.1)
		assert_almost_eq(stage.basis.x / scale, Vector3.UP, Vector3.ONE * 0.001)
		for leg: Node3D in stage.get_node("Descent/Gear").get_children():
			var sole := ground.to_local(leg.get_node("Pad").global_position)
			assert_almost_eq(sole.x, ground.soil_height(Vector2(sole.y, sole.z)), 0.02)
	stage.update_pose(ground, false, AT)
	assert_false(stage.visible)


func test_shifting_the_terrain_origin_during_ascent_does_not_move_the_stage() -> void:
	_park()
	var stage := Departure.new()
	add_child_autofree(stage)
	var ground := LunarGround.new()
	ground.threaded = false
	add_child_autofree(ground)
	var r := dynamics.lm.landed_pos
	var up := r.normalized()
	var west := up.cross(Vector3.BACK).normalized()
	assert_true(dynamics.stage_lm())
	Bus.set_value("lm.dyn.landed", false)
	for height: float in [8.0, 40.0, 120.0, 750.0]:
		var pos := r + up * height + west * (height * 0.25)
		var eci := Bodies.moon_fixed(AT) * pos
		Bus.set_value("lm.dyn.r_m", [eci.x, eci.y, eci.z])
		var eye := LunarGround.lm_moon_fixed()
		var turn := Basis(Vector3.BACK, 0.01 * height)
		assert_true(ground.follow(eye, height, turn, 1.0))
		stage.update_pose(ground, true, AT)
		assert_eq(stage.visible, height < Departure.MAX_SLANT_M)
		if stage.visible:
			# Inverse camera rotation plus current eye must return the same
			# place on the Moon, even as the mesh changes its centre.
			var actual := turn.transposed() * stage.position
			var expected := Vector3(r.x - eye[0], r.y - eye[1], r.z - eye[2]) - up * stage.stroke_m
			assert_almost_eq(actual, expected, Vector3.ONE * 0.002)


func test_aps_exhaust_requires_an_exposed_engine_and_live_thrust() -> void:
	_park()
	var craft := Node3D.new()
	var top := Node3D.new()
	top.name = "Ascent"
	add_child_autofree(craft)
	craft.add_child(top)
	Hull.build(top, null)
	Bus.set_value("lm.aps.thrust_n", 15000.0)
	assert_true(dynamics.stage_lm())
	Departure.engine(craft, AT)
	assert_false(top.has_node("APSExhaust"), "the bell is still inside the descent stage")
	var lm := dynamics.lm
	lm.landed = false
	# Lift the vehicle clear, with the same heading.
	lm.traj.set_state("moon", AT, lm.traj.pos() + lm.traj.pos().normalized() * 12.0, lm.traj.vel())
	dynamics.publish_state()
	Departure.engine(craft, AT)
	var exhaust := top.get_node("APSExhaust") as MeshInstance3D
	assert_true(exhaust.visible)
	assert_almost_eq(exhaust.position.x + exhaust.basis.y.x / 2, Hull.APS_LIP_M, 0.00001)
	var mat := exhaust.material_override as ShaderMaterial
	var level: float = mat.get_shader_parameter("power")
	Departure.engine(craft, AT)
	assert_eq(mat.get_shader_parameter("power"), level, "pause")
	Bus.set_value("lm.aps.thrust_n", 0.0)
	Departure.engine(craft, AT + 3.0)
	assert_false(exhaust.visible)
