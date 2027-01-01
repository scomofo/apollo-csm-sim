// Approximate pressure-pane reflections in body coordinates. A faint,
// displaced echo of the diffuser stands in for the second pressure pane.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

uniform vec4 solar = vec4(0.0, 0.0, -1.0, 1.0);
uniform vec3 lamp_left;
uniform vec3 lamp_centre;
uniform vec3 lamp_right;
uniform vec3 position_left;
uniform vec3 position_centre;
uniform vec3 position_right;

varying vec3 point_body;
varying mat3 view_to_body;

void vertex() {
	point_body = VERTEX;
	view_to_body = transpose(mat3(MODELVIEW_MATRIX));
}

float spill(vec3 lamp, vec3 ray) {
	vec3 d = normalize(lamp - point_body) - ray;
	d.y *= 0.6;
	float halo = 1.0 - smoothstep(0.0, 0.46, dot(d, d));
	float image = 1.0 - smoothstep(0.001, 0.012, dot(d, d));
	d.z += 0.035;
	float echo = 1.0 - smoothstep(0.001, 0.015, dot(d, d));
	return 0.33 * halo + 0.46 * image + 0.12 * echo;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 ray = view_to_body * reflect(-VIEW, n);
	vec3 outward = -(view_to_body * n) * sign(dot(n, VIEW));
	float incidence = clamp(abs(dot(n, VIEW)), 0.0, 1.0);
	float fresnel = 1.0 - incidence;
	float window_light = solar.w * (0.11 + 0.89 * smoothstep(-0.2, 1.0, dot(outward, solar.xyz)));
	vec3 lamp = lamp_left * spill(position_left, ray) + lamp_centre * spill(position_centre, ray)
			+ lamp_right * spill(position_right, ray);
	float beam = smoothstep(0.15, 0.98, dot(ray, -solar.xyz));
	float edge = smoothstep(0.0, 0.86, UV.x);
	float seat = smoothstep(0.90, 1.0, UV.x);
	vec3 energy = lamp * 0.125 + vec3(0.56, 0.79, 1.0) * window_light * (0.048 + beam * 0.064 + seat * 0.08);
	float peak = max(max(energy.r, energy.g), energy.b);
	vec3 colour = energy / max(0.0001, peak);
	ALBEDO = OUTPUT_IS_SRGB ? colour : colour * colour;
	ALPHA = edge * min(0.16, peak * (0.76 + 2.1 * fresnel * fresnel));
}
