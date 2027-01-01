// Faint, expanding jet in vacuum. Vary with simulation time on the CPU
// so the same checkpoint has the same brightness at any render rate.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform float power;
uniform float length_m;
varying float along;

void vertex() {
	along = 0.5 - VERTEX.y;
	float width = 0.35 + along * 0.97;
	VERTEX.xz *= (0.35 + along * 0.97 * length_m / 2.4) / width;
}

void fragment() {
	float reach = 1.0 - smoothstep(0.0, 1.0, along);
	float radial = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float opacity = power * reach * (0.23 + 0.77 * radial);
	vec3 glow = mix(vec3(1.0,0.83,0.68), vec3(0.80,0.76,0.73), along);
	ALBEDO = glow;
	ALPHA = opacity * (OUTPUT_IS_SRGB ? 0.28 : 0.12);
}
