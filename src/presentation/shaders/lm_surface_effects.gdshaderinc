// Light and particle footprints in body metres. The LM shadow is
// independent of the camera's short-range cabin shadow map.
uniform vec3 lm_centre;
uniform vec3 lm_pad_up;
uniform vec4 lm_pad_offsets;
uniform mat3 lm_grid_to_body;
uniform vec4 lm_light;
uniform vec4 lm_plume;
uniform bool lm_staged;
uniform vec3 lm_parked;
uniform mat3 lm_parked_axes;
uniform vec4 lm_parked_light;

float lm_segment(vec3 p, vec3 a, vec3 b, vec3 sun) {
	// Closest approach to a member projected normal to the Sun.
	vec3 ab = b - a;
	vec3 ap = p - a;
	ab -= sun * dot(sun, ab);
	ap -= sun * dot(sun, ap);
	float u = clamp(dot(ab, ap) / max(0.0001, dot(ab, ab)), 0.0, 1.0);
	return length(ap - ab * u);
}

float lm_occlusion(vec3 p, vec3 sun, float pad_drop, bool ascent, bool descent) {
	float path = -dot(p, sun);
	float blur = max(0.032, 0.00465 * path);
	if (path < -6.2 || length(p + sun * path) > 6.2 + blur) {
		return 0.0;
	}
	// Central descent-stage skirt, crew pressure shell, aft bay and tunnel.
	float d = 1e5;
	if (descent) {
		d = lm_segment(p, vec3(-1.32,0,0), vec3(-0.29,0,0), sun) - 1.72;
	}
	if (ascent) {
		d = min(d, lm_segment(p, vec3(1.23,0,-1.2), vec3(1.23,0,1.34), sun) - 1.19);
		d = min(d, lm_segment(p, vec3(2.05,0,0), vec3(3.03,0,0), sun) - 0.53);
		d = min(d, lm_segment(p, vec3(0.6,-1.28,0), vec3(0.6,1.28,0), sun) - 0.74);
	}
	for (int i = 0; i < 4; i++) {
		vec2 axis = i == 0 ? vec2(0,1) : (i == 1 ? vec2(-1,0) : (i == 2 ? vec2(0,-1) : vec2(1,0)));
		if (ascent) {
			vec3 tank = vec3(1.34, axis * 1.30);
			d = min(d, lm_segment(p, tank - vec3(0.55,0,0), tank + vec3(0.51,0,0), sun) - 0.72);
		}
		if (!descent) { continue; }
		vec2 tip = axis * 4.25;
		vec3 pad = vec3((lm_pad_offsets[i] - pad_drop - dot(lm_pad_up.yz, tip)) / lm_pad_up.x, tip);
		vec3 knee = pad + vec3(0.195, 0, 0);
		d = min(d, lm_segment(p, vec3(0,axis*2.13), knee, sun) - 0.115);
		d = min(d, lm_segment(p, vec3(-1.48,axis*2.07), knee, sun) - 0.064);
		// The shallow dish casts a much thinner shadow than a sphere.
		vec3 rim = p - pad - 0.065 * lm_pad_up;
		vec3 ray = sun + lm_pad_up * (5.0 * dot(sun, lm_pad_up));
		rim += lm_pad_up * (5.0 * dot(rim, lm_pad_up));
		d = min(d, (length(cross(rim, normalize(ray))) - 0.46) * 0.5);
	}
	return 1.0 - smoothstep(-blur, blur, d);
}

vec3 lm_surface_effects(vec3 colour, vec3 local_m) {
	if (lm_light.w <= 0.0 && lm_plume.x <= 0.0) {
		return colour;
	}
	vec3 p = lm_grid_to_body * (local_m - lm_centre);
	float shade = lm_light.w * lm_occlusion(p, lm_light.xyz, lm_plume.w, true, !lm_staged);
	if (lm_staged && (lm_parked_light.w > 0.0 || lm_plume.x > 0.0)) {
		p = lm_parked_axes * (local_m - lm_parked);
		shade = max(shade, lm_parked_light.w * lm_occlusion(p, lm_parked_light.xyz, lm_plume.w, false, true));
	}
	colour *= 1.0 - (OUTPUT_IS_SRGB ? 0.84 : 0.97) * shade;
	// Low-angle ejecta in vacuum. The nearest sheet starts outside
	// the exhaust core. Particles stream radially along the soil.
	if (lm_plume.x > 0.0) {
		float r = length(p.yz);
		float width = (lm_staged ? 2.1 : 1.0) + 0.06 * lm_plume.z;
		float spread = smoothstep(width, width + 4.5, r) * (1.0 - smoothstep(26.0, 96.0, r));
		if (spread > 0.0) {
			vec2 unit = p.yz / max(r, 0.1);
			float time_s = lm_plume.y;
			float front = r * 0.30 - time_s * 5.6;
			float rays = vnoise(vec3(unit * 43.0, front * 0.16));
			float streams = vnoise(vec3(unit * 125.0, front));
			float grain = vnoise(vec3(unit * 370.0, front * 1.79));
			float density = clamp(0.04 + rays * 0.48 + streams * 0.37 + grain * 0.27, 0.0, 0.94);
			float sunlit = lm_light.w * (1.0 - 0.60 * shade);
			vec3 veil = mix(vec3(0.028), vec3(0.59,0.58,0.56), sunlit);
			if (!OUTPUT_IS_SRGB) { veil *= veil; }
			colour = mix(colour, veil, spread * lm_plume.x * density);
		}
	}
	return colour;
}
