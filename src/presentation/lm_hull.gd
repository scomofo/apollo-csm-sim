## Estimated LM exterior. Geometry is in body metres from the centre of
## mass of the combined stages. +X is up and +Z faces the forward hatch.
## One fixed mesh per stage, shared by the free and docked models.
extends RefCounted

const ALLOY := Color("c7c9be")
const STEEL := Color("757b7d")
const DARK := Color("32383b")
const BLACK := Color("17191c")
const GLASS := Color("142332")
const GOLD := Color("de993c")
const BRONZE := Color("a65624")
const SILVER := Color("aba699")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
static var _stages: Array[ArrayMesh] = []
var _st := SurfaceTool.new()


static func build(ascent: Node3D, descent: Node3D) -> void:
	if _stages.is_empty():
		var builder = new()
		_stages.append(builder._build(true))
		_stages.append(builder._build(false))
	for i in 2:
		var shell := MeshInstance3D.new()
		shell.name = "PressureShell" if i == 0 else "ThermalBlankets"
		shell.mesh = _stages[i]
		[ascent, descent][i].add_child(shell)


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


func _tri(a: Vector3, b: Vector3, c: Vector3, outward: Vector3, colour: Color, foil := false) -> void:
	var n := (c - a).cross(b - a).normalized()
	var reverse := n.dot(outward) < 0
	_st.set_normal(-n if reverse else n)
	_st.set_color(colour)
	_st.set_uv(Vector2(float(foil), 0))
	_st.add_vertex(a)
	_st.add_vertex(c if reverse else b)
	_st.add_vertex(b if reverse else c)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, colour: Color, foil := false) -> void:
	_tri(a, b, c, normal, colour, foil)
	_tri(a, c, d, normal, colour, foil)


func _box(at: Vector3, ext: Vector3, colour: Color, foil := false, axes := Basis.IDENTITY) -> void:
	for i in 3:
		var j := (i + 1) % 3
		var k := (i + 2) % 3
		var u := axes[j] * ext[j] * 0.5
		var v := axes[k] * ext[k] * 0.5
		for side in [-1, 1]:
			var normal: Vector3 = axes[i] * side
			var p := at + normal * ext[i] * 0.5
			_quad(p - u - v, p + u - v, p + u + v, p - u + v, normal, colour, foil)


func _tube(a: Vector3, b: Vector3, ra: float, rb: float, colour: Color, count := 10, foil := false) -> void:
	var n := (b - a).normalized()
	var u := n.cross(Y if absf(n.y) < 0.9 else Z).normalized()
	var v := n.cross(u)
	for i in count:
		var t := TAU * (i - 0.5) / count
		var q := t + TAU / count
		var r0 := u * cos(t) + v * sin(t)
		var r1 := u * cos(q) + v * sin(q)
		_quad(a + ra * r0, a + ra * r1, b + rb * r1, b + rb * r0, r0 + r1, colour, foil)
		_tri(a, a + ra * r0, a + ra * r1, -n, colour, foil)
		_tri(b, b + rb * r0, b + rb * r1, n, colour, foil)


func _descent() -> void:
	# Eight blanket bays with dark upper skirt, straps and inset doors.
	_tube(-1.70 * X, 0.17 * X, 2.25, 2.25, BLACK, 8)
	_tube(0.17 * X, 0.205 * X, 2.29, 2.29, GOLD, 8, true)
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


func _ascent() -> void:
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
