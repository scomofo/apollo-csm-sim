## 3D presentation: Earth, Moon, Sun and stars around the spacecraft, seen
## out of the CM window or from a chase camera. Presentation only: it reads
## the Bus and never feeds truth back (the same rule as in gemini-capsule,
## https://github.com/scomofo/gemini-capsule).
##
## The spacecraft is the rendering origin and the render axes are the
## cabin's (Frames.BODY_TO_GODOT: the nose is -Z, the crew's up is +Y). The
## cabin, the spacecraft model and the cameras never move with attitude;
## Earth, Moon, Sun and stars turn around them by the inverse of dyn.att_q
## (eci_to_cabin), so a headset camera can be left to the headset
## (docs/ROADMAP.md, slice 2b). Celestial bodies are drawn at a fixed render
## distance with their radius scaled to preserve apparent size, which keeps
## float32 rendering exact from low orbit to translunar distances.
##
## Flying the LM (vehicle "lm", while it flies free) the LM is the origin
## instead, in its own axes (LM_BODY_TO_GODOT: its windows are -Z, its +X
## the crew's up), and the CSM is drawn where it flies. The window view
## looks out of the LM's forward windows from its centre of mass, where
## the bodies' scaled distances are true. Near the Moon the ground below
## the LM (LunarGround, from the height maps) takes the place of the
## Moon's sphere, at the sphere's scale; the camera's near plane comes in
## toward it, and the CSM is drawn nearer than it, so the ground can't
## hide the CSM. Between the orbital chase and the last 300 m the
## chase view uses the window. During close chase everything near the
## landing site is in metres, including the spent descent stage.
## In Eagle's cabin view (src/cabin/lm_cabin.gd) the player's eye
## (eye_camera) is 1 to 2 m from the centre of mass, and the cabin is
## drawn at true scale around it: the ground is drawn about the eye at the
## sphere's scale or, lower down, one that keeps it CABIN_GROUND_M below
## the eye, beneath the cabin's floor, and the CSM about the eye, no
## nearer than CABIN_CSM_M, outside the cabin, and nearer than the ground.
extends Node3D

const RENDER_DIST := 2000.0
const CHASE_DIST := 38.0
const CsmHull := preload("res://src/presentation/csm_hull.gd")
## Station of the extended probe in the model, from the CM/SM joint.
const CSM_PORT_X := CsmHull.NOSE_TIP.x
## Estimated drift speed just after ascent-stage jettison. This short
## visual coast does not impart a second impulse to the simulated CSM.
const JETT_MPS := 0.52
const JETT_VISIBLE_S := preload("res://src/systems/docked_transfer.gd").DEPARTURE_S
## A free LM farther than this is drawn at this distance, scaled to keep
## its apparent size, so it stays in front of the Earth and Moon (and the
## CSM, seen from the LM).
const LM_RENDER_MAX := 1000.0
## The LM's body axes in the render axes: +X (up) is +Y, +Y (right) is +X
## and +Z (forward, out of the windows) is -Z.
const LM_BODY_TO_GODOT: Basis = Frames.LM_BODY_TO_GODOT
const Departure := preload("res://src/presentation/lm_departure.gd")
const Gear := preload("res://src/presentation/lm_gear.gd")
const Surface := preload("res://src/presentation/lm_surface.gd")
## Between the orbital chase and the low surface view, use the window.
const CHASE_MIN_ALT_M := 40000.0
## Below this height the LM's view draws the ground (LunarGround).
const GROUND_MAX_ALT_M := 400000.0
## The camera's near plane, render units (m for the spacecraft), and how
## far in it may come toward the ground below the LM.
const NEAR := 0.05
const NEAR_MIN := 0.0005
## In Eagle's cabin, how near the eye the ground below it may be drawn (m):
## below the floor, 1.6 m under the eye; and how near the CSM may be:
## beyond the cabin's farthest wall, 2.7 m from the eye.
const CABIN_GROUND_M := 2.2
const CABIN_CSM_M := 2.8
## How far from the camera the Sun casts shadows (m). Inside either craft only
## the cabin itself. The lunar surface uses a separate projected silhouette.
const SHADOW_M := 100.0
const CABIN_SHADOW_M := 3.0
## Above this height the sky is black.
const SKY_TOP_M := 150000.0
## The Saturn V's model along body X (m): the launch escape tower's tip,
## the CM's apex once it's gone, and the S-IC's, S-II's and S-IVB's bases.
const LV_TOP_X := [13.0, 3.2]
const LV_BASE_X := [-113.0, -63.8, -33.8]
## Below this height the Saturn V flies over the ground drawn at true scale
## (launch_ground), in haze, in place of the scaled Earth.
const GROUND_TOP_M := 8000.0
## The haze's density at the ground, per m.
const HAZE := 0.0004

var camera: Camera3D
var earth: MeshInstance3D
var moon: MeshInstance3D
var earth_glow: MeshInstance3D
var sun: DirectionalLight3D
## Fraction of the solar disc above both local horizons. The planets
## still receive full sunlight at their respective locations.
signal cabin_sun_changed(visibility: float, sun_body: Vector3)
signal eagle_sun_changed(visibility: float, sun_body: Vector3)

const SUN_ENERGY := 1.15
const SUN_RADIUS := deg_to_rad(OpticsView.SUN_RADIUS_DEG)
const FILL := Color(0.16, 0.16, 0.18)
var solar_visibility := 1.0
var _last_sun := Vector3.ZERO
var _last_visibility := -1.0
var _last_eagle := false
var _last_surface_chase := false
var _last_bounce := 0.0
var _window_normals: Array[Vector3] = []

var csm: Node3D
## The LM while it flies free (the docked LM is part of csm).
var lm_free: Node3D
## The ground below the LM, drawn from it near the Moon.
var ground: LunarGround
var surface := Surface.new()
var departure := Departure.new()
var gear_stroke := 0.0
var surface_chase := false
var _csm_occulted := false
var _discarded_ring: Node3D
var _joint_fill: OmniLight3D
## 0 window, 1 chase, 2 cabin: the CM cabin (src/cabin/cm_cabin.gd) is
## drawn in place of the CM, or Eagle's in place of the LM, and the
## player's rig has the camera.
var view_mode: int = 0
## The vehicle the view is from: "csm", or "lm" while it flies free.
var vehicle: String = "csm"
## The player's eye in the cabin view: the rig's camera (main.gd sets it).
var eye_camera: Node3D
## The ground's render scale in the last frame.
var ground_scale: float = 0.0
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var chase_yaw: float = 0.6
var chase_pitch: float = 0.25
## Desktop side view of the return probe and ring latches.
var inspect_collar := false
## ECI to cabin (render) axes for the current attitude.
var eci_to_cabin: Basis = Frames.BODY_TO_GODOT
## The star sky; its cabin_to_eci uniform keeps the stars fixed in ECI.
var sky_material: ShaderMaterial
var environment: Environment
## The ground under the Saturn V on the pad and low in its climb, at true
## scale under the S-IC's base [simplified: a plain in haze; the scaled
## Earth would pass through a vehicle 113 m tall standing on it].
var launch_ground: MeshInstance3D

var _parts: Dictionary = {}


func _ready() -> void:
	_build_environment()
	earth = _body(Color(0.04, 0.13, 0.36), preload("res://src/presentation/shaders/earth.gdshader"))
	moon = _body(Color(0.42, 0.41, 0.4), preload("res://src/presentation/shaders/moon.gdshader"))
	earth_glow = MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 1.0
	gm.height = 2.0
	earth_glow.mesh = gm
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://src/presentation/shaders/atmosphere.gdshader")
	earth_glow.material_override = glow
	add_child(earth_glow)
	csm = _build_csm()
	add_child(csm)
	lm_free = _build_lm()
	lm_free.add_child(_build_tde_sivb())
	lm_free.visible = false
	add_child(lm_free)
	add_child(departure)
	ground = LunarGround.new()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	launch_ground = MeshInstance3D.new()
	var plain := PlaneMesh.new()
	plain.size = Vector2(16000.0, 16000.0)
	launch_ground.mesh = plain
	launch_ground.material_override = _mat(Color(0.3, 0.34, 0.22), 0.0, 1.0)
	launch_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	launch_ground.visible = false
	add_child(launch_ground)
	camera = Camera3D.new()
	camera.near = NEAR
	camera.far = RENDER_DIST * 3.0
	camera.fov = 60.0
	add_child(camera)
	camera.make_current()


func _build_environment() -> void:
	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_SKY
	env.fog_sky_affect = 0.0
	var sky := Sky.new()
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://src/presentation/shaders/stars.gdshader")
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = FILL
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	add_child(sun)
	for window: Dictionary in CmCabin.WINDOWS.values():
		var phi := deg_to_rad(float(window.phi_deg))
		_window_normals.append(Vector3(CmCabin.VESSEL_SLOPE, cos(phi), sin(phi)).normalized())


## Fraction of the apparent solar disc visible past a spherical body.
## Use angular separation from atan2 for accuracy near conjunction.
## During the short penumbra, integrate the overlap of two circular
## discs on the sky. Radii, distances and directions are in ECI.
static func visible_sun(to_body: Vector3, radius: float, sun_dir: Vector3) -> float:
	var distance := to_body.length()
	if distance <= 0.0:
		return 1.0
	var along := to_body.dot(sun_dir)
	var across := to_body.cross(sun_dir).length()
	if along > 0.0 and across < radius - SUN_RADIUS * distance:
		return 0.0
	if across > radius + SUN_RADIUS * distance:
		return 1.0
	var r := asin(minf(radius / distance, 1.0)) / SUN_RADIUS
	var d := atan2(across, along) / SUN_RADIUS
	if d >= 1.0 + r:
		return 1.0
	if d <= absf(r - 1.0):
		return maxf(1.0 - r * r, 0.0)
	# Chord distance from the solar centre in solar radii. The two
	# circular segments on either side of this chord make up the lens.
	var x := clampf((d * d + 1.0 - r * r) / (2.0 * d), -1.0, 1.0)
	var y := sqrt(maxf(0.0, 1.0 - x * x))
	var area := atan2(y, x) + r * r * atan2(y, d - x) - d * y
	return clampf(1.0 - area / PI, 0.0, 1.0)


func _lighting(inside: bool, sd: Vector3, to_earth: Vector3, to_moon: Vector3,
		eagle := false, moon_radius := Bodies.R_MOON) -> void:
	if not inside and _last_visibility < 0.0:
		return
	var axes := LM_BODY_TO_GODOT if eagle else Frames.BODY_TO_GODOT
	var sun_body := axes.inverse() * sun.basis.z
	# Projected sunlight on the local ground, weighted by the Moon's
	# apparent area. Only the LM has a low deck beneath its windows.
	var bounce := 0.0
	if eagle and to_moon.length() > 0.0:
		bounce = maxf(0.0, -sd.dot(to_moon.normalized())) * minf(1.0, moon_radius * moon_radius / to_moon.length_squared())
	var fraction := 1.0
	if inside:
		# At simultaneous transits use the larger occultation.
		fraction = minf(visible_sun(to_earth, Bodies.R_EARTH, sd),
			visible_sun(to_moon, moon_radius, sd))
		if _last_eagle == eagle and _last_surface_chase == surface_chase and \
				is_equal_approx(_last_visibility, fraction) and \
				absf(_last_bounce - bounce) < 0.0001 and _last_sun.distance_squared_to(sun_body) < 0.00000001:
			return
	_last_surface_chase = surface_chase
	_last_eagle = eagle
	_last_bounce = bounce
	_last_visibility = fraction if inside else -1.0
	_last_sun = sun_body
	solar_visibility = fraction
	sun.light_energy = SUN_ENERGY * fraction
	sun.shadow_enabled = fraction > 0.0
	# Explicit illumination of the two distant spheres lets the local
	# sunlight and its shadow pass switch off together in the umbra.
	var source := sun.basis.z if inside else Vector3.ZERO
	for body in [earth, moon]:
		body.material_override.set_shader_parameter("orbital_sun", source)
	ground.set_sun(source if eagle else Vector3.ZERO, fraction)
	sky_material.set_shader_parameter("sunlight", fraction)
	if not inside:
		environment.ambient_light_color = FILL
		return
	if surface_chase:
		# The exterior sees a much larger solid angle of illuminated ground
		# than either crew station. Preserve the dark sky above the terminator.
		var fill := sqrt(bounce) * fraction
		environment.ambient_light_color = Color(Color(0.025, 0.030, 0.042) + Color(0.75, 0.72, 0.67) * fill, 1.0)
		return
	if eagle:
		var forward := maxf(0, sun_body.z)
		var overhead := maxf(0, sun_body.dot(Vector3(0.966, -0.259, 0.0)))
		var sky := Color(0.080, 0.095, 0.119) * (0.75 + forward + 0.34 * overhead)
		var regolith := Color(0.128, 0.112, 0.093) * bounce
		environment.ambient_light_color = Color(Color(0.021, 0.028, 0.043) + (sky + regolith) * fraction, 1.0)
		eagle_sun_changed.emit(fraction, sun_body)
		return
	# Approximate light scattered off the window reveals. The Sun still
	# casts geometric shadows through the actual shell and open apertures.
	var projected := 0.0
	for normal in _window_normals:
		projected += maxf(normal.dot(sun_body), 0.0)
	var spill := fraction * clampf(projected / 2.7, 0.0, 1.0)
	var night := Color(0.021, 0.028, 0.043)
	var daylight := Color(0.108, 0.121, 0.147) * fraction
	environment.ambient_light_color = Color(night + daylight + Color(0.074, 0.075, 0.071) * spill, 1.0)
	cabin_sun_changed.emit(fraction, sun_body)


func _body(base: Color, shader: Shader) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 96
	m.rings = 48
	mi.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("base_color", base)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# --- spacecraft model ---------------------------------------------------------

func _mat(c: Color, metal: float = 0.6, rough: float = 0.35, emissive: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emissive > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emissive
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A cylinder/cone along body +X from [param x0] to [param x1].
func _along_x(parent: Node3D, r0: float, r1: float, x0: float, x1: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = absf(x1 - x0)
	cm.radial_segments = 48
	mi.mesh = cm
	mi.material_override = mat
	# CylinderMesh is along +Y; rotate so +Y maps to +X.
	mi.transform = Transform3D(Basis(Vector3(0, 0, 1), -PI / 2.0), Vector3((x0 + x1) / 2.0, 0, 0))
	parent.add_child(mi)
	return mi


## Body frame: +X toward the CM apex (SPS thrust), the model origin at the
## CM/SM interface. Dimensions from the Apollo CSM [published, rounded].
func _build_csm() -> Node3D:
	var root := Node3D.new()
	var white := _mat(Color(0.92, 0.92, 0.9), 0.1, 0.6)
	var dark := _mat(Color(0.15, 0.15, 0.16), 0.5, 0.5)
	var cm := Node3D.new()
	var sm := Node3D.new()
	root.add_child(cm)
	root.add_child(sm)
	CsmHull.build(cm, sm)
	_parts["cm"] = cm
	_parts["sm"] = sm
	var plume := _along_x(sm, 1.2, 4.0, -10.3, -22.0, _mat(Color(1.0, 0.75, 0.45, 0.45), 0.0, 1.0, 3.0))
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parts["plume"] = plume
	var lm := _build_lm()
	root.add_child(lm)
	_parts["lm"] = lm
	# S-IVB and adapter behind the SM, for the launch stack.
	var sivb := Node3D.new()
	root.add_child(sivb)
	_along_x(sivb, 3.3, 1.956, -16.0, -7.5, white)
	_along_x(sivb, 3.3, 3.3, -33.8, -16.0, white)
	_parts["sivb"] = sivb
	# The rest of the Saturn V below it, and the launch escape tower on the
	# CM, for the launch [simplified: plain cylinders at the stages'
	# diameters and lengths, rounded].
	var s_ii := Node3D.new()
	root.add_child(s_ii)
	_along_x(s_ii, 5.03, 3.3, -39.0, -33.8, white)
	_along_x(s_ii, 5.03, 5.03, -63.8, -39.0, white)
	_parts["s_ii"] = s_ii
	var s_ic := Node3D.new()
	root.add_child(s_ic)
	_along_x(s_ic, 5.03, 5.03, -69.5, -63.8, white)
	_along_x(s_ic, 5.03, 5.03, -111.6, -69.5, white)
	_along_x(s_ic, 6.4, 5.03, -113.0, -111.6, dark)
	_parts["s_ic"] = s_ic
	var les := Node3D.new()
	root.add_child(les)
	_along_x(les, 0.35, 0.35, 3.2, 7.0, dark)
	_along_x(les, 0.6, 0.6, 7.0, 11.5, white)
	_along_x(les, 0.6, 0.1, 11.5, 13.0, white)
	_parts["les"] = les
	var flame := _mat(Color(1.0, 0.75, 0.45, 0.45), 0.0, 1.0, 3.0)
	for stage in [["S-IC", 5.0, 9.0, -113.0, -160.0], ["S-II", 4.0, 7.0, -63.8, -95.0], ["S-IVB", 1.2, 4.0, -33.8, -50.0]]:
		var pl := _along_x(root, float(stage[1]), float(stage[2]), float(stage[3]), float(stage[4]), flame)
		pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_parts["plume_" + str(stage[0])] = pl
	_parts["main_chutes"] = _chutes(root, 3, 8.0, 18.0, Color(1.0, 0.45, 0.2))
	_parts["drogues"] = _chutes(root, 2, 2.5, 30.0, Color(1.0, 1.0, 1.0))
	return root


## The LM, simplified, as it sits docked ahead of the CM apex: in the CSM
## model's axes. Its descent stage is the child "Descent".
func _build_lm() -> Node3D:
	var lm := Node3D.new()
	var asc := Node3D.new()
	asc.name = "Ascent"
	var desc := Gear.new()
	asc.transform = _lm_docked()
	desc.transform = asc.transform
	lm.add_child(asc)
	lm.add_child(desc)
	preload("res://src/presentation/lm_hull.gd").build(asc, desc)
	return lm


## The S-IVB under the LM, the CSM's target at transposition and docking
## (slice 12a), in the free LM's model: the adapter's fixed lower part and
## the IU and S-IVB below the descent stage, their centre of mass with the
## LM's tde_port_m from the drogue (data/spacecraft.json "docking")
## [simplified: plain cylinders at their diameters and lengths, rounded].
## It is the child "SIVB".
func _build_tde_sivb() -> Node3D:
	var white := _mat(Color(0.92, 0.92, 0.9), 0.1, 0.6)
	var sivb := Node3D.new()
	sivb.name = "SIVB"
	_along_x(sivb, 2.97, 3.3, 8.2, 10.3, white)
	_along_x(sivb, 3.3, 3.3, 10.3, 29.0, white)
	sivb.visible = false
	return sivb


## The docked LM's body axes and centre of mass in the CSM model's axes,
## for its configuration [param cfg] (the ascent stage's, staged).
func _lm_docked(cfg: String = "lm") -> Transform3D:
	return Transform3D(Basis(Docking.LM_IN_CSM), Vector3(CSM_PORT_X + Docking.lm_port_m(cfg), 0, 0))


## Place the free LM where it flies relative to the CSM, and turned as it
## is, in the cabin's axes.
func _place_lm_free(q: Quaternion) -> void:
	var r: Array = Bus.get_value("dyn.r_m", [0.0, 0.0, 0.0])
	var rl: Array = Bus.get_value("lm.dyn.r_m", r)
	var rel := Vector3(rl[0] - r[0], rl[1] - r[1], rl[2] - r[2])
	var primary := str(Bus.get_value("dyn.primary", "earth"))
	if str(Bus.get_value("lm.dyn.primary", primary)) != primary:
		# One is relative to the Earth, the other to the Moon.
		var m := Bodies.moon_state(float(Bus.get_value("time.get_s", 0.0)))
		rel += Vector3(m[0], m[1], m[2]) * (1.0 if primary == "earth" else -1.0)
	var cg := Frames.BODY_TO_GODOT * Vector3(CSM_PORT_X - float(Docking.params()["csm_port_m"]), 0, 0)
	var at := cg + eci_to_cabin * rel
	var ql: Quaternion = Bus.get_value("lm.dyn.att_q", q)
	var turn := eci_to_cabin * Basis(ql)
	var d := at.length()
	if d > LM_RENDER_MAX:
		turn = turn.scaled(Vector3.ONE * (LM_RENDER_MAX / d))
		at *= LM_RENDER_MAX / d
	lm_free.transform = Transform3D(turn, at) * _lm_docked(str(Bus.get_value("lm.dyn.config", "lm"))).affine_inverse()


## Seen from the free LM: the CSM where it flies relative to the LM, and
## turned as it is, in the render axes. Farther than [param far] from
## [param eye] it is drawn at that distance from it, scaled to keep its
## apparent size.
func _place_csm_from_lm(far: float, eye: Vector3 = Vector3.ZERO) -> void:
	var r: Array = Bus.get_value("dyn.r_m", [0.0, 0.0, 0.0])
	var rl: Array = Bus.get_value("lm.dyn.r_m", r)
	var rel := Vector3(r[0] - rl[0], r[1] - rl[1], r[2] - rl[2])
	var primary := str(Bus.get_value("lm.dyn.primary", "moon"))
	# Scaling a distant craft about the eye can otherwise pull it in
	# front of the Moon. Test the true segment before compressing it.
	# Below the reference sphere rely on the local site terrain instead.
	_csm_occulted = false
	if primary == "moon" and Bus.get_value("dyn.primary", primary) == primary \
			and Vector3(rl[0], rl[1], rl[2]).length() > Bodies.R_MOON:
		_csm_occulted = RendezvousRadar.blocked(rl, [rel.x, rel.y, rel.z])
	if str(Bus.get_value("dyn.primary", primary)) != primary:
		var m := Bodies.moon_state(float(Bus.get_value("time.get_s", 0.0)))
		rel += Vector3(m[0], m[1], m[2]) * (1.0 if primary == "earth" else -1.0)
	var at := eci_to_cabin * rel - eye
	var turn := eci_to_cabin * Basis(Bus.get_value("dyn.att_q", Quaternion.IDENTITY) as Quaternion)
	var d := at.length()
	if d > far:
		turn = turn.scaled(Vector3.ONE * (far / d))
		at *= far / d
	# The model's origin is the CM/SM interface; the centre of mass is along
	# +X from it.
	var cg := Vector3(CSM_PORT_X - float(Docking.params()["csm_port_m"]), 0, 0)
	csm.transform = Transform3D(turn, eye + at) * Transform3D(Basis.IDENTITY, -cg)


func _chutes(parent: Node3D, n: int, r: float, dist: float, c: Color) -> Node3D:
	var g := Node3D.new()
	parent.add_child(g)
	for i in n:
		var ang := TAU * i / n
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = r
		s.height = r
		s.is_hemisphere = true
		mi.mesh = s
		mi.material_override = _mat(c, 0.0, 0.9)
		mi.transform = Transform3D(Basis(Vector3(0, 0, 1), -PI / 2.0), Vector3(dist, cos(ang) * r * 0.9, sin(ang) * r * 0.9))
		g.add_child(mi)
	g.visible = false
	return g


# --- per frame -----------------------------------------------------------------

func _process(_delta: float) -> void:
	# The vehicle the view is from: its position, attitude and axes.
	var from_lm := vehicle == "lm" and str(Bus.get_value("dock.state", "")) == "free"
	var p := "lm." if from_lm else ""
	var primary := str(Bus.get_value(p + "dyn.primary", "earth"))
	var r: Array = Bus.get_value(p + "dyn.r_m", [Bodies.R_EARTH + 185000.0, 0.0, 0.0])
	var t := float(Bus.get_value("time.get_s", 0.0))
	var rel := Vector3(r[0], r[1], r[2])
	var m := Bodies.moon_state(t)
	var moon_pos := Vector3(m[0], m[1], m[2])
	# Positions of the bodies relative to the spacecraft (ECI axes).
	var to_earth: Vector3
	var to_moon: Vector3
	if primary == "moon":
		to_moon = -rel
		to_earth = -rel - moon_pos
	else:
		to_earth = -rel
		to_moon = moon_pos - rel
	# The world turns around the fixed cabin: body axes are the cabin axes,
	# so an ECI vector is taken into the body frame and then to Godot axes.
	var q: Quaternion = Bus.get_value(p + "dyn.att_q", Quaternion.IDENTITY)
	var body := LM_BODY_TO_GODOT if from_lm else Frames.BODY_TO_GODOT
	eci_to_cabin = body * Basis(q).inverse()
	_place(earth, eci_to_cabin * to_earth, Bodies.R_EARTH)
	_place(earth_glow, eci_to_cabin * to_earth, Bodies.R_EARTH * 1.025)
	# In Eagle's cabin the eye is the player's, off the centre of mass.
	var cabin_view := from_lm and view_mode == 2
	var eye_at := eye_camera.global_position if cabin_view and eye_camera != null else Vector3.ZERO
	# Keep cabin shadow texels small enough to resolve the window
	# reveals and seat hardware in both craft. Only Eagle moves the terrain.
	sun.directional_shadow_max_distance = CABIN_SHADOW_M if view_mode == 2 else SHADOW_M
	# Either cabin fits one 3 m shadow frustum. Avoid submitting
	# close instrument geometry to several overlapping shadow cascades.
	var single := view_mode == 2
	var splits := DirectionalLight3D.SHADOW_ORTHOGONAL if single else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	if sun.directional_shadow_mode != splits:
		sun.directional_shadow_mode = splits
	# From the LM near the Moon: the eye's height over the ground below it,
	# the sphere through that ground, and the ground itself in its place.
	var near_moon := from_lm and primary == "moon"
	gear_stroke = departure.eye_drop(t)
	surface_chase = false
	var close := false
	var centre_h := INF
	var limb_radius := Bodies.R_MOON
	var agl := INF
	var s_moon := RENDER_DIST / to_moon.length()
	var drawn := false
	ground_scale = s_moon
	if near_moon:
		var mf_to_view := eci_to_cabin * Bodies.moon_fixed(t)
		var eye := LunarGround.lm_moon_fixed()
		centre_h = LunarGround.height_over_ground(eye)
		close = centre_h < Surface.LIMIT_M
		surface_chase = close and view_mode == 1
		var up := Vector3(eye[0], eye[1], eye[2]).normalized()
		var off := mf_to_view.inverse() * eye_at - up * gear_stroke
		eye = PackedFloat64Array([eye[0] + off.x, eye[1] + off.y, eye[2] + off.z])
		agl = LunarGround.height_over_ground(eye)
		var ground_r := sqrt(eye[0] * eye[0] + eye[1] * eye[1] + eye[2] * eye[2]) - agl
		# The local terrain can be below the mean radius. Near touchdown
		# use eye height to locate the horizon, including over depressions.
		# Blend back to the mean limb to avoid a jump in eclipse depth.
		var local_radius := to_moon.length() - maxf(agl, 0.0)
		limb_radius = lerpf(local_radius, Bodies.R_MOON, smoothstep(5000.0, 10000.0, agl))
		_place(moon, eci_to_cabin * to_moon, ground_r)
		if surface_chase:
			# Keep terrain, pads and camera in true metres in the low chase.
			ground_scale = 1.0
			moon.visible = false
		elif cabin_view:
			# Keep the top of the parked stage clear of the cabin, even
			# when the rest of the surface is drawn at reduced scale.
			var deck := 4.2 if close and not (Bus.get_value("lm.descent_stage", {}) as Dictionary).is_empty() else 0.0
			ground_scale = maxf(s_moon, CABIN_GROUND_M / maxf(agl - deck, 1.0))
			# Low down, the sphere at its scale would come into the cabin.
			if agl * s_moon < CABIN_GROUND_M:
				moon.visible = false
		drawn = agl < GROUND_MAX_ALT_M and ground.follow(eye, agl, mf_to_view, ground_scale, eye_at)
	else:
		_place(moon, eci_to_cabin * to_moon, Bodies.R_MOON)
	ground.visible = drawn
	if drawn:
		moon.visible = false
	camera.near = clampf(0.3 * agl * s_moon, NEAR_MIN, NEAR) if near_moon else NEAR
	# The glow is a sphere, but a faceted one seen from close by: it keeps
	# its ECI orientation, as the Earth and Moon do, so its silhouette turns
	# with the world instead of staying fixed to the cabin.
	earth_glow.basis = eci_to_cabin.scaled(Vector3.ONE * earth_glow.scale.x)
	# Earth spins (Greenwich sidereal time); the Moon turns with its
	# Moon-fixed frame, a face to Earth. The mesh's +Z is the Moon's 0° N,
	# 0° E, its +Y the north pole and its +X 90° E.
	var jd := SimClock.julian_date()
	var gmst := deg_to_rad(fposmod(280.46061837 + 360.98564736629 * (jd - 2451545.0), 360.0))
	earth.basis = (eci_to_cabin * Basis(Vector3(0, 0, 1), gmst)).scaled(Vector3.ONE * earth.scale.x)
	var mf := Bodies.moon_fixed(t)
	moon.basis = (eci_to_cabin * Basis(mf.y, mf.z, mf.x)).scaled(Vector3.ONE * moon.scale.x)
	var sd := Bodies.sun_direction(t)
	sun.basis = eci_to_cabin * Basis.looking_at(-sd, Vector3(0, 0, 1) if absf(sd.z) < 0.99 else Vector3(1, 0, 0))
	_lighting(single or close, sd, to_earth, to_moon, cabin_view or close, limb_radius)
	departure.update_pose(ground, drawn and close, t)
	if drawn and close:
		surface.update(ground, eye_at, ground_scale, sun.basis.z, solar_visibility, centre_h, gear_stroke, t, departure)
	else:
		surface.clear(ground)
	(lm_free.get_node("Descent") as Gear).update_pose(t, surface.pad_offsets)
	(earth_glow.material_override as ShaderMaterial).set_shader_parameter("sun_dir", eci_to_cabin * sd)
	sky_material.set_shader_parameter("cabin_to_eci", eci_to_cabin.inverse())
	# The day sky in the Earth's air: bluer the more air there is overhead
	# and the higher the Sun [simplified: a blend, not scattering].
	var air := 0.0
	var h := rel.length() - Bodies.R_EARTH
	if primary == "earth" and h < SKY_TOP_M:
		air = pow(Atmosphere.pressure(h) / Atmosphere.P0, 0.35) * smoothstep(-0.1, 0.1, rel.normalized().dot(sd))
	sky_material.set_shader_parameter("air", air)
	sky_material.set_shader_parameter("zenith", eci_to_cabin * rel.normalized())
	# Low in the launch, the ground at true scale in the haze, the S-IC's
	# base on it at the pad, and not the scaled Earth.
	var low := str(Bus.get_value("dyn.config", "")) == "saturn_v" and primary == "earth" and h < GROUND_TOP_M
	launch_ground.visible = low
	environment.fog_enabled = low
	if low:
		var zen := eci_to_cabin * rel.normalized()
		var below := h - LaunchVehicle.PAD_HEIGHT_M - float(LV_BASE_X[0])
		launch_ground.transform = Transform3D(Basis(Quaternion(Vector3.UP, zen)), -zen * below)
		environment.fog_light_color = Color(0.62, 0.74, 0.88) * maxf(air, 0.05)
		environment.fog_density = HAZE * exp(-h / 2000.0)
		earth.visible = false
		earth_glow.visible = false
	# Spacecraft: the one the view is from fixed, in its body axes.
	csm.transform = Transform3D(body, Vector3.ZERO)
	var cfg := str(Bus.get_value("dyn.config", "stack"))
	_parts["sm"].visible = SpacecraftData.sm_attached(cfg)
	var dock := str(Bus.get_value("dock.state", ""))
	var staged := str(Bus.get_value("lm.dyn.config", "lm")) == "lm_ascent"
	var transfer := dock == "docked" and staged and bool(Bus.get_value("dock.transfer.active", false))
	var stroke := float(Bus.get_value("dock.transfer.stroke", 1.0)) if transfer else -1.0
	var age := float(Bus.get_value("dock.transfer.jett_s", -1.0))
	var released := dock == "none" and cfg == "csm" and age >= 0.0 and age < JETT_VISIBLE_S
	CsmHull.configure(_parts["cm"], _parts["sm"], cfg, dock, 0.0 if staged and dock == "free" else stroke)
	# A soft inspection fill for the shadow between the two spacecraft,
	# confined to the external camera. Cabin lighting stays independent.
	if not transfer or view_mode != 1:
		inspect_collar = false
	_illuminate_joint(view_mode == 1 and (transfer or released), age)
	if released and _discarded_ring == null:
		_discarded_ring = CsmHull.discarded_ring()
		lm_free.add_child(_discarded_ring)
	if _discarded_ring != null:
		_discarded_ring.visible = released
	# The connected cabins replace both exterior shells in transfer view.
	var mated := _parts["lm"] as Node3D
	mated.visible = SpacecraftData.lm_docked(cfg) and not (view_mode == 2 and transfer)
	mated.position.x = CsmHull.port_x(stroke) - CSM_PORT_X
	mated.get_node("Descent").visible = not staged
	lm_free.get_node("Descent").visible = not staged and not released
	lm_free.visible = released or dock in ["free", "tde"]
	lm_free.get_node("SIVB").visible = dock == "tde"
	if from_lm:
		var far := LM_RENDER_MAX
		if cabin_view:
			far = clampf(0.5 * agl * ground_scale, CABIN_CSM_M, LM_RENDER_MAX) if near_moon else LM_RENDER_MAX
		elif near_moon and not surface_chase:
			far = clampf(0.5 * agl * s_moon, 2.0 * camera.near, LM_RENDER_MAX)
		_place_csm_from_lm(far, eye_at)
		var lm_cfg := str(Bus.get_value("lm.dyn.config", "lm"))
		lm_free.transform = Transform3D(body, Vector3.ZERO) * _lm_docked(lm_cfg).affine_inverse()
	elif released:
		_place_released_lm(age, q)
	elif lm_free.visible:
		_place_lm_free(q)
	Departure.engine(lm_free, t)
	var launch := cfg == "saturn_v"
	_parts["sivb"].visible = cfg == "stack" or launch
	var attached: Array = Bus.get_value("lv.attached", [false, false, false])
	_parts["s_ic"].visible = launch and bool(attached[0])
	_parts["s_ii"].visible = launch and bool(attached[1])
	# The tower on the CM after a mode I abort too, until it goes.
	_parts["les"].visible = (launch and bool(attached[2])) or cfg == "cm_les"
	var lv_stage := str(Bus.get_value("lv.stage", "")) if launch and float(Bus.get_value("lv.thrust_n", 0.0)) > 0.0 else ""
	for st in ["S-IC", "S-II", "S-IVB"]:
		_parts["plume_" + st].visible = lv_stage == st
	_parts["plume"].visible = float(Bus.get_value("sps.thrust_n", 0.0)) > 1000.0 or float(Bus.get_value("sivb.thrust_n", 0.0)) > 0.0
	_parts["plume"].scale = Vector3.ONE * clampf(float(Bus.get_value("sps.chamber_pct", 100.0)) / 100.0, 0.2, 1.0)
	_parts["drogues"].visible = bool(Bus.get_value("els.drogue", false))
	_parts["main_chutes"].visible = bool(Bus.get_value("els.mains", false))
	_parts["main_chutes"].scale = Vector3.ONE * lerpf(0.3, 1.0, float(Bus.get_value("els.main_fraction", 1.0)))
	# A failed main deflated to a fifth of its diameter, as Apollo 15's.
	var deflated := 0.2 if bool(Bus.get_value("els.main_failed", false)) else 1.0
	(_parts["main_chutes"].get_child(0) as Node3D).scale = Vector3.ONE * deflated
	_parts["cm"].visible = view_mode != 2 or from_lm
	# Camera, in body axes too, so only the crew's own look turns it.
	if cabin_view:
		# Inside Eagle: its cabin in place of its model, the rig's camera.
		csm.visible = not _csm_occulted
		lm_free.visible = false
	elif from_lm:
		_lm_camera(body)
	elif view_mode == 2:
		csm.visible = true
	elif view_mode == 0:
		csm.visible = false
		# Looking out along +X (the rendezvous window line of sight),
		# crew "up" = body -Z, with free head turn.
		var fwd := body * Vector3(1, 0, 0)
		var up := body * Vector3(0, 0, -1)
		var right := fwd.cross(up).normalized()
		var b := Basis(right, up, -fwd)
		b = b * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
		# On release put the eye behind the receding drogue.
		var eye := lerpf(2.65, 3.6, smoothstep(0.0, 4.0, age)) if released else 3.6
		camera.transform = Transform3D(b, fwd * eye)
	elif inspect_collar:
		csm.visible = true
		var eye := body * Vector3(3.33, 2.15, -0.19)
		var joint := body * Vector3(3.05, 0, 0)
		camera.transform = Transform3D(Basis.IDENTITY, eye).looking_at(joint, -body.z)
	elif launch:
		# The Saturn V upright, from beside it, as the cameras on the ground
		# and in the chase planes saw it: its thrust up the screen, the camera
		# on the middle of the stages still on it.
		csm.visible = true
		var top: float = LV_TOP_X[0 if bool(attached[2]) else 1]
		var base: float = LV_BASE_X[0 if bool(attached[0]) else 1 if bool(attached[1]) else 2]
		var at := body * Vector3((top + base) / 2.0, 0, 0)
		var off := body * (Basis(Vector3(1, 0, 0), chase_yaw) * Basis(Vector3(0, 1, 0), chase_pitch) * Vector3(0, 0, -1))
		camera.transform = Transform3D(Basis.IDENTITY, at + off * 2.0 * (top - base)).looking_at(at, body * Vector3(1, 0, 0))
	else:
		csm.visible = true
		var up := body * Vector3(0, 0, -1)
		var off := body * (Basis(Vector3(0, 0, 1), chase_yaw) * Basis(Vector3(0, 1, 0), -chase_pitch) * Vector3(-1, 0, 0))
		var dist := CHASE_DIST * (2.2 if cfg == "stack" else 1.0)
		var focus := Vector3.ZERO
		if transfer or released:
			# Keep both vehicles in frame. Ease the eye back to Columbia
			# before dropping the short-lived visual track.
			var lm_pose := lm_free.transform if released else csm.transform * mated.transform
			var near := body * Vector3(-3.4, 0, 0)
			var far := lm_pose * _lm_docked("lm_ascent").origin
			var reach := far - near
			var weight := 1.0 - smoothstep(0.85 * JETT_VISIBLE_S, JETT_VISIBLE_S, age) if released else 1.0
			focus = (near + reach * 0.5 - reach.normalized() * 2.0) * weight
			var pitch := absf(reach.normalized().dot(up.slide(off).normalized()))
			var framing := 14.0 + maxf(0.0, reach.length() - 8.0) * lerpf(0.69, 1.0, pitch)
			dist = lerpf(dist, framing, weight)
		camera.transform = Transform3D(Basis.IDENTITY, focus + off * dist).looking_at(focus, up)


func _illuminate_joint(enabled: bool, age: float) -> void:
	if not enabled or age >= 8.0:
		if _joint_fill:
			_joint_fill.hide()
		return
	if _joint_fill == null:
		_joint_fill = OmniLight3D.new()
		_joint_fill.name = "JointFill"
		_joint_fill.position = Vector3(3.15, 1.7, -0.76)
		_joint_fill.light_color = Color(1.0, 0.95, 0.87)
		_joint_fill.omni_range = 4.0
		csm.add_child(_joint_fill)
	# When sunlight already reaches the inspected side of the ring,
	# dim the fill to keep the white latches and dish below clipping.
	var facing := (_joint_fill.position - Vector3(CsmHull.RING_X, 0, 0)).normalized()
	var lit := smoothstep(0.1, 0.6, sun.basis.z.dot(csm.basis * facing))
	_joint_fill.light_energy = lerpf(1.2, 0.08, lit) * (1.0 - smoothstep(0.0, 8.0, age))
	_joint_fill.show()


## The free LM mesh is based at the CM/SM joint. Preserve the release
## attitude in inertial space while the CSM can turn beneath it. Coast
## from the same retracted ring position seen on the previous frame.
func _place_released_lm(age: float, q: Quaternion) -> void:
	var release: Quaternion = Bus.get_value("dock.transfer.jett_q", q)
	var turn := eci_to_cabin * Basis(release)
	var cg := CSM_PORT_X - float(Docking.params()["csm_port_m"])
	var joint := Frames.BODY_TO_GODOT.x * cg + turn.x * (CsmHull.RING_X - cg + JETT_MPS * age)
	lm_free.transform = Transform3D(turn, joint - turn.x * CSM_PORT_X)


## The camera from the LM: its forward windows, or, above
## CHASE_MIN_ALT_M, the chase view around it.
func _lm_camera(body: Basis) -> void:
	csm.visible = not _csm_occulted
	var up := body * Vector3(1, 0, 0)
	var fwd := body * Vector3(0, 0, 1)
	if surface_chase:
		# Orbit the LM near touchdown without crossing the local ground
		# even if the vehicle is pitched during the approach.
		var r: Array = Bus.get_value("lm.dyn.r_m")
		var zenith := eci_to_cabin * Vector3(r[0], r[1], r[2]).normalized()
		var ahead := fwd.slide(zenith).normalized()
		if ahead.length_squared() < 0.5:
			ahead = up.slide(zenith).normalized()
		var elevation := clampf(chase_pitch, -0.10, 1.35)
		var offset := ahead.rotated(zenith, chase_yaw) * cos(elevation) + zenith * sin(elevation)
		var focus := Vector3.ZERO
		var distance := 11.8
		if departure.visible:
			# The render origin jumps up to the ascent-stage centre of
			# mass at staging. Stay on the same point until actual liftoff,
			# then ease back to show the increasing gap between the stages.
			var arm := Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent")
			var rise := maxf(0.0, -departure.position.dot(zenith) - arm)
			var wide := 1.0 - smoothstep(14.0, 46.0, rise)
			focus = (departure.position * 0.5 - up * (arm * 0.5)) * wide
			distance += minf(22.0, rise * 0.90)
		camera.transform = Transform3D(Basis.IDENTITY, focus + offset * distance).looking_at(focus, zenith)
		camera.near = NEAR
		return
	if view_mode == 1 and float(Bus.get_value("lm.dyn.alt_m", 0.0)) >= CHASE_MIN_ALT_M:
		var around := Basis(Vector3(1, 0, 0), chase_yaw) * Basis(Vector3(0, 1, 0), chase_pitch)
		var off := body * (around * Vector3(0, 0, -1))
		# Both vehicles fit once the commander turns for docking. Move
		# smoothly back to the normal orbital camera outside braking range.
		# Columbia spans -10.3 to +3.5 m from its CM/SM joint. Its
		# bounding radius is about 4 m larger than the ascent stage's.
		var centre := csm.transform * Vector3(-3.4, 0, 0)
		var weight := 0.0
		if Bus.get_value("lm.dyn.config", "lm") == "lm_ascent":
			weight = 1.0 - smoothstep(45.0, 90.0, centre.length())
		var focus := centre.normalized() * (0.5 * centre.length() + 2.0) * weight
		var distance := lerpf(CHASE_DIST, 11.5 + centre.length(), weight)
		camera.transform = Transform3D(Basis.IDENTITY, focus + off * distance).looking_at(focus, up)
		return
	# Out of the forward windows, from the centre of mass, with free head
	# turn.
	lm_free.visible = false
	var right := fwd.cross(up).normalized()
	var b := Basis(right, up, -fwd) * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
	camera.transform = Transform3D(b, Vector3.ZERO)


func _place(mi: MeshInstance3D, offset: Vector3, radius: float) -> void:
	var d := offset.length()
	if d <= radius * 1.0000001:
		mi.visible = false
		return
	mi.visible = true
	var s := RENDER_DIST / d
	mi.position = offset.normalized() * RENDER_DIST
	mi.scale = Vector3.ONE * radius * s


func look(dx: float, dy: float) -> void:
	if view_mode == 2 or inspect_collar:
		return
	if view_mode == 0:
		look_yaw = clampf(look_yaw - dx, -PI * 0.6, PI * 0.6)
		look_pitch = clampf(look_pitch - dy, -1.2, 1.2)
	else:
		chase_yaw -= dx
		chase_pitch = clampf(chase_pitch + dy, -1.4, 1.4)
