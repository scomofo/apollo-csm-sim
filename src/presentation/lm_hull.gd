## Estimated LM exterior. Geometry is in body metres from the centre of
## mass of the combined stages. +X is up and +Z faces the forward hatch.
## One fixed mesh per stage, shared by the free and docked models.
extends "res://src/presentation/spacecraft_mesh.gd"

const ALLOY := Color("c7c9be")
const STEEL := Color("757b7d")
const DARK := Color("32383b")
const BLACK := Color("17191c")
const GLASS := Color("142332")
const GOLD := Color("de993c")
const BRONZE := Color("a65624")
const SILVER := Color("aba699")
const APS_LIP_M := -0.48
static var _stages: Array[ArrayMesh] = []


static func build(ascent: Node3D, descent: Node3D) -> void:
	if _stages.is_empty():
		var builder = new()
		_stages.append(builder._build(true))
		_stages.append(builder._build(false))
	for i in 2:
		var stage := ascent if i == 0 else descent
		if stage == null:
			continue
		var shell := MeshInstance3D.new()
		shell.name = "PressureShell" if i == 0 else "ThermalBlankets"
		shell.mesh = _stages[i]
		stage.add_child(shell)


func _build(upper: bool) -> ArrayMesh:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if upper:
		_ascent()
	else:
		_descent()
	_st.index()
	var hull := _st.commit()
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://src/presentation/shaders/lm_hull.gdshader")
	hull.surface_set_material(0, surface)
	return hull


func _descent() -> void:
	# Eight blanket bays with dark upper skirt, straps and inset doors.
	_tube(-1.70 * X, 0.17 * X, 2.25, 2.25, BLACK, 8)
	_tube(0.17 * X, 0.205 * X, 2.29, 2.29, GOLD, 8, true)
	# Separation plane, exposed to the ascent engine after staging.
	_tube(0.205 * X, 0.214 * X, 1.35, 1.35, BRONZE, 16, true)
	_tube(0.214 * X, 0.219 * X, 0.78, 0.78, STEEL, 24)
	_tube(0.219 * X, 0.225 * X, 0.67, 0.67, BLACK, 24)
	for i in 4:
		var deck := Basis(X, (i + 0.5) * PI * 0.5)
		_box(0.242 * X + deck.z * 1.28, Vector3(0.057, 0.21, 1.28), DARK, false, deck)
		_box(0.275 * X + deck.z * 1.28, Vector3(0.021, 0.088, 1.25), SILVER, false, deck)
		_tube(deck.z * 1.78 + 0.25 * X, deck.z * 1.78 + 0.37 * X, 0.13, 0.08, STEEL, 8)
	for i in 8:
		var axes := Basis(X, i * PI / 4.0)
		var r := axes.z
		var u := axes.y
		for j in 3:
			var offset := (j - 1) * 0.575
			var cloth := GOLD.lerp(BRONZE, 0.13 * ((i + j * 3) % 5))
			_box(r * 2.09 + u * offset - 1.03 * X, Vector3(1.27, 0.568, 0.054), cloth, true, axes)
			_box(r * 2.088 + u * offset - 0.09 * X, Vector3(0.52, 0.565, 0.055), DARK if i % 2 else BLACK, true, axes)
		for h in [-1.60, -0.40, 0.145]:
			_box(r * 2.122 + X * h, Vector3(0.036, 1.73, 0.027), BRONZE if h < -1.5 else GOLD, true, axes)
		for side in [-1, 1]:
			for gap in [0.285, 0.826]:
				_box(r * 2.12 + u * side * gap - X * 0.745, Vector3(1.76, 0.034, 0.035), GOLD, true, axes)
		if i % 2 == 1:
			_box(r * 2.129 - X * 0.926, Vector3(0.97, 1.44, 0.061), BRONZE, true, axes)
			_box(r * 2.164 - X * 0.926, Vector3(0.89, 1.38, 0.02), GOLD, true, axes)
			_box(r * 2.185 - X * 0.926, Vector3(0.035, 1.38, 0.02), BLACK, false, axes)
	# Flag on the side of the equipment bay.
	var bay := Basis(X, PI / 4)
	for row in 13:
		_box(bay.z * 2.209 + X * (-0.55 - row * 0.037), Vector3(0.037, 0.88, 0.012),
			Color("be3e32") if row % 2 == 0 else ALLOY, false, bay)
	_box(bay.z * 2.22 - 0.26 * bay.y - X * 0.661, Vector3(0.26, 0.36, 0.01), Color("26416a"), false, bay)
	for j in 5:
		for k in 4:
			_box(bay.z * 2.228 + bay.y * (0.064 * j - 0.39) - X * (0.57 + 0.06 * k),
				Vector3(0.018, 0.018, 0.006), ALLOY, false, bay)


## The ascent engine projects down through the centre of the stage.
## An open bell with a dark throat, bright lip and stiffener rings.
func _aps() -> void:
	_tube(0.36 * X, 0.047 * X, 0.23, 0.14, DARK, 20)
	_tube(0.045 * X, 0.03 * X, 0.14, 0.125, BLACK, 20)
	var profile := [Vector2(0.05, 0.14), Vector2(-0.10, 0.24),
		Vector2(-0.29, 0.32), Vector2(APS_LIP_M, 0.372)]
	for i in 24:
		var a := Z.rotated(X, TAU * i / 24)
		var b := Z.rotated(X, TAU * (i + 1) / 24)
		for j in range(1, profile.size()):
			var p: Vector2 = profile[j - 1]
			var q: Vector2 = profile[j]
			_quad(X * p.x + a * p.y, X * q.x + a * q.y, X * q.x + b * q.y,
				X * p.x + b * p.y, a + b, STEEL)
			var inset := 0.015
			_quad(X * p.x + a * (p.y - inset), X * q.x + a * (q.y - inset),
				X * q.x + b * (q.y - inset), X * p.x + b * (p.y - inset), -a - b, BLACK)
			_quad(X * q.x + a * (q.y - inset), X * q.x + a * (q.y + 0.012),
				X * q.x + b * (q.y + 0.012), X * q.x + b * (q.y - inset), -X, ALLOY)


func _ascent() -> void:
	_aps()
	# Pressurised forward cylinder, aft equipment rack and docking tunnel.
	var centre := X * 1.25
	_tube(centre - 0.61 * Z, centre + 1.61 * Z, 1.22, 1.22, STEEL, 12)
	_tube(centre + 1.48 * Z, centre + 1.635 * Z, 1.26, 1.22, ALLOY, 12)
	_box(Vector3(1.34, 0, -1.06), Vector3(2.18, 2.29, 1.17), DARK, true)
	_box(Vector3(1.35, 0, -1.78), Vector3(1.92, 2.42, 0.40), SILVER, true)
	_tube(2.2 * X, 2.85 * X, 0.75, 0.59, BLACK, 12)
	_tube(2.84 * X, 3.31 * X, 0.51, 0.51, STEEL, 20)
	_tube(3.3 * X, 3.4 * X, 0.59, 0.59, ALLOY, 20)
	_tube(3.4 * X, 3.41 * X, 0.46, 0.46, BLACK, 20)
	for side in [-1, 1]:
		var sign_y := float(side)
		var y := Y * sign_y
		# Faceted cheek and tank armour.
		var tank := Vector3(1.29, 1.32 * side, -0.16)
		_tube(tank - X * 0.96, tank + X * 0.58, 0.71, 0.68, ALLOY if side > 0 else STEEL, 8)
		_tube(tank + X * 0.58, tank + X * 1.01, 0.68, 0.27, SILVER, 8, true)
		_box(tank + y * 0.63, Vector3(0.41, 0.12, 0.55), BLACK)
		_box(tank - Z * 0.89, Vector3(1.45, 0.58, 0.69), BLACK, true)
		_box(tank - Z * 1.12 - X * 0.5, Vector3(0.68, 0.57, 0.5), GOLD, true)
		var cheek := Basis(X, sign_y * 0.52)
		_box(Vector3(1.27, 1.11 * side, 1.26), Vector3(1.27, 0.68, 0.15), STEEL, false, cheek)
		_box(Vector3(1.76, 1.08 * side, 1.33), Vector3(0.49, 0.7, 0.17), BLACK, false, cheek)
		_box(Vector3(1.29, 0.80 * side, 1.63), Vector3(0.44, 0.39, 0.045), DARK)
		# Nested gaskets and triangular windows around the forward hatch.
		var a := Vector3(2.015, 0.245 * side, 1.64)
		var b := Vector3(2.015, 0.792 * side, 1.64)
		var c := Vector3(1.10, 0.46 * side, 1.64)
		var mid := (a + b + c) / 3
		for ring in 4:
			var f := [1.25, 1.08, 1.0, 0.87][ring] as float
			var base := mid + Z * 0.013 * ring
			_tri(base + (a - mid) * f, base + (b - mid) * f, base + (c - mid) * f,
				Z, [BLACK, SILVER, BLACK, GLASS][ring])
		for end in [-1, 1]:
			_quad_cluster(Vector3(1.10, 1.73 * side, 1.38 * end), y, Z * end)
		_tube(centre + y * 0.77 + X * 0.63, centre + y * 1.04 + X * 1.65, 0.032, 0.018, ALLOY)
	# Hatch raised above the ladder, egress rail and optical housing.
	_box(Vector3(0.767, 0, 1.658), Vector3(0.895, 0.892, 0.038), BLACK)
	_box(Vector3(0.767, 0, 1.692), Vector3(0.826, 0.822, 0.041), SILVER, true)
	_box(Vector3(0.767, 0, 1.726), Vector3(0.73, 0.733, 0.045), ALLOY)
	_box(Vector3(0.78, -0.18, 1.764), Vector3(0.049, 0.26, 0.036), DARK)
	_box(Vector3(1.73, 0, 1.68), Vector3(0.46, 0.348, 0.12), DARK)
	_tube(Vector3(1.8, 0, 1.74), Vector3(1.8, 0, 1.84), 0.117, 0.1, BLACK)
	# Radar and steerable S-band dishes.
	_dish(Vector3(2.3, 0, 1.27), Vector3(0.42, 0, 1).normalized(), 0.46)
	_dish(Vector3(2.13, -1.12, -0.42), Vector3(0.83, -0.72, 0.25).normalized(), 0.397)


func _quad_cluster(at: Vector3, side: Vector3, end: Vector3) -> void:
	_tube(at - side * 0.42 - end * 0.42, at, 0.20, 0.136, BRONZE, 6, true)
	_box(at, Vector3(0.39, 0.375, 0.41), DARK)
	for axis in [X, -X, side, end]:
		var rim: Vector3 = at + axis * 0.43
		_tube(at + axis * 0.17, rim, 0.074, 0.14, BLACK, 10)
		_tube(rim, rim + axis * 0.021, 0.14, 0.14, STEEL, 10)
		_tube(rim + axis * 0.021, rim + axis * 0.024, 0.124, 0.124, Color("060609"), 10)


func _dish(base: Vector3, axis: Vector3, radius: float) -> void:
	var p := base + X * 0.44
	_tube(base, p, 0.085, 0.065, STEEL)
	_tube(p, p + axis * 0.13, 0.082, radius, DARK, 24)
	_tube(p + axis * 0.13, p + axis * 0.153, radius, radius, ALLOY, 24)
	_tube(p + axis * 0.153, p + axis * 0.154, radius * 0.935, radius * 0.935, SILVER, 24)
	_tube(p + axis * 0.154, p + axis * 0.43, 0.019, 0.038, DARK)
