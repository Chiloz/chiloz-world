shader_type spatial;
// Ship windows (2026-12-24): a long dark glass band becomes cabins: frames, curtains, and at night a different set of lit rooms on
// every ship. Drawn in ship space, no textures.
uniform float night = 0.0;
uniform float seed = 1.0;
uniform vec2 cell = vec2(2.6, 2.87);
uniform float y0 = 0.0;
uniform float lit_share = 0.62;
varying vec3 op;
varying vec3 on;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() {
	op = VERTEX;
	on = NORMAL;
}
void fragment() {
	float u = abs(on.x) > 0.5 ? op.z : op.x;
	vec2 p = vec2(u / cell.x, (op.y - y0) / cell.y);
	vec2 id = floor(p);
	vec2 f = fract(p);
	float px = fwidth(p.x) + fwidth(p.y);
	float near = clamp(1.4 - px * 5.0, 0.0, 1.0);
	float fr = max(step(f.x, 0.035), step(0.965, f.x)) * near;
	float r = h2(id + seed);
	float r2 = h2(id * 1.7 + seed + 9.0);
	float curtain = step(f.x, 0.10 + 0.32 * r2) + step(0.90 - 0.30 * r, f.x);
	curtain = min(curtain, 1.0) * near;
	float lit = step(r, lit_share);
	vec3 warm = mix(vec3(1.0, 0.62, 0.28), vec3(1.0, 0.86, 0.62), r2);
	warm = mix(warm, vec3(0.45, 0.7, 1.0), step(0.94, r2));              // somebody watches TV
	ALBEDO = mix(mix(vec3(0.015, 0.03, 0.045), vec3(0.16, 0.13, 0.10), curtain * 0.8), vec3(0.45, 0.46, 0.47), fr);
	METALLIC = mix(0.55, 0.0, max(fr, curtain));
	ROUGHNESS = mix(0.06, 0.5, fr);
	EMISSION = warm * lit * night * (1.0 - fr) * mix(1.0, 0.45, curtain) * (0.55 + 0.6 * f.y) * 1.35;
}
