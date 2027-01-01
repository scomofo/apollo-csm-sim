## The descent stage is a Moon-fixed landmark. Its parent remains in the
## same render space as the terrain as the camera rises and changes scale.
## All lengths in the pose and shadow calculations are physical metres.
extends Node3D

const Gear := preload("res://src/presentation/lm_gear.gd")
const Hull := preload("res://src/presentation/lm_hull.gd")
const MAX_SLANT_M := 600.0
var grid_origin := Vector3.ZERO
var body_from_grid := Basis.IDENTITY
var pad_up := Vector3.RIGHT
var pad_offsets := Vector4.ZERO
var stroke_m := 0.0
var _gear: Gear


func _init() -> void:
	name = "SpentStage"
	hide()


## Keep the eye at its compressed height through the staging event.
## Blend back to the integrated trajectory over the first metres of flight.
func eye_drop(t: float) -> float:
	if Bus.get_value("lm.dyn.config", "") != "lm_ascent":
		return Gear.drop_at(t)
	var site: Dictionary = Bus.get_value("lm.descent_stage", {})
	if site.is_empty() or Bus.get_value("lm.dyn.primary", "") != "moon":
		return 0.0
	var stroke := Gear.stroke(t, site.get("touchdown", {}))
	if stroke <= 0.0 or Bus.get_value("lm.dyn.landed", false):
		return stroke
	return stroke * (1.0 - smoothstep(0.0, 3.0, _rise()))


func update_pose(ground: LunarGround, near_site: bool, t: float) -> void:
	if not near_site or not ground.has_grid():
		hide()
		return
	var site: Dictionary = Bus.get_value("lm.descent_stage", {})
	if site.is_empty() or t < float(site["get_s"]):
		hide()
		return
	var r: Array = site["landed_pos"]
	var lm := LunarGround.lm_moon_fixed()
	if Vector3(r[0] - lm[0], r[1] - lm[1], r[2] - lm[2]).length() > MAX_SLANT_M:
		hide()
		return
	var q: Array = site["landed_q"]
	# Subtract the centre of the current grid in doubles, before the
	# conversion to a single-precision vector loses centimetres.
	var c := ground.centre
	var d := Vector3(r[0] - c[0] * Bodies.R_MOON, r[1] - c[1] * Bodies.R_MOON, r[2] - c[2] * Bodies.R_MOON)
	stroke_m = Gear.stroke(t, site.get("touchdown", {}))
	var zenith := Vector3(r[0], r[1], r[2]).normalized()
	var fixed_to_body := Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()).transposed()
	grid_origin = ground.frame.transposed() * (d - zenith * stroke_m)
	body_from_grid = fixed_to_body * ground.frame
	pad_up = fixed_to_body * zenith
	if pad_up.x <= 0.99:
		pad_up = Vector3.RIGHT
	pad_offsets = Gear.soil_offsets(ground, grid_origin, body_from_grid, pad_up, stroke_m, 0.0)
	if _gear == null:
		_gear = Gear.new()
		Hull.build(null, _gear)
		add_child(_gear)
	_gear.set_pose(pad_up, stroke_m, 0.0, pad_offsets)
	transform = ground.transform * Transform3D(body_from_grid.transposed(), grid_origin)
	show()


## Vertical clearance of the ascent stage from its launch seat, metres.
static func _rise() -> float:
	if Bus.get_value("lm.dyn.landed", false):
		return 0.0
	var site: Dictionary = Bus.get_value("lm.descent_stage", {})
	if site.is_empty() or Bus.get_value("lm.dyn.primary", "") != "moon" \
			or float(Bus.get_value("lm.dyn.alt_m", 0.0)) > Dynamics.SURFACE_CHECK_M:
		return INF
	var r: Array = site["landed_pos"]
	var p := LunarGround.lm_moon_fixed()
	var up := Vector3(r[0], r[1], r[2]).normalized()
	var d := Vector3(p[0] - r[0], p[1] - r[1], p[2] - r[2])
	return d.dot(up) - (Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent"))


## The APS is fixed to the ascent stage. As its nozzle leaves the
## separation plane allow only the exposed part of the jet to show.
## This soft glow is an estimate, driven by the actual thrust transient.
static func engine(free_lm: Node3D, t: float) -> void:
	var exhaust := free_lm.get_node_or_null("Ascent/APSExhaust") as MeshInstance3D
	var thrust := float(Bus.get_value("lm.aps.thrust_n", 0.0))
	var burning: bool = thrust > 0.0 and Bus.get_value("dock.state", "") == "free" \
		and Bus.get_value("lm.dyn.config", "") == "lm_ascent"
	if not burning:
		if exhaust != null:
			exhaust.hide()
		return
	var length := clampf(_rise() + Hull.APS_LIP_M - 0.23, 0.0, 2.4)
	if length <= 0.001:
		if exhaust != null:
			exhaust.hide()
		return
	if exhaust == null:
		exhaust = MeshInstance3D.new()
		exhaust.name = "APSExhaust"
		exhaust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.35
		mesh.bottom_radius = 1.32
		mesh.height = 1.0
		mesh.cap_bottom = false
		exhaust.mesh = mesh
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://src/presentation/shaders/lm_aps.gdshader")
		exhaust.material_override = mat
		free_lm.get_node("Ascent").add_child(exhaust)
	var power := clampf(thrust / float(SpacecraftData.section("aps")["thrust_n"]), 0.0, 1.0)
	exhaust.position = Vector3(Hull.APS_LIP_M - 0.5 * length, 0.0, 0.0)
	exhaust.basis = Basis(Vector3.DOWN, Vector3.RIGHT * length, Vector3.BACK)
	var material := exhaust.material_override as ShaderMaterial
	material.set_shader_parameter("length_m", length)
	material.set_shader_parameter("power", power * (0.97 + 0.03 * sin(t * 47.0)))
	exhaust.show()
