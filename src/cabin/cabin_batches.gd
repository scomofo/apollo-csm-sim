## Group common hardware within a panel so a look away can still cull
## the whole bank. CM levers, breaker handles and selectors also share a
## mesh. Their pivots update individual instance transforms on motion.
## Touch areas, guards, lamp lenses and readouts remain independent.
extends RefCounted

const FIXED := [&"Bushing", &"Bezel", &"Collar", &"ResourceBezel", &"ContactorBezel"]


static func build(cabin: Cabin) -> int:
	var saved := 0
	if cabin is CmCabin:
		saved += preload("res://src/cabin/cm_print.gd").new().build(cabin)
	for panel_name in cabin.panels():
		var panel := cabin.panel_node(panel_name)
		var groups := {}
		for part: MeshInstance3D in panel.find_children("*", "MeshInstance3D", true, false):
			if not part.visible or part.layers == 0:
				continue
			var moving := cabin is CmCabin and _is_handle(part, panel)
			if not moving and part.name not in FIXED and not part.name.begins_with("Fastener"):
				continue
			if part.mesh == null or part.material_override == null:
				continue
			var key := [part.mesh, part.material_override, part.cast_shadow, part.layers, moving]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(part)
		for group: Array in groups.values():
			if group.size() < 2:
				continue
			_instance(panel, group)
			saved += group.size() - 1
	return saved


static func _instance(panel: Node3D, parts: Array) -> void:
	var source: MeshInstance3D = parts[0]
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = source.mesh
	instances.instance_count = parts.size()
	var moving := _is_handle(source, panel)
	var layers := source.layers
	var local := panel.global_transform.affine_inverse()
	for i in parts.size():
		instances.set_instance_transform(i, local * parts[i].global_transform)
		if moving:
			var part: MeshInstance3D = parts[i]
			var control := part.get_parent().get_parent() as ControlBase
			control.handle_moved.connect(_update_handle.bind(control, part, instances, i))
			part.layers = 0
		else:
			parts[i].hide()
	var batch := MultiMeshInstance3D.new()
	batch.name = str(source.get_parent().name if moving else source.name) + "Instances"
	batch.multimesh = instances
	batch.material_override = source.material_override
	batch.cast_shadow = source.cast_shadow
	batch.layers = layers
	panel.add_child(batch, true)


static func _is_handle(part: MeshInstance3D, panel: Node3D) -> bool:
	var pivot := part.get_parent()
	return part.name == &"Mesh" and pivot.name in [&"Stem", &"Lever", &"Knob"] \
		and pivot.get_parent() is ControlBase and pivot.get_parent().get_parent() == panel


static func _update_handle(control: ControlBase, part: MeshInstance3D, instances: MultiMesh, index: int) -> void:
	var pivot := part.get_parent() as Node3D
	instances.set_instance_transform(index, control.transform * pivot.transform * part.transform)
