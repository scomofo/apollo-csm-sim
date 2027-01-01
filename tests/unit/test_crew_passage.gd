## The transfer camera and wrist controls must agree with the flight
## model even when a checkpoint resumes between cabins.
extends GutTest

const Passage := preload("res://src/presentation/crew_passage.gd")


func test_desktop_crossing_stays_inside_the_common_bore() -> void:
	for i in 101:
		for returning in [false, true]:
			var pose := Passage.passage_pose(i / 100.0, returning)
			assert_almost_eq(pose.basis.determinant(), 1.0, 0.0001)
			if pose.origin.x >= 2.3 and pose.origin.x <= 4.15:
				assert_lt(Vector2(pose.origin.y, pose.origin.z).length(), 0.30)


func _press(main: Node, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	main._unhandled_input(event)


func test_change_seats_through_both_hatches_without_switching_flight_controls() -> void:
	Bus.reset()
	SimClock.reset()
	SimClock.manual = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	main.start_phase = "parking_orbit"
	add_child_autofree(main)
	await wait_process_frames(2)
	var dyn: Dynamics = main.rt.dynamics
	var system: Node = main.rt.systems.cabin_systems
	dyn.lm_config = "lm_ascent"
	dyn.descent_stage = {"get_s": -100.0}
	dyn.set_configuration("csm_lm")
	dyn.publish_state()
	main.rt.sequencer._on_docking_contact({"captured": true})
	system.tick(5.0)
	main.vehicles.update()
	main.set_view(1)
	_press(main, KEY_U)
	assert_true(main.view.inspect_collar)
	_press(main, KEY_I)
	assert_eq(main.view.view_mode, 2)
	assert_eq(main.menu.page, "transfer")
	assert_true(main.menu.is_shown())
	main.menu.activate("equalize")
	system.tick(66.0)
	main.menu.activate("cm")
	system.tick(1.7)
	main.menu.activate("lm")
	system.tick(1.7)
	main.menu.activate("inspect")
	assert_true(main.passage.inspecting)
	assert_eq(main.rig.get_parent(), main.passage)
	_press(main, KEY_L)
	system.tick(3.5)
	main.passage.refresh()
	assert_true(main.cabin.visible and main.lm_cabin.visible)
	assert_eq(Bus.get_value("dock.transfer.location"), "transit")
	var resume := main.rt.snapshot() as Dictionary
	var eye: Transform3D = main.rig.global_transform
	system.tick(3.5)
	main.passage.refresh()
	assert_eq(main.rig.get_parent(), main.lm_cabin.anchor)
	assert_eq(Bus.get_value("player.vehicle"), "csm")
	assert_eq(main.rt.restore(JSON.parse_string(JSON.stringify(resume))), "")
	main.passage.refresh()
	assert_true(main.rig.global_transform.is_equal_approx(eye))
	system.tick(3.5)
	main.passage.refresh()
	_press(main, KEY_I)
	main.menu.activate("samples")
	assert_false(main.menu.is_shown())
	assert_true(main.passage.inspecting)
	system.tick(5.0)
	_press(main, KEY_L)
	system.tick(7.0)
	main.passage.refresh()
	assert_eq(main.rig.get_parent(), main.cabin.anchor)
	_press(main, KEY_I)
	main.menu.activate("lm")
	system.tick(1.7)
	main.menu.activate("cm")
	system.tick(1.7)
	main.menu.activate("vent")
	system.tick(66.0)
	main.menu.activate("jettison")
	assert_false(Bus.get_value("ctl.seq.lm_jett"))
	main.menu.activate("jettison")
	assert_true(Bus.get_value("ctl.seq.lm_jett"))
	main.rt.sequencer._crew_commands()
	main.passage.refresh()
	assert_eq(dyn.config, "csm")
	assert_eq(main.rig.get_parent(), main.cabin.anchor)
	assert_false(main.lm_cabin.visible)
	assert_eq(Bus.get_value("dock.transfer.samples"), 1.0)
	main.rt.free_nodes()
