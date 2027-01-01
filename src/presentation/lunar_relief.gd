## Visual detail below Terrain's 4 m post spacing. Use the same periodic
## metre grid for the CPU rock mesh and the shader's soil and cast shadows.
## Neither the radar nor the footpads use this estimated surface dressing.
extends RefCounted

const PERIOD := 4096.0
const REACH := 12                 # cells beyond the grid centre
const CELLS := [2.0, 8.0]        # metres on the equator


## Work in a local approximation to Mercator coordinates so all grid
## rebuilds and both eyes see the same craters. Reduce the origin modulo
## PERIOD in double precision before sending it to the renderer. The
## projection is intended for the low latitudes of the landing sites.
static func chart(lat: float, lon: float, elevation: float) -> Vector3:
	var r := Bodies.R_MOON
	var north := r * asinh(tan(lat))
	var scale := r / ((r + elevation) * maxf(cos(lat), 0.1))
	return Vector3(fposmod(r * lon, PERIOD), fposmod(north, PERIOD), scale)


## Exactly the same integer arithmetic as rock_seed() in lunar_relief.gdshaderinc.
static func rock_seed(e: int, n: int, cells: int) -> int:
	var a := posmod(e, cells) + posmod(n, cells) * cells
	a = ((a ^ (a >> 11)) * 0x45d9f3b) & 0xffffffff
	a = ((a ^ (a >> 16)) * 0x45d9f3b) & 0xffffffff
	return a ^ (a >> 16)


static func rocks(origin: Vector3, height: float, grid: PackedVector3Array,
		radii: PackedFloat64Array, segments: int, uv: Vector2) -> Array:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var marks := PackedVector2Array()
	var base := Vector2(origin.x, origin.y)
	for spacing: float in CELLS:
		# The shader fades a stone out at 9 cells. Leave room for
		# the eye to move or descend before LunarGround recentres.
		if height * origin.z > spacing * REACH * 1.5:
			continue
		var start := Vector2i((base / spacing).floor())
		var period := roundi(PERIOD / spacing)
		for i in range(start.x - REACH, start.x + REACH + 1):
			for j in range(start.y - REACH, start.y + REACH + 1):
				var seed_value := rock_seed(i, j, period)
				var jitter := Vector2(seed_value & 255, (seed_value >> 8) & 255) / 255.0
				var size := float((seed_value >> 16) & 255) / 255.0
				if size < 0.18:
					continue
				var centre := Vector2(i, j) + Vector2(0.26, 0.26) + 0.48 * jitter
				var yz := (centre * spacing - base) / origin.z
				if yz.length() * origin.z > spacing * REACH:
					continue
				var radius := spacing * (0.018 + 0.085 * size * size * size) / origin.z
				var x := ring_height(grid, radii, segments, yz)
				var point := Vector3(x, yz.x, yz.y)
				_rock(positions, normals, marks, point, radius, float(seed_value >> 24) / 255.0, spacing)
	if positions.is_empty():
		return []
	var coords := PackedVector2Array()
	coords.resize(positions.size())
	coords.fill(uv)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_TEX_UV2] = marks
	return arrays


## Keep the base embedded in the rendered rings, including between DEM
## samples where a second lookup of the surveyed height could leave a gap.
static func ring_height(grid: PackedVector3Array, radii: PackedFloat64Array, segments: int, p: Vector2) -> float:
	var d := p.length()
	# Ring radii are measured along the reference sphere. Account for
	# the site's elevation before looking up a fraction between rings.
	d *= Bodies.R_MOON / (Bodies.R_MOON + grid[0].x)
	var k := mini(radii.bsearch(d), radii.size() - 1)
	var angle := fposmod(p.angle(), TAU) * segments / TAU
	var j := mini(floori(angle), segments - 1)
	var a := 1 + k * segments
	var outer := lerpf(grid[a + j].x, grid[a + (j + 1) % segments].x, angle - j)
	if k == 0:
		return lerpf(grid[0].x, outer, d / radii[0])
	a -= segments
	var inner := lerpf(grid[a + j].x, grid[a + (j + 1) % segments].x, angle - j)
	return lerpf(inner, outer, inverse_lerp(radii[k - 1], radii[k], d))


## A broken rim, an off-centre crest and planar facets. The vertex channel
## carries the spacing and vertical offset for a gradual distance fade.
static func _rock(vertices: PackedVector3Array, normals: PackedVector3Array, marks: PackedVector2Array,
		point: Vector3, radius: float, shape: float, spacing: float) -> void:
	var count := 5 + int(shape * 3)
	var ring := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var peak := Vector3(0.64 + shape * 0.4, 0.18 * cos(shape * 25), 0.29 * sin(shape * 31))
	for i in count:
		var angle := TAU * (shape + float(i) / count)
		var r := 0.88 + 0.14 * sin(angle * 3.0 + shape * 11)
		var edge := Vector3(0, r * cos(angle), r * sin(angle))
		ring.append(edge - Vector3(0.32, 0, 0))
		var rise := 0.36 + 0.2 * sin(angle * 2 + shape)
		shoulder.append(edge * (0.61 + 0.2 * cos(2.0 * angle)) + Vector3(rise, 0, 0))
	for i in count:
		var j := (i + 1) % count
		_facet(vertices, normals, marks, point, radius, spacing, ring[i], shoulder[i], ring[j])
		_facet(vertices, normals, marks, point, radius, spacing, shoulder[i], shoulder[j], ring[j])
		_facet(vertices, normals, marks, point, radius, spacing, shoulder[i], peak, shoulder[j])


static func _facet(vertices: PackedVector3Array, normals: PackedVector3Array, marks: PackedVector2Array,
		base: Vector3, radius: float, spacing: float, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		vertices.append(base + p * radius)
		normals.append(normal)
		marks.append(Vector2(spacing, p.x * radius))
