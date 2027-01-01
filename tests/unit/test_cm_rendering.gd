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
	var inks := {}
	for key in cabin.panels():
		var panel := cabin.panel_node(key)
		var letters := panel.get_node_or_null("PanelPrint") as MeshInstance3D
		if key == "MDC13":
			assert_null(letters)
			continue
		assert_not_null(letters, key)
		if not letters:
			continue
		var branch := "centre"
		if key in ["MDC1", "MDC7", "MDC8", "MDC9", "MDC15"]:
			branch = "left"
		elif key in ["MDC3", "MDC4", "MDC5", "MDC6", "MDC16"]:
			branch = "right"
		if not inks.has(branch):
			assert_false(inks.values().has(letters.material_override))
			inks[branch] = letters.material_override
		assert_same(inks[branch], letters.material_override)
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


func test_key_print_follows_each_cap_through_press_and_release() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var total := Batches.build(cabin)
	gut.p("Columbia merged %d redundant geometry instances" % total)
	assert_gt(total, 820)
	for id in ["P2_DSKY", "LEB_DSKY"]:
		var display: CabinDsky = cabin.items[id]
		var caps := display.get_node("CapInstances") as MultiMeshInstance3D
		var ink := display.get_node("KeyPrint") as MeshInstance3D
		assert_eq(caps.multimesh.instance_count, 19)
		assert_eq(ink.mesh.get_surface_count(), 1)
		var rest: PackedVector3Array = ink.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for key_name in ["VERB", "5", "KEY REL", "RSET"]:
			var key: ControlBase = display.keys[key_name]
			var cap: MeshInstance3D = key.get_node("Cap/Mesh")
			var label: Label3D = key.get_node("Cap/Legend")
			var initial := cap.global_position
			var touch: Area3D = key.get_node("Touch")
			var target := touch.global_position
			assert_eq(cap.layers, 0)
			assert_eq(label.layers, 0)
			assert_eq(key.handle_moved.get_connections().size(), 2)
			_check_instance(caps, cap)
			key.actuate(0)
			assert_almost_eq(initial.distance_to(cap.global_position), 0.003, 0.000001)
			assert_eq(touch.global_position, target)
			_check_instance(caps, cap)
			if DisplayServer.get_name() != "headless":
				var down: PackedVector3Array = ink.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var moved := 0
				var wrong := 0
				for i in rest.size():
					if down[i] == rest[i]:
						continue
					moved += 1
					var on_key := rest[i] - key.position
					if absf(on_key.x) > 0.013 or absf(on_key.y) > 0.012 \
							or not (rest[i] - down[i]).is_equal_approx(Vector3.BACK * 0.003):
						wrong += 1
				assert_gt(moved, 0, id + " " + key_name)
				assert_eq(wrong, 0, "only the pressed key's ink travels 3 mm")
			key.release()
			assert_eq(initial, cap.global_position)
			_check_instance(caps, cap)
			if DisplayServer.get_name() != "headless":
				assert_eq(ink.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], rest)
		# The digits and caution lamps remain independent.
		Bus.set_value("dsky.r1", "+23456")
		assert_eq(display.fields.r1.text, "+23456")
		assert_eq(display.fields.r1.layers, 1)
		Bus.set_value("dsky.flash", true)
		display._process(0.9)
		assert_false(display.fields.noun.visible)
		assert_true(display.fields.r1.visible)
		Bus.set_value("dsky.flash", false)
		assert_true(display.fields.noun.visible)
		for lamp in display.lamps.values():
			assert_eq(lamp.get_node("Lens").layers, 1)
	assert_eq(Batches.build(cabin), 0)


func test_each_pressure_and_quantity_bank_switches_only_its_own_print() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	Batches.build(cabin)
	var panel := cabin.panel_node("MDC2")
	var banks := panel.find_children("SelectedScale*", "MeshInstance3D", false, false)
	assert_eq(banks.size(), 2)
	var fixed: MeshInstance3D = panel.get_node("StripPrint")
	assert_eq(fixed.material_override.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED)
	Bus.set_value("ctl.cabin.integral", 0)
	assert_eq(fixed.material_override.shading_mode, BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	for id in ["P2_RCS_A_METER", "P2_H2_1_METER"]:
		var meter: Node3D = cabin.items[id]
		var units: Label3D = meter.get_node("Units")
		var mark: Label3D = meter.get_node("Mark5")
		assert_eq(mark.layers, 0)
		assert_eq(meter.get_node("ResourcePointer").layers, 1)
		var original := {}
		for bank in banks:
			original[bank] = bank.mesh
		Bus.set_value(meter.selector_channel, true)
		assert_eq(units.text, "QTY %")
		assert_eq(mark.text, "100")
		var changed := {}
		for bank in banks:
			if bank.mesh != original[bank]:
				changed[bank] = bank.mesh
		assert_eq(changed.size(), 1)
		Bus.set_value(meter.selector_channel, false)
		assert_eq(units.text, "PSIA")
		for bank in banks:
			assert_same(bank.mesh, original[bank])
		Bus.set_value(meter.selector_channel, true)
		for bank in changed:
			assert_same(bank.mesh, changed[bank])
		Bus.set_value(meter.selector_channel, false)
