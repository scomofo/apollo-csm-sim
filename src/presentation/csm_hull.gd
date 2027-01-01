## Columbia in the CSM model frame. The CM/SM joint is at x = 0 and
## the docking probe points along +X. Dimensions in metres. Exterior
## details and colours are estimates. Meshes are shared across flights.
extends "res://src/presentation/spacecraft_mesh.gd"

## The simulator's docked LM_IN_CSM rotation reverses X and Y. The target
## is indexed to the centre of Eagle's overhead window at that rotation.
const TARGET := Vector3(2.00, 0.303, 1.20)
const NOSE_TIP := Vector3(3.5, 0, 0)
## Model stations in metres. The final fraction of the retraction
## interval is reserved for the twelve ring latches to snap home.
const RING_X := 3.0
const Transfer := preload("res://src/systems/docked_transfer.gd")
const SEATED := Transfer.LATCH_START
const LATCH_COUNT := Transfer.LATCH_COUNT
const WHITE := Color("ecebe3")
const SILVER := Color("a4abb0")
const GRAY := Color("65707a")
const BLACK := Color("17181c")
const SEAL := Color("39373b")
const GLASS := Color("0e1d2c")
const COPPER := Color("bd8149")
const RED := Color("cc3828")

static var _meshes := {}


static func build(cm: Node3D, sm: Node3D) -> void:
	if _meshes.is_empty():
		var builder = new()
		var material := ShaderMaterial.new()
		material.shader = preload("res://src/presentation/shaders/csm_hull.gdshader")
		for part in ["Capsule", "Probe", "Braces", "Collar", "Latch", "DockingTarget", "ServiceModule", "Antenna"]:
			_meshes[part] = builder._make(part, material)
	for part in _meshes:
		if part == "Latch":
			continue
		var shell := MeshInstance3D.new()
		shell.name = part
		shell.mesh = _meshes[part]
		var parent := sm if part in ["ServiceModule", "Antenna"] else cm
		parent.add_child(shell)
	cm.get_node("Capsule").add_child(_make_hooks())


static func _make_hooks() -> MultiMeshInstance3D:
	var hooks := MultiMeshInstance3D.new()
	hooks.name = "RingLatches"
	hooks.multimesh = MultiMesh.new()
	hooks.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	hooks.multimesh.mesh = _meshes["Latch"]
	hooks.multimesh.instance_count = LATCH_COUNT
	hooks.hide()
	return hooks


## The probe tip and drogue travel together. Dynamics has already
## combined the masses, so the stroke changes only the visible joint.
static func port_x(stroke: float) -> float:
	return lerpf(NOSE_TIP.x, RING_X, clampf(stroke / SEATED, 0.0, 1.0))


static func _latches(hooks: MultiMeshInstance3D, stroke: float) -> void:
	# Drive the hinge angles in the same sequence as the latch count.
	var advance := clampf(inverse_lerp(SEATED, 1.0, stroke), 0.0, 1.0) * LATCH_COUNT
	if hooks.get_meta("advance", -1.0) == advance:
		return
	hooks.set_meta("advance", advance)
	for i in LATCH_COUNT:
		var angle := deg_to_rad(34.0) * (1.0 - smoothstep(0.0, 1.0, advance - i))
		var turn := Basis(X, TAU * i / LATCH_COUNT)
		var hinge := X * 2.935 + turn.y * 0.593
		hooks.multimesh.set_instance_transform(i, Transform3D(turn * Basis(Z, angle), hinge))


## A negative stroke selects the fixed legacy collar used on the
## outbound stack. Only return docking drives the sliding probe.
static func configure(cm: Node3D, sm: Node3D, cfg: String, dock: String, stroke := -1.0) -> void:
	var docked := SpacecraftData.lm_docked(cfg)
	var returning := docked and stroke >= 0.0
	var probe := cfg == "csm" and dock in ["free", "tde"]
	var port := port_x(stroke)
	var piston := cm.get_node("Probe") as Node3D
	piston.visible = probe or (returning and stroke < SEATED)
	piston.position.x = port - NOSE_TIP.x
	# Keep the tripod feet on the plate as its struts fold flat.
	var braces := cm.get_node("Braces") as Node3D
	braces.visible = piston.visible and port > 3.19
	braces.scale.x = clampf((port - 3.185) / 0.315, 0.01, 1.0)
	braces.position.x = 2.988 * (1.0 - braces.scale.x)
	var collar := cm.get_node("Collar") as Node3D
	collar.visible = docked
	collar.transform = _collar_pose() if returning else Transform3D.IDENTITY
	var hooks := cm.get_node("Capsule/RingLatches") as MultiMeshInstance3D
	hooks.visible = returning or (probe and stroke >= 0.0)
	if hooks.visible:
		_latches(hooks, stroke)
	cm.get_node("DockingTarget").visible = docked or (probe and dock == "free")
	sm.get_node("Antenna").visible = cfg in ["csm", "csm_lm"]


static func _collar_pose() -> Transform3D:
	var ratio := (RING_X - 2.93) / (NOSE_TIP.x - 2.93)
	return Transform3D(Basis.from_scale(Vector3(ratio, 1, 1)), X * 2.93 * (1.0 - ratio))


## The release severs the collar from Columbia. The locked hardware
## leaves with the ascent stage, whose mesh still uses the extended station.
static func discarded_ring() -> Node3D:
	var ring := Node3D.new()
	ring.name = "DiscardedRing"
	ring.position.x = NOSE_TIP.x - RING_X
	var collar := MeshInstance3D.new()
	collar.name = "Collar"
	collar.mesh = _meshes["Collar"]
	collar.transform = _collar_pose()
	ring.add_child(collar)
	var hooks := _make_hooks()
	ring.add_child(hooks)
	_latches(hooks, 1.0)
	hooks.show()
	return ring


func _make(part: String, material: ShaderMaterial) -> ArrayMesh:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st.set_uv2(Vector2.ZERO)
	match part:
		"Capsule": _capsule()
		"Probe": _probe()
		"Braces": _braces()
		"Latch": _latch()
		"Collar":
			_tube(X * 2.93, X * 3.44, 0.486, 0.49, GRAY, 32)
			_tube(X * 3.42, NOSE_TIP, 0.54, 0.54, WHITE, 32)
		"DockingTarget": _target()
		"ServiceModule": _service()
		"Antenna": _antenna()
	_st.index()
	var m := _st.commit()
	m.surface_set_material(0, material)
	return m


static func _radial(angle: float) -> Vector3:
	return Y * cos(angle) + Z * sin(angle)


## A single strip of the conical foil or cylindrical service bay.
func _strip(x0: float, x1: float, r0: float, r1: float,
		a: float, b: float, paint: Color, polished := false) -> void:
	var p := _radial(a)
	var q := _radial(b)
	_quad(X * x0 + p * r0, X * x0 + q * r0, X * x1 + q * r1,
		X * x1 + p * r1, p + q, paint, polished)


func _capsule() -> void:
	_tube(-X * 0.25, -X * 0.18, 1.84, 1.961, BLACK, 48)
	_tube(-X * 0.18, X * 0.018, 1.967, 1.96, SEAL, 48)
	_tube(-X * 0.05, X * 0.034, 1.971, 1.96, SILVER, 48)
	for i in 80:
		var a := TAU * i / 80.0
		var b := TAU * (i + 1) / 80.0
		var tint := SILVER.lerp(WHITE, 0.088 * ((i * 7) % 5))
		_strip(0.028, 2.85, 1.956, 0.535, a, b, tint, true)
		if i % 10 == 0:
			_strip(0.048, 2.74, 1.951, 0.595, a, a + 0.009, GRAY)
			var r := _radial(a)
			_tube(0.22 * X + r * 1.823, 0.22 * X + r * 1.873, 0.082, 0.079, BLACK, 12)
	# Preserve the five angular stations of the interior. Frame, seal,
	# reveal and glass follow the local tangent to the cone.
	for key in CmCabin.WINDOWS:
		var spec: Dictionary = CmCabin.WINDOWS[key]
		var angle := deg_to_rad(float(spec.phi_deg))
		var radial := _radial(angle)
		var stations: Vector2 = spec["x"]
		var x := (stations.x + stations.y) * 0.5
		var middle := X * x + radial * (1.988 - x * 0.503)
		var along := (X - radial * 0.503).normalized()
		var axes := Basis(along, radial.cross(X), along.cross(radial.cross(X)))
		if key == "Hatch":
			_box(middle - 0.025 * axes.z - 0.16 * along, Vector3(1.09, 0.97, 0.06), SEAL, false, axes)
			_box(middle - 0.16 * along, Vector3(1.04, 0.92, 0.044), SILVER, true, axes)
			for side in [-1, 1]:
				_box(middle + axes.z * 0.045 + along * (side * 0.40 - 0.16) - 0.47 * axes.y,
					Vector3(0.127, 0.089, 0.06), WHITE, false, axes)
			middle += 0.032 * axes.z
		_window(middle, axes, key)
	# Forward heat shield and docking ring.
	_tube(X * 2.715, X * 2.806, 0.608, 0.57, BLACK, 40)
	_tube(X * 2.80, X * 2.895, 0.582, 0.556, SILVER, 40)
	_tube(X * 2.887, X * 2.95, 0.537, 0.54, SEAL, 40)
	_tube(X * 2.94, X * 2.966, 0.512, 0.512, WHITE, 40)
	_tube(X * 2.961, X * 2.97, 0.445, 0.445, BLACK, 40)
	for i in 12:
		var a := i * TAU / 12.0
		_box(X * 2.935 + _radial(a) * 0.526, Vector3(0.117, 0.075, 0.094),
			RED if i == 9 else GRAY, false, Basis(X, a))


func _window(base: Vector3, axes: Basis, key: String) -> void:
	for layer in 4:
		var p := base + axes.z * (0.012 * layer)
		var radius := 0.234 - layer * 0.022
		var colour: Color = [SEAL, WHITE, BLACK, GLASS][layer]
		if key == "Hatch":
			_tube(p, p + axes.z * 0.011, radius, radius, colour, 20)
		elif key.ends_with("Side"):
			_box(p, Vector3(2 * radius, 2 * radius, 0.013), colour, false, axes)
		else:
			_tri(p + axes.x * radius * 1.25, p + (axes.y - axes.x) * radius,
				p - (axes.y + axes.x) * radius, axes.z, colour)


func _probe() -> void:
	_tube(X * 2.97, X * 3.025, 0.22, 0.175, GRAY, 20)
	_tube(X * 3.01, X * 3.325, 0.098, 0.095, WHITE, 16)
	_tube(X * 3.31, X * 3.464, 0.069, 0.059, GRAY, 16)
	_tube(X * 3.432, NOSE_TIP, 0.087, 0.031, SILVER, 16)
	for i in 3:
		var r := _radial(TAU * i / 3.0)
		_tube(X * 3.42 + r * 0.054, X * 3.465 + r * 0.097, 0.021, 0.017, BLACK)


func _braces() -> void:
	for i in 3:
		var r := _radial(TAU * i / 3.0)
		var foot := X * 2.988 + r * 0.402
		_tube(foot, X * 3.303 + 0.068 * r, 0.033, 0.023, WHITE)
		_tube(foot, X * 3.119 + 0.092 * r, 0.022, 0.015, COPPER)


## One articulated dog, in its local pivot frame. The short end folds
## over the LM flange once the drogue is flush against Columbia.
func _latch() -> void:
	_tube(-Z * 0.060, Z * 0.060, 0.039, 0.039, SEAL, 12)
	_tube(-Z * 0.065, Z * 0.065, 0.024, 0.024, COPPER, 12)
	_box(Vector3(0.097, 0.028, 0), Vector3(0.22, 0.045, 0.071), SILVER, true)
	_box(Vector3(0.191, -0.019, 0), Vector3(0.044, 0.073, 0.071), WHITE)
	_box(Vector3(0.108, 0.053, 0), Vector3(0.065, 0.008, 0.072), RED)


## Docking target with a raised cross. When the commander looks down
## its axis the front hub covers the centre of the aft ring. A lateral
## displacement separates them. The white markings simulate illumination.
func _target() -> void:
	for side in [-1, 1]:
		_tube(TARGET - X * 0.78 + Y * 0.126 * side, TARGET - X * 0.038 + Y * 0.108 * side, 0.021, 0.016, SILVER)
	_st.set_uv2(Vector2(1.0, 0.0))
	_box(TARGET - 0.028 * X, Vector3(0.045, 0.366, 0.366), SILVER)
	_box(TARGET - 0.003 * X, Vector3(0.008, 0.345, 0.345), BLACK)
	_tube(TARGET, TARGET + 0.003 * X, 0.122, 0.122, WHITE, 36)
	_tube(TARGET + 0.002 * X, TARGET + 0.005 * X, 0.104, 0.104, BLACK, 36)
	for i in 4:
		var r := _radial(i * PI / 2)
		_box(TARGET + 0.007 * X + r * 0.133, Vector3(0.004, 0.056, 0.017), WHITE, false, Basis(X, i * PI / 2))
	_tube(TARGET, TARGET + X * 0.205, 0.015, 0.009, BLACK)
	for i in 2:
		_box(TARGET + X * 0.202, Vector3(0.012, 0.156, 0.013), WHITE, false, Basis(X, i * PI / 2))
	_tube(TARGET + X * 0.209, TARGET + X * 0.214, 0.018, 0.018, RED)
	_st.set_uv2(Vector2.ZERO)


func _service() -> void:
	_tube(-7.5 * X, -0.255 * X, 1.945, 1.945, GRAY, 64)
	for i in 64:
		var a := TAU * i / 64.0
		var b := TAU * (i + 1) / 64.0
		_strip(-7.17, -0.43, 1.956, 1.956, a, b, SILVER.lerp(WHITE, 0.03 * (i % 5)))
		if i % 8 == 0:
			_strip(-7.17, -0.43, 1.962, 1.962, a, a + 0.019, GRAY)
		# Four radiator banks, their long coolant channels, and a
		# segmented band of white radiators round the aft skirt.
		_strip(-7.11, -5.98, 1.97, 1.97, a, b - 0.004, WHITE)
		if i % 16 in [0, 1, 2, 13, 14, 15]:
			_strip(-5.87, -2.44, 1.97, 1.97, a, b - 0.003, WHITE)
			_strip(-5.8, -2.51, 1.978, 1.978, a + 0.04, a + 0.056, SILVER)
	for x in [-7.37, -7.22, -5.94, -2.4, -0.40]:
		_tube(x * X, (x + 0.056) * X, 1.971, 1.971, SEAL if x == -7.37 else WHITE, 56)
	for i in 4:
		var angle := i * PI / 2 + PI / 4
		var axes := Basis(X, angle)
		var q := -1.89 * X + axes.y * 2.062
		_box(q, Vector3(0.72, 0.35, 0.62), WHITE, false, axes)
		_box(q + axes.y * 0.18, Vector3(0.51, 0.036, 0.49), SILVER, false, axes)
		for direction in [axes.x, -axes.x, axes.z, -axes.z]:
			var mouth: Vector3 = q + direction * 0.57 + axes.y * 0.07
			_tube(mouth - direction * 0.31, mouth, 0.052, 0.151, SEAL, 12)
			_tube(mouth, mouth + direction * 0.019, 0.151, 0.155, SILVER, 12)
			_tube(mouth + direction * 0.018, mouth + direction * 0.022, 0.134, 0.134, BLACK, 12)
	# Fairing of the CM/SM umbilical, attached to the service module.
	_box(Vector3(-0.11, 0, 1.986), Vector3(0.84, 0.43, 0.13), GRAY)
	_box(Vector3(-0.11, 0, 2.05), Vector3(0.75, 0.37, 0.053), WHITE)
	_box(Vector3(0.25, 0, 1.98), Vector3(0.26, 0.33, 0.165), SILVER, true, Basis(Y, 0.55))
	for side in [-1, 1]:
		_flag(-PI / 2 + side * PI / 4)
	# Banding on the niobium skirt and the nozzle's dark throat.
	_tube(-10.30 * X, -7.49 * X, 1.25, 0.55, SEAL, 40)
	for i in 12:
		var x := -10.3 + 0.229 * i
		var radius := 1.27 - i * 0.057
		_tube(x * X, (x + 0.035) * X, radius, radius, GRAY, 40)
	_tube(-10.31 * X, -10.3 * X, 1.222, 1.222, BLACK, 40)


## A painted patch on each of the two forward-facing equipment bays.
## Follow the cylinder so the edges do not float off the skin.
func _flag(angle: float) -> void:
	for row in 13:
		var x := -2.84 - row * 0.042
		for column in 6:
			var a := angle - 0.24 + column * 0.08
			_strip(x - 0.042, x, 1.966, 1.966, a, a + 0.08, RED if row % 2 == 0 else WHITE)
	for i in 3:
		var a := angle + 0.04 + i * 0.068
		_strip(-3.134, -2.84, 1.974, 1.974, a, a + 0.068, Color("193e70"))
	for row in 9:
		for column in (6 if row % 2 == 0 else 5):
			var a := angle + 0.053 + (column + 0.5 * (row % 2)) * 0.033
			var x := -2.86 - row * 0.031
			_strip(x - 0.013, x, 1.979, 1.979, a, a + 0.007, WHITE)


func _antenna() -> void:
	var centre := Vector3(-8.25, -3.1, 0)
	var axis := Vector3(0.34, -1, -0.37).normalized()
	var rail := axis.cross(Z).normalized()
	var crossbar := rail.cross(axis)
	_tube(Vector3(-7.47, -1.51, 0), centre, 0.057, 0.04, SILVER)
	for i in 4:
		var foot := centre + rail * (0.445 if i < 2 else -0.445) + crossbar * (0.445 if i % 2 else -0.445)
		_tube(centre, foot, 0.032, 0.023, SILVER)
		_tube(foot, foot + axis * 0.147, 0.058, 0.413, SILVER, 20)
		_tube(foot + axis * 0.147, foot + axis * 0.152, 0.395, 0.395, WHITE, 20)
		_tube(foot + axis * 0.15, foot + axis * 0.407, 0.014, 0.032, BLACK, 8)
