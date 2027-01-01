## Eagle's three flood housings and the inside surfaces of the panes.
## Coordinates are LM body metres except for the machined parts in mm.
extends RefCounted

const Hardware := preload("res://scenes/controls/cm_hardware.gd")
const CHANNELS := ["ctl.lm.lights.flood", "lm.sys.powered", "lm.eps.bus_v"]
const LEVELS := [0.0, 0.16, 0.57, 1.0]
const TINT := [Color.BLACK, Color("ffbe7f"), Color("ffe0b7"), Color("fff4db")]
var _lamps: Array[OmniLight3D] = []
var _lens := StandardMaterial3D.new()
var _glass := ShaderMaterial.new()


func build(cabin: LmCabin) -> void:
	_lens.emission_enabled = true
	_lens.albedo_color = Color("807b66")
	# Stay outboard of the overhead docking window (-24 to -6 degrees).
	for side in [-1, 1]:
		var angle := deg_to_rad(31 * side)
		var radial := Vector3(cos(angle), sin(angle), 0)
		var axes := Basis(Vector3.BACK, Vector3.BACK.cross(radial), -radial)
		_fixture(cabin, "FloodLeft" if side < 0 else "FloodRight",
			Transform3D(axes, LmCabin._on_wall(side * 31, 1.13)))
	_fixture(cabin, "FloodAft", Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT),
		Vector3(LmCabin.MID_TOP_X, 0.49, 0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corners: Array in LmCabin.WINDOWS.values():
		# A narrow band within each pane. Leave the LPD and the pilot's
		# centreline completely open, including at the bottom vertex.
		var centre: Vector2 = (corners[0] + corners[1] + corners[2]) / 3.0
		for i in 3:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % 3]
			var points := [a, b, b.lerp(centre, 0.13), a.lerp(centre, 0.13)]
			for j in [0, 1, 2, 0, 2, 3]:
				var p: Vector2 = points[j]
				var clearance := absf(absf(p.x) - 0.46)
				st.set_uv(Vector2(1.0 if j < 2 else 0.0, clearance))
				st.set_normal(Vector3.FORWARD)
				st.add_vertex(Vector3(p.y, p.x, LmCabin.FRONT_Z - 0.002))
	# Follow the curved overhead pane with nine strips. UV.y marks
	# proximity to an end of the frame.
	var angles: Vector2 = LmCabin.OVERHEAD.theta_deg
	var limits: Vector2 = LmCabin.OVERHEAD.z
	for i in 9:
		for j in [0, 1, 2, 0, 2, 3]:
			var u := (i + (1 if j in [1, 2] else 0)) / 9.0
			var a := lerpf(angles.x, angles.y, u)
			var inward := -Vector3(cos(deg_to_rad(a)), sin(deg_to_rad(a)), 0)
			st.set_uv(Vector2(u, -1.0 if j < 2 else -2.0))
			st.set_normal(inward)
			st.add_vertex(LmCabin._on_wall(a, limits[0 if j < 2 else 1]) + inward * 0.004)
	_glass.shader = preload("res://src/cabin/lm_glass.gdshader")
	var panes := MeshInstance3D.new()
	panes.name = "WindowGlass"
	panes.mesh = st.commit()
	panes.material_override = _glass
	panes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cabin.add_child(panes)


func _fixture(cabin: LmCabin, key: String, pose: Transform3D) -> void:
	var body := Hardware.new()
	body.block(Vector3(0, 0, 6), Vector3(245, 73, 19), Hardware.RUBBER, 5)
	body.block(Vector3(0, 0, 16), Vector3(238, 69, 18), Hardware.STEEL, 5)
	body.block(Vector3(0, 0, 25), Vector3(208, 56, 11), Hardware.DARK, 3)
	for s in [-1, 1]:
		body.block(Vector3(0, 29 * s, 32), Vector3(208, 4, 15), Hardware.ALLOY, 1)
		for j in [-1, 1]:
			body.screw(Vector3(111 * s, 19 * j, 25), s * j)
	for i in range(-5, 6):
		body.block(Vector3(i * 19, 0, 36), Vector3(1.4, 54, 6), Hardware.ENAMEL)
	body.mount(cabin, key + "Housing").transform = pose
	var lens := Cabin._box(cabin, key + "Lens", pose * Vector3(0, 0, 0.032),
		Vector3(0.194, 0.046, 0.004), pose.basis, _lens)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := OmniLight3D.new()
	lamp.name = key
	lamp.position = pose * Vector3(0, 0, 0.11)
	lamp.omni_range = 2.1
	lamp.shadow_enabled = false
	cabin.add_child(lamp)
	_lamps.append(lamp)


func connect_power(cabin: LmCabin) -> void:
	for channel in CHANNELS:
		Bus.subscribe(channel, _drive)
	cabin.tree_exiting.connect(_stop, CONNECT_ONE_SHOT)
	_drive(null)


func _stop() -> void:
	for channel in CHANNELS:
		Bus.unsubscribe(channel, _drive)


func _drive(_value: Variant) -> void:
	var position := clampi(int(Bus.get_value("ctl.lm.lights.flood", 2)), 0, 3)
	var volts := float(Bus.get_value("lm.eps.bus_v", 0.0)) if Bus.get_value("lm.sys.powered", false) else 0.0
	var level := float(LEVELS[position]) * smoothstep(20, 28, volts)
	var tint: Color = TINT[position]
	for lamp in _lamps:
		lamp.visible = level > 0.0
		lamp.light_energy = 0.58 * level
		lamp.light_color = tint
	_lens.emission = tint * level
	_glass.set_shader_parameter("flood", Vector4(tint.r, tint.g, tint.b, level))


func sun(fraction: float, direction: Vector3) -> void:
	_glass.set_shader_parameter("solar", Vector4(direction.x, direction.y, direction.z, fraction))
