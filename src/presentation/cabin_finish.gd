## Seamless material samples baked once on first use. Dimensions,
## colour and relief are estimates. Tiling in local metres
## keeps the grain attached to a panel as a vehicle or switch rotates.
extends RefCounted

const SIZE := 128
## Width of one repeating patch, mm. One twill crossing spans four texels,
## just under 1.5 mm. The larger-scale liner has shallow compression folds.
const SPAN_MM := {"paint": 96.0, "weave": 46.0, "metal": 54.0, "liner": 310.0}

var colour_roughness: ImageTexture
var normal: ImageTexture


## Native seamless noise is synchronous. A private seed leaves the
## simulation RNG alone and makes construction order immaterial.
static func _grain(seed_value: int, frequency: float) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = 3
	return noise.get_seamless_image(SIZE, SIZE, false, false, 0.25)


func _init(finish: String) -> void:
	var large := _grain(107, 0.037)
	var fine := _grain(1969, 0.19)
	var rng := RandomNumberGenerator.new()
	rng.seed = 107
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	# RGB is reflectance in sRGB. Alpha is an independent linear
	# roughness multiplier. Neither map carries transparency.
	var colour := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var mottling := 2.0 * large.get_pixel(x, y).r - 1.0
			var grain := 2.0 * fine.get_pixel(x, y).r - 1.0
			var tooth := rng.randf_range(-1.0, 1.0)
			var tint := 0.0
			var rough := 0.0
			var mm := 0.0
			match finish:
				"paint":
					# Sprayed enamel. The fine orange peel breaks up
					# reflected highlights more than the pigment.
					tint = 0.968 + 0.026 * mottling + 0.024 * grain + 0.013 * tooth
					rough = 0.88 - 0.09 * mottling + 0.10 * grain + 0.04 * tooth
					mm = 0.064 * grain + 0.018 * tooth
				"weave":
					# Two threads over, two under. Vary the yarn widths
					# and phase slightly so there is no perfect grid.
					var u := x + 0.42 * mottling
					var v := y + 0.27 * grain
					var warp := cos(TAU * u / 4.0)
					var weft := cos(TAU * v / 4.0)
					var cross := sin(TAU * (u - v) / 16.0)
					var yarn := lerpf(warp, weft, smoothstep(-0.55, 0.55, cross))
					tint = 0.923 + 0.069 * yarn + 0.045 * mottling + 0.030 * tooth
					rough = 0.943 - 0.052 * yarn + 0.046 * grain
					mm = 0.087 * yarn + 0.064 * absf(cross) + 0.012 * tooth
				"metal":
					# Abrasive tracks have finite length. High spots
					# are burnished and catch a narrower highlight.
					var t := float(x % 16) / 16.0
					var start := x - x % 16
					var a := fine.get_pixel(start, y).r
					var b := fine.get_pixel((start + 16) % SIZE, y).r
					var line := 2.0 * lerpf(a, b, smoothstep(0.0, 1.0, t)) - 1.0
					tint = 0.942 + 0.090 * line + 0.023 * mottling + 0.020 * tooth
					rough = 0.84 - 0.275 * line + 0.065 * grain
					mm = 0.078 * line + 0.007 * tooth
				"liner":
					# Shallow creases in the pale cabin lining.
					var fold := 1.0 - smoothstep(0.0, 0.21, absf(mottling))
					tint = 0.977 + 0.027 * mottling - 0.032 * fold + 0.025 * grain
					rough = 0.91 + 0.061 * fold - 0.063 * grain
					mm = 0.86 * mottling - 0.32 * fold + 0.14 * grain
			heights[y * SIZE + x] = mm
			colour.set_pixel(x, y, Color(tint, tint, tint, rough))
	colour.generate_mipmaps()
	colour_roughness = ImageTexture.create_from_image(colour)
	normal = _normals(heights, SPAN_MM[finish] / SIZE)


## Centred differences across both sides of the tile boundary. Godot uses
## OpenGL tangent space (+Y up, image rows down) and reconstructs Z from
## XY. Average the signed slopes in the mip chain to suppress shimmer.
static func _normals(heights: PackedFloat32Array, pitch_mm: float) -> ImageTexture:
	var result := Image.create(SIZE, SIZE, false, Image.FORMAT_RG8)
	for y in SIZE:
		var up := ((y + SIZE - 1) % SIZE) * SIZE
		var down := ((y + 1) % SIZE) * SIZE
		var row := y * SIZE
		for x in SIZE:
			var dx := heights[row + (x + 1) % SIZE] - heights[row + (x + SIZE - 1) % SIZE]
			var dy := heights[down + x] - heights[up + x]
			var n := Vector3(-dx, dy, 2.0 * pitch_mm).normalized()
			result.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, 0.0))
	result.generate_mipmaps()
	return ImageTexture.create_from_image(result)
