## Columbia couch assemblies, in body axes. The restraint colour, snaps and
## folded leg sections follow Smithsonian NASM2013-02663 and the CM-107
## interior scan. Dimensions, unloaded contours and belt paths are estimated
## for the simulator's eye and controller mounts. All parts are visual only.
extends RefCounted

const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const ALLOY := Color("b5b5aa")
const SILVER := Color("e2dfd4")
const STEEL := Color("686965")
const DARK := Color("312f2b")
const CANVAS := Color("cfbfac")
const PIPING := Color("eedec6")
const SEAM := Color("957b63")
const STRAP := Color("893420")
const BINDING := Color("bc825d")
const SIDES := [-1.0, 1.0]
const THIGH := Vector3(0.8, 0, 0.6)
const CALF := Vector3(-0.28, 0, 0.96)
const HIP := Vector3(454, 0, 295)
const KNEE := HIP + THIGH * 465
const HEEL := KNEE + CALF * 287

# Build one indexed surface for the cloth and one for the fittings. All
# three stations reuse both meshes, leaving the individual seats cullable.
static var _cache := {}
static var _weave: StandardMaterial3D
# Two millimetres per texel across the back cushion. Project the
# stationary webbing path onto this surface only.
const BACK_ORIGIN := Vector2(272, 392)
const BACK_SPAN := Vector2(544, 696)
var _contact: Image
var _cloth := SurfaceTool.new()
var _metal := SurfaceTool.new()


func build(cabin: Node3D) -> void:
	if _cache.is_empty():
		_weave = CabinMaterials.fabric(Color.WHITE)
		_weave.vertex_color_use_as_albedo = true
		_weave.vertex_color_is_srgb = true
		_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
		_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
		_contact = Image.create(int(BACK_SPAN.x / 2), int(BACK_SPAN.y / 2), false, Image.FORMAT_R8)
		_contact.fill(Color.WHITE)
		_cushions()
		_harness()
		_contact.generate_mipmaps()
		_weave.ao_enabled = true
		_weave.ao_on_uv2 = true
		_weave.ao_texture = ImageTexture.create_from_image(_contact)
		_weave.ao_light_affect = 0.82
		_frame()
		_cloth.index()
		_cloth.generate_normals()
		_cache = {"Fabric": _cloth.commit(), "Hardware": _metal.commit()}
	var root := Node3D.new()
	root.name = "CrewCouches"
	cabin.add_child(root)
	for i in CmCabin.COUCH_Y.size():
		for key in _cache:
			var batch := MeshInstance3D.new()
			batch.name = key + str(i)
			batch.mesh = _cache[key]
			batch.material_override = _weave if key == "Fabric" else CabinMaterials.get_material("bare_alloy")
			batch.position.y = CmCabin.COUCH_Y[i]
			root.add_child(batch)


# Dimensions below in mm. Each closed section runs from left to right
# across the front, returning along the underside. Dark piping follows
# the crease in the cloth. Both ends turn under the supporting frame.
func _loft(rows: Array, colours: PackedColorArray, back := false) -> void:
	var count := colours.size()
	for i in range(1, rows.size()):
		var a: PackedVector3Array = rows[i - 1]
		var b: PackedVector3Array = rows[i]
		for j in count:
			var k := (j + 1) % count
			for p in [j, count + j, count + k, j, count + k, k]:
				_cloth.set_color(colours[p % count])
				_vertex(a[p] if p < count else b[p - count], back)
	for end in [0, -1]:
		var ring: PackedVector3Array = rows[end]
		for i in range(1, count - 1):
			for j in ([0, i, i + 1] if end == 0 else [0, i + 1, i]):
				_cloth.set_color(colours[j])
				_vertex(ring[j], back)


func _vertex(p: Vector3, back: bool) -> void:
	_cloth.set_uv2((Vector2(p.y, p.z) + BACK_ORIGIN) / BACK_SPAN if back else Vector2.ZERO)
	_cloth.add_vertex(p * 0.001)


func _webbing_contact(path: PackedVector3Array, width: float) -> void:
	var radius := width * 0.25
	var reach := Vector2.ONE * (radius + 10.0)
	for i in range(1, path.size()):
		var a := (Vector2(path[i - 1].y, path[i - 1].z) + BACK_ORIGIN) * 0.5
		var b := (Vector2(path[i].y, path[i].z) + BACK_ORIGIN) * 0.5
		var lo := Vector2i((a.min(b) - reach).floor()).max(Vector2i.ZERO)
		var hi := Vector2i((a.max(b) + reach).ceil()).min(_contact.get_size())
		for y in range(lo.y, hi.y):
			for x in range(lo.x, hi.x):
				var p := Vector2(x + 0.5, y + 0.5)
				var dist := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var light := lerpf(0.32, 1.0, smoothstep(radius - 3.0, radius + 10.0, dist))
				if light < _contact.get_pixel(x, y).r:
					_contact.set_pixel(x, y, Color(light, 0, 0))


# Stations give distance along the pad, half width, crown height, and
# edge bolster height above the crown. The transverse sections sag at
# centre, then roll over a seam to meet the darker underside.
func _pad(origin: Vector3, along: Vector3, rows: Array, dark := false, back := false) -> void:
	var face := Vector3.UP.cross(along)
	var sections := []
	var colours := PackedColorArray()
	for row in rows:
		var p := origin + along * float(row[0])
		var w: float = row[1]
		var h: float = row[2]
		var rise: float = row[3]
		var cross := PackedVector3Array()
		for pair in [[-1.0, 3, SEAM], [-0.995, h + rise - 5, CANVAS],
				[-0.968, h + rise, PIPING], [-0.947, h + rise, PIPING],
				[-0.923, h + rise - 3, SEAM], [-0.89, h + rise - 1, CANVAS],
				[-0.74, h + 0.46 * rise, CANVAS], [-0.45, h + 1, CANVAS],
				[0, h, CANVAS], [0.45, h + 1, CANVAS], [0.74, h + 0.46 * rise, CANVAS],
				[0.89, h + rise - 1, CANVAS], [0.923, h + rise - 3, SEAM],
				[0.947, h + rise, PIPING], [0.968, h + rise, PIPING],
				[0.995, h + rise - 5, CANVAS], [1.0, 3, SEAM],
				[0.92, -5, SEAM], [-0.92, -5, SEAM]]:
			# Compression folds get stronger towards the bound edges.
			# Keep the crown and the fastener rows at their design height.
			var u: float = pair[0]
			var wrinkle := sin(p.z * 0.092 + p.x * 0.031 + u * 8.0) * sin(p.z * 0.044 + u * 2.0)
			var rise_mm := 3.8 * wrinkle * smoothstep(0.50, 0.87, absf(u)) if pair[1] > 4 and not dark else 0.0
			cross.append(p + Vector3.UP * w * u + face * (pair[1] + rise_mm))
			if sections.is_empty():
				var shade := 0.15 * smoothstep(0.60, 0.94, absf(u)) if pair[2] == CANVAS else 0.0
				colours.append(Color(pair[2]).darkened(0.77 if dark else shade))
		sections.append(cross)
	_loft(sections, colours, back)


# A three-dimensional ribbon with a woven selvedge and a darker return
# under the top ply, fitted to the supports and adjuster at each end.
func _belt(path: PackedVector3Array, width: float, normal := Vector3.RIGHT) -> void:
	var sections := []
	var edge := STRAP.darkened(0.35)
	var colours := PackedColorArray([edge, BINDING, STRAP.darkened(0.18), STRAP,
		BINDING, edge, edge, edge])
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var across := tangent.cross(normal).normalized()
		var face := across.cross(tangent)
		var ring := PackedVector3Array()
		for offset: Vector2 in [Vector2(-0.5, 0), Vector2(-0.47, 1), Vector2(-0.42, 1.3),
				Vector2(0.42, 1.3), Vector2(0.47, 1), Vector2(0.5, 0),
				Vector2(0.49, -2.5), Vector2(-0.49, -2.5)]:
			ring.append(path[i] + across * width * offset.x + face * offset.y)
		sections.append(ring)
	_loft(sections, colours)


func _place(part: Fittings, p: Vector3, axis: Vector3, across: Vector3) -> void:
	_metal.append_from(part.mesh(), 0, Transform3D(Basis(across, axis.cross(across), axis), p * 0.001))


func _rod(a: Vector3, b: Vector3, radius: float, colour := ALLOY) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var tube := Fittings.new()
	tube.turned([[radius, 0], [radius, a.distance_to(b), colour]], 10, Vector2.ZERO, false)
	_place(tube, a, axis, axis.cross(ref).normalized())


func _cushions() -> void:
	# A dark contoured helmet rest is held on struts above the shoulder
	# reels, inside the open arch.
	_pad(Vector3(502, 0, 0), Vector3.BACK, [
		[-665, 80, 12, 5], [-658, 95, 38, 12], [-641, 107, 58, 24],
		[-625, 109, 62, 28], [-586, 108, 64, 28], [-565, 101, 60, 22],
		[-553, 94, 46, 12], [-548, 84, 18, 5]], true)
	_pad(Vector3(478, 0, 0), Vector3.BACK, [
		[-379, 204, 16, 6], [-374, 213, 35, 7], [-361, 216, 44, 10],
		[-318, 232, 42, 14], [-294, 255, 40, 16], [-253, 260, 39, 17],
		[-200, 260, 37, 16], [-164, 256, 36, 15], [-110, 253, 35, 17],
		[-45, 246, 34, 16], [32, 242, 35, 17], [104, 242, 38, 18],
		[174, 241, 37, 16], [240, 237, 32, 16], [270, 226, 26, 15],
		[285, 215, 18, 10], [288, 212, 13, 4]], false, true)
	# Split folds at hip and knee. The lower canvas is narrower than
	# the seat pan, with a gap before the independently formed footplates.
	_pad(HIP, THIGH, [[24, 195, 19, 6], [34, 212, 40, 12], [65, 220, 42, 14],
		[130, 222, 35, 18], [220, 219, 32, 18], [313, 210, 34, 16],
		[397, 190, 36, 13], [451, 176, 33, 9], [465, 169, 18, 4]])
	_pad(KNEE, CALF, [[-14, 172, 15, 6], [-5, 181, 29, 9], [30, 182, 33, 11],
		[90, 183, 30, 13], [146, 181, 32, 13], [185, 178, 31, 10],
		[197, 174, 27, 6], [202, 167, 14, 5]])
	for row: Vector2 in [Vector2(-235, 516), Vector2(-110, 513), Vector2(29, 513), Vector2(165, 515)]:
		for y in [-155, 0, 155]:
			_snap(Vector3(row.y + (4 if y else 0), y, row.x), Vector3.RIGHT)
	for y in [-110, 0, 110]:
		var thigh_face := Vector3.UP.cross(THIGH)
		for dist in [145, 313]:
			_snap(HIP + Vector3.UP * y + THIGH * dist + thigh_face * (37 if y else 34), thigh_face)
		for off: Vector2 in [Vector2(66, 31), Vector2(161, 32)]:
			var front := Vector3.UP.cross(CALF)
			_snap(KNEE + Vector3.UP * y + CALF * off.x + front * (off.y + (3 if y else 0)), front)


func _snap(p: Vector3, front: Vector3) -> void:
	var stud := Fittings.new()
	stud.turned([[8, -5], [8, 0.8, SEAM], [6, 2.2, SILVER], [4, 2.9, STEEL]], 8)
	_place(stud, p, front, Vector3.UP)


func _frame() -> void:
	for side: float in SIDES:
		var out := Vector3.UP * side
		var side_rail := out * 240
		var hip := HIP + side_rail
		var knee := KNEE + out * 193
		var heel := HEEL + out * 193
		var shoulder := Vector3(454, side * 240, -305)
		_rod(shoulder, hip, 20, DARK)
		_rod(hip, knee, 19, DARK)
		_rod(knee, heel, 15, STEEL)
		for joint: Vector3 in [hip, knee, shoulder]:
			var hub := Fittings.new()
			hub.turned([[33, -19], [33, 18, DARK], [29, 22, STEEL], [23, 22, ALLOY],
				[23, 27, ALLOY], [19, 28, SILVER], [12, 28, DARK], [12, 32, STEEL]], 12)
			hub.turned([[9, 32], [8, 35, SILVER]], 6)
			_place(hub, joint, out, Vector3.RIGHT)
		var lock := Fittings.new()
		lock.block(Vector3(34, 0, 35), Vector3(86, 18, 7), Color("c06b28"), 2)
		for x in [13, 34, 55]:
			lock.turned([[5, 38], [4, 39, DARK]], 8, Vector2(x, 0))
		_place(lock, hip, out, Vector3(0.86, 0, -0.51).normalized())
		for joint: Vector3 in [shoulder, hip]:
			var aft := Vector3(1000 * CmCabin.AFT_X + 9, joint.y, joint.z - 100)
			var flange := Fittings.new()
			flange.turned([[31, 0], [31, 9, STEEL], [28, 14, ALLOY]], 10)
			_place(flange, aft - Vector3.RIGHT * 9, Vector3.RIGHT, Vector3.UP)
			_rod(aft, joint, 16, STEEL)
			_rod(aft.lerp(joint, 0.04), aft.lerp(joint, 0.53), 22)
			_rod(aft.lerp(joint, 0.48), aft.lerp(joint, 0.55), 24, DARK)
		_arch(shoulder, side)
		_footrest(side)
	for joint: Vector3 in [HIP, KNEE, HEEL]:
		var edge := Vector3.UP * (240 if joint == HIP else 193)
		_rod(joint - edge, joint + edge, 13, STEEL)


func _arch(start: Vector3, side: float) -> void:
	# A bent rectangular hoop around the crown.
	# The two slim posts carry the head pad above the sling.
	var last := start
	for yz: Vector2 in [Vector2(240, -365), Vector2(222, -423), Vector2(175, -535),
			Vector2(135, -645), Vector2(111, -696), Vector2(87, -726),
			Vector2(60, -743), Vector2(30, -752), Vector2(0, -755)]:
		var p := Vector3(454 - (yz.y + 305) * 0.12, yz.x * side, yz.y)
		var along := (p - last).normalized()
		var bar := Fittings.new()
		bar.block(Vector3.ZERO, Vector3(36, 33, p.distance_to(last) + 8), DARK, 2)
		_place(bar, (last + p) * 0.5, along, along.cross(Vector3.RIGHT).normalized())
		if p.z < -510:
			var pin := Fittings.new()
			pin.turned([[4, 14], [4, 18, STEEL], [3, 19, ALLOY]], 6)
			_place(pin, p.lerp(last, 0.55), Vector3.RIGHT, Vector3.UP)
		last = p
	var y := side * 42
	_rod(Vector3(489, y, -682), Vector3(471, y, -360), 10, STEEL)
	_rod(Vector3(487, y, -601), Vector3(523, y, -601), 14, ALLOY)
	if side > 0:
		var bridge := Fittings.new()
		bridge.block(Vector3.ZERO, Vector3(267, 43, 32), STEEL, 3)
		for x in [-110, -55, 0, 55, 110]:
			bridge.turned([[10, 15], [9, 17, ALLOY], [7, 17.5, DARK]], 8, Vector2(x, 0))
		_place(bridge, Vector3(498, 0, -682), Vector3.RIGHT, Vector3.UP)
		var clamp := Fittings.new()
		clamp.block(Vector3.ZERO, Vector3(117, 36, 39), STEEL, 4)
		for x in [-42, 42]:
			clamp.turned([[7, 19], [6, 24, SILVER]], 6, Vector2(x, 0))
		_place(clamp, Vector3(485, 0, -535), Vector3.RIGHT, Vector3.UP)
		var handle := Vector3(499, 140, -545)
		_rod(Vector3(489, 0, -535), handle, 4, ALLOY)
		var knob := Fittings.new()
		knob.turned([[6, -10], [12, -5, DARK], [12, 4, Color("c06b28")], [7, 10, Color("ed9540")]], 10)
		_place(knob, handle, Vector3.RIGHT, Vector3.UP)


func _footrest(side: float) -> void:
	var foot := HEEL + Vector3.UP * side * 82
	var plate := Fittings.new()
	plate.block(Vector3(0, 0, 0), Vector3(151, 163, 17), STEEL, 6)
	plate.block(Vector3(0, 0, 8), Vector3(139, 155, 6), ALLOY, 2)
	for y in [-42, 6, 44]:
		plate.block(Vector3(0, y, 11), Vector3(78, 17, 5), DARK, 2)
	for x in [-65, 65]:
		plate.block(Vector3(x, 0, 19), Vector3(8, 150, 20), SILVER, 2)
		for y in [-48, 48]:
			plate.turned([[4, 28], [3, 30, STEEL]], 8, Vector2(x, y))
	_place(plate, foot + Vector3.RIGHT * 25, -CALF, Vector3.UP)


func _harness() -> void:
	for side: float in SIDES:
		var reel := Fittings.new()
		reel.block(Vector3.ZERO, Vector3(91, 51, 57), DARK, 5)
		reel.block(Vector3(0, 0, 29), Vector3(55, 14, 4), STEEL, 1)
		_place(reel, Vector3(495, side * 81, -369), Vector3.RIGHT, Vector3.UP)
		# The upper straps turn over their reels and double through a
		# rectangular slide. Two loose folds bring them to the lap latch.
		var slide_z := -186.0 + side * 38
		var slide := Vector3(528, side * 77, slide_z)
		var path := PackedVector3Array([Vector3(524, side * 81, -369),
			Vector3(532, side * 81, -361), Vector3(526, side * 81, -310),
			slide + Vector3(-5, 0, -31), slide + Vector3(-5, 0, -15), slide,
			slide + Vector3(-6, 0, 14), slide + Vector3(-9, 0, 37),
			Vector3(519, side * 72, -39), Vector3(522, side * 64, 37),
			Vector3(536, side * 59, 86), Vector3(547, side * 43, 126),
			Vector3(548, side * 29, 150)])
		_belt(path, 41)
		_webbing_contact(path, 41)
		_fold(side)
		_slide(slide, Vector3.BACK)
		# Lap webbing rides over the two edges of the canvas and
		# descends to anchored loops on the rails.
		var lap := PackedVector3Array([Vector3(454, side * 243, 236),
			Vector3(506, side * 245, 234), Vector3(527, side * 235, 230),
			Vector3(534, side * 212, 224), Vector3(525, side * 165, 214),
			Vector3(532, side * 120, 205), Vector3(545, side * 79, 195),
			Vector3(548, side * 40, 186)])
		_belt(lap, 45)
		_webbing_contact(lap, 45)
		_slide(lap[5], Vector3(0, -side, -0.22).normalized())
		_rod(lap[0] - Vector3.BACK * 30, lap[0] + Vector3.BACK * 30, 22, ALLOY)
	# Interlocking metal tongues under the centre release.
	var latch := Fittings.new()
	latch.block(Vector3(0, 0, 0), Vector3(111, 41, 8), STEEL, 3)
	for side: float in SIDES:
		latch.block(Vector3(side * 28, -29, 3), Vector3(43, 28, 7), ALLOY, 2, side * 0.26)
	latch.turned([[39, -5], [39, 8, DARK], [36, 12, SILVER], [32, 12, STEEL],
		[32, 16, ALLOY], [29, 18, SILVER], [24, 18, DARK]], 20)
	latch.block(Vector3(0, 0, 23), Vector3(21, 54, 11), ALLOY, 4)
	latch.turned([[8, 28], [7, 30, SILVER]], 8)
	latch.block(Vector3(0, 0, 30), Vector3(10, 2, 1), DARK)
	_place(latch, Vector3(549, 0, 178), Vector3.RIGHT, Vector3.UP)


func _slide(p: Vector3, tangent: Vector3) -> void:
	var slide := Fittings.new()
	for sign_y: float in SIDES:
		slide.block(Vector3(sign_y * 25, 0, 0), Vector3(7, 41, 9), ALLOY, 2)
		slide.block(Vector3(0, sign_y * 17, 0), Vector3(49, 6, 7), SILVER, 1.5)
	slide.block(Vector3(0, 0, -4), Vector3(49, 10, 7), STEEL, 1.5)
	_place(slide, p, Vector3.RIGHT, tangent.cross(Vector3.RIGHT))


# A folded return on the front of the shoulder strap. Stitch the box
# and diagonals on the same fabric batch without decals or text meshes.
func _fold(side: float) -> void:
	var start := Vector3(535, side * 81, -360)
	var end := Vector3(530, side * 81, -302)
	_belt(PackedVector3Array([Vector3(524, side * 81, -363), start, end]), 40)
	var edge := Vector3.UP * 14
	var top := start.lerp(end, 0.18) + Vector3.RIGHT * 1.9
	var bottom := start.lerp(end, 0.93) + Vector3.RIGHT * 1.9
	var corners := [top - edge, top + edge, bottom + edge, bottom - edge]
	for line in [[0, 1], [1, 2], [2, 3], [3, 0], [0, 2], [1, 3]]:
		var a: Vector3 = corners[line[0]]
		var b: Vector3 = corners[line[1]]
		var strip := (b - a).cross(Vector3.RIGHT).normalized() * 0.7
		for p in [a - strip, b - strip, b + strip, a - strip, b + strip, a + strip]:
			_cloth.set_color(Color("deb693"))
			_vertex(p, false)
