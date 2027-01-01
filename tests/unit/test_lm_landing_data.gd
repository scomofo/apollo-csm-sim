## Eagle's landing meters, at fixed sight geometries and on a real
## tracker acquisition. Speeds are relative to the turning surface.
extends GutTest

const Landing := preload("res://src/cabin/lm_landing_data.gd")


func before_each() -> void:
	Bus.reset()
	Bus.set_value("lm.sys.powered", true)
	Bus.set_value("lm.eps.bus_v", 30.0)
	Bus.set_value("dock.state", "free")
	Bus.set_value("lm.dyn.primary", "moon")
	Bus.set_value("lm.dyn.config", "lm")
	Bus.set_value("lm.dyn.r_m", [Bodies.R_MOON + 500, 0, 0])
	Bus.set_value("lm.dyn.att_q", Quaternion.IDENTITY)
	Bus.set_value("lm.lr.powered", true)
	Bus.set_value("lm.lr.alt_good", true)
	Bus.set_value("lm.lr.vel_good", true)
	Bus.set_value("lm.lr.range_m", Dynamics.lm_cm_height("lm") + 100.0 * Units.FT)
	Bus.set_value("lm.lr.beam_body", Vector3.LEFT)
	Bus.set_value("lm.lr.vel_body", Vector3(-3, 2, -1) * Units.FT)


func test_radar_uses_gear_height_and_surface_velocity_even_without_navigation_updates() -> void:
	Bus.set_value("lm.guid.lr_update", false)
	Bus.set_value("lm.dyn.alt_m", 13000.0)
	Bus.set_value("lm.dyn.alt_rate_mps", 500.0)
	var data := Landing.read()
	assert_eq(data.status, "TRACK")
	assert_almost_eq(data.alt_ft, 100.0, 1e-4)
	assert_almost_eq(data.rate_fps, -3.0, 1e-4)
	assert_almost_eq(data.right_fps, 2.0, 1e-4)
	assert_almost_eq(data.fwd_fps, -1.0, 1e-4)


func test_slant_range_and_doppler_rates_are_levelled_in_the_crew_heading() -> void:
	# Tilt the LM 30 degrees. Accelerating straight down should never
	# read as forward motion, regardless of the vehicle's tilt.
	var q := Quaternion(Vector3.UP, PI / 6.0)
	Bus.set_value("lm.dyn.att_q", q)
	Bus.set_value("lm.lr.range_m", (Dynamics.lm_cm_height("lm") + 250 * Units.FT) / cos(PI / 6))
	Bus.set_value("lm.lr.vel_body", q.inverse() * Vector3(-15, 0, 0) * Units.FT)
	var data := Landing.read()
	assert_almost_eq(data.alt_ft, 250.0, 1e-4)
	assert_almost_eq(data.rate_fps, -15.0, 1e-4)
	assert_almost_eq(data.fwd_fps, 0.0, 1e-4)
	assert_almost_eq(data.right_fps, 0.0, 1e-4)
	# With the windows up, the craft's -X is forward at the horizon.
	Bus.set_value("lm.dyn.att_q", Quaternion(Vector3.UP, PI / 2.0))
	Bus.set_value("lm.lr.beam_body", LandingRadar.beam_body(1))
	Bus.set_value("lm.lr.vel_body", Vector3(-8, -2, -4) * Units.FT)
	data = Landing.read()
	assert_almost_eq(data.fwd_fps, 8.0, 1e-4)
	assert_almost_eq(data.right_fps, -2.0, 1e-4)
	assert_almost_eq(data.rate_fps, -4.0, 1e-4)


func test_both_beams_must_be_acquired_independently_after_breaker_cycle() -> void:
	var radar := LandingRadar.new()
	add_child_autofree(radar)
	Bus.set_value("lm.guid.lr_antenna", 2)
	var ground := Terrain.radius_under(Bodies.moon_fixed(0).transposed() * Vector3.RIGHT)
	Bus.set_value("lm.dyn.r_m", [ground + 500, 0, 0])
	Bus.set_value("ctl.lm.cb_ldg_rdr", false)
	radar.tick(0.02)
	assert_eq(Landing.read().status, "LR OFF")
	Bus.set_value("ctl.lm.cb_ldg_rdr", true)
	for sample in [[0, "SEARCH"], [20, "VEL"], [22, "TRACK"]]:
		Bus.set_value("time.get_s", float(sample[0]))
		radar.tick(0.02)
		var data := Landing.read()
		assert_eq(data.status, sample[1])
		assert_eq(data.antenna, 2)
		assert_eq(data.alt_good, sample[0] >= 22)
		assert_eq(data.vel_good, sample[0] >= 20)
		assert_eq(data.low_scale, sample[0] >= 22)
	Bus.set_value("lm.lr.vel_good", false)
	assert_eq(Landing.read().status, "ALT")


func test_p64_and_p66_cues_are_independent_of_the_radar_and_require_pgns() -> void:
	Bus.set_value("lm.lr.powered", false)
	Bus.set_value("lm.guid.program", 64)
	Bus.set_value("lm.guid.lpd_deg", 31.5)
	Bus.set_value("lm.guid.lpd_time_s", 20.0)
	Bus.set_value("lm.guid.rod_mps", -4 * Units.FT)
	var data := Landing.read()
	assert_true(data.lpd_valid)
	assert_eq(data.lpd_deg, 31.5)
	assert_eq(data.lpd_time_s, 20.0)
	assert_false(data.rod_valid)
	assert_false(data.alt_good)
	Bus.set_value("lm.guid.lpd_time_s", 0.0)
	assert_false(Landing.read().lpd_valid)
	Bus.set_value("lm.guid.program", 66)
	data = Landing.read()
	assert_true(data.rod_valid)
	assert_almost_eq(data.rod_fps, -4.0, 1e-4)
	assert_false(data.vel_good)
	Bus.set_value("lm.guid.fail", true)
	assert_false(Landing.read().rod_valid)
	Bus.set_value("lm.guid.fail", false)
	Bus.set_value("ctl.lm.pgns", false)
	assert_false(Landing.read().rod_valid)
	assert_eq(Landing.read().program, 0)


func test_probe_contact_precedes_touchdown_and_does_not_freeze_valid_tracks() -> void:
	Bus.set_value("lm.contact_light", true)
	Bus.set_value("lm.lr.range_m", Dynamics.lm_cm_height("lm") + 1.0)
	var data := Landing.read()
	assert_true(data.contact)
	assert_false(data.landed)
	assert_eq(data.status, "TRACK")
	assert_almost_eq(data.alt_ft, Units.m_to_ft(1.0), 1e-4)
	Bus.set_value("lm.dyn.landed", true)
	data = Landing.read()
	assert_true(data.contact)
	assert_true(data.landed)
	assert_eq(data.status, "LANDED")
	assert_false(data.alt_good)
	assert_false(data.vel_good)


func test_unpowered_or_missing_descent_stage_cannot_show_residual_readings() -> void:
	Bus.set_value("lm.contact_light", true)
	Bus.set_value("lm.guid.program", 66)
	Bus.set_value("lm.guid.rod_mps", -2.0)
	Bus.set_value("lm.eps.bus_v", 0.0)
	assert_eq(Landing.read().status, "OFF")
	assert_false(Landing.read().contact)
	assert_false(Landing.read().rod_valid)
	Bus.set_value("lm.eps.bus_v", 30.0)
	Bus.set_value("lm.dyn.config", "lm_ascent")
	var data := Landing.read()
	assert_eq(data.status, "LR OFF")
	assert_false(data.alt_good)
	assert_false(data.vel_good)
	assert_false(data.contact)
	assert_false(data.rod_valid)
	assert_eq(data.rate_fps, 0.0)
	assert_eq(data.alt_ft, 0.0)


func test_heading_at_ninety_degrees_bank_and_no_track_without_a_local_vertical() -> void:
	# Crew right points directly up. The forward window is horizontal.
	var q := Quaternion(Vector3.BACK, -PI / 2)
	Bus.set_value("lm.dyn.att_q", q)
	Bus.set_value("lm.lr.vel_body", q.inverse() * Vector3(-1, 3, 5) * Units.FT)
	var data := Landing.read()
	assert_almost_eq(data.rate_fps, -1.0, 1e-4)
	assert_almost_eq(data.right_fps, 3.0, 1e-4)
	assert_almost_eq(data.fwd_fps, 5.0, 1e-4)
	Bus.set_value("lm.dyn.r_m", [0, 0, 0])
	data = Landing.read()
	assert_eq(data.status, "SEARCH")
	assert_false(data.alt_good)
	assert_false(data.vel_good)
	assert_eq(data.fwd_fps, 0.0)
