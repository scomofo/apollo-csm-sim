## U looks through the installed overhead window, with the Earth and
## both stations fixed. Exercise real key dispatch in the desktop rig.
extends GutTest

const RIG := preload("res://scenes/player/desktop_rig.tscn")

var viewport: SubViewport
var rig: Node3D
var camera: Camera3D
var cabin: LmCabin
var earth: MeshInstance3D


func before_each() -> void:
	Bus.reset()
	SimClock.reset()
	Bus.set_value("lm.dyn.primary", "moon")
	Bus.set_value("lm.dyn.landed", true)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(800, 600)
	viewport.handle_input_locally = true
	add_child_autofree(viewport)
	cabin = LmCabin.new()
	viewport.add_child(cabin)
	rig = RIG.instantiate()
	cabin.anchor.add_child(rig)
	camera = rig.get_node("Camera3D")
	camera.current = true
	earth = MeshInstance3D.new()
	viewport.add_child(earth)
	# Rendered position after the Apollo 11 descent to Tranquility Base.
	earth.position = Vector3(39.41183, 1718.406, -1022.51)
	rig.earth = earth


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	viewport.push_input(event, true)


func test_u_centres_earth_in_the_overhead_window_and_restores_the_original_view() -> void:
	var station := cabin.anchor.transform
	var body := earth.transform
	rig.height_offset = 0.05
	rig.recenter()
	var original := camera.transform
	for key in [KEY_U, KEY_Z, KEY_ESCAPE, KEY_HOME]:
		_press(KEY_U)
		assert_true(viewport.is_input_handled())
		assert_true(rig.is_inspecting())
		assert_almost_eq(rig.zoom_factor(), 1.7, 0.000001)
		assert_eq(cabin.anchor.transform, station)
		assert_eq(earth.transform, body)
		var eye := cabin.to_local(camera.global_position)
		assert_almost_eq(eye.x, LmCabin.EYE_CDR.x, 0.00001)
		assert_lt(eye.distance_to(LmCabin.EYE_CDR), 0.5)
		var aim := -camera.global_basis.z
		var window := cabin.to_global(LmCabin._on_wall(-15.0, 1.2))
		assert_gt(aim.dot(camera.global_position.direction_to(window)), 0.999999)
		assert_gt(aim.dot(camera.global_position.direction_to(earth.global_position)), 0.999999)
		rig.set_zoom_factor(9.0)
		_press(key)
		assert_false(rig.is_inspecting())
		assert_true(camera.transform.is_equal_approx(original))
		assert_eq(camera.fov, 90.0)


func test_lean_ends_on_station_or_view_change_or_liftoff_and_is_unavailable_there() -> void:
	var original := camera.transform
	for change in ["seat", "view", "liftoff", "vehicle"]:
		_press(KEY_U)
		assert_true(rig.is_inspecting())
		match change:
			"seat": cabin.next_seat()
			"view": cabin.hide()
			"liftoff": Bus.set_value("lm.dyn.landed", false)
			"vehicle": rig.reparent(viewport, false)
		rig._process(0.0)
		assert_false(rig.is_inspecting(), change)
		_press(KEY_U)
		assert_false(rig.is_inspecting(), change)
		assert_true(camera.transform.is_equal_approx(original))
		cabin.set_seat("CDR")
		cabin.show()
		Bus.set_value("lm.dyn.landed", true)


func test_checklist_find_leaves_the_overhead_lean_before_aiming_at_a_control() -> void:
	var original := camera.transform
	_press(KEY_U)
	assert_true(rig.is_inspecting())
	assert_true(rig.focus_control(cabin.card_mount))
	assert_eq(camera.position, original.origin)
	var aim := camera.global_position.direction_to(cabin.card_mount.global_position)
	assert_gt(-camera.global_basis.z.dot(aim), 0.999999)
	_press(KEY_ESCAPE)
	assert_true(camera.transform.is_equal_approx(original))


func test_earth_below_the_horizon_or_beyond_a_reachable_lean_leaves_the_view_alone() -> void:
	var original := camera.transform
	for direction: Vector3 in [Vector3.DOWN, Vector3(0, 0.1, -1)]:
		earth.position = direction.normalized() * 2000.0
		_press(KEY_U)
		assert_false(rig.is_inspecting())
		assert_eq(camera.transform, original)
		assert_eq(camera.fov, 90.0)
