shader_type spatial;

// The CM's reflective strips catch broad highlights. A low fill lets the
// crew distinguish the probe and the shadowed side against space. The
// target's white markings have a separate estimated illumination level.
void fragment() {
	vec3 paint = OUTPUT_IS_SRGB ? COLOR.rgb : COLOR.rgb * COLOR.rgb;
	ALBEDO = paint;
	METALLIC = mix(0.16, 0.58, UV.x);
	ROUGHNESS = mix(0.61, 0.28, UV.x);
	EMISSION = paint * (OUTPUT_IS_SRGB ? 0.15 : 0.017);
	if (UV2.x > 0.5) {
		EMISSION = paint * (OUTPUT_IS_SRGB ? 0.78 : 0.58);
		ALBEDO = paint * 0.24;
		SPECULAR = 0.0;
	}
}
