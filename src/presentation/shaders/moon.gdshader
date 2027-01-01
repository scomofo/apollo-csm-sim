// Procedural Moon: highlands, darker maria and crater speckle.
shader_type spatial;
#include "res://src/presentation/shaders/noise.gdshaderinc"
#include "res://src/presentation/shaders/moon_color.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.6, 0.6, 0.6, 1.0);
// In Columbia the local directional light can be in penumbra. Give
// this distant sphere its own diffuse solar term in that view.
uniform vec3 orbital_sun = vec3(0.0);
varying vec3 obj;

void vertex() {
	obj = VERTEX;
}

void fragment() {
	ALBEDO = moon_color(normalize(obj), base_color.rgb);
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	if (dot(orbital_sun, orbital_sun) > 0.5) {
		vec3 toward_sun = mat3(VIEW_MATRIX) * orbital_sun;
		float daylight = max(dot(NORMAL, toward_sun), 0.0);
		EMISSION = ALBEDO * (vec3(0.018, 0.021, 0.027) + 1.15 * daylight);
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
	}
}
