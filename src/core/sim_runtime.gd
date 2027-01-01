## Owns the truth owners for one running mission and implements the
## snapshot/restore contract across them (same shape as the SimRuntime of
## gemini-capsule, https://github.com/scomofo/gemini-capsule, which this
## project derives from). Used by main.gd and, headless, by the tests.
class_name SimRuntime
extends RefCounted

## 2: the vehicles' dynamics and systems under "vehicles" (slice 3a).
## 3: the LGC's rendezvous state (slice 3e).
## 4: Mission Control's planned times and timeline (slice 3f).
## 5: ECI is the ICRF of JPL's ephemeris, and the S-IVB's TLI yaw (slice 4a).
## 6: the CMC's own state vector, the CSM's unmodelled forces and the
##    dispersions' seed and draws (slice 4b).
## 7: the CMC's IMU (REFSMMAT, the platform, its drift) and alignment
##    programs, and the optics (slice 4c).
## 8: the CMC's navigation filter, and P22's and P23's sightings (slice 4d).
## 9: the Moon's gravity field's samples each trajectory holds, the
##    truth's and the computers' state vectors' (slice 5b).
## 10: the thrust each trajectory's samples ahead were taken with, for
##    them to be taken again when a burn begins or ends (slice 5b).
## 11: the IU's target conic and its iterative guidance's state (slice 5c).
## 12: the launch vehicle's (slice 5d).
## 13: the CMC's steered thrust direction, which cross-product steering
##    holds in a burn's last seconds (slice 5e).
## 14: the CMC's entry programs and guidance, and the CM's roll rate
##    (slice 5f).
## 15: the master alarm circuit (slice 6a).
## 16: the LGC's throttle schedule for P40, uplinked with a DPS burn's PAD
##    (slice 7b).
## 17: whether noun 69 moved the LGC's landing site (slice 7c).
## 18: the LM as a lifeboat (slice 7d): its batteries, its AGS, the LGC's
##    IMU and coarse align, the CSM's O2 tank 1 leak.
## 19: the failure catalog (slice 9a): the armed and the failed, and the
##    parts each system has failed; the O2 tank's failure moved off the
##    mission.
## 20: Apollo 11's program alarms (slice 9b): the LGC's Executive (its jobs
##    and their schedule), its restarts and alarm registers, and the
##    ground's answers to them.
## 21: the backups (slice 9c): the SCS's GDC, hold and SPS latch, the SPS's
##    gimbal, and the EMS's counters and scroll.
## 22: the launch's aborts (slice 9d): the EDS's and the escape tower's
##    state, the launch vehicle's failures and cutoff, the ELS's
##    controller, the failures armed on an event, and the abort's mode and
##    the ground's calls.
## 23: the LM's aborts (slice 9e): the LGC's abort programs and their TPI
##    times, the engines' abort arming, the descent helium, the LM RCS's
##    failed regulators, the LM's caution and warning, and the ground's
##    abort TPI.
## 24: Apollo 12's lightning (slice 10c): the fuel cells tripped off their
##    buses and their switches, the SCE's NORM supply, the platform
##    tumbled, and the ground's calls about them.
## 25: Apollo 13's centre engine (slice 10d): the S-II's velocity gain the
##    IU has sensed and its command to shift the mixture ratio on it.
## 26: the LGC's platform (slice 11a): its P52 on the alignment optical
##    telescope, TLAND, the AOT's detent, and the LM's IMU real.
## 27: P57 on the surface (slice 11b): its option, technique, gravity
##    vectors and stored attitude, R59's star and the surface marks, and
##    the AOT's reticle.
## 28: Luminary's steering (slice 11c): KALCMANU's turn in progress, and
##    the LGC's burns on its External ΔV steering.
## 29: the rendezvous radar and Luminary's P20 (slice 11d): the antenna,
##    its lock and its errors, and P20's filter, flags and marks.
## 30: the AGS's flight program (slice 11e): FP6's memory, the DEDA, the
##    AGS's frame and its 40-ms logic, and the LGC's R47.
## 31: R47's downlist (slice 12a): the state vectors on the AGS's list while
##    R47 sends them.
## 32: Apollo 14's ABORT switch (slice 12a): the LGC's mode register, its
##    LETABORT and ZOOMFLAG and the words the crew loaded, P63's times for
##    LETABORT and ZOOM, and the switch's short.
## 33: Apollo 14's landing radar (slice 12a): its range scale, and when it
##    last came on.
## 34: Apollo 14's transposition and docking (slice 12a): the docking
##    probe's capture latches, the last contact and the probe's retraction,
##    and the LM in the S-IVB's adapter as the CSM's target.
## 35: Apollo 15's way home (slice 12b): the ELS's failed main parachute,
##    and the cabin vented for Worden's EVA.
## 36: the SPS's servo loops (slice 12c): the gimbal motors, the loops'
##    failed rate feedback and its limit cycle, and the GPI's trim.
const SCHEMA_VERSION := 36
## The CSM's systems (the S-IVB's among them, for the stack).
const SYSTEMS := [
	["eps", "res://src/systems/eps.gd"],
	["ecs", "res://src/systems/ecs.gd"],
	["cabin_systems", "res://src/systems/cabin_systems.gd"],
	["agc", "res://src/systems/agc.gd"],
	["ems", "res://src/systems/ems.gd"],
	["scs", "res://src/systems/scs.gd"],
	["rcs", "res://src/systems/rcs.gd"],
	["sps", "res://src/systems/sps.gd"],
	["lv", "res://src/systems/launch_vehicle.gd"],
	["eds", "res://src/systems/eds.gd"],
	["les", "res://src/systems/les.gd"],
	["sivb", "res://src/systems/sivb.gd"],
	["els", "res://src/systems/els.gd"],
	["optics", "res://src/systems/optics.gd"],
	["sce", "res://src/systems/sce.gd"],
	["probe", "res://src/systems/docking_probe.gd"],
	["cw", "res://src/systems/caution_warning.gd"],
]
## The LM's systems. They come after the CSM's, so in each clock stage
## they tick after the CSM's.
const LM_SYSTEMS := [
	["lm_eps", "res://src/systems/lm_eps.gd"],
	["lgc", "res://src/systems/lgc.gd"],
	["ags", "res://src/systems/ags.gd"],
	["lm_rcs", "res://src/systems/lm_rcs.gd"],
	["dps", "res://src/systems/dps.gd"],
	["aps", "res://src/systems/aps.gd"],
	["lr", "res://src/systems/landing_radar.gd"],
	["rr", "res://src/systems/rendezvous_radar.gd"],
	["aot", "res://src/systems/aot.gd"],
	["lm_cw", "res://src/systems/lm_caution_warning.gd"],
]
## Crew control defaults: CMC attitude source, HOLD, SPS disarmed, its
## gimbal motors off and TVC GMBL DRIVE at AUTO, the THC not clockwise, UP
## TLM CM in ACCEPT, the SCS at RATE LOW, ATT DEADBAND MIN and TVC AUTO, the
## EMS OFF, the optics in CMC mode at MED speed, the CM's loads all on
## its own buses; the LM's DAP in HOLD, its engines disarmed and both RCS
## systems open, the PGNS's breakers in and its guidance in control, the
## AGS off, the TTCA's throttle at its minimum, the rendezvous radar's mode
## switch at AUTO TRACK (0 LGC, 1 AUTO TRACK, 2 SLEW), where Apollo 11's
## radar ranging test after DOI left it, the AOT in its front detent, and
## docked, the LM powered down;
## EDS AUTO, 2 ENG OUT and LV RATES on, as the launch has them, the abort
## handle at neutral; the LM's ABORT out; SCE PWR at NORM.
const CONTROL_DEFAULTS := {
	"ctl.scs.att_source": 0, "ctl.cmc.mode": 1, "ctl.cmc.up_tlm": true,
	"ctl.scs.rate": 0, "ctl.scs.att_db": 0, "ctl.scs.gdc_align": false, "ctl.scs.tvc": 0,
	"ctl.ems.function": 0, "ctl.ems.set": 0,
	"ctl.optics.zero": false, "ctl.optics.mode": 1, "ctl.optics.speed": 1, "ctl.optics.hc": Vector3.ZERO,
	"ctl.optics.mark": false, "ctl.optics.mark_reject": false,
	"ctl.sps.arm_a": false, "ctl.sps.arm_b": false, "ctl.sps.thrust_on": false,
	"ctl.sps.gmbl_p1": 0, "ctl.sps.gmbl_y1": 0, "ctl.sps.gmbl_p2": 0, "ctl.sps.gmbl_y2": 0,
	"ctl.scs.tvc_drive_p": 0, "ctl.scs.tvc_drive_y": 0, "ctl.scs.gpi_trim_p": 0, "ctl.scs.gpi_trim_y": 0,
	"ctl.thc_cw": false,
	"ctl.cabin.flood": 3, "ctl.cabin.integral": 2,
	"ctl.rcs.auto_a": 2, "ctl.rcs.auto_c": 2, "ctl.rcs.auto_b": 0, "ctl.rcs.auto_d": 0,
	"ctl.rcs.cb_ac_roll_a": true, "ctl.rcs.cb_ac_roll_b": true, "ctl.rcs.cb_bd_roll_a": true,
	"ctl.rcs.cb_bd_roll_b": true, "ctl.rcs.cb_pitch_a": true, "ctl.rcs.cb_pitch_b": true, "ctl.rcs.cb_yaw_a": true,
	"ctl.rcs.cb_yaw_b": true, "ctl.rcs.cb_logic_a": true, "ctl.rcs.cb_logic_b": true,
	"ctl.eps.fc1_pump": 1, "ctl.eps.fc2_pump": 2, "ctl.eps.fc3_pump": 1, "ctl.eps.cb_ac1": true,
	"ctl.eps.cb_ac2": true, "ctl.eps.cb_lm_power": true, "ctl.ecs.cb_glycol_pump": true,
	"ctl.ecs.cb_cabin_fan": true,
	"ctl.audio.cdr.pad": true, "ctl.audio.cdr.master": 3, "ctl.audio.cdr.power": true, "ctl.audio.cdr.sband": true,
	"ctl.audio.cdr.intercom": true, "ctl.audio.cdr.vhf": true,
	"ctl.audio.cmp.pad": true, "ctl.audio.cmp.master": 3, "ctl.audio.cmp.power": true, "ctl.audio.cmp.sband": true,
	"ctl.audio.cmp.intercom": true, "ctl.audio.cmp.vhf": true,
	"ctl.audio.lmp.pad": true, "ctl.audio.lmp.master": 3, "ctl.audio.lmp.power": true, "ctl.audio.lmp.sband": true,
	"ctl.audio.lmp.intercom": true, "ctl.audio.lmp.vhf": true,
	"ctl.sps.gauging": 1, "ctl.ecs.glycol_feed": 2, "ctl.ecs.suit_1": 1, "ctl.ecs.suit_2": 0,
	"ctl.scs.fdai_power": 3, "ctl.sps.servo_1": 1, "ctl.sps.servo_2": 2,
	"ctl.dock.vent": 0,
	"ctl.ordeal.fdai1": false, "ctl.ordeal.fdai2": false, "ctl.ordeal.body": 1, "ctl.ordeal.alt": 2,
	"ctl.ordeal.light": 2, "ctl.ordeal.run": true, "ctl.ordeal.slew": 0,
	"ctl.cabin.coas_left": false, "ctl.cabin.utility_left": false,
	"ctl.cabin.utility_right": false, "ctl.cabin.coas_right": false,
	"ctl.rhc": Vector3.ZERO, "ctl.thc": Vector3.ZERO,
	"ctl.els.logic": false, "ctl.els.auto": false, "ctl.cw.master_alarm": false,
	"ctl.eps.fc1": true, "ctl.eps.fc2": true, "ctl.eps.fc3": true, "ctl.eps.cm_power": 2, "ctl.eps.lm_power": false,
	"ctl.eps.cb_fc1": true, "ctl.eps.cb_fc2": true, "ctl.eps.cb_fc3": true,
	"ctl.eps.cb_main_a": true, "ctl.eps.cb_main_b": true,
	"ctl.ecs.cabin_fan": true, "ctl.ecs.glycol_pump": true,
	"ctl.meter.rcs_qty": false, "ctl.meter.cryo_qty": false,
	"ctl.sce.power": 1,
	"ctl.seq.csm_sep": false, "ctl.seq.undock": false, "ctl.seq.probe_retract": false, "ctl.seq.lm_jett": false,
	"ctl.seq.cm_sm_sep": false,
	"ctl.eds.auto": true, "ctl.eds.two_eng": true, "ctl.eds.rates": true, "ctl.abort": false, "ctl.les.tower_jett": false,
	"ctl.ground.pad_request": "",
	"ctl.lm.mode": 1, "ctl.lm.rhc": Vector3.ZERO, "ctl.lm.thc": Vector3.ZERO,
	"ctl.lm.engine_arm": 0, "ctl.lm.stage": false, "ctl.lm.rcs.sys_a": true, "ctl.lm.rcs.sys_b": true,
	"ctl.lm.eng_start": false, "ctl.lm.eng_stop": false, "ctl.lm.rod": 0,
	"ctl.lm.power": false, "ctl.lm.pgns": true, "ctl.lm.ags": false, "ctl.lm.ags_align": false, "ctl.lm.guid_cont": 0,
	"ctl.lm.throttle": 0.1, "ctl.lm.rr_mode": 1, "ctl.lm.rr_slew_shaft": 0, "ctl.lm.rr_slew_trunnion": 0,
	"ctl.lm.rr_slew_rate": 1, "ctl.lm.abort": false, "ctl.lm.panel_tap": false, "ctl.lm.cb_ldg_rdr": true,
	"ctl.lm.cw.master_alarm": false,
	"ctl.lm.lights.panel": 2, "ctl.lm.lights.flood": 2,
	"ctl.lm.aot.detent": 2, "ctl.lm.aot.mark_x": false, "ctl.lm.aot.mark_y": false, "ctl.lm.aot.reject": false,
	"ctl.lm.aot.reticle": 0,
}

var mission: Mission
var dynamics: Dynamics
var sequencer: MissionSequencer
## The failure catalog at work (slice 9a).
var failures: Failures
var systems: Dictionary = {}
var nodes: Array[Node] = []


static func build(parent: Node, mission_path: String = "") -> SimRuntime:
	var rt := SimRuntime.new()
	rt.mission = Mission.load_file(mission_path) if mission_path != "" else Mission.load_default()
	SimClock.liftoff_jd = float(rt.mission.data.get("liftoff_jd", SimClock.liftoff_jd))
	for k in CONTROL_DEFAULTS:
		if not Bus.has_channel(k):
			Bus.set_value(k, CONTROL_DEFAULTS[k])
	rt.dynamics = Dynamics.new()
	rt.dynamics.name = "Dynamics"
	parent.add_child(rt.dynamics)
	rt.nodes.append(rt.dynamics)
	for pair in SYSTEMS + LM_SYSTEMS:
		var n: Node = load(pair[1]).new()
		n.name = str(pair[0]).to_upper()
		parent.add_child(n)
		rt.systems[pair[0]] = n
		rt.nodes.append(n)
	# Luminary 1A, Apollo 11's, counted the rendezvous radar's CDU pulses.
	rt.lgc().rr_cdu_zeroed = bool(rt.mission.section("lgc").get("rr_cdu_zeroed", true))
	rt.sequencer = MissionSequencer.new()
	rt.sequencer.name = "MissionSequencer"
	rt.sequencer.mission = rt.mission
	rt.sequencer.dynamics = rt.dynamics
	rt.sequencer.systems = rt.systems
	parent.add_child(rt.sequencer)
	rt.nodes.append(rt.sequencer)
	rt.failures = Failures.new()
	rt.failures.name = "Failures"
	rt.failures.mission = rt.mission
	rt.failures.systems = rt.systems
	rt.sequencer.failures = rt.failures
	parent.add_child(rt.failures)
	rt.nodes.append(rt.failures)
	return rt


## The CMC.
func agc() -> Agc:
	return systems["agc"]


## The LGC.
func lgc() -> Lgc:
	return systems["lgc"]


func free_nodes() -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()
	nodes.clear()


## The checkpoint: the clock, the mission, the crew's controls, and a map
## of vehicles, each with its dynamics and the systems it carries. The CSM
## is always there. The LM is there while it flies free; docked (or in the
## S-IVB's adapter) it is part of the CSM's configuration, and its systems
## are in the CSM's entry. After LM JETT they are gone with it.
func snapshot() -> Dictionary:
	var csm_systems := _systems_snapshot(SYSTEMS)
	var vehicles := {"csm": {"dynamics": dynamics.snapshot(), "systems": csm_systems}}
	if dynamics.lm != null:
		vehicles["lm"] = {"dynamics": dynamics.lm.snapshot(), "systems": _systems_snapshot(LM_SYSTEMS)}
	elif dynamics.has_lm():
		csm_systems.merge(_systems_snapshot(LM_SYSTEMS))
	var ctl := {}
	for c in Bus.channels():
		if c.begins_with("ctl."):
			var v = Bus.get_value(c)
			ctl[c] = [v.x, v.y, v.z] if v is Vector3 else v
	return {
		"schema_version": SCHEMA_VERSION,
		"mission_id": mission.id(),
		"clock": SimClock.snapshot(),
		"mission": sequencer.snapshot(),
		"failures": failures.snapshot(),
		"vehicles": vehicles,
		"controls": ctl,
	}


func _systems_snapshot(list: Array) -> Dictionary:
	var out := {}
	for pair in list:
		out[pair[0]] = systems[pair[0]].snapshot()
	return out


func _systems_restore(list: Array, d: Dictionary) -> void:
	for pair in list:
		if d.has(pair[0]):
			systems[pair[0]].restore(d[pair[0]])


## Restore a snapshot (possibly round-tripped through JSON). Returns an
## error string, empty on success.
func restore(d: Dictionary) -> String:
	if not d.has("schema_version"):
		return "checkpoint missing 'schema_version'"
	if int(d["schema_version"]) != SCHEMA_VERSION:
		return "checkpoint schema %s, expected %d" % [d["schema_version"], SCHEMA_VERSION]
	for key in ["clock", "mission", "vehicles"]:
		if not d.has(key):
			return "checkpoint missing '%s'" % key
	var csm: Dictionary = d["vehicles"].get("csm", {})
	for key in ["dynamics", "systems"]:
		if not csm.has(key):
			return "checkpoint missing 'vehicles.csm.%s'" % key
	if str(d.get("mission_id", "")) != mission.id():
		return "checkpoint is for mission '%s'" % d.get("mission_id", "")
	# Older checkpoints predate the breakers, meter selectors and ECS.
	# Never inherit a command from the flight we are replacing.
	var controls: Dictionary = d.get("controls", {})
	for c in CONTROL_DEFAULTS:
		if not controls.has(c):
			Bus.set_value(c, CONTROL_DEFAULTS[c])
	for c in controls:
		var v = controls[c]
		Bus.set_value(c, Vector3(v[0], v[1], v[2]) if v is Array and v.size() == 3 else v)
	SimClock.restore(d["clock"])
	var lm: Dictionary = d["vehicles"].get("lm", {})
	dynamics.restore(csm["dynamics"], lm.get("dynamics", {}))
	_systems_restore(SYSTEMS, csm["systems"])
	_systems_restore(LM_SYSTEMS, lm.get("systems", csm["systems"]))
	# Again, with the LM's power known: docked and powered, its channels are
	# the stack's.
	dynamics.publish_state()
	sequencer.restore(d["mission"])
	# Recompute after the dock and EVA states, also clearing retained
	# resolver and tunnel values on pre-panel schema 36 saves.
	systems["cabin_systems"].restore(csm["systems"].get("cabin_systems", {}))
	if not csm["systems"].has("ecs"):
		# The sequencer has now restored the cabin vent state, even when
		# loading a second vented flight produces no change event.
		systems["ecs"].restore({"co2_mmhg": 0.0} if sequencer.cabin_vented else {})
	failures.restore(d.get("failures", {}))
	return ""


func save_file(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(snapshot(), "\t"))
	return OK


func load_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "cannot open " + path
	var d = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return "checkpoint is not a JSON object"
	return restore(d)
