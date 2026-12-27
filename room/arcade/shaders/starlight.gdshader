shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
// Star light turning slowly over the floor around the showpiece, as if the orrery were a projector.
uniform vec2 size = vec2(8.8, 7.0);
uniform vec2 middle = vec2(0.5, 0.614);
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
void fragment() {
	vec2 p = (UV - middle) * size; float r = length(p); float a = atan(p.y, p.x); vec3 c = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		float turn = TIME * (k == 0 ? 0.05 : -0.035); mat2 m = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		vec2 q = m * p * (k == 0 ? 1.7 : 2.6); vec2 cell = floor(q); vec2 f = fract(q) - 0.5; float h = hash(cell + float(k) * 17.0);
		f -= (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.5; vec2 d = abs(f);
		float star = smoothstep(0.30, 0.0, d.x + d.y + 5.0 * d.x * d.y * 4.0) * step(0.55, h);
		c += star * mix(vec3(1.0, 0.78, 0.42), vec3(0.45, 0.85, 1.0), step(0.78, h)) * (0.65 + 0.35 * sin(TIME * 2.0 + h * 40.0));
	}
	float ring = smoothstep(0.035, 0.0, abs(r - 2.75)) + smoothstep(0.02, 0.0, abs(r - 2.9)) * 0.6;
	c += ring * mix(vec3(1.0, 0.3, 0.85), vec3(0.2, 0.9, 1.0), 0.5 + 0.5 * sin(a * 2.0 + TIME * 0.6)) * 0.8;
	c += vec3(0.30, 0.20, 0.09) * smoothstep(3.6, 1.0, r) * 0.55;
	float edge = smoothstep(4.3, 3.2, r);
	ALBEDO = c * edge;
}
