## CM visual hardware stays inside the layout's footprints. Numerical
## attitude direction and switch logic are covered in test_cabin_instruments
## and test_control_library. Check the actual installed fittings here.
extends GutTest


func before_each() -> void:
	Bus.reset()


func _mounted(type: String, properties := {}) -> Node3D:
	var item: Node3D = load(CockpitLayout.TYPES[type].scene).instantiate()
	item.set_meta("row", {"panel": "MDC1"})
	for prop in properties:
		item.set(prop, properties[prop])
	add_child_autofree(item)
	return item


func test_cm_ball_is_seated_within_the_rim_and_the_rate_tracks_stay_on_the_case() -> void:
	var dial := _mounted("fdai", {"channel": "scs.fdai.attitude"})
	var ball: MeshInstance3D = dial.get_node("Ball")
	var shell: MeshInstance3D = dial.get_node("Bezel")
	var front := ball.position.z + ball.mesh.get_aabb().end.z
	assert_lt(ball.position.z, 0.0)
	assert_lt(front, shell.mesh.get_aabb().end.z, "the fixed centre index clears the ball")
	assert_lt(shell.mesh.get_aabb().size.x, 0.110)
	assert_lt(shell.mesh.get_faces().size() / 3, 3500, "one bounded batch of fixed detail")
	assert_eq(shell.mesh.get_surface_count(), 1)
	for angle in range(0, 360, 30):
		var label: Label3D = dial.get_node("Graduation%d" % angle)
		assert_eq(label.text, str(angle / 10))
		assert_almost_eq(angle_difference(atan2(label.position.x, label.position.y), deg_to_rad(angle)),
			0.0, 0.0001, "fixed scale positions")
	Bus.set_value("dyn.omega", Vector3(1, -2, 3) * deg_to_rad(1.0))
	Bus.set_value("scs.fdai.attitude", Quaternion(Vector3.RIGHT, 0.4))
	assert_false(ball.basis.is_equal_approx(Basis.IDENTITY))
	assert_eq(shell.basis, Basis.IDENTITY)
	assert_almost_eq(dial.get_node("RollRate").position.x, 0.010, 1e-5)
	assert_almost_eq(dial.get_node("PitchRate").position.y, -0.020, 1e-5)
	assert_almost_eq(dial.get_node("YawRate").position.x, 0.020, 1e-5, "stops at full scale")


func test_lifted_cover_clears_the_lever_without_an_extra_hit_target() -> void:
	var arm := _mounted("toggle", {"channel": "ctl.sps.arm_a", "guarded": true})
	var cover: MeshInstance3D = arm.get_node("Guard/Mesh")
	var lever: MeshInstance3D = arm.get_node("Lever/Mesh")
	var touch: CollisionShape3D = arm.get_node("Touch/CollisionShape3D")
	assert_eq(arm.find_children("*", "CollisionShape3D", true, false).size(), 1)
	assert_eq(touch.shape.size, Vector3(0.03, 0.06, 0.05))
	assert_lt(lever.mesh.get_faces().size() / 3, 250)
	assert_true(cover.visible)
	arm.actuate(1)
	assert_eq(arm.get("position_index"), 0)
	var opened := arm.global_transform.affine_inverse() * cover.global_transform
	var near := INF
	for p in cover.mesh.get_faces():
		near = minf(near, (opened * p).z)
	assert_gt(near, -0.00001, "cover swings out of the panel")
	arm.actuate(1)
	assert_eq(arm.get("position_index"), 1)
	var tip := arm.to_local(lever.to_global(Vector3.BACK * 0.030))
	assert_gt(tip.y, 0.01, "lever tip is up")
	assert_gt(tip.z, 0.030, "lever extends towards crew")


func test_original_touch_volume_contains_both_tips_and_is_unchanged_on_the_lm() -> void:
	var toggle := _mounted("toggle")
	var shape: BoxShape3D = toggle.get_node("Touch/CollisionShape3D").shape
	var touch: Area3D = toggle.get_node("Touch")
	assert_eq(shape.size, Vector3(0.03, 0.06, 0.05))
	var box := AABB(-shape.size * 0.5, shape.size)
	var lever: MeshInstance3D = toggle.get_node("Lever/Mesh")
	for i in 2:
		toggle.set_position_index(i)
		assert_true(box.has_point(touch.to_local(lever.to_global(Vector3.BACK * 0.030))))
	var lm := preload("res://scenes/controls/toggle_switch.tscn").instantiate()
	lm.set_meta("row", {"panel": "P1"})
	add_child_autofree(lm)
	assert_eq(lm.get_node("Touch/CollisionShape3D").shape.size, Vector3(0.03, 0.06, 0.05))


func test_voltmeters_add_one_volt_ticks_and_calibrated_numerals() -> void:
	var gauge := _mounted("gauge", {"channel": "eps.bus_a_v", "max_value": 40.0})
	assert_eq(gauge.get_node("ScaleMarks").multimesh.instance_count, 41)
	assert_eq(gauge.get_node("FaceCaption").text, "DC VOLTS")
	for numeral in gauge.get_node("Numerals").get_children():
		Bus.set_value("eps.bus_a_v", float(numeral.text))
		var needle: Node3D = gauge.get_node("Needle")
		assert_almost_eq(-needle.rotation.z, atan2(numeral.position.x, numeral.position.y), 0.00001)


func test_dsky_frame_preserves_key_travel_legend_and_touch_volume() -> void:
	var d := _mounted("dsky") as CabinDsky
	var frame: MeshInstance3D = d.get_node("DisplayFrame")
	assert_lt(frame.mesh.get_faces().size() / 3, 1800)
	assert_eq(d.keys.size(), 19)
	assert_eq(d.lamps.size(), 10, "the remaining four panes are blank")
	for key in d.keys.values():
		var cap: Node3D = key.get_node("Cap")
		var touch: CollisionShape3D = key.get_node("Touch").get_child(0)
		var legend: Label3D = cap.get_node("Legend")
		assert_eq(touch.shape.size, Vector3(0.024, 0.021, 0.012))
		assert_gt(legend.position.z, cap.get_node("Mesh").mesh.get_aabb().end.z)
		var rest := cap.position.z
		key.press()
		assert_almost_eq(cap.position.z, rest - 0.003, 0.000001)
		key.release()
		assert_eq(cap.position.z, rest)


func test_lm_does_not_inherit_cm_tracks_or_command_lamp_bank() -> void:
	var dial := _mounted("fdai", {"vehicle": "lm", "channel": "lm.guid.indicator.attitude"})
	assert_false(dial.has_node("PitchRate"))
	var d := _mounted("dsky", {"lamp_set": "lgc", "channel": "lm.dsky"}) as CabinDsky
	assert_false(d.has_node("DisplayFrame"))
	assert_true(d.lamps.has("alt") and d.lamps.has("vel"))


func test_gimbal_position_proxies_show_servo_angles_and_stop_at_the_mechanical_limits() -> void:
	for channel in ["sps.gpi_p_deg", "sps.gpi_y_deg"]:
		var gpi := _mounted("numeric", {"channel": channel, "format": "%+5.2f", "power_channel": "test.volts"})
		var track: MeshInstance3D = gpi.get_node("GpiScale")
		var pointer: MeshInstance3D = gpi.get_node("GpiPointer")
		assert_eq(gpi.find_children("*", "CollisionObject3D", true, false).size(), 0)
		assert_gt(track.mesh.get_aabb().position.y, 0.008, "above the number window")
		assert_lt(track.mesh.get_aabb().end.y, 0.016, "below the shared heading")
		Bus.set_value("test.volts", 28.0)
		for sample in [[-7.5, -0.018], [-4.5, -0.018], [0.0, 0.0], [2.25, 0.009], [4.5, 0.018], [7.5, 0.018]]:
			Bus.set_value(channel, sample[0])
			assert_true(pointer.visible)
			assert_almost_eq(pointer.position.x, sample[1], 0.000001, channel)
			assert_eq(gpi.get_node("Label").text, "%+5.2f" % sample[0], "only the pointer clamps")
		Bus.set_value("test.volts", 0.0)
		assert_false(pointer.visible)
		assert_eq(gpi.get_node("Label").text, "-----")
	assert_false(_mounted("numeric", {"channel": "ems.display"}).has_node("GpiScale"))
