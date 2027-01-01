## The ascent stage reuses the ALT/RATE instruments as rendezvous tapes.
## Use the radar's own measured samples, including its noise and delays.
## The CDU angles describe where the antenna points, even during search.
## No target position, docking offset or true closing speed is read here.
extends RefCounted

## Estimated scale change for the tape. This does not change the radar's
## own measurement resolution or its change of range count at 50.6 nmi.
const FEET_LIMIT := 10000.0


static func selected() -> bool:
	if Bus.get_value("lm.dyn.config", "lm") == "lm_ascent":
		return true
	# P20 may run in the background while a targeting program is active.
	# Keep the landing display during powered descent and on the surface.
	var program := int(Bus.get_value("lm.guid.program", 0))
	if program in [63, 64, 65, 66, 68] or Bus.get_value("lm.dyn.landed", false):
		return false
	return program == 20 or program in Lgc.RENDEZVOUS or Bus.get_value("lm.guid.rr_designating", false) \
		or Bus.get_value("lm.guid.rr_track_enable", false)


static func read() -> Dictionary:
	var powered := bool(Bus.get_value("lm.sys.powered", false)) and float(Bus.get_value("lm.eps.bus_v", 0.0)) > 0.0
	var dock := str(Bus.get_value("dock.state", ""))
	var radar := powered and dock == "free" and str(Bus.get_value("lm.dyn.primary", "")) == "moon" \
		and str(Bus.get_value("dyn.primary", "")) == "moon"
	var pgns: bool = powered and bool(Bus.get_value("ctl.lm.pgns", true)) and not Bus.get_value("lm.guid.fail", false)
	var locked := radar and bool(Bus.get_value("lm.rr.locked", false))
	var valid: bool = locked and bool(Bus.get_value("lm.rr.data_good", false)) and not Bus.get_value("lm.rr.no_track", true) \
		and Bus.has_channel("lm.rr.range_m") and Bus.has_channel("lm.rr.range_rate_mps")
	var indicated_m := float(Bus.get_value("lm.rr.range_m", 0.0)) if valid else 0.0
	var feet := Units.m_to_ft(indicated_m)
	var rate := Units.mps_to_fps(float(Bus.get_value("lm.rr.range_rate_mps", 0.0))) if valid else 0.0
	var cdu := radar and Bus.has_channel("lm.rr.shaft_rad") and Bus.has_channel("lm.rr.trunnion_rad")
	var shaft := rad_to_deg(float(Bus.get_value("lm.rr.shaft_rad", 0.0))) if cdu else 0.0
	var trunnion := rad_to_deg(float(Bus.get_value("lm.rr.trunnion_rad", 0.0))) if cdu else 0.0
	var mode := int(Bus.get_value("ctl.lm.rr_mode", 1))
	var drive := ""
	if radar:
		match mode:
			0: drive = "LGC"
			1: drive = "AUTO"
			2: drive = "SLEW"
	var state := "OFF"
	if powered:
		if dock == "docked":
			state = "DOCKED"
		elif not radar:
			state = "RR OFF"
		elif valid:
			state = "TRACK"
		elif locked:
			state = "ACQUIRE"
		else:
			state = "NO TRACK"
	var cue := ""
	if valid:
		cue = "OPENING" if rate > 0.0 else ("CLOSING" if rate < 0.0 else "STEADY")
	elif locked:
		cue = "NO TRACK"
	elif radar and mode == 2:
		cue = "HI  7°/S" if int(Bus.get_value("ctl.lm.rr_slew_rate", 1)) == 1 else "LO  1.33°/S"
	elif radar and mode == 0 and not Bus.get_value("lm.guid.rr_track_enable", false):
		cue = "DESIGNATE" if Bus.get_value("lm.guid.rr_designating", false) else "HOLD"
	elif radar:
		cue = "SEARCH"
	return {
		"rendezvous": true, "powered": powered, "radar_powered": radar, "data_good": valid,
		"locked": locked, "status": state, "mode": drive, "cue": cue,
		"program": int(Bus.get_value("lm.guid.program", 0)) if pgns else -1,
		"range_ft": feet, "range_nmi": Units.m_to_nmi(indicated_m), "nautical": feet >= FEET_LIMIT,
		"rate_fps": rate, "cdu": cdu, "shaft_deg": shaft, "trunnion_deg": trunnion,
		"signal": clampf(float(Bus.get_value("lm.rr.signal", 0.0)), 0.0, 1.0) if radar else 0.0,
	}
