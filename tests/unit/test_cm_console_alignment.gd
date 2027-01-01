## Compare installed surfaces, in cabin axes, with the Smithsonian fit
## documented in docs/CM107_CALIBRATION.md. +X is forward and +Z is down.
extends GutTest


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_installed_rims_follow_the_scan_slope_and_leave_wings_independent() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	for key in ["MDC1", "MDC2", "MDC3"]:
		var panel := cabin.panel_node(key)
		# MDC3 has a sloping outboard rim. Take the highest and lowest
		# points on the front surface of the actual extruded plate.
		var plate: MeshInstance3D = panel.get_node("Plate")
		var box := plate.get_aabb()
		var top := panel.transform * Vector3(0, box.end.y, box.end.z)
		var bottom := panel.transform * Vector3(0, box.position.y, box.end.z)
		var rise := bottom.z - top.z
		assert_gt(rise, 0.47, key)
		assert_almost_eq((top.x - bottom.x) / rise, 0.30034, 0.0002, key)
		assert_almost_eq(panel.basis.x, Vector3.UP, Vector3.ONE * 0.00001, key)
	for key in ["MDC4", "MDC5", "MDC6", "MDC7", "MDC8", "MDC9", "MDC13"]:
		assert_almost_eq(cabin.panel_node(key).basis.y, Vector3.FORWARD, Vector3.ONE * 0.00001, key)
	assert_eq(cabin.panel_node("LEB122").basis, CmCabin.LEB_BASIS)


func test_structure_and_lower_racks_follow_the_panel_but_lockers_stay_upright() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	var structure: Node3D = cabin.get_node("ConsoleStructure")
	var front := cabin.panel_node("MDC1").basis
	for id in ["MDC15", "MDC16", "MDC10", "MDC12"]:
		var delta := front.inverse() * cabin.panel_node(id).basis
		assert_almost_eq(rad_to_deg(delta.get_euler().x), -31.0 if id in ["MDC10", "MDC12"] else 0.0, 0.001, id)
	for side in [-1, 1]:
		var panel := cabin.panel_node("MDC1" if side < 0 else "MDC3")
		var sill: Node3D = structure.get_node("Sill%d" % side)
		var relative := panel.transform.affine_inverse() * structure.transform * sill.transform
		# The bottom edge is 250 mm below the centre of each face.
		assert_almost_eq(relative.origin.y, -0.268, 0.00001)
		assert_almost_eq(relative.basis.y, Vector3.UP, Vector3.ONE * 0.00001)
		var locker: MeshInstance3D = structure.get_node("Locker%d" % side)
		var pose := structure.transform * locker.transform
		assert_almost_eq(pose.basis.y, Vector3.FORWARD, Vector3.ONE * 0.00001)
		var bounds := pose * locker.get_aabb()
		assert_gt(absf(bounds.get_center().y) - bounds.size.y / 2, 0.29, "lower bay passage")
		var rail: MeshInstance3D = structure.get_node("LowerRail%d" % side)
		assert_true(bounds.intersects(structure.transform * rail.transform * rail.get_aabb()), "supported plenum")
