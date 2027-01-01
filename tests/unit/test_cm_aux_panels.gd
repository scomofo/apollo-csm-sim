## Exercise the fitted hardware and its effect on the flight instruments.
extends SimTest


func _install() -> CmCabin:
	build("parking_orbit")
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	run(SimClock.FIXED_DT, false)
	return cabin


func test_servo_feed_cuts_the_clutch_not_the_gimbal_motor() -> void:
	var controls := _install().items
	var sps: Sps = rt.systems.sps
	controls.P1_GMBL_P1.position_index = 2
	controls.P1_GMBL_Y2.position_index = 2
	Bus.set_value("ctl.scs.tvc_drive_y", 2)
	run(SimClock.FIXED_DT, false)
	controls.P1_GMBL_P1.release()
	controls.P1_GMBL_Y2.release()
	assert_eq(sps.driving(), Vector2i(1, 2))
	controls.P7_SERVO_1.actuate(-1)
	assert_eq(sps.driving(), Vector2i(0, 2))
	assert_true(sps.motors[0])
	controls.P7_SERVO_1.actuate(-1)
	assert_eq(sps.driving(), Vector2i(1, 2))
	controls.P5_CB_AC2.actuate(1)
	assert_eq(sps.driving(), Vector2i.ZERO)
	controls.P7_SERVO_2.position_index = 2
	assert_eq(sps.driving(), Vector2i(0, 2))
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_eq(sps.driving(), Vector2i.ZERO)


func test_orbital_pitch_has_separate_ball_switches_and_never_steers() -> void:
	var items := _install().items
	var one: Node3D = items.P1_FDAI.get_node("Ball")
	var two: Node3D = items.P3_FDAI.get_node("Ball")
	var system: Node = rt.systems.cabin_systems
	Bus.set_value("scs.fdai.attitude", Quaternion.IDENTITY)
	items.P13_BODY.actuate(1)
	items.P13_FDAI1.actuate(1)
	system.tick(60.0)
	var earth := float(Bus.get_value("ordeal.pitch_rad"))
	assert_between(earth, 0.070, 0.072, "100 nmi Earth orbit")
	assert_true(one.basis.is_equal_approx(Basis(Vector3.RIGHT, earth)))
	assert_true(two.basis.is_equal_approx(Basis.IDENTITY))
	assert_eq(Bus.get_value("scs.fdai.attitude"), Quaternion.IDENTITY)
	items.P13_FDAI2.actuate(1)
	assert_true(two.basis.is_equal_approx(one.basis))
	items.P13_MODE.actuate(-1)
	system.tick(20.0)
	assert_almost_eq(system.pitch_rad, earth, 0.00001)
	items.P13_SLEW.actuate(-1)
	system.tick(1.0)
	items.P13_SLEW.release()
	assert_almost_eq(system.pitch_rad, earth - deg_to_rad(6.0), 0.00001)
	assert_eq(Bus.get_value("ctl.ordeal.slew"), 0)
	items.P13_BODY.position_index = 0
	items.P13_MODE.actuate(1)
	var start: float = system.pitch_rad
	system.tick(60.0)
	var lunar: float = system.pitch_rad - start
	assert_between(lunar, 0.049, 0.051)
	items.P13_ALT.position_index = 6
	system.tick(60.0)
	assert_lt(system.pitch_rad - start - lunar, lunar)
	items.P13_BODY.position_index = 1
	system.tick(0.0)
	assert_true(one.basis.is_equal_approx(Basis.IDENTITY))
	assert_true(two.basis.is_equal_approx(Basis.IDENTITY))


func test_pump_gauging_and_indicator_supplies_follow_their_branches() -> void:
	var items := _install().items
	var system: Node = rt.systems.cabin_systems
	assert_true(items.P3_SPS_MASS.powered)
	items.P4_SPS.position_index = 1
	system.tick(0.0)
	assert_false(items.P3_SPS_MASS.powered)
	assert_true(items.P3_SPS_CHAMBER.powered)
	items.P4_SPS.position_index = 0
	system.tick(0.0)
	assert_true(items.P3_SPS_MASS.powered)
	items.P5_CB_AC2.actuate(1)
	system.tick(0.0)
	assert_false(items.P3_SPS_MASS.powered)
	assert_eq(items.P4_SUIT_FLOW.text(), "1")
	items.P4_SUIT_2.position_index = 2
	rt.systems.ecs.tick(0.0)
	assert_eq(items.P4_SUIT_FLOW.text(), "2")
	assert_true(items.P2_GLYCOL_PUMP_FAIL.lit)
	items.P4_GLYCOL.position_index = 2
	rt.systems.ecs.tick(0.0)
	assert_false(items.P2_GLYCOL_PUMP_FAIL.lit)
	items.P5_CB_AC2.actuate(-1)
	items.P7_FDAI.position_index = 2
	system.tick(0.0)
	var ball: Node3D = items.P1_FDAI.get_node("Ball")
	var initial := ball.basis
	Bus.set_value("scs.fdai.attitude", Quaternion(Vector3.RIGHT, 0.78))
	assert_eq(ball.basis, initial)
	assert_false(items.P1_FDAI.get_node("RollRate").visible)
	assert_true(items.P3_FDAI.get_node("RollRate").visible)
	items.P7_FDAI.position_index = 0
	system.tick(0.0)
	assert_eq(items.P1_GPI_P.text(), "-----")
	assert_false(items.P1_GPI_Y.get_node("GpiPointer").visible)
	items.P7_FDAI.position_index = 3
	system.tick(0.0)
	assert_true(ball.basis.is_equal_approx(items.P3_FDAI.get_node("Ball").basis))
	assert_true(items.P1_GPI_Y.get_node("GpiPointer").visible)


func test_tunnel_isolation_vent_and_detachment() -> void:
	var items := _install().items
	var system: Node = rt.systems.cabin_systems
	items.P12_VENT.position_index = 1
	system.tick(120.0)
	assert_eq(items.P12_PRESS.value, 0.0)
	Bus.set_value("dock.state", "docked")
	system.tick(16.0)
	var first: float = items.P12_PRESS.value
	assert_between(first, 3.15, 3.17)
	items.P12_VENT.position_index = 0
	system.tick(1000.0)
	assert_eq(system.tunnel_psi, first)
	items.P12_VENT.position_index = 2
	system.tick(0.0)
	assert_almost_eq(items.P12_PRESS.value, first - 5.0, 0.0001)
	Bus.set_value("mission.cabin_vented", true)
	system.tick(0.0)
	assert_almost_eq(items.P12_PRESS.value, first, 0.0001)
	items.P12_VENT.position_index = 3
	system.tick(120.0)
	assert_lt(items.P12_PRESS.value, 0.01)
	Bus.set_value("dock.state", "free")
	system.tick(0.0)
	assert_eq(system.tunnel_psi, 0.0)


func test_ordeal_panel_dimmer_and_main_a_loss() -> void:
	var cabin := _install()
	var mark: Label3D = cabin.panel_node("MDC13").get_node("P13_MODECaption")
	var bright := mark.modulate
	cabin.items.P13_LIGHT.actuate(-1)
	var off := mark.modulate
	cabin.items.P13_LIGHT.actuate(-1)
	assert_lt(off.v, mark.modulate.v)
	assert_lt(mark.modulate.v, bright.v)
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_eq(mark.modulate, off)
	Bus.set_value("eps.bus_a_v", 28.0)
	cabin.items.P13_LIGHT.position_index = 2
	assert_eq(mark.modulate, bright)


func test_utility_lamps_and_optical_sights_are_station_powered() -> void:
	var cabin := _install()
	for side in ["Left", "Right"]:
		var panel := "P15_" if side == "Left" else "P16_"
		var sight := cabin.get_node("COAS" + side) as MeshInstance3D
		var lamp := cabin.get_node("Utility" + side) as OmniLight3D
		assert_false(sight.visible)
		assert_false(lamp.visible)
		cabin.items[panel + "COAS"].actuate(1)
		cabin.items[panel + "UTILITY"].actuate(1)
		assert_true(sight.visible)
		assert_true(lamp.visible)
		var eye := CmCabin.EYE_CDR if side == "Left" else CmCabin.EYE_LMP
		var opening := CmCabin.window_point(side + "Rendezvous", Vector2.ZERO)
		assert_gt((opening - eye).normalized().dot(-sight.basis.z), 0.999)
		Bus.set_value("eps.bus_a_v" if side == "Left" else "eps.bus_b_v", 0.0)
		assert_false(sight.visible)
		assert_false(lamp.visible)


func test_save_and_legacy_restore_reset_all_auxiliary_selectors_and_memory() -> void:
	var items := _install().items
	var system: Node = rt.systems.cabin_systems
	items.P13_BODY.position_index = 2
	items.P13_FDAI2.actuate(1)
	items.P5_CB_AC1.actuate(1)
	items.P9_AUDIO_MASTER.position_index = 1
	system.tick(65.0)
	var expected: float = system.pitch_rad
	var saved: Dictionary = JSON.parse_string(JSON.stringify(rt.snapshot()))
	system.tick(45.0)
	assert_eq(rt.restore(saved), "")
	assert_almost_eq(system.pitch_rad, expected, 0.00001)
	assert_false(items.P5_CB_AC1.closed)
	assert_eq(items.P9_AUDIO_MASTER.position_index, 1)
	for row in CockpitLayout.load_default().rows:
		if CmCabin.AUX.has(row.panel) and row.channel.begins_with("ctl."):
			assert_true(SimRuntime.CONTROL_DEFAULTS.has(row.channel), row.id)
			saved.controls.erase(row.channel)
	saved.vehicles.csm.systems.erase("cabin_systems")
	assert_eq(rt.restore(saved), "")
	assert_eq(system.pitch_rad, 0.0)
	assert_eq(items.P13_BODY.position_index, 1)
	assert_eq(items.P13_FDAI2.position_index, 0)
	assert_true(items.P5_CB_AC1.closed)
	assert_eq(items.P9_AUDIO_MASTER.position_index, 3)
