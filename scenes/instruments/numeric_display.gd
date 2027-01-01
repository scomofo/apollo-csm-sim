## Numeric readout (drum counter or digital) bound to a bus channel with a
## named unit conversion and printf format. Blank when unpowered.
## Taken from gemini-capsule at 40e449c (README.md lists the port).
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const LmMeter := preload("res://scenes/instruments/lm_meter.gd")
const GPI_TRAVEL_MM := 18.0

@export var channel: String = ""
@export var converter: String = "none"
@export var format: String = "%5.0f"
@export var power_channel: String = ""
@export var power_min_volts: float = 20.0
@export var valid_channel: String = ""
@export var blank_text: String = "-----"

var value: float = 0.0
var _powered: bool = true
var _valid: bool = true
var _lm_meter: LmMeter
var _gpi_pointer: MeshInstance3D

@onready var _label: Label3D = $Label


func _ready() -> void:
	if Hardware.installed(self):
		Hardware.readout($Window, _label)
		if get_meta("row").panel == "MDC1" and channel in ["sps.gpi_p_deg", "sps.gpi_y_deg"]:
			_build_gpi_scale()
		elif Hardware.in_eagle(self) and channel in ["lm.dps.throttle_pct", "lm.rr.signal"]:
			_lm_meter = LmMeter.new()
			_lm_meter.build(self, channel == "lm.dps.throttle_pct")
	if channel != "":
		Bus.subscribe(channel, _on_value)
	if power_channel != "":
		Bus.subscribe(power_channel, _on_power)
	if valid_channel != "":
		_valid = false
		Bus.subscribe(valid_channel, _on_valid)
	_update()


## Gimbal position proxy for the two MDC1 readouts. This estimated scale
## spans the simulated SPS stops (Scs.GIMBAL_MAX = ±4.5°) in half-degree
## increments. Its moving index uses the same servo reading as the digits.
func _build_gpi_scale() -> void:
	var scale_face := Hardware.new()
	scale_face.block(Vector3(0, 12, 2), Vector3(50, 7, 4), Hardware.ENAMEL, 0.5)
	scale_face.block(Vector3(0, 12, 4.1), Vector3(48, 6, 0.4), Hardware.DARK)
	for i in range(-9, 10):
		var length := 4.6 if i == 0 or absi(i) == 9 else 3.2 if i % 2 == 0 else 1.8
		scale_face.block(Vector3(i * GPI_TRAVEL_MM / 9, 12, 4.5),
			Vector3(0.7, length, 0.25), Hardware.IVORY)
	for side in [-1, 1]:
		scale_face.block(Vector3(side * 22, 12, 4.5), Vector3(3.3, 0.75, 0.25), Hardware.IVORY)
	scale_face.block(Vector3(22, 12, 4.6), Vector3(0.75, 3.3, 0.25), Hardware.IVORY)
	scale_face.mount(self, "GpiScale", true)
	var index_mark := Hardware.new()
	index_mark.block(Vector3.ZERO, Vector3(1.6, 5.8, 1.1), Color("ffb43d"), 0.3)
	_gpi_pointer = index_mark.mount(self, "GpiPointer", true)
	_gpi_pointer.position = Vector3(0, 0.012, 0.0054)


func _on_value(v: Variant) -> void:
	value = Units.convert(float(v), converter) if v != null else 0.0
	_update()


func _on_power(v: Variant) -> void:
	_powered = float(v) >= power_min_volts
	_update()


func text() -> String:
	return (format % value) if _powered and _valid else blank_text


func _on_valid(v: Variant) -> void:
	_valid = bool(v)
	_update()


func _update() -> void:
	if _label:
		_label.text = text()
	if _lm_meter:
		_lm_meter.indicate(value, _powered and _valid)
	if _gpi_pointer:
		_gpi_pointer.visible = _powered and _valid
		_gpi_pointer.position.x = clampf(deg_to_rad(value) / Scs.GIMBAL_MAX, -1.0, 1.0) * GPI_TRAVEL_MM * 0.001
