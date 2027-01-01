## Two-state flag (e.g. the OFF or barber-pole flag in an instrument).
## Shows the flag when the channel is truthy, or falsy if [member inverted].
## Taken from gemini-capsule at 40e449c (README.md lists the port).
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")

@export var channel: String = ""
@export var inverted: bool = false
@export var threshold: float = 0.5

var shown: bool = false

@onready var _flag: Node3D = $Flag


func _ready() -> void:
	if Hardware.installed(self):
		_fit_cm_talkback()
	if channel != "":
		Bus.subscribe(channel, _on_value)
	_update()


## Fuel cell contactor talkback. The gray shutter masks a striped
## background when connected. It remains legible without lamp power.
func _fit_cm_talkback() -> void:
	var bezel := Hardware.new()
	bezel.block(Vector3(0, 0, 1), Vector3(24, 16, 2), Hardware.STEEL, 0.7)
	bezel.block(Vector3(0, 0, 2), Vector3(23, 15, 0.4), Hardware.DARK)
	for x in [-6.9, -2.3, 2.3, 6.9]:
		bezel.block(Vector3(x, 0, 2.3), Vector3(2, 14, 0.15), Hardware.IVORY, 0, PI / 6)
	for side in [-1, 1]:
		bezel.block(Vector3(0, side * 6.5, 2.7), Vector3(24, 3, 2), Hardware.DARK, 0.4)
		bezel.block(Vector3(side * 10.5, 0, 2.7), Vector3(3, 10, 2), Hardware.DARK, 0.4)
	bezel.mount(self, "ContactorBezel", true)
	var shutter := Hardware.new()
	shutter.block(Vector3(0, 0, 2.6), Vector3(18.4, 10.4, 0.4), Hardware.ALLOY)
	shutter.fit($Flag, "ContactorShutter")


func _on_value(v: Variant) -> void:
	var truthy := bool(v) if v is bool else float(v) > threshold
	shown = truthy != inverted
	_update()


func _update() -> void:
	if _flag:
		_flag.visible = shown
