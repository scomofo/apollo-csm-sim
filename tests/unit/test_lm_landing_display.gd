## Instrument geometry, lights and live response in the two crew positions.
extends GutTest

const Face := preload("res://src/cabin/lm_landing_face.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func _approach() -> LmCabin:
	var cabin := LmCabin.create()
	add_child_autofree(cabin)
	var channels := {
		"lm.sys.powered": true, "lm.eps.bus_v": 30.0, "ctl.lm.lights.panel": 2,
		"dock.state": "free", "lm.dyn.primary": "moon", "lm.dyn.r_m": [1737500, 0, 0],
		"lm.dyn.att_q": Quaternion.IDENTITY, "ctl.lm.cb_ldg_rdr": true, "lm.lr.powered": true,
		"lm.lr.beam_body": Vector3.LEFT, "lm.lr.alt_good": true, "lm.lr.range_m": 60.0,
		"lm.lr.vel_good": true, "lm.lr.vel_body": Vector3(-1, -0.3048, 1.524),
		"ctl.lm.pgns": true, "lm.guid.program": 64, "lm.guid.lpd_deg": 36.5, "lm.guid.lpd_time_s": 43.0,
	}
	for key in channels:
		Bus.set_value(key, channels[key])
	cabin.landing.refresh()
	return cabin


func test_both_stations_share_one_face_and_move_both_needles() -> void:
	var cabin := _approach()
	assert_eq(cabin.get_node("LandingCDR/Scales").material_override, cabin.get_node("LandingLMP/Scales").material_override)
	for name in ["LandingCDR", "LandingLMP"]:
		var unit := cabin.get_node(name) as Node3D
		assert_eq(unit.find_children("*", "CollisionObject3D", true, false).size(), 0)
		var forward := unit.get_node("Forward") as MeshInstance3D
		var right := unit.get_node("Right") as MeshInstance3D
		assert_true(forward.visible and right.visible)
		assert_almost_eq(forward.position.y, 0.025, 0.00001)
		assert_almost_eq(right.position.x, 0.0394, 0.00001)
		assert_gt(right.position.z, forward.position.z)
	Bus.set_value("lm.lr.vel_good", false)
	cabin.landing.refresh()
	assert_true(cabin.landing.face.data.alt_good)
	for name in ["LandingCDR", "LandingLMP"]:
		assert_false(cabin.get_node(name + "/Forward").visible)
		assert_false(cabin.get_node(name + "/Right").visible)


func test_lpd_marker_tracks_depression_angle_and_clears_at_handoff() -> void:
	var cabin := _approach()
	var cue := cabin.get_node("LPD/ApproachCue") as Node3D
	for angle in [0.0, 36.5, 65.0, 65.1, -0.1]:
		Bus.set_value("lm.guid.lpd_deg", angle)
		cabin.landing.refresh()
		assert_eq(cue.visible, angle >= 0 and angle <= 65)
		if cue.visible:
			var ray := cue.position - LmCabin.EYE_CDR
			assert_almost_eq(rad_to_deg(atan2(-ray.x, ray.z)), angle, 0.01)
	Bus.set_value("lm.guid.lpd_deg", 42.0)
	Bus.set_value("lm.guid.program", 66)
	Bus.set_value("lm.guid.rod_mps", -0.9144)
	cabin.landing.refresh()
	assert_false(cue.visible)
	assert_almost_eq(cabin.landing.face.data.rod_fps, -3.0, 0.001)
	Bus.set_value("ctl.lm.cb_ldg_rdr", false)
	cabin.landing.refresh()
	assert_eq(cabin.landing.face.data.status, "LR OFF")
	assert_true(cabin.landing.face.data.rod_valid)


func test_probe_and_dimmer_are_independent_of_radar() -> void:
	var cabin := _approach()
	Bus.set_value("ctl.lm.cb_ldg_rdr", false)
	Bus.set_value("lm.contact_light", true)
	Bus.set_value("ctl.lm.lights.panel", 0)
	cabin.landing.refresh()
	assert_true(cabin.landing.face.data.contact)
	assert_false(cabin.landing.face.data.landed)
	assert_eq(cabin.landing._pointer_ink.emission.r, 0.0)
	Bus.set_value("ctl.lm.lights.panel", 3)
	Bus.set_value("lm.dyn.landed", true)
	cabin.landing.refresh()
	assert_gt(cabin.landing._pointer_ink.emission.r, 0.8)
	assert_eq(cabin.landing.face.data.status, "LANDED")
	Bus.set_value("lm.eps.bus_v", 0.0)
	cabin.landing.refresh()
	assert_false(cabin.landing.face.data.contact)
	assert_eq(cabin.landing.face.data.status, "OFF")
	assert_eq(cabin.landing._pointer_ink.emission.r, 0.0)


func test_scales_resolve_final_approach_in_both_directions() -> void:
	assert_eq(Face.major(25000, true), 1000.0)
	assert_eq(Face.major(1999, true), 100.0)
	assert_eq(Face.major(10, true), 10.0)
	for sign_v in [-1, 1]:
		assert_eq(Face.major(sign_v * 135, false), 100.0)
		assert_eq(Face.major(sign_v * 45, false), 10.0)
		assert_eq(Face.major(sign_v * 6, false), 1.0)
		assert_eq(Face.cross_range(1, sign_v * 10), 10)
		assert_eq(Face.cross_range(sign_v * 2800, 0), 6000)


func test_contact_restores_between_probe_and_footpad_touchdown() -> void:
	var sim := Dynamics.new()
	add_child_autofree(sim)
	sim.initialize("moon", 0, Vector3(1800000, 0, 0), Vector3(0, 1600, 0), "csm_lm")
	assert_true(sim.undock())
	Bus.set_value("lm.contact_light", true)
	var before := sim.snapshot()
	var lm := sim.lm.snapshot()
	Bus.set_value("lm.contact_light", false)
	sim.restore(before, lm)
	assert_true(Bus.get_value("lm.contact_light"))
	assert_false(sim.lm.landed)
	before.erase("probe_contact")
	sim.restore(before, lm)
	assert_false(Bus.get_value("lm.contact_light"))
