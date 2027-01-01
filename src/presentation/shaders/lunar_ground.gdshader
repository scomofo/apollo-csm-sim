// The ground below Eagle (src/presentation/lunar_ground.gd), coloured as
// the Moon's sphere is, at each point's Moon-fixed direction. The grid
// carries it in UV as latitude and east longitude (rad); its relief is in
// the mesh.
shader_type spatial;
#include "res://src/presentation/shaders/noise.gdshaderinc"
#include "res://src/presentation/shaders/moon_color.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.42, 0.41, 0.4, 1.0);
uniform vec4 local_sun = vec4(0.0);
varying vec3 dir;

void vertex() {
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
		float incidence = max(dot(NORMAL, mat3(VIEW_MATRIX) * local_sun.xyz), 0.0);
		float emergence = max(dot(NORMAL, VIEW), 0.0);
		float soil = 2.0 * incidence / max(incidence + emergence, 0.001);
		float gain = 0.002 + 1.15 * mix(incidence, soil, 0.55) * local_sun.w;
		// Compatibility shades in sRGB. Apply the light ratio in linear space.
		EMISSION = ALBEDO * (OUTPUT_IS_SRGB ? pow(gain, 1.0 / 2.2) : gain);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
