shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// The pool on Kopala Queen's top deck: clear turquoise with moving light, sloshing a little with the ship (2026-12-24).
uniform float night = 0.0;
varying vec3 op;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 r2(vec2 p) { return vec2(h2(p), h2(p + 17.3)); }
float cell(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	float a = 8.0, b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		vec2 o = 0.5 + 0.5 * sin(TIME * 0.9 + 6.28 * r2(i + g));
		float d = length(g + o - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void vertex() {
	op = VERTEX;
	VERTEX.y += sin(TIME * 0.6 + VERTEX.x * 0.35) * 0.03;
}
void fragment() {
	float c = 1.0 - smoothstep(0.0, 0.16, cell(op.xz * 0.9));
	float c2 = 1.0 - smoothstep(0.0, 0.2, cell(op.xz * 0.55 + 9.0));
	ALBEDO = mix(vec3(0.03, 0.42, 0.55), vec3(0.55, 0.95, 1.0), clamp(c * 0.45 + c2 * 0.25, 0.0, 1.0));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(sin(op.x * 5.0 + TIME * 1.7) * 0.05, 0.0, cos(op.z * 4.3 - TIME * 1.4) * 0.05, 0.0)).xyz);
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
	EMISSION = ALBEDO * (0.10 + 0.55 * night);
	ALPHA = 0.62;
}
