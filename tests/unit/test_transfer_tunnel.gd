## Flight hardware at the two inner mouths of the docking tunnel.
extends SimTest

const Tunnel := preload("res://src/cabin/transfer_tunnel.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func _in_way(root: Node3D, start: Vector3, end: Vector3) -> Array:
	var blockers := []
	for instance: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not instance.is_visible_in_tree() or not instance.mesh:
			continue
		var a := instance.to_local(start)
		var b := instance.to_local(end)
		if instance.mesh.get_aabb().intersects_segment(a, b) == null:
			continue
		var v := instance.mesh.get_faces()
		for i in range(0, v.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, v[i], v[i + 1], v[i + 2]) != null:
				blockers.append(instance.name)
				break
	return blockers


func test_hatch_faces_meet_a_clear_bore_in_the_mated_body_frames() -> void:
	var cm := CmCabin.new()
	var lm := LmCabin.new()
	add_child_autofree(cm)
	add_child_autofree(lm)
	var free := lm.transform
	Bus.set_value("dock.transfer.stroke", 0.0)
	lm.set_mated(true)
	assert_almost_eq(cm.to_local(lm.global_position), Tunnel.Hull.NOSE_TIP, Vector3.ONE * 1e-5)
	Bus.set_value("dock.transfer.stroke", 1.0)
	lm._process(0.0)
	assert_almost_eq(cm.to_local(lm.global_position), Vector3.RIGHT * CmCabin.TUNNEL_X, Vector3.ONE * 1e-5)
	assert_almost_eq(cm.to_local(lm.transfer.global_position),
		Vector3.RIGHT * (CmCabin.TUNNEL_X - LmCabin.MID_TOP_X), Vector3.ONE * 1e-5)
	assert_almost_eq(cm.transfer.global_basis.z, -lm.transfer.global_basis.z, Vector3.ONE * 1e-5)

	var start := cm.to_global(Vector3(1.63, 0, 0))
	var end := lm.to_global(Vector3(-1.83, 0, 0))
	Bus.set_value("dock.transfer.active", true)
	cm.transfer.refresh()
	lm.transfer.refresh()
	for cabin in [cm, lm]:
		assert_has(_in_way(cabin.transfer, start, end), &"CabinFace")
	Bus.set_value("dock.transfer.cm_hatch", 0.21)
	cm.transfer.refresh()
	assert_almost_eq(cm.transfer._handle.rotation.z, -PI / 2, 1e-5)
	assert_almost_eq(cm.transfer._pivot.rotation.y, 0.0, 1e-5, "release before hinge motion")
	Bus.set_value("dock.transfer.cm_hatch", 1.0)
	cm.transfer.refresh()
	assert_true(_in_way(cm, start, end).is_empty(), "CM tunnel and hatch clear")
	assert_has(_in_way(lm, start, end), &"CabinFace", "LM overhead hatch still sealed")
	Bus.set_value("dock.transfer.lm_hatch", 1.0)
	lm.transfer.refresh()
	assert_true(_in_way(lm, start, end).is_empty(), "no blind plate at the LM port")
	lm.set_mated(false)
	assert_true(lm.transform.is_equal_approx(free))


func test_dogs_engage_in_sequence_and_lamps_follow_power() -> void:
	var t := Tunnel.new(false, CmCabin.FORWARD_X, CmCabin.TUNNEL_R)
	add_child_autofree(t)
	Bus.set_value("dock.transfer.active", true)
	Bus.set_value("dock.transfer.stroke", lerpf(Tunnel.Hull.SEATED, 1.0, 0.5))
	t.refresh()
	assert_eq(t._latches.instance_count, 12)
	assert_false(t._lamp.visible)
	# The dummy renderer does not retain MultiMesh transforms.
	if DisplayServer.get_name() != "headless":
		assert_almost_eq(t._latches.get_instance_transform(0).origin.z, 0.0, 1e-5)
		assert_almost_eq(t._latches.get_instance_transform(11).origin.z, 0.044, 1e-5)
	Bus.set_value("eps.bus_b_v", 28.0)
	Bus.set_value("dock.transfer.stroke", 1.0)
	t.refresh()
	assert_true(t._lamp.visible)
	assert_gt(t._glass.emission_energy_multiplier, 0.0)
	if DisplayServer.get_name() != "headless":
		assert_almost_eq(t._latches.get_instance_transform(11).origin.z, 0.0, 1e-5)
	Bus.set_value("dock.transfer.active", false)
	t.refresh()
	assert_false(t._assembly.visible)
	assert_true(t._blank.visible)


func test_case_clears_the_latches_and_remains_aboard_after_jettison() -> void:
	var t := Tunnel.new(false, CmCabin.FORWARD_X, CmCabin.TUNNEL_R)
	add_child_autofree(t)
	Bus.set_value("dock.transfer.active", true)
	t.refresh()
	assert_null(t._samples, "no surface samples on a rehearsal flight")
	Bus.set_value("dock.transfer.has_samples", true)
	Bus.set_value("dock.transfer.stroke", 0.0)
	t.refresh()
	assert_almost_eq(t._samples.global_position, Vector3(5.77, 0.04, -0.18), Vector3.ONE * 1e-5)
	Bus.set_value("dock.transfer.stroke", 1.0)
	t.refresh()
	assert_almost_eq(t._samples.global_position, Vector3(5.27, 0.04, -0.18), Vector3.ONE * 1e-5)
	Bus.set_value("dock.transfer.samples", 0.5)
	t.refresh()
	assert_gt(t._samples.global_position.x, Tunnel.RING_X)
	var radius := 0.0
	for v in t._samples.mesh.get_faces():
		var point := t._samples.to_global(v)
		radius = maxf(radius, Vector2(point.y, point.z).length())
	assert_lt(radius, 0.30, "clear of the innermost ring catches")
	Bus.set_value("dock.transfer.samples", 1.0)
	Bus.set_value("dock.transfer.active", false)
	t.refresh()
	assert_true(t._samples.visible)
	assert_true(t._samples.transform.is_equal_approx(t._rack.transform))
	assert_lt(t._samples.global_position.x, CmCabin.FORWARD_X)
	Bus.reset()
	t.refresh()
	assert_false(t._samples.visible)
	assert_false(t._rack.visible)
