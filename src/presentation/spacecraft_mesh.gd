## Metre-scale facets for the CSM and LM exteriors. Winding follows the
## requested outward normal. The first UV channel marks foil on the LM
## and polished metal on the CSM.
extends RefCounted

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var _st := SurfaceTool.new()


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
