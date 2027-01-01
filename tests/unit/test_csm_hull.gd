## Columbia's probe and optical target are geometry in the same model
## frame as the docking port. Verify their placement from Eagle.
extends GutTest

const Hull := preload("res://src/presentation/csm_hull.gd")
const View := preload("res://src/presentation/space_view.gd")

var cm: Node3D
var sm: Node3D


func before_each() -> void:
	cm = Node3D.new()
	sm = Node3D.new()
	add_child_autofree(cm)
	add_child_autofree(sm)
	Hull.build(cm, sm)


func test_modules_share_meshes_without_sharing_state() -> void:
	var other_cm := Node3D.new()
	var other_sm := Node3D.new()
	add_child_autofree(other_cm)
	add_child_autofree(other_sm)
	Hull.build(other_cm, other_sm)
	Hull.configure(cm, sm, "csm", "free")
	Hull.configure(other_cm, other_sm, "cm", "none")
	for item in cm.get_children() + sm.get_children():
		var other: Node3D = other_cm if item.get_parent() == cm else other_sm
		assert_same(item.mesh, other.get_node(NodePath(item.name)).mesh)
		assert_eq(item.mesh.get_surface_count(), 1)
	assert_true(cm.get_node("Probe").visible)
	assert_false(other_cm.get_node("Probe").visible)
	assert_true(sm.get_node("Antenna").visible)
	assert_false(other_sm.get_node("Antenna").visible)


func test_appendages_follow_the_flight_configuration() -> void:
	for sample in [
			["saturn_v", "none", false, false, false, false],
			["stack", "none", false, false, false, false],
			["csm", "tde", true, false, false, true],
			["csm_lm", "docked", false, true, true, true],
			["csm", "free", true, false, true, true],
			["cm_lm", "docked", false, true, true, false],
			["cm", "none", false, false, false, false]]:
		Hull.configure(cm, sm, sample[0], sample[1])
		assert_eq(cm.get_node("Probe").visible, sample[2])
		assert_eq(cm.get_node("Collar").visible, sample[3])
		assert_eq(cm.get_node("DockingTarget").visible, sample[4])
		assert_eq(sm.get_node("Antenna").visible, sample[5])


func test_probe_and_mated_collar_meet_the_same_port() -> void:
	for name in ["Probe", "Collar"]:
		var shape: Mesh = cm.get_node(name).mesh
		var bounds := shape.get_aabb()
		assert_almost_eq(bounds.end.x, View.CSM_PORT_X, 0.0001)
		var vertices: PackedVector3Array = shape.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_true(vertices.has(Hull.NOSE_TIP), "mesh meets docking axis")
	assert_eq(Hull.NOSE_TIP, Vector3(View.CSM_PORT_X, 0, 0))


func test_target_centres_on_the_lm_overhead_sight_at_nominal_roll() -> void:
	var opening := LmCabin._on_wall(-15.0, 1.20)
	var eye := Vector3(LmCabin.EYE_CDR.x, opening.y, opening.z)
	var frame := Basis(Docking.LM_IN_CSM).inverse()
	for range_m: float in [0.0, 3.0, 20.0]:
		var position := frame * (Hull.TARGET - Hull.NOSE_TIP) + Vector3.RIGHT * range_m
		assert_gt(position.x, 0.0)
		assert_almost_eq(position.y, eye.y, 0.001)
		assert_almost_eq(position.z, eye.z, 0.001)
		var raised := position - 0.21 * Vector3.RIGHT
		assert_gt(eye.direction_to(raised).dot(eye.direction_to(position)), 0.999999)
	var bounds: AABB = cm.get_node("DockingTarget").mesh.get_aabb()
	assert_gt(bounds.end.x - Hull.TARGET.x, 0.20, "raised parallax marker")


func test_latches_close_in_sequence_after_the_rings_meet() -> void:
	var hooks := cm.get_node("Capsule/RingLatches") as MultiMeshInstance3D
	assert_eq(hooks.multimesh.instance_count, 12)
	for closed in [0, 6, 12, 0]:
		var stroke := lerpf(Hull.SEATED, 1.0, closed / 12.0)
		Hull.configure(cm, sm, "csm_lm", "docked", stroke)
		assert_true(hooks.visible)
		assert_almost_eq(float(hooks.get_meta("advance")), float(closed), 0.0001)
		# The headless dummy renderer does not retain instance transforms.
		if DisplayServer.get_name() != "headless":
			for i in 12:
				var pose := hooks.multimesh.get_instance_transform(i)
				assert_eq(pose.basis.x.is_equal_approx(Vector3.RIGHT), i < closed)
	Hull.configure(cm, sm, "csm", "free")
	assert_false(hooks.visible)


func _return_view() -> View:
	Bus.reset()
	SimClock.reset()
	var view := View.new()
	add_child_autofree(view)
	view.set_process(false)
	view.view_mode = 1
	view.chase_yaw = -2.02
	view.chase_pitch = -0.32
	Bus.set_value("dyn.att_q", Quaternion.IDENTITY)
	Bus.set_value("dyn.config", "csm_lm")
	Bus.set_value("lm.dyn.config", "lm_ascent")
	Bus.set_value("dock.state", "docked")
	Bus.set_value("dock.transfer.active", true)
	return view


func test_probe_and_ascent_stage_move_together_then_yield_to_the_cabins() -> void:
	var view := _return_view()
	var mated := view._parts["lm"] as Node3D
	var capsule := view._parts["cm"] as Node3D
	var probe := capsule.get_node("Probe") as Node3D
	var collar := capsule.get_node("Collar") as Node3D
	view.inspect_collar = true
	for stroke in [0.0, 0.46, 0.93, 1.0, 0.0]:
		Bus.set_value("dock.transfer.stroke", stroke)
		view._process(0.0)
		var joint := mated.transform * Hull.NOSE_TIP
		assert_almost_eq(joint.x, 3.5 - 0.5 * minf(1.0, stroke / 0.93), 0.0001)
		assert_almost_eq(joint, probe.transform * Hull.NOSE_TIP, Vector3.ONE * 0.0001)
		assert_eq(probe.visible, stroke < 0.93)
		assert_almost_eq((collar.transform * Hull.NOSE_TIP).x, 3.0, 0.0001)
		assert_false(mated.get_node("Descent").visible)
		_in_frame(view.camera, view.csm.transform * joint)
		assert_true(view.inspect_collar)
	var fill := view.csm.get_node("JointFill") as OmniLight3D
	var sd := Bodies.sun_direction(0.0)
	Bus.set_value("dyn.att_q", Quaternion(Vector3.UP, sd))
	view._process(0.0)
	var sunlit := fill.light_energy
	Bus.set_value("dyn.att_q", Quaternion(Vector3.DOWN, sd))
	view._process(0.0)
	assert_gt(fill.light_energy, sunlit)
	view.view_mode = 2
	view._process(0.0)
	assert_false(view.inspect_collar)
	assert_false(fill.visible)
	assert_false(mated.visible or capsule.visible or view.lm_free.visible)
	# The outbound stack has a fixed collar and both LM stages.
	Bus.set_value("dock.transfer.active", false)
	Bus.set_value("lm.dyn.config", "lm")
	view.view_mode = 1
	view._process(0.0)
	assert_true(mated.visible and mated.get_node("Descent").visible)
	assert_eq(mated.position, Vector3.ZERO)
	assert_eq(collar.transform, Transform3D.IDENTITY)


# The headless viewport can be square. Check the desktop 16:9 framing.
func _in_frame(camera: Camera3D, point: Vector3) -> void:
	var eye := camera.to_local(point)
	var height := -eye.z * tan(deg_to_rad(camera.fov * 0.5))
	assert_lt(absf(eye.y), height)
	assert_lt(absf(eye.x), height * 16.0 / 9.0)


func test_discarded_ring_and_ascent_stage_coast_from_the_retracted_pose() -> void:
	var view := _return_view()
	var release := Quaternion(Vector3.FORWARD, 0.5)
	Bus.set_value("dyn.att_q", release)
	Bus.set_value("dock.transfer.jett_q", release)
	Bus.set_value("dock.transfer.stroke", 1.0)
	view.inspect_collar = true
	view._process(0.0)
	var mated := view._parts["lm"] as Node3D
	var pose := mated.global_transform
	var collar := view._parts["cm"].get_node("Collar") as Node3D
	var locked := collar.global_transform
	Bus.set_value("dyn.config", "csm")
	Bus.set_value("dock.state", "none")
	Bus.set_value("lm.dyn.config", "lm")
	Bus.set_value("dock.transfer.active", false)
	Bus.set_value("dock.transfer.jett_s", 0.0)
	view._process(0.0)
	var lm := view.lm_free
	assert_true(lm.visible and lm.transform.is_equal_approx(pose))
	assert_false(view.inspect_collar or mated.visible or collar.visible)
	assert_false(lm.get_node("Descent").visible or lm.get_node("SIVB").visible)
	var departing := lm.get_node("DiscardedRing/Collar") as Node3D
	assert_true(departing.global_transform.is_equal_approx(locked))
	assert_true(lm.get_node("DiscardedRing/RingLatches").is_visible_in_tree())
	for age in [8.0, 65.0, 8.0]:
		Bus.set_value("dock.transfer.jett_s", age)
		view._process(0.0)
		var joint := lm.transform * Hull.NOSE_TIP
		assert_almost_eq(joint, pose.basis.x * (3.0 + 0.52 * age), Vector3.ONE * 0.0001)
		_in_frame(view.camera, pose.basis.x * -10.31)
		_in_frame(view.camera, lm.transform * Vector3(7, 0, 0))
	# A CSM slew cannot rotate the free stage in inertial space.
	Bus.set_value("dyn.att_q", Quaternion(Vector3.UP, PI * 0.5))
	view._process(0.0)
	assert_true(lm.basis.is_equal_approx(view.eci_to_cabin * Basis(release)))
	Bus.set_value("dock.transfer.jett_s", 120.0)
	view._process(0.0)
	assert_false(lm.visible)
	assert_false(view.csm.get_node("JointFill").visible)
	assert_false(lm.get_node("DiscardedRing").visible)
