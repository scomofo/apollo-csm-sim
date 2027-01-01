## Forward liner between the unified hatch and the instrument panel.
## The shell and sockets use CmCabin's stations. Blanket cuts, rails,
## handholds and attachment points are visual estimates, in metres.
extends RefCounted

const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const CLOTH := Color("cbc9b9")
const HEM := Color("878575")
const RAIL := Color("999d95")
const CLIP := Color("474e4c")
const GRIP := Color("303233")

static var _covers: ArrayMesh
static var _rails: ArrayMesh
var _skin := SurfaceTool.new()
var _metal := SurfaceTool.new()


func build(cabin: CmCabin) -> void:
	if _covers == null:
		_make_parts()
	var frame := Node3D.new()
	frame.name = "ForwardLiner"
	frame.set_meta("visual_only", true)
	cabin.add_child(frame)
	for entry in [["Blankets", _covers, "liner"], ["Rails", _rails, "bare_alloy"]]:
		var part := MeshInstance3D.new()
		part.name = entry[0]
		part.mesh = entry[1]
		part.material_override = CabinMaterials.get_material(entry[2])
		frame.add_child(part)


func _make_parts() -> void:
	_skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each rendezvous skirt covers x=1.015..1.505 and about 22.8° to
	# 42.8° from the crown. Leave the hatch latches free immediately
	# inboard. Place the two handholds beyond the forward window edges.
	for side: float in [-1, 1]:
		_cover(0.315, 0.709, side * 0.15, side * 21.7)
		_cover(0.315, 0.709, side * 22, side * 43.2)
		_cover(0.716, 1.009, side * 22, side * 43.2)
		_cover(1.513, 2.119, side * 0.15, side * 13.7)
		_cover(1.513, 2.119, side * 14, side * 31.4)
		_cover(1.513, 2.119, side * 31.7, side * 58.5)
		_cover(2.126, 2.29, side * 0.15, side * 27.4)
		_cover(2.126, 2.29, side * 27.7, side * 58.5)
		_handhold(side * 28.4)
		_strap(side * 13.85)
	_skin.index()
	_skin.generate_normals()
	_covers = _skin.commit()
	_rails = _metal.commit()


## A flat pattern cut on the cone. Bring the centres inboard with a
## slight uneven loft between hems. The outer edge returns to the wall.
func _cover(x0: float, x1: float, a: float, b: float) -> void:
	var a0 := minf(a, b)
	var a1 := maxf(a, b)
	var segments := ceili((a1 - a0) / 3.0)
	var prev := PackedVector3Array()
	for j in segments + 3:
		var v := clampf(float(j - 1) / segments, 0.0, 1.0)
		var angle := lerpf(a0 + 0.65, a1 - 0.65, v)
		var rim := j == 0 or j == segments + 2
		if rim:
			angle = a0 if j == 0 else a1
		var row := PackedVector3Array()
		for i in 9:
			var u := clampf((i - 1) / 6.0, 0.0, 1.0)
			var x := lerpf(x0 + 0.013, x1 - 0.013, u)
			var edge := i == 0 or i == 8
			if edge:
				x = x0 if i == 0 else x1
			var loft := sin(PI * u) * sin(PI * v) * (0.014 + 0.005 * cos(13 * u + 8 * v + a0))
			var depth := 0.002 if rim or edge else 0.014 + loft
			row.append(CmCabin._ring(Vector2(x, CmCabin.wall_radius(x) - depth), angle - 90))
			if i > 0 and j > 0:
				var hem := i == 1 or edge or j == 1 or rim
				_skin.set_color(HEM if hem else CLOTH)
				for p in [prev[i - 1], row[i - 1], row[i], prev[i - 1], row[i], prev[i]]:
					_skin.add_vertex(p)
		prev = row


## A straight rail follows a generator of the cone. Local +Z faces
## inboard and +Y points back along the shell toward the hatch.
func _mount(part: Fittings, x: float, angle: float, depth: float) -> void:
	var radial := CmCabin._ring(Vector2(0, 1), angle - 90)
	var across := Vector3.RIGHT.cross(radial)
	var inward := -(radial + Vector3.RIGHT * CmCabin.VESSEL_SLOPE).normalized()
	var pose := Basis(across, inward.cross(across), inward)
	var origin := Vector3.RIGHT * x + radial * (CmCabin.wall_radius(x) - depth)
	_metal.append_from(part.mesh(), 0, Transform3D(pose, origin))


func _handhold(angle: float) -> void:
	var rail := Fittings.new()
	rail.block(Vector3.ZERO, Vector3(56, 586, 18), CLIP, 4)
	rail.block(Vector3(0, 0, 10), Vector3(51, 579, 12), RAIL, 3)
	rail.block(Vector3(0, 0, 16), Vector3(26, 510, 3), CLIP, 1)
	for s in [-1, 1]:
		for y in [270, 205, 80]:
			rail.screw(Vector3(0, s * y, 18), s * 0.73)
		rail.block(Vector3(0, s * 146, 24), Vector3(54, 63, 20), Fittings.ALLOY, 5)
		rail.block(Vector3(0, s * 146, 55), Vector3(33, 38, 61), RAIL, 6)
		rail.block(Vector3(0, s * 115, 80), Vector3(34, 9, 33), Fittings.POLISH, 3)
	rail.block(Vector3(0, 0, 80), Vector3(31, 330, 30), RAIL, 9)
	rail.block(Vector3(0, 0, 80), Vector3(35, 224, 35), GRIP, 11)
	_mount(rail, 1.816, angle, 0.024)


func _strap(angle: float) -> void:
	var binding := Fittings.new()
	binding.block(Vector3.ZERO, Vector3(36, 610, 8), Color("bcbbaa"), 2)
	for y in [-275, 0, 275]:
		binding.block(Vector3(0, y, 3), Vector3(42, 25, 10), CLIP, 2)
		binding.block(Vector3(0, y, 7), Vector3(38, 21, 4), RAIL, 1)
		binding.screw(Vector3(0, y, 9), 0.017 * y)
	_mount(binding, 1.816, angle, 0.015)
