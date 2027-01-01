## Surface effects are evaluated in the LM body frame in true metres.
## They use the physical grid under the scaled scene. None feed the flight bus.
extends RefCounted

const Gear := preload("res://src/presentation/lm_gear.gd")
const LIMIT_M := 300.0
const DUST_M := 45.0
const TRAIL_S := 0.85
const Departure := preload("res://src/presentation/lm_departure.gd")
var pad_offsets := Vector4.ZERO
var dust := 0.0
var shadow := 0.0
var origin := Vector3.ZERO
var body_from_grid := Basis.IDENTITY
var _enabled := false


## The exhaust sweeps a shallow layer of soil away from its impact point.
## Intensity, onset height, speed and clearing time are visual estimates.
## A saved touchdown supplies elapsed time even if this is the first draw.
static func intensity(clearance: float, thrust_n: float, landed: bool, since: float) -> float:
	var power := clampf(thrust_n / 12500.0, 0.0, 1.0)
	if landed:
		return power * (1.0 - smoothstep(0.0, TRAIL_S, since)) if since >= 0.0 else 0.0
	return power * (1.0 - smoothstep(0.0, DUST_M, clearance))


func clear(ground: LunarGround) -> void:
	if _enabled:
		ground.set_effect("lm_light", Vector4.ZERO)
		ground.set_effect("lm_plume", Vector4.ZERO)
		ground.set_effect("lm_staged", false)
		ground.set_effect("lm_parked_light", Vector4.ZERO)
		_enabled = false
	shadow = 0.0
	dust = 0.0
	pad_offsets = Vector4.ZERO


func update(ground: LunarGround, eye: Vector3, scale: float, sun: Vector3,
		fraction: float, height: float, stroke: float, t: float, parked: Departure = null) -> void:
	_enabled = true
	# Ground.place scales about the eye, not the centre of mass.
	origin = ground.transform.affine_inverse() * (eye * (1.0 - scale))
	var body := Frames.LM_BODY_TO_GODOT.transposed()
	body_from_grid = body * ground.basis.orthonormalized()
	var light := body * sun
	var up := body_from_grid.x
	var clearance := maxf(0.0, height - Dynamics.lm_cm_height("lm"))
	var solar := fraction * smoothstep(0.001, 0.035, light.dot(up))
	shadow = solar * (1.0 - smoothstep(150.0, LIMIT_M, height))
	var hit: Dictionary = Bus.get_value("lm.touchdown", {})
	var age := t - float(hit["get_s"]) if hit.has("get_s") else -1.0
	var landed := bool(Bus.get_value("lm.dyn.landed", false))
	var thrust := float(Bus.get_value("lm.dps.thrust_n", 0.0))
	if landed:
		thrust = float(hit.get("dps_thrust_n", thrust))
	dust = intensity(clearance, thrust, landed, age) * smoothstep(0.25, 0.85, up.x)
	# Align the pads with the same tangent plane as the gear during contact.
	var pad_up := Vector3.RIGHT
	if up.x > 0.99 and (landed or Bus.get_value("lm.contact_light", false)):
		pad_up = up
	var staged: bool = Bus.get_value("lm.dyn.config", "lm") == "lm_ascent"
	var parked_light := Vector4.ZERO
	if staged:
		# The hull geometry is referenced to the combined vehicle. Shift
		# its projected shadow by the same arm as SpaceView's ascent mesh.
		var arm := Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent")
		origin -= body_from_grid.transposed() * (Vector3.RIGHT * arm)
		dust = 0.0
		pad_offsets = Vector4.ZERO
		if parked != null and parked.visible:
			var turn := parked.body_from_grid * body_from_grid.transposed()
			var ray := turn * light
			parked_light = Vector4(ray.x, ray.y, ray.z, shadow)
			ground.set_effect("lm_parked", parked.grid_origin)
			ground.set_effect("lm_parked_axes", parked.body_from_grid)
			pad_up = parked.pad_up
			pad_offsets = parked.pad_offsets
			stroke = parked.stroke_m
			# The descent stage shields the soil on launch. A smaller
			# sheet appears around its edge and falls away as Eagle climbs.
			var power := float(Bus.get_value("lm.aps.thrust_n", 0.0)) / float(SpacecraftData.section("aps")["thrust_n"])
			clearance = origin.distance_to(parked.grid_origin)
			dust = 0.52 * clampf(power, 0.0, 1.0) * (1.0 - smoothstep(1.0, 20.0, clearance))
	else:
		pad_offsets = Gear.soil_offsets(ground, origin, body_from_grid, pad_up, stroke, 0.0 if landed else clearance)
	ground.set_effect("lm_staged", staged)
	ground.set_effect("lm_parked_light", parked_light)
	ground.set_effect("lm_pad_offsets", pad_offsets)
	ground.set_effect("lm_pad_up", pad_up)
	ground.set_effect("lm_centre", origin)
	ground.set_effect("lm_grid_to_body", body_from_grid)
	ground.set_effect("lm_light", Vector4(light.x, light.y, light.z, shadow))
	ground.set_effect("lm_plume", Vector4(dust, fposmod(t, 4096.0), clearance, Dynamics.lm_cm_height("lm") - stroke))
