## Return docking. The joint momentum solution starts at contact. Access
## to the passage waits for the mechanical stroke and all twelve latches.
## The crew and sample case each have a single position along the tunnel.
extends RefCounted

const CABIN_PSI := 5.0
const LATCH_COUNT := 12
const HATCH_S := 1.6
const CROSS_S := 7.0
const CASE_S := 5.0
const MAX_DP := 0.10
const LATCH_START := 0.93
const DEPARTURE_S := 120.0

var active := false
var stroke := 0.0
var cm_hatch := 0.0
var lm_hatch := 0.0
var position := 0.0 # 0 at Columbia, 1 at Eagle
var samples := 0.0
var has_samples := false
var motion := ""
var jett_s := -1.0
var jett_q := Quaternion.IDENTITY
var enabled: Array[String] = []


static func staged_pair() -> bool:
	return Bus.get_value("dock.state", "") == "docked" and Bus.get_value("lm.dyn.config", "") == "lm_ascent"


func begin(already_mated: bool = false) -> void:
	active = true
	stroke = 1.0 if already_mated else 0.0
	has_samples = not Bus.get_value("lm.descent_stage", {}).is_empty()
	cm_hatch = 0.0
	lm_hatch = 0.0
	position = 0.0
	samples = 0.0
	motion = ""
	jett_s = -1.0
	publish(0.0)


func depart(q: Quaternion) -> void:
	if not active:
		return
	if motion == "release":
		Bus.set_value("ctl.seq.lm_jett", false)
	active = false
	jett_q = q
	jett_s = 0.0
	motion = ""
	publish(0.0)


func location() -> String:
	if motion in ["out", "back"]:
		return "transit"
	return "lm" if position == 1.0 else "cm"


func sealed() -> bool:
	return cm_hatch == 0.0 and lm_hatch == 0.0 and motion in ["", "release"] and position == 0.0


func command(action: String, psi: float) -> bool:
	if not active or SimClock.controls_locked():
		return false
	publish(psi)
	if action not in enabled:
		return false
	match action:
		"equalize": Bus.set_value("ctl.dock.vent", 1)
		"vent": Bus.set_value("ctl.dock.vent", 3)
		"cm", "lm":
			# Isolate the tunnel and leave panel 12 on differential.
			Bus.set_value("ctl.dock.vent", 2)
			var shut := (cm_hatch if action == "cm" else lm_hatch) == 0.0
			motion = action + ("_open" if shut else "_shut")
		"cross": motion = "out" if position == 0.0 else "back"
		"samples": motion = "case"
		"jettison":
			# Momentary request, consumed at the next mission tick by
			# the same rising-edge logic as the physical LM JETT button.
			Bus.set_value("ctl.seq.lm_jett", true)
			motion = "release"
		_: return false
	publish(psi)
	return true


## Returns the part of this step when the pressure seals are mated.
func advance(dt: float) -> float:
	if dt > 0.0 and motion == "release":
		Bus.set_value("ctl.seq.lm_jett", false)
		motion = ""
	if not active:
		if jett_s >= 0.0:
			jett_s += dt
			if jett_s > DEPARTURE_S:
				jett_s = -1.0
				Bus.set_value("dock.transfer.status", "")
			Bus.set_value("dock.transfer.jett_s", jett_s)
		return dt
	if not staged_pair():
		active = false
		publish(0.0)
		return dt
	if stroke < 1.0:
		var duration := float(Docking.params()["retract_s"])
		var remaining := (1.0 - stroke) * duration
		stroke = 1.0 if dt >= remaining - 1e-8 else stroke + dt / duration
		return maxf(0.0, dt - remaining)
	if not motion.is_empty():
		match motion:
			"cm_open", "cm_shut": cm_hatch = _step(cm_hatch, motion == "cm_open", dt / HATCH_S)
			"lm_open", "lm_shut": lm_hatch = _step(lm_hatch, motion == "lm_open", dt / HATCH_S)
			"out", "back": position = _step(position, motion == "out", dt / CROSS_S)
			"case": samples = _step(samples, true, dt / CASE_S)
	return dt


func _step(value: float, forward: bool, amount: float) -> float:
	var target := 1.0 if forward else 0.0
	var next := move_toward(value, target, amount)
	if absf(target - next) < 1e-8:
		motion = ""
		return target
	return next


func _actions(psi: float) -> String:
	if not active:
		return "SEPARATED" if jett_s >= 0.0 else ""
	if location() != "transit":
		enabled.append("inspect")
	if stroke < 1.0:
		return "RETRACTING" if stroke < LATCH_START else "LATCHING"
	if not motion.is_empty():
		match motion:
			"out": return "TO LM"
			"back": return "TO CM"
			"case": return "PASSING SAMPLES"
			"release": return "JETTISON"
			_: return "MOVING HATCH"
	if Bus.get_value("mission.cabin_vented", false):
		return "CM DEPRESSURIZED"
	var mode := int(Bus.get_value("ctl.dock.vent", 0))
	var ready := absf(CABIN_PSI - psi) <= MAX_DP and mode != 3
	if cm_hatch == 0.0:
		if not ready:
			enabled.append("equalize")
		else:
			enabled.append("cm")
		if psi > MAX_DP or mode == 1:
			enabled.append("vent")
		elif not has_samples or samples == 1.0:
			enabled.append("jettison")
		if mode == 3:
			return "VENTING" if psi > MAX_DP else "TUNNEL VENTED"
		if ready:
			return "OPEN CM HATCH" if samples == 0.0 else "VENT TUNNEL"
		return "PRESSURIZING" if mode == 1 else "HARD DOCK"
	if lm_hatch == 0.0:
		enabled.append("cm")
		if ready:
			enabled.append("lm")
		return "CLOSE CM HATCH" if samples == 1.0 else "OPEN LM HATCH"
	if ready:
		enabled.append("cross")
		if position == 0.0:
			enabled.append("lm")
			return "CLOSE LM HATCH" if samples == 1.0 else "ENTER LM"
		if has_samples and samples == 0.0:
			enabled.append("samples")
			return "PASS SAMPLES"
		return "RETURN TO CM"
	return "CHECK PRESSURE"


func publish(psi: float) -> void:
	enabled = []
	var status := _actions(psi)
	var secure := not active or (stroke == 1.0 and sealed() \
		and psi <= MAX_DP and int(Bus.get_value("ctl.dock.vent", 0)) != 1)
	Bus.set_value("dock.transfer.active", active)
	Bus.set_value("dock.transfer.stroke", stroke if active else 0.0)
	Bus.set_value("dock.transfer.latches", floori(LATCH_COUNT * inverse_lerp(LATCH_START, 1.0, maxf(LATCH_START, stroke))) if active else 0)
	Bus.set_value("dock.transfer.cm_hatch", cm_hatch)
	Bus.set_value("dock.transfer.lm_hatch", lm_hatch)
	Bus.set_value("dock.transfer.psi", psi)
	Bus.set_value("dock.transfer.location", location())
	Bus.set_value("dock.transfer.returning", motion == "back")
	Bus.set_value("dock.transfer.passing", motion == "case")
	Bus.set_value("dock.transfer.position", position)
	Bus.set_value("dock.transfer.has_samples", has_samples)
	Bus.set_value("dock.transfer.samples", samples)
	Bus.set_value("dock.transfer.status", status)
	Bus.set_value("dock.transfer.secure", secure)
	Bus.set_value("dock.transfer.enabled", enabled)
	Bus.set_value("dock.transfer.jett_q", jett_q)
	Bus.set_value("dock.transfer.jett_s", jett_s)


func snapshot() -> Dictionary:
	return {"active": active, "stroke": stroke, "cm": cm_hatch, "lm": lm_hatch, "position": position,
		"samples": samples, "has_samples": has_samples, "motion": motion, "jett_s": jett_s,
		"jett_q": [jett_q.x, jett_q.y, jett_q.z, jett_q.w]}


func restore(d: Dictionary) -> void:
	active = staged_pair()
	if d.is_empty() and active:
		# Schema 36 flights already store the time of probe contact.
		begin()
		var age := SimClock.get_seconds - float(Bus.get_value("dock.capture_get", -1e9))
		stroke = clampf(age / float(Docking.params()["retract_s"]), 0.0, 1.0)
		return
	stroke = float(d.get("stroke", 0.0))
	cm_hatch = float(d.get("cm", 0.0))
	lm_hatch = float(d.get("lm", 0.0))
	position = float(d.get("position", 0.0))
	samples = float(d.get("samples", 0.0))
	has_samples = bool(d.get("has_samples", false))
	motion = str(d.get("motion", ""))
	jett_s = float(d.get("jett_s", -1.0))
	var q: Array = d.get("jett_q", [0, 0, 0, 1])
	jett_q = Quaternion(q[0], q[1], q[2], q[3])
