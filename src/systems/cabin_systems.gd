## CM display supplies, orbital-rate display and tunnel instrument.
## Block II AOH Fig 3-1, panels 4, 7, 12 and 13. A readout never drives
## a guidance solution, the docking impulse or the mission's EVA sequence.
extends Node

signal hard_dock

const EPS := preload("res://src/systems/eps.gd")
const ALT_NMI := [10.0, 50.0, 100.0, 150.0, 200.0, 250.0, 300.0]
const SLEW_RAD_S := PI / 30.0 # estimated single slew rate
const Transfer := preload("res://src/systems/docked_transfer.gd")
const CABIN_PSI := Transfer.CABIN_PSI
const VENT_TAU_S := 16.0 # estimated lumped volume, no cabin gas inventory

var pitch_rad := 0.0
var tunnel_psi := 0.0
var transfer := Transfer.new()


func _ready() -> void:
	SimClock.add_ticker(tick, SimClock.Stage.SYSTEMS)
	tick(0.0)


func _exit_tree() -> void:
	SimClock.remove_ticker(tick)


func tick(dt: float) -> void:
	var a := float(Bus.get_value("eps.bus_a_v", 0.0))
	var b := float(Bus.get_value("eps.bus_b_v", 0.0))
	var gauging := int(Bus.get_value("ctl.sps.gauging", 1))
	Bus.set_value("cabin.gauging_v", maxf(a, b) if EPS.ac_feed(gauging) else 0.0)
	var supply := int(Bus.get_value("ctl.scs.fdai_power", 3))
	var one := a if (supply & 1) and EPS.ac_feed(1) else 0.0
	var two := b if (supply & 2) and EPS.ac_feed(2) else 0.0
	Bus.set_value("cabin.fdai1_v", one)
	Bus.set_value("cabin.fdai2_v", two)
	Bus.set_value("cabin.gpi_v", maxf(one, two))
	_ordeal(dt, maxf(a, b) > 20.0)
	_tunnel(dt)


func _ordeal(dt: float, powered: bool) -> void:
	var body := int(Bus.get_value("ctl.ordeal.body", 1))
	if body == 1 or not powered:
		# Power off bypasses the resolver. Its setting is retained.
		Bus.set_value("ordeal.pitch_rad", 0.0)
		return
	var index := clampi(int(Bus.get_value("ctl.ordeal.alt", 2)), 0, ALT_NMI.size() - 1)
	var radius := (Bodies.R_EARTH if body == 2 else Bodies.R_MOON) + Units.nmi_to_m(ALT_NMI[index])
	var mu := Bodies.MU_EARTH if body == 2 else Bodies.MU_MOON
	# A circular local frame pitches down relative to inertial. Add the
	# opposite rotation so a vehicle following it reads level.
	var rate := sqrt(mu / (radius * radius * radius)) if Bus.get_value("ctl.ordeal.run", true) else 0.0
	rate += SLEW_RAD_S * float(Bus.get_value("ctl.ordeal.slew", 0))
	pitch_rad = wrapf(pitch_rad + rate * dt, -PI, PI)
	Bus.set_value("ordeal.pitch_rad", pitch_rad)


func transfer_command(action: String) -> bool:
	return transfer.command(action, tunnel_psi)


func _tunnel(dt: float) -> void:
	var retracting := transfer.active and transfer.stroke < 1.0
	dt = transfer.advance(dt)
	if retracting and transfer.stroke == 1.0:
		hard_dock.emit()
	var docked: bool = Bus.get_value("dock.state", "") == "docked"
	var mode := int(Bus.get_value("ctl.dock.vent", 0))
	var cm := 0.0 if Bus.get_value("mission.cabin_vented", false) else CABIN_PSI
	# The LM and CM are reservoirs. Only the isolated tunnel has a
	# transient here. OFF closes the port and retains that pressure.
	if not docked or (transfer.active and transfer.stroke < 1.0):
		tunnel_psi = 0.0
	elif transfer.active and not transfer.sealed():
		# The hatch handles isolate the overboard vent while either
		# door is unsealed. Panel 12 cannot vent an occupied tunnel.
		if mode == 3:
			mode = 2
			Bus.set_value("ctl.dock.vent", mode)
		tunnel_psi = CABIN_PSI
	elif mode == 1 or mode == 3:
		var target := CABIN_PSI if mode == 1 else 0.0
		tunnel_psi = target + (tunnel_psi - target) * exp(-dt / VENT_TAU_S)
	if transfer.active:
		transfer.publish(tunnel_psi)
	var reading := 0.0
	if docked and mode != 0:
		reading = tunnel_psi - cm if mode == 2 else tunnel_psi
	Bus.set_value("dock.differential_psi", reading)


func snapshot() -> Dictionary:
	return {"pitch_rad": pitch_rad, "tunnel_psi": tunnel_psi, "transfer": transfer.snapshot()}


func restore(d: Dictionary) -> void:
	pitch_rad = float(d.get("pitch_rad", 0.0))
	tunnel_psi = float(d.get("tunnel_psi", 0.0))
	transfer.restore(d.get("transfer", {}))
	transfer.publish(tunnel_psi)
	tick(0.0)
