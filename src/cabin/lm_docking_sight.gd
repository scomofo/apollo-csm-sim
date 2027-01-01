## Removable overhead alignment sight in LM axes, relative to the drogue.
## The collimated marks are fixed to Eagle. The optional training strip
## reads docking geometry, independent of rendezvous radar measurements.
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const Hull := preload("res://src/presentation/csm_hull.gd")
const EYE := Vector3(-1.50, -Hull.TARGET.y, Hull.TARGET.z)
const MOUNT := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
const RANGE_M := 2.0 * Units.NMI
const FRAME := Color("424649")
const METAL := Color("9a9d97")
const DARK := Color("14181a")
const AMBER := Color("ffbd6a")
const GREEN := Color("a2f5bf")
var optics: ShaderMaterial
var strip: Node3D
var gap: Label3D
var closure: Label3D
var cue: Label3D


static func installed() -> bool:
	return Bus.get_value("dock.state", "") == "free" and Bus.get_value("lm.dyn.config", "") == "lm_ascent" \
		and not Bus.get_value("lm.dyn.landed", false) and float(Bus.get_value("dock.range_m", INF)) <= RANGE_M


## Port position and velocity are the LM relative to Columbia, in
## Columbia's body axes. Reverse them and express them in Eagle's axes.
static func geometry() -> Dictionary:
	if not Bus.has_channel("dock.rel_pos") or not Bus.has_channel("dock.rel_vel"):
		return {}
	var csm: Quaternion = Bus.get_value("dyn.att_q", Quaternion.IDENTITY)
	var lm: Quaternion = Bus.get_value("lm.dyn.att_q", Quaternion.IDENTITY)
	var rotate := Basis(lm.inverse() * csm)
	var p: Vector3 = -(rotate * (Bus.get_value("dock.rel_pos") as Vector3))
	var v: Vector3 = -(rotate * (Bus.get_value("dock.rel_vel") as Vector3))
	var omega: Vector3 = rotate * (Bus.get_value("dyn.omega", Vector3.ZERO) as Vector3) \
		- (Bus.get_value("lm.dyn.omega", Vector3.ZERO) as Vector3)
	var limits := Docking.params()
	var state := "ALIGNED"
	if p.x < 0.0 or float(Bus.get_value("dock.misalign_deg", 180.0)) > float(limits["misalign_max_deg"]):
		state = "ALIGN"
	elif Vector2(p.y, p.z).length() > float(limits["lateral_miss_max_m"]):
		state = "OFFSET"
	elif Vector2(v.y, v.z).length() > float(limits["lateral_speed_max_mps"]):
		state = "DRIFT"
	elif rad_to_deg(omega.length()) > float(limits["rate_max_dps"]):
		state = "ROTATE"
	elif -v.x > float(limits["closing_max_mps"]):
		state = "SLOW"
	elif v.x > 0.001:
		state = "OPENING"
	return {"gap_m": p.x, "closing_mps": -v.x, "offset": Vector2(p.y, p.z), "cue": state}


func _init() -> void:
	name = "DockingSight"
	transform = Transform3D(MOUNT, EYE + Vector3.RIGHT * 0.338)
	hide()


func _build() -> void:
	var ring := Hardware.new()
	ring.turned([[111, -8], [114, -6, METAL], [114, 5, FRAME], [111, 9, METAL],
		[102, 9, FRAME], [99, 6, DARK], [99, -7, DARK], [111, -8, FRAME]], 72, Vector2.ZERO, false)
	for i in 12:
		var angle := TAU * i / 12.0
		var at := Vector2.from_angle(angle) * 106.0
		if i % 3 == 0:
			ring.stroke(Vector3(at.x, at.y, 9.4), Vector2(9, 1.8), Color.WHITE, angle)
		else:
			ring.screw(Vector3(at.x, at.y, 9.0), angle)
	# Standoff brackets attach to the two jambs, below the glass.
	for sign_y: int in [-1, 1]:
		var y := 181.0 * sign_y
		var depth := 44.0 if sign_y < 0 else 116.0
		ring.block(Vector3(y, 0, -depth * 0.5), Vector3(21, 42, depth), METAL, 2)
		ring.block(Vector3(146 * sign_y, 0, -1), Vector3(89, 33, 11), FRAME, 3)
		ring.block(Vector3(y, 0, 5), Vector3(27, 39, 7), DARK, 2)
		for side in [-1, 1]:
			ring.screw(Vector3(y, 11 * side, 9), side * 1.2)
	ring.mount(self, "CombinerRing", true)
	var lens := MeshInstance3D.new()
	lens.name = "Collimator"
	var plate := QuadMesh.new()
	plate.size = Vector2.ONE * 0.200
	lens.mesh = plate
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	optics = ShaderMaterial.new()
	optics.shader = preload("res://src/presentation/shaders/lm_coas.gdshader")
	lens.material_override = optics
	add_child(lens)
	strip = Node3D.new()
	strip.name = "Training"
	add_child(strip)
	var bezel := Hardware.new()
	bezel.block(Vector3(0, -120, -4), Vector3(70, 30, 10), FRAME, 2)
	bezel.block(Vector3(0, -144, 1), Vector3(270, 52, 16), FRAME, 4)
	bezel.block(Vector3(0, -144, 10), Vector3(253, 43, 3), DARK, 1)
	for side in [-1, 1]:
		bezel.screw(Vector3(130 * side, -144, 10), 0.7 * side)
		bezel.stroke(Vector3(44 * side, -144, 12), Vector2(1, 35), METAL)
	bezel.mount(strip, "AlignmentCase", true)
	_label(-84, -135, "GAP    M", 0.009)
	_label(0, -135, "PORT  AXIS", 0.009)
	_label(84, -135, "CLOSE   M/S", 0.009)
	gap = _label(-84, -153, "", 0.015)
	cue = _label(0, -153, "", 0.014)
	closure = _label(84, -153, "", 0.015)


func _label(x: float, y: float, caption: String, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = caption
	label.position = Vector3(x, y, 13) * 0.001
	label.font_size = 48
	label.pixel_size = height / 48.0
	label.modulate = Color("dfded1")
	label.outline_size = 0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.add_child(label)
	return label


func refresh() -> void:
	visible = installed()
	if not visible:
		return
	if optics == null:
		_build()
	var power: bool = Bus.get_value("lm.sys.powered", false) and float(Bus.get_value("lm.eps.bus_v", 0.0)) >= 20.0
	var level := clampi(int(Bus.get_value("ctl.lm.lights.panel", 2)), 0, 3)
	optics.set_shader_parameter("intensity", [0.0, 0.43, 0.77, 1.0][level] if power else 0.0)
	strip.visible = power and not Bus.get_value("present.comfort.authentic", false) and float(Bus.get_value("dock.range_m", INF)) < 100.0
	if strip.visible:
		var data := geometry()
		if data.is_empty():
			strip.hide()
			return
		gap.text = "%.2f" % data.gap_m if data.gap_m >= 0.0 else "—"
		closure.text = "0.00" if absf(data.closing_mps) < 0.005 else "%+.2f" % data.closing_mps
		cue.text = data.cue
		cue.modulate = GREEN if data.cue == "ALIGNED" else AMBER
