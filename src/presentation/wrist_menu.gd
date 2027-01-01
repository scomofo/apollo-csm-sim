## Wrist menu (docs/ROADMAP.md, slice 2d): the pushbuttons for what the 2D
## HUD offers beyond the cabin's panels: Mission Control's PAD requests,
## the time rate and pause, recentre, eye height and seat, the checklist,
## and the comfort aids. In a headset it rides on the left hand and shows
## when the palm faces the head, or on the left controller's menu button;
## on the desktop it rides on the camera and M shows it. A status line
## gives GET, the time rate, the worst recent frame time and the seat.
## Adapted from gemini-capsule's src/presentation/wrist_menu.gd at 40e449c
## (README.md lists the port): its new-flight button is the FLIGHT page
## below; WALKTHRU, FIND CTRL and CABIN TOUR use Apollo's shared checklists.
## SEAT is new, the main scene
## keeps the settings it changes (slice 8b), and the PAD buttons
## write ctl.ground.pad_request, the channel the HUD's Mission Control
## buttons write. They ask for the PADs of the vehicle flown (set_vehicle):
## Columbia's MCC, LOI-1, LOI-2 and TEI, or Eagle's DOI, PDI, ASCENT and
## CSI. The buttons are presentation controls, so they work while time
## acceleration locks the panels.
##
## FLIGHT turns it to its flight page (docs/ROADMAP.md, slice 8a): every
## mission under data/missions/ and its start phases, stepped through with
## < MISSION, MISSION >, < PHASE and PHASE > (FlightChoice), a line from
## the mission's data on each, START for that flight (flight_requested,
## which the main scene starts in place of this one), SAVES and BACK.
## show_flights() opens it there, as the main scene does at launch and on
## F1. SAVES turns to the saved flights (slice 8b, SavedFlights), stepped
## through with < SAVED and SAVED >: SAVE keeps the flight flown now
## (save_requested), RESUME starts the one chosen in its place
## (resume_requested) unless it can't be restored, and DELETE, pressed
## twice with nothing between, deletes it. SOUND - and SOUND + set the
## sound's level. A setting's button (the eye height, the comfort aids,
## the highlight, the sound) says so (setting_changed), for the main scene
## to keep the settings. FAILURES on the flight page turns to the
## instructor's page (slice 9a): the failure catalog, stepped through with
## < FAILURE and FAILURE >, each failure's light and whether it has failed
## or is armed, and FAIL, which fails it now (Failures.fail()).
##
## When Eagle docks after ascent, M or the left hand opens TRANSFER.
## The runtime owns the pressure, hatch and crew interlocks. BACK keeps
## all normal wrist controls available. Confirm jettison within five seconds.
##
## Reads:  perf.frame_ms_max, dock.transfer.*
## Writes: ctl.ground.pad_request, present.menu.visible,
##         present.checklist.highlight_enabled, player.eye_height_offset_m,
##         player.sound_db
class_name WristMenu
extends Node3D

## START on the flight page: the flight chosen.
signal flight_requested(mission_id: String, phase: String)
## SAVE on the saves page.
signal save_requested
## RESUME on the saves page: the save chosen, one that can be restored.
signal resume_requested(path: String)
## A setting's button changed a setting.
signal setting_changed
## Read-only checklist guidance actions for the main scene.
signal guide_requested(action: String)
## A permitted tunnel operation. The runtime validates the request again.
signal transfer_requested(action: String)

const PUSHBUTTON := preload("res://scenes/controls/pushbutton.tscn")
const HEIGHT_STEP := 0.01
const HEIGHT_LIMIT := 0.15
## Button id -> label, in layout order.
const BUTTONS := [
	["mcc", "MCC"], ["loi", "LOI-1"], ["circ", "LOI-2"], ["tei", "TEI"],
	["slower", "RATE -"], ["faster", "RATE +"], ["pause", "PAUSE"], ["recenter", "RECENTRE"],
	["eye_up", "EYE +1cm"], ["eye_down", "EYE -1cm"], ["seat", "SEAT"], ["hide", "HIDE"],
	["checklist", "CHECKLIST"], ["next", "NEXT STEP"], ["highlight", "HILITE"], ["vignette", "VIGNETTE"],
	["horizon", "HORIZON"], ["authentic", "AUTHENTIC"], ["sound_down", "SOUND -"], ["sound_up", "SOUND +"],
	["flight", "FLIGHT"], ["walkthrough", "WALKTHRU"], ["find_control", "FIND CTRL"], ["tour", "CABIN TOUR"],
]
## The flight page's buttons, in layout order, under the choice's lines.
const FLIGHT_BUTTONS := [
	["mission_prev", "< MISSION"], ["mission_next", "MISSION >"], ["phase_prev", "< PHASE"], ["phase_next", "PHASE >"],
	["start", "START"], ["saves", "SAVES"], ["instructor", "FAILURES"], ["back", "BACK"],
]
## The saves page's buttons, in layout order, under the save's lines.
const SAVES_BUTTONS := [
	["saved_prev", "< SAVED"], ["saved_next", "SAVED >"], ["resume", "RESUME"], ["delete", "DELETE"],
	["save", "SAVE"], ["saves_back", "BACK"],
]
## The instructor's page's buttons, under the failure's lines.
const FAILURES_BUTTONS := [
	["failure_prev", "< FAILURE"], ["failure_next", "FAILURE >"], ["fail", "FAIL"], ["failures_back", "BACK"],
]
const TRANSFER_BUTTONS := [
	["equalize", "EQUALIZE"], ["cm", "OPEN CM"], ["lm", "OPEN LM"], ["cross", "TO LM"],
	["samples", "SAMPLES"], ["inspect", "INSPECT"], ["vent", "VENT"], ["jettison", "JETTISON"],
	["transfer_slower", "RATE -"], ["transfer_faster", "RATE +"], ["transfer_pause", "PAUSE"], ["transfer_back", "BACK"],
]
const CONFIRM_MS := 5000
## The pages under the main one: their buttons.
const PAGES := {"flight": FLIGHT_BUTTONS, "saves": SAVES_BUTTONS, "failures": FAILURES_BUTTONS}
## The buttons that change a setting.
const SETTING_BUTTONS := ["eye_up", "eye_down", "highlight", "vignette", "horizon", "authentic",
	"sound_down", "sound_up"]
## The sound's level: its step, and the quietest, dB from as designed.
const SOUND_STEP_DB := 3.0
const SOUND_MIN_DB := -30.0
## The PAD request each Mission Control button makes (MissionSequencer.request_pad),
## in Columbia: the first four buttons' ids.
const PAD_REQUESTS := ["mcc", "loi", "circ", "tei"]
## The four PAD buttons' [request, label] for each vehicle, as the HUD's
## Mission Control buttons.
const PADS := {
	"csm": [["mcc", "MCC"], ["loi", "LOI-1"], ["circ", "LOI-2"], ["tei", "TEI"]],
	"lm": [["doi", "DOI"], ["pdi", "PDI"], ["ascent", "ASCENT"], ["csi", "CSI"]],
}
const COLS := 4
const PITCH := Vector2(0.042, 0.034)
## The flight and saves pages' lines take the rows above their buttons.
const FLIGHT_TEXT_WIDTH_PX := 780
## Controller action that shows or hides the menu.
const TOGGLE_ACTION := "menu_button"
## Where the desktop menu rides, from the camera (m): low on the right,
## near enough to read its legends without zooming.
const DESKTOP_POSITION := Vector3(0.15, -0.10, -0.28)

## Hand-local axis out of the palm; the menu shows when it faces the head.
## XR controller poses put +X roughly through the left palm.
@export var palm_axis: Vector3 = Vector3.RIGHT
@export var show_dot: float = 0.55
@export var hide_dot: float = 0.35

var rig: Node3D
var head: Node3D
var hand: Node3D
var book: ChecklistBook
## Optional: the comfort aids its VIGNETTE, HORIZON and AUTHENTIC buttons
## switch, and the cabin whose seat SEAT changes.
var comfort: Comfort
var cabin: Cabin
## The vehicle flown, whose PADs the PAD buttons ask for: "csm" or "lm".
var vehicle: String = "csm"
## The flight page's missions and start phases, and the one chosen: the
## flight flown, until the page steps away from it.
var choice: FlightChoice
## The saved flights the saves page lists: the main scene's, or none.
var saves := SavedFlights.new()
## The flight's failures, which the instructor's page fails (the
## runtime's), or null.
var failures: Failures
## The catalog's failure the instructor's page shows.
var failure_index: int = 0
## The page showing: "main", "flight", "saves", "failures" or "transfer".
var page: String = "main"
var status_label: Label3D
## Desktop guide panel to keep clear of; never used for a controller-mounted menu.
var guide_panel: Control
var _guide_fitted := false
## The flight page's lines: the mission, the start phase and its note.
var choice_label: Label3D
var _buttons: Dictionary = {}
## Button id -> its page.
var _page_of: Dictionary = {}
## Each page's rows of buttons, at the bottom of the grid.
var _page_rows: Dictionary = {}
## The save DELETE was pressed on once, "" when it wasn't the last button.
var _delete_armed: String = ""
var _jettison_until := 0
var _transfer_prompt: Label3D
var _touch_layers: Dictionary = {}
## The four PAD buttons, in order.
var _pad_buttons: Array[Node3D] = []
var _shown := false
## Shown by the key or the controller button rather than the palm.
var _pinned := false
## Rearm the palm gesture only after the hand turns away.
var _palm_dismissed := false


func _ready() -> void:
	@warning_ignore("integer_division")
	var rows := (BUTTONS.size() + COLS - 1) / COLS
	var back := MeshInstance3D.new()
	back.name = "Back"
	var bm := BoxMesh.new()
	bm.size = Vector3(PITCH.x * COLS + 0.01, PITCH.y * rows + 0.03, 0.004)
	back.mesh = bm
	back.position = Vector3(0, 0.008, -0.004)
	back.material_override = CabinMaterials.get_material("dsky_case")
	add_child(back)
	status_label = Label3D.new()
	status_label.name = "Status"
	status_label.font_size = 32
	status_label.pixel_size = 0.00018
	status_label.outline_size = 0
	status_label.modulate = Color(0.45, 1.0, 0.55)
	status_label.position = Vector3(0, PITCH.y * rows * 0.5 + 0.008, 0.001)
	add_child(status_label)
	for i in BUTTONS.size():
		@warning_ignore("integer_division")
		var b := _make_button(BUTTONS[i][0], BUTTONS[i][1], "main", i / COLS, i % COLS, rows)
		# A PAD button asks for whatever its vehicle's PAD is at the press.
		if i < PAD_REQUESTS.size():
			b.connect("activated", _on_pad.bind(i))
			_pad_buttons.append(b)
		else:
			b.connect("activated", _on_button.bind(BUTTONS[i][0]), CONNECT_DEFERRED if hand else 0)
	# The flight and saves pages: their buttons in the bottom rows, their
	# lines above.
	for p: String in PAGES:
		_build_page(p, PAGES[p])
	choice_label = Label3D.new()
	choice_label.name = "Choice"
	choice_label.font_size = 32
	choice_label.pixel_size = 0.00018
	choice_label.outline_size = 0
	choice_label.modulate = CabinMaterials.lettering_colour()
	choice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	choice_label.width = FLIGHT_TEXT_WIDTH_PX
	choice_label.position = Vector3(0, _page_rows["flight"] * PITCH.y * 0.5, 0.001)
	add_child(choice_label)
	_set_shown(false)
	set_vehicle(vehicle)


func _build_page(id: String, list: Array) -> void:
	var rows := ceili(BUTTONS.size() / float(COLS))
	var page_rows := ceili(list.size() / float(COLS))
	_page_rows[id] = page_rows
	for i in list.size():
		@warning_ignore("integer_division")
		var b := _make_button(list[i][0], list[i][1], id, rows - page_rows + i / COLS, i % COLS, rows)
		# XR touches arrive during the physics overlap callback. Finish
		# that step before hiding touch areas or moving the crew rig.
		b.connect("activated", _on_button.bind(list[i][0]), CONNECT_DEFERRED if hand else 0)
		if id == "transfer":
			# Lower, bevelled caps keep the outer legends clear at a wide FOV.
			const Hardware := preload("res://scenes/controls/cm_hardware.gd")
			var cap := b.get_node("Cap/Mesh") as MeshInstance3D
			cap.scale.z = 0.60
			cap.position.z = -0.003
			var bezel := b.get_node("Bezel") as MeshInstance3D
			bezel.scale.z = 0.55
			bezel.position.z = 0.00165
			Hardware.chamfer(cap, 1.5)
			Hardware.chamfer(bezel, 1.1)


## Button [param id] lettered [param legend] on [param p_page], at
## [param row] and [param col] of the grid of [param rows].
func _make_button(id: String, legend: String, p_page: String, row: int, col: int, rows: int) -> Node3D:
	var b: Node3D = PUSHBUTTON.instantiate()
	b.name = id
	b.set("label", legend)
	b.set("presentation_only", true)
	var touch := Area3D.new()
	touch.name = "Touch"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.036, 0.026, 0.02)
	shape.shape = box
	touch.add_child(shape)
	touch.position.z = 0.01
	b.add_child(touch)
	b.position = Vector3((col - (COLS - 1) / 2.0) * PITCH.x, ((rows - 1) / 2.0 - row) * PITCH.y - 0.004, 0.0)
	var l := Label3D.new()
	l.name = "Legend"
	l.text = legend
	l.font_size = 32
	l.pixel_size = 0.0002
	l.outline_size = 0
	l.modulate = CabinMaterials.lettering_colour()
	l.position = Vector3(0, 0.0145, 0.001)
	b.add_child(l)
	# A lazily built page can be mounted while the wrist is hidden.
	# Preserve the layer before ControlBase disables hidden touch areas.
	_touch_layers[id] = touch.collision_layer
	add_child(b)
	_buttons[id] = b
	_page_of[id] = p_page
	return b


## Wire the menu to what it drives. [param hand_node] null means the
## desktop: the menu rides on [param head_node] and M shows it.
func setup(rig_node: Node3D, head_node: Node3D, hand_node: Node3D, p_book: ChecklistBook) -> void:
	rig = rig_node
	head = head_node
	hand = hand_node
	book = p_book
	if hand:
		hand.add_child(self)
		position = Vector3(0.0, 0.06, 0.0)
		rotation_degrees = Vector3(-90, 0, 0)
		if hand.has_signal("button_pressed"):
			hand.connect("button_pressed", _on_hand_button)
	else:
		head.add_child(self)
		# Face the eye from low on the right of the view.
		transform = Transform3D(Basis.looking_at(DESKTOP_POSITION, Vector3.UP), DESKTOP_POSITION)
	Bus.set_value("present.checklist.highlight_enabled", true)


func _process(_delta: float) -> void:
	_fit_beside_guide()
	if hand and head:
		var palm: Vector3 = hand.global_transform.basis * palm_axis
		var to_head: Vector3 = (head.global_position - hand.global_position).normalized()
		var d := palm.dot(to_head)
		if d < hide_dot:
			_palm_dismissed = false
		if not _shown and not _palm_dismissed and d > show_dot:
			_pinned = false
			_set_shown(true)
		elif _shown and d < hide_dot and not _pinned:
			_set_shown(false)
	if _shown and page == "transfer":
		if Bus.get_value("dock.transfer.active", false):
			_refresh_transfer()
		else:
			show_page("main")
	if _shown:
		status_label.text = "GET %s   x%d%s   %.1f ms   %s" % [SimClock.get_display(), int(SimClock.rate),
			"   PAUSED" if SimClock.paused else "", float(Bus.get_value("perf.frame_ms_max", 0.0)),
			cabin.seat if cabin != null else ""]


## Keep desktop buttons reachable beside the guide at any inspection FOV.
## Project a screen rectangle onto the menu plane; headset geometry is untouched.
func _fit_beside_guide() -> void:
	if hand or not head is Camera3D:
		return
	var guided := is_instance_valid(guide_panel) and guide_panel.is_visible_in_tree()
	var transfer := _shown and page == "transfer"
	if not guided and not transfer:
		if _guide_fitted:
			transform = Transform3D(Basis.looking_at(DESKTOP_POSITION, Vector3.UP), DESKTOP_POSITION)
			_guide_fitted = false
		return
	var camera := head as Camera3D
	var size := get_viewport().get_visible_rect().size
	# The tunnel view can stay magnified. Keep the controls alongside its axis.
	var available := Rect2(size.x * 0.59, size.y * 0.07, size.x * 0.40, size.y * 0.86)
	if guided:
		available = Rect2(16, size.y * 0.50, maxf(1, guide_panel.global_position.x - 32), size.y * 0.47)
	var depth := 0.18 if transfer else 0.28
	var top_left := camera.project_position(available.position, depth)
	var width := top_left.distance_to(camera.project_position(available.position + Vector2(available.size.x, 0), depth))
	var height := top_left.distance_to(camera.project_position(available.position + Vector2(0, available.size.y), depth))
	# Include legends, status and touch volumes, not just the backing plate.
	var extent := Vector2(PITCH.x * COLS + 0.03, PITCH.y * ceili(BUTTONS.size() / float(COLS)) + 0.065)
	var factor := minf(width / extent.x, height / extent.y) * 0.85
	transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * factor), camera.to_local(camera.project_position(available.get_center(), depth)))
	_guide_fitted = true


## The controller's menu button shows and hides the menu whatever the palm does.
func _on_hand_button(action: String) -> void:
	if action == TOGGLE_ACTION:
		if _shown:
			_dismiss()
		else:
			_pinned = true
			_set_shown(true)


## Close the menu, as HIDE does.
func close() -> void:
	_dismiss()


func _dismiss() -> void:
	_palm_dismissed = true
	_pinned = false
	_set_shown(false)


func _unhandled_input(event: InputEvent) -> void:
	if hand == null and event is InputEventKey and event.pressed and not event.echo \
			and (event.physical_keycode == KEY_M or event.keycode == KEY_M):
		_set_shown(not _shown)
		get_viewport().set_input_as_handled()


func _set_shown(on: bool) -> void:
	if on and not _shown and page in ["main", "transfer"]:
		if Bus.get_value("dock.transfer.active", false):
			show_page("transfer")
		elif page == "transfer":
			show_page("main")
	if not on:
		_jettison_until = 0
	_shown = on
	visible = on
	_show_buttons()
	Bus.set_value("present.menu.visible", on)


## Only the page showing takes the finger and the pointer.
func _show_buttons() -> void:
	for id in _buttons:
		var b: Node3D = _buttons[id]
		var on: bool = _shown and _page_of[id] == page
		if not on:
			# A hidden button may never see the finger leave.
			b.set("_touching", null)
			b.call("release")
		b.visible = _page_of[id] == page
		var t: Area3D = b.get_node("Touch")
		t.monitoring = on
		t.monitorable = on
		# Hidden buttons must not stop the pointer on its way to the panels.
		t.collision_layer = int(_touch_layers[id]) if on else 0
	if choice_label:
		choice_label.visible = page != "main"
	if _transfer_prompt:
		_transfer_prompt.visible = page == "transfer"


## Turn to the requested page, cancelling any pending confirmation.
func show_page(p_page: String) -> void:
	page = p_page
	_delete_armed = ""
	_jettison_until = 0
	choice_label.position.y = _page_rows["flight"] * PITCH.y * 0.5
	choice_label.font_size = 32
	if page == "transfer":
		if not hand and rig and rig.has_method("release_mouse_look"):
			rig.call("release_mouse_look")
		if not _transfer_prompt:
			_build_page("transfer", TRANSFER_BUTTONS)
			_transfer_prompt = Label3D.new()
			_transfer_prompt.name = "TransferPrompt"
			_transfer_prompt.position = Vector3(0, 0.014, 0.001)
			_transfer_prompt.pixel_size = 0.00018
			_transfer_prompt.font_size = 40
			_transfer_prompt.width = FLIGHT_TEXT_WIDTH_PX
			_transfer_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_transfer_prompt.outline_size = 0
			add_child(_transfer_prompt)
		choice_label.position.y = 0.064
		choice_label.font_size = 40
		_refresh_transfer()
	elif page == "flight":
		if choice == null:
			choice = FlightChoice.new()
		choice_label.text = choice.text()
	elif page == "saves":
		saves.refresh()
		_show_save()
	elif page == "failures":
		_show_failure()
	_show_buttons()


## Open directly from the desktop, independent of the last wrist page.
func open_transfer() -> bool:
	if not Bus.get_value("dock.transfer.active", false):
		return false
	_pinned = true
	if _shown or page not in ["main", "transfer"]:
		show_page("transfer")
	_set_shown(true)
	return true


func _transfer_enabled(id: String) -> bool:
	if not Bus.get_value("dock.transfer.active", false):
		return false
	if id != "inspect" and SimClock.controls_locked():
		return false
	return id in Bus.get_value("dock.transfer.enabled", [])


static func _hatch_state(fraction: float) -> String:
	if fraction <= 0.0:
		return "SHUT"
	return "OPEN" if fraction >= 1.0 else "MOVING"


func _refresh_transfer() -> void:
	if not _transfer_enabled("jettison") or Time.get_ticks_msec() >= _jettison_until:
		_jettison_until = 0
	var armed := _jettison_until > 0
	var location := str(Bus.get_value("dock.transfer.location", "cm")).to_upper()
	var samples := float(Bus.get_value("dock.transfer.samples", 0.0))
	var cargo := "LM" if samples <= 0.0 else ("CM" if samples >= 1.0 else "TRANSIT")
	if not Bus.get_value("dock.transfer.has_samples", true):
		cargo = "N/A"
	var cm := float(Bus.get_value("dock.transfer.cm_hatch", 0.0))
	var lm := float(Bus.get_value("dock.transfer.lm_hatch", 0.0))
	choice_label.text = "CREW TRANSFER    /    %s\n%02d / 12 LATCHES     %.2f PSI\nCM %s     LM %s\nSAMPLES    %s" % [
		location, int(Bus.get_value("dock.transfer.latches", 0)), float(Bus.get_value("dock.transfer.psi", 0.0)),
		_hatch_state(cm), _hatch_state(lm), cargo]
	_transfer_prompt.modulate = Color("ffab70") if armed else Color("94f2bc")
	var prompt := str(Bus.get_value("dock.transfer.status", ""))
	if armed:
		prompt = "CONFIRM LM JETTISON"
	elif SimClock.controls_locked():
		prompt = "REDUCE TIME RATE"
	_transfer_prompt.font_size = 32 if prompt.length() > 26 else 40
	_transfer_prompt.text = prompt
	var captions := {
		"cm": "CLOSE CM" if cm > 0.0 else "OPEN CM",
		"lm": "CLOSE LM" if lm > 0.0 else "OPEN LM",
		"cross": "TO CM" if location == "LM" else "TO LM",
		"jettison": "CONFIRM" if armed else "JETTISON",
		"transfer_pause": "RESUME" if SimClock.paused else "PAUSE",
	}
	for entry in TRANSFER_BUTTONS:
		var id: String = entry[0]
		var enabled := id.begins_with("transfer_") or _transfer_enabled(id)
		var b := button(id)
		var legend := b.get_node("Legend") as Label3D
		var caption: String = captions.get(id, entry[1])
		if b.label != caption:
			legend.text = caption
			b.label = caption
		var lit := Color("ffab70") if id == "jettison" else Color("c2f1d2")
		var ink := lit if enabled else Color("899195")
		if legend.modulate == ink:
			continue
		legend.modulate = ink
		var cap := b.get_node("Cap/Mesh") as MeshInstance3D
		var lamp := cap.material_override as StandardMaterial3D
		var colour := Color("e55e32") if id == "jettison" else Color("74be96")
		lamp.albedo_color = colour if enabled else Color("474e51")
		lamp.emission = colour
		lamp.emission_energy_multiplier = 0.28 if enabled else 0.0


func _transfer_action(id: String) -> void:
	var confirm := Time.get_ticks_msec() < _jettison_until
	_jettison_until = 0
	if page != "transfer" or not _shown or not _transfer_enabled(id):
		return
	if id == "jettison" and not confirm:
		_jettison_until = Time.get_ticks_msec() + CONFIRM_MS
		_refresh_transfer()
		return
	if id in ["inspect", "cross", "jettison"]:
		close()
	transfer_requested.emit(id)


## The instructor's page's lines, for the failure shown.
func _show_failure() -> void:
	var list := Failures.catalog()
	if list.is_empty():
		choice_label.text = "NO FAILURES IN THE CATALOG"
		return
	failure_index = posmod(failure_index, list.size())
	var e: Dictionary = list[failure_index]
	var light := "%s light" % e["light"] if str(e["light"]) != "" else "no light, Houston's to see"
	choice_label.text = "INSTRUCTOR: FAILURE %d OF %d\n%s: %s\n%s" % [failure_index + 1, list.size(),
		e["title"], light, failures.state_line(str(e["id"])) if failures != null else "no flight to fail"]


## The saves page's lines, for the save chosen.
func _show_save() -> void:
	choice_label.text = saves.text()
	if _delete_armed != "":
		choice_label.text += "\nDELETE again to delete it"


## Open the menu on its flight page, pinned open as the controller's
## button pins it.
func show_flights() -> void:
	_pinned = true
	show_page("flight")
	_set_shown(true)


func is_shown() -> bool:
	return _shown


func button(id: String) -> ControlBase:
	return _buttons.get(id)


## Ask for [param v]'s PADs ("csm" or "lm") on the PAD buttons: each takes
## that vehicle's request as its id and its name as its legend.
func set_vehicle(v: String) -> void:
	vehicle = v
	var pads: Array = PADS[v]
	for i in _pad_buttons.size():
		var b := _pad_buttons[i]
		var old := str(b.name)
		var id: String = pads[i][0]
		var layer: int = _touch_layers[old]
		_buttons.erase(old)
		_touch_layers.erase(old)
		_page_of.erase(old)
		b.name = id
		b.set("label", pads[i][1])
		(b.get_node("Legend") as Label3D).text = pads[i][1]
		_buttons[id] = b
		_touch_layers[id] = layer
		_page_of[id] = "main"


## The PAD requests the PAD buttons make now.
func pad_requests() -> Array:
	return (PADS[vehicle] as Array).map(func(p: Array) -> String: return p[0])


## Act on a button by id, as its press does.
func activate(id: String) -> void:
	_on_button(id)


func _on_pad(i: int) -> void:
	Bus.set_value("ctl.ground.pad_request", PADS[vehicle][i][0])


func _on_button(id: String) -> void:
	if _page_of.get(id) == "transfer":
		if not id.begins_with("transfer_"):
			_transfer_action(id)
			return
		id = id.trim_prefix("transfer_")
	_jettison_until = 0
	if id in pad_requests():
		Bus.set_value("ctl.ground.pad_request", id)
		return
	var armed := _delete_armed
	_delete_armed = ""
	match id:
		"slower":
			SimClock.slower()
		"faster":
			SimClock.faster()
		"pause":
			SimClock.paused = not SimClock.paused
		"recenter":
			if rig and rig.has_method("recenter"):
				rig.call("recenter")
		"eye_up", "eye_down":
			if rig:
				var h := clampf(float(rig.get("height_offset")) + (HEIGHT_STEP if id == "eye_up" else -HEIGHT_STEP),
					-HEIGHT_LIMIT, HEIGHT_LIMIT)
				rig.set("height_offset", h)
				Bus.set_value("player.eye_height_offset_m", h)
				if rig.has_method("recenter"):
					rig.call("recenter")
		"seat":
			if cabin:
				cabin.next_seat()
		"highlight":
			Bus.set_value("present.checklist.highlight_enabled",
				not bool(Bus.get_value("present.checklist.highlight_enabled", true)))
		"vignette", "horizon", "authentic":
			if comfort:
				match id:
					"vignette": comfort.vignette_enabled = not comfort.vignette_enabled
					"horizon": comfort.horizon_aid = not comfort.horizon_aid
					"authentic": comfort.authentic = not comfort.authentic
				comfort.update_from_bus()
		"sound_down", "sound_up":
			var db := float(Bus.get_value("player.sound_db", 0.0))
			db += SOUND_STEP_DB if id == "sound_up" else -SOUND_STEP_DB
			Bus.set_value("player.sound_db", clampf(db, SOUND_MIN_DB, 0.0))
		"checklist":
			if book:
				book.cycle()
		"walkthrough", "find_control", "tour":
			guide_requested.emit(id)
		"next":
			if book:
				book.next()
		"hide":
			_dismiss()
		"flight":
			show_page("flight")
		"back":
			show_page("main")
		"mission_prev", "mission_next", "phase_prev", "phase_next":
			if choice == null:
				choice = FlightChoice.new()
			var step := -1 if id.ends_with("prev") else 1
			if id.begins_with("mission"):
				choice.step_mission(step)
			else:
				choice.step_phase(step)
			choice_label.text = choice.text()
		"start":
			if choice != null:
				flight_requested.emit(choice.mission_id(), choice.phase())
		"saves":
			show_page("saves")
		"instructor":
			show_page("failures")
		"failures_back":
			show_page("flight")
		"failure_prev", "failure_next":
			failure_index += -1 if id == "failure_prev" else 1
			_show_failure()
		"fail":
			var list := Failures.catalog()
			if failures != null and not list.is_empty():
				failures.fail(str(list[posmod(failure_index, list.size())]["id"]))
			_show_failure()
		"saves_back":
			show_page("flight")
		"saved_prev", "saved_next":
			saves.step(-1 if id == "saved_prev" else 1)
			_show_save()
		"save":
			save_requested.emit()
		"resume":
			if bool(saves.selected().get("usable", false)):
				resume_requested.emit(saves.selected_path())
		"delete":
			var path := saves.selected_path()
			if path != "" and armed == path:
				saves.delete(path)
			else:
				_delete_armed = path
			_show_save()
	if id in SETTING_BUTTONS:
		setting_changed.emit()
