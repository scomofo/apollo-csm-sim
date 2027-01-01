## Offline Apollo 11 landing exercise. Run with Godot 4.4.1 from a source checkout.
##   godot --headless tools/landing_review.tscn -- --out-dir=/tmp/landing
##   godot --disable-render-loop --fixed-fps 60 --rendering-method gl_compatibility \
##     tools/landing_review.tscn -- --out-dir=/tmp/landing --replay
## Headless records the flight and checkpoints. With a renderer, fly and
## render each milestone, or use --replay to inspect a previous run.
## --replay=low selects one checkpoint. At low altitude replay adds a
## separate breaker-open comparison, then resumes the intact flight.
extends Node

const LandingData := preload("res://src/cabin/lm_landing_data.gd")
const STAGES := ["search", "track", "approach", "p65", "p66", "low", "contact", "landed"]
var _out := "user://landing"
var _main: Node
var _rt: SimRuntime
var _crew := SimTest.new()
var _log: Array[Dictionary] = []


func _ready() -> void:
	var replay := false
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out-dir="):
			_out = arg.trim_prefix("--out-dir=")
		elif arg == "--replay":
			replay = true
		elif arg.begins_with("--replay="):
			replay = true
			only = arg.trim_prefix("--replay=")
			if only not in STAGES:
				push_error("Unknown landing checkpoint " + only)
				get_tree().quit(1)
				return
	_out = ProjectSettings.globalize_path(_out)
	if DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Could not create landing output directory " + _out)
		get_tree().quit(1)
		return
	SimClock.manual = true
	add_child(_crew)
	if DisplayServer.get_name() == "headless":
		_rt = SimRuntime.build(self, Mission.path_of("apollo_11"))
		if not replay:
			_rt.sequencer.start("lunar_descent")
	else:
		_main = load("res://scenes/main.tscn").instantiate()
		_main.start_phase = "lunar_descent"
		if replay:
			_main.resume_path = _out.path_join((only if only else STAGES[0]) + ".json")
		add_child(_main)
		_rt = _main.rt
		_main.set_view(2)
		_main.view.ground.threaded = false
		_main.tooltip.enabled = false
		_main.guide.set_capture_visible(false)
		_main.hud.visible = false
		_main.card.visible = false
	_crew.rt = _rt
	var ok := await _replay(only) if replay else await _fly()
	if not ok:
		push_error("Landing review stopped at GET " + Units.hms(SimClock.get_seconds))
	get_tree().quit(0 if ok else 1)


func _fly() -> bool:
	if not _crew.run_until(func() -> bool: return _rt.sequencer.pads.has("pdi"), 600.0, 1.0):
		return false
	var lgc := _rt.lgc()
	_crew.keys("V37E63EP", lgc)
	Bus.set_value("ctl.lm.mode", 2)
	_crew.keys("P", lgc)
	Bus.set_value("ctl.lm.engine_arm", 2)
	_crew.run(maxf(lgc.pdi_tig - 12.0 - SimClock.get_seconds, 0.0))
	if not _crew.run_until(func() -> bool: return lgc.step_name == "v99", 20.0, 1.0, false):
		return false
	_crew.keys("P", lgc)
	_crew.run(25.0, false)
	if lgc.program != 63 or Bus.get_value("lm.lr.alt_good") or not await _record("search"):
		return false
	var seen := {}
	var deadline := lgc.pdi_tig + 1000.0
	while lgc.program == 63 and SimClock.get_seconds < deadline:
		_crew.permit_lr_updates(lgc, seen)
		if lgc.lr_update and Bus.get_value("lm.lr.vel_good") and _log.size() == 1:
			if not await _record("track"):
				return false
		_crew.run(1.0, false)
	if lgc.program != 64 or _log.size() != 2:
		return false
	_crew.run(12.0, false)
	if lgc.program != 64 or not await _record("approach"):
		return false
	if not _crew.run_until(func() -> bool: return lgc.program == 65, 300.0, 0.2, false):
		return false
	if not await _record("p65"):
		return false
	Bus.set_value("ctl.lm.mode", 1)
	_crew.rod_click(-1)
	if lgc.program != 66 or not await _record("p66"):
		return false
	# The same rate-switch and hand controller pilot as test_landing.gd.
	while not _rt.dynamics.lm.landed and SimClock.get_seconds < deadline:
		_crew.fly_by_hand(lgc)
		if _log.size() == 5 and _crew.lm_agl() < 20.0:
			if not await _record("low"):
				return false
		if _log.size() == 6 and Bus.get_value("lm.contact_light") and not _rt.dynamics.lm.landed:
			if not await _record("contact"):
				return false
	Bus.set_value("ctl.lm.rhc", Vector3.ZERO)
	_crew.run(2.0, false)
	if _log.size() != 7 or not _rt.dynamics.lm.landed or lgc.program != 68 or not await _record("landed"):
		return false
	var td: Dictionary = _rt.dynamics.lm.touchdown
	print("Touchdown ", td)
	var file := FileAccess.open(_out.path_join("landing.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_line(JSON.stringify({"samples": _log, "touchdown": td}, "\t"))
	file.flush()
	return file.get_error() == OK and not td.hard and float(td.vertical_mps) < 1.0 and float(td.horizontal_mps) < 0.5


func _record(stage: String) -> bool:
	var lgc := _rt.lgc()
	var v: Vector3 = Bus.get_value("lm.lr.vel_body")
	var sample := {
		"stage": stage, "get_s": SimClock.get_seconds, "program": lgc.program,
		"agl_m": _crew.lm_agl(), "slant_m": Bus.get_value("lm.lr.range_m"),
		"alt_good": Bus.get_value("lm.lr.alt_good"), "vel_good": Bus.get_value("lm.lr.vel_good"),
		"velocity_body_mps": [v.x, v.y, v.z], "contact": Bus.get_value("lm.contact_light"),
		"landed": _rt.dynamics.lm.landed, "panel": LandingData.read(),
	}
	print("Landing review ", JSON.stringify(sample))
	_log.append(sample)
	if _rt.save_file(_out.path_join(stage + ".json")) != OK:
		return false
	return await _capture(stage)


func _replay(only: String) -> bool:
	for stage in STAGES:
		if only != "" and stage != only:
			continue
		var error := _rt.load_file(_out.path_join(stage + ".json"))
		if error != "":
			push_error(error)
			return false
		# Use the recorded radar sample and probe state without stepping
		# past contact or changing the LGC solution on the first frame.
		if not await _capture(stage):
			return false
		if stage == "low":
			# A separate comparison. Loading "contact" resumes the intact flight.
			Bus.set_value("ctl.lm.cb_ldg_rdr", false)
			_crew.run(SimClock.FIXED_DT, false)
			if not await _capture("off"):
				return false
	return true


func _capture(stage: String) -> bool:
	var panel := LandingData.read()
	print("Landing panel ", stage, " GET ", SimClock.get_seconds, " ", JSON.stringify(panel))
	if _main == null:
		return true
	Bus.set_value("present.checklist.highlight_enabled", false)
	var camera := _main.rig.get_node("Camera3D") as Camera3D
	var poses := [""]
	if stage in ["approach", "low", "contact"]:
		poses.append("-wide")
	if stage == "approach":
		poses.append("-lmp")
	for suffix: String in poses:
		var seat := "LMP" if suffix == "-lmp" else "CDR"
		_main.lm_cabin.set_seat(seat)
		camera.position = Vector3.ZERO
		if suffix == "-wide":
			camera.rotation = Vector3(-0.18, -0.61, 0.0)
		else:
			camera.look_at(_main.lm_cabin.get_node("Landing" + seat).global_position)
		_main.rig.set_zoom_factor(1.0 if suffix == "-wide" else 2.48)
		for frame in 3:
			await get_tree().process_frame
		RenderingServer.force_draw()
		# Resolve the instrument SubViewport before reading the main view.
		RenderingServer.force_draw()
		var img := get_viewport().get_texture().get_image()
		var path := _out.path_join("landing-" + stage + suffix + ".png")
		if img.save_png(path) != OK:
			return false
		print("saved ", path, "  draws=", get_viewport().get_render_info(
			Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	return true
