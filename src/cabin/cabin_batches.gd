## Group common hardware within a panel so a look away can still cull
## the whole bank. CM levers, breaker handles, buttons and selectors share
## a mesh per bank. Their pivots update one instance on motion. Touch
## areas, guards, lamp lenses, pointers and readouts remain independent.
extends RefCounted

const FIXED := [&"Bushing", &"Bezel", &"Collar", &"ResourceBezel", &"ContactorBezel"]
const ButtonScript := preload("res://scenes/controls/pushbutton.gd")


static func build(cabin: Cabin) -> int:
	var saved := 0
	var columbia := cabin is CmCabin
	if columbia:
		saved += preload("res://src/cabin/cm_print.gd").new().build(cabin)
	for panel_name in cabin.panels():
		var panel := cabin.panel_node(panel_name)
		var groups := {}
		var strips := {}
		for part: MeshInstance3D in panel.find_children("*", "MeshInstance3D", true, false):
			if not part.visible or part.layers == 0 or part.mesh == null or part.material_override == null:
				continue
			var pivot := part.get_parent()
			var moving := columbia and _is_handle(part, panel)
			var owner := panel
			var finish: Variant = part.material_override
			if columbia and part.name == &"Mesh" and pivot.name == &"Cap" and pivot.get_parent() is ButtonScript:
				# Each pushbutton creates a private material for an optional
				# integral lamp. Only unilluminated caps have a fixed colour.
				var button := pivot.get_parent() as ButtonScript
				if not button.lamp_channel.is_empty():
					continue
				owner = button.get_parent()
				if owner != panel and not owner is CabinDsky:
					continue
				finish = part.material_override.albedo_color
				moving = true
			elif columbia and _is_strip(part, panel):
				# Different lengths, same ink or untextured reveal material.
				var key := [part.material_override.albedo_color, part.layers, part.cast_shadow]
				if not strips.has(key):
					strips[key] = []
				strips[key].append(part)
				continue
			elif not moving and part.name not in FIXED and not part.name.begins_with("Fastener"):
				if not columbia or not (part.name in [&"Window", &"GpiScale"] or part.name.begins_with("ReadoutTrim")):
					continue
			var key := [part.mesh, finish, part.cast_shadow, part.layers, moving, owner]
			if not groups.has(key):
				groups[key] = {"parts": [], "mount": owner, "moving": moving}
			groups[key].parts.append(part)
		for group: Dictionary in groups.values():
			if group.parts.size() < 2:
				continue
			_instance(group.mount, group.parts, group.moving)
			saved += group.parts.size() - 1
		for group: Array in strips.values():
			if group.size() > 1:
				_combine(panel, group)
				saved += group.size() - 1
	return saved


static func _is_strip(part: MeshInstance3D, panel: Node3D) -> bool:
	if part.name == &"Rules" and part.get_parent() is Label3D:
		# ORDEAL has an independently dimmed face.
		return panel.name != &"MDC13" and part.get_parent().get_parent() == panel
	return part.get_parent() == panel and part.material_override == CabinMaterials.get_material("panel_edge") \
		and (part.name.begins_with("Reveal") or part.name.begins_with("Rim") or part.name.ends_with("Gasket"))


static func _combine(panel: Node3D, parts: Array) -> void:
	var source: MeshInstance3D = parts[0]
	var layers := source.layers
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local := panel.global_transform.affine_inverse()
	for part: MeshInstance3D in parts:
		st.append_from(part.mesh, 0, local * part.global_transform)
		part.layers = 0
	var batch := MeshInstance3D.new()
	batch.layers = layers
	batch.name = "HeadingRules" if source.name == &"Rules" else "PanelJoints"
	batch.mesh = st.commit()
	batch.material_override = source.material_override
	batch.cast_shadow = source.cast_shadow
	panel.add_child(batch, true)


static func _instance(panel: Node3D, parts: Array, moving: bool) -> void:
	var source: MeshInstance3D = parts[0]
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = source.mesh
	instances.instance_count = parts.size()
	var layers := source.layers
	var local := panel.global_transform.affine_inverse()
	for i in parts.size():
		instances.set_instance_transform(i, local * parts[i].global_transform)
		if moving:
			var part: MeshInstance3D = parts[i]
			var control := part.get_parent().get_parent() as ControlBase
			control.handle_moved.connect(_update_handle.bind(control, part, instances, i))
			part.layers = 0
		elif parts[i].name == &"Window":
			parts[i].layers = 0 # The readout trim is a child of the window.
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
