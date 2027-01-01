## Simplified CM environmental controls. Single fan and pump stand in for
## circulation through the CO2 scrubber and cooling loop (AOH Vol 1 §2.7).
## Time constants, loads and bus assignments are estimated. No suit loop,
## LiOH depletion or crew physiology.
## Pressure rise without circulation: ~0.1 kg CO2/h in 6 m³ at 295 K
## gives ~0.002 mmHg/s by the ideal gas law. Temperatures in °F and
## partial pressure in mmHg match the cockpit scales.
extends Node

const EPS := preload("res://src/systems/eps.gd")

## Apollo Command Module News Reference p. 41: about 75°F.
const NOMINAL_F := 75.0
## Operating points below are estimated.
const NOMINAL_CO2 := 2.5
const WARM_F := 100.0
const THERMAL_TAU_S := 1200.0
const SCRUB_TAU_S := 300.0
const CO2_RISE_PER_S := 0.002

var cabin_temp_f := NOMINAL_F
var co2_mmhg := NOMINAL_CO2


func _ready() -> void:
	SimClock.add_ticker(tick, SimClock.Stage.SYSTEMS)
	Bus.subscribe("mission.cabin_vented", _vent)
	tick(0.0)


func _exit_tree() -> void:
	SimClock.remove_ticker(tick)
	Bus.unsubscribe("mission.cabin_vented", _vent)


func _vent(vented: bool) -> void:
	# Spacewalkers use their suits. Newly supplied gas starts free of CO2.
	if vented:
		co2_mmhg = 0.0
		Bus.set_value("ecs.co2_mmhg", co2_mmhg)


func tick(dt: float) -> void:
	var bus_a := float(Bus.get_value("eps.bus_a_v", 0.0)) > EPS.BROWNOUT_V
	var bus_b := float(Bus.get_value("eps.bus_b_v", 0.0)) > EPS.BROWNOUT_V
	var normal := int(Bus.get_value("ctl.eps.cm_power", 2)) >= 2
	var fan := normal and bus_a and EPS.fan_enabled()
	var pump := normal and bus_b and EPS.glycol_enabled()
	Bus.set_value("ecs.suit_flow", EPS.suit_compressors() if normal and (bus_a or bus_b) else 0)
	Bus.set_value("ecs.fan_fail", (bus_a or bus_b) and not fan)
	Bus.set_value("ecs.pump_fail", (bus_a or bus_b) and not pump)
	if dt > 0.0 and not Bus.get_value("mission.cabin_vented", false):
		# Exact first-order steps also work at accelerated coast rates.
		var target := NOMINAL_F if pump else WARM_F
		if cabin_temp_f != target:
			cabin_temp_f = target + (cabin_temp_f - target) * exp(-dt / THERMAL_TAU_S)
		if not fan:
			co2_mmhg = minf(15.0, co2_mmhg + CO2_RISE_PER_S * dt)
		elif co2_mmhg != NOMINAL_CO2:
			co2_mmhg = NOMINAL_CO2 + (co2_mmhg - NOMINAL_CO2) * exp(-dt / SCRUB_TAU_S)
	Bus.set_value("ecs.cabin_temp_f", cabin_temp_f)
	Bus.set_value("ecs.co2_mmhg", co2_mmhg)


func snapshot() -> Dictionary:
	return {"cabin_temp_f": cabin_temp_f, "co2_mmhg": co2_mmhg}


func restore(d: Dictionary) -> void:
	cabin_temp_f = float(d.get("cabin_temp_f", NOMINAL_F))
	co2_mmhg = float(d.get("co2_mmhg", NOMINAL_CO2))
	tick(0.0)
