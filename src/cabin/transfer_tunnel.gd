## Pressure hatch at the inboard mouth of each tunnel. The two mouth
## frames face each other. In either one +Z points into its own cabin.
## Fittings use the panel hardware's millimetres. Hatch profiles, hinge
## travel, light levels and sample carrier path are visual estimates.
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const Hull := preload("res://src/presentation/csm_hull.gd")
const RING_X := Hull.RING_X
const FACE := Basis(Vector3.UP, Vector3.FORWARD, Vector3.LEFT)
const IVORY := Color("d9d5bb")
const ALLOY := Color("a5aaa5")
const BLUE := Color("586c74")
const INK := Color("202829")
const WEB := Color("b99052")
const RED := Color("b84124")
const WHITE := Color("f5efdc")
const DRIVER := Color("4a5052")
const SEAL := Color("161a1a")

var _lm: bool
var _radius: float
var _length: float
var _pivot: Node3D
var _handle: MeshInstance3D
var _latches: MultiMesh
var _advanced := -1.0
var _assembly: Node3D
var _rack: MeshInstance3D
var _fill: OmniLight3D
var _samples: MeshInstance3D
var _lamp: OmniLight3D
var _glass: StandardMaterial3D
var _blank: MeshInstance3D


func _init(lm: bool, station_x: float, radius_m: float) -> void:
	name = "TransferTunnel"
	_lm = lm
	_radius = radius_m * 1000.0
	_length = (-station_x if lm else RING_X - station_x) * 1000.0
	transform = Transform3D(FACE, Vector3.RIGHT * station_x)
	# Keep the normal flight cabin light. Build the detailed assemblies
	# only when the crew have a transfer to make.
	var cover := Hardware.new()
	cover.turned([[_radius + 4, -12], [_radius + 4, 0, ALLOY], [_radius - 10, 5, IVORY]], 64)
	_blank = cover.mount(self, "Sealed", false)
	_blank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		refresh()


## The probe and the cabin port travel together until the rings seat.
static func port_x() -> float:
	return Hull.port_x(float(Bus.get_value("dock.transfer.stroke", 1.0)))


func refresh() -> void:
	var active := bool(Bus.get_value("dock.transfer.active", false))
	var progress := clampf(float(Bus.get_value("dock.transfer.samples", 0.0)), 0.0, 1.0)
	if not _lm and ((active and Bus.get_value("dock.transfer.has_samples", false)) or progress == 1.0):
		if not _samples:
			_build_samples()
		_samples.show()
		_rack.show()
		_samples.transform = sample_pose(progress)
		if progress == 0.0:
			_samples.position.z -= port_x() - RING_X
	elif _samples:
		_samples.hide()
		_rack.hide()
	if not _assembly and active:
		_assembly = Node3D.new()
		_assembly.name = "Hardware"
		add_child(_assembly)
		_build()
	if _assembly:
		_assembly.visible = active
	_blank.visible = not active
	if not active:
		return
	var hatch := "dock.transfer.lm_hatch" if _lm else "dock.transfer.cm_hatch"
	var amount := clampf(float(Bus.get_value(hatch, 0.0)), 0.0, 1.0)
	_pivot.rotation.y = deg_to_rad(96 if _lm else 105) * smoothstep(0.21, 1.0, amount)
	_handle.rotation.z = -PI * 0.5 * smoothstep(0.0, 0.21, amount)
	if _latches:
		var stroke := float(Bus.get_value("dock.transfer.stroke", 0.0))
		var advanced := clampf(inverse_lerp(Hull.SEATED, 1.0, stroke), 0.0, 1.0) * Hull.LATCH_COUNT
		if _advanced != advanced:
			_advanced = advanced
			for i in Hull.LATCH_COUNT:
				var gap := 0.044 * (1.0 - smoothstep(0.0, 1.0, advanced - i))
				var turn := Basis(Vector3.FORWARD, TAU * i / Hull.LATCH_COUNT)
				_latches.set_instance_transform(i, Transform3D(turn, Vector3.BACK * gap))
	# Model the portable passage lights on the CM utility supply.
	var volts := maxf(float(Bus.get_value("eps.bus_a_v", 0.0)), float(Bus.get_value("eps.bus_b_v", 0.0)))
	var level := clampf((volts - 18.0) / 10.0, 0.0, 1.0)
	_lamp.visible = level > 0.0
	_lamp.light_energy = 0.18 * level
	_fill.visible = level > 0.0
	_fill.light_energy = (0.36 if _lm else 0.28) * level
	_glass.emission_energy_multiplier = 1.65 * level


func _build() -> void:
	var fixed := Hardware.new()
	var r := _radius
	# Machined sill, raised bosses, gasket and fasteners.
	fixed.turned([[r + 64, -1], [r + 64, 13, DRIVER], [r + 58, 20, ALLOY, WHITE],
		[r + 12, 20, IVORY], [r + 9, 15, DRIVER], [r - 21, 15, SEAL],
		[r - 25, 10, ALLOY], [r - 25, -36, BLUE], [r, -42, INK]], 80, Vector2.ZERO, false)
	for i in 36:
		var a := TAU * i / 36
		var p := Vector2.from_angle(a) * (r + 35)
		fixed.turned([[10, 20], [10, 21.5, SEAL], [8, 22, ALLOY]], 12, p)
		fixed.turned([[6, 22], [6, 26, DRIVER], [5, 27, IVORY]], 6, p)
		if i % 3 == 0:
			_radial(fixed, a + PI / 36, r + 35, 21, Vector3(40, 11, 3), RED)
	# Right hand hinge, two straps and a pin. The door rotates about
	# the pin along the local vertical, beyond the clear opening.
	for side in [-1, 1]:
		fixed.block(Vector3(r + 16, side * 82, 30), Vector3(74, 55, 34), DRIVER, 5)
		fixed.block(Vector3(r + 16, side * 82, 52), Vector3(45, 33, 17), ALLOY, 3)
	fixed.block(Vector3(r + 14, 0, 47), Vector3(18, 214, 18), Hardware.POLISH, 6)
	_liner(fixed)
	fixed.mount(_assembly, "Sill")
	_pivot = Node3D.new()
	_pivot.name = "Hinge"
	_pivot.position = Vector3(r + 14, 0, 47) * 0.001
	_assembly.add_child(_pivot)
	var leaf := Node3D.new()
	leaf.name = "Leaf"
	leaf.position = Vector3(-r - 14, 0, -30) * 0.001
	_pivot.add_child(leaf)
	for reverse in [false, true]:
		var side := _leaf(leaf, reverse)
		if reverse:
			side.rotation.y = PI
	var drive := Hardware.new()
	drive.turned([[53, 46], [53, 57, SEAL], [46, 63, ALLOY], [37, 67, BLUE]], 32)
	for sign_x in [-1, 1]:
		drive.block(Vector3(sign_x * 62, 0, 63), Vector3(121, 22, 18), Hardware.POLISH, 4)
		drive.block(Vector3(sign_x * 120, 0, 77), Vector3(25, 30, 43), DRIVER, 5)
	drive.block(Vector3(0, 0, 103), Vector3(262, 31, 28), RED, 8, 0, WEB)
	for i in range(-4, 5):
		drive.block(Vector3(i * 12, 0, 117), Vector3(4, 23, 3), IVORY, 1)
	_handle = drive.mount(leaf, "ReleaseHandle")


static func _radial(h: Hardware, angle: float, radius: float, depth: float, size: Vector3, colour: Color) -> void:
	h.block(Vector3(radius * cos(angle), radius * sin(angle), depth), size, colour, 0, angle)


func _leaf(leaf: Node3D, reverse: bool) -> MeshInstance3D:
	var h := Hardware.new()
	var r := _radius
	var panel := ALLOY if _lm else IVORY
	h.turned([[r - 1, 0], [r - 1, 8, DRIVER], [r - 7, 14, ALLOY, WHITE],
		[r - 21, 14, panel], [r - 26, 11, INK], [r - 34, 11, SEAL],
		[r - 41, 17, ALLOY], [r - 56, 17, panel], [r - 64, 10, DRIVER],
		[r - 71, 9, BLUE if _lm else Hardware.STEEL]], 80)
	for i in 24:
		var a := TAU * (i + 0.5) / 24
		var p := Vector2.from_angle(a) * (r - 47)
		h.turned([[5.3, 17], [5.3, 20, DRIVER], [4.6, 21, WHITE]], 6, p)
	for i in 8:
		var a := TAU * (i + 0.5) / 8
		_radial(h, a, (r + 20) * 0.5, 18, Vector3(r - 116, 39, 19), INK)
		_radial(h, a, (r + 20) * 0.5, 22, Vector3(r - 119, 28, 17), panel)
		_radial(h, a, r - 68, 24, Vector3(61, 53, 18), ALLOY)
		_radial(h, a, r - 68, 34, Vector3(33, 31, 6), DRIVER)
		h.turned([[10, 37], [10, 42, Hardware.POLISH], [8, 43, SEAL]], 6, Vector2.from_angle(a) * (r - 68))
	h.turned([[110, 10], [110, 31, DRIVER], [102, 36, panel], [84, 36, IVORY],
		[83, 34, SEAL], [77, 34, INK], [73, 40, ALLOY], [63, 46, BLUE]], 48)
	# Grips on both faces for the crew member at the opposite end.
	for sign_x in [-1, 1]:
		for sign_y in [-1, 1]:
			h.block(Vector3(229 * sign_x, 58 * sign_y, 35), Vector3(35, 24, 57), ALLOY, 4)
		h.block(Vector3(229 * sign_x, 0, 65), Vector3(23, 139, 23), WHITE, 6)
		h.block(Vector3(229 * sign_x, 0, 68), Vector3(25, 91, 24), WEB, 4)
	h.block(Vector3(0, 242, 20), Vector3(181, 55, 15), INK, 4)
	h.block(Vector3(0, -229, 20), Vector3(146, 46, 15), RED, 3)
	var disk := h.mount(leaf, "TunnelFace" if reverse else "CabinFace")
	_mark(disk, Vector3(0, 242, 28.5), "LM   OVERHEAD" if _lm else "CM   FORWARD", 19)
	_mark(disk, Vector3(0, -229, 28.5), "EQUALIZE", 20)
	return disk


static func _mark(parent: Node3D, point: Vector3, caption: String, size: float) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = 48
	label.pixel_size = size / 48000.0
	label.position = point * 0.001
	label.outline_size = 0
	label.modulate = WHITE
	label.shaded = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)


func _liner(h: Hardware) -> void:
	var r := _radius
	# Reinforcing hoops and a pale inner sleeve. The two end rings
	# converge on the same clear bore at the docking interface.
	var n := 4 if _lm else 3
	for i in n:
		var depth := lerpf(-54.0, -_length + 93.0, float(i) / n)
		h.turned([[r, depth + 9], [r - 14, depth + 8, DRIVER], [r - 16, depth, ALLOY],
			[r - 14, depth - 8, WHITE], [r, depth - 11, DRIVER]], 64, Vector2.ZERO, false)
	h.turned([[r, -_length + 90], [r - 26, -_length + 83, INK], [333, -_length + 67, ALLOY],
		[328, -_length + 57, WHITE], [328, -_length + 11, BLUE],
		[326, -_length + 8, INK], [326, -_length, SEAL]], 80, Vector2.ZERO, false)
	for i in 8:
		var a := TAU * (i + 0.5) / 8
		_radial(h, a, r - 11, -_length / 2, Vector3(15, 26, _length - 92), DRIVER)
		_radial(h, a, r - 21, -_length / 2, Vector3(6, 15, _length - 128), ALLOY)
		for j in 5:
			_radial(h, a, r - 26, -lerpf(95.0, _length - 119, float(j) / 4), Vector3(8, 33, 16), IVORY)
	# Two yellow handrails with dark sleeves set into the side walls.
	for sign_x in [-1, 1]:
		h.block(Vector3(sign_x * (r - 40), 0, -_length * 0.5), Vector3(23, 23, _length - 240), WEB, 5)
		for i in 3:
			var z := -lerpf(140.0, _length - 140, i * 0.5)
			h.block(Vector3(sign_x * (r - 22), 0, z), Vector3(68, 46, 27), BLUE, 4)
			h.block(Vector3(sign_x * (r - 40), 0, z), Vector3(29, 29, 44), INK, 4)
	if not _lm:
		# The catches seat in the same order as the exterior hooks.
		for i in Hull.LATCH_COUNT:
			var a := TAU * i / Hull.LATCH_COUNT
			_radial(h, a, 343, -_length + 48, Vector3(49, 61, 108), DRIVER)
		var dog := Hardware.new()
		dog.block(Vector3(322, 0, 47), Vector3(23, 41, 84), ALLOY, 2)
		dog.block(Vector3(317, 0, 25), Vector3(18, 53, 17), INK, 2)
		dog.block(Vector3(317, 0, 72), Vector3(18, 34, 10), WEB)
		_latches = MultiMesh.new()
		_latches.transform_format = MultiMesh.TRANSFORM_3D
		_latches.mesh = dog.mesh()
		_latches.instance_count = Hull.LATCH_COUNT
		var catches := MultiMeshInstance3D.new()
		catches.name = "RingLatches"
		catches.multimesh = _latches
		catches.material_override = Hardware.finish()
		catches.position.z = -_length * 0.001
		_assembly.add_child(catches)
	# Recessed light and wire guard.
	var lens := Hardware.new()
	for s in [-1, 1]:
		var p := Vector3(0, (r - 22) * s, -_length / 2)
		h.block(p, Vector3(60, 27, 268), BLUE, 4)
		lens.block(p - Vector3.UP * 16 * s, Vector3(41, 9, 246), WHITE, 3)
		for i in range(-3, 4):
			h.block(p + Vector3(0, -21 * s, i * 37), Vector3(58, 5, 4), DRIVER, 1)
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = IVORY
	_glass.emission = Color("fff2d0")
	_glass.emission_enabled = true
	lens.mount(_assembly, "Lamp").material_override = _glass
	_lamp = OmniLight3D.new()
	_lamp.name = "PassageLight"
	_lamp.position = Vector3(0.03, 0.085, -0.22)
	_lamp.light_color = Color("ffeaca")
	_lamp.omni_range = 1.95
	_lamp.omni_attenuation = 1.6
	_assembly.add_child(_lamp)
	# Reflected light from the cabin-side flange and utility lamp.
	_fill = OmniLight3D.new()
	_fill.name = "HatchLight"
	_fill.position = Vector3(-0.24, 0.30, 0.51)
	_fill.light_color = Color("fff4e3")
	_fill.omni_range = 1.56
	_fill.omni_attenuation = 1.6
	_assembly.add_child(_fill)
	if _lm:
		_engine_cover()


## Case coordinates are local to the CM hatch, with +Z pointing into
## Columbia. Lift clear of the engine cover, pass along the common bore,
## then roll the lid toward the CM crew and lash the case to port.
func sample_pose(progress: float) -> Transform3D:
	var centre := Vector3(0.04, 0.18, -_length * 0.001 - 2.27)
	var lift := smoothstep(0.0, 0.17, progress)
	centre = centre.lerp(Vector3(0, 0, -_length * 0.001 - 1.70), lift)
	centre.z = lerpf(centre.z, 0.32, smoothstep(0.17, 0.83, progress))
	var stow := smoothstep(0.83, 1.0, progress)
	centre = centre.lerp(Vector3(-0.58, 0, 0.26), stow)
	return Transform3D(Basis(Vector3.UP, stow * deg_to_rad(62)), centre)


func _build_samples() -> void:
	var h := Hardware.new()
	h.block(Vector3(0, 0, -17), Vector3(426, 249, 188), ALLOY, 12)
	h.block(Vector3(0, 0, 78), Vector3(437, 257, 18), SEAL, 4)
	h.block(Vector3(0, 0, 93), Vector3(438, 258, 20), Hardware.POLISH, 6)
	h.block(Vector3(0, 0, 102), Vector3(410, 222, 9), BLUE, 4)
	for i in range(-2, 3):
		h.block(Vector3(0, i * 43, 109), Vector3(398, 8, 6), ALLOY, 2)
	for side in [-1, 1]:
		h.block(Vector3(side * 139, 0, 0), Vector3(27, 268, 233), WEB, 4)
		h.block(Vector3(side * 139, 0, 118), Vector3(41, 59, 11), INK, 3)
		h.block(Vector3(side * 139, 0, 124), Vector3(32, 51, 6), ALLOY, 2)
		h.block(Vector3(side * 139, 0, 128), Vector3(22, 29, 3), RED, 1)
		for end in [-1, 1]:
			h.block(Vector3(side * 217, end * 79, -5), Vector3(28, 46, 206), DRIVER, 4)
			h.block(Vector3(side * 218, end * 79, 87), Vector3(35, 37, 45), ALLOY, 3)
			h.block(Vector3(side * 218, end * 79, 106), Vector3(26, 22, 11), INK, 2)
			h.screw(Vector3(side * 192, end * 89, 112), side * end * 1.72)
	h.block(Vector3(0, 0, 115), Vector3(184, 78, 9), INK, 3)
	h.block(Vector3(0, -27, 120), Vector3(179, 20, 3), RED, 1)
	_samples = h.mount(self, "SampleCase")
	_mark(_samples, Vector3(0, 11, 121), "LUNAR SAMPLE", 20)
	_mark(_samples, Vector3(0, -27, 123), "RETURN CONTAINER", 13)

	var tray := Hardware.new()
	tray.block(Vector3(0, 0, -124), Vector3(478, 305, 25), BLUE, 5)
	for side in [-1, 1]:
		tray.block(Vector3(0, side * 145, -19), Vector3(451, 19, 209), DRIVER, 4)
		tray.block(Vector3(0, side * 145, 86), Vector3(459, 22, 15), ALLOY, 3)
		tray.block(Vector3(-173, side * 118, -179), Vector3(29, 33, 107), ALLOY, 4)
		tray.block(Vector3(164, side * 118, -206), Vector3(37, 35, 165), DRIVER, 5)
	_rack = tray.mount(self, "SampleRack")
	_rack.transform = sample_pose(1.0)


## The shallow platform for the sample case sits on top of the LM engine
## cover. Keep the lifting path clear of the two restraint channels.
func _engine_cover() -> void:
	var h := Hardware.new()
	h.block(Vector3(0, 0, 0), Vector3(778, 778, 10), DRIVER, 5)
	h.block(Vector3(0, 0, 7), Vector3(741, 748, 8), ALLOY, 3)
	h.block(Vector3(40, 60, 12), Vector3(492, 303, 14), BLUE, 4)
	for side in [-1, 1]:
		h.block(Vector3(330 * side, 0, 16), Vector3(38, 716, 15), IVORY, 3)
		h.block(Vector3(330 * side, 0, 24), Vector3(17, 674, 6), INK, 2)
		for i in range(-4, 5):
			h.turned([[6, 28], [6, 35, ALLOY]], 6, Vector2(330 * side, 77 * i))
		h.block(Vector3(40, 60 + 157 * side, 22), Vector3(492, 17, 23), INK, 3)
		for sign_x in [-1, 1]:
			h.block(Vector3(40 + sign_x * 139, 60 + 155 * side, 29), Vector3(66, 25, 34), ALLOY, 3)
			h.block(Vector3(40 + sign_x * 139, 60 + 155 * side, 47), Vector3(32, 14, 7), WEB, 2)
	for i in range(-4, 5):
		h.block(Vector3(60 * i, -255, 13), Vector3(37, 156, 7), BLUE, 3)
	h.block(Vector3(0, -255, 20), Vector3(326, 62, 15), INK, 4)
	var plate := h.mount(_assembly, "EngineCoverTrim")
	plate.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.12, 1.25))
	_mark(plate, Vector3(0, -255, 29), "ASCENT   ENGINE", 26)
