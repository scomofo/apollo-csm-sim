## Columbia scanning telescope (left) and sextant (right). The clear
## apertures and three readout windows are disconnected regions of one
## mesh sampling a common optical image. There is no rectangular display
## between the tubes. The mechanical profiles are estimates in millimetres.
extends Node3D

const ImageView := preload("res://src/presentation/cm_optics_view.gd")
const Fittings := preload("res://scenes/controls/cm_hardware.gd")
const CENTRES_MM := [-110.0, 110.0]
const FIELD_MM := 35.0
const GLASS_DEPTH_MM := 53.0
const WINDOW_MM := Vector2(49, 13.25)
const ROWS_MM := [35, -5, -45]
const SEGMENTS := 48
const BLACK := Color("101015")
const RUBBER := Color("292729")
const RIM := Color("423f3d")

@export var channel: String = "optics"

var view: OpticsView
var viewport: SubViewport

static var _barrels: ArrayMesh
static var _fields: ArrayMesh


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "View"
	viewport.size = ImageView.PIXELS
	viewport.transparent_bg = false
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var bg := ColorRect.new()
	bg.color = Color("090a0b")
	bg.size = Vector2(viewport.size)
	viewport.add_child(bg)
	view = ImageView.new()
	view.size = bg.size
	viewport.add_child(view)
	if _fields == null:
		_build_meshes()
	var cups := MeshInstance3D.new()
	cups.name = "Eyecups"
	cups.mesh = _barrels
	cups.material_override = CabinMaterials.get_material("cm_fittings")
	cups.set_meta("visual_only", true)
	add_child(cups)
	var face := MeshInstance3D.new()
	face.name = "Face"
	face.mesh = _fields
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = viewport.get_texture()
	face.material_override = mat
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(face)
	# These legends belong to the instrument, between its raised bores.
	# The printed names stay legible when the powered digits go blank.
	for i in ROWS_MM.size():
		var text: String = ["SHAFT", "TRUNNION", "OPTICS"][i]
		CockpitLayout.heading(self, "Window" + str(i), text, Vector2(0, ROWS_MM[i] + 15.5), 1, 14.6, 4.5)


## Aim the two bores at the navigator's design eye. Preserve vertical
## orientation in each field. Positive image X still follows the shaft.
static func axis_mm(x: float) -> Transform3D:
	# LEB-122 datum to eye = 480 mm. Instrument centre = (-90, 120).
	var p := Vector3(x, 0, 0)
	var n := (Vector3(90, -120, 480) - p).normalized()
	var right := Vector3.UP.cross(n).normalized()
	return Transform3D(Basis(right, n.cross(right), n), p)


static func _build_meshes() -> void:
	var cups := Fittings.new()
	var live := SurfaceTool.new()
	live.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CENTRES_MM.size():
		var pose := axis_mm(CENTRES_MM[i])
		_eyecup(cups, pose)
		var uv: Vector2 = ImageView.CENTRES[i]
		for j in SEGMENTS:
			for p: Vector2 in [Vector2.ZERO, Vector2.from_angle((j + 1) * TAU / SEGMENTS),
					Vector2.from_angle(j * TAU / SEGMENTS)]:
				var local := Vector3(p.x * FIELD_MM, p.y * FIELD_MM, GLASS_DEPTH_MM)
				_pixel(live, pose * local, uv + Vector2(p.x, -p.y) * ImageView.RADIUS)
	for i in ROWS_MM.size():
		var box: Rect2 = ImageView.WINDOWS[i]
		for p: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			var xy := (p - Vector2.ONE * 0.5) * WINDOW_MM
			_pixel(live, Vector3(xy.x, ROWS_MM[i] - xy.y, 14.5), box.position + p * box.size)
	_barrels = cups.mesh()
	live.index()
	_fields = live.commit()


static func _pixel(live: SurfaceTool, mm: Vector3, pixel: Vector2) -> void:
	live.set_uv(pixel / Vector2(ImageView.PIXELS))
	live.add_vertex(mm * 0.001)


## Swivel transitions at the base, fluted focus collars and rolled
## rubber lips. The nose side is relieved and the brow rises above
## the lens. Inside, the matte baffles end behind the live surface.
static func _eyecup(part: Fittings, pose: Transform3D) -> void:
	var previous := PackedVector3Array()
	for step in [[48, 10, BLACK], [45, 34, RUBBER], [45, 37, RIM],
			[47, 38, BLACK], [47, 45, RIM], [44, 46, RUBBER],
			[44, 48, Color("a08c69")], [43, 49, BLACK], [44, 53, RUBBER],
			[47, 58, RUBBER], [48, 61, RIM], [47, 63, RUBBER], [44, 64, RUBBER],
			[41, 63, RUBBER], [39, 61, BLACK], [38, 56, BLACK],
			[37, 55, RIM], [36, 54, Color("34414a")], [35, 53, BLACK], [34.7, 52, BLACK]]:
		var ring := PackedVector3Array()
		for j in SEGMENTS:
			var d := Vector2.from_angle(TAU * j / SEGMENTS)
			var depth: float = step[1]
			var radius: float = step[0]
			if depth == 38 or depth == 45:
				radius += 1.3 if j % 2 == 0 else 0.0
			var brim := clampf((depth - 54.0) / 10.0, 0.0, 1.0)
			depth += brim * (7 * d.y + 2 * signf(pose.origin.x) * d.x)
			var p := pose * Vector3(d.x * radius, d.y * radius, depth)
			if previous.is_empty():
				p = pose.origin + Vector3(d.x * radius, d.y * radius, depth)
			ring.append(p)
		if not previous.is_empty():
			part._join(previous, ring, step[2])
		previous = ring
