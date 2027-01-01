## Integral panel lighting shared by Columbia and Eagle. The bus allocation, voltage response
## and colours are estimates. A centre or lower-bay panel can use either
## branch. ORDEAL, caution lights and both DSKYs have independent drives.
extends RefCounted

const Power := preload("res://src/systems/eps.gd")
const Strip := preload("res://scenes/instruments/cm_resource_strip.gd")
const SCALE_INK := preload("res://src/cabin/cm_scale_ink.gdshader")
const CHANNELS := ["ctl.cabin.integral", "eps.bus_a_v", "eps.bus_b_v", "ctl.eps.cb_ac1", "ctl.eps.cb_ac2"]
const LM_CHANNELS := ["ctl.lm.lights.panel", "lm.sys.powered", "lm.eps.bus_v"]
const LEFT := ["MDC1", "MDC7", "MDC8", "MDC9", "MDC15"]
const RIGHT := ["MDC3", "MDC4", "MDC5", "MDC6", "MDC16"]
const COLOURS := [Color.WHITE, Color("ce8447"), Color("f9d5a2"), Color("fff2d6")]

var _feed: int
var _channels: Array
var _labels: Array[Label3D] = []
var _inks: Array[StandardMaterial3D] = []
var _balls: Array[ShaderMaterial] = []
var _scales := ShaderMaterial.new()
var _plain := StandardMaterial3D.new()
var _active := false
var _colour := Color.TRANSPARENT


static func install(cabin: Cabin) -> void:
	if cabin is LmCabin:
		var lm = new()
		for key in cabin.panels():
			lm._connect_panel(cabin.panel_node(key))
		lm._start(cabin, 0)
		return
	var circuits := [new(), new(), new()]
	for key: String in cabin.panels():
		if key == "MDC13":
			continue
		var branch := 1 if key in LEFT else (2 if key in RIGHT else 0)
		circuits[branch]._connect_panel(cabin.panel_node(key))
	for i in circuits.size():
		circuits[i]._start(cabin, i)


func _connect_panel(panel: Node3D) -> void:
	# Only printed legends. Live digits, alarm lenses and moving lamp
	# legends must retain their own colour during dimming or power loss.
	for label: Label3D in panel.find_children("*", "Label3D", true, false):
		var parent := label.get_parent()
		if not (parent == panel or label.has_meta("lettering_role") or parent is Strip or
				parent.name == &"Numerals" or label.name == &"FaceCaption" or
				label.name.begins_with("Graduation") or label.name.begins_with("Roll") or
				label.name.begins_with("Percent") or label.name.begins_with("Strength")):
			continue
		_labels.append(label)
		label.set_meta("integral", self)
		var rule := label.get_node_or_null("Rules") as MeshInstance3D
		if rule:
			# The raised heading bars originally had no normals. Provide
			# them so the white paint takes light when switched off.
			var st := SurfaceTool.new()
			st.create_from(rule.mesh, 0)
			st.generate_normals()
			rule.mesh = st.commit()
			rule.material_override = _plain
	for node in panel.get_children():
		var row: Dictionary = node.get_meta("row", {})
		match row.get("type", ""):
			"gauge":
				node.get_node("ScaleMarks").material_override = _plain
				node.get_node("Needle/Mesh").material_override = _plain
			"fdai":
				node.get_node("Bezel").material_override = _scales
				_balls.append(node.get_node("Ball").material_override)
			"strip":
				node.get_node("ResourceBezel").material_override = _scales
				node.get_node("ResourcePointer").material_override = _scales
			"numeric":
				if node.has_node("MeterScale"):
					node.get_node("MeterScale").material_override = _scales
				if node.has_node("GpiScale"):
					node.get_node("GpiScale").material_override = _scales


func _start(cabin: Cabin, branch: int) -> void:
	_feed = branch
	_channels = LM_CHANNELS if cabin is LmCabin else CHANNELS
	_scales.shader = SCALE_INK
	_plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	_inks.append(_plain)
	for channel in _channels:
		Bus.subscribe(channel, _refresh)
	cabin.tree_exiting.connect(_stop, CONNECT_ONE_SHOT)
	_refresh(null)


func _stop() -> void:
	for channel in _channels:
		Bus.unsubscribe(channel, _refresh)


## The glyph batches are built after _ready. Each material belongs to
## one circuit, including both cached faces of a pressure/quantity scale.
func add_ink(ink: StandardMaterial3D) -> void:
	_inks.append(ink)
	_apply(ink)


func _apply(ink: StandardMaterial3D) -> void:
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if _active else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	ink.albedo_color = _colour


func _refresh(_change: Variant) -> void:
	if _channels == LM_CHANNELS:
		var volts := float(Bus.get_value("lm.eps.bus_v", 0.0)) if Bus.get_value("lm.sys.powered", false) else 0.0
		_illuminate(int(Bus.get_value("ctl.lm.lights.panel", 2)), smoothstep(20.0, 28.0, volts))
		return
	var detent := clampi(int(Bus.get_value("ctl.cabin.integral", 2)), 0, 3)
	var a := float(Bus.get_value("eps.bus_a_v", 28.0)) if _feed != 2 and Power.ac_feed(1) else 0.0
	var b := float(Bus.get_value("eps.bus_b_v", 28.0)) if _feed != 1 and Power.ac_feed(2) else 0.0
	var volts := maxf(a, b)
	# Quantize only the display response. Do not rebuild hundreds of
	# labels for small fluctuations in the simulated bus voltage.
	var gain := snappedf(smoothstep(Power.BROWNOUT_V, 28.0, volts), 0.025)
	_illuminate(detent, gain)


func _illuminate(detent: int, gain: float) -> void:
	detent = clampi(detent, 0, 3)
	var lit := detent > 0 and gain > 0.0
	var tint := CabinMaterials.lettering_colour()
	if lit:
		tint = Color("855638").lerp(COLOURS[detent], gain)
	if _active == lit and _colour == tint:
		return
	_active = lit
	_colour = tint
	for label in _labels:
		label.shaded = not lit
		label.modulate = tint
	for ink in _inks:
		_apply(ink)
	for sphere in _balls:
		sphere.set_shader_parameter("integral_ink", tint if lit else Color.BLACK)
	_scales.set_shader_parameter("powered", lit)
	_scales.set_shader_parameter("ink", tint)
