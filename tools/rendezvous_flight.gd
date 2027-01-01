## Optional GUT flight recorder. See docs/CABIN_FIDELITY.md. Uses the
## simulator's Apollo 11 test crew throughout, including the two hand
## controllers during the terminal approach. No state-vector placement.
extends SimTest

var directory := OS.get_environment("APOLLO_REVIEW_DIR")
var samples: Array[Dictionary] = []


func _record(label: String) -> void:
	var sample := {
		"name": label, "get_s": SimClock.get_seconds, "program": rt.lgc().program if rt.lgc() != null else null,
		"landed": Bus.get_value("lm.dyn.landed", false), "config": Bus.get_value("lm.dyn.config"),
		"agl_m": lm_agl() if rt.dynamics.lm != null else null, "dock": Bus.get_value("dock.state"),
		"aps_n": Bus.get_value("lm.aps.thrust_n", 0.0),
		"range_m": dock_rel_pos().length(), "closing_mps": -dock_rel_vel().x,
		"radar_lock": Bus.get_value("lm.rr.locked", false),
		"radar_range_m": Bus.get_value("lm.rr.range_m", 0.0),
		"radar_rate_mps": Bus.get_value("lm.rr.range_rate_mps", 0.0),
	}
	# After capture the bus still holds the last free-flight sample.
	if sample.dock == "docked":
		sample.range_m = null
		sample.closing_mps = null
	print("Recorded ", label, " GET ", sample.get_s, "  AGL ", sample.agl_m, "  ports ", sample.range_m,
		"  RR ", sample.radar_lock, "  APS ", sample.aps_n)
	samples.append(sample)
	assert_eq(rt.save_file(directory.path_join(label + ".json")), OK, label)
	var file := FileAccess.open(directory.path_join("flight.json"), FileAccess.WRITE)
	file.store_line(JSON.stringify({"samples": samples, "contact": dock_contact()}, "\t"))


func test_record_ascent_and_docking() -> void:
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("user://rendezvous")
	assert_eq(DirAccess.make_dir_recursive_absolute(directory), OK)
	SimClock.manual = true
	build("lunar_ascent")
	var lgc := rt.lgc()
	var tig := float(rt.sequencer.plan["liftoff_tig"])
	run(tig - 900.0 - SimClock.get_seconds)
	AgsCrew.initialize(self, true)
	keys("V37E12E", lgc)
	keys("PP", lgc)
	Bus.set_value("ctl.lm.mode", 2)
	run(tig - 12.0 - SimClock.get_seconds)
	assert_true(run_until(func() -> bool: return lgc.step_name == "v99", 20.0, 1.0, false))
	_record("ready")
	Bus.set_value("ctl.lm.stage", true)
	run(SimClock.FIXED_DT, false)
	Bus.set_value("ctl.lm.stage", false)
	Bus.set_value("ctl.lm.engine_arm", 1)
	keys("P", lgc)
	_record("staged")
	assert_true(run_until(func() -> bool: return not rt.dynamics.lm.landed, 20.0, 0.02, false))
	_record("ignition")
	run(1.7, false)
	_record("clear")
	run(2.8, false)
	_record("rising")
	run(7.0, false)
	_record("climb")
	assert_true(run_until(func() -> bool: return lgc.step_name == "post", 600.0, 1.0, false))
	keys("P", lgc)
	Bus.set_value("ctl.lm.engine_arm", 0)
	Bus.set_value("ctl.lm.mode", 0)
	run(5.0, false)
	_record("insertion")
	assert_true(run_until(func() -> bool: return rt.sequencer.pads.has("csi"), 600.0, 1.0))
	_record("uplink")
	lm_realign([12, 25])
	var fly := func(label: String) -> float:
		_record(label.to_lower())
		return fly_lm_pad(41, 0, Callable(), false, 900.0 if label.begins_with("TPM") else 600.0, true)
	lm_coelliptic(rt.sequencer.pads["csi"], fly)
	_record("braking")
	assert_true(lm_brake(1800.0))
	_record("station")
	face_x(true, func() -> Vector3: return Rendezvous.rel_pos(rt.dynamics.lm.traj, rt.dynamics.traj).normalized())
	face_x(false, func() -> Vector3: return Rendezvous.rel_pos(rt.dynamics.traj, rt.dynamics.lm.traj).normalized())
	_index_roll()
	csm_move_to(Vector3(10.0, 0.0, 0.0), 60.0)
	_record("aligned")
	_close()


## Rotate Columbia's target to the commander's side of the LM. The docking
## model accepts other roll angles too, but they take it out of the sight.
func _index_roll() -> void:
	for i in 1500:
		var axes := Basis(rt.dynamics.attitude.q).inverse() * Basis(rt.dynamics.lm.attitude.q)
		var angle := atan2(-axes.z.y, axes.z.z)
		if absf(angle) < 0.003:
			break
		Bus.set_value("ctl.rhc", Vector3(clampf(angle / (AgcCore.RATE_HOLD * 2.0), -1, 1), 0, 0))
		run(0.2, false)
	Bus.set_value("ctl.rhc", Vector3.ZERO)
	csm_null_rates()


## The same one-second THC corrections as SimTest.csm_approach, with
## checkpoints while the two ports are still separate.
func _close() -> void:
	Bus.set_value("dock.contact", {})
	var gates := ["final", "probe", "ring"]
	var distances := [4.1, 1.1, 0.22]
	for i in 300:
		if not dock_contact().is_empty():
			break
		var p := dock_rel_pos()
		if not gates.is_empty() and p.length() <= float(distances[0]):
			_record(gates.pop_front())
			distances.pop_front()
		trim_closing_speed(self)
		run(1.0, false)
	print("Contact ", dock_contact())
	assert_true(dock_contact().get("captured", false))
	assert_eq(Bus.get_value("dock.state"), "docked")
	_record("docked")


## Shared with the final approach camera so both fly the same corrections.
static func trim_closing_speed(crew: SimTest) -> void:
	var p := crew.dock_rel_pos()
	var want := Vector3(-0.1, -p.y / 5.0, -p.z / 5.0).clamp(-Vector3.ONE * 0.1, Vector3.ONE * 0.1)
	crew.csm_translate(crew.dock_rel_vel() - want)
