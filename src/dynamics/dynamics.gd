## Owns the truth state of the vehicles (trajectory + attitude +
## configuration) and steps it on the SimClock. Never touches scene nodes;
## publishes to the Bus and presentation reads it (same contract as the
## Dynamics of gemini-capsule, https://github.com/scomofo/gemini-capsule).
##
## The CSM (in any configuration, the docked LM included) publishes dyn.*.
## Docked, the LM's descent engine and jets act on the stack when its crew
## has powered it up (Apollo 13's lifeboat): the engine's thrust along the
## LM's +X, the CSM's -X, and the jets' forces and torques turned into the
## CSM's axes [simplified: the thrust through the stack's centre of mass,
## as the engine's gimbal trim put it; the jets' torques the LM's own],
## and the docked LM's motion is published under lm.dyn.* as the stack's,
## in the LM's axes. After undocking the LM flies free as a second vehicle,
## under its own engines and RCS, and publishes lm.dyn.*; the docking
## channels (dock.*)
## give the ports' relative state (src/dynamics/docking.gd). A contact
## between the ports within the capture limits docks the vehicles again;
## any other contact rebounds. Flying transposition and docking (slice
## 12a), CSM/LV SEP leaves the CSM free of the LM on the S-IVB
## (start_tde()). The LM's mass, docked or free, follows its own
## propellant (its DPS, APS and RCS). The LM can land: CONTACT LIGHT
## when a probe touches the surface, touchdown when the footpads do, and
## then it sits on its gear, turning with the Moon, until its engine lifts
## it off.
##
## The CSM also feels small forces its computer doesn't model: the SM's
## vents, a steady force in body axes, and its attitude jets' net force
## while they fire, from their mismatched thrust (spacecraft.json
## "unmodelled", drawn from the mission's seed: disperse()). Its
## accelerometers sense them, but the CMC's state vector takes them in
## only while Average-G runs. They act through coast steps, which wait only
## for the commanded forces [simplified: the vent is steady, the LM and the
## S-IVB have none].
##
## In a launch abort (slice 9d) the escape tower pulls the CM away from the
## pad or the Saturn V as the launch escape vehicle (cm_les): the escape
## motor's thrust along the tower (les.thrust_n, les.dir), its drag, tower
## or heat shield first (les.blunt), and the attitude the escape system
## gives it (les.q), until the tower's jettison leaves the CM.
##
## Apollo 13 jettisoned its SM with the LM docked (cm_lm), and the LM from
## the CM with the docking tunnel's pressure, which pushed the CM back
## (spacecraft.json "docking": tunnel_impulse_ns) [simplified: the other
## missions' LM jettisons, from the CSM, leave it as it was].
##
## Reads:  sps.thrust_n, sps.gimbal_rad, scs.busy, rcs.force_body,
##         rcs.torque_body, sivb.thrust_n,
##         sivb.dir, sps.prop_kg, rcs.sm_prop_kg, rcs.cm_prop_kg,
##         sivb.prop_kg, els.drogue, els.mains, els.main_cds_factor,
##         guid.bank_cmd_deg, les.thrust_n, les.dir, les.q, les.mass_kg, les.blunt,
##         guid.bank_auto, ctl.rhc, guid.dap_busy; the LM's lm.dps.thrust_n,
##         lm.aps.thrust_n, lm.rcs.force_body, lm.rcs.torque_body,
##         lm.dps.prop_kg, lm.aps.prop_kg, lm.rcs.prop_kg, lm.guid.dap_busy,
##         lm.ags.dap_busy, lm.sys.powered, dock.probe.latches_failed,
##         dock.probe.retracted
## Writes: dyn.* (see publish_state), lm.dyn.* (the free LM's; docked,
##         its config, and while its crew has it powered its motion as the
##         stack's: primary, r_m, v_mps, att_q, omega, mass_kg, dv_step),
##         dock.state (none, docked, free, or tde while the CSM flies free
##         of the LM in the adapter), dock.seated (the probe held in the
##         drogue, for DockingProbe's retraction), dock.range_m,
##         dock.range_rate_mps, dock.rel_pos, dock.rel_vel (the LM's port
##         relative to the CSM's, CSM body axes), dock.misalign_deg,
##         dock.contact (the last contact, Docking.contact()),
##         lm.contact_light, lm.touchdown (Vehicle's), lm.descent_stage
##         (the spent descent stage's Moon-fixed pose), sys.coast_ok
class_name Dynamics
extends Node

## The probe met the drogue: [param contact] is Docking.contact()'s.
signal docking_contact(contact: Dictionary)
## The LM's footpads met the surface: [param touchdown] is Vehicle's.
signal lm_touchdown(touchdown: Dictionary)
## The landed LM left the surface at GET [param get_s].
signal lm_liftoff(get_s: float)

## Within this range of each other the vehicles take coast steps no longer
## than PROXIMITY_DT, so a contact between the ports is caught near where
## it happens.
const PROXIMITY_M := 200.0
const PROXIMITY_DT := 1.0
## How far past the drogue's face a probe pushing into it touches it, and
## how far out of it one held in it under +X may bounce, m [estimated].
const SEAT_DEPTH_M := 0.5
const SEAT_GAP_M := 0.05
## Above this height over the reference sphere the LM is clear of any
## ground (the Moon's highest is 10.8 km).
const SURFACE_CHECK_M := 11000.0
## A landed LM lifts off on thrust beyond its weight by this factor, held
## this long.
const LIFTOFF_MARGIN := 1.1
const LIFTOFF_S := 0.5
## Above this height the Saturn V's drag is left out, m.
const LV_AERO_TOP_M := 150000.0
## The entry roll's time constant in its last degree, s: it settles on the
## command without hunting.
const BANK_SETTLE_S := 0.5

var traj: Trajectory = Trajectory.new()
var attitude: Attitude = Attitude.new()
var config: String = "stack"
var mass: float = 0.0
var landed: bool = false
var landed_speed: float = 0.0
## Entry bank angle (rad): the CM's lift-vector roll about the velocity,
## positive with the lift to the right; and its rate (rad/s).
var bank: float = 0.0
var bank_rate: float = 0.0
var g_load: float = 0.0
var max_g: float = 0.0
## Inertial non-gravitational ΔV accumulated since construction, m/s
## (what the IMU accelerometers integrate). Doubles.
var sensed_dv: PackedFloat64Array = PackedFloat64Array([0, 0, 0])
## The CSM's unmodelled forces (disperse()): the vents' steady force, N,
## and the attitude jets' net force as a fraction of the force their
## torque takes, both in body axes.
var vent_force: Vector3 = Vector3.ZERO
var jet_imbalance: Vector3 = Vector3.ZERO
var last_force_body: Vector3 = Vector3.ZERO
var last_torque: Vector3 = Vector3.ZERO
## The LM while it flies free of the CSM; null while it is docked (part of
## the csm_lm configuration), before transposition and after LM JETT.
var lm: Vehicle = null
## The docked LM's configuration: "lm", or "lm_ascent" once staged.
var lm_config: String = "lm"
## A stationary landmark, separate from the free LM. Its pose is that
## of the combined vehicle just before its centre of mass changed.
var descent_stage: Dictionary = {}
## The probe tip's height above the drogue, and its offset across it, at
## the last step: a contact is where the height crosses zero.
var _last_axial: float = 0.0
var _last_lateral: Vector3 = Vector3.ZERO
## When the probe last touched the drogue, GET s.
var _contact_get: float = -1.0e9


func _ready() -> void:
	SimClock.add_ticker(tick, SimClock.Stage.DYNAMICS)
	update_mass()
	publish_state()


func _exit_tree() -> void:
	SimClock.remove_ticker(tick)


func initialize(primary: String, get_s: float, pos: Vector3, vel: Vector3, cfg: String) -> void:
	traj.set_state(primary, get_s, pos, vel)
	config = cfg
	lm = null
	lm_config = "lm"
	descent_stage = {}
	landed = false
	bank = 0.0
	bank_rate = 0.0
	max_g = 0.0
	attitude.omega = Vector3.ZERO
	_align_prograde()
	update_mass()
	publish_state()


## Draw the CSM's unmodelled forces from [param seed]: each body axis's
## share of the vent force and of the jets' imbalance normal, at
## spacecraft.json "unmodelled"'s standard deviations.
func disperse(seed: int) -> void:
	var u := SpacecraftData.section("unmodelled")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var sv := float(u.get("vent_force_n", 0.0))
	var sj := float(u.get("jet_imbalance", 0.0))
	vent_force = Vector3(rng.randfn(0.0, sv), rng.randfn(0.0, sv), rng.randfn(0.0, sv))
	jet_imbalance = Vector3(rng.randfn(0.0, sj), rng.randfn(0.0, sj), rng.randfn(0.0, sj))


## The CSM's unmodelled force now, body axes, N: its vents, and its
## attitude jets' imbalance while they fire [param torque]. None in the
## stack (the IU flies it) or for the CM alone.
func _unmodelled_force(torque: Vector3) -> Vector3:
	if config != "csm" and config != "csm_lm":
		return Vector3.ZERO
	var f := vent_force
	if torque != Vector3.ZERO and jet_imbalance != Vector3.ZERO:
		var c := SpacecraftData.config(config)
		var jets := absf(torque.x) / float(c["rcs_roll_arm_m"]) + (absf(torque.y) + absf(torque.z)) / float(c["rcs_pitch_arm_m"])
		f += jet_imbalance * jets
	return f


func set_configuration(cfg: String) -> void:
	assert(cfg in SpacecraftData.CONFIGS, "unknown configuration " + cfg)
	config = cfg
	if cfg == "cm":
		attitude.omega = Vector3.ZERO
	update_mass()
	Bus.set_value("dyn.config", config)


func update_mass() -> void:
	if config == "cm_les":
		mass = SpacecraftData.total_mass("cm", 0.0, 0.0,
			float(Bus.get_value("rcs.cm_prop_kg", 2.0 * SpacecraftData.section("cm_rcs")["ring_propellant_kg"])), 0.0) \
			+ float(Bus.get_value("les.mass_kg", 0.0))
		attitude.inertia = SpacecraftData.inertia(config, mass)
		return
	if config == "saturn_v":
		mass = float(Bus.get_value("lv.mass_kg", SpacecraftData.section("saturn_v")["liftoff_kg"]))
		attitude.inertia = SpacecraftData.inertia(config, mass)
		return
	mass = SpacecraftData.total_mass(config,
		float(Bus.get_value("sps.prop_kg", SpacecraftData.section("sps")["propellant_kg"])),
		float(Bus.get_value("rcs.sm_prop_kg", 4.0 * SpacecraftData.section("sm_rcs")["quad_propellant_kg"])),
		float(Bus.get_value("rcs.cm_prop_kg", 2.0 * SpacecraftData.section("cm_rcs")["ring_propellant_kg"])),
		float(Bus.get_value("sivb.prop_kg", SpacecraftData.section("sivb")["propellant_kg"])),
		_lm_mass(lm_config))
	attitude.inertia = SpacecraftData.inertia(config, mass)


## The LM's mass in [param cfg], from its systems' propellant (full tanks
## until they publish it); without an LM, the test article's.
func _lm_mass(cfg: String) -> float:
	if not SpacecraftData.carries_lm():
		return SpacecraftData.payload_mass()
	var f := SpacecraftData.lm_full_loads()
	return SpacecraftData.lm_total_mass(cfg, float(Bus.get_value("lm.dps.prop_kg", f[0])),
		float(Bus.get_value("lm.aps.prop_kg", f[1])), float(Bus.get_value("lm.rcs.prop_kg", f[2])))


## The LM is still with the mission: in the S-IVB's adapter, docked, or
## flying free (not jettisoned). A mission without one never has it.
func has_lm() -> bool:
	return lm != null or (SpacecraftData.carries_lm() and config in ["saturn_v", "stack", "csm_lm", "cm_lm"])


## The speed through the air, which turns with the Earth, m/s.
func air_speed() -> float:
	return Atmosphere.air_velocity(traj.pos(), traj.vel()).length()


func in_atmosphere() -> bool:
	return traj.primary == "earth" and traj.altitude() < Bodies.ENTRY_INTERFACE_ALT


## The air's dynamic pressure on the vehicle, Pa: zero outside the Earth's
## air.
func dynamic_pressure() -> float:
	if not in_atmosphere():
		return 0.0
	var v := air_speed()
	return 0.5 * Atmosphere.density(traj.altitude()) * v * v


func tick(dt: float) -> void:
	if landed:
		_step_lm(dt)
		_publish_docking()
		_publish_coast(false)
		return
	update_mass()
	if config == "saturn_v" and bool(Bus.get_value("lv.held", false)):
		_hold_on_pad(dt)
		return
	var ecl := attitude.eci_from_body()
	var force_body := Vector3.ZERO
	var force_eci := Vector3.ZERO
	var torque := Vector3.ZERO
	if config == "saturn_v":
		var d: Array = Bus.get_value("lv.dir", [1.0, 0.0, 0.0])
		force_eci += Vector3(d[0], d[1], d[2]).normalized() * float(Bus.get_value("lv.thrust_n", 0.0))
	elif config == "cm_les":
		var d: Array = Bus.get_value("les.dir", [1.0, 0.0, 0.0])
		force_eci += Vector3(d[0], d[1], d[2]).normalized() * float(Bus.get_value("les.thrust_n", 0.0))
	elif config != "stack":
		force_body += Bus.get_value("rcs.force_body", Vector3.ZERO)
		torque = Bus.get_value("rcs.torque_body", Vector3.ZERO)
		if SpacecraftData.sm_attached(config):
			var sps := _sps_thrust()
			force_body += sps[0]
			torque += sps[1]
		if lm_flies_stack():
			# The docked LM's engine and jets, turned from its axes into the
			# CSM's.
			var lm_force := Vector3(float(Bus.get_value("lm.dps.thrust_n", 0.0)), 0.0, 0.0)
			lm_force += Bus.get_value("lm.rcs.force_body", Vector3.ZERO)
			force_body += Docking.LM_IN_CSM * lm_force
			torque += Docking.LM_IN_CSM * (Bus.get_value("lm.rcs.torque_body", Vector3.ZERO) as Vector3)
	else:
		var sivb_f := float(Bus.get_value("sivb.thrust_n", 0.0))
		if sivb_f > 0.0:
			var d: Array = Bus.get_value("sivb.dir", [1.0, 0.0, 0.0])
			force_eci += Vector3(d[0], d[1], d[2]).normalized() * sivb_f
	var aero_eci := Vector3.ZERO
	var aero := config == "cm" and in_atmosphere()
	if aero:
		aero_eci = _aero_force()
	elif config == "saturn_v" and traj.primary == "earth" and traj.altitude() < LV_AERO_TOP_M:
		aero_eci = _lv_drag()
	elif config == "cm_les" and in_atmosphere():
		aero_eci = _lev_drag()
	force_eci += ecl * force_body + aero_eci
	last_force_body = force_body
	last_torque = torque
	# A coast step waits for the commanded forces to stop; the unmodelled
	# ones act through it.
	var commanded := force_eci != Vector3.ZERO
	force_eci += ecl * _unmodelled_force(torque)
	var a := force_eci / mass
	var ext := PackedFloat64Array([a.x, a.y, a.z]) if force_eci != Vector3.ZERO else PackedFloat64Array()
	traj.step(dt, ext)
	if ext.size() == 3:
		for i in 3:
			sensed_dv[i] += ext[i] * dt
	g_load = a.length() / Units.G0
	max_g = maxf(max_g, g_load)
	# Attitude.
	if config == "saturn_v":
		_align_lv()
	elif config == "cm_les":
		_align_les()
	elif config == "stack":
		_align_iu()
	elif aero:
		_entry_attitude(dt)
	else:
		attitude.step(dt, torque)
	if traj.altitude() <= 0.0:
		landed = true
		# Against the ground, which on the Earth turns with the air.
		landed_speed = air_speed() if traj.primary == "earth" else traj.speed()
		attitude.omega = Vector3.ZERO
	# A coast step may only be long when nothing acts on the vehicle AND no
	# autopilot is trying to (a controller cannot run at minute steps).
	var coasting := not commanded and torque == Vector3.ZERO and not aero and not landed and config != "cm_les" \
		and not bool(Bus.get_value("guid.dap_busy", false)) and not bool(Bus.get_value("scs.busy", false)) \
		and not (lm_flies_stack() and _lm_dap_busy())
	Bus.set_value("dyn.dv_step", [ext[0] * dt, ext[1] * dt, ext[2] * dt] if ext.size() == 3 else [0.0, 0.0, 0.0])
	_step_lm(dt)
	publish_state()
	_publish_coast(coasting and (lm == null or (lm.coasting and not _lm_dap_busy())))


## The SPS's force and torque in body axes, [force, torque]: its thrust
## along +X turned by the gimbal (sps.gimbal_rad, pitch and yaw), about its
## arm to the centre of mass (configurations' sps_gimbal_arm_m
## [estimated: the gimbal ring about 2.8 m behind the CSM's centre of mass,
## 6.5 m with the LM docked]). At its trim the thrust passes through the
## centre of mass.
func _sps_thrust() -> Array:
	var t := float(Bus.get_value("sps.thrust_n", 0.0))
	var g: Vector2 = Bus.get_value("sps.gimbal_rad", Vector2.ZERO)
	if t == 0.0 or g == Vector2.ZERO:
		return [Vector3(t, 0.0, 0.0), Vector3.ZERO]
	var arm := float(SpacecraftData.config(config).get("sps_gimbal_arm_m", 0.0))
	var f := Vector3(t * cos(g.x) * cos(g.y), -t * sin(g.y), t * sin(g.x))
	return [f, Vector3(0.0, arm * f.z, -arm * f.y)]


## The LM's autopilots are trying to turn it: its LGC's, or its AGS's.
func _lm_dap_busy() -> bool:
	return bool(Bus.get_value("lm.guid.dap_busy", false)) or bool(Bus.get_value("lm.ags.dap_busy", false))


## The LM is docked and its crew has it powered: its engine and jets fly
## the stack.
func lm_flies_stack() -> bool:
	return SpacecraftData.lm_docked(config) and bool(Bus.get_value("lm.sys.powered", false))


## The coast-step policy holds for both vehicles: a coast step is taken
## only while both coast (nothing acts on either, and neither's autopilot
## is trying to), and it is no longer than either trajectory allows, or
## than PROXIMITY_DT while they are close.
func _publish_coast(coasting: bool) -> void:
	Bus.set_value("sys.coast_ok", coasting)
	var dt := traj.coast_dt()
	if lm != null:
		dt = minf(dt, lm.traj.coast_dt())
		if float(Docking.relative(traj, attitude, lm)["range"]) < PROXIMITY_M:
			dt = minf(dt, PROXIMITY_DT)
	Bus.set_value("dyn.coast_dt_s", dt)


# --- the LM and docking -----------------------------------------------------------

## Undock the LM: the stack splits into the CSM and the LM, each moving as
## its part of the stack did, and the probe pushes them apart along the
## docking axis, momentum conserved. Returns false unless the LM is docked.
func undock() -> bool:
	if config != "csm_lm" or not _tunnel_secure():
		return false
	var p := Docking.params()
	var m_lm := _lm_mass(lm_config)
	var s := _split(m_lm, float(p["csm_port_m"]) + Docking.lm_port_m(lm_config), float(p["undock_speed_mps"]))
	lm = Vehicle.new("lm", lm_config, m_lm)
	lm.traj.set_state_d(traj.primary, traj.t, s)
	lm.attitude.q = (attitude.q * Docking.LM_IN_CSM).normalized()
	# [simplified] The LM's DAP nulls the stack's rates as it undocks: the
	# LM keeps none of them, and its DAP holds the attitude it undocked in.
	lm.attitude.omega = Vector3.ZERO
	config = "csm"
	update_mass()
	_arm_contact()
	publish_state()
	return true


## Split the stack into the CSM and a vehicle of [param m_other] kg, its
## centre of mass [param span] m ahead of the CSM's along +X (behind, for a
## negative span), each moving as its part did and [param push] m/s apart,
## momentum conserved. The CSM takes its part; returns the other's state.
func _split(m_other: float, span: float, push: float = 0.0) -> PackedFloat64Array:
	update_mass()
	var m := mass
	var ecl := attitude.eci_from_body()
	var x := ecl * Vector3.RIGHT
	var w := ecl * attitude.omega
	var off_csm := -x * (span * m_other / m)
	var off_o := x * (span * (m - m_other) / m)
	var dv_csm := w.cross(off_csm) - x * (push * m_other / m)
	var dv_o := w.cross(off_o) + x * (push * (m - m_other) / m)
	var s := traj.s.duplicate()
	for i in 3:
		s[i] += off_o[i]
		s[3 + i] += dv_o[i]
		traj.s[i] += off_csm[i]
		traj.s[3 + i] += dv_csm[i]
	return s


## CSM/LV SEP with transposition and docking flown (slice 12a): the stack
## splits into the CSM, ahead, and its target, the LM in the S-IVB's
## adapter (configuration lm_sivb), the IU holding its attitude
## [simplified: inertially]. Returns false unless the stack is whole.
func start_tde() -> bool:
	if config != "stack":
		return false
	var m_t := _tde_mass()
	var s := _split(m_t, -float(Docking.params()["tde_span_m"]))
	lm = Vehicle.new("lm", "lm_sivb", m_t)
	lm.traj.set_state_d(traj.primary, traj.t, s)
	lm.attitude.q = attitude.q
	lm.attitude.omega = Vector3.ZERO
	lm_config = "lm"
	config = "csm"
	_contact_get = -1.0e9
	update_mass()
	_arm_contact()
	publish_state()
	return true


## The ground's time for the extraction came with the crew not docked:
## the CSM docks as it is and draws the LM out [simplified]. Returns
## whether there was a target.
func finish_tde() -> bool:
	if not tde_in_progress():
		return false
	lm = null
	lm_config = "lm"
	set_configuration("csm_lm")
	publish_state()
	return true


## The CSM flies free of its target, the LM in the S-IVB's adapter.
func tde_in_progress() -> bool:
	return lm != null and lm.config == "lm_sivb"


## The LM and the S-IVB after TLI, kg: the LM's mass and the S-IVB's dry
## mass (its propellant left in it at CSM/LV SEP, the sequencer's zero).
func _tde_mass() -> float:
	return _lm_mass("lm") + float(SpacecraftData.section("mass")["sivb_dry_kg"]) + float(Bus.get_value("sivb.prop_kg", 0.0))


## Step the free LM under its engines and RCS, or the LM on the S-IVB,
## unpowered, the IU holding their attitude. On the surface it sits
## on its gear until its engine's thrust carries it off: thrust that beats
## its weight by LIFTOFF_MARGIN for LIFTOFF_S, not an engine tailing off
## after touchdown.
func _step_lm(dt: float) -> void:
	if lm == null:
		return
	lm.mass = _tde_mass() if lm.config == "lm_sivb" else _lm_mass(lm.config)
	lm.attitude.inertia = SpacecraftData.inertia(lm.config, lm.mass)
	if lm.config == "lm_sivb":
		lm.attitude.omega = Vector3.ZERO
	var thrust := float(Bus.get_value("lm.dps.thrust_n", 0.0)) + float(Bus.get_value("lm.aps.thrust_n", 0.0))
	if lm.landed:
		var up := lm.traj.pos().normalized()
		var lift := (lm.attitude.eci_from_body() * Vector3(thrust, 0.0, 0.0)).dot(up) / lm.mass
		var g := Bodies.MU_MOON / (lm.traj.radius() * lm.traj.radius())
		lm.lift_s = lm.lift_s + dt if lift > g * LIFTOFF_MARGIN else 0.0
		if lm.lift_s < LIFTOFF_S:
			lm.hold_on_surface(lm.traj.t + dt)
			# An engine running keeps the steps fine: its thrust builds, or
			# tails off, over them.
			lm.coasting = thrust <= 0.0
			return
		lm.landed = false
		lm.lift_s = 0.0
		lm_liftoff.emit(lm.traj.t)
	var force := Vector3(thrust, 0.0, 0.0)
	force += Bus.get_value("lm.rcs.force_body", Vector3.ZERO)
	lm.step(dt, force, Bus.get_value("lm.rcs.torque_body", Vector3.ZERO))
	_check_surface()
	_check_contact()
	_retracted()


## The LM's centre of mass above its footpads on the surface, m (the
## ascent stage's sits on the descent stage).
static func lm_cm_height(cfg: String) -> float:
	var h := float(SpacecraftData.section("lm_gear")["cm_height_m"])
	return h + (Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent") if cfg == "lm_ascent" else 0.0)


## The LM's gear meets the surface (Terrain): CONTACT LIGHT when a probe
## touches, and touchdown when the footpads do. The touchdown's speeds are
## relative to the turning surface; beyond the gear's limits it is a hard
## landing [simplified: the gear meets the ground straight below the
## centre of mass, level; the LM doesn't tip over or break].
func _check_surface() -> void:
	if lm.traj.primary != "moon":
		return
	if lm.traj.radius() - Bodies.R_MOON > SURFACE_CHECK_M:
		Bus.set_value("lm.contact_light", false)
		return
	var gear := SpacecraftData.section("lm_gear")
	var cm := lm_cm_height(lm.config)
	var r := lm.traj.pos()
	var ground := Terrain.radius_under(Bodies.moon_fixed(lm.traj.t).transposed() * r)
	var alt := lm.traj.radius() - ground
	Bus.set_value("lm.contact_light", lm.config == "lm" and alt <= cm + float(gear["probe_m"]))
	if alt > cm:
		return
	var up := r.normalized()
	var rel := lm.traj.vel() - Bodies.moon_omega(lm.traj.t).cross(r)
	var down := -rel.dot(up)
	var across := (rel + up * down).length()
	lm.land(ground + cm)
	var at := Bodies.fixed_to_selenographic(lm.landed_pos)
	lm.touchdown = {"get_s": lm.traj.t, "vertical_mps": down, "horizontal_mps": across,
		"lat_deg": at.x, "lon_deg": at.y,
		"dps_thrust_n": float(Bus.get_value("lm.dps.thrust_n", 0.0)),
		"hard": down > float(gear["vertical_max_mps"]) or across > float(gear["horizontal_max_mps"])}
	Bus.set_value("lm.touchdown", lm.touchdown)
	lm_touchdown.emit(lm.touchdown)


## Stage the free LM: the ascent stage flies on from where its centre of
## mass was in the whole LM, moving and turning as the LM was, and the
## descent stage stays behind. On the surface its fixed pose is retained.
## A stage dropped in flight is not tracked.
## The docking port doesn't move. Returns false unless the whole LM flies
## free.
func stage_lm() -> bool:
	if lm == null or lm.config != "lm":
		return false
	var ecl := lm.attitude.eci_from_body()
	var off := ecl * Vector3(Docking.lm_port_m("lm") - Docking.lm_port_m("lm_ascent"), 0.0, 0.0)
	var dv := (ecl * lm.attitude.omega).cross(off)
	for i in 3:
		lm.traj.s[i] += off[i]
		lm.traj.s[3 + i] += dv[i]
	if lm.landed:
		# On the surface the ascent stage sits on the descent stage.
		if lm.traj.primary == "moon":
			var r := lm.landed_pos
			var q := lm.landed_q
			descent_stage = {"get_s": lm.traj.t, "landed_pos": [r.x, r.y, r.z],
				"landed_q": [q.x, q.y, q.z, q.w], "touchdown": lm.touchdown.duplicate()}
		lm.landed_pos += Bodies.moon_fixed(lm.traj.t).transposed() * off
	lm.config = "lm_ascent"
	lm.mass = _lm_mass(lm.config)
	lm.attitude.inertia = SpacecraftData.inertia(lm.config, lm.mass)
	_arm_contact()
	publish_state()
	return true


## Take the probe tip's place over the drogue as the start of the next
## step's contact check.
func _arm_contact() -> void:
	var g := Docking.relative(traj, attitude, lm)
	_last_axial = g["axial"]
	_last_lateral = g["lateral"]


## A contact is the probe tip reaching the drogue's face during the step,
## within the strike radius of its centre, or pushing into it at the face
## (held there under +X): within the capture limits, the capture latches
## working, it docks the vehicles, otherwise they rebound. The probe
## passing beside the LM touches nothing. Contacts within contact_repeat_s
## of the last are one attempt, reported once.
func _check_contact() -> void:
	var p := Docking.params()
	var g := Docking.relative(traj, attitude, lm)
	var axial: float = g["axial"]
	var lateral: Vector3 = g["lateral"]
	var closing := float(g["closing"])
	var strike := float(p["strike_radius_m"])
	var crossed := _last_axial > 0.0 and axial <= 0.0 and closing > 1e-6
	var pressing := not crossed and _last_axial <= 0.0 and axial <= 0.0 and axial > -SEAT_DEPTH_M \
		and closing > 1e-6 and lateral.length() <= strike
	if crossed or pressing:
		var f := _last_axial / (_last_axial - axial) if crossed else 1.0
		var miss := _last_lateral.lerp(lateral, f).length()
		if miss <= strike:
			var c := Docking.contact(g, miss, bool(Bus.get_value("dock.probe.latches_failed", false)))
			c["tde"] = lm.config == "lm_sivb"
			c["get_s"] = traj.t
			var repeat := traj.t - _contact_get < float(p["contact_repeat_s"])
			_contact_get = traj.t
			if c["captured"]:
				_capture()
			else:
				_rebound(g)
			if c["captured"] or not repeat:
				Bus.set_value("dock.contact", c)
				docking_contact.emit(c)
			return
	_last_axial = axial
	_last_lateral = lateral


## The probe retracted with the drogue held on it (DockingProbe's
## dock.probe.retracted): the rings are in and the ring latches fire, hard
## dock, as Apollo 14's crew docked on the sixth attempt with the capture
## latches failed (MSC-04112, section 14.1.1).
func _retracted() -> void:
	if lm == null or not bool(Bus.get_value("dock.probe.retracted", false)):
		return
	var c := {"captured": true, "fault": "", "retract": true, "tde": lm.config == "lm_sivb", "get_s": traj.t}
	_capture()
	Bus.set_value("dock.contact", c)
	docking_contact.emit(c)


## Capture: the vehicles are one again, the stack moving with their joint
## momentum and turning with their joint angular momentum about its centre
## of mass, in the CSM's attitude [simplified: the latches pull the LM
## straight].
func _capture() -> void:
	var tde := lm.config == "lm_sivb"
	var m_csm := mass
	var m_lm := lm.mass
	var m := m_csm + m_lm
	var rel := Docking.relative_state(traj, lm.traj)
	var to_body := attitude.body_from_eci()
	var ic := attitude.inertia
	var il := lm.attitude.inertia
	var wl := lm.attitude.omega
	var h := Vector3(ic.x * attitude.omega.x, ic.y * attitude.omega.y, ic.z * attitude.omega.z)
	h += to_body * lm.attitude.eci_from_body() * Vector3(il.x * wl.x, il.y * wl.y, il.z * wl.z)
	h += to_body * Vector3(rel[0], rel[1], rel[2]).cross(Vector3(rel[3], rel[4], rel[5])) * (m_csm * m_lm / m)
	# From the S-IVB the LM is drawn out at once [simplified: Apollo 14's
	# came 50 min on]: the stack at the CSM's and the LM's centre of mass,
	# with the momentum the three had.
	var to := Vector3(rel[0], rel[1], rel[2])
	var k := m_lm / m
	if tde:
		to += lm.attitude.eci_from_body() * Vector3(Docking.lm_port_m("lm_sivb") - Docking.lm_port_m("lm"), 0.0, 0.0)
		k = _lm_mass("lm") / (m_csm + _lm_mass("lm"))
	for i in 3:
		traj.s[i] += to[i] * k
		traj.s[3 + i] += rel[3 + i] * m_lm / m
	lm_config = "lm" if tde else lm.config
	lm = null
	# The LM's IMU senses nothing more of its own.
	Bus.set_value("lm.dyn.dv_step", [0.0, 0.0, 0.0])
	config = "csm_lm"
	update_mass()
	var i_s := attitude.inertia
	attitude.omega = Vector3(h.x / i_s.x, h.y / i_s.y, h.z / i_s.z)
	publish_state()


## A contact without capture: the probe rebounds from the drogue, taking
## back the restitution's share of the closing speed, momentum conserved
## [simplified: the vehicles' rates don't change].
func _rebound(g: Dictionary) -> void:
	var m_csm := mass
	var m_lm := lm.mass
	var m := m_csm + m_lm
	var n: Vector3 = g["n"]
	var dv := n * ((1.0 + float(Docking.params()["restitution"])) * float(g["closing"]))
	var back := n * -float(g["axial"])
	for i in 3:
		traj.s[i] += back[i] * m_lm / m
		traj.s[3 + i] += dv[i] * m_lm / m
		lm.traj.s[i] -= back[i] * m_csm / m
		lm.traj.s[3 + i] -= dv[i] * m_csm / m
	_arm_contact()


func _publish_docking() -> void:
	Bus.set_value("lm.descent_stage", descent_stage)
	Bus.set_value("dock.capture_get", _contact_get)
	var docked := SpacecraftData.lm_docked(config)
	var state := "docked" if docked else "none"
	if lm != null:
		state = "tde" if lm.config == "lm_sivb" else "free"
	Bus.set_value("dock.state", state)
	Bus.set_value("dock.seated", false)
	if lm == null:
		if docked:
			Bus.set_value("lm.dyn.config", lm_config)
			if lm_flies_stack():
				_publish_docked_lm()
		return
	lm.publish()
	var g := Docking.relative(traj, attitude, lm)
	var d: Vector3 = g["d"]
	var u: Vector3 = g["u"]
	var to_body := attitude.body_from_eci()
	Bus.set_value("dock.range_m", g["range"])
	Bus.set_value("dock.range_rate_mps", d.dot(u) / maxf(d.length(), 1e-6))
	Bus.set_value("dock.rel_pos", to_body * d)
	Bus.set_value("dock.rel_vel", to_body * u)
	Bus.set_value("dock.misalign_deg", g["misalign_deg"])
	# The probe held in the drogue, touching it within seated_s.
	var p := Docking.params()
	Bus.set_value("dock.seated", float(g["axial"]) < SEAT_GAP_M and (g["lateral"] as Vector3).length()
		<= float(p["strike_radius_m"]) and traj.t - _contact_get <= float(p["seated_s"]))


## The docked LM's motion, its crew having it powered: the stack's, in the
## LM's axes, as its IMU and computer see it.
func _publish_docked_lm() -> void:
	var inv := Docking.LM_IN_CSM.inverse()
	Bus.set_value("lm.dyn.primary", traj.primary)
	Bus.set_value("lm.dyn.r_m", [traj.s[0], traj.s[1], traj.s[2]])
	Bus.set_value("lm.dyn.v_mps", [traj.s[3], traj.s[4], traj.s[5]])
	Bus.set_value("lm.dyn.mass_kg", mass)
	Bus.set_value("lm.dyn.att_q", (attitude.q * Docking.LM_IN_CSM).normalized())
	Bus.set_value("lm.dyn.omega", inv * attitude.omega)
	Bus.set_value("lm.dyn.dv_step", Bus.get_value("dyn.dv_step", [0.0, 0.0, 0.0]))
	Bus.set_value("lm.dyn.landed", false)


## Both the undocking lever and LM JETT require the crew, hatches and
## pressure to be clear of the passage during return operations.
func _tunnel_secure() -> bool:
	return lm_config != "lm_ascent" or bool(Bus.get_value("dock.transfer.secure", true))


## LM JETT from the CM (Apollo 13's, an hour before entry): the docking
## tunnel's pressure pushes the vehicles apart along the docking axis, its
## impulse (spacecraft.json "docking": tunnel_impulse_ns) shared by their
## masses, and the CM flies on alone. From the CSM (the other missions'),
## the LM is gone and the CSM flies on as it was [simplified]. Returns
## false unless the LM is docked.
func jettison_lm() -> bool:
	if not SpacecraftData.lm_docked(config) or not _tunnel_secure():
		return false
	if config == "cm_lm":
		var push := float(Docking.params().get("tunnel_impulse_ns", 0.0)) / (mass - _lm_mass(lm_config))
		var back := attitude.eci_from_body() * Vector3(-push, 0.0, 0.0)
		for i in 3:
			traj.s[3 + i] += back[i]
		set_configuration("cm")
	else:
		set_configuration("csm")
	lm_config = "lm"
	publish_state()
	return true


## On the pad, held by the holddown arms: the vehicle turns with the Earth,
## from its state at the step's end.
func _hold_on_pad(dt: float) -> void:
	var p: Array = Bus.get_value("lv.pad_fixed", [])
	if p.size() == 3:
		traj.set_state_d("earth", traj.t + dt, LaunchVehicle.pad_state_of(p, traj.t + dt))
	_align_lv()
	g_load = 1.0
	Bus.set_value("dyn.dv_step", [0.0, 0.0, 0.0])
	publish_state()
	_publish_coast(false)


## The Saturn V's drag through the turning air: its axial force
## coefficient at the Mach number on its cross-section (spacecraft.json
## "saturn_v"), along the air's velocity [simplified: the angle of attack's
## normal force left out], inertial N.
func _lv_drag() -> Vector3:
	var h := traj.altitude()
	var va := Atmosphere.air_velocity(traj.pos(), traj.vel())
	var sp := va.length()
	if sp < 1e-3:
		return Vector3.ZERO
	var d := SpacecraftData.section("saturn_v")
	var mach := sp / Atmosphere.sound_speed(h)
	var table: Array = d["cd_mach"]
	var cd := float(table[-1][1])
	for i in range(1, table.size()):
		if mach <= float(table[i][0]):
			var m0 := float(table[i - 1][0])
			cd = lerpf(float(table[i - 1][1]), float(table[i][1]), (mach - m0) / (float(table[i][0]) - m0))
			break
	return -va / sp * 0.5 * Atmosphere.density(h) * sp * sp * cd * float(d["reference_area_m2"])


## The launch escape vehicle's drag, inertial N: along the air's velocity,
## on the CM's heat shield's area, tower first (les "cd_tower_forward")
## until the canards turn it blunt end forward (the CM's own) [estimated].
func _lev_drag() -> Vector3:
	var v := Atmosphere.air_velocity(traj.pos(), traj.vel())
	var sp := v.length()
	if sp < 1e-3:
		return Vector3.ZERO
	var ad := SpacecraftData.section("cm_aero")
	var cd := float(ad["cd"]) if bool(Bus.get_value("les.blunt", false)) \
		else float(SpacecraftData.section("les")["cd_tower_forward"])
	return -v / sp * 0.5 * Atmosphere.density(traj.altitude()) * sp * sp * cd * float(ad["reference_area_m2"])


## The escape system flies the launch escape vehicle: the attitude is the
## one it publishes.
func _align_les() -> void:
	var q: Array = Bus.get_value("les.q", [])
	if q.size() == 4:
		attitude.q = Quaternion(q[0], q[1], q[2], q[3]).normalized()
	attitude.omega = Vector3.ZERO


## The Instrument Unit flies the Saturn V: the attitude is the one it
## publishes.
func _align_lv() -> void:
	var q: Array = Bus.get_value("lv.q", [])
	if q.size() == 4:
		attitude.q = Quaternion(q[0], q[1], q[2], q[3]).normalized()
	attitude.omega = Vector3.ZERO


## Aerodynamic + parachute force on the CM, inertial N, through the turning
## air.
func _aero_force() -> Vector3:
	var v := Atmosphere.air_velocity(traj.pos(), traj.vel())
	var sp := v.length()
	if sp < 1e-3:
		return Vector3.ZERO
	var rho := Atmosphere.density(traj.altitude())
	var q := 0.5 * rho * sp * sp
	var ad := SpacecraftData.section("cm_aero")
	var els := SpacecraftData.section("els")
	var vhat := v / sp
	var cds := float(ad["cd"]) * float(ad["reference_area_m2"])
	var lift := 0.0
	if bool(Bus.get_value("els.mains", false)):
		var frac := float(Bus.get_value("els.main_fraction", 1.0))
		var mains := float(els["main_cds_m2"]) * frac * float(Bus.get_value("els.main_cds_factor", 1.0))
		cds += maxf(float(els["drogue_cds_m2"]) * (1.0 - frac), mains)
	elif bool(Bus.get_value("els.drogue", false)):
		cds += float(els["drogue_cds_m2"])
	else:
		lift = float(ad["lift_to_drag"]) * cds
	var force := -vhat * q * cds
	if lift > 0.0:
		force += _lift_dir(vhat) * q * lift
	return force


## Lift direction for the current bank angle: bank 0 is lift up.
func _lift_dir(vhat: Vector3) -> Vector3:
	return lift_direction(traj.pos(), vhat, bank)


## The lift's direction at [param r] flying along [param vhat] (the air's
## velocity, a unit vector) banked [param p_bank] (rad): 0 is lift up,
## positive to the right.
static func lift_direction(r: Vector3, vhat: Vector3, p_bank: float) -> Vector3:
	var u := r.normalized()
	var up := u - vhat * u.dot(vhat)
	if up.length() < 1e-6:
		# Vertical descent: any horizontal direction will do.
		up = vhat.cross(Vector3.RIGHT if absf(vhat.x) < 0.9 else Vector3.UP)
	up = up.normalized()
	var side := vhat.cross(up)
	return (up * cos(p_bank) + side * sin(p_bank)).normalized()


## The CM's attitude trimmed in the air (body to ECI): the heat shield (−X)
## into the air's velocity [param vhat] at [param r], the lift banked
## [param p_bank] (rad), along body −Z.
static func trim_basis(r: Vector3, vhat: Vector3, p_bank: float) -> Basis:
	var x := -vhat
	var zb := -lift_direction(r, vhat, p_bank)
	var y := zb.cross(x).normalized()
	return Basis(x, y, x.cross(y))


## During entry the CM flies trimmed, heat shield (−X) forward; the only
## attitude freedom is bank about the velocity vector, driven by the CMC
## (guid.bank_cmd_deg while guid.bank_auto) or the RHC roll axis. The
## CMC's entry DAP rolls at up to max_bank_rate_dps, speeding up at
## bank_accel_dps2 and braking as one jet does, at half that; the shortest
## way round, or through lift up (never lift down) while
## guid.bank_over_top.
func _entry_attitude(dt: float) -> void:
	var ad := SpacecraftData.section("cm_aero")
	var rate := deg_to_rad(float(ad["max_bank_rate_dps"]))
	var cm_rcs := float(Bus.get_value("rcs.cm_prop_kg", 1.0)) > 0.0
	if not cm_rcs:
		bank_rate = 0.0
	elif bool(Bus.get_value("guid.bank_auto", false)):
		var acc := deg_to_rad(float(ad["bank_accel_dps2"]))
		var cmd := wrapf(deg_to_rad(float(Bus.get_value("guid.bank_cmd_deg", 0.0))), -PI, PI)
		var err := wrapf(cmd - bank, -PI, PI)
		if bool(Bus.get_value("guid.bank_over_top", false)):
			err = cmd - bank
		# The rate from which it still stops on the command, and within a
		# degree of it proportionally less.
		var want := signf(err) * minf(minf(rate, sqrt(acc * absf(err))), absf(err) / BANK_SETTLE_S)
		bank_rate = move_toward(bank_rate, want, acc * dt)
	else:
		var rhc: Vector3 = Bus.get_value("ctl.rhc", Vector3.ZERO)
		bank_rate = rhc.x * rate
	bank = wrapf(bank + bank_rate * dt, -PI, PI)
	var vhat := Atmosphere.air_velocity(traj.pos(), traj.vel()).normalized()
	attitude.align_to(trim_basis(traj.pos(), vhat, bank))
	attitude.omega = Vector3.ZERO


## The Instrument Unit holds the stack prograde in the local horizontal
## (orbital-rate pitch). In parking orbit it holds it heads down, rolled
## half a turn, the CM's +Z, the optics' side toward the crew's feet, up
## from the Earth [published: Apollo 12's crew aligned the platform with
## P51 and P52 in the parking orbit on the S-IVB's attitude, MSC-01855,
## section 9.3]; from its turn for TLI (sivb.steering) through the burn
## and after it, heads up, as the CSM flies its burns [simplified: each
## maneuver made at once].
func _align_iu() -> void:
	var r := traj.pos()
	var v := traj.vel()
	if v.length() > 1e-6:
		var b := Trajectory.lvlh_basis(r, v)
		if not bool(Bus.get_value("sivb.steering", false)):
			b = Basis(b.x, -b.y, -b.z)
		attitude.align_to(b)
	attitude.omega = Vector3.ZERO


func _align_prograde() -> void:
	var r := traj.pos()
	var v := traj.vel()
	if v.length() < 1e-6:
		return
	var b := Trajectory.lvlh_basis(r, v)
	attitude.align_to(b)


func publish_state() -> void:
	Vehicle.publish_motion("", traj, attitude, mass, config)
	Bus.set_value("dyn.g_load", g_load)
	Bus.set_value("dyn.max_g", max_g)
	Bus.set_value("dyn.bank_deg", rad_to_deg(bank))
	Bus.set_value("dyn.landed", landed)
	Bus.set_value("dyn.landed_speed_mps", landed_speed)
	Bus.set_value("dyn.in_atmosphere", in_atmosphere())
	Bus.set_value("dyn.air_speed_mps", air_speed() if traj.primary == "earth" else traj.speed())
	Bus.set_value("dyn.q_pa", dynamic_pressure())
	var e := traj.earth_state()
	var m := traj.moon_state_rel()
	Bus.set_value("dyn.earth_dist_m", Vector3(e[0], e[1], e[2]).length())
	Bus.set_value("dyn.moon_dist_m", Vector3(m[0], m[1], m[2]).length())
	_publish_docking()


func snapshot() -> Dictionary:
	return {
		"primary": traj.primary, "t": traj.t, "s": Array(traj.s), "field": traj.field_snapshot(),
		"q": [attitude.q.x, attitude.q.y, attitude.q.z, attitude.q.w],
		"omega": [attitude.omega.x, attitude.omega.y, attitude.omega.z],
		"config": config, "landed": landed, "landed_speed": landed_speed,
		"bank": bank, "bank_rate": bank_rate, "max_g": max_g, "sensed_dv": Array(sensed_dv),
		"lm_config": lm_config, "contact_get": _contact_get, "descent_stage": descent_stage,
		"probe_contact": bool(Bus.get_value("lm.contact_light", false)),
		"vent_force": [vent_force.x, vent_force.y, vent_force.z],
		"jet_imbalance": [jet_imbalance.x, jet_imbalance.y, jet_imbalance.z],
	}


## Restore the CSM from [param d], and the free LM from [param lm_d] (empty
## while the LM is docked or gone).
func restore(d: Dictionary, lm_d: Dictionary = {}) -> void:
	traj.set_state_d(str(d["primary"]), float(d["t"]), PackedFloat64Array(d["s"]))
	traj.restore_field(d.get("field", {}))
	var q: Array = d["q"]
	attitude.q = Quaternion(q[0], q[1], q[2], q[3])
	var w: Array = d["omega"]
	attitude.omega = Vector3(w[0], w[1], w[2])
	config = str(d["config"])
	landed = bool(d["landed"])
	landed_speed = float(d.get("landed_speed", 0.0))
	bank = float(d.get("bank", 0.0))
	bank_rate = float(d.get("bank_rate", 0.0))
	max_g = float(d.get("max_g", 0.0))
	sensed_dv = PackedFloat64Array(d.get("sensed_dv", [0, 0, 0]))
	lm_config = str(d.get("lm_config", "lm"))
	descent_stage = d.get("descent_stage", {})
	_contact_get = float(d.get("contact_get", -1.0e9))
	var vf: Array = d.get("vent_force", [0.0, 0.0, 0.0])
	vent_force = Vector3(vf[0], vf[1], vf[2])
	var ji: Array = d.get("jet_imbalance", [0.0, 0.0, 0.0])
	jet_imbalance = Vector3(ji[0], ji[1], ji[2])
	update_mass()
	lm = Vehicle.from_snapshot(lm_d) if not lm_d.is_empty() else null
	if lm != null:
		_arm_contact()
	publish_state()
	# Probe contact can precede footpad touchdown. Preserve that brief
	# interval on pause and discard contact when changing flights.
	Bus.set_value("lm.contact_light", lm != null and lm.config == "lm" and
		(lm.landed or bool(d.get("probe_contact", false))))
	if lm != null and not lm.touchdown.is_empty():
		Bus.set_value("lm.touchdown", lm.touchdown)
