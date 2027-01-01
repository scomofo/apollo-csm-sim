## The optical axis stays with the LM. Telemetry can vanish or disagree
## with the target and must never steer either the head or the vehicles.
extends GutTest

const Sight := preload("res://src/cabin/lm_docking_sight.gd")
const Hull := preload("res://src/presentation/csm_hull.gd")
const Rig := preload("res://scenes/player/desktop_rig.tscn")
const View := preload("res://src/presentation/space_view.gd")
var vp: SubViewport
var cabin: LmCabin
var rig: Node3D
var camera: Camera3D


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	vp = SubViewport.new()
	vp.size = Vector2i(800, 450)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.handle_input_locally = true
	add_child_autofree(vp)
	cabin = LmCabin.new()
	vp.add_child(cabin)
	rig = Rig.instantiate()
	cabin.anchor.add_child(rig)
	camera = rig.get_node("Camera3D")
	camera.current = true
	Bus.set_value("lm.dyn.config", "lm_ascent")
	Bus.set_value("lm.dyn.landed", false)
	Bus.set_value("lm.sys.powered", true)
	Bus.set_value("lm.eps.bus_v", 28.0)
	Bus.set_value("lm.dyn.att_q", Quaternion.IDENTITY)
	Bus.set_value("dyn.att_q", Docking.LM_IN_CSM.inverse())
	Bus.set_value("dock.state", "free")
	Bus.set_value("dock.range_m", 1.0)
	Bus.set_value("dock.rel_pos", Vector3.RIGHT)
	Bus.set_value("dock.rel_vel", Vector3.LEFT * 0.1)
	Bus.set_value("dock.misalign_deg", 0.0)
	cabin._process(0.0)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	vp.push_input(event, true)


func test_docking_cues_use_the_port_geometry_and_never_the_radar() -> void:
	Bus.set_value("lm.rr.range_m", 2700.0)
	Bus.set_value("lm.rr.no_track", true)
	var data := Sight.geometry()
	assert_almost_eq(data.gap_m, 1.0, 0.0001)
	assert_almost_eq(data.closing_mps, 0.1, 0.0001)
	assert_eq(data.cue, "ALIGNED")
	Bus.set_value("dock.rel_vel", Vector3(-0.1, -0.2, 0.0))
	assert_eq(Sight.geometry().cue, "DRIFT")
	Bus.set_value("dock.rel_vel", Vector3.LEFT * 0.32)
	assert_eq(Sight.geometry().cue, "SLOW")
	Bus.set_value("dock.rel_vel", Vector3.RIGHT * 0.1)
	assert_eq(Sight.geometry().cue, "OPENING")
	Bus.set_value("lm.dyn.omega", Vector3.UP * 0.05)
	assert_eq(Sight.geometry().cue, "ROTATE")
	Bus.set_value("dock.rel_pos", Vector3(1, -0.35, 0))
	assert_eq(Sight.geometry().cue, "OFFSET")
	Bus.set_value("dock.misalign_deg", 11.0)
	assert_eq(Sight.geometry().cue, "ALIGN")


func test_combiner_power_dimming_and_authentic_mode() -> void:
	var sight := cabin.sight
	assert_true(sight.visible)
	assert_true(sight.strip.visible)
	Bus.set_value("dock.rel_vel", Vector3.RIGHT * 0.0001)
	sight.refresh()
	assert_eq(sight.closure.text, "0.00")
	assert_gt(float(sight.optics.get_shader_parameter("intensity")), 0.0)
	Bus.set_value("present.comfort.authentic", true)
	sight.refresh()
	assert_false(sight.strip.visible)
	assert_gt(float(sight.optics.get_shader_parameter("intensity")), 0.0)
	Bus.set_value("ctl.lm.lights.panel", 0)
	sight.refresh()
	assert_eq(sight.optics.get_shader_parameter("intensity"), 0.0)
	Bus.set_value("present.comfort.authentic", false)
	Bus.set_value("ctl.lm.lights.panel", 3)
	Bus.set_value("lm.sys.powered", false)
	sight.refresh()
	assert_false(sight.strip.visible)
	assert_eq(sight.optics.get_shader_parameter("intensity"), 0.0)
	Bus.set_value("dock.range_m", 4000.0)
	sight.refresh()
	assert_false(sight.visible)


func test_overhead_axis_uses_the_physical_target_and_does_not_chase_it() -> void:
	var before := camera.transform
	_press(KEY_U)
	assert_true(rig.is_inspecting())
	assert_almost_eq(cabin.to_local(camera.global_position), Sight.EYE, Vector3.ONE * 0.00001)
	var target := Docking.LM_IN_CSM.inverse() * (Hull.TARGET - Hull.NOSE_TIP)
	for range_m in [0.0, 1.0, 10.0, 40.0]:
		var sightline := camera.global_position.direction_to(cabin.to_global(target + Vector3.RIGHT * range_m))
		assert_gt((-camera.global_basis.z).dot(sightline), 0.99999)
	var fixed := camera.transform
	Bus.set_value("dock.rel_pos", Vector3(1, 0.3, 0.4))
	cabin.sight.refresh()
	assert_eq(cabin.sight.cue.text, "OFFSET")
	assert_true(camera.transform.is_equal_approx(fixed))
	Bus.set_value("dock.state", "docked")
	rig._process(0.0)
	assert_false(rig.is_inspecting())
	assert_true(camera.transform.is_equal_approx(before))
	_press(KEY_U)
	assert_false(rig.is_inspecting())


func test_forward_inspection_requires_the_real_window_and_is_reversible() -> void:
	var csm := Node3D.new()
	vp.add_child(csm)
	rig.columbia = csm
	var initial := camera.transform
	csm.position = cabin.to_global(LmCabin.EYE_CDR + Vector3(0, -1, 38))
	_press(KEY_B)
	assert_true(rig.is_inspecting())
	assert_gt((-camera.global_basis.z).dot(camera.global_position.direction_to(csm.position)), 0.99999)
	var fixed := camera.transform
	csm.position = cabin.to_global(LmCabin.EYE_CDR + Vector3(0, 0, -8))
	rig._process(0)
	assert_true(camera.transform.is_equal_approx(fixed))
	_press(KEY_B)
	assert_true(camera.transform.is_equal_approx(initial))
	assert_false(rig.inspect_columbia())
	csm.position = cabin.to_global(LmCabin.EYE_CDR + Vector3(7, 0, 3))
	assert_false(rig.inspect_columbia())
	cabin.next_seat()
	assert_false(rig.inspect_docking())


func test_probe_and_target_project_to_distinct_places_in_the_overhead_window() -> void:
	var view := View.new()
	vp.add_child(view)
	view.vehicle = "lm"
	view.view_mode = 2
	view.eye_camera = camera
	view.set_process(false)
	camera.make_current()
	# A controlled 1 m axial gap, with Columbia indexed for the CDR.
	var r := Bodies.R_EARTH + 185000.0
	Bus.set_value("dyn.primary", "earth")
	Bus.set_value("lm.dyn.primary", "earth")
	Bus.set_value("dyn.config", "csm")
	Bus.set_value("lm.dyn.r_m", [r, 0.0, 0.0])
	Bus.set_value("dyn.r_m", [r + 8.0, 0.0, 0.0])
	assert_true(rig.inspect_docking())
	view._process(0.0)
	var centre := vp.size * 0.5
	var target := view.csm.to_global(Hull.TARGET)
	var tip := view.csm.to_global(Hull.NOSE_TIP)
	assert_almost_eq(camera.unproject_position(target), centre, Vector2.ONE * 0.1)
	assert_gt(camera.unproject_position(tip).distance_to(centre), 90.0)
	assert_almost_eq(cabin.to_local(tip), Vector3.RIGHT, Vector3.ONE * 0.0001)
	if DisplayServer.get_name() == "headless":
		return
	await wait_process_frames(2)
	RenderingServer.force_draw()
	RenderingServer.force_draw()
	var img := vp.get_texture().get_image()
	var folder := OS.get_environment("APOLLO_OPTICS_CHECK")
	if not folder.is_empty():
		img.save_png(folder.path_join("indexed.png"))
	assert_gt(img.get_pixel(400, 225).v, 0.10)
