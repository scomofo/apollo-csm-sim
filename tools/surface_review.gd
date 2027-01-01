## Run tools/landing_review.tscn headless first to create real flight saves.
## godot --disable-render-loop --fixed-fps 60 --rendering-method gl_compatibility \
##     tools/surface_review.tscn -- --saves=/tmp/landing --out-dir=/tmp/surface
## Optional --movie captures the final seconds at 25 fps (two physics ticks/frame).
extends Node

var _saves := "user://landing"
var _out := "user://surface"
var _movie := false
var _main: Node
var _crew := SimTest.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--saves="):
			_saves = arg.trim_prefix("--saves=")
		if arg.begins_with("--out-dir="):
			_out = arg.trim_prefix("--out-dir=")
		if arg == "--movie":
			_movie = true
	_out = ProjectSettings.globalize_path(_out)
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_out) != OK:
		push_error("Surface review needs a renderer and a writable output directory")
		get_tree().quit(1)
		return
	SimClock.manual = true
	add_child(_crew)
	_main = load("res://scenes/main.tscn").instantiate()
	_main.start_phase = "lunar_descent"
	_main.resume_path = _saves.path_join("contact.json")
	add_child(_main)
	_crew.rt = _main.rt
	_main.view.ground.threaded = false
	_main.tooltip.enabled = false
	_main.guide.set_capture_visible(false)
	_main.hud.visible = false
	_main.card.visible = false
	_main.lm_cabin.set_seat("CDR")
	var ok := await _review()
	if not ok:
		push_error("Surface review failed at GET " + str(SimClock.get_seconds))
	get_tree().quit(0 if ok else 1)


func _restore(stage: String) -> bool:
	var error: String = _main.rt.load_file(_saves.path_join(stage + ".json"))
	if error != "":
		push_error(error)
		return false
	Bus.set_value("present.checklist.highlight_enabled", false)
	return true


func _review() -> bool:
	_chase(-1.21, 0.20)
	if not _restore("contact"):
		return false
	if _movie:
		for i in 91:
			if not await _capture("frame-%03d" % i):
				return false
			_crew.run(2.0 * SimClock.FIXED_DT, false)
		return _crew.rt.dynamics.lm.landed
	if not await _capture("probe"):
		return false
	for i in 200:
		if _crew.rt.dynamics.lm.landed:
			break
		_crew.run(SimClock.FIXED_DT, false)
	if not _crew.rt.dynamics.lm.landed:
		return false
	print("Touchdown ", _crew.rt.dynamics.lm.touchdown)
	if not await _capture("touchdown"):
		return false
	_crew.run(0.10, false)
	if not await _capture("stroke"):
		return false
	_crew.run(0.16, false)
	if not await _capture("compressed"):
		return false
	_crew.run(1.0, false)
	if not await _capture("rest"):
		return false
	_chase(2.39, 0.59)
	if not await _capture("shadow"):
		return false
	for stage in ["p65", "low", "contact", "landed"]:
		if not _restore(stage):
			return false
		_chase(-0.65, 0.24)
		if not await _capture(stage + "-chase"):
			return false
		_main.set_view(2)
		var camera := _main.rig.get_node("Camera3D") as Camera3D
		camera.position = Vector3.ZERO
		_main.rig.set_zoom_factor(1.0)
		if stage in ["contact", "low"]:
			camera.rotation = Vector3(-0.18, -0.61, 0.0)
			if not await _capture(stage + "-wide"):
				return false
		camera.rotation = Vector3(-0.33, -0.05, 0.0)
		if not await _capture(stage + "-forward"):
			return false
	if not _main.rig.inspect_earth(1.7) or not await _capture("earth"):
		return false
	_main.rig.set_zoom_factor(9.0)
	return await _capture("earth-close")


func _chase(yaw: float, pitch: float) -> void:
	_main.set_view(1)
	_main.view.chase_yaw = yaw
	_main.view.chase_pitch = pitch


func _capture(label: String) -> bool:
	for frame in (2 if _movie else 3):
		await get_tree().process_frame
	RenderingServer.force_draw()
	if _main.view.view_mode == 2:
		RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	print(label, " GET ", SimClock.get_seconds, "  dust=", _main.view.surface.dust,
		"  shadow=", _main.view.surface.shadow, "  gear_m=", _main.view.gear_stroke,
		"  thrust_N=", Bus.get_value("lm.dps.thrust_n"))
	return img.save_png(_out.path_join(label + ".png")) == OK
