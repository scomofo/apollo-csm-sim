## Panel 3 in flight. Exercise the fitted moving parts through their
## control interfaces and read the actual shutters and meter movements.
extends SimTest


func _install() -> Dictionary:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	return cabin.items


func _check_talkbacks(items: Dictionary, connected: Array) -> void:
	for n in [1, 2, 3]:
		var indicator: Node3D = items["P3_TB_FC%d" % n]
		assert_true(indicator.get_node("ContactorBezel").visible, "striped backing fitted")
		assert_eq(indicator.get_node("Flag").visible, connected.has(n), "FC %d gray shutter" % n)


func test_apollo_12_contactor_flags_follow_the_trip_and_individual_switch_resets() -> void:
	build("launch", "apollo_12")
	var items := _install()
	run(35.0 - SimClock.get_seconds, false)
	_check_talkbacks(items, [1, 2, 3])
	run(3.0, false)
	assert_almost_eq(float(rt.failures.active.get("fc_bus_trip", -1.0)), 36.5, 0.1)
	_check_talkbacks(items, [])
	for n in [1, 2, 3]:
		assert_eq(items["P3_FC%d" % n].position_index, 1, "lever stays ON through the trip")
		assert_true(items["P3_CB_FC%d" % n].closed, "overload opens contactors")
	for id in ["P3_METER_A", "P3_METER_B"]:
		assert_between(items[id].value, 25.0, CautionWarning.UNDERVOLT_V)
	# Pulling and reseating the breaker cannot clear the latched overload.
	for direction in [1, -1]:
		items.P3_CB_FC1.actuate(direction)
		run(SimClock.FIXED_DT, false)
	_check_talkbacks(items, [])
	var reset := []
	for n in [1, 2, 3]:
		items["P3_FC%d" % n].actuate(-1)
		run(SimClock.FIXED_DT, false)
		_check_talkbacks(items, reset)
		items["P3_FC%d" % n].actuate(1)
		run(SimClock.FIXED_DT, false)
		reset.append(n)
		_check_talkbacks(items, reset)
		assert_gt(float(Bus.get_value("eps.fc%d_kw" % n)), 0.0)
		assert_eq(Bus.get_value("cw.fc_bus_disconnect"), n < 3)
	assert_gt(items.P3_METER_A.value, CautionWarning.UNDERVOLT_V)
	assert_gt(items.P3_METER_B.value, CautionWarning.UNDERVOLT_V)


func test_feed_breakers_transfer_the_load_and_restore_with_the_cabin_installed() -> void:
	build("parking_orbit")
	var items := _install()
	run(SimClock.FIXED_DT, false)
	var share := float(Bus.get_value("eps.fc1_kw"))
	assert_gt(share, 0.0)
	assert_eq(items.P3_SPS_MASS.value, Bus.get_value("sps.prop_kg"))
	assert_eq(items.P3_SPS_MASS.get_node("Mark5").text, "100")
	assert_eq(items.P3_SPS_CHAMBER.value, Bus.get_value("sps.chamber_pct"))
	assert_eq(items.P3_FC1_POWER.get_node("Mark1").text, "0.3")
	for n in [1, 2, 3]:
		var breaker: Node3D = items["P3_CB_FC%d" % n]
		breaker.actuate(1)
		run(SimClock.FIXED_DT, false)
		assert_false(breaker.closed)
		assert_eq(items["P3_FC%d_POWER" % n].value, 0.0)
		assert_gt(float(items["P3_FC%d_POWER" % (n % 3 + 1)].value), share)
		assert_eq(Bus.get_value("eps.fc%d_kw" % n), 0.0)
		assert_gt(float(Bus.get_value("eps.fc%d_kw" % (n % 3 + 1))), share)
		assert_false(items["P3_TB_FC%d" % n].shown)
		assert_false(Bus.get_value("eps.fc_bus_disconnect"), "opening the feed is not a trip")
		breaker.actuate(-1)
		run(SimClock.FIXED_DT, false)
		assert_true(items["P3_TB_FC%d" % n].shown)
	var full_load := float(Bus.get_value("eps.load_w"))
	items.P3_CB_MAIN_A.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_eq(items.P3_METER_A.value, 0.0)
	assert_eq(Bus.get_value("eps.load_w"), full_load - 40.0, "A sheds the cabin fan")
	assert_true(Bus.get_value("ecs.fan_fail"))
	assert_false(Bus.get_value("ecs.pump_fail"))
	assert_gt(items.P3_METER_B.value, CautionWarning.UNDERVOLT_V)
	assert_true(Bus.get_value("cw.mn_bus_a_undervolt"))
	assert_false(Bus.get_value("cw.mn_bus_b_undervolt"))
	assert_true(Bus.get_value("sys.powered"))
	items.P3_CB_MAIN_B.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_eq(items.P3_METER_B.value, 0.0)
	assert_false(Bus.get_value("sys.powered"))
	assert_false(items.P3_FC1_POWER.powered)
	assert_eq(Bus.get_value("eps.load_w"), 0.0)
	var isolated := rt.snapshot()
	items.P3_CB_MAIN_A.actuate(-1)
	run(SimClock.FIXED_DT, false)
	assert_gt(items.P3_METER_A.value, CautionWarning.UNDERVOLT_V)
	assert_eq(Bus.get_value("eps.load_w"), full_load - 60.0, "B sheds the glycol pump")
	assert_false(Bus.get_value("ecs.fan_fail"))
	assert_true(Bus.get_value("ecs.pump_fail"))
	assert_eq(items.P3_METER_B.value, 0.0)
	assert_true(Bus.get_value("sys.powered"))
	assert_eq(rt.restore(isolated), "")
	assert_false(items.P3_CB_MAIN_A.closed)
	assert_false(Bus.get_value("sys.powered"))
	# Earlier checkpoints have no channels for these breakers.
	for ch: String in isolated.controls.keys():
		if ch.begins_with("ctl.eps.cb_"):
			isolated.controls.erase(ch)
	assert_eq(rt.restore(isolated), "")
	assert_true(items.P3_CB_MAIN_A.closed and items.P3_CB_MAIN_B.closed)
	assert_true(Bus.get_value("sys.powered"))
	assert_gt(items.P3_METER_A.value, CautionWarning.UNDERVOLT_V)
	assert_gt(items.P3_METER_B.value, CautionWarning.UNDERVOLT_V)
	# An isolated cell never saw the transient on the other two feeds.
	items.P3_CB_FC3.actuate(1)
	run(SimClock.FIXED_DT, false)
	assert_true(rt.failures.fail("fc_bus_trip"))
	run(SimClock.FIXED_DT, false)
	assert_false(Bus.get_value("eps.fc3_tripped"))
	items.P3_CB_FC3.actuate(-1)
	run(SimClock.FIXED_DT, false)
	_check_talkbacks(items, [3])
