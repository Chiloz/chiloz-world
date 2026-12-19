shader_type spatial;
// Samfya Pier: weathered wooden planks, drawn in the shader (no texture to download).
// Boards run across the pier (along local X of the box UVs given by world position), with gaps, grain and wear.

uniform vec3 wood_a : source_color = vec3(0.46, 0.33, 0.21);
uniform vec3 wood_b : source_color = vec3(0.33, 0.23, 0.15);
uniform float board = 0.28;          // board width (m)
uniform int along_z = 0;             // 1: boards are laid across Z instead of X

varying vec3 wp;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = along_z == 1 ? wp.zx : wp.xz;
	p.y += wp.y * 0.7;                       // posts and sides get boards too
	float row = floor(p.x / board);
	float f = fract(p.x / board);
	float seed = hash(vec2(row, 3.1));
	float grain = vnoise(vec2(p.x * 9.0, p.y * 0.9 + seed * 40.0)) * 0.6 + vnoise(vec2(p.x * 30.0, p.y * 3.0)) * 0.4;
	vec3 c = mix(wood_b, wood_a, grain * 0.7 + seed * 0.3);
	float gap = smoothstep(0.0, 0.05, f) * smoothstep(1.0, 0.95, f);
	float joint = step(0.02, fract(p.y / (2.4 + seed * 1.5) + seed));       // board ends
	c *= mix(0.35, 1.0, gap * joint);
	c *= 0.85 + 0.25 * vnoise(p * 0.4);       // sun-bleached patches
	ALBEDO = c;
	ROUGHNESS = 0.85 - 0.2 * (1.0 - gap);
	SPECULAR = 0.25;
}
