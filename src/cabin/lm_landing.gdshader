// The printed card is readable by incident light with PANEL off.
// Coloured annunciators have their own drive, independent of PANEL.
shader_type spatial;
uniform sampler2D scale_map : source_color, filter_linear, repeat_disable;
uniform vec4 ink : source_color;

void fragment() {
	vec3 card = texture(scale_map, UV).rgb;
	float chroma = max(max(card.r, card.g), card.b) - min(min(card.r, card.g), card.b);
	float lamp = smoothstep(0.13, 0.26, chroma) * smoothstep(0.45, 0.7, max(max(card.r, card.g), card.b));
	float lit = max(lamp, smoothstep(0.0, 0.15, ink.r));
	ALBEDO = card * (1.0 - lit);
	EMISSION = card * mix(ink.rgb, vec3(1.0), lamp);
	SPECULAR = 0.10;
	ROUGHNESS = 0.61;
}
