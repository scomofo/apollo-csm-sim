## Geometry and actuation checks, independent of a tracked headset.
extends GutTest

const Batches := preload("res://src/cabin/cabin_batches.gd")
const RIG := preload("res://scenes/player/desktop_rig.tscn")


func before_each() -> void:
	SimClock.reset()
	Bus.reset()


func test_flood_selector_and_independent_power_feeds() -> void:
	var cabin := CmCabin.create()
	add_child_autofree(cabin)
	var knob: ControlBase = cabin.items.P2_FLOOD
	var left: OmniLight3D = cabin.get_node("FloodLeft")
	var right: OmniLight3D = cabin.get_node("FloodRight")
	var centre: OmniLight3D = cabin.get_node("FloodCentre")
	var nav: OmniLight3D = cabin.get_node("FloodNavigation")
	var bright := left.light_energy
	var white := left.light_color
	assert_gt(bright, 0.0)
	knob.actuate(0)
	assert_eq(left.light_energy, 0.0)
	assert_eq(nav.light_energy, 0.0)
	knob.actuate(1)
	var low := left.light_energy
	assert_gt(low, 0.0)
	assert_lt(left.light_color.b, white.b)
	knob.actuate(1)
	assert_between(left.light_energy, low + 0.001, bright - 0.001)
	Bus.set_value("ctl.cabin.flood", 3)
	assert_eq(knob.get("position_index"), 3)
	assert_eq(left.light_energy, bright)
	Bus.set_value("eps.bus_a_v", 0.0)
	assert_eq(left.light_energy, 0.0)
	assert_eq(centre.light_energy, bright)
	assert_eq(right.light_energy, bright)
	Bus.set_value("eps.bus_b_v", 14.0)
	assert_almost_eq(centre.light_energy, bright / 4.0, 0.001)
	Bus.set_value("eps.bus_b_v", 0.0)
	assert_eq(right.light_energy, 0.0)
	assert_eq(centre.light_energy, 0.0)
	assert_eq(nav.light_energy, 0.0)


func test_physical_finishes_share_small_mipmapped_textures() -> void:
	for role in ["couch", "cm_enamel", "cm_fittings", "window_frame", "wall", "couch_frame"]:
		var mat := CabinMaterials.get_material(role) as StandardMaterial3D
		assert_true(mat.uv1_triplanar)
		assert_eq(mat.albedo_texture.get_width(), 128)
		assert_true(mat.albedo_texture.get_image().has_mipmaps())
	var enamel := CabinMaterials.get_material("cm_enamel") as StandardMaterial3D
	assert_same(enamel.albedo_texture, CabinMaterials.get_material("cm_fittings").albedo_texture)
	assert_ne(enamel.albedo_texture, CabinMaterials.get_material("couch").albedo_texture)


func test_fixed_batches_preserve_controls_and_moving_parts_in_both_vehicles() -> void:
	for cabin: Cabin in [CmCabin.create(), LmCabin.create()]:
		add_child_autofree(cabin)
		var count := cabin.find_children("*", "CollisionShape3D", true, false).size()
		var removed := Batches.build(cabin)
		assert_gt(removed, 75 if cabin is CmCabin else 40, cabin.name)
		assert_eq(Batches.build(cabin), 0, "idempotent")
		assert_eq(cabin.find_children("*", "CollisionShape3D", true, false).size(), count)
		var control: ControlBase = cabin.items.P3_CB_FC1 if cabin is CmCabin else cabin.items.P4_DSKY.keys["1"]
		var static_mesh: MeshInstance3D = control.get_node("Collar" if cabin is CmCabin else "Bezel")
		var moving: MeshInstance3D = control.get_node("Stem/Mesh" if cabin is CmCabin else "Cap/Mesh")
		assert_false(static_mesh.visible)
		assert_true(moving.is_visible_in_tree())
		var found := false
		var registered := false
		for batch: MultiMeshInstance3D in cabin.find_children("*", "MultiMeshInstance3D", true, false):
			if batch.multimesh.mesh == static_mesh.mesh:
				found = true
				assert_same(batch.material_override, static_mesh.material_override)
				for i in batch.multimesh.instance_count:
					var pose := batch.global_transform * batch.multimesh.get_instance_transform(i)
					if pose.is_equal_approx(static_mesh.global_transform):
						registered = true
		assert_true(found, "the matching mesh has a batch")
		# Godot's dummy renderer returns identity for every instance.
		if DisplayServer.get_name() != "headless":
			assert_true(registered, "hardware stays registered to its switch")
		var initial := moving.global_position
		control.actuate(1)
		assert_ne(initial, moving.global_position)
		control.release()
		cabin.visible = false


func test_every_columbia_touch_target_from_its_own_station() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1000, 600)
	viewport.own_world_3d = true
	add_child_autofree(viewport)
	var cabin := CmCabin.create()
	viewport.add_child(cabin)
	Batches.build(cabin)
	var rig: Node3D = RIG.instantiate()
	cabin.anchor.add_child(rig)
	rig.set_process_unhandled_input(false)
	(rig.get_node("Camera3D") as Camera3D).current = true
	var reached := 0
	var stations := {"MDC1": "CDR", "MDC2": "CMP", "MDC3": "LMP", "LEB122": "LEB"}
	for panel in CmCabin.AUX:
		stations[panel] = CmCabin.AUX[panel].seat
	for panel in stations:
		var seat: String = stations[panel]
		cabin.set_seat(seat)
		await wait_physics_frames(2)
		var max_distance := 0.0
		for item in cabin.panel_node(panel).find_children("*", "Area3D", true, false):
			if item.name != "Touch" or not item.get_parent() is ControlBase:
				continue
			var control: ControlBase = item.get_parent()
			var distance := cabin.anchor.global_position.distance_to(item.global_position)
			max_distance = maxf(max_distance, distance)
			assert_lt(distance, 0.72, "%s %s eye to touch centre" % [seat, control.name])
			assert_true(rig.focus_control(control), "%s can focus %s" % [seat, control.name])
			assert_eq(rig.call("_control_at", Vector2(500, 300)), control, "%s sees %s" % [seat, control.name])
			reached += 1
		print("%s %s maximum eye-to-touch distance %.3f m" % [seat, panel, max_distance])
	assert_eq(reached, 161)
