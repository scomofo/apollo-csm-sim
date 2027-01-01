## Crew fixtures built in CM body axes. AOH Vol 1 §3 and NASA TN D-7440
## give the station arrangement. Supports, restraint paths, latch details,
## stowage, colours and all dimensions are [estimated]. Static fixtures,
## with no collision shapes or implied switches. The armrest controllers
## still use HandControllerInput.
extends RefCounted

var _box := BoxMesh.new()
var _tube := CylinderMesh.new()
var _batches := {}
var _finishes := {}


func build(cabin: Node3D) -> void:
	_tube.radial_segments = 10
	_tube.rings = 0
	_tube.top_radius = 1
	_tube.bottom_radius = 1
	_tube.height = 1
	_finishes["Webbing"] = _fabric(Color(0.30, 0.26, 0.18))
	_finishes["Canvas"] = _fabric(Color(0.64, 0.61, 0.51))
	_finishes["Release"] = _fabric(Color(0.59, 0.105, 0.045))
	for y in CmCabin.COUCH_Y:
		_couch(y)
	_finish(cabin, "CrewCouches")
	_controller(CmCabin.EYE_CDR.y + 0.29, true)
	_controller(CmCabin.EYE_CDR.y - 0.29, false)
	_finish(cabin, "HandControllers")
	_hatch()
	_finish(cabin, "CrewHatch")
	_stowage()
	_finish(cabin, "SideStowage")


static func _fabric(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.9
	return mat


## Merge the repeated pads, rails and fittings by material at construction
## time. Each material costs one surface per assembly, across all seats.
func _add(role: String, mesh: Mesh, pose: Transform3D) -> void:
	if not _batches.has(role):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[role] = st
	(_batches[role] as SurfaceTool).append_from(mesh, 0, pose)


func _finish(cabin: Node3D, assembly: String) -> void:
	var root := Node3D.new()
	root.name = assembly
	cabin.add_child(root)
	for role in _batches:
		var mi := MeshInstance3D.new()
		mi.name = role
		mi.mesh = (_batches[role] as SurfaceTool).commit()
		mi.material_override = _finishes[role] if _finishes.has(role) else CabinMaterials.get_material(role)
		root.add_child(mi)
	_batches.clear()


func _block(role: String, centre: Vector3, size: Vector3, axes: Basis = Basis.IDENTITY) -> void:
	_add(role, _box, Transform3D(axes * Basis.from_scale(size), centre))


## Cylinders have their axis along local Y.
func _bar(role: String, a: Vector3, b: Vector3, radius: float) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK
	var x := axis.cross(ref).normalized()
	var basis := Basis(x * radius, b - a, x.cross(axis) * radius)
	_add(role, _tube, Transform3D(basis, (a + b) * 0.5))


## A strip in the plane normal to the given face direction.
func _strip(role: String, a: Vector3, b: Vector3, depth: float, width: float, normal: Vector3 = Vector3.RIGHT) -> void:
	var along := (b - a).normalized()
	var across := along.cross(normal).normalized()
	var basis := Basis(across.cross(along), across, along)
	_block(role, (a + b) * 0.5, Vector3(depth, width, a.distance_to(b)), basis)


func _couch(y: float) -> void:
	var head := Vector3(0.49, y, -0.70)
	var hip := Vector3(0.49, y, 0.31)
	var knee := Vector3(0.90, y, 0.58)
	var foot := Vector3(0.79, y, 0.99)
	# Split back and thigh pads, with rolled edges, a padded headrest and
	# individual calf supports. Leave the LEB sightline above the feet.
	_strip("Canvas", head, hip, 0.034, 0.47)
	_strip("couch", head + Vector3.BACK * 0.16, hip, 0.059, 0.388)
	_strip("couch", hip, knee, 0.052, 0.43)
	_bar("couch", head + Vector3(0.05, -0.145, 0.07), head + Vector3(0.05, 0.145, 0.07), 0.070)
	for side in [-1.0, 1.0]:
		var edge: Vector3 = Vector3.UP * side
		var rail := edge * 0.24 - Vector3.RIGHT * 0.036
		_bar("couch", head + edge * 0.208, hip + edge * 0.208, 0.031)
		_bar("couch_frame", head + rail, hip + rail, 0.016)
		_bar("couch_frame", hip + rail, knee + rail, 0.016)
		_bar("couch_frame", knee + rail, foot + rail, 0.014)
		_strip("couch", knee + edge * 0.113, foot + edge * 0.113, 0.049, 0.195)
		var ankle := knee.lerp(foot, 0.79) + edge * 0.113
		var face := (foot - knee).normalized().cross(Vector3.DOWN)
		_strip("Webbing", ankle + face * 0.027 - edge * 0.10,
			ankle + face * 0.027 + edge * 0.10, 0.007, 0.04, face)
		# Pivot pins and triangulated supports to the aft bulkhead.
		for joint in [hip + rail, knee + rail]:
			_bar("fastener", joint - edge * 0.018, joint + edge * 0.018, 0.033)
			_bar("bezel", joint + edge * 0.018, joint + edge * 0.023, 0.014)
		for z in [-0.45, 0.30]:
			_bar("couch_frame", Vector3(CmCabin.AFT_X, y + rail.y, z - 0.11), Vector3(0.454, y + rail.y, z), 0.017)
		# Shoulder and lap webbing laid on the empty seat. Their metal
		# slides and tongues meet a rotary buckle above the hip.
		var start := Vector3(0.528, y + side * 0.142, -0.493)
		var stop := Vector3(0.528, y + side * 0.017, 0.166)
		_strip("Webbing", start, stop, 0.009, 0.045)
		_strip("Webbing", Vector3(0.525, y + side * 0.236, 0.23), stop, 0.012, 0.049)
		var slide := start.lerp(stop, 0.34)
		for z in [-0.013, 0.013]:
			_block("fastener", slide + Vector3(0.006, 0, z), Vector3(0.009, 0.061, 0.006))
		for off in [-0.028, 0.028]:
			_block("fastener", slide + Vector3(0.006, off, 0), Vector3(0.009, 0.006, 0.03))
	for joint in [head, hip, foot]:
		_bar("couch_frame", joint + Vector3(-0.036, -0.24, 0), joint + Vector3(-0.036, 0.24, 0), 0.014)
	_block("bezel", foot, Vector3(0.148, 0.46, 0.018))
	_bar("fastener", Vector3(0.523, y, 0.166), Vector3(0.551, y, 0.166), 0.047)
	_bar("bezel", Vector3(0.551, y, 0.166), Vector3(0.558, y, 0.166), 0.032)
	_block("Release", Vector3(0.562, y, 0.166), Vector3(0.009, 0.018, 0.049))


## Rotation on the commander's right, translation on the left
## (AOH Vol 1 §3 p. 3-9 and NASA TN D-7884).
func _controller(y: float, rotation: bool) -> void:
	var rail_y := CmCabin.EYE_CDR.y + (0.24 if rotation else -0.24)
	for z in [-0.03, 0.24]:
		_bar("couch_frame", Vector3(0.46, rail_y, z), Vector3(0.46, y, z), 0.014)
	_bar("couch_frame", Vector3(0.46, y, -0.03), Vector3(0.56, y, 0.055), 0.014)
	_bar("couch_frame", Vector3(0.46, y, 0.24), Vector3(0.56, y, 0.21), 0.014)
	_block("couch_frame", Vector3(0.56, y, 0.09), Vector3(0.044, 0.079, 0.305))
	_block("dsky_case", Vector3(0.592, y, 0.12), Vector3(0.034, 0.086, 0.089))
	_bar("fastener", Vector3(0.607, y, 0.12), Vector3(0.651, y, 0.12), 0.015)
	for i in 4:
		var x := 0.612 + i * 0.008
		_bar("panel_edge", Vector3(x, y, 0.12), Vector3(x + 0.006, y, 0.12), 0.037 - i * 0.004)
	if rotation:
		_bar("dsky_case", Vector3(0.641, y, 0.12), Vector3(0.753, y, 0.095), 0.024)
		_block("dsky_case", Vector3(0.75, y, 0.095), Vector3(0.052, 0.055, 0.068))
		_bar("Release", Vector3(0.755, y, 0.061), Vector3(0.755, y, 0.055), 0.01)
	else:
		_bar("dsky_case", Vector3(0.64, y, 0.12), Vector3(0.706, y, 0.12), 0.017)
		_bar("dsky_case", Vector3(0.706, y - 0.061, 0.12), Vector3(0.706, y + 0.061, 0.12), 0.021)


## Closed unified crew hatch around window 3. The seal and stiffening
## ring hug the shell. Latches and grips stand proud of it, outside the
## clear opening. Their paths are schematic, not moving mechanisms.
func _hatch() -> void:
	var last := Vector3.ZERO
	for i in 65:
		var angle := TAU * i / 64.0
		var d := Vector2(cos(angle), sin(angle))
		var p := CmCabin.hatch_rim(d, -0.008)
		if i > 0:
			_bar("window_seal", last, p, 0.018)
			_bar("couch_frame", last + Vector3.BACK * 0.018, p + Vector3.BACK * 0.018, 0.014)
		last = p
	# AOH Vol 1 §1.3.2.6.1 p. 1-38 gives 15 peripheral latches.
	# Spacing and linkage geometry are estimates based on fig. 1-23.
	for i in 15:
		var angle := TAU * i / 15.0
		var d := Vector2(cos(angle), sin(angle))
		var base := CmCabin.hatch_rim(d, -0.033)
		var radial := Vector3(0, base.y, base.z).normalized()
		var inward := -(Vector3.RIGHT * CmCabin.VESSEL_SLOPE + radial).normalized()
		var across := Vector3.RIGHT.cross(radial)
		var latch := Basis(across.cross(inward), across, inward) * Basis(Vector3.BACK, angle)
		_block("bulkhead", base, Vector3(0.098, 0.047, 0.058), latch)
		_bar("fastener", base, base + inward * 0.037, 0.016)
		_bar("dsky_case", base + inward * 0.037, base + inward * 0.041, 0.009)
	for side in [-1.0, 1.0]:
		var a := CmCabin.window_point("Hatch", Vector2(-0.69, side), 0.113, -0.017)
		var b := CmCabin.window_point("Hatch", Vector2(0.69, side), 0.113, -0.017)
		var offset := Vector3.BACK * 0.079
		for p in [a, b]:
			_bar("fastener", p - Vector3.BACK * 0.02, p + offset, 0.015)
			_bar("couch_frame", p - Vector3.BACK * 0.01, p + Vector3.BACK * 0.012, 0.032)
		_bar("couch_frame", a + offset, b + offset, 0.015)
		_bar("dsky_case", a.lerp(b, 0.17) + offset, a.lerp(b, 0.83) + offset, 0.019)
	# Interior lever on the aft edge. Short stiffeners follow the
	# axial taper across the hatch between the catches and the window.
	var inward := Vector3(-CmCabin.VESSEL_SLOPE, 0, 1).normalized()
	var lever := CmCabin.window_point("Hatch", Vector2(-1, 0), 0.064, -0.004)
	_bar("couch_frame", lever, lever + inward * 0.032, 0.066)
	_bar("dsky_case", lever + inward * 0.032, lever + inward * 0.056, 0.042)
	var pivot := lever + inward * 0.064
	_bar("fastener", pivot, pivot + Vector3.UP * 0.196, 0.014)
	_bar("dsky_case", pivot + Vector3.UP * 0.112, pivot + Vector3.UP * 0.195, 0.022)
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var a := CmCabin.hatch_rim(Vector2(end * 0.70, side), -0.024)
			var b := CmCabin.window_point("Hatch", Vector2(end * 0.70, side * 0.65), 0.054, -0.014)
			_strip("bulkhead", a, b, 0.044, 0.036, inward)


## Two canvas stowage bags below each side window, cinched to the wall.
func _stowage() -> void:
	for side in [-1.0, 1.0]:
		for x in [0.62, 1.04]:
			var radial := Vector3(0, side, 0.39).normalized()
			var p: Vector3 = Vector3.RIGHT * x + radial * (CmCabin.wall_radius(x) - 0.080)
			var along := (Vector3.RIGHT - radial * CmCabin.VESSEL_SLOPE).normalized()
			var inward := -(radial + Vector3.RIGHT * CmCabin.VESSEL_SLOPE).normalized()
			var frame := Basis(along, inward.cross(along), inward)
			_block("Canvas", p, Vector3(0.399, 0.333, 0.137), frame)
			_block("couch", p + frame * Vector3(0, 0, 0.074), Vector3(0.382, 0.30, 0.022), frame)
			for u in [-0.119, 0.119]:
				_block("Webbing", p + frame * Vector3(u, 0, 0.085), Vector3(0.032, 0.315, 0.009), frame)
				_block("fastener", p + frame * Vector3(u, 0, 0.092), Vector3(0.042, 0.027, 0.009), frame)
