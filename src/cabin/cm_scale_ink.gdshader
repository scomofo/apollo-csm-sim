// The FDAI, resource meters and gimbal scales contain both paint and
// lettering in one mesh. Only the existing Hardware.IVORY vertices emit.
// The case and screws retain the standard hardware material response.
shader_type spatial;

uniform bool powered = false;
uniform vec4 ink : source_color;

void fragment() {
	vec3 c = COLOR.rgb;
	bool mark = all(lessThan(abs(c - vec3(244.0, 239.0, 217.0) / 255.0), vec3(0.004)));
	if (!OUTPUT_IS_SRGB) {
		c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	}
	ALBEDO = powered && mark ? vec3(0.0) : c;
	EMISSION = powered && mark ? ink.rgb : vec3(0.0);
	ROUGHNESS = 0.36;
	METALLIC = 0.28;
}
