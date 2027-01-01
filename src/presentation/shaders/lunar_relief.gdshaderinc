// Coordinates in metres along the local east and north axes. The origin is
// reduced on the CPU to keep the pebbles stationary when the grid recentres.
uniform vec3 soil_chart = vec3(0.0);
uniform vec3 grid_eye = vec3(0.0);

// This mixer and the cell placement below also generate the mesh in
// lunar_relief.gd. The same rocky footprints follow the moving sunlight.
uint rock_seed(vec2 cell, float count) {
	vec2 k = mod(cell, vec2(count));
	uint a = uint(k.x) + uint(k.y) * uint(count);
	a = ((a ^ (a >> 11u)) * 0x45d9f3bu);
	a = ((a ^ (a >> 16u)) * 0x45d9f3bu);
	return a ^ (a >> 16u);
}

vec4 grain_hash(vec2 cell, float count) {
	uint h = rock_seed(cell, count);
	return vec4(float(h & 255u), float((h >> 8u) & 255u), float((h >> 16u) & 255u), float(h >> 24u)) / 255.0;
}

// Approximate the projected stone by a tapered polygon. The low solar
// elevation at Tranquility Base can throw its tip into the next cell.
float stone_mask(vec2 q, vec2 cell, float count, vec2 ray, float slope, float pixel) {
	vec4 seed = grain_hash(cell, count);
	if (seed.z < 0.18) {
		return 0.0;
	}
	vec2 dp = q - cell - (0.26 + 0.48 * seed.xy);
	float radius = 0.018 + 0.085 * seed.z * seed.z * seed.z;
	float extent = min(0.45, radius * (0.64 + seed.w * 0.40) * slope);
	float depth = -dot(ray, dp);
	float t = clamp(depth / max(0.001, extent), 0.0, 1.0);
	float across = dot(vec2(-ray.y, ray.x), dp) / radius + (seed.w - 0.5) * 0.43 * t;
	float end = (depth - t * extent) / radius;
	end = min(end, 1.55 * end);
	float edge = max(abs(across), abs(end));
	edge = max(edge, (abs(across) + abs(end)) * 0.71);
	float width = 0.74 - 0.11 * t - 0.30 * smoothstep(0.6, 1.0, t);
	float blur = clamp(0.6 * pixel / radius, 0.04, 0.35);
	return 1.0 - smoothstep(width - blur, width + blur, edge);
}

float stone_shadow(vec2 p, float spacing, vec3 sun, float distance_m, float pixel) {
	if (distance_m > 9.0 * spacing) {
		return 0.0;
	}
	vec2 q = p / spacing;
	float count = 4096.0 / spacing;
	float lateral = length(sun.yz);
	vec2 ray = lateral > 0.001 ? sun.yz / lateral : vec2(1, 0);
	float slope = lateral / max(0.02, sun.x);
	vec2 cell = floor(q);
	float mask = stone_mask(q, cell, count, ray, slope, pixel / spacing);
	// Centres lie at least 0.26 cells inside each boundary.
	vec2 next_cell = floor(q + 0.26 * ray);
	if (next_cell != cell) {
		mask = max(mask, stone_mask(q, next_cell, count, ray, slope, pixel / spacing));
	}
	return mask * (1.0 - smoothstep(6.0, 9.0, distance_m / spacing));
}

// A worn bowl with a raised lip. xy is a local normal perturbation, z
// the brightness of the crushed material and ejecta around the rim.
vec3 pit(vec2 p, float spacing, float pixel, vec2 wear) {
	vec2 q = p / spacing;
	vec4 seed = grain_hash(floor(q) + vec2(17.0, 31.0), 4096.0 / spacing);
	float r = 0.031 + 0.185 * seed.z * seed.z;
	float margin = 1.55 * r;
	vec2 v = (fract(q) - margin - seed.xy * (1.0 - 2.0 * margin)) / r;
	v += wear;
	float d = length(v);
	float lip = 1.0 - smoothstep(0.0, 0.34, abs(d - 1.0));
	float bowl = 1.0 - smoothstep(0.68, 1.02, d);
	float slope = 0.40 * bowl + (0.83 - d) * lip;
	float ejecta = 0.22 * lip - 0.15 * bowl;
	float fade = 1.0 - smoothstep(0.15, 0.55, pixel / (r * spacing));
	return vec3(-v * slope, ejecta) * smoothstep(0.16, 0.88, seed.w) * fade;
}

// Filter out subpixel granular relief at grazing angles. The different
// octave periods all divide the 4096 m map wrap.
vec3 dust_grain(vec2 p, float period, float pixel) {
	if (pixel > period * 1.6) {
		return vec3(0.0);
	}
	vec2 q = p / period;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	float count = 4096.0 / period;
	vec4 a = mix(grain_hash(cell, count), grain_hash(cell + vec2(1, 0), count), f.x);
	vec4 b = mix(grain_hash(cell + vec2(0, 1), count), grain_hash(cell + vec2(1, 1), count), f.x);
	return (mix(a, b, f.y).xyz - 0.5) * (1.0 - smoothstep(0.4, 1.6, pixel / period));
}

vec3 regolith(vec2 p, float pixel) {
	vec3 mounds = dust_grain(p, 8.0, pixel) * 0.27 + dust_grain(p, 2.0, pixel) * 0.29;
	vec3 ripples = dust_grain(p + 7.1, 0.5, pixel) * 0.31 + dust_grain(p - 0.24, 0.125, pixel) * 0.36;
	vec3 grain = dust_grain(p, 0.03125, pixel) * 0.46 + dust_grain(p + 2.6, 0.0078125, pixel) * 0.55;
	vec3 relief = pit(p + 14.0, 64.0, pixel, mounds.xy) + pit(p, 16.0, pixel, mounds.yz * 0.75);
	relief += pit(p - 1.83, 4.0, pixel, ripples.xy) + pit(p, 1.0, pixel, ripples.xz * 0.7);
	return relief + (mounds + ripples + grain) * vec3(0.34, 0.34, 0.79);
}
