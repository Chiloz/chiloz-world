shader_type spatial;
// The thin sheet of water that spills over an infinity pool's edge (villa_white.gd).
render_mode cull_disabled, shadows_disabled;

float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float s = n(vec2(UV.x * 70.0, UV.y * 2.0 - TIME * 2.2)) * 0.6 + n(vec2(UV.x * 150.0, UV.y * 4.0 - TIME * 3.4)) * 0.4;
	float streak = smoothstep(0.45, 0.85, s);
	float foam = smoothstep(0.86, 1.0, UV.y + s * 0.08);
	ALBEDO = mix(vec3(0.30, 0.66, 0.80), vec3(0.93, 0.98, 1.0), clamp(streak + foam, 0.0, 1.0));
	ALPHA = clamp(0.28 + streak * 0.5 + foam * 0.5, 0.0, 0.95);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
