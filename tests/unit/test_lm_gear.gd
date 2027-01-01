## The presentation follows the recorded touchdown without moving the LM.
extends GutTest

const Gear := preload("res://src/presentation/lm_gear.gd")
const HIT := {"get_s": 123.0, "vertical_mps": 1.0}
var descent: Gear


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	Bus.set_value("dock.state", "free")
	Bus.set_value("lm.dyn.config", "lm")
	descent = Gear.new()
	add_child_autofree(descent)


func test_only_the_free_full_lm_has_deployed_gear() -> void:
	var legs := descent.get_node("Gear")
	for state in ["tde", "docked", "free"]:
		Bus.set_value("dock.state", state)
		assert_eq(descent.update_pose(0), 0.0)
		assert_eq(legs.visible, state == "free")
	assert_eq(legs.get_child_count(), 4)
	for leg in legs.get_children():
		assert_eq(leg.has_node("Barrel/Ladder"), leg.name == "Leg0")
		assert_eq(leg.has_node("Probe"), leg.name != "Leg0")
		assert_same(leg.get_node("Pad").mesh, legs.get_node("Leg0/Pad").mesh)
	Bus.set_value("lm.dyn.config", "lm_ascent")
	Bus.set_value("lm.dyn.landed", true)
	Bus.set_value("lm.touchdown", HIT)
	assert_eq(descent.update_pose(125.0), 0.0)
	assert_false(legs.visible)


func test_crush_progress_depends_only_on_touchdown_speed_and_elapsed_get() -> void:
	assert_eq(Gear.stroke(123.1, {}), 0.0)
	assert_eq(Gear.stroke(122.9, HIT), 0.0)
	assert_eq(Gear.stroke(123.0, HIT), 0.0)
	assert_eq(Gear.stroke(124.0, {"get_s": 123.0, "vertical_mps": -1.0}), 0.0)
	var final := Gear.stroke(125.0, HIT)
	assert_gt(final, Gear.stroke(123.1, HIT))
	assert_gt(Gear.stroke(123.1, HIT), 0.0)
	assert_eq(Gear.stroke(700.0, HIT), final, "permanent crush")
	assert_lt(Gear.stroke(125.0, {"get_s": 123.0, "vertical_mps": 0.5}), final)
	assert_eq(Gear.stroke(125.0, {"get_s": 123.0, "vertical_mps": 8.0}), Gear.STROKE_M)


func test_pads_stay_on_the_tangent_plane_and_braces_follow_during_crush() -> void:
	var r := [Bodies.R_MOON + 3.6, 0.0, 0.0]
	var q := Quaternion(Vector3(0, 1, 1).normalized(), 0.045)
	var up := q.inverse() * Vector3.RIGHT
	Bus.set_value("lm.dyn.r_m", r)
	Bus.set_value("lm.dyn.att_q", q)
	Bus.set_value("lm.dyn.landed", true)
	Bus.set_value("lm.touchdown", HIT)
	# Seek backwards into the stroke to model restoring a saved touchdown.
	for t in [123.0, 123.5, 123.1]:
		var drop := descent.update_pose(t)
		assert_eq(drop, Gear.stroke(t, HIT))
		for leg: Node3D in descent.get_node("Gear").get_children():
			var sole: Transform3D = leg.transform * leg.get_node("Pad").transform
			assert_almost_eq(sole.origin.dot(up), drop - Dynamics.lm_cm_height("lm"), 0.00001)
			assert_almost_eq(sole.basis.z, up, Vector3.ONE * 0.00001)
			var barrel: Transform3D = leg.get_node("Barrel").transform
			var piston: Vector3 = leg.get_node("Piston").position
			assert_almost_eq(barrel.basis.z, (piston - barrel.origin).normalized(), Vector3.ONE * 0.00001)
			var braces: Transform3D = leg.get_node("Braces").transform
			assert_almost_eq(braces * Vector3.BACK, barrel * (Vector3.BACK * 2.44), Vector3.ONE * 0.00001)
	assert_eq(Bus.get_value("lm.dyn.r_m"), r)
	assert_eq(Bus.get_value("lm.dyn.att_q"), q)


func test_probes_fold_before_pad_contact_without_crushing_the_struts() -> void:
	var leg := descent.get_node("Gear/Leg1")
	var length := float(SpacecraftData.section("lm_gear")["probe_m"])
	var tip := Vector3.FORWARD * (length + Gear.PROBE_PIVOT_M)
	descent.update_pose(0)
	var pad_x: float = leg.get_node("Pad").position.x
	var deployed: Vector3 = leg.get_node("Probe").transform * tip
	assert_almost_eq(deployed.x, pad_x - length, 0.00001)
	Bus.set_value("time.get_s", 0.0)
	var r := [Bodies.R_MOON, 0.0, 0.0]
	Bus.set_value("lm.dyn.r_m", r)
	var ground := Bodies.R_MOON - LunarGround.height_over_ground(LunarGround.lm_moon_fixed())
	Bus.set_value("lm.dyn.r_m", [ground - pad_x + 0.8, 0.0, 0.0])
	Bus.set_value("lm.contact_light", true)
	assert_eq(descent.update_pose(0), 0.0)
	assert_eq(leg.get_node("Pad").position.x, pad_x)
	var touching: Vector3 = leg.get_node("Probe").transform * tip
	assert_almost_eq(touching.x, pad_x - 0.8, 0.01)
	assert_gt(touching.z, deployed.z)
	Bus.set_value("lm.dyn.landed", true)
	descent.update_pose(0)
	var folded: Vector3 = leg.get_node("Probe").transform * tip
	assert_almost_eq(folded.x, pad_x, 0.00001)
	assert_gt(folded.z, touching.z)
