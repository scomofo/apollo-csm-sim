## Replay real checkpoints made with rendezvous_flight.gd. Run with a
## renderer, --disable-render-loop --fixed-fps 60 and the user arguments
## --saves=/tmp/rendezvous --out-dir=/tmp/views [--only=clear,aligned].
## --movie steps 0.04 s per draw starting from the first impulse.
## --movie=approach takes five frames per second of coast between trims.
extends Node

const ASCENT := ["ready", "staged", "ignition", "clear", "rising", "climb"]
const ORBIT := ["insertion", "uplink", "csi", "cdh", "tpi", "tpm1", "tpm2", "braking", "station", "aligned", "final", "probe", "ring", "docked"]
var _saves := "user://rendezvous"
var _out := "user://replay"
var _main: Node
var _crew := SimTest.new()
var _movie := false
var _approach := false
var _camera: Camera3D


func _default_stages() -> Array:
	return ASCENT + ORBIT


func _movie_start() -> String:
	return "final" if _approach else "ignition"


func _ready() -> void:
	var stages := _default_stages()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--saves="):
			_saves = arg.trim_prefix("--saves=")
		if arg.begins_with("--out-dir="):
			_out = arg.trim_prefix("--out-dir=")
		if arg.begins_with("--only="):
			stages = Array(arg.trim_prefix("--only=").split(","))
		if arg == "--movie":
			_movie = true
		if arg == "--movie=approach":
			_movie = true
			_approach = true
	if _movie:
		stages = [_movie_start()]
	_out = ProjectSettings.globalize_path(_out)
	if DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(_out) != OK or stages.is_empty():
		push_error("Rendezvous review needs a renderer, checkpoints and writable output")
		get_tree().quit(1)
		return
	for label in stages:
		if not FileAccess.file_exists(_saves.path_join(label + ".json")):
			push_error("Missing save " + label)
			get_tree().quit(1)
			return
	SimClock.manual = true
	add_child(_crew)
	_main = load("res://scenes/main.tscn").instantiate()
	_main.start_phase = "lunar_ascent"
	_main.resume_path = _saves.path_join(stages[0] + ".json")
	add_child(_main)
	_crew.rt = _main.rt
	_main.view.ground.threaded = false
	_main.tooltip.enabled = false
	_main.guide.set_capture_visible(false)
	_main.hud.visible = false
	_main.card.visible = false
	_camera = _main.rig.get_node("Camera3D")
	for label: String in stages:
		var error: String = _main.rt.load_file(_saves.path_join(label + ".json"))
		if error != "" or not await _pose(label):
			push_error("Review failed at " + label + " " + error)
			get_tree().quit(1)
			return
	get_tree().quit()


func _pose(label: String) -> bool:
	_main.rig.recenter()
	_main.vehicles.update()
	Bus.set_value("present.checklist.highlight_enabled", false)
	_main.set_view(1)
	_main.view.chase_yaw = -1.26 if label in ASCENT else -0.88
	_main.view.chase_pitch = 0.21 if label in ASCENT else 0.05
	if label in ["rising", "climb"]:
		_main.view.chase_pitch = 1.19
	if _approach:
		_main.set_view(2)
		_main.lm_cabin.set_seat("CDR")
		await get_tree().process_frame
		if not _main.rig.inspect_docking(1.85):
			return false
		return await _film_approach()
	if _movie:
		for i in 126:
			if not await _draw("frame-%03d" % i):
				return false
			_crew.run(2.0 * SimClock.FIXED_DT, false)
		return not _main.rt.dynamics.lm.landed
	if not await _draw(label + "-chase"):
		return false
	if label == "docked" or label in ["staged", "ignition"]:
		return true
	_main.set_view(2)
	_main.lm_cabin.set_seat("CDR")
	await get_tree().process_frame
	if label in ASCENT:
		_camera.rotation = Vector3(-0.28, -0.50, 0)
		return await _draw(label + "-cabin")
	_camera.look_at(_main.lm_cabin.get_node("LandingCDR").global_position)
	_main.rig.set_zoom_factor(2.48)
	if not await _draw(label + "-radar"):
		return false
	if label in ["aligned", "final", "probe", "ring"]:
		if not _main.rig.inspect_docking(1.85):
			return false
		if not await _draw(label + "-overhead"):
			return false
		_main.rig.set_zoom_factor(5.0)
		return await _draw(label + "-target")
	if label in ["braking", "station"]:
		_main.rig.recenter()
		_camera.rotation = Vector3(-0.16, -0.07, 0)
		if not await _draw(label + "-forward"):
			return false
		if _main.rig.inspect_columbia(5.0):
			return await _draw(label + "-acquire")
	return true


func _film_approach() -> bool:
	var frame := 0
	for i in 60:
		if not _crew.dock_contact().is_empty():
			break
		preload("res://tools/rendezvous_flight.gd").trim_closing_speed(_crew)
		for j in 5:
			if not _crew.dock_contact().is_empty():
				break
			if not await _draw("frame-%03d" % frame):
				return false
			frame += 1
			_crew.run(0.2, false)
	print("Contact ", _crew.dock_contact())
	return _crew.dock_contact().get("captured", false) and Bus.get_value("dock.state") == "docked"


func _draw(label: String) -> bool:
	for i in (2 if _movie else 3):
		await get_tree().process_frame
	RenderingServer.force_draw()
	if _main.view.view_mode == 2:
		RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	_log_frame(label)
	return img.save_png(_out.path_join(label + ".png")) == OK


func _log_frame(label: String) -> void:
	var view: Node = _main.view
	print(label, " GET ", SimClock.get_seconds, "  dock ", Bus.get_value("dock.state"),
		"  stage=", view.departure.visible, "  origin=", view.departure.position,
		"  dust=", view.surface.dust, "  range=", Bus.get_value("dock.range_m", 0.0),
		"  lock=", Bus.get_value("lm.rr.locked", false))
