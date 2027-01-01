## Columbia panel lettering and Apollo 11 commander controls. Mechanical, signal and synthetic eye checks are
## independent of the renderer. Human reach and readability still require XR.
extends GutTest

const RIG := preload("res://scenes/player/desktop_rig.tscn")
var cabin: CmCabin
var panel: Node3D


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	cabin = CmCabin.create()
	add_child_autofree(cabin)
	panel = cabin.panel_node("MDC1")


func test_engine_lamps_follow_sheet_2_and_their_individual_bus_signals() -> void:
	# Figure 3-1 sheet 2, as seen from the commander's couch.
	var pattern := {4: Vector2(-1, 1), 1: Vector2(1, 1), 5: Vector2.ZERO,
		3: Vector2(-1, -1), 2: Vector2(1, -1)}
	var centre: Vector3 = cabin.items.P1_LV_ENG_5.position
	for n in pattern:
		var lamp: Node3D = cabin.items["P1_LV_ENG_%d" % n]
		var delta := lamp.position - centre
		assert_eq(Vector2(delta.x, delta.y).sign(), pattern[n], "LV engine %d quadrant" % n)
		assert_eq(lamp.get_node("Legend").text, str(n))
		for signal_id in pattern:
			Bus.set_value("lv.eng_light_%d" % signal_id, signal_id == n)
		for lens_id in pattern:
			var lens: MeshInstance3D = cabin.items["P1_LV_ENG_%d" % lens_id].get_node("Lens")
			var m := lens.material_override as StandardMaterial3D
			assert_eq(m.emission_enabled and m.emission_energy_multiplier > 0.0, lens_id == n,
				"engine %d signal, lens %d" % [n, lens_id])


func test_guard_and_spring_return_on_the_raised_banks() -> void:
	for side: String in ["A", "B"]:
		var arm: Node3D = cabin.items["P1_DV_THRUST_" + side]
		var ch := "ctl.sps.arm_" + side.to_lower()
		var other := "ctl.sps.arm_b" if side == "A" else "ctl.sps.arm_a"
		assert_eq(arm.get("label"), "DELTA-V THRUST " + side)
		assert_eq(panel.get_node("P1_DV_THRUST_" + side + "Caption").text, side)
		arm.actuate(1)
		assert_true(arm.guard_open)
		assert_false(Bus.get_value(ch))
		arm.actuate(1)
		assert_true(Bus.get_value(ch))
		assert_false(Bus.get_value(other))
		arm.actuate(-1)
		arm.actuate(-1)
		assert_false(arm.guard_open)
		assert_false(Bus.get_value(ch))
	for motor: String in ["P1", "P2", "Y1", "Y2"]:
		var toggle: Node3D = cabin.items["P1_GMBL_" + motor]
		var ch := "ctl.sps.gmbl_" + motor.to_lower()
		toggle.actuate(1)
		toggle.actuate(1)
		assert_eq(Bus.get_value(ch), 2, "START " + motor)
		toggle.release()
		assert_eq(Bus.get_value(ch), 1, "ON " + motor)


func test_find_follows_cutoffs_and_arming_without_actuation() -> void:
	var book := ChecklistBook.load_default("apollo_11")
	var guide := CockpitGuide.new()
	add_child_autofree(guide)
	var rig: Node3D = RIG.instantiate()
	cabin.anchor.add_child(rig)
	guide.setup(cabin, book, rig, false)
	var camera: Camera3D = rig.get_node("Camera3D")
	var writes: Array[String] = []
	var record := func(channel: String, _v: Variant) -> void:
		if channel.begins_with("ctl."):
			writes.append(channel)
	Bus.value_changed.connect(record)
	var expected := {"lv.event.sic_ceco": "P1_LV_ENG_5", "lv.event.insertion": "P1_LV_ENG_1",
		"ctl.sps.arm_a": "P1_DV_THRUST_A", "ctl.sps.arm_b": "P1_DV_THRUST_B"}
	for phase in ["launch", "translunar_coast"]:
		book.select_for_phase(phase)
		var flight := book.list()
		for i in flight.steps.size():
			flight.index = i
			var ch := str(book.target().channel)
			if not expected.has(ch):
				continue
			var instrument: Node3D = cabin.items[expected[ch]]
			assert_eq(guide.target(), instrument, ch)
			guide.find_control()
			var target := (instrument.global_position - camera.global_position).normalized()
			assert_gt((-camera.global_basis.z).dot(target), 0.999, ch)
			expected.erase(ch)
	Bus.value_changed.disconnect(record)
	assert_true(expected.is_empty())
	assert_true(writes.is_empty())
	assert_false(cabin.items.P1_DV_THRUST_A.guard_open)
	assert_false(cabin.items.P1_DV_THRUST_B.guard_open)


## Project through an eye onto the panel plane. Use actual font metrics
## so a later heading or a translated legend can cause a regression.
func _point(p: Vector3, eye: Vector3) -> Vector2:
	var hit := eye + (p - eye) * (eye.z / (eye.z - p.z))
	return Vector2(hit.x, hit.y)


func _print_box(label: Label3D, eye: Vector3) -> Rect2:
	var font := label.font if label.font else ThemeDB.fallback_font
	var size := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size) * label.pixel_size
	var location := panel.to_local(label.global_position)
	var left := 0.0 if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT else 0.5
	var bottom := 0.5
	if label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		bottom = 0.0
	elif label.vertical_alignment == VERTICAL_ALIGNMENT_TOP:
		bottom = 1.0
	size *= eye.z / (eye.z - location.z)
	return Rect2(_point(location, eye) - Vector2(left, bottom) * size, size)


func _mesh_box(part: MeshInstance3D, eye: Vector3) -> Rect2:
	var pose := panel.global_transform.affine_inverse() * part.global_transform
	var bounds := part.mesh.get_aabb()
	var box := Rect2(_point(pose * bounds.get_endpoint(0), eye), Vector2.ZERO)
	for i in range(1, 8):
		box = box.expand(_point(pose * bounds.get_endpoint(i), eye))
	return box


## Only inspect a silhouette after its conservative box touched the text.
## The empty corners of an angled lever or cylindrical selector are air.
func _touches_print(part: MeshInstance3D, eye: Vector3, box: Rect2) -> bool:
	var pose := panel.global_transform.affine_inverse() * part.global_transform
	var points := PackedVector2Array()
	for vertex in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		points.append(_point(pose * vertex, eye))
	var hull := Geometry2D.convex_hull(points)
	var rect := PackedVector2Array([box.position, Vector2(box.end.x, box.position.y),
		box.end, Vector2(box.position.x, box.end.y)])
	return not Geometry2D.intersect_polygons(rect, hull).is_empty()


func test_panel_print_and_banks_clear_each_other_for_the_design_and_stereo_eyes() -> void:
	_check_panel("MDC1", CmCabin.EYE_CDR)
	_check_panel("MDC2", CmCabin.EYE_CMP)
	_check_panel("MDC3", CmCabin.EYE_LMP)
	_check_panel("LEB122", CmCabin.EYE_LEB)


func test_auxiliary_engraving_from_the_assigned_station() -> void:
	for key in CmCabin.AUX:
		_check_panel(key, CmCabin.SEATS[CmCabin.AUX[key].seat])


func _check_panel(key: String, seat: Vector3) -> void:
	panel = cabin.panel_node(key)
	var errors := {}
	var centre := panel.to_local(cabin.to_global(seat))
	# Synthetic 64 mm baseline. No tracked headset is assumed.
	for offset: float in [-0.032, 0.0, 0.032]:
		var eye := centre + Vector3.RIGHT * offset
		var words := {}
		for label: Label3D in panel.find_children("*", "Label3D", true, false):
			if label.get_parent() != panel or label.text.is_empty():
				continue
			var box := _print_box(label, eye)
			var extent: Vector2 = panel.get_meta("size_m")
			if not Rect2(-0.5 * extent, extent).encloses(box):
				errors["%s outside panel" % label.name] = true
			for other in words:
				if box.intersects(words[other]):
					errors["%s overlaps %s" % [label.name, other.name]] = true
			words[label] = box
		assert_gt(words.size(), 70 if key == "MDC1" else (4 if CmCabin.AUX.has(key) else 8))
		for item: Node3D in cabin.items.values():
			if item.get_parent() != panel:
				continue
			var toggle: bool = item.get_meta("row").type == "toggle"
			for raised in ([false, true] if toggle else [false]):
				if toggle:
					if item.guarded:
						item.guard_open = raised
					item.position_index = item.positions - 1 if raised else 0
				for part: MeshInstance3D in item.find_children("*", "MeshInstance3D", true, false):
					if not part.is_visible_in_tree():
						continue
					var bounds := _mesh_box(part, eye)
					for label in words:
						if bounds.intersects(words[label]) and _touches_print(part, eye, words[label]):
							var issue := "%s vs %s" % [label.name, panel.get_path_to(part)]
							errors[issue] = true
	assert_true(errors.is_empty(), key + " " + "\n".join(errors.keys()))


func test_layout_rejects_unrecognised_or_misplaced_banks_and_oversize_faces() -> void:
	var bad := CockpitLayout.load_default()
	for row in bad.rows:
		match row.id:
			"P1_GMBL_P1": row.params = row.params.replace("bank=Motors", "bank=Missing")
			"P2_RCS_QUAD_A": row.params = "bank=Thrust"
			"P3_METER_A": row.params = "face_style=vertical"
	assert_false(bad.validate())
	var messages := "\n".join(bad.errors)
	assert_string_contains(messages, "unknown MDC1 switch bank 'Missing'")
	assert_string_contains(messages, "unknown MDC1 switch bank 'Thrust'")
	assert_string_contains(messages, "gauge footprint requires a round face")
