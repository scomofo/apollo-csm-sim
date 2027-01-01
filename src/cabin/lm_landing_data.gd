## Read Eagle's descent instruments from one frame of the flight bus.
## Dynamics supplies the local vertical. All range and speed indications
## require their own radar return, independent of the LGC's update switch.
extends RefCounted


static func read() -> Dictionary:
	var powered := bool(Bus.get_value("lm.sys.powered", false)) and float(Bus.get_value("lm.eps.bus_v", 0.0)) > 0.0
	var gear := str(Bus.get_value("lm.dyn.config", "lm")) == "lm"
	var landed := bool(Bus.get_value("lm.dyn.landed", false))
	var radar := powered and gear and bool(Bus.get_value("ctl.lm.cb_ldg_rdr", true)) \
		and bool(Bus.get_value("lm.lr.powered", false))
	var airborne: bool = gear and not landed and Bus.get_value("dock.state", "") == "free" \
		and Bus.get_value("lm.dyn.primary", "") == "moon"
	var pgns := powered and bool(Bus.get_value("ctl.lm.pgns", true)) \
		and not bool(Bus.get_value("lm.guid.fail", false))
	var program := int(Bus.get_value("lm.guid.program", 0)) if pgns else 0
	var lpd_time := float(Bus.get_value("lm.guid.lpd_time_s", 0.0))
	var lpd := airborne and program == 64 and lpd_time > 0.0 and Bus.has_channel("lm.guid.lpd_deg")
	var rod := airborne and program == 66 and Bus.has_channel("lm.guid.rod_mps")

	# Local vertical in the LM frame. Project +Y (crew right) into the
	# horizontal plane, retaining the heading even when the windows face up.
	var up := Vector3.ZERO
	if radar and airborne and Bus.has_channel("lm.dyn.att_q"):
		var r: Array = Bus.get_value("lm.dyn.r_m", [])
		if r.size() == 3:
			var q: Quaternion = Bus.get_value("lm.dyn.att_q")
			up = q.inverse() * Vector3(r[0], r[1], r[2]).normalized()
	var forward := up.cross(Vector3.UP)
	if forward.length_squared() < 1e-8:
		# Looking straight across the local vertical at 90 degrees of bank.
		forward = Vector3.BACK.slide(up) if not up.is_zero_approx() else Vector3.ZERO
	forward = forward.normalized()
	var right := forward.cross(up)
	var beam: Vector3 = Bus.get_value("lm.lr.beam_body", Vector3.ZERO)
	var slant := float(Bus.get_value("lm.lr.range_m", 0.0))
	# Same local tangent-plane projection as Lgc._landing_radar, with
	# the altitude datum moved from the radar's centre of mass to the gear.
	var height := -beam.dot(up) * slant
	var alt := height > 0.0 and bool(Bus.get_value("lm.lr.alt_good", false))
	var vel := not up.is_zero_approx() and bool(Bus.get_value("lm.lr.vel_good", false)) \
		and Bus.has_channel("lm.lr.vel_body")
	var v: Vector3 = Bus.get_value("lm.lr.vel_body") if vel else Vector3.ZERO
	return {
		"powered": powered, "radar_powered": radar, "alt_good": alt, "vel_good": vel,
		"status": _status(powered, landed, radar, alt, vel),
		"antenna": int(Bus.get_value("lm.lr.antenna", 1)),
		"low_scale": radar and bool(Bus.get_value("lm.lr.low_scale", false)),
		"alt_ft": Units.m_to_ft(maxf(0.0, height - Dynamics.lm_cm_height("lm"))) if alt else 0.0,
		"rate_fps": Units.mps_to_fps(v.dot(up)),
		"fwd_fps": Units.mps_to_fps(v.dot(forward)),
		"right_fps": Units.mps_to_fps(v.dot(right)),
		"program": program, "braking": program == 63 and Bus.get_value("lm.guid.step", "") == "braking",
		"lpd_valid": lpd, "lpd_time_s": lpd_time if lpd else 0.0,
		"lpd_deg": float(Bus.get_value("lm.guid.lpd_deg")) if lpd else 0.0,
		"rod_valid": rod,
		"rod_fps": Units.mps_to_fps(float(Bus.get_value("lm.guid.rod_mps"))) if rod else 0.0,
		"contact": powered and gear and bool(Bus.get_value("lm.contact_light", false)),
		"landed": landed,
	}


## A single beam name identifies the measurement still available. Neither
## beam in range, a tracker searching and a missed return all look alike.
static func _status(powered: bool, landed: bool, radar: bool, alt: bool, vel: bool) -> String:
	if not powered:
		return "OFF"
	if landed:
		return "LANDED"
	if not radar:
		return "LR OFF"
	if alt:
		return "TRACK" if vel else "ALT"
	return "VEL" if vel else "SEARCH"
