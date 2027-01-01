// The blanket grain stays fixed on the vehicle as it rotates.
shader_type spatial;
#include "res://src/presentation/shaders/noise.gdshaderinc"
varying vec3 body_m;

void vertex() {
	body_m = VERTEX;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float foil = UV.x;
	if (foil > 0.0) {
		vec3 p = body_m * vec3(13.0, 8.0, 9.0);
		float roll = vnoise(p);
		float crease = abs(vnoise(p * 3.4 + roll * 1.8) - 0.48);
		float grain = vnoise(p * 11.0);
		paint *= 0.65 + roll * 0.32 + 0.48 * grain + 0.26 * exp(-crease * 29.0);
	}
	ALBEDO = OUTPUT_IS_SRGB ? paint : paint * paint;
	ROUGHNESS = mix(0.65, 0.39, foil);
	METALLIC = mix(0.18, 0.56, foil);
	// Diffuse light reflected from the soil and adjacent insulation.
	EMISSION = ALBEDO * (OUTPUT_IS_SRGB ? 0.065 : 0.006);
}
