shader_type spatial;
// Ship decks (2026-12-24), drawn in ship space: kind 0 = teak planks with black caulking and a wash of salt and sun,
// kind 1 = painted steel with a non-slip grain, kind 2 = the saloon's woven carpet.
uniform int kind = 0;
uniform vec3 a : source_color = vec3(0.66, 0.46, 0.28);
uniform vec3 b : source_color = vec3(0.52, 0.34, 0.20);
uniform vec3 c : source_color = vec3(0.85, 0.62, 0.25);
varying vec3 op;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), u.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), u.x), u.y);
}
void vertex() { op = VERTEX; }
void fragment() {
	vec2 p = op.xz;
	float px = max(fwidth(p.x), fwidth(p.y));
	vec3 col;
	float ro = 0.6;
	if (kind == 0) {
		float w = 0.19;
		float row = floor(p.x / w);
		float f = abs(fract(p.x / w) - 0.5) * 2.0;
		float s = h2(vec2(row, 3.7));
		float z = p.y / 3.6 + s * 7.0;
		float s2 = h2(vec2(row, floor(z)));
		float see = clamp(1.0 - px / w * 1.6, 0.0, 1.0);
		float grain = vn(vec2(p.x * 38.0, p.y * 1.6 + s2 * 30.0));
		col = mix(b, a, mix(0.5, s2 * 0.75 + grain * 0.25, see));
		float line = max(smoothstep(0.86, 0.94, f), 1.0 - smoothstep(0.0, 0.006, abs(fract(z) - 0.5) - 0.0));
		col = mix(col, vec3(0.05, 0.045, 0.04), line * see * 0.85);
		col *= mix(0.94, 1.0, see) * (0.88 + 0.24 * vn(p * 0.23));
		col = mix(col, vec3(0.74, 0.66, 0.55), 0.22 * smoothstep(0.55, 0.9, vn(p * 0.11 + 5.0)));
		ro = 0.52 + 0.25 * grain;
	} else if (kind == 1) {
		float g = vn(p * 42.0) * clamp(1.0 - px * 20.0, 0.0, 1.0);
		col = a * (0.90 + 0.16 * vn(p * 0.3)) * (0.94 + 0.12 * g);
		vec2 q = abs(fract(p / vec2(3.0, 6.0)) - 0.5);
		float seam = max(1.0 - smoothstep(0.0, 0.006, q.x), 1.0 - smoothstep(0.0, 0.003, q.y)) * clamp(1.0 - px * 8.0, 0.0, 1.0);
		col *= 1.0 - 0.22 * seam;
		ro = 0.75;
	} else {
		vec2 q = p / 1.5;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		float d = abs(f.x) + abs(f.y);
		float r = length(f);
		float see = clamp(1.0 - px * 2.2, 0.0, 1.0);
		col = a;
		col = mix(col, b, step(d, 0.42) * see);
		col = mix(col, c, (step(abs(d - 0.42), 0.022) + step(abs(r - 0.16), 0.018) + step(r, 0.05)) * see);
		vec2 k = abs(f) - 0.5;
		col = mix(col, c, step(length(k), 0.085) * see);
		float bx = 8.4 - abs(p.x);                                       // a border along the walls
		col = mix(col, b * 0.7, step(bx, 0.55));
		col = mix(col, c, step(abs(bx - 0.42), 0.04) + step(abs(bx - 0.18), 0.02));
		col *= 0.9 + 0.2 * h2(floor(p * 60.0)) * clamp(1.0 - px * 60.0, 0.0, 1.0);
		ro = 1.0;
	}
	ALBEDO = col;
	ROUGHNESS = ro;
	SPECULAR = 0.3;
}
