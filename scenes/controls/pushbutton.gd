## Pushbutton, momentary (true while held) or latching (toggles on each
## press). Publishes bool. Optional integral lamp lit from lamp_channel.
## Adapted from gemini-capsule at 40e449c (README.md lists the port): it
## starts from the value the Bus already holds instead of publishing its own.
extends ControlBase

const Hardware := preload("res://scenes/controls/cm_hardware.gd")

## Emitted on every press (after the value and bus update).
signal activated

@export var latching: bool = false
@export var lamp_channel: String = ""
@export var lamp_colour: Color = Color(1.0, 0.85, 0.3)

var cm_key := false
var pressed: bool = false
var value: bool = false

@onready var _cap: Node3D = $Cap
var _cap_rest_z: float = 0.0
var _lamp_mat: StandardMaterial3D


func _ready() -> void:
	super()
	_cap_rest_z = _cap.position.z
	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.albedo_color = lamp_colour.darkened(0.7)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = lamp_colour
	_lamp_mat.emission_energy_multiplier = 0.0
	$Cap/Mesh.material_override = _lamp_mat
	if Hardware.installed(self) or cm_key:
		Hardware.chamfer($Bezel, 1.1)
		Hardware.chamfer($Cap/Mesh, 1.6)
		_lamp_mat.roughness = 0.52
		_lamp_mat.metallic_specular = 0.2
		if lamp_channel.is_empty():
			_lamp_mat.albedo_color = Color("434747") if cm_key else Color("b8b5aa")
	if Hardware.in_eagle(self) and channel in ["ctl.lm.abort", "ctl.lm.stage", "ctl.lm.eng_stop"]:
		_lamp_mat.albedo_color = Hardware.SAFETY
	if Hardware.in_eagle(self) and channel == "ctl.lm.eng_start":
		_lamp_mat.albedo_color = Color("79b895")
	if lamp_channel != "":
		Bus.subscribe(lamp_channel, _on_lamp)
	if channel != "" and Bus.has_channel(channel):
		value = bool(Bus.get_value(channel))
	elif channel != "":
		Bus.set_value(channel, value)


func _touch_direction(v_local: Vector3) -> int:
	return -1 if v_local.z < 0.0 else 0   # only pushing into the panel presses


func actuate(_dir: int) -> void:
	press()


func press() -> void:
	if pressed:
		return
	pressed = true
	_cap.position.z = _cap_rest_z - 0.003
	handle_moved.emit()
	value = (not value) if latching else true
	_publish()
	activated.emit()


func release() -> void:
	if not pressed:
		return
	pressed = false
	_cap.position.z = _cap_rest_z
	handle_moved.emit()
	if not latching:
		value = false
		_publish()


func _publish() -> void:
	if channel != "":
		Bus.set_value(channel, value)


func _on_lamp(v: Variant) -> void:
	var lit := bool(v)
	_lamp_mat.emission_energy_multiplier = 3.0 if lit else 0.0
	_lamp_mat.albedo_color = lamp_colour if lit else lamp_colour.darkened(0.7)
