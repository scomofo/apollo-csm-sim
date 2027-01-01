## Installed integral dimmer, supply breakers and the two rendering paths.
extends GutTest

const Batches := preload("res://src/cabin/cabin_batches.gd")


func before_each() -> void:
	Bus.reset()
	SimClock.reset()


func _installed() -> CmCabin:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	return cabin


func test_integral_dimmer_runs_independently_from_floods_and_ordeal() -> void:
	var cabin := _installed()
	var knob: Node3D = cabin.items.P2_INTEGRAL
	var title: Label3D = cabin.panel_node("MDC1").get_node("P1_DV_THRUST_ACaption")
	var ordeal: Label3D = cabin.panel_node("MDC13").get_node("P13_MODECaption")
	var meter: Label3D = cabin.items.P3_METER_A.get_node("FaceCaption")
	var ticks: MultiMeshInstance3D = cabin.items.P3_METER_A.get_node("ScaleMarks")
	var roll: Label3D = cabin.items.P1_FDAI.get_node("Graduation0")
	var sphere: ShaderMaterial = cabin.items.P1_FDAI.get_node("Ball").material_override
	var engine: Label3D = cabin.items.P1_LV_ENG_1.get_node("Legend")
	var old_ordeal := ordeal.modulate
	var old_lamp := engine.modulate
	var medium := title.modulate
	cabin.items.P2_FLOOD.set_position_index(0)
	assert_eq(cabin.get_node("FloodLeft").light_energy, 0.0)
	assert_eq(title.modulate, medium)
	knob.actuate(-1)
	assert_eq(Bus.get_value("ctl.cabin.integral"), 1)
	var low := title.modulate
	assert_false(title.shaded, "lit with floods off")
	assert_lt(low.g, medium.g)
	assert_lt(low.b / low.r, medium.b / medium.r)
	assert_eq(low, meter.modulate)
	assert_eq(low, ticks.material_override.albedo_color)
	assert_eq(low, roll.modulate)
	assert_eq(low, sphere.get_shader_parameter("integral_ink"))
	knob.actuate(-1)
	assert_true(title.shaded, "paint receives cabin light after switching off")
	assert_true(meter.shaded)
	assert_true(roll.shaded)
	assert_eq(sphere.get_shader_parameter("integral_ink"), Color.BLACK)
	Bus.set_value("ctl.cabin.integral", 3)
	assert_gt(title.modulate.g, medium.g)
	assert_eq(ordeal.modulate, old_ordeal)
	assert_eq(engine.modulate, old_lamp)
	Bus.set_value("ctl.ordeal.light", 1)
	assert_lt(ordeal.modulate.v, old_ordeal.v)
	assert_eq(title.modulate, meter.modulate)


func test_native_and_batched_feeds_agree_after_each_ac_and_dc_failure() -> void:
	var native := _installed()
	var packed := _installed()
	Batches.build(packed)
	var left: Label3D = native.panel_node("MDC1").get_node("P1_DV_THRUST_ACaption")
	var centre: Label3D = native.panel_node("MDC2").get_node("P2_INTEGRALCaption")
	var right: Label3D = native.panel_node("MDC3").get_node("P3_CB_FC1Caption")
	var normal := left.modulate
	for change in [["ctl.eps.cb_ac1", false, true, false, false],
			["ctl.eps.cb_ac2", false, true, true, true],
			["ctl.eps.cb_ac1", true, false, false, true],
			["eps.bus_a_v", 20.0, true, true, true],
			["ctl.eps.cb_ac2", true, true, false, false],
			["eps.bus_b_v", 0.0, true, true, true],
			["eps.bus_a_v", 24.0, false, false, true]]:
		Bus.set_value(change[0], change[1])
		assert_eq([left.shaded, centre.shaded, right.shaded], change.slice(2))
		for pair in [["MDC1", left], ["MDC2", centre], ["MDC3", right], ["LEB122", centre]]:
			var panel := packed.panel_node(pair[0])
			var label: Label3D = pair[1]
			var print_ink: StandardMaterial3D = panel.get_node("PanelPrint").material_override
			assert_eq(print_ink.albedo_color, label.modulate)
			assert_eq(print_ink.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL, label.shaded)
			var rules := panel.get_node_or_null("HeadingRules")
			if rules:
				assert_eq(rules.material_override.albedo_color, label.modulate)
	assert_lt(left.modulate.g, normal.g, "a sagging bus dims its own bank")
	assert_eq(Batches.build(packed), 0)


func test_selected_meter_ink_and_scale_marks_follow_the_dimmer_without_rebuilding() -> void:
	Bus.set_value("ctl.cabin.integral", 1)
	var cabin := _installed()
	Batches.build(cabin)
	var panel := cabin.panel_node("MDC2")
	var fixed: MeshInstance3D = panel.get_node("StripPrint")
	var marks: Label3D = cabin.items.P2_RCS_A_METER.get_node("Mark5")
	var ink: StandardMaterial3D = fixed.material_override
	var case: ShaderMaterial = cabin.items.P2_RCS_A_METER.get_node("ResourceBezel").material_override
	var keys: MeshInstance3D = cabin.items.P2_DSKY.get_node("KeyPrint")
	var key_ink: Color = keys.material_override.albedo_color
	var banks := panel.find_children("SelectedScale*", "MeshInstance3D", false, false)
	assert_eq(banks.size(), 2)
	var original := {}
	for bank in banks:
		assert_same(bank.material_override, ink)
		original[bank] = bank.mesh
	Bus.set_value("ctl.meter.rcs_qty", true)
	assert_eq(marks.text, "100")
	var quantity := {}
	for bank in banks:
		quantity[bank] = bank.mesh
	for setting in [0, 1, 2, 3]:
		Bus.set_value("ctl.cabin.integral", setting)
		assert_eq(case.get_shader_parameter("powered"), setting > 0)
		assert_eq(case.get_shader_parameter("ink"), marks.modulate)
		assert_eq(ink.albedo_color, marks.modulate)
		assert_eq(keys.material_override.albedo_color, key_ink)
		for bank in banks:
			assert_same(bank.mesh, quantity[bank])
	Bus.set_value("ctl.meter.rcs_qty", false)
	assert_eq(marks.text, "250")
	for bank in banks:
		assert_same(bank.mesh, original[bank])
	Bus.set_value("dsky.r1", "+23456")
	assert_eq(cabin.items.P2_DSKY.fields.r1.text, "+23456")
