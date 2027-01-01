## Phase 9. Keep Eagle's cabin detailing passive, its glass clear and its
## instrument axes and inputs independent of Columbia.
extends SimTest


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func _cabin() -> LmCabin:
	var cabin := LmCabin.create()
	add_child_autofree(cabin)
	return cabin


func test_eagle_displays_use_lm_body_rates_and_level_frame() -> void:
	var cabin := _cabin()
	var level := Frames.LM_LEVEL.get_rotation_quaternion()
	Bus.set_value("lm.guid.indicator.attitude", level)
	Bus.set_value("lm.dyn.omega", Vector3(1.5, -3, 1) * deg_to_rad(1.0))
	Bus.set_value("dyn.omega", Vector3.ONE)
	for id in ["P1_FDAI", "P2_FDAI"]:
		var dial: Node3D = cabin.items[id]
		var ball: MeshInstance3D = dial.get_node("Ball")
		assert_true(ball.basis.is_equal_approx(Basis.IDENTITY))
		assert_lt(ball.position.z, 0.0, "recessed behind the square case")
		assert_eq(dial.get_node("Roll90").text, "9")
		assert_almost_eq(dial.get_node("RollTape").position.x, 0.010, 1e-6, "LM +Z roll")
		assert_almost_eq(dial.get_node("PitchTape").position.y, -0.020, 1e-6, "LM Y pitch clamps")
		assert_almost_eq(dial.get_node("YawTape").position.x, -0.015, 1e-6, "LM -X yaw")
	Bus.set_value("lm.guid.indicator.attitude", level * Quaternion(Vector3.UP, deg_to_rad(20.0)))
	var ball: Node3D = cabin.items.P1_FDAI.get_node("Ball")
	assert_gt((ball.basis.inverse() * Vector3.BACK).y, 0.3, "nose up exposes the upper hemisphere")


func test_supplemental_scales_follow_existing_digits_and_only_the_index_clamps() -> void:
	var cabin := _cabin()
	var thrust: Node3D = cabin.items.P1_THRUST
	var radar: Node3D = cabin.items.P3_RR_SIGNAL
	for sample in [[-0.1, -0.05, -0.018], [0.0, -0.05, -0.018], [0.5, 0.0, 0.0],
			[1.0, 0.05, 0.018], [1.1, 0.05, 0.018]]:
		Bus.set_value("lm.dps.throttle_pct", sample[0] * 100)
		Bus.set_value("lm.rr.signal", sample[0])
		assert_almost_eq(thrust.get_node("MeterPointer").position.y, sample[1], 1e-6)
		assert_almost_eq(radar.get_node("MeterPointer").position.x, sample[2], 1e-6)
		assert_eq(thrust.get_node("Label").text, "%3.0f" % (sample[0] * 100))
		assert_eq(radar.get_node("Label").text, "%4.2f" % sample[0])


func test_lgc_and_deda_keep_distinct_lamps_and_free_key_travel() -> void:
	var cabin := _cabin()
	var lgc: CabinDsky = cabin.items.P4_DSKY
	var deda: CabinDeda = cabin.items.P6_DEDA
	assert_true(lgc.has_node("LgcFrame"))
	assert_true(deda.has_node("DedaFrame"))
	assert_eq(lgc.keys.size(), 19)
	assert_eq(deda.keys.size(), 16)
	Bus.set_value("lm.dsky.lamp.alt", true)
	assert_true(lgc.lamps.alt.lit)
	assert_false(deda.opr_err.lit)
	Bus.set_value("lm.deda.opr_err", true)
	assert_true(deda.opr_err.lit)
	for keyboard in [lgc, deda]:
		var crew := LmCabin.EYE_LMP if keyboard == deda else LmCabin.EYE_CDR
		var eye := cabin.to_global(crew)
		var plate: MeshInstance3D = keyboard.get_parent().get_node("Plate")
		for key in keyboard.keys.values():
			var cap: Node3D = key.get_node("Cap")
			var rest := cap.position.z
			var legend: Label3D = cap.get_node("Legend")
			assert_false(_blocked(plate, eye, legend.global_position), "plate clears %s" % key.name)
			assert_false(_blocked(cabin.get_node("ConsoleSupports"), eye, legend.global_position),
				"support clears %s" % key.name)
			assert_eq(key.find_children("*", "Area3D", true, false).size(), 1)
			assert_gt(cap.get_node("Legend").position.z, cap.get_node("Mesh").mesh.get_aabb().end.z)
			key.press()
			assert_almost_eq(cap.position.z, rest - 0.003, 1e-6)
			key.release()
			assert_eq(cap.position.z, rest)


## Visual parts have no physics colliders. Test the triangles themselves.
func _blocked(mesh: MeshInstance3D, eye: Vector3, point: Vector3) -> bool:
	var origin := mesh.to_local(eye)
	var end := mesh.to_local(point)
	if mesh.mesh.get_aabb().intersects_segment(origin, end) == null:
		return false
	var vertices := mesh.mesh.get_faces()
	for i in range(0, vertices.size(), 3):
		if Geometry3D.segment_intersects_triangle(origin, end, vertices[i], vertices[i + 1], vertices[i + 2]) != null:
			return true
	return false


func test_forward_trim_clears_stereo_lpd_and_pilot_sightlines() -> void:
	var cabin := _cabin()
	var cdr: MeshInstance3D = cabin.get_node("CommanderWindowFrame")
	var pilot: MeshInstance3D = cabin.get_node("PilotWindowFrame")
	for offset in [-0.032, 0.032]:
		var eye := cabin.to_global(LmCabin.EYE_CDR + Vector3.UP * offset)
		var lmp := cabin.to_global(LmCabin.EYE_LMP + Vector3.UP * offset)
		for deg in cabin.lpd_marks:
			var mark: Node3D = cabin.lpd_marks[deg]
			assert_false(_blocked(cdr, eye, mark.global_position), "LPD %d°" % deg)
			var point := LmCabin.lpd_mark(deg)
			point.y = LmCabin.EYE_LMP.y
			assert_false(_blocked(pilot, lmp, cabin.to_global(point)), "pilot %d°" % deg)
			if deg % LmCabin.LPD_FIGURE_DEG == 0:
				var figure: Node3D = cabin.get_node("LPD/Figure%d" % deg)
				assert_false(_blocked(cdr, eye, figure.global_position), "LPD figure %d°" % deg)


func test_overhead_window_and_telescope_retain_clear_sightlines() -> void:
	var cabin := _cabin()
	var cdr := cabin.to_global(LmCabin.EYE_CDR)
	for key in ["OverheadJamb0", "OverheadJamb1", "OverheadSill", "OverheadLintel"]:
		var mesh: MeshInstance3D = cabin.get_node(key)
		for angle in [-22, -15, -8]:
			for z in [1.05, 1.2, 1.35]:
				assert_false(_blocked(mesh, cdr, cabin.to_global(LmCabin._on_wall(angle, z))), key)
	var face: MeshInstance3D = cabin.items.AOT_EYEPIECE.get_node("Face")
	var plate: MeshInstance3D = cabin.panel_node("AOT").get_node("Plate")
	for seat in LmCabin.SEATS.values():
		for x in [-0.089, 0.089]:
			for y in [-0.099, 0.099]:
				assert_false(_blocked(plate, cabin.to_global(seat), face.to_global(Vector3(x, y, 0))),
					"AOT corner %s from %s" % [Vector2(x, y), seat])


func test_static_fittings_are_batched_without_extra_grab_targets() -> void:
	var cabin := _cabin()
	var pieces: Array[Node] = []
	for id in LmCabin.PANELS:
		pieces.append(cabin.panel_node(id).get_node("Plate"))
	for key in ["CommanderWindowFrame", "PilotWindowFrame", "ConsoleSupports", "HatchJamb",
			"StationDeck", "CommanderStowage", "PilotStowage", "CommanderACA", "CommanderTTCA",
			"PilotACA", "PilotTTCA"]:
		pieces.append(cabin.get_node(key))
	for piece: MeshInstance3D in pieces:
		assert_eq(piece.mesh.get_surface_count(), 1, str(piece.name))
		assert_lt(piece.mesh.get_faces().size(), 15000, "under 5k triangles per assembly")
		assert_eq(piece.find_children("*", "CollisionObject3D", true, false).size(), 0)
