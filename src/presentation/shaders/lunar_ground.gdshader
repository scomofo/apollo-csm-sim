// The ground below Eagle (src/presentation/lunar_ground.gd), coloured as
// the Moon's sphere is, at each point's Moon-fixed direction. The grid
// carries it in UV as latitude and east longitude (rad); its relief is in
// the mesh.
shader_type spatial;
#include "res://src/presentation/shaders/noise.gdshaderinc"
#include "res://src/presentation/shaders/moon_color.gdshaderinc"
#include "res://src/presentation/shaders/lunar_relief.gdshaderinc"
#include "res://src/presentation/shaders/lm_surface_effects.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.42, 0.41, 0.4, 1.0);
uniform vec4 local_sun = vec4(0.0);
varying vec3 dir;
varying vec3 local_m;
varying vec3 soil_light;

void vertex() {
	// The second surface contains the stones. Lower them into the
	// soil beyond their visible range before another grid replaces it.
	if (UV2.x > 1.0) {
		float far_fade = smoothstep(6.0, 9.0, length(VERTEX - grid_eye) * soil_chart.z / UV2.x);
		VERTEX.x -= max(0.0, UV2.y) * far_fade + 0.06 * UV2.x * far_fade;
	}
	local_m = VERTEX;
	soil_light = transpose(mat3(MODEL_MATRIX)) * local_sun.xyz;
	float cl = cos(UV.x);
	dir = vec3(cl * sin(UV.y), sin(UV.x), cl * cos(UV.y));
}

void fragment() {
	ALBEDO = moon_color(normalize(dir), base_color.rgb);
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	// The terrain moves in a scaled coordinate frame. Cabin floods and
	// the cabin's 3 m shadow map must not illuminate this mesh.
	if (dot(local_sun.xyz, local_sun.xyz) > 0.5) {
		// Blend Lambert with a Lommel-Seeliger term for particulate soil
		// at grazing angles. The weight and ambient floor are estimates.
		vec3 local_normal = NORMAL;
		float distance_m = length(local_m - grid_eye) * soil_chart.z;
		float fade = (1.0 - smoothstep(240.0, 700.0, distance_m)) * step(0.01, soil_chart.z);
		float shadow = 0.0;
		vec2 p = local_m.yz * soil_chart.z + soil_chart.xy;
		float pixel = sqrt(length(dFdx(p)) * length(dFdy(p)));
		if (fade > 0.0 && UV2.x < 1.0) {
			vec3 detail = regolith(p, pixel) * fade;
			vec3 delta = mat3(VIEW_MATRIX * MODEL_MATRIX) * vec3(0, detail.xy);
			local_normal = normalize(NORMAL + delta / length(MODEL_MATRIX[0].xyz));
			ALBEDO *= max(0.10, 1.0 + detail.z);
			vec3 light_grid = normalize(soil_light);
			shadow = max(stone_shadow(p, 2.0, light_grid, distance_m, pixel),
				stone_shadow(p, 8.0, light_grid, distance_m, pixel));
		} else if (UV2.x > 1.0) {
			ALBEDO *= 1.15 + 0.26 * dust_grain(p, 0.0625, pixel).z;
		}
		float incidence = max(dot(local_normal, mat3(VIEW_MATRIX) * local_sun.xyz), 0.0);
		float emergence = max(dot(NORMAL, VIEW), 0.0);
		float soil = 2.0 * incidence / max(incidence + emergence, 0.001);
		// Match a low-altitude exposure at the landing site.
		float direct = mix(incidence, soil, 0.55) * local_sun.w * (1.0 - 0.99 * shadow);
		float gain = 0.002 + (1.15 + 1.38 * fade) * direct;
		// Compatibility shades in sRGB. Apply the light ratio in linear space.
		EMISSION = ALBEDO * (OUTPUT_IS_SRGB ? pow(gain, 1.0 / 2.2) : gain);
		EMISSION = lm_surface_effects(EMISSION, local_m);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
