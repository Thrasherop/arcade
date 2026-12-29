shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec2 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
vec2 h2(vec2 p) { p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))); return fract(sin(p) * 43758.5453); }
void fragment() {
	vec3 col = vec3(0.075, 0.04, 0.17);
	vec3 glow = vec3(0.0);
	for (int l = 0; l < 2; l++) {
		vec2 g = w * (l == 0 ? 1.15 : 2.1) + float(l) * 7.3;
		vec2 id = floor(g), f = fract(g) - 0.5, r = h2(id), r2 = h2(id + 41.0);
		f -= (r - 0.5) * 0.4;
		float a = r2.x * 6.283; f = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * f;
		float d; float k = r2.y;
		if (k < 0.3) d = abs(length(f) - 0.17) - 0.022;
		else if (k < 0.6) d = max(abs(f.y + 0.05 * sin(f.x * 30.0)) - 0.022, abs(f.x) - 0.26);
		else if (k < 0.8) { vec2 q = abs(f); d = abs(max(q.x * 0.866 + f.y * 0.5, -f.y) - 0.12) - 0.018; }
		else d = length(f) - 0.05;
		float m = smoothstep(0.012, -0.004, d);
		vec3 c = r.x < 0.33 ? vec3(1.0, 0.15, 0.65) : r.x < 0.66 ? vec3(0.1, 0.75, 0.9) : vec3(1.0, 0.65, 0.12);
		col = mix(col, c * 0.55, m); glow += c * m * 0.17;
	}
	ALBEDO = col; EMISSION = glow + vec3(0.012, 0.006, 0.03); ROUGHNESS = 1.0;
}
