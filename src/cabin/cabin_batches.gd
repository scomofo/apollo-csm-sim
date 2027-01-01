## Reduce submissions on standalone headsets. Only stationary components
## of the panel are instanced. The moving control, touch area, lamp lens,
## text, etc. remain separate. Group by panel so a look away can still cull
## the entire bank. Transforms are local to that panel even in a moving LM.
extends RefCounted

const FIXED := [&"Bushing", &"Bezel", &"Collar", &"ResourceBezel", &"ContactorBezel"]


static func build(cabin: Cabin) -> int:
	var saved := 0
	for panel_name in cabin.panels():
		var panel := cabin.panel_node(panel_name)
		var groups := {}
		for part: MeshInstance3D in panel.find_children("*", "MeshInstance3D", true, false):
			if not part.visible or (part.name not in FIXED and not part.name.begins_with("Fastener")):
				continue
			if part.mesh == null or part.material_override == null:
				continue
			var key := [part.mesh, part.material_override, part.cast_shadow, part.layers]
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
	var local := panel.global_transform.affine_inverse()
	for i in parts.size():
		instances.set_instance_transform(i, local * parts[i].global_transform)
		parts[i].hide()
	var batch := MultiMeshInstance3D.new()
	batch.name = str(source.name) + "Instances"
	batch.multimesh = instances
	batch.material_override = source.material_override
	batch.cast_shadow = source.cast_shadow
	batch.layers = source.layers
	panel.add_child(batch, true)
