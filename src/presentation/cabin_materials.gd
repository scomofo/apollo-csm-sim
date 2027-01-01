## Shared cabin materials: one instance per role, and one line per role
## saying what the look is based on. The interface is gemini-capsule's
## CabinMaterials
## (https://github.com/scomofo/gemini-capsule/blob/40e449cfb8c35111de47a33bd351b2d945e6fa52/src/presentation/cabin_materials.gd),
## so the control and instrument prefabs taken from it work unchanged.
## The prefabs use "bezel"; the CM and LM cabins (src/cabin/) and their
## DSKYs use the rest. Eagle also has its own coloured panel castings.
## The values deliberately avoid perfectly flat colours: at cabin scale the
## difference between painted aluminium, anodised hardware and rubber is read
## mostly through roughness and specular response.  These are still procedural
## approximations (there are no scanned Apollo texture maps in the project).
class_name CabinMaterials
extends RefCounted

## Role -> {basis, confidence}.
const PROVENANCE := {
	"bare_alloy": {"basis": "Brushed exposed hardware. Alloy, polish and grain spacing estimated.", "confidence": "estimated"},
	"liner": {"basis": "Removable overhead and sidewall covers. Liner finish estimated.", "confidence": "estimated"},
	"cable": {"basis": "Flexible insulating jackets. Polymer and finish estimated.", "confidence": "estimated"},
	"cm_enamel": {"basis": "Block II console, estimated satin blue-grey face and returns", "confidence": "estimated"},
	"cm_fittings": {"basis": "Paint and metal hardware, AOH Fig 3-1 grouping, estimated finish", "confidence": "estimated"},
	"bezel": {"basis": "Satin dark-grey lamp and gauge bezels. Brushed finish estimated.", "confidence": "estimated"},
	"wall": {"basis": "Off-white cabin liner. Crease depth, colour and texture estimated.", "confidence": "estimated"},
	"bulkhead": {"basis": "Light grey aft and forward bulkheads and tunnel: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"panel_face": {"basis": "Medium-grey main display console faces with light legends: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"couch": {"basis": "Pale couch pads. Twill, yarn size and colour estimated.", "confidence": "estimated"},
	"dsky_case": {"basis": "Dark grey DSKY case and keys: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"lpd": {"basis": "Landing point designator marks on the commander's window, drawn bright red-orange so they read against the ground; the flown scale's colour is not sourced", "confidence": "estimated"},
	"panel_edge": {"basis": "Dark edge reveal between removable MDC panels", "confidence": "estimated"},
	"fastener": {"basis": "Dull stainless panel fasteners", "confidence": "estimated"},
	"window_frame": {"basis": "Aluminium window frame: NASA TN D-6721 pp. 3-4; finish and dimensions estimated", "confidence": "estimated"},
	"window_seal": {"basis": "NASA TN D-6721 p. 4: black silicone over visible insulation for antiglare; roughness and colour estimated", "confidence": "estimated"},
	"couch_frame": {"basis": "Tubular metal couch structure", "confidence": "estimated"},
}

const Finish := preload("res://src/presentation/cabin_finish.gd")
static var _cache: Dictionary = {}
static var _tiles: Dictionary = {}


## Reuse four small tiles with mipmaps for both cabins. Triplanar mapping works
## on the generated surfaces without adding UVs to every piece of trim.
static func _surface(mat: StandardMaterial3D, finish: String) -> StandardMaterial3D:
	if not _tiles.has(finish):
		_tiles[finish] = Finish.new(finish)
	var tile: Finish = _tiles[finish]
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * (1000.0 / float(Finish.SPAN_MM[finish]))
	mat.albedo_texture = tile.colour_roughness
	mat.roughness_texture = tile.colour_roughness
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	mat.normal_enabled = true
	mat.normal_texture = tile.normal
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


static func fabric(colour: Color) -> StandardMaterial3D:
	var cloth := _surface(_plain(colour, 0.95), "weave")
	cloth.metallic_specular = 0.24
	# Soft highlights at grazing angles on the cloth fibres.
	cloth.rim_enabled = true
	cloth.rim = 0.15
	cloth.rim_tint = 0.82
	return cloth


static func get_material(role: String) -> Material:
	if not _cache.has(role):
		_cache[role] = _built(role)
	return _cache[role]


static func roles() -> Array:
	return PROVENANCE.keys()


## One material per vertex-coloured batch, including instanced hardware.
static func _batch(finish: String, metallic: float, roughness: float) -> StandardMaterial3D:
	var mat := _surface(_metal(Color.WHITE, metallic, roughness), finish)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


static func _built(role: String) -> Material:
	match role:
		"bare_alloy":
			return _batch("metal", 0.66, 0.39)
		"liner":
			return _batch("liner", 0.0, 0.91)
		"cable":
			return _batch("paint", 0.0, 0.91)
		"cm_enamel":
			return _surface(_metal(Color("7a8493"), 0.025, 0.73), "paint")
		"cm_fittings":
			return _batch("paint", 0.065, 0.70)
		"bezel":
			return _surface(_metal(Color(0.15, 0.16, 0.18), 0.48, 0.45), "metal")
		"wall":
			return _surface(_plain(Color(0.74, 0.73, 0.68), 0.91, true), "liner")
		"bulkhead":
			return _surface(_plain(Color(0.58, 0.59, 0.58), 0.65, true), "paint")
		"panel_face":
			return _surface(_metal(Color(0.25, 0.26, 0.27), 0.02, 0.66), "paint")
		"couch":
			return fabric(Color(0.88, 0.86, 0.80))
		"dsky_case":
			return _surface(_plain(Color(0.16, 0.17, 0.18), 0.45), "paint")
		"panel_edge":
			return _plain(Color(0.025, 0.028, 0.03), 0.80)
		"fastener":
			return _surface(_metal(Color(0.52, 0.53, 0.52), 0.80, 0.30), "metal")
		"window_frame":
			var m := _surface(_metal(Color(0.61, 0.62, 0.60), 0.75, 0.35), "metal")
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"window_seal":
			return _plain(Color(0.012, 0.014, 0.015), 0.98, true)
		"couch_frame":
			return _surface(_metal(Color(0.45, 0.46, 0.45), 0.70, 0.36), "metal")
		"lpd":
			var m := StandardMaterial3D.new()
			m.albedo_color = lpd_colour()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return m
	# Unknown role: magenta, obvious in any capture.
	var unknown := StandardMaterial3D.new()
	unknown.albedo_color = Color(1, 0, 1)
	return unknown


## Surfaces of revolution are seen from inside the cabin, so the vessel's
## roles draw both sides (Godot lights a back face with its normal flipped).
static func _plain(c: Color, roughness: float, both_sides: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	if both_sides:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _metal(c: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := _plain(c, roughness)
	m.metallic = metallic
	return m


## Lettering colour for panel labels and instrument scales [estimated].
static func lettering_colour() -> Color:
	return Color(0.96, 0.94, 0.88)


## The landing point designator's marks and figures [estimated].
static func lpd_colour() -> Color:
	return Color(1.0, 0.42, 0.22)
