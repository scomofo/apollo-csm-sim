## Estimated Eagle panel fabrication. Units are mm in the existing CSV
## coordinate system. All faces finish below the 1 mm lettering datum.
## One mesh per plate, no new pick targets or simulated switches.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const FACE := Color("53646b")
const BANK := Color("354045")
const BLUE := Color("394d57")
const BROWN := Color("53413c")
const EDGE := Color("868e8d")
var _fit := Hardware.new()
var _panel: Node3D


func plate(panel: Node3D, size: Vector2) -> void:
	_panel = panel
	var w := size.x * 1000
	var h := size.y * 1000
	_fit.block(Vector3(0, 0, -12), Vector3(w, h, 21), Hardware.DARK, 3)
	_fit.block(Vector3(0, 0, -3), Vector3(w - 4, h - 4, 6), FACE, 2)
	for side in [-1, 1]:
		_fit.block(Vector3((w / 2 - 3.5) * side, 0, 0), Vector3(3, h - 12, 4), EDGE, 0.8)
		_fit.block(Vector3(0, (h / 2 - 3.5) * side, 0), Vector3(w - 12, 3, 4), EDGE, 0.8)
		for end in [-1, 1]:
			_fit.screw(Vector3((w / 2 - 9) * side, (h / 2 - 9) * end, 0), side * end * 0.61)
	match str(panel.name):
		"P1":
			_field(-40, 155, 94, 36)
			_field(84, 138, 67, 69)
			_field(115, 62, 47, 51)
			_field(115, -52, 47, 51)
			_field(-119, -39, 40, 71)
			_field(-65, -119, 145, 87, BLUE)
			_field(75, -119, 118, 87, BROWN)
			_title("Flight", "CDR", -20, 115, 113)
			_title("Abort", "ABORT", 76, -88, 97)
			_guard(30, -115, 42)
			_guard(82, -115, 42)
			_number(0, -169)
		"P2":
			_field(101, 155, 68, 36)
			_field(-115, -52, 47, 51)
			_field(-5, -119, 169, 87, BLUE)
			_title("Flight", "LMP", 16, 115, 110)
			_title("Jets", "REACTION CONTROL", -5, -81, 149)
			_number(0, -169)
			_louvres(-103, 33, 60, 12)
			_louvres(-43, 151, 162, 4)
		"P3":
			_field(-159, 49, 249, 55)
			_field(-229, -26, 104, 92)
			_field(-100, -26, 144, 92, BLUE)
			_field(60, -3, 99, 131)
			_field(200, -25, 165, 87, BLUE)
			_title("Guidance", "ABORT GUIDANCE", 60, 48, 89)
			_title("Power", "POWER", 163, 49, 70)
			_title("Radar", "RENDEZVOUS RADAR", -159, -61, 227)
			_number(0, 68)
		"P4":
			_field(0, 0, 219, 260)
			_title("Guidance", "LUNAR GUIDANCE COMPUTER", 0, 147, 256)
			_number(0, -149)
			for side in [-1, 1]:
				_guard(side * 124, 0, 206)
				for y in [-116, 116]:
					_fit.screw(Vector3(side * 124, y, 0), side * y * 0.004)
		"P5":
			_field(-46, 39, 128, 74)
			_field(65, 1, 83, 150, BLUE)
			_title("Engine", "ENGINE", -46, 67, 107)
			_title("Descent", "DESCENT", 65, 67, 75)
			_guard(-45, 35, 39)
			_guard(19, 2, 146)
			_louvres(-46, -40, 111, 7)
			_number(0, -94)
		"P6":
			_field(20, 10, 161, 182)
			_field(-90, -64, 47, 76, BLUE)
			_title("Guidance", "ABORT GUIDANCE", 20, -92, 141)
			_louvres(-88, 33, 35, 11)
			_number(-88, 92)
		"AOT":
			_field(-128, 10, 49, 221, BLUE)
			_field(128, 10, 49, 221, BANK)
			_title("Optics", "ALIGNMENT OPTICAL TELESCOPE", 0, -109, 267)
			for side in [-1, 1]:
				_fit.block(Vector3(97 * side, 40, 4), Vector3(5, 207, 9), EDGE, 1)
				_fit.block(Vector3(0, 40 + 107 * side, 4), Vector3(197, 5, 9), EDGE, 1)
	if panel.name in ["P5", "P6"]:
		# Align the outboard pedestals to the tilted plate backs.
		var x := -20 if panel.name == "P5" else 20
		_fit.block(Vector3(x, 0, -50), Vector3(76, 144, 60), BANK, 7)
	_fit.mount(panel, "Plate")


func _field(x: float, y: float, w: float, h: float, colour := BANK) -> void:
	_fit.block(Vector3(x, y, -0.3), Vector3(w, h, 1.1), Hardware.DARK, 0.4)
	_fit.block(Vector3(x, y, 0), Vector3(w - 2, h - 2, 1), colour, 0.35)


func _number(x: float, y: float) -> void:
	_fit.turned([[8, 0], [8, 0.5, Hardware.DARK]], 20, Vector2(x, y))
	CockpitLayout._text(_panel, "PanelNumber", str(_panel.name).trim_prefix("P"),
		Vector3(x, y, 1) * 0.001, 0.006, Hardware.IVORY)


func _title(key: String, title: String, x: float, y: float, w: float) -> void:
	CockpitLayout.heading(_panel, key + "Heading", title, Vector2(x, y), w, 1, 4.3)


func _guard(x: float, y: float, h: float) -> void:
	_fit.block(Vector3(x, y, 5), Vector3(5, h, 11), EDGE, 1.2)
	_fit.block(Vector3(x, y, 10.8), Vector3(3, h - 5, 1.4), Hardware.ALLOY, 0.6)


func _louvres(x: float, y: float, w: float, count: int) -> void:
	_field(x, y, w, count * 8 + 8)
	for i in count:
		var at := Vector3(x, y + (i - (count - 1) * 0.5) * 8, 0.7)
		_fit.block(at, Vector3(w - 11, 4.5, 0.7), Hardware.DARK)
		_fit.block(at + Vector3(0, 2, 1), Vector3(w - 10, 2, 3), EDGE, 0.7)
