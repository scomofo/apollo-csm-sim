## Draw the fixed, backlit lettering as one transparent surface per CM
## panel. Keep the physical depth of each legend (including raised banks)
## and use the same font, wrapping and glyph atlas as the source Label3Ds.
## The original labels remain available for layout checks. Instruments,
## shaded lamp lettering and the separately dimmed ORDEAL stay live.
extends RefCounted

const SIZE := Vector2i(64, 0)
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

var _ts := TextServerManager.get_primary_interface()
var _font: RID
var _page := -1
var _ink := StandardMaterial3D.new()


func build(cabin: CmCabin) -> int:
	var saved := 0
	# A single small atlas suffices for the shipped uppercase markings.
	# Prepare the whole set before copying the font page, once per cabin.
	var runs := {}
	for key in cabin.panels():
		if key == "MDC13":
			continue
		var panel := cabin.panel_node(key)
		for label in panel.get_children():
			if label is not Label3D or not label.has_meta("lettering_role"):
				continue
			if not label.visible or label.layers != 1 or label.text.is_empty():
				continue
			var paragraph := _shape(label)
			if paragraph:
				if not runs.has(panel):
					runs[panel] = {}
				runs[panel][label] = paragraph
	if _page < 0:
		return 0
	var atlas := _ts.font_get_texture_image(_font, SIZE, _page)
	if atlas == null or atlas.is_empty():
		return 0
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.vertex_color_use_as_albedo = true
	_ink.vertex_color_is_srgb = true
	_ink.albedo_texture = ImageTexture.create_from_image(atlas)
	for panel: Node3D in runs:
		if runs[panel].size() > 1:
			_mount(panel, runs[panel], Vector2(atlas.get_size()))
			saved += runs[panel].size() - 1
	return saved


## If a replacement font needs another atlas page or unsupported style,
## leave that label entirely to Godot. Never substitute or omit a glyph.
func _shape(label: Label3D) -> TextParagraph:
	if label.font != ThemeDB.fallback_font or label.font_size != SIZE.x or label.outline_size != 0:
		return null
	if label.line_spacing != 0 or label.shaded or label.offset != Vector2.ZERO:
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
	paragraph.add_string(label.text, label.font, label.font_size)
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


func _mount(panel: Node3D, runs: Dictionary, size: Vector2) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for label: Label3D in runs:
		var p: TextParagraph = runs[label]
		st.set_color(label.modulate)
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
							st.add_vertex(label.transform * (Vector3(x + pt.x, y - pt.y, 0) * label.pixel_size))
					x += g.advance
			y -= p.get_line_descent(i)
	st.index()
	var print_mesh := MeshInstance3D.new()
	print_mesh.name = "PanelPrint"
	print_mesh.mesh = st.commit()
	print_mesh.material_override = _ink
	print_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_child(print_mesh)
	for label: Label3D in runs:
		label.layers = 0 # Retain the visible rule children on title labels.
