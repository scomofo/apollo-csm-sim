// CM sphere markings follow the same local directions as the inside-view
// attitude transformation. Stroke widths and colours are visual estimates.
shader_type spatial;
uniform vec4 integral_ink : source_color = vec4(0.0);
varying vec3 ball_direction;

void vertex() {
	ball_direction = VERTEX;
}

float interval(float position, float period) {
	return abs(mod(position + period * 0.5, period) - period * 0.5);
}

float stroke(float distance_from_line, float half_width, float pixel) {
	return 1.0 - smoothstep(half_width - pixel, half_width + pixel, distance_from_line);
}

void fragment() {
	vec3 p = normalize(ball_direction);
	float pitch = degrees(asin(clamp(p.y, -1.0, 1.0)));
	float yaw = degrees(atan(p.x, p.z));
	float latitude_scale = max(0.02, length(p.xz));
	float pixel = clamp(length(fwidth(p)) * 30.0, 0.08, 2.2);
	float parallel = interval(pitch, 30.0);
	float meridian = interval(yaw, 30.0) * latitude_scale;
	float longitude_ink = stroke(meridian, 0.44, pixel);
	float latitude_ink = stroke(parallel, 0.54, pixel);
	float y_tick = stroke(interval(pitch, 5.0), 0.38, pixel);
	float x_tick = stroke(interval(yaw, 5.0) * latitude_scale, 0.32, pixel);
	float pitch_marks = y_tick * stroke(meridian, interval(pitch, 10.0) < 2.5 ? 3.7 : 1.9, pixel);
	float yaw_marks = x_tick * stroke(parallel, interval(yaw, 10.0) < 2.5 ? 3.7 : 1.9, pixel);
	float marks = max(max(longitude_ink, latitude_ink), max(pitch_marks, yaw_marks));
	vec3 ivory = vec3(0.79, 0.76, 0.67);
	vec3 black = vec3(0.017, 0.021, 0.024);
	vec3 base = p.y >= 0.0 ? ivory : black;
	vec3 ink = p.y >= 0.0 ? black : ivory;
	// Keep the meridians distinct where they converge at each pole.
	float pole = smoothstep(74.0 - pixel, 74.0 + pixel, abs(pitch));
	base = mix(base, vec3(0.48, 0.041, 0.023), pole);
	marks = mix(marks, stroke(abs(abs(pitch) - 75.0), 0.6, pixel), pole);
	ALBEDO = mix(base, ink, marks);
	// Internal wash through the dial. Preserve the contrast of the two
	// hemispheres by reflecting the wash with the painted ball colour.
	EMISSION = ALBEDO * integral_ink.rgb * (OUTPUT_IS_SRGB ? 0.70 : 0.42);
	ROUGHNESS = 0.52;
}
