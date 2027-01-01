## Eagle's descent engine and articulated landing gear, in the LM's own
## body axes about the full LM's centre of mass (+X up, +Z to the ladder).
## The simulation supplies touchdown. This presentation never moves the
## vehicle or changes a radar return. Brackets, profiles and stroke are
## estimated. Dimensions are metres, except the mesh profiles in mm.
extends Node3D

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const RADIUS := 4.25
const MAIN_PIN := Vector3(0, 0, 2.13)
const BRACE_PIN := Vector3(-1.48, 0, 2.07)
const JOINT_M := 0.195
const PROBE_PIVOT_M := 0.11
const STROKE_M := 0.36
## Extra reach to follow slopes of about eight degrees, separate from crush.
const SLOPE_FIT_M := 0.60
const GOLD := Color("d29741")
const FOIL := Color("f2ca72")
const BRONZE := Color("704224")
const CHARCOAL := Color("24262b")
const STEEL := Color("989ba1")
const LIGHT := Color("e1e2df")
const BLACK := Color("101015")
static var _parts := {}
var _legs: Node3D
var _previous_up := Vector3.ZERO
var _previous_drop := INF
var _previous_clearance := INF
var _previous_offsets := Vector4.ZERO


func _init() -> void:
	name = "Descent"
	var engine := _part(self, "Bell")
	engine.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
	_legs = Node3D.new()
	_legs.name = "Gear"
	add_child(_legs)
	for i in 4:
		var leg := Node3D.new()
		leg.name = "Leg%d" % i
		leg.rotation.x = i * PI / 2
		_legs.add_child(leg)
		for key in ["Hinge", "Barrel", "Piston", "Braces", "Pad"]:
			_part(leg, key)
		if i == 0:
			_part(leg, "Porch")
			_part(leg.get_node("Barrel"), "Ladder")
		else:
			_part(leg, "Probe")
	_legs.hide()


## A crush cartridge absorbs the normal kinetic energy. Integrate
## constant deceleration, stopping at the travel limit with no rebound.
## Recompute from GET so a pause, rate change or reload preserves the pose.
static func stroke(t: float, hit: Dictionary) -> float:
	var v := maxf(float(hit.get("vertical_mps", 0.0)), 0.0)
	if v <= 0.0 or not hit.has("get_s"):
		return 0.0
	var travel := minf(STROKE_M, v * v / (2.0 * 3.5))
	var fraction := clampf((t - float(hit.get("get_s"))) * v / (2.0 * travel), 0.0, 1.0)
	return travel * fraction * (2.0 - fraction)


static func drop_at(t: float) -> float:
	if not Bus.get_value("lm.dyn.landed", false) or Bus.get_value("lm.dyn.config", "lm") != "lm":
		return 0.0
	return stroke(t, Bus.get_value("lm.touchdown", {}))


## The terrain follows the drop in eye height, never the headset. Adjust
## each pad from the nominal tangent plane to the soil under that leg.
func update_pose(t: float, offsets := Vector4.ZERO) -> float:
	_legs.visible = Bus.get_value("dock.state", "") == "free" and Bus.get_value("lm.dyn.config", "lm") == "lm"
	if not _legs.visible:
		return 0.0
	var drop := 0.0
	var up := Vector3.RIGHT
	var clearance := INF
	if bool(Bus.get_value("lm.dyn.landed", false)):
		drop = drop_at(t)
		clearance = 0.0
	elif bool(Bus.get_value("lm.contact_light", false)):
		# During the interval between probe and pad contact, fold only
		# the part of each probe which would protrude into the soil.
		clearance = maxf(0.0, LunarGround.height_over_ground(LunarGround.lm_moon_fixed()) - Dynamics.lm_cm_height("lm"))
	if clearance != INF:
		var r: Array = Bus.get_value("lm.dyn.r_m", [])
		if r.size() == 3:
			var q: Quaternion = Bus.get_value("lm.dyn.att_q", Quaternion.IDENTITY)
			var vertical := q.inverse() * Vector3(r[0], r[1], r[2]).normalized()
			# A tipped vehicle is outside the simulator's level-gear model.
			if vertical.x > 0.99:
				up = vertical
	set_pose(up, drop, clearance, offsets)
	return drop


## Both the flying LM and the spent stage have one pad sample per leg.
## All quantities are in grid or vehicle metres, before rendering scales.
static func soil_offsets(ground: LunarGround, origin: Vector3, body_from_grid: Basis,
		pad_up: Vector3, stroke: float, clearance: float) -> Vector4:
	var offsets := Vector4.ZERO
	if not ground.has_grid() or clearance >= 1.5 or pad_up.x <= 0.99:
		return offsets
	var fit := 1.0 - smoothstep(0.0, 1.5, clearance)
	for i in 4:
		var tip := Vector3.BACK.rotated(Vector3.RIGHT, i * PI * 0.5) * RADIUS
		tip.x = (stroke - Dynamics.lm_cm_height("lm") - tip.dot(pad_up)) / pad_up.x
		var local := origin + body_from_grid.transposed() * tip
		var gap := ground.soil_height(Vector2(local.y, local.z)) - local.x + clearance
		offsets[i] = fit * clampf(gap, -SLOPE_FIT_M, SLOPE_FIT_M)
	return offsets


func set_pose(up: Vector3, drop: float, clearance: float, offsets: Vector4) -> void:
	_legs.show()
	if _previous_drop == drop and _previous_clearance == clearance and _previous_up.is_equal_approx(up) \
			and _previous_offsets.is_equal_approx(offsets):
		return
	_previous_drop = drop
	_previous_offsets = offsets
	_previous_clearance = clearance
	_previous_up = up
	for leg: Node3D in _legs.get_children():
		_pose(leg, leg.basis.transposed() * up, drop + offsets[leg.get_index()], clearance)


## Basis for the primary strut and the folding V brace, between pins
## in the vertical plane of one leg. Local Z points down the strut.
static func _along(v: Vector3) -> Basis:
	var end := v.normalized()
	return Basis(Vector3.UP.cross(end), Vector3.UP, end)


static func _pose(leg: Node3D, up: Vector3, drop: float, clearance: float) -> void:
	var ground_x := (drop - Dynamics.lm_cm_height("lm") - RADIUS * up.z) / up.x
	var sole := Vector3(ground_x, 0, RADIUS)
	var pin := sole + Vector3.RIGHT * JOINT_M
	var shaft := _along(pin - MAIN_PIN)
	leg.get_node("Barrel").transform = Transform3D(shaft, MAIN_PIN)
	leg.get_node("Piston").transform = Transform3D(shaft, pin)
	# Both ends of the V stay on their moving pins. Allow its two
	# secondary shock struts to telescope along their common plane.
	var span := MAIN_PIN + shaft.z * 2.44 - BRACE_PIN
	var v := _along(span)
	v.z *= span.length()
	leg.get_node("Braces").transform = Transform3D(v, BRACE_PIN)
	var pad := Basis(Quaternion(Vector3.RIGHT, up)) * Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
	leg.get_node("Pad").transform = Transform3D(pad, sole)
	if leg.has_node("Probe"):
		var probe := float(SpacecraftData.section("lm_gear")["probe_m"])
		# At first contact the probe tip just touches the plane. Fold it
		# outwards as the vehicle descends so the tip follows the surface.
		var length := probe + PROBE_PIVOT_M
		var angle := acos(clampf((clearance + PROBE_PIVOT_M) / length, 0.0, 1.0))
		var lay := Basis(pad.x, angle)
		leg.get_node("Probe").transform = Transform3D(lay * pad, sole + pad.y * 0.464 + up * PROBE_PIVOT_M)


## Each fixed assembly fits in one surface. Reuse the same meshes across
## all four legs, the docked stack and the standalone spacecraft.
static func _part(root: Node3D, key: String) -> MeshInstance3D:
	if not _parts.has(key):
		var h := Hardware.new()
		match key:
			"Bell": _bell(h)
			"Hinge": _hinge(h)
			"Barrel": _barrel(h)
			"Braces": _braces(h)
			"Ladder": _ladder(h)
			"Porch": _porch(h)
			"Piston":
				h.turned([[65, -2270], [65, -885, LIGHT], [76, -870, STEEL],
					[76, -738, BRONZE], [101, -730, FOIL], [101, -182, GOLD, FOIL],
					[80, -165, BRONZE], [65, -120, STEEL], [65, 15, LIGHT]])
				_tube(h, Vector3(0, -122, 0), Vector3(0, 122, 0), 89, STEEL)
			"Pad":
				var base := PackedVector3Array()
				for i in 24:
					var p := Vector2.from_angle(-i * TAU / 24) * 290
					base.append(Vector3(p.x, p.y, 0))
				h._lid(base, BRONZE)
				h.turned([[290, 0], [435, 89, BRONZE], [470, 119, GOLD, FOIL],
					[470, 146, FOIL], [442, 146, LIGHT], [420, 110, BRONZE],
					[275, 32, GOLD], [154, 47, FOIL], [104, 200, STEEL]], 24)
				for i in 8:
					var p := Vector2.from_angle(i * PI / 4)
					_tube(h, Vector3(p.x * 108, p.y * 108, 97), Vector3(p.x * 439, p.y * 439, 136), 10, GOLD)
			"Probe":
				var tip := -1000 * (float(SpacecraftData.section("lm_gear")["probe_m"]) + PROBE_PIVOT_M)
				h.turned([[14, tip], [14, tip + 120, BLACK], [11, tip + 140, FOIL],
					[11, -115, LIGHT], [16, -110, STEEL], [16, 45, CHARCOAL]], 7)
		_parts[key] = h.mesh()
	var model := MeshInstance3D.new()
	model.name = key
	model.mesh = _parts[key]
	model.material_override = Hardware.finish()
	root.add_child(model)
	return model


static func _tube(h: Hardware, a: Vector3, b: Vector3, radius: float, finish: Color) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.RIGHT if absf(z.x) < 0.95 else Vector3.UP).normalized()
	var y := z.cross(x)
	var start := PackedVector3Array()
	var end := PackedVector3Array()
	for j in 8:
		var off := (x * cos(j * TAU / 8) + y * sin(j * TAU / 8)) * radius
		start.append(a + off)
		end.append(b + off)
	h._join(start, end, finish)
	h._lid(end, finish)
	start.reverse()
	h._lid(start, finish)


static func _bell(h: Hardware) -> void:
	# Engine nozzle below the foil skirt, open at the bottom.
	h.turned([[850, 1580], [850, 1750, BLACK], [810, 1780, STEEL],
		[315, 1780, CHARCOAL], [312, 1870, STEEL], [354, 1960, BRONZE],
		[495, 2270, CHARCOAL], [609, 2590, Color("46454a")], [711, 3010, Color("555458")],
		[727, 3010, LIGHT], [727, 3070, STEEL], [680, 3070, CHARCOAL],
		[531, 2450, BLACK], [280, 1830, Color("1d1713")]], 32)
	for row in [[1970, 366], [2270, 507], [2590, 621], [2890, 695]]:
		var r: float = row[1]
		var z: float = row[0]
		h.turned([[r - 20, z - 24], [r, z - 12, STEEL], [r, z + 12, BRONZE],
			[r - 10, z + 22, LIGHT]], 32, Vector2.ZERO, false)


static func _hinge(h: Hardware) -> void:
	h.block(Vector3(0, 0, 2100), Vector3(212, 376, 186), CHARCOAL, 13)
	for side in [-1, 1]:
		h.block(Vector3(0, side * 137, 2150), Vector3(244, 45, 243), STEEL, 17)
		h.block(Vector3(-1480, side * 737, 2055), Vector3(230, 138, 185), BRONZE, 16)
		_tube(h, Vector3(-1480, side * 737, 2070), Vector3(-114, side * 209, 2140), 36, FOIL)
		_tube(h, Vector3(-1480, side * 737, 2070), Vector3(-1480, side * 737, 2200), 56, STEEL)
	_tube(h, Vector3(0, -196, 2130), Vector3(0, 196, 2130), 74, LIGHT)


static func _barrel(h: Hardware) -> void:
	h.turned([[96, 0], [96, 148, STEEL], [132, 175, BRONZE], [132, 2310, GOLD, FOIL],
		[147, 2340, STEEL], [147, 2510, CHARCOAL], [120, 2550, FOIL],
		[120, 2795, GOLD], [98, 2820, BRONZE], [98, 2840, STEEL]])
	for z in [270, 700, 1120, 1540, 2020, 2280, 2670]:
		h.turned([[137, z - 16], [137, z + 16, CHARCOAL]], 12, Vector2.ZERO, false)


static func _braces(h: Hardware) -> void:
	for s in [-1, 1]:
		var a := Vector3(0, s * 737, 0)
		var b := Vector3(0, s * 85, 1000)
		_tube(h, a, b, 37, LIGHT)
		_tube(h, a.lerp(b, 0.08), a.lerp(b, 0.62), 59, GOLD)
		_tube(h, a.lerp(b, 0.58), a.lerp(b, 0.65), 63, CHARCOAL)
		_tube(h, a.lerp(b, 0.93), b, 59, BRONZE)
	_tube(h, Vector3(0, -200, 1000), Vector3(0, 200, 1000), 64, STEEL)


static func _porch(h: Hardware) -> void:
	h.block(Vector3(215, 0, 2050), Vector3(44, 878, 640), CHARCOAL, 8)
	for i in 9:
		h.block(Vector3(241, 0, 1780 + 69 * i), Vector3(15, 834, 31), STEEL, 3)
	for s in [-1, 1]:
		var foot := Vector3(210, s * 423, 2320)
		var top := foot + Vector3(388, 0, -48)
		var handle := top + Vector3(0, 0, -368)
		_tube(h, foot, top, 22, LIGHT)
		_tube(h, top, handle, 22, LIGHT)
		_tube(h, handle, Vector3(210, s * 423, 1890), 22, LIGHT)


static func _ladder(h: Hardware) -> void:
	for s in [-1, 1]:
		var side := Vector3(247, s * 232, 0)
		_tube(h, side, side + Vector3.BACK * 3140, 22, LIGHT)
		for z in [230, 1130, 2570]:
			_tube(h, Vector3(42, 82 * s, z), side + Vector3.BACK * z, 24, STEEL)
	for i in 9:
		h.block(Vector3(250, 0, 290 + 350 * i), Vector3(72, 459, 32), LIGHT, 4)
		h.block(Vector3(280, 0, 285 + 350 * i), Vector3(17, 450, 30), CHARCOAL, 2)
