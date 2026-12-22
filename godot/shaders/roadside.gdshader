shader_type spatial;
// What lies beside the tarmac (scripts/world/roadnet.gd): stone paving, kerb stones, the red shoulder of a country road.
// UV in metres (x away from the road, y along it). COLOR.g = 1: yellow blister paving at a crossing.
// COLOR.a < 1: the shoulder runs out into the grass in an uneven line.
render_mode cull_disabled;

uniform sampler2D tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 2.0;
uniform float bump = 1.0;
uniform vec3 tactile_col : source_color = vec3(0.86, 0.60, 0.16);
uniform bool ragged = false;
uniform float wet = 0.0;
varying vec3 wpos;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = UV / tile;
	vec3 c = texture(tex_a, uv).rgb;
	c *= 0.84 + 0.26 * vnoise(wpos.xz * 0.23) + 0.08 * vnoise(wpos.xz * 1.9);
	float k = 0.0;
	if (COLOR.g > 0.5) {                                              // blister paving
		vec2 q = fract(UV / 0.1) - 0.5;
		float px = fwidth(UV.x) / 0.1;
		float dome = smoothstep(0.33, 0.24, length(q)) * clamp(1.5 - px, 0.0, 1.0);
		vec2 g = abs(fract(UV / 0.4) - 0.5);
		c = tactile_col * (0.74 + 0.2 * dome + 0.12 * vnoise(wpos.xz * 7.0)) * (1.0 - 0.4 * smoothstep(0.475, 0.495, max(g.x, g.y)));
		k = 1.0;
	}
	if (ragged) {
		float edge = COLOR.a + (vnoise(wpos.xz * 1.6) - 0.5) * 0.75 + (vnoise(wpos.xz * 7.0) - 0.5) * 0.35;
		if (edge < 0.36) discard;
		c *= mix(0.72, 1.0, smoothstep(0.36, 0.62, edge));
	}
	ALBEDO = c * (1.0 - wet * 0.35);
	ROUGHNESS = mix(0.92, 0.38, wet);
	SPECULAR = wet * 0.5;
	NORMAL_MAP = texture(tex_n, uv).rgb;
	NORMAL_MAP_DEPTH = bump * (1.0 - k);
}
