shader_type spatial;
render_mode unshaded, fog_disabled;
// The showpiece's screen: the game's own picture, drifting slowly closer and back, with a soft light passing over it.
uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_black;
void fragment() {
	float t = 0.5 - 0.5 * cos(TIME * 0.22);
	vec2 uv = (UV - 0.5) * mix(1.0, 0.72, t) + 0.5;
	vec3 c = texture(tex, uv).rgb;
	float sweep = smoothstep(0.10, 0.0, abs(fract(TIME * 0.11) * 1.8 - 0.4 - (UV.x * 0.8 + UV.y * 0.2)));
	vec2 e = smoothstep(vec2(0.0), vec2(0.03), UV) * smoothstep(vec2(0.0), vec2(0.03), 1.0 - UV);
	ALBEDO = (c * 1.25 + vec3(0.10, 0.12, 0.2) * sweep + vec3(0.008, 0.012, 0.035)) * mix(0.5, 1.0, e.x * e.y);
}
