## Columbia's probe and optical target are geometry in the same model
## frame as the docking port. Verify their placement from Eagle.
extends GutTest

const Hull := preload("res://src/presentation/csm_hull.gd")
const View := preload("res://src/presentation/space_view.gd")

var cm: Node3D
var sm: Node3D


func before_each() -> void:
	cm = Node3D.new()
	sm = Node3D.new()
	add_child_autofree(cm)
	add_child_autofree(sm)
	Hull.build(cm, sm)


func test_modules_share_meshes_without_sharing_state() -> void:
	var other_cm := Node3D.new()
	var other_sm := Node3D.new()
	add_child_autofree(other_cm)
	add_child_autofree(other_sm)
	Hull.build(other_cm, other_sm)
	Hull.configure(cm, sm, "csm", "free")
	Hull.configure(other_cm, other_sm, "cm", "none")
	for item in cm.get_children() + sm.get_children():
		var other: Node3D = other_cm if item.get_parent() == cm else other_sm
		assert_same(item.mesh, other.get_node(NodePath(item.name)).mesh)
		assert_eq(item.mesh.get_surface_count(), 1)
	assert_true(cm.get_node("Probe").visible)
	assert_false(other_cm.get_node("Probe").visible)
	assert_true(sm.get_node("Antenna").visible)
	assert_false(other_sm.get_node("Antenna").visible)


func test_appendages_follow_the_flight_configuration() -> void:
	for sample in [
			["saturn_v", "none", false, false, false, false],
			["stack", "none", false, false, false, false],
			["csm", "tde", true, false, false, true],
			["csm_lm", "docked", false, true, true, true],
			["csm", "free", true, false, true, true],
			["cm_lm", "docked", false, true, true, false],
			["cm", "none", false, false, false, false]]:
		Hull.configure(cm, sm, sample[0], sample[1])
		assert_eq(cm.get_node("Probe").visible, sample[2])
		assert_eq(cm.get_node("Collar").visible, sample[3])
		assert_eq(cm.get_node("DockingTarget").visible, sample[4])
		assert_eq(sm.get_node("Antenna").visible, sample[5])


func test_probe_and_mated_collar_meet_the_same_port() -> void:
	for name in ["Probe", "Collar"]:
		var shape: Mesh = cm.get_node(name).mesh
		var bounds := shape.get_aabb()
		assert_almost_eq(bounds.end.x, View.CSM_PORT_X, 0.0001)
		var vertices: PackedVector3Array = shape.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_true(vertices.has(Hull.NOSE_TIP), "mesh meets docking axis")
	assert_eq(Hull.NOSE_TIP, Vector3(View.CSM_PORT_X, 0, 0))


func test_target_centres_on_the_lm_overhead_sight_at_nominal_roll() -> void:
	var opening := LmCabin._on_wall(-15.0, 1.20)
	var eye := Vector3(LmCabin.EYE_CDR.x, opening.y, opening.z)
	var frame := Basis(Docking.LM_IN_CSM).inverse()
	for range_m: float in [0.0, 3.0, 20.0]:
		var position := frame * (Hull.TARGET - Hull.NOSE_TIP) + Vector3.RIGHT * range_m
		assert_gt(position.x, 0.0)
		assert_almost_eq(position.y, eye.y, 0.001)
		assert_almost_eq(position.z, eye.z, 0.001)
		var raised := position - 0.21 * Vector3.RIGHT
		assert_gt(eye.direction_to(raised).dot(eye.direction_to(position)), 0.999999)
	var bounds: AABB = cm.get_node("DockingTarget").mesh.get_aabb()
	assert_gt(bounds.end.x - Hull.TARGET.x, 0.20, "raised parallax marker")
