## Exercise the actual antenna, range tracker and shared crew display.
extends GutTest

const Feed := preload("res://src/cabin/lm_rendezvous_data.gd")
const Face := preload("res://src/cabin/lm_landing_face.gd")
const R := Bodies.R_MOON + 75000.0
var radar: RendezvousRadar


func before_each() -> void:
	SimClock.reset()
	Bus.reset()
	var inputs := {
		"lm.sys.powered": true, "lm.eps.bus_v": 29.0, "lm.dyn.config": "lm_ascent",
		"dock.state": "free", "lm.dyn.primary": "moon", "dyn.primary": "moon",
		"lm.dyn.r_m": [R, 0, 0], "lm.dyn.v_mps": [0, 1500, 0], "lm.dyn.att_q": Quaternion.IDENTITY,
		"dyn.r_m": [R + 250, 175, 19000], "dyn.v_mps": [0, 1500, -14.4],
		"ctl.lm.pgns": true, "lm.guid.program": 20, "ctl.lm.rr_mode": 1,
	}
	for key in inputs:
		Bus.set_value(key, inputs[key])
	radar = RendezvousRadar.new()
	add_child_autofree(radar)


func test_activation_preserves_descent_and_background_p20_selects_the_radar() -> void:
	assert_true(Feed.selected())
	Bus.set_value("lm.dyn.config", "lm")
	for prog in [20, 32, 33, 34, 35]:
		Bus.set_value("lm.guid.program", prog)
		assert_true(Feed.selected())
	Bus.set_value("lm.guid.program", 0)
	assert_false(Feed.selected())
	Bus.set_value("lm.guid.rr_track_enable", true)
	assert_true(Feed.selected())
	for prog in [63, 64, 65, 66, 68]:
		Bus.set_value("lm.guid.program", prog)
		assert_false(Feed.selected())
	Bus.set_value("lm.dyn.landed", true)
	Bus.set_value("lm.guid.program", 12)
	assert_false(Feed.selected())
	Bus.set_value("lm.dyn.config", "lm_ascent")
	assert_true(Feed.selected())


func test_real_acquisition_waits_for_valid_data_then_uses_measured_tapes() -> void:
	radar.tick(0.02)
	var data := Feed.read()
	assert_eq(data.status, "ACQUIRE")
	assert_eq(data.mode, "AUTO")
	assert_eq(data.cue, "NO TRACK")
	assert_true(data.locked and data.cdu)
	assert_gt(data.signal, 0.6)
	assert_lt(data.signal, 0.7)
	radar.tick(14.98)
	assert_false(Feed.read().data_good)
	radar.tick(0.02)
	data = Feed.read()
	assert_eq(data.status, "TRACK")
	assert_true(data.data_good and data.nautical)
	assert_eq(data.cue, "CLOSING")
	assert_eq(data.range_nmi, Units.m_to_nmi(radar.range_m))
	assert_eq(data.range_ft, Units.m_to_ft(radar.range_m))
	assert_eq(data.rate_fps, Units.mps_to_fps(radar.range_rate))
	assert_lt(data.rate_fps, 0.0)
	assert_eq(data.shaft_deg, rad_to_deg(radar.shaft_cdu))
	assert_eq(data.trunnion_deg, rad_to_deg(radar.trunnion_cdu))
	var saved := radar.snapshot()
	Bus.set_value("dyn.r_m", [R - 54, -35, 300])
	Bus.set_value("dyn.v_mps", [0, 1500, 2.4])
	radar.tick(0.02)
	var near := Feed.read()
	assert_true(near.data_good)
	assert_false(near.nautical)
	assert_almost_eq(near.range_ft, 1004.0, 5.0)
	assert_eq(near.cue, "OPENING")
	assert_gt(near.rate_fps, 0.0)
	radar.restore(saved)
	assert_eq(Feed.read(), data, "use the restored sample even if the CSM has moved")


func test_slew_and_lgc_command_have_pointing_without_valid_tapes() -> void:
	Bus.set_value("ctl.lm.rr_mode", 2)
	Bus.set_value("ctl.lm.rr_slew_shaft", 1)
	Bus.set_value("ctl.lm.rr_slew_trunnion", -1)
	Bus.set_value("ctl.lm.rr_slew_rate", 1)
	radar.tick(1.0)
	var data := Feed.read()
	assert_eq(data.mode, "SLEW")
	assert_eq(data.status, "NO TRACK")
	assert_eq(data.cue, "HI  7°/S")
	assert_true(data.cdu)
	assert_false(data.data_good)
	assert_almost_eq(data.shaft_deg, 7.0, 0.01)
	assert_almost_eq(data.trunnion_deg, -7.0, 0.01)
	Bus.set_value("ctl.lm.rr_slew_rate", 0)
	assert_eq(Feed.read().cue, "LO  1.33°/S")
	Bus.set_value("ctl.lm.rr_mode", 0)
	assert_eq(Feed.read().cue, "HOLD")
	Bus.set_value("lm.guid.rr_designating", true)
	assert_eq(Feed.read().cue, "DESIGNATE")
	Bus.set_value("lm.guid.rr_track_enable", true)
	assert_eq(Feed.read().cue, "SEARCH")


func test_loss_of_track_power_and_docking_remove_stale_measurements() -> void:
	radar.tick(0.02)
	radar.tick(15.0)
	assert_true(Feed.read().data_good)
	Bus.set_value("lm.guid.fail", true)
	assert_true(Feed.read().data_good, "radar works independently of guidance")
	assert_eq(Feed.read().program, -1)
	for key in ["lm.sys.powered", "lm.eps.bus_v", "dock.state", "dyn.primary"]:
		var value: Variant = Bus.get_value(key)
		Bus.set_value(key, {"lm.sys.powered": false, "lm.eps.bus_v": 0.0,
			"dock.state": "docked", "dyn.primary": "earth"}[key])
		var dark := Feed.read()
		assert_false(dark.radar_powered or dark.data_good or dark.locked or dark.cdu)
		assert_eq(dark.range_ft, 0.0)
		assert_eq(dark.rate_fps, 0.0)
		assert_eq(dark.signal, 0.0)
		Bus.set_value(key, value)
	Bus.set_value("dyn.r_m", [R + 9000, 0, 0]) # +X is outside Mode I coverage.
	radar.tick(0.02)
	assert_eq(Feed.read().status, "NO TRACK")
	assert_false(Feed.read().data_good)
	assert_eq(Feed.read().range_ft, 0.0)


func test_paired_cases_show_antenna_movement_and_revert_to_landing_mode() -> void:
	var cabin := LmCabin.new()
	add_child_autofree(cabin)
	radar.tick(0.02)
	cabin.landing.refresh()
	assert_true(cabin.landing.face.data.rendezvous)
	assert_eq(cabin.landing.face.span, 5)
	assert_eq(Face.angle_range(0.0, -7.0), 20)
	assert_eq(Face.angle_range(-70.0, 55.0), 75)
	for unit in ["LandingCDR", "LandingLMP"]:
		var up := cabin.get_node(unit + "/Forward") as MeshInstance3D
		var right := cabin.get_node(unit + "/Right") as MeshInstance3D
		assert_true(up.visible and right.visible)
		assert_gt(up.position.y, 0.012, "positive shaft points up")
		assert_gt(right.position.x, 0.042, "negative trunnion points right")
	assert_false(cabin.get_node("LPD/ApproachCue").visible)
	Bus.set_value("lm.eps.bus_v", 0.0)
	cabin.landing.refresh()
	assert_eq(cabin.landing.face.data.status, "OFF")
	assert_eq(cabin.landing._pointer_ink.emission.r, 0.0)
	for unit in ["LandingCDR", "LandingLMP"]:
		assert_false(cabin.get_node(unit + "/Forward").visible)
		assert_false(cabin.get_node(unit + "/Right").visible)
	Bus.set_value("lm.eps.bus_v", 28.0)
	Bus.set_value("lm.dyn.config", "lm")
	Bus.set_value("lm.guid.program", 64)
	Bus.set_value("lm.guid.lpd_deg", 24.0)
	Bus.set_value("lm.guid.lpd_time_s", 10.0)
	cabin.landing.refresh()
	assert_true(cabin.landing.face.data.lpd_valid)
	assert_true(cabin.get_node("LPD/ApproachCue").visible)
