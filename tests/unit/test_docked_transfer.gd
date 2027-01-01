## Isolated return configuration for the cabin instruments and separation
## interlocks. tools/transfer_flight.gd also flies a saved lunar approach.
extends SimTest

const Transfer := preload("res://src/systems/docked_transfer.gd")
var cabin: Node
var ops: Transfer


func _capture(cargo := true) -> void:
	build("")
	rt.dynamics.initialize("moon", SimClock.get_seconds, Vector3(Bodies.R_MOON + 110000, 0, 0),
		Vector3(0, 1630, 0), "csm_lm")
	rt.dynamics.lm_config = "lm_ascent"
	if cargo:
		rt.dynamics.descent_stage = {"get_s": -10.0}
	rt.dynamics.publish_state()
	cabin = rt.systems.cabin_systems
	ops = cabin.transfer
	rt.sequencer._on_docking_contact({"captured": true})


func _command(key: String, seconds: float) -> void:
	assert_true(cabin.transfer_command(key), key)
	cabin.tick(seconds)


func _open() -> void:
	_capture()
	cabin.tick(5.0)
	_command("equalize", 66.0)
	_command("cm", Transfer.HATCH_S)
	_command("lm", Transfer.HATCH_S)


func _reload() -> void:
	var saved: Dictionary = JSON.parse_string(JSON.stringify(cabin.snapshot()))
	cabin.restore({})
	cabin.restore(saved)


func test_capture_delays_pressure_until_all_twelve_latches() -> void:
	_capture()
	assert_true(ops.active)
	assert_false(cabin.transfer_command("equalize"))
	assert_false(rt.dynamics.undock())
	assert_false(rt.dynamics.jettison_lm())
	Bus.set_value("ctl.dock.vent", 1)
	cabin.tick(4.74)
	assert_between(int(Bus.get_value("dock.transfer.latches")), 1, 11)
	assert_eq(cabin.tunnel_psi, 0.0)
	var stroke := ops.stroke
	_reload()
	assert_almost_eq(ops.stroke, stroke, 1e-6)
	cabin.tick(0.16)
	assert_eq(Bus.get_value("dock.transfer.latches"), 12)
	assert_almost_eq(cabin.tunnel_psi, 0.0, 1e-5)
	assert_false(cabin.transfer_command("cm"))
	assert_false(cabin.transfer_command("lm"))
	cabin.tick(11.0)
	assert_almost_eq(cabin.tunnel_psi, 2.486, 0.001)
	assert_false(cabin.transfer_command("cm"))
	cabin.tick(55.0)
	assert_true(cabin.transfer_command("cm"))
	assert_eq(Bus.get_value("ctl.dock.vent"), 2)


func test_open_hatch_blocks_both_separation_routes_and_overboard_vent() -> void:
	_open()
	assert_false(cabin.transfer_command("cm"), "close LM first")
	assert_false(cabin.transfer_command("vent"))
	Bus.set_value("ctl.dock.vent", 3)
	cabin.tick(90.0)
	assert_eq(Bus.get_value("ctl.dock.vent"), 2)
	assert_eq(cabin.tunnel_psi, Transfer.CABIN_PSI)
	assert_eq(Bus.get_value("dock.differential_psi"), 0.0)
	assert_false(rt.dynamics.undock())
	Bus.set_value("ctl.seq.lm_jett", true)
	rt.sequencer._crew_commands()
	assert_eq(rt.dynamics.config, "csm_lm")
	assert_true(ops.active)
	assert_false(cabin.transfer_command("samples"))
	_command("cross", 3.5)
	assert_eq(ops.location(), "transit")
	assert_eq(ops.enabled, [])
	assert_false(cabin.transfer_command("lm"))
	assert_false(cabin.transfer_command("cross"))
	assert_false(cabin.transfer_command("jettison"))
	_reload()
	assert_eq(ops.location(), "transit")
	assert_almost_eq(ops.position, 0.5, 1e-6)
	cabin.tick(3.5)
	assert_eq(ops.location(), "lm")
	assert_false(cabin.transfer_command("lm"))
	assert_false(cabin.transfer_command("vent"))


func test_transfer_case_once_return_seal_vent_and_jettison() -> void:
	_open()
	_command("cross", Transfer.CROSS_S)
	_command("samples", 2.0)
	assert_false(cabin.transfer_command("cross"))
	_reload()
	assert_almost_eq(ops.samples, 0.4, 1e-6)
	cabin.tick(3.0)
	assert_eq(ops.samples, 1.0)
	assert_false(cabin.transfer_command("samples"))
	_command("cross", Transfer.CROSS_S)
	_command("lm", 0.8)
	_reload()
	assert_almost_eq(ops.lm_hatch, 0.5, 1e-6)
	assert_false(cabin.transfer_command("cm"))
	cabin.tick(0.8)
	_command("cm", Transfer.HATCH_S)
	assert_true(ops.sealed())
	assert_false(rt.dynamics.jettison_lm(), "tunnel still pressurised")
	_command("vent", 10.0)
	assert_false(cabin.transfer_command("jettison"))
	cabin.tick(56.0)
	SimClock.rate = 1000.0
	assert_false(cabin.transfer_command("jettison"), "interactive controls locked")
	SimClock.rate = 1.0
	assert_true(cabin.transfer_command("jettison"))
	var attitude := rt.dynamics.attitude.q
	rt.sequencer._crew_commands()
	cabin.tick(0.2)
	assert_eq(rt.dynamics.config, "csm")
	assert_eq(ops.jett_q, attitude)
	assert_false(Bus.get_value("ctl.seq.lm_jett"))
	_reload()
	assert_false(ops.active)
	assert_eq(ops.samples, 1.0)
	assert_eq(ops.jett_s, 0.2)
	assert_true(ops.jett_q.is_equal_approx(attitude))
	cabin.tick(Transfer.DEPARTURE_S)
	assert_eq(Bus.get_value("dock.transfer.jett_s"), -1.0)
	assert_eq(Bus.get_value("dock.transfer.samples"), 1.0)


func test_older_checkpoint_resumes_from_contact_without_inventing_samples() -> void:
	_capture(false)
	Bus.set_value("dock.capture_get", SimClock.get_seconds - 2.45)
	cabin.restore({"tunnel_psi": 0.0})
	assert_almost_eq(ops.stroke, 0.5, 1e-6)
	assert_false(ops.has_samples)
	cabin.tick(2.46)
	assert_true("jettison" in ops.enabled)
	_command("equalize", 70.0)
	_command("cm", Transfer.HATCH_S)
	_command("lm", Transfer.HATCH_S)
	_command("cross", Transfer.CROSS_S)
	assert_false(cabin.transfer_command("samples"))
	Bus.set_value("dock.state", "free")
	cabin.restore({})
	assert_eq(ops.location(), "cm")
	assert_false(ops.active)
	assert_eq(ops.samples, 0.0)
	assert_false(cabin.transfer_command("cross"))
