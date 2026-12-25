// A footprint in the snow (2026-12-25, scripts/world/xmas.gd): a pressed hollow, blue in the shade, with a bright rim of pushed-up snow.
// INSTANCE_CUSTOM: time it was made, 1 = a bunny's paw (0 = a penguin's webbed foot), left/right
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled, shadows_disabled;
uniform float now = 0.0;
uniform float life = 240.0;
varying flat vec3 c;
void vertex() {
	c = INSTANCE_CUSTOM.xyz;
	if (now - c.x > life) VERTEX = vec3(0.0, -2000.0, 0.0);
}
float seg(vec2 p, vec2 a, vec2 b, float ra, float rb) {
	vec2 q = p - a, d = b - a;
	float h = clamp(dot(q, d) / dot(d, d), 0.0, 1.0);
	return length(q - d * h) - mix(ra, rb, h);
}
float foot(vec2 p) {                                    // signed distance, toes toward +y
	if (c.y > 0.5) {
		float d = length((p + vec2(0.0, 0.05)) * vec2(1.25, 0.72)) - 0.17;
		for (int i = 0; i < 3; i++) { float x = (float(i) - 1.0) * 0.105; d = min(d, length(p - vec2(x, 0.24 - abs(x) * 0.5)) - 0.052); }
		return d;
	}
	float d = seg(p, vec2(0.0, -0.2), vec2(0.0, 0.27), 0.075, 0.035);
	d = min(d, seg(p, vec2(0.0, -0.17), vec2(0.19, 0.2), 0.07, 0.035));
	d = min(d, seg(p, vec2(0.0, -0.17), vec2(-0.19, 0.2), 0.07, 0.035));
	float web = max(abs(p.x) - 0.09 - (p.y + 0.15) * 0.42, max(p.y - 0.15, -p.y - 0.15));
	return min(d, web);
}
void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y);
	float d = foot(p);
	float hollow = 1.0 - smoothstep(-0.035, 0.012, d);
	float rim = smoothstep(0.0, 0.03, d) * (1.0 - smoothstep(0.03, 0.085, d));
	float wall = smoothstep(-0.06, -0.01, d) * hollow;    // the steep edge is darkest
	float fade = 1.0 - smoothstep(life * 0.6, life, now - c.x);
	vec3 inside = mix(vec3(0.42, 0.53, 0.74), vec3(0.24, 0.34, 0.58), wall);
	ALBEDO = mix(vec3(1.0), inside, step(d, 0.012));
	ROUGHNESS = 1.0;
	ALPHA = clamp(hollow * 0.92 + rim * 0.85, 0.0, 1.0) * fade;
}
