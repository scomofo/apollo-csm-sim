// The cross is a direction through the combiner, never a mark following
// the target. A lateral head movement changes the visible part of the grid.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float intensity = 0.0;
varying vec3 beam;

void vertex() {
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	beam = VERTEX - eye;
}

void fragment() {
	float edge = length(2.0 * UV - 1.0);
	vec2 slope = beam.xy / max(0.001, -beam.z);
	float r = length(slope);
	float px = max(0.0003, length(fwidth(slope)) * 0.45);
	// 2.5 and 5 degree rings with an open centre for the standoff.
	float fine = min(abs(slope.x), abs(slope.y));
	float lines = max(fine, max(0.010 - r, r - 0.128));
	lines = min(lines, min(abs(r - 0.04366), abs(r - 0.08749)));
	lines = min(lines, max(abs(abs(slope.x) - abs(slope.y)) * 0.707, abs(r - 0.08749) - 0.006));
	lines = min(lines, r * 0.58);
	float mark = (1.0 - smoothstep(0.00042, 0.00065 + px, lines)) * intensity;
	float coating = 0.049 + 0.14 * pow(edge, 6.0);
	ALBEDO = mix(vec3(0.09, 0.24, 0.26), vec3(1.0, 0.38, 0.07), min(mark * 6.0, 1.0));
	ALPHA = (max(mark, coating)) * (1.0 - smoothstep(0.98, 0.997, edge));
}
