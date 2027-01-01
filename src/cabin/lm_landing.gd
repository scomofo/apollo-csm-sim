## A matched pair of estimated landing and rendezvous instrument cases on the centre
## bridge. Each has two independently suspended pointers, with
## one shared scale texture for the two crew and both eyes.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const Face := preload("res://src/cabin/lm_landing_face.gd")
const Feed := preload("res://src/cabin/lm_landing_data.gd")
const Rendezvous := preload("res://src/cabin/lm_rendezvous_data.gd")
const INK := [Color.BLACK, Color("ce8447"), Color("f9d5a2"), Color("fff2d6")]
var face := Face.new()
var viewport := SubViewport.new()
var _material := ShaderMaterial.new()
var _blades: Array[MeshInstance3D] = []
var _pointer_ink := StandardMaterial3D.new()
var _designator: MeshInstance3D
var _last_ink := Color.TRANSPARENT


func build(cabin: LmCabin) -> void:
	viewport.name = "LandingScales"
	viewport.size = Face.SIZE * Face.PX
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.add_child(face)
	cabin.add_child(viewport)
	_material.shader = preload("res://src/cabin/lm_landing.gdshader")
	_material.set_shader_parameter("scale_map", viewport.get_texture())
	_pointer_ink.albedo_color = Color("ffc15a")
	_pointer_ink.emission_enabled = true
	_pointer_ink.roughness = 0.56
	var unit := _housing()
	var other := unit.duplicate() as Node3D
	for station in [unit, other]:
		var side := -1 if station == unit else 1
		station.name = "LandingCDR" if side < 0 else "LandingLMP"
		station.transform = Transform3D(LmCabin.face(27 * side, 0), Vector3(-1.45, side * 0.108, 1.512))
		cabin.add_child(station)
		_blades.append(station.get_node("Forward"))
		_blades.append(station.get_node("Right"))
	# A small chevron beside the fixed graduation. Its angle is the
	# LGC's landing point designator angle as seen from the CDR station.
	var cue := Hardware.new()
	for side in [-1, 1]:
		cue.block(Vector3(-2, side * 1.9, 0), Vector3(7, 1.25, 0.65), Color.WHITE, 0.1, -side * PI / 4)
	_designator = cue.mount(cabin.get_node("LPD"), "ApproachCue")
	_designator.basis = LmCabin.FACE_BASIS
	var marker := StandardMaterial3D.new()
	marker.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.albedo_color = Color("ffde6a")
	_designator.material_override = marker
	_designator.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_designator.hide()
	for blade in _blades:
		blade.hide()


func _housing() -> Node3D:
	var mount := Node3D.new()
	var fittings := Hardware.new()
	fittings.block(Vector3(0, 0, -23), Vector3(179, 216, 45), Hardware.DARK, 4)
	fittings.block(Vector3(0, 0, -4), Vector3(184, 222, 8), Hardware.STEEL, 2.7)
	for s in [-1, 1]:
		fittings.block(Vector3(88 * s, 0, 1), Vector3(6, 214, 5), Hardware.ENAMEL, 1)
		fittings.block(Vector3(0, 107 * s, 1), Vector3(176, 6, 5), Hardware.ENAMEL, 1)
		for row in [-1, 0, 1]:
			fittings.screw(Vector3(88 * s, row * 105, 3.5), row + 0.64 * s)
	# Tape rails, recessed readouts and the cross-pointer's stepped rim.
	for x in [-82, -42.5, -2]:
		fittings.block(Vector3(x, 0, 1.4), Vector3(2.4, 112, 3.6), Hardware.RIM, 0.6)
	for y in [72.5, -68]:
		fittings.block(Vector3(0, y, 1), Vector3(169, 1.5, 2.5), Hardware.RIM, 0.4)
	fittings.turned([[41, 0], [41, 2, Hardware.RUBBER], [39, 4, Hardware.STEEL],
		[37.5, 4, Hardware.POLISH], [36.7, 0.5, Hardware.DARK]], 64, Vector2(42, 12), false)
	fittings.mount(mount, "Case")
	var quad := QuadMesh.new()
	quad.size = Vector2(Face.SIZE) * 0.001
	var sheet := MeshInstance3D.new()
	sheet.name = "Scales"
	sheet.mesh = quad
	sheet.position.z = 0.0005
	sheet.material_override = _material
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mount.add_child(sheet)
	for vertical in [false, true]:
		var needle := Hardware.new()
		var angle := PI / 2 if vertical else 0.0
		needle.block(Vector3.ZERO, Vector3(48, 0.95, 0.42), Color.WHITE, 0.12, angle)
		for end in [-1, 1]:
			needle.block(Vector3(24 * end, 0, 0).rotated(Vector3.BACK, angle),
				Vector3(3.5, 2.1, 0.45), Color.WHITE, 0.25, angle)
		var blade := needle.mount(mount, "Right" if vertical else "Forward")
		blade.material_override = _pointer_ink
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mount


func refresh() -> void:
	var rr := Rendezvous.selected()
	var data := Rendezvous.read() if rr else Feed.read()
	var level := clampi(int(Bus.get_value("ctl.lm.lights.panel", 2)), 0, 3)
	var gain := smoothstep(20, 28, float(Bus.get_value("lm.eps.bus_v", 0.0))) if data.powered else 0.0
	var ink: Color = INK[level] * gain
	if ink != _last_ink:
		_last_ink = ink
		_material.set_shader_parameter("ink", ink)
		_pointer_ink.emission = _pointer_ink.albedo_color * ink
	if face.data == data:
		return
	face.data = data
	# Both instruments use the same angular sense as the crew's SLEW
	# switches. Increasing shaft is up and increasing trunnion is left.
	var up: float = data.shaft_deg if rr else data.fwd_fps
	var right: float = -data.trunnion_deg if rr else data.right_fps
	face.span = Face.angle_range(up, right) if rr else Face.cross_range(up, right)
	face.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for i in _blades.size():
		var blade := _blades[i]
		blade.visible = data.cdu if rr else data.vel_good
		if blade.visible:
			var vertical := i % 2 == 1
			var reading := right if vertical else up
			var pos := clampf(reading / face.span, -1.0, 1.0) * Face.TRAVEL
			blade.position = Vector3(42 + (pos if vertical else 0.0), 12 + (0.0 if vertical else pos),
				2.0 if vertical else 1.25) * 0.001
	_designator.visible = not rr and data.lpd_valid and data.lpd_deg >= 0 and data.lpd_deg <= LmCabin.LPD_MAX_DEG
	if _designator.visible:
		_designator.position = LmCabin.lpd_inner(data.lpd_deg) - Vector3.UP * 0.019
