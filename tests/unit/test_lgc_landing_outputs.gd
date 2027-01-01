## The landing instruments read the LGC's own solution, independent of
## which noun is on the DSKY. Start at the nominal high-gate state.
extends GutTest

var lgc: Lgc


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	Bus.set_value("dock.state", "free")
	Bus.set_value("lm.sys.powered", true)
	Bus.set_value("lm.dyn.primary", "moon")
	var frame := Bodies.moon_fixed(0.0)
	var site := Vector3(Bodies.R_MOON, 0, 0)
	var r := frame * (site + Vector3(2100, 0, -7000))
	var v := frame * Vector3(-35, 0, 100) + Bodies.moon_omega(0.0).cross(r)
	Bus.set_value("lm.dyn.r_m", [r.x, r.y, r.z])
	Bus.set_value("lm.dyn.v_mps", [v.x, v.y, v.z])
	Bus.set_value("lm.dyn.att_q", frame.get_rotation_quaternion())
	lgc = Lgc.new()
	add_child_autofree(lgc)
	lgc.landing_site = site
	lgc._descent_phase(64)
	lgc.tick(0.02)


func _cues() -> Array:
	return [Bus.get_value("lm.guid.lpd_deg"), Bus.get_value("lm.guid.lpd_time_s"),
		Bus.get_value("lm.guid.rod_mps")]


func test_p64_provides_the_unpacked_n64_until_the_p66_rate_command() -> void:
	assert_eq(lgc.program, 64)
	assert_eq(_cues(), [lgc._lpd, lgc.lpd_time(), 0.0])
	assert_almost_eq(lgc._lpd, rad_to_deg(atan2(2100, 7000)), 0.01)
	assert_gt(lgc.lpd_time(), 99.0)
	assert_eq(lgc.noun_values(64)[0], 99000.0 + roundf(lgc._lpd))
	var rate := lgc._hdot
	Bus.set_value("ctl.lm.rod", -1)
	lgc.tick(0.02)
	assert_eq(lgc.program, 66)
	assert_almost_eq(lgc.rod_cmd, rate - 0.3048, 0.001)
	assert_eq(_cues(), [0.0, 0.0, lgc.rod_cmd])
	Bus.set_value("lm.dyn.landed", true)
	lgc.tick(0.02)
	assert_eq(lgc.program, 68)
	assert_eq(_cues(), [0.0, 0.0, 0.0])


func test_both_guidance_cues_restore_before_the_next_tick() -> void:
	var approach := lgc.snapshot()
	var expected := _cues()
	Bus.set_value("ctl.lm.rod", 1)
	lgc.tick(0.02)
	var manual := lgc.snapshot()
	var command := lgc.rod_cmd
	assert_true(lgc.change_program(0))
	assert_eq(_cues(), [0.0, 0.0, 0.0])
	lgc.restore(approach)
	assert_eq(_cues(), expected)
	lgc.restore(manual)
	assert_eq(_cues(), [0.0, 0.0, command])
	approach.descent.erase("lpd_deg")
	lgc._lpd = 0.0
	lgc.restore(approach)
	assert_eq(_cues(), expected, "legacy P64 recomputes the line of sight")


func test_guidance_power_loss_or_failure_removes_the_cues() -> void:
	Bus.set_value("ctl.lm.pgns", false)
	lgc.tick(0.02)
	assert_eq(_cues(), [0.0, 0.0, 0.0])
	Bus.set_value("ctl.lm.pgns", true)
	Bus.set_value("ctl.lm.rod", -1)
	lgc.tick(0.02)
	assert_lt(_cues()[2], 0.0)
	lgc.fail("computer")
	lgc.tick(0.02)
	assert_eq(_cues(), [0.0, 0.0, 0.0])
