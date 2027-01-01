## The cabins' panels come from data/cockpit/controls.csv (docs/ROADMAP.md,
## slice 2c) and, Eagle's, lm_controls.csv (slice 3f): every row validates,
## builds onto its panel and round-trips between its node and the Bus,
## every HUD switch has a cabin control, each cabin DSKY types into its
## computer, and the desktop rig can click every control from the
## commander's station.
extends SimTest

const RIG := preload("res://scenes/player/desktop_rig.tscn")

var layout: CockpitLayout


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	layout = CockpitLayout.load_default()


func _cabin(p_layout: CockpitLayout = layout, lm: bool = false) -> Cabin:
	var cabin: Cabin = LmCabin.new() if lm else CmCabin.new()
	cabin.items = p_layout.build(cabin)
	add_child_autofree(cabin)
	return cabin


## Push a switch up the way a finger does until it reaches [param p]; a
## guarded switch's first push lifts the guard, and a lever-locked one's
## pulls the lever out before each move.
func _move(node: Node3D, p: int) -> void:
	for i in 6:
		if node.get("position_index") == p:
			return
		node.call("actuate", 1)


## A key on a cabin DSKY or DEDA [param d], pressed and let go.
func _key(d: Node3D, key: String) -> void:
	var keys: Dictionary = d.get("keys")
	keys[key].call("actuate", 0)
	keys[key].call("release")


func test_the_shipped_layouts_validate() -> void:
	assert_gt(layout.channels.size(), 0, "channels.csv loaded")
	assert_gt(layout.rows.size(), 0, "controls.csv loaded")
	assert_true(layout.validate(), "\n".join(layout.errors))
	var lm := CockpitLayout.load_lm()
	assert_eq(lm.panels, LmCabin.PANELS, "Eagle's rows go on Eagle's panels")
	assert_gt(lm.rows.size(), 0, "lm_controls.csv loaded")
	assert_true(lm.validate(), "\n".join(lm.errors))
	for r in lm.rows:
		assert_false(CmCabin.PANELS.has(r["panel"]), "%s: not on Columbia's console" % r["id"])


func test_malformed_rows_are_reported() -> void:
	var bad := CockpitLayout.new()
	bad.load_channels(CockpitLayout.CHANNELS_PATH)
	bad.load_controls("res://tests/fixtures/bad_controls.csv")
	assert_false(bad.validate())
	var expect := {
		"GOOD_A": "duplicate id",
		"BAD_PANEL": "unknown panel 'MDC99'",
		"BAD_TYPE": "unknown type 'lever'",
		"BAD_CHANNEL": "channel 'ctl.eps.fc9' not in channels.csv",
		"BAD_WRITER": "a control publishes a crew ctl.* channel",
		"BAD_BIND": "a fdai can't bind the bool channel",
		"BAD_PLACE": "is off the MDC3 face",
		"BAD_OVERLAP": "overlaps",
		"BAD_INT": "positions=abc is not an integer",
		"BAD_PROP": "toggle has no property 'wobble'",
		"BAD_LABELS": "labels must name all 3 positions",
		"BAD_BOOL3": "a 3-position switch can't publish a bool",
		"BAD_ROTARY": "a rotary needs its position labels",
		"BAD_VALID": "a validated row needs confidence A or B",
		"BAD_ROLE": "role must be one of",
		"BAD_COLUMNS": "14 columns, the header has 13",
		"BAD_SCALE": "controls keep their size",
		"BAD_X": "y_mm must be a number",
		"BAD_SOURCE": "every row names its source",
		"BAD_VALUES_N": "values must give all 3 positions a value",
		"BAD_VALUES_DUP": "two positions publish the same value",
		"BAD_VALUES_BOOL": "a switch on a bool channel publishes a bool, not values",
	}
	for id in expect:
		var found := false
		for e in bad.errors:
			if ("(%s)" % id) in e and expect[id] in e:
				found = true
		assert_true(found, "%s: expected '%s' in\n%s" % [id, expect[id], "\n".join(bad.errors)])
	for e in bad.errors:
		assert_false(e.begins_with("row 4 (GOOD_A):"), "the good row passes: " + e)


func test_every_row_round_trips_between_its_node_and_the_bus() -> void:
	_round_trip(layout, _cabin())
	var lm := CockpitLayout.load_lm()
	_round_trip(lm, _cabin(lm, true))


## The value [param node] publishes in position [param p].
func _value(node: Node3D, p: int) -> Variant:
	return node.call("value_at", p) if node.has_method("value_at") else p


func _round_trip(p_layout: CockpitLayout, cabin: Cabin) -> void:
	var checked := 0
	for r in p_layout.rows:
		var id: String = r["id"]
		var node: Node3D = cabin.items[id]
		assert_eq(node.get_parent(), cabin.panel_node(r["panel"]), "%s is on %s" % [id, r["panel"]])
		var ch: String = r["channel"]
		var as_bool := p_layout.channel_type(ch) == "bool"
		match r["type"]:
			"toggle", "rotary":
				var n: int = node.get("positions")
				for p in n:
					Bus.set_value(ch, (p == 1) if as_bool else _value(node, p))
					assert_eq(node.get("position_index"), p, "%s follows the Bus to %d" % [id, p])
				Bus.set_value(ch, false if as_bool else _value(node, 0))
				for p in range(1, n):
					_move(node, p)
					var v: Variant = Bus.get_value(ch)
					var want: int = {"bool": TYPE_BOOL, "float": TYPE_FLOAT}.get(p_layout.channel_type(ch), TYPE_INT)
					assert_eq(typeof(v), want, "%s publishes its channel's type" % id)
					assert_eq(v, (p == 1) if as_bool else _value(node, p), "%s sets the Bus to position %d" % [id, p])
				if r["type"] == "toggle" and not (node.get("momentary_positions") as PackedInt32Array).is_empty():
					node.call("release")
					assert_eq(node.get("position_index"), node.get("rest_position"), "%s springs back" % id)
			"pushbutton":
				node.call("actuate", 0)
				assert_eq(Bus.get_value(ch), true, "%s pressed" % id)
				node.call("release")
				assert_eq(Bus.get_value(ch), false, "%s released" % id)
			"lamp":
				Bus.set_value(ch, true)
				assert_true(node.get("lit"), "%s lit" % id)
				Bus.set_value(ch, false)
				assert_false(node.get("lit"), "%s out" % id)
			"numeric":
				var valid := str(node.get("valid_channel"))
				if valid != "":
					Bus.set_value(valid, false)
					Bus.set_value(ch, 28.37)
					assert_eq(node.call("text"), node.get("blank_text"), "%s blank without good data" % id)
					Bus.set_value(valid, true)
				Bus.set_value(ch, 28.37)
				var want := str(node.get("format")) % Units.convert(28.37, str(node.get("converter")))
				assert_eq(node.call("text"), want, "%s reads the Bus" % id)
				if id == "P3_BUS_A_VOLTS":
					assert_eq(want, "28.4")
			"gauge":
				for volts in ([-5.0, 0.0, 5.0] if id == "P12_PRESS" else [0.0, 20.0, 28.0, 40.0]):
					Bus.set_value(ch, volts)
					var needle: Node3D = node.get_node("Needle")
					var angle: float = volts * 12.0 if id == "P12_PRESS" else lerpf(-135.0, 135.0, volts / 40.0)
					assert_almost_eq(needle.rotation_degrees.z, -angle, 0.001, "%s at %s" % [id, volts])
			"breaker":
				Bus.set_value(ch, true)
				node.call("actuate", 1)
				assert_eq(Bus.get_value(ch), false, "%s pulled" % id)
				node.call("actuate", -1)
				assert_eq(Bus.get_value(ch), true, "%s closed" % id)
				Bus.set_value(ch, false)
				assert_false(node.get("closed"), "%s follows the Bus" % id)
			"flag":
				for state in [true, false]:
					Bus.set_value(ch, state)
					assert_eq(node.get("shown"), state, "%s follows the contactor" % id)
			"strip":
				var power := str(node.get("power_channel"))
				var selector := str(node.get("selector_channel"))
				if not power.is_empty():
					Bus.set_value(power, 28.0)
				if not selector.is_empty():
					Bus.set_value(selector, false)
				var reading := (float(node.get("min_value")) + float(node.get("max_value"))) * 0.5
				Bus.set_value(ch, reading)
				assert_almost_eq(float(node.get("value")), reading, 0.001, "%s follows the Bus" % id)
			"clock":
				Bus.set_value("eps.bus_a_v", 28.0)
				Bus.set_value(ch, 3723.0)
				assert_eq(node.call("text"), "001:02:03", "%s reads the Bus" % id)
			"fdai":
				var ball: Node3D = node.get_node("Ball")
				var level := Frames.LM_LEVEL.get_rotation_quaternion() if node.get("vehicle") == "lm" else Quaternion.IDENTITY
				Bus.set_value(ch, level * Quaternion(Vector3(0, 1, 0), 0.4))
				assert_false(ball.basis.is_equal_approx(Basis.IDENTITY), "%s turns its ball" % id)
				Bus.set_value(ch, level)
				assert_true(ball.basis.is_equal_approx(Basis.IDENTITY), "%s levels its ball" % id)
			"dsky":
				var d := node as CabinDsky
				for f in CabinDsky.FIELDS:
					Bus.set_value(ch + "." + f, "+%05d" % f.length())
					assert_eq(d.fields[f].text, "+%05d" % f.length(), "%s shows %s" % [id, f])
				for lamp in d.lamps:
					Bus.set_value(ch + ".lamp." + lamp, true)
					assert_true(d.lamps[lamp].get("lit"), "%s lights %s" % [id, lamp])
				Bus.set_value(ch + ".comp_acty", true)
				assert_true(d.comp_acty, "%s shows COMP ACTY" % id)
			"deda":
				var dd := node as CabinDeda
				Bus.set_value(ch + ".addr", "377")
				Bus.set_value(ch + ".data", "+00012")
				assert_eq([dd.fields["addr"].text, dd.fields["data"].text], ["377", "+00012"], "%s shows its windows" % id)
				Bus.set_value(ch + ".opr_err", true)
				assert_true(dd.opr_err.get("lit"), "%s lights OPR ERR" % id)
				Bus.set_value(ch + ".opr_err", false)
			"optics":
				# The eyepieces show the optics' view, rendered off the panel.
				var view: OpticsView = node.get("view")
				assert_not_null(view, "%s has the optics' view" % id)
				assert_eq(Vector2i(view.size), node.get("viewport").size, "%s: the view fills its viewport" % id)
				var face: MeshInstance3D = node.get_node("Face")
				assert_eq((face.material_override as StandardMaterial3D).albedo_texture, node.get("viewport").get_texture(),
					"%s shows it on its face" % id)
			"aot":
				# The AOT's eyepiece shows its view, rendered off the panel.
				var view: AotView = node.get("view")
				assert_not_null(view, "%s has the AOT's view" % id)
				assert_eq(Vector2i(view.size), node.get("viewport").size, "%s: the view fills its viewport" % id)
				var face: MeshInstance3D = node.get_node("Face")
				assert_eq((face.material_override as StandardMaterial3D).albedo_texture, node.get("viewport").get_texture(),
					"%s shows it on its face" % id)
			_:
				fail_test("%s: no round trip for type %s" % [id, r["type"]])
				continue
		checked += 1
	assert_eq(checked, p_layout.rows.size(), "every row checked")


func test_every_hud_switch_has_a_cabin_control() -> void:
	# SPS THRUST ON is the HUD's manual backup: the cabin's is a lamp.
	assert_eq(_hud_switches_without_a_control("_switch_panel", layout, 47), ["ctl.sps.thrust_on"], "Columbia's")
	assert_eq(_hud_switches_without_a_control("_optics_panel", layout, 5), [], "the optics'")
	assert_eq(_hud_switches_without_a_control("_lm_switch_panel", CockpitLayout.load_lm(), 22), [], "Eagle's")
	assert_eq(_hud_switches_without_a_control("_aot_panel", CockpitLayout.load_lm(), 5), [], "the AOT's")


## Work every button of the HUD's switch panel [param panel_method],
## record what it writes, and return the channels [param p_layout] has no
## control for. The panel writes [param expect] channels.
func _hud_switches_without_a_control(panel_method: String, p_layout: CockpitLayout, expect: int) -> Array:
	var hud := Hud.new()
	var panel: Control = hud.call(panel_method)
	var written := {}
	var record := func(ch: String, _v: Variant) -> void: written[ch] = true
	Bus.value_changed.connect(record)
	for b in panel.find_children("*", "BaseButton", true, false):
		if b is OptionButton:
			b.item_selected.emit(1)
		elif b is CheckButton:
			b.button_pressed = not b.button_pressed
		else:
			b.button_down.emit()
			b.button_up.emit()
	Bus.value_changed.disconnect(record)
	panel.free()
	hud.free()
	var cabin := {}
	for r in p_layout.rows:
		if CockpitLayout.TYPES[r["type"]]["control"]:
			cabin[r["channel"]] = r["id"]
	assert_eq(written.size(), expect, "%s writes %d channels" % [panel_method, expect])
	return written.keys().filter(func(ch: String) -> bool: return not cabin.has(ch))


func test_dsky_keys_type_into_the_cmc_and_it_shows_on_the_cabin_dsky() -> void:
	build("lunar_orbit")
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	var d: CabinDsky = cabin.items["P2_DSKY"]
	var names := []
	for row in DskyPanel.KEYS:
		for k in row:
			if k != "":
				names.append(k)
	names.sort()
	var have: Array = d.keys.keys()
	have.sort()
	assert_eq(have, names, "the 2D DSKY's 19 keys")
	for k in ["VERB", "1", "6", "NOUN", "6", "2", "ENTR"]:
		_key(d, k)
	assert_eq([rt.agc().dsky.verb, rt.agc().dsky.noun], ["16", "62"], "V16N62 keyed")
	# Turn the actual CM POWER selector through EMER to OFF and back to
	# ALL. EPS and the CMC drive the installed displays on each fixed step.
	var power: Node3D = cabin.items["P3_CM_POWER"]
	for direction: int in [0, -1, 1]:
		if direction != 0:
			power.actuate(direction)
			power.actuate(direction)
		run(SimClock.FIXED_DT, false)
		var powered := direction != -1
		assert_eq(Bus.get_value("sys.powered"), powered, "CM POWER after direction %d" % direction)
		var expected := ["00", "16", "62"] + Array(rt.agc().dsky.r)
		for id in ["P2_DSKY", "LEB_DSKY"]:
			var unit: CabinDsky = cabin.items[id]
			for i in CabinDsky.FIELDS.size():
				var field: String = CabinDsky.FIELDS[i]
				var digits: Label3D = unit.fields[field]
				assert_eq(digits.text, expected[i] if powered else "", "%s %s" % [id, field])
				if powered:
					assert_ne(digits.text, "", "%s %s populated" % [id, field])
					assert_true(digits.visible, "%s %s visible" % [id, field])
			if not powered:
				assert_true(unit.lamps["no_att"].lit, "%s NO ATT stays lit" % id)
	for k in ["VERB", "3", "7", "ENTR", "3", "0", "ENTR"]:
		_key(d, k)
	assert_eq(d.fields["prog"].text, "30")
	assert_true(d.flash, "P30 asks for TIG")
	d._process(0.9)
	assert_false(d.fields["verb"].visible, "flash off")
	d._process(0.4)
	assert_true(d.fields["verb"].visible, "flash on")
	for k in ["VERB", "9", "9", "ENTR"]:
		_key(d, k)
	assert_true(d.lamps["opr_err"].get("lit"), "OPR ERR")
	_key(d, "RSET")
	assert_false(d.lamps["opr_err"].get("lit"), "RSET")


func test_eagles_dsky_types_into_the_lgc_with_its_alt_and_vel_lamps() -> void:
	build("lunar_descent")
	var cabin := LmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	var d: CabinDsky = cabin.items["P4_DSKY"]
	assert_eq(d.dsky, rt.lgc().dsky, "panel 4's DSKY is the LGC's")
	assert_eq(d.keys.size(), 19)
	for lamp in ["uplink_acty", "temp", "no_att", "gimbal_lock", "stby", "prog", "key_rel", "restart", "opr_err", "tracker", "alt", "vel"]:
		assert_true(d.lamps.has(lamp), "the LGC's %s lamp" % lamp)
	for k in ["VERB", "1", "6", "NOUN", "6", "8", "ENTR"]:
		_key(d, k)
	assert_eq([rt.lgc().dsky.verb, rt.lgc().dsky.noun], ["16", "68"], "V16N68 keyed into the LGC")
	assert_ne(rt.agc().dsky.noun, "68", "not the CMC")
	assert_eq([d.fields["verb"].text, d.fields["noun"].text], ["16", "68"], "and shown")
	Bus.set_value("lm.dsky.lamp.alt", true)
	Bus.set_value("lm.dsky.lamp.vel", false)
	assert_true(d.lamps["alt"].get("lit"), "ALT: no landing radar altitude")
	assert_false(d.lamps["vel"].get("lit"))
	# Seven rows of lamps in the height of the CMC's five, clear of the keys.
	var lowest: Node3D = d.lamps["vel"]
	assert_gt(lowest.position.y - 0.010 * lowest.scale.y, d.keys["7"].position.y + 0.0125, "above the keys")
	assert_lt(d.lamps["uplink_acty"].position.y + 0.010 * lowest.scale.y, CabinDsky.SIZE.y * 0.5, "on the case")


func test_the_dedas_keys_key_into_the_ags_and_it_shows_on_panel_6() -> void:
	build("lunar_ascent")
	var cabin := LmCabin.create()
	add_child_autofree(cabin)
	cabin.connect_runtime(rt)
	var d: CabinDeda = cabin.items["P6_DEDA"]
	assert_eq(d.ags, rt.systems["ags"], "panel 6's DEDA is the AGS's")
	var names: Array = Deda.KEYS.duplicate()
	names.sort()
	var have: Array = d.keys.keys()
	have.sort()
	assert_eq(have, names, "the DEDA's 16 keys")
	Bus.set_value("ctl.lm.ags", true)
	run(1.0, false)
	for k in ["CLR", "4", "1", "0", "+", "3", "0", "0", "0", "0", "ENTR"]:
		_key(d, k)
	assert_eq(rt.systems["ags"].fp6.s10, 3, "410+30000: TPI search")
	for k in ["CLR", "4", "1", "0", "READOUT"]:
		_key(d, k)
	run(0.6, false)
	assert_eq([d.fields["addr"].text, d.fields["data"].text], ["410", "+30000"], "read out on panel 6")
	_key(d, "5")
	assert_true(d.opr_err.get("lit"), "a key during a readout: OPR ERR")
	_key(d, "CLR")
	assert_false(d.opr_err.get("lit"), "CLR")
	# The HUD's DEDA keys into the same AGS.
	var panel := DedaPanel.new()
	panel.setup(rt.systems["ags"], ThemeDB.fallback_font)
	add_child_autofree(panel)
	var buttons := {}
	for b: Button in panel.find_children("*", "Button", true, false):
		buttons[b.text.replace("\n", "")] = b
	assert_eq(buttons.size(), 16, "the HUD's DEDA has its 16 keys")
	for k in ["CLR", "4", "1", "0", "READOUT"]:
		buttons[k].pressed.emit()
	assert_eq(Bus.get_value("lm.deda.data"), "+30000", "and reads out on the HUD's")


func test_the_desktop_rig_can_click_every_control_from_its_station() -> void:
	# Columbia's console from the commander's couch; the optics' switches
	# and the second DSKY from the lower equipment bay. Eagle's from the
	# commander's station, the AOT's overhead among them, and panel 6's
	# DEDA and AGS STATUS from the LM pilot's.
	await _click_every_control(CmCabin.new(), layout, 57 + 19 + 6 + 19 + 59)
	await _click_every_control(LmCabin.new(), CockpitLayout.load_lm(), 24 + 5 + 19 + 16)


## Build [param p_layout] onto [param cabin] in a viewport and point the
## desktop rig at each of its [param expect] controls from the eye of its
## station (the lower equipment bay for the LEB panel's, the commander's
## for the rest): each is the one under the pointer.
func _click_every_control(cabin: Cabin, p_layout: CockpitLayout, expect: int) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(800, 600)
	viewport.own_world_3d = true
	add_child_autofree(viewport)
	cabin.items = p_layout.build(cabin)
	viewport.add_child(cabin)
	var rig: Node3D = RIG.instantiate()
	rig.set("click_range", CmCabin.CLICK_RANGE)
	cabin.anchor.add_child(rig)
	rig.set_process_unhandled_input(false)
	(rig.get_node("Camera3D") as Camera3D).current = true
	await wait_physics_frames(2)
	var controls: Array[ControlBase] = []
	var panels: Array[String] = []
	for id in cabin.items:
		var panel := str((cabin.items[id].get_meta("row") as Dictionary)["panel"])
		if cabin.items[id] is ControlBase:
			controls.append(cabin.items[id])
			panels.append(panel)
		elif cabin.items[id] is CabinDsky or cabin.items[id] is CabinDeda:
			for k in cabin.items[id].keys:
				controls.append(cabin.items[id].keys[k])
				panels.append(panel)
	assert_eq(controls.size(), expect, "%s: the switches, buttons and DSKY and DEDA keys" % cabin.name)
	var home: String = cabin.seats().keys()[0]
	for i in controls.size():
		var c := controls[i]
		var station: String = {"LEB122": "LEB", "P6": "LMP"}.get(panels[i], home)
		if CmCabin.AUX.has(panels[i]):
			station = CmCabin.AUX[panels[i]].seat
		if cabin.seat != station:
			cabin.set_seat(station)
			await wait_physics_frames(1)
		assert_true(rig.focus_control(c), "looks at %s from %s" % [c.get_path(), station])
		assert_eq(rig.call("_control_at", Vector2(400, 300)), c, "%s is under the pointer" % c.get_path())
		rig.end_inspection()


func test_the_commander_faces_the_console_inside_the_vessel() -> void:
	var cabin := _cabin()
	for panel_name in CmCabin.PANELS:
		var mount := cabin.panel_node(panel_name)
		var fasteners := mount.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Fastener"))
		assert_eq(fasteners.size(), 4,
			"%s has four raised panel fasteners" % panel_name)
		for edge in ["RevealTop", "RevealBottom", "RevealLeft", "RevealRight"]:
			assert_true(mount.has_node(edge), "%s has its %s" % [panel_name, edge])
	assert_true(cabin.anchor.global_basis.is_equal_approx(Basis.IDENTITY),
		"the rig looks along the render -Z, which is body +X, with the crew's up")
	assert_almost_eq(cabin.anchor.global_position, Frames.BODY_TO_GODOT * CmCabin.EYE_CDR, Vector3.ONE * 1e-6)
	var all := cabin.panels()
	for panel_name in all:
		var p: Dictionary = all[panel_name]
		var mount := cabin.panel_node(panel_name)
		var normal := mount.global_basis.z
		# The console faces the commander, the navigation panel its station.
		cabin.set_seat("LEB" if panel_name == "LEB122" else "CDR")
		assert_gt(normal.dot(cabin.anchor.global_position - mount.global_position), 0.0, "%s faces the crew" % panel_name)
		var half: Vector2 = p["size"] * 0.5
		for corner in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
			var c: Vector3 = p["centre"] + (p["basis"] as Basis) * Vector3(corner.x * half.x, corner.y * half.y, 0.0)
			assert_lt(Vector2(c.y, c.z).length(), CmCabin.wall_radius(c.x), "%s fits inside the wall" % panel_name)
	cabin.set_seat("CDR")
	# The wall is open at the five windows and closed elsewhere: of its
	# seven axial spans, the two side and hatch openings cross two each.
	# The two wider rendezvous openings each span one interval.
	var faces := (cabin.get_node("Wall") as MeshInstance3D).mesh.get_faces()
	var across := 0
	for i in range(0, faces.size(), 3):
		var m := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
		if CmCabin.window_at(m.x, rad_to_deg(atan2(m.z, m.y))) != "":
			across += 1
	assert_eq(across, 0, "no wall across a window")
	assert_eq(faces.size() / 3, 2 * (7 * 144 - (2 * 8 + 3 * 2 * 6)), "the wall has the five openings")


func test_navigation_panel_faces_the_navigator_at_the_lower_bay() -> void:
	var cabin := _cabin()
	cabin.set_seat("LEB")
	var mount := cabin.panel_node("LEB122")
	var to_panel := mount.global_position - cabin.anchor.global_position
	assert_gt(to_panel.normalized().dot(-cabin.anchor.global_basis.z), 0.999,
		"the panel is straight ahead when the navigator selects the bay")
	assert_gt(mount.global_basis.z.dot(-to_panel.normalized()), 0.999,
		"the navigation panel faces the navigator, not the couches")
	assert_gt(mount.global_basis.y.dot(cabin.anchor.global_basis.y), 0.999,
		"the optics, DSKY and legends are upright at the station")
	assert_between(to_panel.length(), 0.4, 0.65, "the panel is within a seated arm's reach")


func test_window_frames_follow_the_shell_without_floating_or_sinking() -> void:
	var cabin := _cabin()
	for window_name in CmCabin.WINDOWS:
		var root := cabin.get_node(window_name + "Retainer")
		var shallow := INF
		var deep := -INF
		for child in root.get_children():
			if child is MeshInstance3D and child.name != "PaneEdges":
				for p in (child as MeshInstance3D).mesh.get_faces():
					var depth := Vector2(p.y, p.z).length() - CmCabin.wall_radius(p.x)
					shallow = minf(shallow, depth)
					deep = maxf(deep, depth)
		# The previous centre-radius boxes floated by roughly 9 cm at one
		# end and disappeared into the shell at the other.
		assert_almost_eq(shallow, -0.014, 0.0001, "%s retainer follows the taper" % window_name)
		assert_between(deep, 0.035, 0.050, "%s liner meets a recessed pane" % window_name)
		# The retainer follows the pressure vessel, but the glass seat
		# is planar at 35 mm radial depth at its centre.
		var centre := CmCabin.window_point(window_name, Vector2.ZERO)
		var mid_axis := Vector3(0, centre.y, centre.z).normalized()
		var plane := Plane(mid_axis + Vector3.RIGHT * CmCabin.VESSEL_SLOPE, centre + mid_axis * 0.035).normalized()
		var error := 0.0
		# Read the actual render vertices. get_faces() returns a triangle
		# mesh with coordinates snapped to a coarser grid.
		var seat := (root.get_node("PressureSeal") as MeshInstance3D).mesh
		var vertices: PackedVector3Array = seat.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_gt(vertices.size(), 0)
		for p in vertices:
			error = maxf(error, absf(plane.distance_to(p)))
		assert_lt(error, 0.000001, "%s has a planar pressure pane seat" % window_name)
		# AOH §1.3.2.6.3. Measure the two glass thicknesses and the
		# gap normal to the seat, independent of the cabin's taper.
		var edges := (root.get_node("PaneEdges") as MeshInstance3D).mesh
		var offsets := {}
		var along := (Vector3.RIGHT - CmCabin.VESSEL_SLOPE * mid_axis).normalized()
		var across := Vector3.RIGHT.cross(mid_axis)
		var envelope := Rect2()
		for point in edges.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			offsets[roundi(plane.distance_to(point) * 100000.0)] = true
			var relative: Vector3 = point - centre - mid_axis * 0.035
			envelope = envelope.expand(Vector2(relative.dot(along), relative.dot(across)))
		# The rounded triangle needs the same bounding spans as the
		# approximate 13 x 8 in envelope in the News Reference, p. 47.
		var inches := Vector2(13, 13)
		if window_name == "Hatch":
			inches = Vector2(9, 9)
			var skin := (root.get_node("Lining") as MeshInstance3D).mesh.get_aabb().size
			var height := skin.x * sqrt(1.0 + CmCabin.VESSEL_SLOPE * CmCabin.VESSEL_SLOPE)
			assert_almost_eq(Vector2(height, skin.y), Vector2(29, 34) * 0.0254, Vector2.ONE * 0.00001,
				"side access hatch follows the nominal envelope on p. 45")
		elif window_name.ends_with("Rendezvous"):
			inches = Vector2(13, 8)
		assert_almost_eq(envelope.size, inches * 0.0254, Vector2.ONE * 0.00001, "%s glass size" % window_name)
		var ordered := offsets.keys()
		ordered.sort()
		assert_eq(ordered, [0, 635, 889, 1524], "%s pressure stack in hundredths of a millimetre" % window_name)
		var heads := root.get_node("FastenerHeads") as MultiMeshInstance3D
		assert_eq(heads.multimesh.instance_count, 12, "%s batches its fasteners" % window_name)
		# Godot 4.4's dummy renderer returns identity for every MultiMesh
		# transform. Run this additional check with a real renderer; the
		# shell-depth and aperture-triangle checks work headless as well.
		if DisplayServer.get_name() == "headless":
			continue
		for i in heads.multimesh.instance_count:
			var t := heads.multimesh.get_instance_transform(i)
			var radial := Vector3(0, t.origin.y, t.origin.z).normalized()
			var inward := -(Vector3.RIGHT * CmCabin.VESSEL_SLOPE + radial).normalized()
			assert_gt(t.basis.y.dot(inward), 0.999, "%s screw faces into the cabin" % window_name)


func test_window_surrounds_close_the_edges_and_keep_the_view_clear() -> void:
	var cabin := _cabin()
	for window_name in CmCabin.WINDOWS:
		var root := cabin.get_node(window_name + "Retainer")
		var faces := PackedVector3Array()
		for child in root.get_children():
			if child is MeshInstance3D:
				faces.append_array((child as MeshInstance3D).mesh.get_faces())
		# Check actual triangles, not just the construction parameters. The
		# left-side window also exercises the +/-180 degree seam.
		assert_false(_window_ray_hits(faces, window_name, Vector2.ZERO, 0.0), "%s centre is clear" % window_name)
		for sign_y in [-1, 1]:
			for sign_x in [-1, 1]:
				# Sample the actual shape in the original shell socket.
				# The rendezvous window tapers to a tip toward +X.
				var uv := Vector2(sign_x, sign_y)
				var clear := Vector2(0.55, 0.60)
				var closed := Vector2(0.80, 0.75)
				if window_name == "Hatch":
					clear = Vector2(0.33, 0.33)
				elif window_name.ends_with("Rendezvous"):
					clear = Vector2(0.39, 0.07) if sign_x > 0 else Vector2(0.39, 0.29)
					closed = Vector2(0.39, 0.29) if sign_x > 0 else Vector2(0.39, 0.72)
				assert_false(_window_ray_hits(faces, window_name, uv * clear, 0.0), "%s clear at %s" % [window_name, uv * clear])
				assert_true(_window_ray_hits(faces, window_name, uv * closed, 0.0), "%s inset closes %s" % [window_name, uv * closed])
		for uv in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1),
				Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			assert_true(_window_ray_hits(faces, window_name, uv, 0.017), "%s frame closes the edge at %s" % [window_name, uv])


func _window_ray_hits(faces: PackedVector3Array, window_name: String, uv: Vector2, margin: float) -> bool:
	var from := CmCabin.window_point(window_name, uv, margin, -0.12)
	var to := CmCabin.window_point(window_name, uv, margin, 0.15)
	for i in range(0, faces.size(), 3):
		if Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
			return true
	return false


## A click test alone cannot detect a decorative mesh between the eye and
## a control. Intersect the visual triangles in mesh-local space.
func _blocked_by(root: Node3D, from: Vector3, to: Vector3) -> String:
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var a := mi.to_local(from)
		var b := mi.to_local(to)
		if mi.get_aabb().intersects_segment(a, b) == null:
			continue
		var faces := mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
				return str(root.get_path_to(mi))
	return ""


func test_window_sightlines_from_crew_eyes() -> void:
	var cabin := _cabin()
	for window_name in CmCabin.WINDOWS:
		var eye := CmCabin.EYE_CMP
		if window_name.begins_with("Left"):
			eye = CmCabin.EYE_CDR
		elif window_name.begins_with("Right"):
			eye = CmCabin.EYE_LMP
		var opening := CmCabin.window_point(window_name, Vector2.ZERO)
		var beyond := opening + (opening - eye).normalized() * 0.15
		for offset in [-0.032, 0.0, 0.032]:
			var shift := Vector3.UP * float(offset)
			assert_eq(_blocked_by(cabin, cabin.to_global(eye + shift), cabin.to_global(beyond + shift)), "",
				"%s parallel view from a %.0f mm eye offset" % [window_name, offset * 1000])


func _viewpoint(panel: String) -> Vector3:
	if CmCabin.AUX.has(panel):
		return CmCabin.SEATS[CmCabin.AUX[panel].seat]
	return CmCabin.EYE_LEB if panel == "LEB122" else CmCabin.EYE_CDR


func test_checklist_card_leaves_each_stations_controls_visible() -> void:
	var cabin := _cabin()
	var card := ChecklistCard.new()
	cabin.card_mount.add_child(card)
	var stations := {"MDC1": "CDR", "MDC2": "CMP", "MDC3": "LMP", "LEB122": "LEB"}
	for key in CmCabin.AUX:
		stations[key] = CmCabin.AUX[key].seat
	for key in stations:
		cabin.set_seat(stations[key])
		for item in cabin.items.values():
			if item.get_parent() == cabin.panel_node(key):
				assert_eq(_blocked_by(card, cabin.anchor.global_position, item.global_position), "",
					"%s leaves %s visible" % [cabin.seat, item.name])


func test_crew_fixtures_leave_the_console_and_bay_visible() -> void:
	var cabin := _cabin()
	var surfaces := 0
	for assembly in ["CrewCouches", "HandControllers", "CrewHatch", "SideStowage"]:
		var root := cabin.get_node(assembly) as Node3D
		assert_eq(root.find_children("*", "CollisionShape3D", true, false).size(), 0)
		for batch in root.get_children():
			surfaces += batch.mesh.get_surface_count()
		for id in cabin.items:
			var item: Node3D = cabin.items[id]
			var panel := str(item.get_meta("row")["panel"])
			var eye := _viewpoint(panel)
			assert_eq(_blocked_by(root, cabin.to_global(eye), item.global_position), "",
				"%s leaves %s visible" % [assembly, id])
	assert_between(surfaces, 1, 25, "static crew hardware stays within the old slab draw budget")


func test_display_console_hardware_fits_the_stepped_faces() -> void:
	var cabin := _cabin()
	for panel in CmCabin.Console.OUTLINES:
		var plate: MeshInstance3D = cabin.panel_node(panel).get_node("Plate")
		var outline := PackedVector2Array(CmCabin.Console.OUTLINES[panel])
		var faces := plate.mesh.get_faces()
		assert_gt(plate.get_aabb().size.z, 0.05, "solid enclosure behind " + panel)
		for row in layout.rows:
			if row["panel"] != panel:
				continue
			var id: String = row["id"]
			var centre: Vector3 = cabin.items[id].position
			assert_true(_crosses_plate(faces, centre), id + " backed by its mounting plate")
			var half := CockpitLayout.footprint_mm(row)
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					var corner := Vector2(centre.x, centre.y) * 1000.0 + half * Vector2(sx, sy)
					assert_true(Geometry2D.is_point_in_polygon(corner, outline),
						"%s at %s stays inside %s" % [id, corner, panel])


func _crosses_plate(faces: PackedVector3Array, centre: Vector3) -> bool:
	var at := Vector3(centre.x, centre.y, 0.0)
	for i in range(0, faces.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(at + Vector3.BACK * 0.01,
			at + Vector3.FORWARD * 0.01, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			return true
	return false


func test_auxiliary_modules_are_batched_and_clear_of_operating_sightlines() -> void:
	var cabin := _cabin()
	var surround := cabin.get_node("ConsoleStructure") as Node3D
	assert_eq(surround.find_children("*", "CollisionObject3D", true, false).size(), 0)
	for index in [4, 5, 6, 7, 8, 9, 10, 12, 13, 15, 16]:
		var name := "MDC%d" % index
		var equipment: MeshInstance3D = cabin.panel_node(name).get_node(name + "Equipment")
		assert_eq(equipment.mesh.get_surface_count(), 1, name + " has one fixed hardware batch")
		assert_true(equipment.get_meta("visual_only"))
	for id in cabin.items:
		var item: Node3D = cabin.items[id]
		var panel: String = item.get_meta("row")["panel"]
		var eye := _viewpoint(panel)
		assert_eq(_blocked_by(surround, cabin.to_global(eye), item.global_position), "",
			"console structure leaves " + id + " visible")
		for key in CmCabin.AUX:
			if key != panel:
				assert_eq(_blocked_by(cabin.panel_node(key), cabin.to_global(eye), item.global_position), "",
					key + " leaves " + id + " visible")
	assert_eq(cabin.items["P3_FDAI"].get_parent(), cabin.panel_node("MDC2"))
	assert_gt(cabin.items["P3_FDAI"].position.y, cabin.items["P2_DSKY"].position.y)
	Bus.set_value("eps.bus_a_v", 21.5)
	Bus.set_value("eps.bus_b_v", 29.0)
	assert_eq(cabin.items["P3_METER_A"].value, 21.5)
	assert_eq(cabin.items["P3_METER_B"].value, 29.0)


func test_lean_paths_clear_the_crew_fixtures() -> void:
	# Short translation checks supplement the two sightline rays. Real
	# head shape and controller clearance still need headset testing.
	var cabin := _cabin()
	for seat in [CmCabin.EYE_CDR, CmCabin.EYE_CMP, CmCabin.EYE_LMP, CmCabin.EYE_LEB]:
		var axes := CmCabin.LEB_BASIS if seat == CmCabin.EYE_LEB else CmCabin.FACE_BASIS
		for direction in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.UP, Vector3.DOWN]:
			var from := cabin.to_global(seat)
			var to := cabin.to_global(seat + axes * direction * 0.12)
			assert_eq(_blocked_by(cabin, from, to), "",
				"12 cm lean from %s towards %s" % [seat, direction])
