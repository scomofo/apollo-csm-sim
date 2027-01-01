## One glyph atlas for console lettering, DSKY keys and instrument scales.
## Retain the original labels for control logic and accessibility. Live
## digits, dimmed ORDEAL lettering and moving pointers draw independently.
extends RefCounted

const SIZE := Vector2i(64, 0)
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const Strip := preload("res://scenes/instruments/cm_resource_strip.gd")

var _ts := TextServerManager.get_primary_interface()
var _font: RID
var _page := -1
var _inks := {}
var _atlas: ImageTexture


func build(cabin: Cabin) -> int:
	# Shape the entire set before copying the font page, once per cabin.
	var groups := {}
	for key in cabin.panels():
		if key == "MDC13":
			continue
		var panel := cabin.panel_node(key)
		for label: Label3D in panel.find_children("*", "Label3D", true, false):
			if not label.visible or label.layers != 1 or label.text.is_empty():
				continue
			var group := _group(panel, label)
			if group.is_empty():
				continue
			var paragraph := _shape(label)
			if paragraph:
				if not groups.has(group):
					groups[group] = {}
				groups[group][label] = paragraph
	if _page < 0:
		return 0
	var image := _ts.font_get_texture_image(_font, SIZE, _page)
	if image == null or image.is_empty():
		return 0
	_atlas = ImageTexture.create_from_image(image)
	var saved := 0
	for group: Array in groups:
		var runs: Dictionary = groups[group]
		if runs.size() > 1:
			_mount(group[0], group[1], runs)
			saved += runs.size() - 1
	return saved


## Select only known labels. Share a coordinate frame and a lighting
## model within each batch. A selected quantity changes an entire scale.
func _group(panel: Node3D, label: Label3D) -> Array:
	var parent := label.get_parent()
	if parent == panel and (label.has_meta("lettering_role") or label.has_meta("integral")):
		return [panel, "PanelPrint"]
	if parent is Strip:
		if not parent.selector_channel.is_empty() and label.name != &"Caption":
			return [panel, parent.selector_channel]
		return [panel, "StripPrint"]
	if parent.name == &"Numerals" or label.name == &"FaceCaption":
		return [panel, "GaugePrint"]
	if label.name.begins_with("Graduation") or (label.has_meta("integral") and parent != panel):
		return [parent, "RollPrint"]
	if parent is CabinDsky and label.name.ends_with("Legend"):
		return [parent, "DisplayPrint"]
	if label.name == &"Legend":
		if parent.name == &"Cap" and (parent.get_parent().get_parent() is CabinDsky or parent.get_parent().get_parent() is CabinDeda):
			return [parent.get_parent().get_parent(), "KeyPrint"]
		if parent.get_parent() is CabinDsky:
			return [parent.get_parent(), "LampPrint"]
	return []


## If a replacement font needs another atlas page or unsupported style,
## leave that label entirely to Godot. Never substitute or omit a glyph.
func _shape(label: Label3D) -> TextParagraph:
	if (label.font != null and label.font != ThemeDB.fallback_font) or label.font_size != SIZE.x or label.outline_size != 0:
		return null
	if label.line_spacing != 0 or label.offset != Vector2.ZERO:
		return null
	if label.autowrap_mode not in [TextServer.AUTOWRAP_OFF, TextServer.AUTOWRAP_WORD_SMART]:
		return null
	if label.vertical_alignment == VERTICAL_ALIGNMENT_FILL or label.horizontal_alignment == HORIZONTAL_ALIGNMENT_FILL:
		return null
	var paragraph := TextParagraph.new()
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_TRIM_EDGE_SPACES
	if label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART:
		flags |= TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		paragraph.width = label.width
	paragraph.break_flags = flags
	paragraph.add_string(label.text, ThemeDB.fallback_font, label.font_size)
	for i in paragraph.get_line_count():
		for g in _ts.shaped_text_get_glyphs(paragraph.get_line_rid(i)):
			var font: RID = g.font_rid
			if not font.is_valid() or _ts.font_is_multichannel_signed_distance_field(font):
				return null
			_ts.font_render_glyph(font, SIZE, g.index)
			var uv := _ts.font_get_glyph_uv_rect(font, SIZE, g.index)
			if uv.size.x <= 2 or uv.size.y <= 2:
				continue # space
			var page := _ts.font_get_glyph_texture_idx(font, SIZE, g.index)
			if _page < 0:
				_font = font
				_page = page
			if page < 0 or font != _font or page != _page:
				return null
	return paragraph


func _ink(example: Label3D) -> StandardMaterial3D:
	var circuit = example.get_meta("integral") if example.has_meta("integral") else null
	var key := [circuit, example.shaded, example.double_sided]
	if not _inks.has(key):
		var ink := StandardMaterial3D.new()
		if not example.shaded:
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if example.double_sided:
			ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.vertex_color_use_as_albedo = true
		ink.vertex_color_is_srgb = true
		ink.albedo_texture = _atlas
		if circuit:
			circuit.add_ink(ink)
		_inks[key] = ink
	return _inks[key]


func _mount(parent: Node3D, role: String, runs: Dictionary) -> void:
	var labels := runs.keys()
	var print_mesh := MeshInstance3D.new()
	var selected := role.begins_with("ctl.")
	print_mesh.name = "SelectedScale" if selected else role
	print_mesh.mesh = _mesh(parent, runs, role == "KeyPrint")
	print_mesh.material_override = _ink(labels[0])
	print_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(print_mesh, true)
	for label: Label3D in labels:
		label.layers = 0
	if selected:
		# Register after the strip controls. They update the labels first.
		# Bound methods do not retain RefCounted targets. Keep the glyph
		# renderer alive with its scale until the panel leaves the tree.
		print_mesh.set_meta("scale_renderer", self)
		var cache := {}
		cache[bool(Bus.get_value(role, false))] = print_mesh.mesh
		var update := _select.bind(print_mesh, labels, cache)
		Bus.subscribe(role, update)
		print_mesh.tree_exiting.connect(Bus.unsubscribe.bind(role, update), CONNECT_ONE_SHOT)


## Build the other face from the actual meter labels on its first use.
## Each later selector change is just a switch between two cached meshes.
func _select(quantity: Variant, target: MeshInstance3D, labels: Array, cache: Dictionary) -> void:
	var state := bool(quantity)
	if not cache.has(state):
		var runs := {}
		for label: Label3D in labels:
			var p := _shape(label)
			if p == null:
				# New glyph page or font. Resume normal native label rendering.
				target.hide()
				for source: Label3D in labels:
					source.layers = 1
				return
			runs[label] = p
		cache[state] = _mesh(target.get_parent(), runs, false)
	target.mesh = cache[state]


func _mesh(parent: Node3D, runs: Dictionary, keys: bool) -> ArrayMesh:
	var size := Vector2(_atlas.get_size())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var local := parent.global_transform.affine_inverse()
	var key_vertices := {}
	for label: Label3D in runs:
		var p: TextParagraph = runs[label]
		var pose := label.transform if label.get_parent() == parent else local * label.global_transform
		# Dynamic colour belongs to the shared material. Keep both
		# selectable scale meshes neutral even if first built while dim.
		var integral := label.has_meta("integral")
		st.set_color(Color.WHITE if integral else label.modulate)
		if label.shaded or integral:
			st.set_normal(pose.basis.z.normalized())
		var points := PackedVector3Array()
		# The supported alignment enums are 0 (top/left), 1 (centre)
		# and 2 (bottom/right). Each offset is half a line per step.
		var y := p.get_size().y * label.vertical_alignment * 0.5
		for i in p.get_line_count():
			var x := -p.get_line_width(i) * label.horizontal_alignment * 0.5
			y -= p.get_line_ascent(i)
			for g in _ts.shaped_text_get_glyphs(p.get_line_rid(i)):
				var uv := _ts.font_get_glyph_uv_rect(_font, SIZE, g.index)
				for j in g.repeat:
					if uv.size.x > 2 and uv.size.y > 2:
						var offset: Vector2 = _ts.font_get_glyph_offset(_font, SIZE, g.index) + g.offset
						var extent := _ts.font_get_glyph_size(_font, SIZE, g.index)
						for k in [0, 1, 2, 0, 2, 3]:
							var corner: Vector2 = CORNERS[k]
							var pt := offset + extent * corner
							st.set_uv((uv.position + uv.size * corner) / size)
							var pos := pose * (Vector3(x + pt.x, y - pt.y, 0) * label.pixel_size)
							st.add_vertex(pos)
							if keys:
								points.append(pos)
					x += g.advance
			y -= p.get_line_descent(i)
		if keys:
			key_vertices[label.get_parent()] = points
	if not keys:
		st.index()
		return st.commit()
	# Keep each key's glyphs contiguous so a press changes only its own
	# vertex positions. No text shaping, polling or UV uploads on motion.
	var mesh := st.commit(null, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	mesh.custom_aabb = mesh.get_aabb().grow(0.004)
	var offset := 0
	for cap: Node3D in key_vertices:
		var button := cap.get_parent() as ControlBase
		var vertices: PackedVector3Array = key_vertices[cap]
		button.handle_moved.connect(_move_key.bind(cap, cap.position, mesh, offset, vertices))
		offset += vertices.size() * 12
	return mesh


static func _move_key(cap: Node3D, rest: Vector3, mesh: ArrayMesh, offset: int, vertices: PackedVector3Array) -> void:
	var travel := Transform3D(Basis.IDENTITY, cap.position - rest)
	mesh.surface_update_vertex_region(0, offset, (travel * vertices).to_byte_array())
