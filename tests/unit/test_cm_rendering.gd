## Functional checks on the same batched cabin used by Main. Only a real
## renderer can read back transforms from a MultiMesh in Godot 4.4.
extends GutTest

const Batches := preload("res://src/cabin/cabin_batches.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func test_print_preserves_panel_depth_and_live_lighting() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	Batches.build(cabin)
	var count := 0
	var ink: StandardMaterial3D
	for key in cabin.panels():
		var panel := cabin.panel_node(key)
		var letters := panel.get_node_or_null("PanelPrint") as MeshInstance3D
		if key == "MDC13":
			assert_null(letters)
			continue
		assert_not_null(letters, key)
		if not letters:
			continue
		if ink == null:
			ink = letters.material_override
		assert_same(ink, letters.material_override)
		assert_eq(letters.mesh.get_surface_count(), 1)
		var bounds := letters.get_aabb().grow(0.00001)
		for child in panel.get_children():
			if child is not Label3D or not child.has_meta("lettering_role") or child.text.is_empty():
				continue
			if child.layers == 0:
				count += 1
				assert_between(child.position.z, bounds.position.z, bounds.end.z, child.name)
				if child.has_node("Rules"):
					assert_true(child.get_node("Rules").is_visible_in_tree())
	assert_gt(count, 330)
	assert_eq(Batches.build(cabin), 0)
	var title: Label3D = cabin.panel_node("MDC13").get_node("P13_MODECaption")
	assert_eq(title.layers, 1)
	var bright := title.modulate
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_lt(title.modulate.v, bright.v)
	assert_eq(cabin.items.P1_LV_ENG_1.get_node("Legend").layers, 1)


func test_handles_follow_input_and_bus_changes_in_their_own_panel() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	Batches.build(cabin)
	for pair in [["P1_ATT_SOURCE", "Knob"], ["P3_CB_FC1", "Stem"], ["P2_RCS_QTY", "Lever"]]:
		var control: ControlBase = cabin.items[pair[0]]
		var part: MeshInstance3D = control.get_node(pair[1] + "/Mesh")
		var batch: MultiMeshInstance3D = control.get_parent().get_node(pair[1] + "Instances")
		assert_same(batch.multimesh.mesh, part.mesh)
		assert_same(batch.material_override, part.material_override)
		assert_eq(batch.layers, 1)
		assert_eq(part.layers, 0)
		assert_eq(control.handle_moved.get_connections().size(), 1)
		var prior := part.global_transform
		var original: Variant = Bus.get_value(control.channel)
		_check_instance(batch, part)
		control.actuate(0)
		assert_false(prior.is_equal_approx(part.global_transform))
		_check_instance(batch, part)
		Bus.set_value(control.channel, original)
		assert_true(prior.is_equal_approx(part.global_transform))
		_check_instance(batch, part)


func _check_instance(batch: MultiMeshInstance3D, source: MeshInstance3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var found := 0
	for i in batch.multimesh.instance_count:
		var world := batch.global_transform * batch.multimesh.get_instance_transform(i)
		if world.is_equal_approx(source.global_transform):
			found += 1
	assert_eq(found, 1, str(source.get_path()))


func test_overhead_surface_follows_the_cone_clear_of_the_windows() -> void:
	var cabin := CmCabin.new()
	add_child_autofree(cabin)
	var liner := cabin.get_node("ForwardLiner")
	assert_eq(liner.get_child_count(), 2)
	assert_eq(liner.find_children("*", "CollisionShape3D", true, false).size(), 0)
	for part: MeshInstance3D in liner.get_children():
		assert_eq(part.mesh.get_surface_count(), 1)
		var inboard := true
		var clear := true
		for p: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var depth := CmCabin.wall_radius(p.x) - Vector2(p.y, p.z).length()
			inboard = inboard and depth > 0 and depth < 0.14
			var angle := rad_to_deg(atan2(p.z, p.y))
			clear = clear and CmCabin.window_at(p.x, angle).is_empty()
		assert_true(inboard, part.name)
		assert_true(clear, part.name)
