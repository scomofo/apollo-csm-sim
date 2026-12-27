## Offline Apollo 11 entry recording. Run manually with GUT (see README).
## This observer never steers the flight or changes the simulation step.
extends SimTest

const ENTRY_ALT_M := 121920.0  # 400,000 ft
const INTERVAL_S := 2.0
const PHASES := ["entry", "drogue", "mains", "splash"]

var _samples: Array = []
var _transitions: Array = []
var _start_s := 0.0
var _next_s := 0.0


func _observe(_dt: float) -> void:
	if not _transitions.is_empty() and _transitions.back() == "splash":
		return
	var alt := float(Bus.get_value("dyn.alt_m"))
	var now := SimClock.get_seconds
	if _samples.is_empty():
		if alt > ENTRY_ALT_M:
			return
		_start_s = now
	var phase := "entry"
	if bool(Bus.get_value("dyn.landed")):
		phase = "splash"
		alt = 0.0
	elif bool(Bus.get_value("els.mains")):
		phase = "mains"
	elif bool(Bus.get_value("els.drogue")):
		phase = "drogue"
	if _transitions.is_empty() or phase != _transitions.back():
		_transitions.append(phase)
	elif now + 1e-6 < _next_s:
		return
	var speed := float(Bus.get_value("dyn.speed_mps"))
	var load_g := float(Bus.get_value("dyn.g_load"))
	_samples.append([snappedf(now - _start_s, 0.01), snappedf(alt, 0.1),
		snappedf(speed, 0.1), snappedf(load_g, 0.01), phase])
	_next_s = now + INTERVAL_S


func test_record_apollo_11_entry() -> void:
	var source := OS.get_environment("APOLLO_ENTRY_SOURCE")
	var path := OS.get_environment("APOLLO_ENTRY_OUTPUT")
	assert_true(source.length() == 40 and source.is_valid_hex_number(), "Supply the simulator commit SHA")
	assert_true(path.is_absolute_path() and path.ends_with(".json"), "Supply an absolute JSON output path")
	if not is_passing():
		return
	build("entry", "apollo_11")
	SimClock.ticked.connect(_observe)
	fly_entry()
	SimClock.ticked.disconnect(_observe)
	assert_true(rt.dynamics.landed)
	assert_eq(rt.sequencer.phase, "splashdown")
	assert_eq(_transitions, PHASES)
	if not is_passing():
		return
	var version := Engine.get_version_info()
	var trace := {
		"schema": "apollo-entry-v1", "mission": "apollo_11", "source": source,
		"engine": "%d.%d.%d" % [version.major, version.minor, version.patch],
		"samples": _samples,
	}
	var output := FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(output, "Could not open " + path)
	if output == null:
		return
	output.store_line(JSON.stringify(trace))
	output.flush()
	assert_eq(output.get_error(), OK)
	output.close()
	gut.p("Recorded %d samples in %s" % [_samples.size(), path])
