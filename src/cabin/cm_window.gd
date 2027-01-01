## CM window insert in body axes. NASA TN D-6721 pp. 3–4, figs. 1–6:
## aluminium retainer, anti-glare liner, recessed plane at the pressure
## pane. AOH Vol 1 §2.12.4.1.1 identifies the five windows. Orientation,
## corner radii, recess, screw layout and finishes are [estimated].
extends RefCounted

const SEGMENTS := 64
const SIDE_SKIRT := 0.065
const RDV_SKIRT := 0.045
const PANE_DEPTH := 0.035
const SEAL_WIDTH := 0.006
const INCH := 0.0254
## AOH Block II Vol 1 §1.3.2.6.3, p. 1-40, pressure stack only.
## The separate 0.70 inch heat-shield pane has no sourced offset here.
const PANE_THICKNESS := 0.25 * INCH
const PANE_GAP := 0.10 * INCH

static var _seat_finish: StandardMaterial3D
var _id: String
var _radial: Vector3
var _centre: Vector3
var _half_size: Vector2


func build(cabin: Node3D, window_name: String) -> void:
	_id = window_name
	_centre = CmCabin.window_point(_id, Vector2.ZERO)
	_radial = Vector3(0, _centre.y, _centre.z).normalized()
	# Apollo Command Module News Reference pp. 45, 47. Apply the
	# approximate envelopes to the clear glass at the pressure seat.
	# Choosing the longer triangle axis along the vessel is [estimated].
	match _id:
		"Hatch":
			_half_size = Vector2.ONE * 4.5 * INCH
		"LeftSide", "RightSide":
			_half_size = Vector2.ONE * 6.5 * INCH
		_:
			# Two triangle terms contribute at each rounded corner.
			# The aft edge still reaches -1, while the tip and the
			# transverse extremes reach only 2^(-1/12) of full span.
			var corner := pow(2.0, -1.0 / 12.0)
			_half_size = Vector2(13.0 / (1.0 + corner), 4.0 / corner) * INCH
	_half_size += Vector2.ONE * SEAL_WIDTH

	var root := Node3D.new()
	root.name = _id + "Retainer"
	cabin.add_child(root)
	var skirt := PackedVector3Array()
	for i in SEGMENTS:
		var ray := _square(i)
		if _id == "Hatch":
			# Carry the hatch skin all the way to the perimeter seal.
			skirt.append(CmCabin.hatch_rim(ray, -0.003))
		else:
			# The smaller forward skirt clears the adjacent hatch latches.
			var overlap := RDV_SKIRT if _id.ends_with("Rendezvous") else SIDE_SKIRT
			skirt.append(CmCabin.window_point(_id, ray, overlap, -0.001))
	var lip := _loop(0.0, -0.004)
	var pane := _loop(0.0, PANE_DEPTH, true)
	_bands(root, "Lining", "bulkhead" if _id == "Hatch" else "wall", [skirt, _loop(0.031, -0.002)])
	_bands(root, "Gasket", "window_seal", [lip, _loop(0.034, -0.004)])
	_bands(root, "Retainer", "window_frame", [lip, _loop(0.006, -0.014),
		_loop(0.028, -0.014), _loop(0.032, -0.004)])
	_bands(root, "Recess", "window_seal", [lip, pane])
	# Only the seating ring and exposed edge of the glass are drawn.
	# Keep the clear area transparent to both the stars and sunlight.
	var edge := _loop(-SEAL_WIDTH, PANE_DEPTH, true)
	# The hull scan shows an ochre strip behind the dark anti-glare
	# liner. Colour and location on the visible seat are estimates.
	_bands(root, "PressureSeal", "window_frame" if _id == "Hatch" else "seat", [pane, edge])
	var normal := (Vector3.RIGHT * CmCabin.VESSEL_SLOPE + _radial).normalized()
	var stack := [edge]
	for offset in [PANE_THICKNESS, PANE_THICKNESS + PANE_GAP, 2 * PANE_THICKNESS + PANE_GAP]:
		var layer := PackedVector3Array()
		for p in edge:
			layer.append(p + normal * offset)
		stack.append(layer)
	_bands(root, "PaneEdges", "glass", stack)
	_fasteners(root, _loop(0.017, -0.015))


## A common set of rays connects the square cut to the shaped aperture
## without crossed edges or T-junctions.
static func _square(index: int) -> Vector2:
	var corner := Vector2(-1, -1)
	var side := SEGMENTS / 4
	return (corner + Vector2(2.0 * (index % side) / side, 0)).rotated((index / side) * PI / 2.0)


## Intersect a ray with a circle, rounded square or rounded triangle.
## The triangle's half-planes are -u <= 1 and u +/- 2v <= 1. The 12th
## power rounds the three corners without changing the straight edges.
func _outline(ray: Vector2) -> Vector2:
	match _id:
		"Hatch":
			return ray.normalized()
		"LeftSide", "RightSide":
			return ray / pow(pow(ray.x, 8) + pow(ray.y, 8), 1.0 / 8.0)
		_:
			var d := pow(maxf(0, -ray.x), 12) + pow(maxf(0, ray.x + 2 * ray.y), 12) + pow(maxf(0, ray.x - 2 * ray.y), 12)
			return ray / pow(d, 1.0 / 12.0)


## Each retainer lies on the cone. At the far end of the liner, the
## pressure pane lies on a single tangent plane. Positive depth is out.
func _loop(margin: float, depth: float, planar: bool = false) -> PackedVector3Array:
	var points := PackedVector3Array()
	var along := (Vector3.RIGHT - _radial * CmCabin.VESSEL_SLOPE).normalized()
	var across := Vector3.RIGHT.cross(_radial)
	var size := _half_size + Vector2.ONE * margin
	var recess := _radial * depth
	if planar and _id.ends_with("Rendezvous"):
		# [estimated] A radial recess clips the inboard eye at the
		# narrow end. Centre the far aperture where the design eye's
		# sightline through the socket meets the pressure plane.
		var eye := CmCabin.EYE_CDR if _id == "LeftRendezvous" else CmCabin.EYE_LMP
		var sight := _centre - eye
		var normal := Vector3.RIGHT * CmCabin.VESSEL_SLOPE + _radial
		recess = sight * (depth / normal.dot(sight))
	for i in SEGMENTS:
		var uv := _outline(_square(i)) * size
		var p := _centre + along * uv.x + across * uv.y + recess
		if not planar:
			# Keep x and the transverse distance fixed as the rim wraps.
			var radius := CmCabin.wall_radius(p.x) + depth
			p += _radial * (sqrt(radius * radius - uv.y * uv.y) - radius)
		points.append(p)
	return points


## Batch adjoining strips of a material. No pane or fastener adds a
## collision shape in front of a control.
static func _bands(root: Node3D, node_name: String, role: String, loops: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in range(1, loops.size()):
		if role == "glass":
			# Edge tint [estimated] and dark spacer, batched in a single draw.
			st.set_color(Color("0a1012") if band == 2 else Color("557477"))
		var a: PackedVector3Array = loops[band - 1]
		var b: PackedVector3Array = loops[band]
		for i in SEGMENTS:
			var j := (i + 1) % SEGMENTS
			for p in [a[i], a[j], b[j], a[i], b[j], b[i]]:
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	if role == "glass":
		var glass := StandardMaterial3D.new()
		glass.vertex_color_use_as_albedo = true
		glass.vertex_color_is_srgb = true
		glass.roughness = 0.19
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = glass
	elif role == "seat":
		if _seat_finish == null:
			_seat_finish = CabinMaterials.get_material("window_seal").duplicate()
			_seat_finish.albedo_color = Color("ad641e")
			_seat_finish.roughness = 0.73
		mi.material_override = _seat_finish
	else:
		mi.material_override = CabinMaterials.get_material(role)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	root.add_child(mi)


## Space slotted fasteners by distance around the actual outline. An
## angular step alone would crowd them along the triangle's short side.
static func _fasteners(root: Node3D, points: PackedVector3Array) -> void:
	var path := Curve3D.new()
	path.bake_interval = 0.003
	for p in points:
		path.add_point(p)
	path.add_point(points[0])
	var head := CylinderMesh.new()
	head.top_radius = 0.0035
	head.bottom_radius = 0.0035
	head.height = 0.002
	head.radial_segments = 12
	var slot := BoxMesh.new()
	slot.size = Vector3(0.005, 0.0004, 0.0009)
	for part in ["Heads", "Slots"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = head if part == "Heads" else slot
		mm.instance_count = 12
		for i in mm.instance_count:
			var p := path.sample_baked(path.get_baked_length() * (i + 0.5) / mm.instance_count)
			var radial := Vector3(0, p.y, p.z).normalized()
			var along := (Vector3.RIGHT - CmCabin.VESSEL_SLOPE * radial).normalized()
			var normal := -(Vector3.RIGHT * CmCabin.VESSEL_SLOPE + radial).normalized()
			var axes := Basis(along, normal, along.cross(normal))
			if part == "Slots":
				p += normal * 0.0011
			mm.set_instance_transform(i, Transform3D(axes, p))
		var batch := MultiMeshInstance3D.new()
		batch.name = "Fastener" + part
		batch.multimesh = mm
		batch.material_override = CabinMaterials.get_material("fastener" if part == "Heads" else "window_seal")
		root.add_child(batch)
