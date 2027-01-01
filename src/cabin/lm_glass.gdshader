// The reflection ray is evaluated for each eye in the LM body frame.
// Approximate the bright sill and two long overhead light diffusers.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 solar;
uniform vec4 flood;

varying mat3 view_to_body;

void vertex() {
	view_to_body = transpose(mat3(MODELVIEW_MATRIX));
}

void fragment() {
	vec3 ray = reflect(-VIEW, NORMAL);
	vec3 r = normalize(view_to_body * ray);
	float edge = smoothstep(0.0, 0.95, UV.x) * smoothstep(0.046, 0.068, UV.y);
	if (UV.y < 0.0) {
		vec2 border = abs(vec2(UV.x, -UV.y - 1.0) - 0.5);
		edge = smoothstep(0.37, 0.5, max(border.x, border.y));
	}
	float glint = solar.w * (0.4 + 0.6 * pow(max(dot(r, solar.xyz), 0.0), 12.0));
	float lamp = flood.w * smoothstep(0.20, 0.74, r.x) * (1.0 - smoothstep(0.04, 0.13, abs(abs(r.y) - 0.47)));
	ALBEDO = mix(vec3(0.67, 0.81, 0.93), flood.rgb, lamp);
	ALPHA = edge * min(0.16, 0.12 * glint + 0.14 * lamp);
}
