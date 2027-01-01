## Renders the simulator and saves a PNG (the README images in docs/images/).
##   godot --path . tools/screenshot.tscn -- --phase=lunar_orbit --view=1 --out=res://docs/images/x.png
## --view: 0 window, 1 chase, 2 cabin. --yaw/--pitch (rad) turn the window
## view's look, the chase camera or, in the cabin, the desktop rig's head.
## --zoom=<factor> magnifies the desktop cabin camera for detail captures.
## --cabin-set=<dir> adds CM reference views to a --view=2 capture.
## The final CM views stage a limb crossing at the current radius and
## frozen attitude for lighting comparisons. No flight time elapses.
## --shot=<name> captures just one named pose from the matching vehicle
## to --out, for example --view=2 --shot=bay --out=user://bay.png.
## --eagle-set=<dir> adds LM views to a --phase=lunar_descent capture.
## --unbatched is a comparison run without panel or lettering batches.
## --guide=1 includes the cockpit walkthrough (normally hidden in captures).
## --guide-step=<index> stages a tour step and finds its control for a UI capture.
## --hud=0 leaves the HUD out. --menu=1 shows the wrist menu, and
## --pad=<kind> (mcc, loi, circ, tei) asks Mission Control for a PAD first.
## --undock=<s> undocks the LM and lets it drift for that many seconds.
## --vehicle=csm or lm: the vehicle seen from while the LM flies free (the
## player moves to the LM as it undocks, and its start phases start in it).
## --optics=<code> opens the optics on navigation star <code> (octal, as
## the DSKY shows it), or on the CMC's first P52 star with 0. --seat=<name>
## moves the cabin view to that seat (CDR, CMP, LEB, LMP). --p52=<hours> coasts
## that long in CMC MODE FREE, then starts P52 option 3 and shows the
## optics as the CMC drives them to its first star. --p23=<code> starts
## P23 on navigation star <code> (octal; 0 for the first 15° to 50° from
## the Earth's horizon), flies the auto maneuver and shows the optics with
## the star laid on the Earth's horizon. --coast=<s> flies on that many
## seconds before the shot (from the launch phase's pad, into the ascent).
extends Node

var _frames := 0
var _out := "user://screenshot.png"
var _main: Node
var _cabin_set := ""
var _next := 0
var _eagle := false
var _shot := ""
var _saved_optics := {}
var _saved_mode := 1

# Name, seat, yaw, pitch and magnification. All shots share one frozen sim.
const CABIN_VIEWS := [
	["fdai", "CDR", 0.075, 0.067, 4.25],
	["fdai-lean", "CDR", 0.25, 0.067, 4.25],
	["volts", "LMP", -0.343, -0.125, 5.25],
	["eyepieces", "LEB", 0.21, 0.255, 3.45],
	["port", "CDR", 1.66, 0.23, 1.16],
	["starboard", "LMP", -1.66, 0.23, 1.16],
	["port-detail", "CDR", 1.84, 0.46, 1.74],
	["starboard-detail", "LMP", -1.84, 0.46, 1.74],
	["commander", "CDR", 0.069, -0.055, 2.0],
	["sps-closed", "CDR", 0.167, -0.271, 3.11],
	["sps-open", "CDR", 0.167, -0.271, 3.11],
	["centre", "CMP", 0.0, -0.056, 1.84],
	["electrical", "LMP", -0.069, -0.055, 2.0],
	["isolated", "LMP", -0.069, -0.055, 2.0],
	["feeds", "LMP", 0.18, -0.12, 3.27],
	["resources", "CMP", 0.30, -0.17, 3.36],
	["quantity", "CMP", 0.30, -0.17, 3.36],
	["environment", "CMP", -0.31, -0.18, 3.21],
	["bay", "LEB", 0.0, -0.015, 1.02],
	["navigation", "LEB", 0.0, 0.0, 1.79],
	["overhead", "CMP", 0.0, 0.90, 1.50],
	["sidewall-left", "CDR", 1.20, 0.485, 1.25],
	["sidewall-right", "LMP", -1.20, 0.485, 1.25],
	["window", "CDR", 0.17, 1.02, 3.0],
	["coas", "CDR", 0.17, 1.02, 3.0],
	["hatch", "CMP", 0.0, 1.24, 1.75],
	["hatch-down", "CMP", 0.0, -1.47, 1.0],
	["footrests", "CMP", -2.84, -0.31, 1.0],
	["crew", "CMP", -2.67, -0.302, 1.0],
	["suit-hoses", "LMP", -1.74, -0.765, 1.0],
	["bay-wiring", "LEB", 1.01, 0.405, 2.02],
	["left", "CDR", 0.87, -0.12, 1.35],
	["rcs-select", "CDR", 0.77, -0.138, 2.62],
	["ordeal", "CDR", 0.84, 0.265, 4.3],
	["right", "LMP", -0.80, -0.12, 1.35],
	["compressors", "LMP", -0.765, -0.50, 3.85],
	["tunnel", "CMP", 0.18, -0.694, 3.45],
	["task", "CDR", 0.069, -0.055, 2.0],
	["dim", "CDR", -0.30, -0.12, 1.0],
	["lighting", "CMP", 0.0, 0.0, 4.85],
	# Solar limb / night poses include flood and integral settings.
	["limb", "CDR", -0.30, -0.12, 1.0, 1, 2],
	["night", "CDR", -0.30, -0.12, 1.0, 1, 2],
	["integral", "CDR", -0.30, -0.12, 1.0, 0, 2],
	["blackout", "CDR", -0.30, -0.12, 1.0, 0, 0],
	["night-centre", "CMP", 0.0, -0.056, 1.84, 1, 2],
	["night-low", "CMP", 0.0, -0.056, 1.84, 0, 1],
	["night-bright", "CMP", 0.0, -0.056, 1.84, 0, 3],
	["night-task", "CDR", 0.069, -0.055, 2.0, 1, 2],
	["night-crew", "CMP", -2.67, -0.302, 1.0, 1, 2],
	["night-coas", "CDR", 0.17, 1.02, 3.0, 1, 2],
	["night-volts", "LMP", -0.343, -0.125, 5.25, 1, 2],
	["night-bay", "LEB", 0.0, 0.0, 1.79, 1, 2],
]


const EAGLE_VIEWS := [
	["eagle-cdr", "CDR", -0.91, -0.64, 1.45],
	["eagle-lmp", "LMP", 0.91, -0.64, 1.45],
	["eagle-deda", "LMP", -1.02, -0.92, 2.7],
	["eagle-lgc", "CDR", -1.39, -1.04, 2.5],
	["eagle-aot", "CDR", -1.30, 0.64, 2.1],
	["eagle-window", "CDR", 0.0, -0.19, 1.0],
	["eagle-power", "LMP", 0.91, -0.64, 2.35],
	["eagle-dimmers", "CDR", -1.30, 0.64, 3.4],
	["eagle-docking", "CDR", -2.0, 1.15, 1.0],
	["eagle-shadow", "CDR", -0.75, -0.75, 1.0, 2, 2],
	["eagle-panel", "CDR", -0.75, -0.75, 1.0, 0, 2],
	["eagle-dark", "CDR", -0.75, -0.75, 1.0, 0, 0],
	["eagle-bright", "CDR", -0.75, -0.75, 1.0, 3, 3],
]


func _ready() -> void:
	var phase := "parking_orbit"
	var view_mode := 0
	var yaw := 0.0
	var pitch := 0.0
	var zoom := 1.0
	var walkthrough := false
	var guide_step := -1
	var hud := true
	var show_menu := false
	var pad := ""
	var undock := 0.0
	var vehicle := ""
	var optics := -1
	var seat := ""
	var p52_hours := 0.0
	var p23 := -1
	var coast := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--phase="):
			phase = a.trim_prefix("--phase=")
		elif a.begins_with("--view="):
			view_mode = int(a.trim_prefix("--view="))
		elif a.begins_with("--shot="):
			_shot = a.trim_prefix("--shot=")
		elif a.begins_with("--cabin-set="):
			_cabin_set = a.trim_prefix("--cabin-set=")
		elif a.begins_with("--eagle-set="):
			_cabin_set = a.trim_prefix("--eagle-set=")
			_eagle = true
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--yaw="):
			yaw = float(a.trim_prefix("--yaw="))
		elif a.begins_with("--pitch="):
			pitch = float(a.trim_prefix("--pitch="))
		elif a.begins_with("--zoom="):
			zoom = float(a.trim_prefix("--zoom="))
		elif a == "--guide=1":
			walkthrough = true
		elif a.begins_with("--guide-step="):
			guide_step = int(a.trim_prefix("--guide-step="))
		elif a == "--hud=0":
			hud = false
		elif a == "--menu=1":
			show_menu = true
		elif a.begins_with("--pad="):
			pad = a.trim_prefix("--pad=")
		elif a.begins_with("--undock="):
			undock = float(a.trim_prefix("--undock="))
		elif a.begins_with("--vehicle="):
			vehicle = a.trim_prefix("--vehicle=")
		elif a.begins_with("--optics="):
			optics = int(a.trim_prefix("--optics="))
		elif a.begins_with("--seat="):
			seat = a.trim_prefix("--seat=")
		elif a.begins_with("--p52="):
			p52_hours = float(a.trim_prefix("--p52="))
		elif a.begins_with("--p23="):
			p23 = int(a.trim_prefix("--p23="))
		elif a.begins_with("--coast="):
			coast = float(a.trim_prefix("--coast="))
	SimClock.manual = true
	_main = load("res://scenes/main.tscn").instantiate()
	_main.start_phase = phase
	add_child(_main)
	_main.set_view(view_mode)
	if not _shot.is_empty():
		if not _cabin_set.is_empty():
			push_error("Use --shot or a capture set, not both")
			get_tree().quit(1)
			return
		_eagle = _main.vehicles.vehicle == "lm"
	if not _cabin_set.is_empty() or not _shot.is_empty():
		if view_mode != 2 or (_main.vehicles.vehicle == "lm") != _eagle:
			push_error("The capture set requires the matching vehicle and --view=2")
			get_tree().quit(1)
			return
		_main.tooltip.enabled = false
	if _main.vehicles.vehicle == "lm":
		# Wait for terrain even in a single offline frame at a landed start.
		_main.view.ground.threaded = false
	_main.guide.set_capture_visible(walkthrough)
	if view_mode == 2:
		(_main.rig.get_node("Camera3D") as Camera3D).rotation = Vector3(pitch, yaw, 0.0)
		_main.rig.set_zoom_factor(zoom)
	elif view_mode == 1:
		_main.view.chase_yaw = yaw if yaw != 0.0 else 0.6
		_main.view.chase_pitch = pitch if pitch != 0.0 else 0.25
	else:
		_main.view.look_yaw = yaw
		_main.view.look_pitch = pitch
	_main.hud.toggle_help()
	_main.hud.visible = hud
	if show_menu:
		_main.menu.call("_set_shown", true)
	if pad != "":
		Bus.set_value("ctl.ground.pad_request", pad)
	if undock > 0.0:
		Bus.set_value("ctl.seq.undock", true)
		SimClock.advance(SimClock.FIXED_DT)
		Bus.set_value("ctl.seq.undock", false)
		SimClock.advance(undock)
	if coast > 0.0:
		SimClock.advance(coast)
	_main.vehicles.update()
	if vehicle != "" and _main.vehicles.vehicle != vehicle:
		_main.vehicles.toggle()
	if seat != "":
		_main.cabin_for(_main.vehicles.vehicle).set_seat(seat)
	var computer: AgcCore = _main.rt.lgc() if _main.vehicles.vehicle == "lm" else _main.rt.agc()
	for k in ["VERB", "1", "6", "NOUN", "6", "2", "ENTR"]:
		computer.dsky.press(k)
	SimClock.advance(1.0)
	if p52_hours > 0.0:
		Bus.set_value("ctl.cmc.mode", 0)
		SimClock.rate = 1000.0
		SimClock.advance(p52_hours * 3600.0)
		SimClock.rate = 1.0
		Bus.set_value("ctl.cmc.mode", 1)
		for k in ["VERB", "3", "7", "ENTR", "5", "2", "ENTR", "VERB", "2", "2", "ENTR", "3", "ENTR", "PRO", "PRO", "PRO"]:
			computer.dsky.press(k)
		SimClock.advance(8.0)
		_main.hud.toggle_optics(true)
	if p23 >= 0:
		_p23(computer as Agc, p23)
	if optics >= 0:
		_main.hud.toggle_optics(true)
		var agc: Agc = _main.rt.agc()
		if optics == 0 and agc._select_stars():
			optics = agc.align_stars[0]
		if Stars.has(optics):
			Bus.set_value("ctl.optics.mode", 0)
			var dir := Basis(Bus.get_value("dyn.att_q") as Quaternion).inverse() * Stars.direction(optics)
			(_main.rt.systems["optics"] as Optics).aim(dir)
	if not _shot.is_empty():
		for pose in (EAGLE_VIEWS if _eagle else CABIN_VIEWS):
			if pose[0] == _shot:
				_stage_cabin(pose)
				return
		push_error("Unknown capture pose " + _shot)
		get_tree().quit(1)
		return
	if walkthrough:
		_main.guide.tour()
		if guide_step >= 0:
			var checklist: Checklist = _main.guide.book.list()
			checklist.index = mini(guide_step, checklist.steps.size() - 1)
			_main.guide.find_control()
			_main.guide.refresh()


## P23 on star [param code] (0: the first 15 to 50 deg from the Earth's
## horizon) as the crew runs it: the codes, PRO, and in CMC MODE AUTO PRO
## for the maneuver; at V51 the star laid on the horizon in MANUAL.
func _p23(agc: Agc, code: int) -> void:
	var tr: Trajectory = _main.rt.dynamics.traj
	if code == 0:
		for c in Stars.codes():
			var m := NavFilter.star_horizon(tr, Stars.direction(c), "earth")
			if not m.is_empty() and rad_to_deg(float(m["q"])) > 15.0 and rad_to_deg(float(m["q"])) < 50.0:
				code = c
				break
	Bus.set_value("ctl.cmc.mode", 2)
	var seq := ["VERB", "3", "7", "ENTR", "2", "3", "ENTR", "VERB", "2", "1", "ENTR"]
	for d in "%d" % code:
		seq.append(d)
	seq.append_array(["ENTR", "PRO", "PRO"])
	for k in seq:
		agc.dsky.press(k)
	var t := 0.0
	while agc.step_name != "mark" and t < 900.0:
		SimClock.advance(1.0)
		t += 1.0
	SimClock.advance(10.0)
	Bus.set_value("ctl.optics.mode", 0)
	var sight := NavFilter.star_horizon(_main.rt.dynamics.traj, Stars.direction(code), "earth")
	var o: Optics = _main.rt.systems["optics"]
	o.trunnion_deg = rad_to_deg(float(sight["q"]))
	SimClock.advance(SimClock.FIXED_DT)
	_main.hud.toggle_optics(true)
	print("P23 on star %d (%s), %.3f deg from the horizon" % [code, Stars.name_of(code), o.trunnion_deg])


func _stage_cabin(shot: Array) -> void:
	var key: String = shot[0]
	if not _cabin_set.is_empty():
		_out = _cabin_set.path_join(key + ".png")
	_main.cabin_for(_main.vehicles.vehicle).set_seat(shot[1])
	var camera := _main.rig.get_node("Camera3D") as Camera3D
	camera.rotation = Vector3(shot[3], shot[2], 0.0)
	camera.position = Vector3.ZERO
	# Documentation offsets from the selected seat, in metres.
	if key == "fdai-lean":
		camera.position = Vector3.RIGHT * 0.10
	elif key in ["crew", "night-crew"]:
		camera.position = Vector3(-0.425, 0.048, -0.47)
	elif key == "hatch-down":
		camera.position = Vector3(0, 0.88, -0.14)
	elif key == "footrests":
		camera.position = Vector3(-0.18, -0.91, -0.48)
	_main.rig.set_zoom_factor(shot[4])
	if _eagle:
		_main.card.visible = false
		var lm: LmCabin = _main.lm_cabin
		if key == "eagle-power":
			camera.look_at(lm.panel_node("P2").to_global(Vector3(-0.025, 0.075, 0.0)))
		if key == "eagle-dimmers":
			camera.look_at(lm.panel_node("AOT").to_global(Vector3(0, -0.105, 0)))
		if key in ["eagle-aot", "eagle-dimmers"] and not RenderingServer.is_render_loop_enabled():
			lm.items.AOT_EYEPIECE.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if shot.size() > 5:
			# Comparison only. Keep the LM attitude and distance and move
			# its observer to the anti-solar side of the Moon in orbit.
			if not Bus.get_value("lm.dyn.landed", false):
				var r: Array = Bus.get_value("lm.dyn.r_m")
				var sun := Bodies.sun_direction(float(Bus.get_value("time.get_s", 0.0)))
				var night := -sun * Vector3(r[0], r[1], r[2]).length()
				Bus.set_value("lm.dyn.r_m", [night.x, night.y, night.z])
			lm.items.AOT_FLOOD.set_position_index(shot[5])
			lm.items.AOT_PANEL.set_position_index(shot[6])
		return
	# Mirfak (10) sits just above the lunar limb at the lunar_orbit start.
	# Show the two fields at the same aim, then restore the frozen setup.
	var optics: Optics = _main.rt.systems["optics"]
	if key == "eyepieces":
		_saved_mode = int(Bus.get_value("ctl.optics.mode", 1))
		_saved_optics = optics.snapshot()
		Bus.set_value("ctl.optics.mode", 0)
		optics.aim(Basis(Bus.get_value("dyn.att_q") as Quaternion).inverse() * Stars.direction(10))
	elif not _saved_optics.is_empty():
		Bus.set_value("ctl.optics.mode", _saved_mode)
		optics.restore(_saved_optics)
		_saved_optics = {}
	# Offline single-frame rendering can capture the blank face before
	# UPDATE_WHEN_VISIBLE notices the 3D surface. Prime the live view.
	if (shot[1] == "LEB" or key in ["hatch-down", "footrests"]) and not RenderingServer.is_render_loop_enabled():
		_main.cabin.items.LEB_OPTICS.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for id in ["P1_DV_THRUST_A", "P1_DV_THRUST_B"]:
		_main.cabin.items[id].guard_open = key == "sps-open"
	_main.cabin.items.P15_COAS.position_index = int(key in ["coas", "night-coas"])
	_main.card.visible = key not in [
		"bay", "bay-wiring", "navigation", "eyepieces", "crew", "footrests", "hatch-down",
		"suit-hoses", "overhead", "sidewall-left", "sidewall-right", "window", "coas",
		"hatch", "left", "rcs-select", "ordeal", "tunnel", "right", "compressors",
		"port", "starboard", "port-detail", "starboard-detail",
		"night-crew", "night-coas", "night-bay",
	]
	# Compare the same panel in two live states, without advancing GET.
	if key in ["isolated", "feeds"]:
		_main.cabin.items.P3_CB_FC1.actuate(1 if key == "isolated" else -1)
		_main.rt.systems.eps.tick(0.0)
	if key in ["quantity", "environment"]:
		_main.cabin.items.P2_RCS_QTY.actuate(1 if key == "quantity" else -1)
	if key == "lighting":
		camera.look_at(_main.cabin.panel_node("MDC2").to_global(Vector3(0.206, -0.235, 0.0)))
		_main.cabin.items.P2_FLOOD.set_position_index(3)
	if key in ["task", "dim"]:
		_main.cabin.items.P2_FLOOD.set_position_index(1)
		_main.cabin.items.P15_UTILITY.position_index = int(key == "task")
	if shot.size() == 7:
		_stage_shadow(key, shot[5], shot[6])


## Reposition only the observer for these final documentation views.
## Tangency of the Sun's centre with the limb exposes about half its
## disc. A further two degrees takes the camera well into the umbra.
func _stage_shadow(key: String, flood: int, integral: int) -> void:
	var r: Array = Bus.get_value("dyn.r_m")
	var distance := Vector3(r[0], r[1], r[2]).length()
	var radius := Bodies.R_MOON if Bus.get_value("dyn.primary") == "moon" else Bodies.R_EARTH
	var angle := asin(minf(1.0, radius / distance))
	if key != "limb":
		angle = maxf(0.0, angle - deg_to_rad(2.0))
	var sun := Bodies.sun_direction(float(Bus.get_value("time.get_s", 0.0)))
	var offset := -sun.rotated(sun.cross(Vector3.UP).normalized(), angle) * distance
	Bus.set_value("dyn.r_m", [offset.x, offset.y, offset.z])
	_main.cabin.items.P2_FLOOD.set_position_index(flood)
	_main.cabin.items.P2_INTEGRAL.set_position_index(integral)
	_main.cabin.items.P15_UTILITY.position_index = int(key == "night-task")


func _process(_d: float) -> void:
	_frames += 1
	var warmup := 5 if _next == 0 else 2
	if _frames < (30 if _cabin_set.is_empty() else warmup):
		return
	# An occluded desktop window may skip drawing. Capture a rendered frame.
	RenderingServer.force_draw()
	if not RenderingServer.is_render_loop_enabled() and (_next == 0 or _main.cabin.seat == "LEB" or
			_out.ends_with("eagle-aot.png") or _out.ends_with("eagle-dimmers.png")):
		# Allow dependent optics viewports to resolve on an offline run.
		RenderingServer.force_draw()
	var img := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(_out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if img.save_png(path) != OK:
		push_error("Failed to save " + path)
		get_tree().quit(1)
		return
	var viewport := get_viewport()
	print("saved ", path, "  draws=", viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
		Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), "  triangles=", viewport.get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	var views := EAGLE_VIEWS if _eagle else CABIN_VIEWS
	if _cabin_set.is_empty() or _next == views.size():
		get_tree().quit()
		return
	_stage_cabin(views[_next])
	_next += 1
	_frames = 0
