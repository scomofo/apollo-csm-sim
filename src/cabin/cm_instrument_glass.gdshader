// Polished covers. Approximate the large sources in cabin axes instead
// of sampling a screen texture. VIEW and the normals are per-eye.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled;

uniform mat4 panel_to_body;
uniform vec3 rendezvous;
uniform vec3 side_window;
uniform vec3 hatch;
uniform vec3 light_centre;
uniform vec3 light_colour;
uniform vec4 solar = vec4(0.0, 0.0, -1.0, 1.0);
varying vec3 position_body;
varying mat3 view_to_body;

void vertex() {
	position_body = (panel_to_body * vec4(VERTEX, 1.0)).xyz;
	view_to_body = mat3(panel_to_body) * transpose(mat3(MODELVIEW_MATRIX));
}

// Soft-edged images of the forward triangles, hatch and two side
// apertures. A reflection from an oblique angle moves across the dial
// as the viewer moves. The window pairs mirror in the body XZ plane.
float windows(vec3 p, vec3 ray) {
	float up = max(0.05, -ray.z);
	vec2 f = p.xy + ray.xy * ((p.z - rendezvous.z) / up);
	vec2 delta = (vec2(f.x, abs(f.y)) - rendezvous.xy) / vec2(0.20, 0.17);
	float triangle = max(-delta.x, 1.9 * abs(delta.y) + delta.x);
	vec2 h = p.xy + ray.xy * ((p.z - hatch.z) / up) - hatch.xy;
	float roof = (1.0 - smoothstep(0.44, 1.52, triangle)) +
			(1.0 - smoothstep(0.13, 0.22, length(h)));
	float wall = side_window.y * sign(ray.y);
	vec2 side = p.xz + ray.xz * (abs(wall - p.y) / max(0.05, abs(ray.y)));
	vec2 edge = abs(side - side_window.xz);
	float side_light = 1.0 - smoothstep(0.12, 0.21, max(edge.x, edge.y));
	return roof * smoothstep(0.08, 0.32, up) + side_light * smoothstep(0.15, 0.4, abs(ray.y));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 ray = view_to_body * reflect(-VIEW, n);
	vec3 d = normalize(light_centre - position_body) - ray;
	// A narrow return from the local fluorescent diffuser, with a
	// broader, fainter reflection of its wash across the lining.
	float hood = dot(d * vec3(1.0, 0.39, 1.0), d);
	float strip = 1.0 - smoothstep(0.0015, 0.018, hood);
	float wash = 1.0 - smoothstep(0.0, 0.58, hood);
	float sky = windows(position_body, ray);
	float grazing = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float fresnel = grazing * grazing;
	// UV.x is the projected distance to the retainer in millimetres.
	// UV.y lowers the reflected energy on flat, dark readout windows.
	float rim = 1.0 - smoothstep(0.0, 2.8, UV.x);
	// Keep the thin return stable in distant, oblique stereo views.
	float width = max(0.34, fwidth(UV.x));
	float edge = 1.0 - smoothstep(0.0, width, abs(UV.x - 0.82));
	float glint = edge * (0.34 / width) * smoothstep(-0.55, 0.74, -ray.z - 0.32 * ray.y);
	float roof = smoothstep(-0.1, 0.98, -ray.z);
	vec3 cool = vec3(0.59, 0.81, 0.99);
	vec3 tint = vec3(0.064, 0.14, 0.18);
	// A broad daylight wash and a small direct return only inside an
	// aperture. Neither source survives umbra. Cabin floods still do.
	float alignment = dot(ray, solar.xyz);
	float daylight = solar.w * (0.28 + 0.72 * smoothstep(-0.45, 0.75, alignment));
	float specular = solar.w * sky * smoothstep(0.994, 1.0, alignment);
	vec3 reflection = cool * daylight * (0.195 * sky + 0.033 * roof + 0.18 * glint);
	reflection += vec3(1.0, 0.94, 0.80) * (0.16 * specular);
	reflection += light_colour * (0.15 * strip + 0.038 * wash + 0.05 * glint);
	tint *= min(1.0, solar.w + 0.58 * light_colour.g);
	float base = 0.047 + 0.18 * rim + 0.18 * fresnel;
	float flux = max(reflection.r, max(reflection.g, reflection.b));
	vec3 colour = (base * tint + reflection) / (base + flux);
	ALBEDO = OUTPUT_IS_SRGB ? colour : colour * colour;
	ALPHA = min((base + flux) * UV.y, 0.29);
}
