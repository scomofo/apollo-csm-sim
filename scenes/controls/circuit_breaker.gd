## Push-pull circuit breaker. Pushed in = closed (bool true on the channel);
## pulled out = open, exposing the white band. Push (finger into the panel
## or wheel-down) closes, pull (wheel-up) opens, click toggles.
## Adapted from gemini-capsule at 40e449c (README.md lists the port): its
## "overhead" face style, drawn for Gemini's SC-4 overhead panel, is left out.
extends ControlBase

const Hardware := preload("res://scenes/controls/cm_hardware.gd")

@export var rated_amps: float = 5.0
@export var initial_closed: bool = true

var closed: bool = true:
	set = set_closed

@onready var _stem: Node3D = $Stem


func _ready() -> void:
	super()
	if Hardware.installed(self):
		_fit_cm_breaker()
	set_closed(bool(Bus.get_value(channel, initial_closed)))
	if channel != "":
		Bus.subscribe(channel, _on_circuit_changed)


## The hex nut hides the white insulator until the cap is pulled 6 mm.
func _fit_cm_breaker() -> void:
	var collar := Hardware.new()
	collar.turned([[9, 0], [9, 1.6, Hardware.DARK], [8.5, 2, Hardware.STEEL]], 18)
	collar.turned([[8.3, 2], [8.3, 4, Hardware.ALLOY], [7.5, 4.6, Hardware.STEEL]], 6)
	collar.turned([[6.2, 4.6], [5.9, 4.9, Hardware.DARK]], 18)
	collar.fit($Collar, "BreakerNut")
	var stem := Hardware.new()
	stem.turned([[4.4, -6], [4.4, 1, Hardware.IVORY], [5.6, 1, Hardware.DARK],
		[6.2, 1.6, Hardware.ENAMEL], [6.2, 5, Hardware.DARK],
		[5.6, 5.7, Hardware.ENAMEL], [4.4, 5.7, Hardware.DARK]], 20)
	stem.fit($Stem/Mesh, "BreakerHandle")


func _on_circuit_changed(value: Variant) -> void:
	# Automatic trips and sparse checkpoint restores move the physical handle.
	# Bus suppresses equal writes, so set_closed does not recurse indefinitely.
	set_closed(bool(value))


func set_closed(value: bool) -> void:
	closed = value
	if _stem:
		_stem.position.z = 0.004 if closed else 0.010
		handle_moved.emit()
	if channel != "":
		Bus.set_value(channel, closed)


func _touch_direction(v_local: Vector3) -> int:
	return -1 if v_local.z < 0.0 else 1


func actuate(dir: int) -> void:
	match dir:
		-1: set_closed(true)
		1: set_closed(false)
		_: set_closed(not closed)
