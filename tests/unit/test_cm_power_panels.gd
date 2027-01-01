## Panel 8 routes SM jet coils. Panel 5 routes fuel cell pumps and
## auxiliary loads. Operate the mounted controls through the signal bus.
extends SimTest


func _install() -> Dictionary:
	build("lunar_orbit")
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	run(SimClock.FIXED_DT, false)
	return cabin.items


func test_auto_coils_follow_both_logic_breakers_and_the_selected_main() -> void:
	var items := _install()
	# A fixed THC demand gives one +X jet per enabled quad.
	Bus.set_value("ctl.thc", Vector3.RIGHT)
	var rcs: Node = rt.systems.rcs
	rcs.tick(SimClock.FIXED_DT)
	var full: Vector3 = Bus.get_value("rcs.force_body")
	assert_gt(full.x, 0.0)
	for quad in ["A", "B", "C", "D"]:
		var direction := -1 if quad in ["A", "C"] else 1
		var selector: Node3D = items["P8_AUTO_" + quad]
		selector.actuate(direction)
		var fuel: float = Bus.get_value("rcs.quad_%s_kg" % quad.to_lower())
		rcs.tick(SimClock.FIXED_DT)
		assert_almost_eq(Bus.get_value("rcs.force_body").x, 0.75 * full.x, 0.001)
		assert_eq(Bus.get_value("rcs.quad_%s_kg" % quad.to_lower()), fuel)
		selector.actuate(-direction)
	items.P8_CB_LOGIC_A.actuate(1)
	rcs.tick(SimClock.FIXED_DT)
	assert_almost_eq(Bus.get_value("rcs.force_body"), full * 0.5, Vector3.ONE * 0.001)
	items.P8_CB_LOGIC_B.actuate(1)
	rcs.tick(SimClock.FIXED_DT)
	assert_eq(Bus.get_value("rcs.force_body"), Vector3.ZERO)
	items.P8_CB_LOGIC_A.actuate(-1)
	items.P8_CB_LOGIC_B.actuate(-1)
	items.P3_CB_MAIN_A.actuate(1)
	rt.systems.eps.tick(SimClock.FIXED_DT)
	rcs.tick(SimClock.FIXED_DT)
	assert_almost_eq(Bus.get_value("rcs.force_body"), full * 0.5, Vector3.ONE * 0.001)
	for selector in [items.P8_AUTO_A, items.P8_AUTO_C]:
		selector.actuate(-1)
		selector.actuate(-1)
	rcs.tick(SimClock.FIXED_DT)
	assert_eq(Bus.get_value("rcs.force_body"), full, "transfer both quads to main B")
	items.P2_RCS_QUAD_C.actuate(-1)
	rcs.tick(SimClock.FIXED_DT)
	assert_almost_eq(Bus.get_value("rcs.force_body").x, 0.75 * full.x, 0.001, "quad valve still isolates C")


func test_direct_rotation_bypasses_auto_and_either_feed_can_carry_each_axis() -> void:
	var items := _install()
	items.P8_CB_LOGIC_A.actuate(1)
	items.P8_CB_LOGIC_B.actuate(1)
	var rcs: Node = rt.systems.rcs
	Bus.set_value("guid.rcs_rot_cmd", Vector3.ONE)
	rcs.tick(SimClock.FIXED_DT)
	assert_eq(Bus.get_value("rcs.torque_body"), Vector3.ZERO, "automatic rotation isolated")
	items.P1_ATT_SOURCE.actuate(1)
	items.P1_ATT_SOURCE.actuate(1)
	Bus.set_value("ctl.rhc", Vector3.ONE)
	rcs.tick(SimClock.FIXED_DT)
	var full: Vector3 = Bus.get_value("rcs.torque_body")
	assert_gt(full[full.min_axis_index()], 0.0, "all axes respond")
	assert_eq(Bus.get_value("rcs.active_jets"), 8)
	for key in ["AC_ROLL", "BD_ROLL", "PITCH", "YAW"]:
		var a: Node3D = items["P8_CB_%s_A" % key]
		var b: Node3D = items["P8_CB_%s_B" % key]
		a.actuate(1)
		rcs.tick(SimClock.FIXED_DT)
		assert_eq(Bus.get_value("rcs.torque_body"), full, key + " on B only")
		b.actuate(1)
		rcs.tick(SimClock.FIXED_DT)
		var remaining := full
		match key:
			"PITCH": remaining.y = 0.0
			"YAW": remaining.z = 0.0
			_: remaining.x *= 0.5
		assert_almost_eq(Bus.get_value("rcs.torque_body"), remaining, Vector3.ONE * 0.001, key + " isolated")
		assert_eq(Bus.get_value("rcs.active_jets"), 6)
		a.actuate(-1)
		rcs.tick(SimClock.FIXED_DT)
		assert_eq(Bus.get_value("rcs.torque_body"), full, key + " on A only")
		b.actuate(-1)


func test_pump_and_branch_selection_move_cell_loads_and_suit_flow() -> void:
	var items := _install()
	var base := float(Bus.get_value("eps.load_w"))
	assert_eq(Bus.get_value("ecs.suit_flow"), 1)
	for n in [1, 2, 3]:
		var direction := 1 if n == 2 else -1
		var pump: Node3D = items["P5_FC%d_PUMP" % n]
		pump.actuate(direction)
		run(SimClock.FIXED_DT, false)
		assert_eq(items["P3_FC%d_POWER" % n].value, 0.0, "pump OFF")
		assert_true(items["P3_TB_FC%d" % n].shown, "DC contactors still closed")
		pump.actuate(-direction)
	items.P5_CB_AC1.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_eq(items.P3_FC1_POWER.value, 0.0)
	assert_gt(items.P3_FC2_POWER.value, 0.0)
	assert_eq(items.P3_FC3_POWER.value, 0.0)
	assert_eq(Bus.get_value("ecs.suit_flow"), 0)
	assert_eq(Bus.get_value("eps.load_w"), base - 70.0)
	items.P5_FC1_PUMP.actuate(-1)
	items.P5_FC1_PUMP.actuate(-1)
	items.P4_SUIT_1.actuate(-1)
	items.P4_SUIT_1.actuate(-1)
	items.P4_SUIT_2.actuate(-1)
	run(SimClock.FIXED_DT, false)
	assert_gt(items.P3_FC1_POWER.value, 0.0, "pump 1 transferred to AC2")
	assert_eq(Bus.get_value("ecs.suit_flow"), 2)
	assert_eq(items.P4_SUIT_FLOW.text(), "2")
	assert_eq(Bus.get_value("eps.load_w"), base + 70.0)
	items.P5_CB_AC2.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_true(items.P2_GLYCOL_PUMP_FAIL.lit)
	assert_eq(Bus.get_value("ecs.suit_flow"), 0)
	assert_eq(items.P3_FC1_POWER.value, 0.0)
	assert_eq(items.P3_FC2_POWER.value, 0.0)
	assert_true(items.P2_CW_BUS_A_UV.lit, "batteries carry the load")
	items.P5_CB_AC1.actuate(-1)
	items.P4_GLYCOL.actuate(1)
	items.P4_GLYCOL.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_false(items.P2_GLYCOL_PUMP_FAIL.lit, "alternate glycol feed")


func test_auxiliary_breakers_affect_charging_and_thermal_loads_and_survive_restore() -> void:
	var items := _install()
	var base := float(Bus.get_value("eps.load_w"))
	rt.systems.eps.batt_ah[0] -= 1.0
	Bus.set_value("ctl.lm.power", true)
	items.P3_LM_POWER.actuate(1)
	run(0.1, false)
	assert_gt(float(Bus.get_value("eps.lm_draw_a")), 0.0)
	items.P5_CB_LM_POWER.actuate(1)
	items.P5_CB_FAN.actuate(1)
	items.P5_CB_GLYCOL.actuate(1)
	items.P8_AUTO_C.actuate(-1)
	items.P8_CB_PITCH_B.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_eq(Bus.get_value("eps.lm_draw_a"), 0.0)
	assert_eq(Bus.get_value("eps.load_w"), base - 100.0)
	assert_true(items.P2_CABIN_FAN_FAIL.lit)
	assert_true(items.P2_GLYCOL_PUMP_FAIL.lit)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(rt.snapshot()))
	items.P5_CB_FAN.actuate(-1)
	items.P8_AUTO_C.actuate(1)
	assert_eq(rt.restore(saved), "")
	assert_false(items.P5_CB_FAN.closed)
	assert_eq(items.P8_AUTO_C.position_index, 1)
	assert_true(items.P2_CABIN_FAN_FAIL.lit)
	# Older saves contain no panel 5 or 8 commands.
	for item: Node3D in items.values():
		if item.get_meta("row").panel in ["MDC5", "MDC8"]:
			saved.controls.erase(item.channel)
	assert_eq(rt.restore(saved), "")
	assert_eq(items.P8_AUTO_C.position_index, 2)
	assert_true(items.P8_CB_PITCH_B.closed)
	assert_true(items.P5_CB_FAN.closed and items.P5_CB_GLYCOL.closed and items.P5_CB_LM_POWER.closed)
	assert_false(items.P2_CABIN_FAN_FAIL.lit)
	assert_false(items.P2_GLYCOL_PUMP_FAIL.lit)
