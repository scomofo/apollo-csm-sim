## Moving-pointer instrument for the centre and right console banks (AOH Vol. 1,
## Fig. 3-1, sheets 3–5). Geometry, legends, ranges and meter selection
## are estimates. A selected quantity is percentage of the loaded mass.
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const TRAVEL_MM := 33.0

@export var channel := ""
@export var face_caption := ""
@export var units := "PSIA"
@export var min_value := 0.0
@export var max_value := 100.0
@export var power_channel := ""
@export var selector_channel := ""
@export var quantity_channel := ""
@export var full_kg := 0.0
@export var service_module := false

var value := 0.0
var powered := false
var quantity := false
var _pointer: MeshInstance3D
var _units: Label3D
var _marks: Array[Label3D] = []
var _channels: Array[String] = []


func _ready() -> void:
	if channel == "sps.prop_kg":
		max_value = float(SpacecraftData.section("sps")["propellant_kg"])
	_build()
	_scale_face()
	_channels = [channel, power_channel]
	if not selector_channel.is_empty():
		_channels.append_array([selector_channel, quantity_channel])
		# Mission-specific RCS loads differ by as much as 12 kg per quad.
		if quantity_channel.begins_with("rcs.quad_"):
			full_kg = float(SpacecraftData.section("sm_rcs")["quad_propellant_kg"])
	if service_module or not selector_channel.is_empty():
		_channels.append("dyn.config")
	for key in _channels:
		Bus.subscribe(key, _update)
	_update(null)


func _exit_tree() -> void:
	for key in _channels:
		Bus.unsubscribe(key, _update)


func _scale_face() -> void:
	_units.text = "QTY %" if quantity else units
	for i in _marks.size():
		var fraction := i / 5.0
		var percent := quantity or channel == "sps.prop_kg"
		var reading := fraction * 100.0 if percent else lerpf(min_value, max_value, fraction)
		_marks[i].text = "%.1f" % reading if units == "KW" else str(roundi(reading))


func _update(_reading: Variant) -> void:
	var sm_meter := not selector_channel.is_empty()
	var selected := sm_meter and bool(Bus.get_value(selector_channel, false))
	if selected != quantity:
		quantity = selected
		_scale_face()
	powered = float(Bus.get_value(power_channel, 0.0)) > 20.0
	if (sm_meter or service_module) and not SpacecraftData.sm_attached(str(Bus.get_value("dyn.config", "stack"))):
		powered = false
	var low := 0.0 if quantity else min_value
	var high := 100.0 if quantity else max_value
	value = low
	if powered:
		if quantity:
			value = float(Bus.get_value(quantity_channel, 0.0)) * 100.0 / full_kg
		else:
			value = float(Bus.get_value(channel, low))
	value = clampf(value, low, high)
	# Park below the scale at power loss, distinct from measured zero.
	var fraction := inverse_lerp(low, high, value) if powered else -0.065
	_pointer.position.y = lerpf(-TRAVEL_MM, TRAVEL_MM, fraction) * 0.001


func _ink(key: String, legend: String, x: float, y: float, height: float) -> Label3D:
	var mark := Label3D.new()
	mark.name = key
	mark.text = legend
	mark.font_size = 64
	mark.outline_size = 0
	mark.pixel_size = height * 0.001 / mark.font_size
	mark.position = Vector3(x, y, 7.0) * 0.001
	mark.modulate = Hardware.IVORY
	mark.shaded = true
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	return mark


func _build() -> void:
	var art := Hardware.new()
	art.block(Vector3(0, 0, 2.8), Vector3(38, 102, 5.6), Hardware.DARK, 1.6)
	art.block(Vector3(0, 0, 5.2), Vector3(35, 99, 1.8), Hardware.STEEL, 0.7)
	art.block(Vector3(0, 0, 5.7), Vector3(33, 97, 1.2), Color("16191b"), 0.4)
	art.block(Vector3(-10.8, 0, 6.5), Vector3(7.6, 78, 0.5), Color("090b0e"))
	art.block(Vector3(-10.8, 0, 6.9), Vector3(1.3, 76, 0.4), Hardware.ENAMEL)
	for i in 21:
		var y := lerpf(-TRAVEL_MM, TRAVEL_MM, i / 20.0)
		var length := 7.5 if i % 4 == 0 else (5.0 if i % 2 == 0 else 2.8)
		art.block(Vector3(-7 + length / 2, y, 6.6), Vector3(length, 0.75, 0.4), Hardware.IVORY)
	for side in [-1, 1]:
		art.screw(Vector3(13.5 * side, -44, 6.3), side * 0.7)
	art.mount(self, "ResourceBezel", true)
	var moving := Hardware.new()
	moving.block(Vector3(-10.6, 0, 7.8), Vector3(7.6, 4.8, 1.9), Color("e8b46f"), 0.55)
	moving.block(Vector3(-6.5, 0, 8.0), Vector3(13.0, 1.65, 2.0), Hardware.IVORY, 0.35)
	_pointer = moving.mount(self, "ResourcePointer", true)
	_ink("Caption", face_caption, 0, 43, 6.6)
	_units = _ink("Units", units, 0, -43, 5.1)
	for i in 6:
		_marks.append(_ink("Mark%d" % i, "", 8.3, lerpf(-TRAVEL_MM, TRAVEL_MM, i / 5.0), 5.5))
