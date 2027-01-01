## Supplemental LM scales. Both are visual proxies driven by their existing
## readout's converted value. New instruments do not write to the Bus.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const MARK := Color("ffb43d")
var _index: MeshInstance3D
var _start: Vector3
var _travel: Vector3
var _full_scale: float


func build(readout: Node3D, thrust: bool) -> void:
	var face := Hardware.new()
	var tab := Hardware.new()
	if thrust:
		# Tall DPS tape alongside the thrust-percentage window.
		face.block(Vector3(-36, 0, 2), Vector3(19, 113, 5), Hardware.STEEL, 1.4)
		face.block(Vector3(-36, 0, 4.6), Vector3(17, 110, 1), Hardware.DARK, 0.3)
		for i in 21:
			var y := i * 5 - 50
			face.block(Vector3(-33, y, 5.2), Vector3(5 if i % 2 == 0 else 2, 0.72, 0.2), Hardware.IVORY)
			if i % 4 == 0:
				CockpitLayout._text(readout, "Percent%d" % (i * 5), str(i * 5),
					Vector3(-40, y, 5.6) * 0.001, 0.0027, Hardware.IVORY)
		tab.block(Vector3.ZERO, Vector3(8, 1.8, 1.1), MARK, 0.35)
		_start = Vector3(-0.032, -0.050, 0.0062)
		_travel = Vector3.UP * 0.100
		_full_scale = 100.0
	else:
		# Rendezvous radar signal strength, normalized to 0–1.
		face.block(Vector3(0, 15, 2), Vector3(50, 11, 5), Hardware.ENAMEL, 0.8)
		for i in 11:
			face.block(Vector3(3.6 * (i - 5), 15, 4.7), Vector3(0.72, 7 if i % 5 == 0 else 4, 0.3), Hardware.IVORY)
		for i in 2:
			CockpitLayout._text(readout, "Strength%d" % i, str(i), Vector3(44 * i - 22, 15, 5) * 0.001,
				0.0031, Hardware.IVORY)
		tab.block(Vector3.ZERO, Vector3(1.8, 8, 1.1), MARK, 0.35)
		_start = Vector3(-0.018, 0.015, 0.0057)
		_travel = Vector3.RIGHT * 0.036
		_full_scale = 1.0
	face.mount(readout, "MeterScale")
	_index = tab.mount(readout, "MeterPointer")


func indicate(value: float, valid: bool) -> void:
	_index.visible = valid
	_index.position = _start + _travel * clampf(value / _full_scale, 0.0, 1.0)
