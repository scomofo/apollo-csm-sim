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
	"cm_enamel": {"basis": "Block II console, estimated satin blue-grey face and returns", "confidence": "estimated"},
	"cm_fittings": {"basis": "Paint and metal hardware, AOH Fig 3-1 grouping, estimated finish", "confidence": "estimated"},
	"bezel": {"basis": "Satin dark-grey lamp and gauge bezels, kept from gemini-capsule until the CM panels are sourced", "confidence": "estimated"},
	"wall": {"basis": "Off-white cabin walls: a general impression of the CM interior, not yet matched to photographs", "confidence": "estimated"},
	"bulkhead": {"basis": "Light grey aft and forward bulkheads and tunnel: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"panel_face": {"basis": "Medium-grey main display console faces with light legends: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"couch": {"basis": "Pale couch pads: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"dsky_case": {"basis": "Dark grey DSKY case and keys: a general impression, not yet matched to photographs", "confidence": "estimated"},
	"lpd": {"basis": "Landing point designator marks on the commander's window, drawn bright red-orange so they read against the ground; the flown scale's colour is not sourced", "confidence": "estimated"},
	"panel_edge": {"basis": "Dark edge reveal between removable MDC panels", "confidence": "estimated"},
	"fastener": {"basis": "Dull stainless panel fasteners", "confidence": "estimated"},
	"window_frame": {"basis": "Aluminium window frame: NASA TN D-6721 pp. 3-4; finish and dimensions estimated", "confidence": "estimated"},
	"window_seal": {"basis": "NASA TN D-6721 p. 4: black silicone over visible insulation for antiglare; roughness and colour estimated", "confidence": "estimated"},
	"couch_frame": {"basis": "Tubular metal couch structure", "confidence": "estimated"},
}

static var _cache: Dictionary = {}
static var _tiles: Dictionary = {}


## Seamless weave, paint stipple and brushed alloy. Triplanar coordinates
## stay in metres on the generated meshes, including those without UVs.
## One small mip chain per finish for both cabins, no per-frame updates.
static func _tile(finish: String) -> ImageTexture:
	if _tiles.has(finish):
		return _tiles[finish]
	const SIZE := 128
	var tile := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	for y in SIZE:
		var grain := rng.randf()
		for x in SIZE:
			var shade := rng.randf()
			match finish:
				"weave":
					# Over and under at alternate thread crossings.
					var a := sin(TAU * x / 8.0)
					var b := sin(TAU * y / 8.0)
					shade = 0.91 + 0.065 * (a if a * b > 0.0 else b) + shade * 0.025
				"metal":
					shade = 0.83 + grain * 0.12 + shade * 0.05
				_:
					shade = 0.95 + shade * 0.05
			tile.set_pixel(x, y, Color(shade, shade, shade))
	tile.generate_mipmaps()
	var texture := ImageTexture.create_from_image(tile)
	_tiles[finish] = texture
	return texture


static func _surface(mat: StandardMaterial3D, finish: String) -> StandardMaterial3D:
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * (16.0 if finish == "weave" else 6.0)
	mat.albedo_texture = _tile(finish)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if finish != "weave":
		mat.roughness_texture = mat.albedo_texture
	return mat


static func fabric(colour: Color) -> StandardMaterial3D:
	return _surface(_plain(colour, 0.92), "weave")


static func get_material(role: String) -> Material:
	if not _cache.has(role):
		_cache[role] = _built(role)
	return _cache[role]


static func roles() -> Array:
	return PROVENANCE.keys()


static func _built(role: String) -> Material:
	match role:
		"cm_enamel":
			return _surface(_metal(Color("50595e"), 0.16, 0.67), "paint")
		"cm_fittings":
			var fittings := _metal(Color.WHITE, 0.17, 0.56)
			fittings.vertex_color_use_as_albedo = true
			fittings.vertex_color_is_srgb = true
			return _surface(fittings, "paint")
		"bezel":
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.15, 0.16, 0.18)
			m.roughness = 0.38
			m.metallic = 0.5
			return m
		"wall":
			return _surface(_plain(Color(0.74, 0.73, 0.68), 0.88, true), "paint")
		"bulkhead":
			return _surface(_plain(Color(0.58, 0.59, 0.58), 0.65, true), "paint")
		"panel_face":
			return _surface(_metal(Color(0.25, 0.26, 0.27), 0.20, 0.55), "paint")
		"couch":
			return fabric(Color(0.88, 0.86, 0.80))
		"dsky_case":
			return _surface(_plain(Color(0.16, 0.17, 0.18), 0.45), "paint")
		"panel_edge":
			return _plain(Color(0.025, 0.028, 0.03), 0.80)
		"fastener":
			return _metal(Color(0.52, 0.53, 0.52), 0.80, 0.22)
		"window_frame":
			var m := _surface(_metal(Color(0.61, 0.62, 0.60), 0.75, 0.28), "metal")
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"window_seal":
			return _plain(Color(0.012, 0.014, 0.015), 0.98, true)
		"couch_frame":
			return _surface(_metal(Color(0.45, 0.46, 0.45), 0.70, 0.30), "metal")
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
