## Data-driven cockpit: loads a cabin's controls file and
## data/cockpit/channels.csv, validates every row, and builds each one onto
## its panel with its lettering. Nothing on a panel is placed by hand.
## Columbia's main, audio, power and auxiliary rows use CmCabin's mounts
## (load_default()); Eagle's in lm_controls.csv, on LmCabin's (load_lm()).
## Adapted from gemini-capsule's src/cabin/cockpit_layout.gd at 40e449c
## (README.md lists the port). Rows are checked against the cabin's panels
## and against the channel types in channels.csv, in place of Gemini's
## cabin datum and cockpit spec. The printed caption may differ from the
## full label seen by the guide. A control on a bool channel
## publishes a bool, as the HUD does. Switch positions are lettered above
## and below the lever and around the knob.
class_name CockpitLayout
extends RefCounted

const CONTROLS_PATH := "res://data/cockpit/controls.csv"
const AUX_CONTROLS := ["res://data/cockpit/audio_controls.csv", "res://data/cockpit/power_controls.csv",
	"res://data/cockpit/aux_controls.csv"]
const LM_CONTROLS_PATH := "res://data/cockpit/lm_controls.csv"
const CHANNELS_PATH := "res://data/cockpit/channels.csv"

const COLUMNS := ["id", "panel", "type", "label", "x_mm", "y_mm", "rot_deg", "channel", "params", "source", "confidence", "status", "role"]
const CHANNEL_COLUMNS := ["channel", "type", "units", "writer", "description"]
const CHANNEL_TYPES := ["bool", "int", "float", "string", "quat", "vector3", "group"]
const ROLES := ["historical", "proxy"]
const STATUS := ["placeholder", "implemented", "validated"]
const CONFIDENCE := ["A", "B", "C", "D"]

## type -> prefab; whether the crew sets it (a control publishes a crew
## ctl.* channel, a display reads any channel); the channel types it takes;
## and its footprint's half size on the panel (mm): a control's touch
## volume, a display's face.
const TYPES := {
	"toggle": {"scene": "res://scenes/controls/toggle_switch.tscn", "control": true, "takes": ["bool", "int", "float"], "half_mm": Vector2(15, 30)},
	"rotary": {"scene": "res://scenes/controls/rotary_switch.tscn", "control": true, "takes": ["int"], "half_mm": Vector2(15, 25)},
	"pushbutton": {"scene": "res://scenes/controls/pushbutton.tscn", "control": true, "takes": ["bool"], "half_mm": Vector2(15, 25)},
	"lamp": {"scene": "res://scenes/instruments/lamp.tscn", "control": false, "takes": ["bool", "float"], "half_mm": Vector2(15, 10)},
	"numeric": {"scene": "res://scenes/instruments/numeric_display.tscn", "control": false, "takes": ["float", "int"], "half_mm": Vector2(25, 8)},
	"breaker": {"scene": "res://scenes/controls/circuit_breaker.tscn", "control": true, "takes": ["bool"], "half_mm": Vector2(10, 10)},
	"flag": {"scene": "res://scenes/instruments/flag_indicator.tscn", "control": false, "takes": ["bool"], "half_mm": Vector2(12, 8)},
	"strip": {"scene": "res://scenes/instruments/cm_resource_strip.tscn", "control": false, "takes": ["float"], "half_mm": Vector2(19, 51)},
	"clock": {"scene": "res://scenes/instruments/clock_display.tscn", "control": false, "takes": ["float"], "half_mm": Vector2(35, 8)},
	"gauge": {"scene": "res://scenes/instruments/gauge_round.tscn", "control": false, "takes": ["float"], "half_mm": Vector2(30, 30)},
	"fdai": {"scene": "res://scenes/instruments/fdai.tscn", "control": false, "takes": ["quat"], "half_mm": Vector2(55, 55)},
	"dsky": {"scene": "res://scenes/instruments/cabin_dsky.tscn", "control": false, "takes": ["group"], "half_mm": Vector2(100, 120)},
	"optics": {"scene": "res://scenes/instruments/optics_eyepiece.tscn", "control": false, "takes": ["group"], "half_mm": Vector2(180, 105)},
	"aot": {"scene": "res://scenes/instruments/aot_eyepiece.tscn", "control": false, "takes": ["group"], "half_mm": Vector2(100, 110)},
	"deda": {"scene": "res://scenes/instruments/cabin_deda.tscn", "control": false, "takes": ["group"], "half_mm": Vector2(75, 85)},
}
## Printed lettering, capital height (m) [estimated].
const CAPTION_HEIGHT := 0.0036
const LEGEND_HEIGHT := 0.0026

## Raised switch groups on Panel 1. The first and last switch centres
## determine the span, including the return lines on the title. Millimetres
## are estimates. Figure 3-1 sheet 2 gives the grouping and ordering only.
const BANKS := {
	"Thrust": {"title": "ΔV THRUST", "depth": 6.0, "margin": 38.0},
	"Motors": {"title": "SPS GIMBAL MOTORS", "depth": 4.0, "margin": 24.0},
	"Drive": {"title": "TVC GIMBAL DRIVE", "depth": 4.0, "margin": 27.0},
	"Trim": {"title": "GPI TRIM", "depth": 4.0, "margin": 25.0},
}

var rows: Array[Dictionary] = []
## channel (or pattern) -> its channels.csv row.
var channels: Dictionary = {}
## The panels the rows go on: a cabin's PANELS (name -> centre and size),
## the CM's unless load_lm() says otherwise.
var panels: Dictionary = {}
var errors: PackedStringArray = []
var _channel_rows: Array[Dictionary] = []


func _init() -> void:
	panels = CmCabin.PANELS.merged(CmCabin.AUX)


## Columbia's layout, on the CM's main display console.
static func load_default() -> CockpitLayout:
	var l := CockpitLayout.new()
	l.load_channels(CHANNELS_PATH)
	l.load_controls(CONTROLS_PATH)
	for path in AUX_CONTROLS:
		var section := _read_csv(path)
		if section.is_empty():
			push_error("Missing controls in " + path)
		l.rows.append_array(section)
	return l


## Eagle's layout, on the LM's panels.
static func load_lm() -> CockpitLayout:
	var l := CockpitLayout.new()
	l.panels = LmCabin.PANELS
	l.load_channels(CHANNELS_PATH)
	l.load_controls(LM_CONTROLS_PATH)
	return l


## Rows keyed by the header. Blank lines and # comments are skipped;
## "_line" is the row's line in the file and "_columns" its column count.
static func _read_csv(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var header: PackedStringArray = []
	var line_no := 0
	while not f.eof_reached():
		var line := f.get_line()
		line_no += 1
		if line.strip_edges().is_empty() or line.begins_with("#"):
			continue
		var cols := line.split(",")
		if header.is_empty():
			header = cols
			continue
		var row := {"_line": line_no, "_columns": cols.size()}
		for i in range(header.size()):
			row[header[i].strip_edges()] = cols[i].strip_edges() if i < cols.size() else ""
		out.append(row)
	return out


func load_channels(path: String) -> void:
	_channel_rows = _read_csv(path)
	for r in _channel_rows:
		channels[r.get("channel", "")] = r


func load_controls(path: String) -> void:
	rows = _read_csv(path)


## The channels.csv type of [param channel], matching * patterns one path
## segment at a time; "" when it isn't listed.
func channel_type(channel: String) -> String:
	if channels.has(channel):
		return channels[channel].get("type", "")
	var parts := channel.split(".")
	for pattern: String in channels:
		var p := pattern.split(".")
		if p.size() != parts.size():
			continue
		var ok := true
		for i in range(p.size()):
			if p[i] != "*" and p[i] != parts[i]:
				ok = false
				break
		if ok:
			return channels[pattern].get("type", "")
	return ""


func channel_writer(channel: String) -> String:
	return channels[channel].get("writer", "") if channels.has(channel) else ""


func validate() -> bool:
	errors.clear()
	_validate_channels()
	var seen := {}
	for r in rows:
		_validate_row(r, "row %d (%s)" % [r.get("_line", 0), r.get("id", "?")], seen)
	_validate_overlaps()
	return errors.is_empty()


func _validate_channels() -> void:
	var seen := {}
	for r in _channel_rows:
		var where := "channels.csv row %d (%s)" % [r.get("_line", 0), r.get("channel", "?")]
		if r.get("_columns", 0) != CHANNEL_COLUMNS.size():
			errors.append("%s: %d columns, the header has %d" % [where, r.get("_columns", 0), CHANNEL_COLUMNS.size()])
		if seen.has(r.get("channel", "")):
			errors.append("%s: listed twice" % where)
		seen[r.get("channel", "")] = true
		if not CHANNEL_TYPES.has(r.get("type", "")):
			errors.append("%s: type must be one of %s" % [where, CHANNEL_TYPES])
		if r.get("writer", "") == "":
			errors.append("%s: every channel needs a writer" % where)


func _validate_row(r: Dictionary, where: String, seen: Dictionary) -> void:
	if r.get("_columns", 0) != COLUMNS.size():
		errors.append("%s: %d columns, the header has %d" % [where, r.get("_columns", 0), COLUMNS.size()])
	for c in COLUMNS:
		if not r.has(c):
			errors.append("%s: missing column %s" % [where, c])
	var id: String = r.get("id", "")
	if id == "":
		errors.append("%s: empty id" % where)
	elif seen.has(id):
		errors.append("%s: duplicate id" % where)
	seen[id] = true
	var panel: String = r.get("panel", "")
	if not panels.has(panel):
		errors.append("%s: unknown panel '%s'" % [where, panel])
	var type: String = r.get("type", "")
	if not TYPES.has(type):
		errors.append("%s: unknown type '%s'" % [where, type])
	var ch: String = r.get("channel", "")
	var ctype := channel_type(ch)
	if ctype == "":
		errors.append("%s: channel '%s' not in channels.csv" % [where, ch])
	elif TYPES.has(type) and not ctype in TYPES[type]["takes"]:
		errors.append("%s: a %s can't bind the %s channel %s" % [where, type, ctype, ch])
	if TYPES.has(type) and TYPES[type]["control"] and ctype != "" \
			and (not ch.begins_with("ctl.") or channel_writer(ch) != "crew"):
		errors.append("%s: a control publishes a crew ctl.* channel, not %s" % [where, ch])
	if type == "dsky" and ctype == "group":
		var lamp_set := str(parse_params(r.get("params", "")).get("lamp_set", "cmc"))
		for c in CabinDsky.channels_read(ch, lamp_set):
			if channel_type(c) == "":
				errors.append("%s: the DSKY reads %s, which channels.csv doesn't list" % [where, c])
	if type == "deda" and ctype == "group":
		for c in CabinDeda.channels_read(ch):
			if channel_type(c) == "":
				errors.append("%s: the DEDA reads %s, which channels.csv doesn't list" % [where, c])
	for c in ["x_mm", "y_mm", "rot_deg"]:
		if not str(r.get(c, "")).is_valid_float():
			errors.append("%s: %s must be a number" % [where, c])
	if TYPES.has(type):
		_validate_params(r, where, type, ctype)
		if panels.has(panel):
			var half: Vector2 = panels[panel]["size"] * 500.0
			var at := Vector2(float(r.get("x_mm", "0")), float(r.get("y_mm", "0")))
			var reach := footprint_mm(r)
			if absf(at.x) + reach.x > half.x or absf(at.y) + reach.y > half.y:
				errors.append("%s: (%d, %d) mm is off the %s face (±%d, ±%d)" % [where, at.x, at.y, panel, half.x, half.y])
	if not CONFIDENCE.has(r.get("confidence", "")):
		errors.append("%s: confidence must be one of A-D" % where)
	if not STATUS.has(r.get("status", "")):
		errors.append("%s: status must be placeholder / implemented / validated" % where)
	if r.get("status", "") == "validated" and r.get("confidence", "") in ["C", "D"]:
		errors.append("%s: a validated row needs confidence A or B" % where)
	if not ROLES.has(r.get("role", "")):
		errors.append("%s: role must be one of %s" % [where, ROLES])
	if r.get("source", "") == "":
		errors.append("%s: every row names its source" % where)


func _validate_params(r: Dictionary, where: String, type: String, ctype: String) -> void:
	var probe: Node = load(TYPES[type]["scene"]).instantiate()
	var params := parse_params(r.get("params", ""))
	for k: String in params:
		if k == "caption":
			continue # Panel ink only. An empty caption suppresses it.
		elif k == "bank":
			if r.get("panel") != "MDC1" or type != "toggle" or not BANKS.has(params[k]):
				errors.append("%s: unknown MDC1 switch bank '%s'" % [where, params[k]])
		elif k == "face_style" and type == "gauge" and params[k] != "round":
			errors.append("%s: gauge footprint requires a round face" % where)
		elif k == "scale":
			if TYPES[type]["control"]:
				errors.append("%s: controls keep their size (their touch volumes are tuned)" % where)
			elif not str(params[k]).is_valid_float() or float(params[k]) <= 0.0:
				errors.append("%s: scale must be a positive number" % where)
		elif k in ["channel", "label", "publish_bool"]:
			errors.append("%s: %s comes from its column or the channel type, not params" % [where, k])
		elif not _has_property(probe, k):
			errors.append("%s: %s has no property '%s'" % [where, type, k])
		else:
			var bad := coerce_error(probe, k, params[k])
			if bad != "":
				errors.append("%s: %s" % [where, bad])
			elif k.ends_with("channel") and params[k] != "" and channel_type(params[k]) == "":
				errors.append("%s: %s '%s' not in channels.csv" % [where, k, params[k]])
			else:
				probe.set(k, coerce(probe, k, params[k]))
	if type in ["toggle", "rotary"]:
		var n := int(probe.get("positions"))
		if (probe.get("labels") as PackedStringArray).size() != n:
			errors.append("%s: labels must name all %d positions" % [where, n])
		if type == "rotary" and not params.has("labels"):
			errors.append("%s: a rotary needs its position labels" % where)
		if ctype == "bool" and n != 2:
			errors.append("%s: a %d-position switch can't publish a bool" % [where, n])
		if type == "toggle" and ctype == "float" and (probe.get("float_values") as PackedFloat64Array).size() != n:
			errors.append("%s: a switch on a float channel must give all %d positions a float_values value" % [where, n])
		if params.has("values"):
			var vals: PackedInt32Array = probe.get("values")
			var seen := {}
			for v in vals:
				seen[v] = true
			if ctype == "bool":
				errors.append("%s: a switch on a bool channel publishes a bool, not values" % where)
			elif vals.size() != n:
				errors.append("%s: values must give all %d positions a value" % [where, n])
			elif seen.size() != n:
				errors.append("%s: two positions publish the same value" % where)
	probe.free()


## Every item's footprint must stay clear of the others on its panel.
func _validate_overlaps() -> void:
	for i in rows.size():
		for j in range(i + 1, rows.size()):
			var a := rows[i]
			var b := rows[j]
			if a.get("panel") != b.get("panel") or not TYPES.has(a.get("type", "")) or not TYPES.has(b.get("type", "")):
				continue
			var d := Vector2(float(a.get("x_mm", "0")) - float(b.get("x_mm", "0")), float(a.get("y_mm", "0")) - float(b.get("y_mm", "0")))
			var room := footprint_mm(a) + footprint_mm(b)
			if absf(d.x) < room.x and absf(d.y) < room.y:
				errors.append("row %d (%s) overlaps row %d (%s)" % [a.get("_line", 0), a.get("id", "?"), b.get("_line", 0), b.get("id", "?")])


## Half size of a row's footprint on the panel, mm.
static func footprint_mm(r: Dictionary) -> Vector2:
	var half: Vector2 = TYPES[r["type"]]["half_mm"]
	var s := str(parse_params(r.get("params", "")).get("scale", "1"))
	return half * (float(s) if s.is_valid_float() else 1.0)


static func _has_property(node: Object, prop: String) -> bool:
	for p in node.get_property_list():
		if p["name"] == prop:
			return true
	return false


static func parse_params(text: String) -> Dictionary:
	var out := {}
	for kv in text.split(";", false):
		var eq := kv.find("=")
		if eq > 0:
			out[kv.substr(0, eq).strip_edges()] = kv.substr(eq + 1).strip_edges()
	return out


## Why [param text] can't set [param prop] on [param node], or "".
static func coerce_error(node: Object, prop: String, text: String) -> String:
	match typeof(node.get(prop)):
		TYPE_BOOL:
			if not text.to_lower() in ["1", "0", "true", "false", "yes", "no", "on", "off"]:
				return "%s=%s is not a bool" % [prop, text]
		TYPE_INT:
			if not text.is_valid_int():
				return "%s=%s is not an integer" % [prop, text]
		TYPE_FLOAT:
			if not text.is_valid_float():
				return "%s=%s is not a number" % [prop, text]
		TYPE_COLOR:
			if not Color.html_is_valid(text):
				return "%s=%s is not a colour" % [prop, text]
		TYPE_PACKED_INT32_ARRAY:
			for s in text.split("|", false):
				if not s.is_valid_int():
					return "%s=%s is not a list of integers" % [prop, text]
	return ""


static func coerce(node: Object, prop: String, text: String) -> Variant:
	match typeof(node.get(prop)):
		TYPE_BOOL: return text.to_lower() in ["1", "true", "yes", "on"]
		TYPE_INT: return int(text)
		TYPE_FLOAT: return float(text)
		TYPE_PACKED_STRING_ARRAY: return PackedStringArray(text.split("|"))
		TYPE_PACKED_INT32_ARRAY:
			var a := PackedInt32Array()
			for s in text.split("|", false):
				a.append(int(s))
			return a
		TYPE_PACKED_FLOAT64_ARRAY:
			var f := PackedFloat64Array()
			for s in text.split("|", false):
				f.append(float(s))
			return f
		TYPE_COLOR: return Color(text)
	return text


## Build every row onto its panel; returns id -> node. Rows with an unknown
## panel or type are left out (validate() reports them).
func build(cabin: Cabin) -> Dictionary:
	var made := {}
	var banks := {}
	for r in rows:
		var panel := cabin.panel_node(r.get("panel", ""))
		if panel == null or not TYPES.has(r.get("type", "")):
			continue
		var node: Node3D = load(TYPES[r["type"]]["scene"]).instantiate()
		node.name = r["id"]
		node.set("channel", r["channel"])
		if _has_property(node, "label"):
			node.set("label", r["label"])
		if _has_property(node, "publish_bool"):
			node.set("publish_bool", channel_type(r["channel"]) == "bool")
		var params := parse_params(r["params"])
		for k: String in params:
			if k == "scale":
				node.scale = Vector3.ONE * float(params[k])
			elif k not in ["caption", "bank"] and _has_property(node, k):
				node.set(k, coerce(node, k, params[k]))
		var bank := str(params.get("bank", ""))
		var depth := 0.0
		if r["panel"] == "MDC1" and r["type"] == "toggle" and BANKS.has(bank):
			depth = BANKS[bank].depth
			if not banks.has(bank):
				banks[bank] = []
			banks[bank].append(node)
		node.position = Vector3(float(r["x_mm"]), float(r["y_mm"]), depth) / 1000.0
		node.rotation.z = deg_to_rad(float(r["rot_deg"]))
		node.set_meta("row", r)
		panel.add_child(node)
		_letter(panel, node, r, params)
		made[r["id"]] = node
	var mdc1 := cabin.panel_node("MDC1")
	for key: String in banks:
		_switch_bank(mdc1, key, banks[key])
	if mdc1:
		heading(mdc1, "Detection", "EMERGENCY DETECTION", Vector2(202, 236), 132, 1, 4.5)
		heading(mdc1, "Attitude", "STABILIZATION & CONTROL", Vector2(-201, 60), 138, 1, 4.1)
		heading(mdc1, "Gimbal", "GIMBAL POSITION", Vector2(-200, -91), 138, 1, 4.3)
	return made


## A title straddled by lines with short downward strokes at each end.
## The four strokes share one mesh. Distances from the panel datum in mm.
static func heading(panel: Node3D, key: String, text: String, centre_mm: Vector2, width_mm: float,
		depth_mm: float = 1.0, height_mm: float = 5.0) -> Label3D:
	var at := Vector3(centre_mm.x, centre_mm.y, depth_mm) * 0.001
	var title := _text(panel, key, text, at, height_mm * 0.001, CabinMaterials.lettering_colour())
	title.set_meta("lettering_role", "group_heading")
	var gap := title.font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, title.font_size).x * title.pixel_size / 2 + 0.004
	var edge := width_mm * 0.0005
	if edge > gap + 0.003:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			for rect: Rect2 in [Rect2(side * gap, 0, side * (edge - gap), 0.001),
					Rect2(side * edge, 0, -side * 0.001, -0.005)]:
				var quad := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
				for index in [0, 1, 2, 0, 2, 3]:
					var p: Vector2 = quad[index]
					st.add_vertex(Vector3(p.x, p.y, 0))
		var rule := MeshInstance3D.new()
		rule.name = "Rules"
		rule.mesh = st.commit()
		rule.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.albedo_color = title.modulate
		rule.material_override = ink
		title.add_child(rule)
	return title


## Each bank owns its shared heading. A thin dark gasket and a raised face
## step out to meet the bushings. No additional hit areas or Bus writers.
func _switch_bank(panel: Node3D, key: String, switches: Array) -> void:
	var spec: Dictionary = BANKS[key]
	var bounds := AABB(switches[0].position, Vector3.ZERO)
	for sw: Node3D in switches:
		bounds = bounds.expand(sw.position)
	var centre := bounds.get_center() * 1000.0
	var wide: float = bounds.size.x * 1000.0 + spec.margin * 2
	var thrust := key == "Thrust"
	var high := 62.0 if thrust else 80.0
	for gasket in [true, false]:
		var plate := MeshInstance3D.new()
		plate.name = key + ("Gasket" if gasket else "Face")
		var mesh := BoxMesh.new()
		var inset := 0.0 if gasket else 3.0
		var z := 1.6 if gasket else centre.z
		mesh.size = Vector3(wide - inset, high - inset, z) * 0.001
		plate.mesh = mesh
		plate.position = Vector3(centre.x, centre.y + (0.0 if thrust else 9.0), z / 2.0) * 0.001
		plate.material_override = CabinMaterials.get_material("panel_edge" if gasket else "panel_face")
		panel.add_child(plate)
	if thrust:
		# Keep the mode legends in the clear strip between the covers.
		heading(panel, key + "Title", spec.title, Vector2(centre.x, centre.y + 22), 44, centre.z + 1, 3.8)
		for mode in [["NORMAL", 9], ["OFF", -15]]:
			_text(panel, key + mode[0], mode[0], (centre + Vector3(0, mode[1], 1)) * 0.001,
				0.0038, CabinMaterials.lettering_colour())
	else:
		heading(panel, key + "Title", spec.title, Vector2(centre.x, centre.y + 43), wide - 16, centre.z + 1, 4.6)


## Only the printed caption is abbreviated. The full CSV label stays on
## each switch and its row for inspection, guidance and checklists.
func _letter(panel: Node3D, node: Node3D, r: Dictionary, params: Dictionary) -> void:
	var at := node.position
	var mm := 0.001
	var aux := CmCabin.AUX.has(r["panel"])
	var cm := aux or CmCabin.PANELS.has(r["panel"])
	var caption := str(params.get("caption", r["label"])).replace("|", "\n")
	match r["type"]:
		"breaker":
			_caption(panel, r, caption, at + Vector3(0, -14, 1) * mm, 32 * mm, VERTICAL_ALIGNMENT_TOP)
		"dsky", "deda", "gauge", "strip", "flag", "aot":
			return # These instruments carry their own legends.
		"lamp":
			var engine := str(r["id"]).begins_with("P1_LV_ENG_")
			var ink := caption if params.has("caption") else caption.replace(" ", "\n")
			var lens := _text(node, "Legend", ink, Vector3(0, 0, 0.0095),
				0.006 if engine else LEGEND_HEIGHT, Color(0.1, 0.08, 0.06))
			lens.shaded = true
		"toggle":
			if params.get("bank") == "Thrust":
				var side := -1.0 if caption == "A" else 1.0
				_text(panel, r["id"] + "Caption", caption, at + Vector3(27 * side, 0, 1) * mm,
					0.007, CabinMaterials.lettering_colour())
				return
			var top := Vector3(0, 27 if cm else 28, 1)
			var offset := 20 if cm else 16
			var key: String = r["panel"]
			if key in ["MDC5", "MDC8"]:
				top.y = 27
				offset = 21
			elif aux:
				top.y = 23
				offset = 17
			elif r["panel"] == "MDC1":
				top.y = 31 if at.y > 0.15 else 25
				offset = 18
			elif r["panel"] == "P3" and at.y > 0.03:
				top.y = 24
			elif r["id"] == "LEB_OPTICS_MODE":
				top = Vector3(-13, 22, 1)
			# On the inclined console a raised bat points above the
			# top detent from the crew's line of sight. Stagger the
			# captions towards the centre of the corresponding couch.
			var inboard := 1 if at.x < 0 else -1
			if key in ["MDC15", "MDC16"]:
				top.x = 13 if key == "MDC15" else -13
			elif key == "MDC1" and at.y > 0.15:
				top.x = inboard * 15
				offset = 21
			elif key == "MDC1" and at.y > 0.0:
				top.x = inboard * 12
			elif key == "MDC2" and at.y > 0.0:
				top.x = inboard * (16 if r.id == "P2_UP_TLM_CM" else 11)
			elif key == "MDC3" and at.y > 0.0:
				top.y = 32
			_caption(panel, r, caption, at + top * mm, 45 * mm, VERTICAL_ALIGNMENT_BOTTOM)
			var labels: PackedStringArray = node.get("labels")
			var n: int = node.get("positions")
			# Offset the detent towards the eye when parallax would put
			# the tip of a raised/lowered lever over its lettering.
			var upper := 0.0
			var lower := 0.0
			# Viewed from the corresponding couch, a raised handle on
			# the canted wings projects outboard across the detent text.
			if key in ["MDC5", "MDC8", "MDC7", "MDC4"]:
				upper = -14 if key in ["MDC7", "MDC8"] else 14
				lower = upper
			elif key in ["MDC15", "MDC16"]:
				upper = top.x
			elif key == "MDC13":
				upper = -13
			elif key == "MDC10" and at.y > 0:
				upper = inboard * 12
			elif cm and not aux:
				upper = inboard * 11 if at.y > 0.01 else 0.0
				if key in ["MDC1", "MDC2", "MDC3"]:
					upper = inboard * 13
				lower = inboard * 11 if at.y < -0.025 else 0.0
			_legend(panel, r, 0, labels[n - 1], at + Vector3(upper, 15 if r["id"] == "LEB_OPTICS_MODE" else offset, 1) * mm)
			_legend(panel, r, 1, labels[0], at + Vector3(lower, -offset, 1) * mm)
			if n == 3 and not labels[1].is_empty():
				if aux:
					var left: bool = key in ["MDC7", "MDC8"] or (key == "MDC13" and r.id != "P13_LIGHT")
					var x := -21 if left else 21
					_legend(panel, r, 2, labels[1], at + Vector3(x, 0, 1) * mm)
				else:
					var mid := _legend(panel, r, 2, labels[1], at + Vector3(12, 0, 1) * mm)
					mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		"rotary":
			_caption(panel, r, caption, at + Vector3(0, -22 if cm else -25, 1) * mm, 50 * mm, VERTICAL_ALIGNMENT_TOP)
			var labels: PackedStringArray = node.get("labels")
			for i in int(node.get("positions")):
				var a := deg_to_rad(float(node.get("start_angle_deg")) + float(node.get("detent_deg")) * i)
				_legend(panel, r, i, labels[i], at + Vector3(sin(a), cos(a), 0) * (30 if cm else 26) * mm + Vector3(0, 0, mm))
		"pushbutton":
			_caption(panel, r, caption, at + Vector3(0, -16 if cm else -15, 1) * mm, 45 * mm, VERTICAL_ALIGNMENT_TOP)
		"fdai":
			_caption(panel, r, caption, at + Vector3(0, (-57 if cm else -58) * node.scale.x, 1) * mm, 100 * mm, VERTICAL_ALIGNMENT_TOP)
		_:
			_caption(panel, r, caption, at + Vector3(0, -12, 1) * mm, 50 * mm, VERTICAL_ALIGNMENT_TOP)


func _caption(panel: Node3D, r: Dictionary, caption: String, at: Vector3, width: float, valign: VerticalAlignment) -> void:
	if caption.is_empty():
		return
	var l := _text(panel, r["id"] + "Caption", caption, at, CAPTION_HEIGHT, CabinMaterials.lettering_colour())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = width / l.pixel_size
	l.vertical_alignment = valign
	l.set_meta("lettering_role", "panel_caption")


func _legend(panel: Node3D, r: Dictionary, i: int, text: String, at: Vector3) -> Label3D:
	var l := _text(panel, "%sPosition%d" % [r["id"], i], text, at, LEGEND_HEIGHT, CabinMaterials.lettering_colour())
	l.set_meta("lettering_role", "position_legend")
	return l


## Lettering [param height] m tall (capital height, roughly). Unshaded: the
## CM's panel legends are lit from behind.
static func _text(parent: Node3D, node_name: String, text: String, at: Vector3, height: float, colour: Color) -> Label3D:
	var l := Label3D.new()
	l.name = node_name
	l.text = text
	l.font = ThemeDB.fallback_font
	l.font_size = 64
	l.pixel_size = height / 45.0
	l.outline_size = 0
	l.modulate = colour
	l.shaded = false
	l.double_sided = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = at
	parent.add_child(l)
	return l
