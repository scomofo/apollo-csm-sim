## Start with ring.json from rendezvous_flight.gd and record a real
## transfer through the next GO for jettison. No state-vector placement.
extends SimTest

var directory := OS.get_environment("APOLLO_TRANSFER_DIR")
var prior := OS.get_environment("APOLLO_REVIEW_DIR")
var samples: Array[Dictionary] = []


func _command(action: String) -> void:
	assert_true(rt.systems.cabin_systems.transfer_command(action), action)


func _record(id: String) -> void:
	var entry := {"name": id, "get_s": SimClock.get_seconds, "config": rt.dynamics.config}
	for key in ["stroke", "latches", "cm_hatch", "lm_hatch", "psi", "status", "location",
			"position", "samples", "jett_s", "secure"]:
		entry[key] = Bus.get_value("dock.transfer." + key)
	samples.append(entry)
	print(id, " GET ", entry.get_s, " ", entry.status, " ", entry.latches, " psi ", entry.psi)
	assert_eq(rt.save_file(directory.path_join(id + ".json")), OK)
	var file := FileAccess.open(directory.path_join("transfer.json"), FileAccess.WRITE)
	file.store_line(JSON.stringify(samples, "\t"))


func test_return_transfer_and_jettison() -> void:
	SimClock.manual = true
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("user://transfer")
	if prior.is_empty():
		prior = ProjectSettings.globalize_path("user://rendezvous")
	assert_eq(DirAccess.make_dir_recursive_absolute(directory), OK)
	build("")
	var error := rt.load_file(prior.path_join("ring.json"))
	assert_eq(error, "", "run tools/rendezvous_flight.gd first")
	if not error.is_empty():
		return
	assert_true(run_until(func() -> bool: return not dock_contact().is_empty(), 5.0, 0.02, false))
	assert_true(dock_contact().get("captured", false))
	_record("capture")
	run(2.32, false)
	_record("retract")
	run(2.42, false)
	_record("latching")
	run(0.26, false)
	assert_eq(Bus.get_value("dock.transfer.latches"), 12)
	_record("hard")
	_command("equalize")
	run(11.0, false)
	_record("fill")
	run(55.0, false)
	_record("balanced")
	_command("cm")
	run(0.8, false)
	_record("opening")
	run(1.0, false)
	_record("cm")
	_command("lm")
	run(1.8, false)
	_record("passage")
	_command("cross")
	run(3.50, false)
	_record("outbound")
	run(3.6, false)
	_record("aboard")
	_command("samples")
	run(2.50, false)
	_record("passing")
	run(2.60, false)
	_record("stowed")
	_command("cross")
	run(3.50, false)
	_record("inbound")
	run(3.6, false)
	_command("lm")
	run(1.8, false)
	_command("cm")
	run(1.8, false)
	_record("sealed")
	_command("vent")
	run(66.0, false)
	assert_true(Bus.get_value("dock.transfer.secure"))
	_record("vented")
	assert_true(run_until(func() -> bool: return rt.sequencer.timeline_done.has("go_jettison"), 8000.0, 15.0))
	SimClock.rate = 1.0
	assert_gt(rt.sequencer.timeline_done.get("go_jettison", -1.0), 0.0)
	_record("go")
	_command("jettison")
	run(0.10, false)
	assert_eq(rt.dynamics.config, "csm")
	assert_eq(Bus.get_value("dock.transfer.samples"), 1.0)
	_record("released")
	run(6.0, false)
	_record("clear")
	run(31.0, false)
	_record("away")
