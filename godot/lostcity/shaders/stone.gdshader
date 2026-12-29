shader_type spatial;
#include "res://lostcity/shaders/sea.gdshaderinc"
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_m : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.95, 0.89, 0.74);
uniform vec3 tint2 : source_color = vec3(0.60, 0.61, 0.53);
uniform float metal = 0.0;
uniform float rough = 0.82;
uniform float growth = 1.0;
uniform float blocks = 1.0;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec3 n = normalize(wn), b = tri_w(n); float ao = COLOR.r;
	vec4 m = tri(stone_m, wp / 5.2, b), big = tri(stone_m, wp / 47.0 + 0.37, b);
	vec3 nn = tri_n(stone_n, wp / 5.2, n, b, 0.42); nn = normalize(nn + tri_n(stone_n, wp / 1.4, n, b, 0.22) - n);
	float dist = length(VERTEX);
	// stone courses with staggered joints, only on walls
	float wall = blocks * smoothstep(0.75, 0.35, abs(n.y)); float cy = wp.y / 1.55, row = floor(cy);
	float u = (abs(n.x) > abs(n.z) ? wp.z : wp.x) / 2.9 + fract(row * 0.5) ; vec2 f = vec2(fract(u), fract(cy)); vec2 e = min(f, 1.0 - f) * vec2(2.9, 1.55);
	float px = dist * 0.0012; float joint = (1.0 - smoothstep(0.015, 0.05 + px, min(e.x, e.y))) * wall * clamp(1.6 - dist / 130.0, 0.0, 1.0);
	float id = fract(sin(dot(vec2(floor(u), row), vec2(12.99, 78.23))) * 43758.5);
	vec3 c = mix(tint2, tint, clamp(m.r * 0.75 + big.r * 0.55 - 0.12, 0.0, 1.0)) * mix(1.0, 0.86 + 0.26 * id, wall);
	c *= 1.0 - 0.55 * m.g; c *= 1.0 - 0.6 * joint;
	// rain of silt and streaks under ledges, algae on everything that faces up or hides in a corner
	float streak = texture(stone_m, vec2((wp.x + wp.z) / 6.0, wp.y / 85.0)).b; c *= mix(1.0, 0.62 + 0.55 * streak, wall * (1.0 - metal * 0.6));
	float g = growth * smoothstep(0.54, 0.90, big.b * 0.62 + m.b * 0.4 + 0.42 * clamp(nn.y, 0.0, 1.0) + 0.35 * (1.0 - ao) - 0.16 + 0.14 * exp(-max(wp.y - 2.0, 0.0) / 9.0));
	vec3 alg = mix(vec3(0.07, 0.19, 0.12), vec3(0.27, 0.34, 0.13), m.r); alg = mix(alg, vec3(0.30, 0.10, 0.17), smoothstep(0.72, 0.9, big.r) * 0.75);
	c = mix(c, alg, g * mix(0.86, 0.6, metal)); 
	ALBEDO = c * mix(0.35, 1.0, ao); AO = ao; AO_LIGHT_AFFECT = 0.35;
	METALLIC = metal * (1.0 - g); ROUGHNESS = mix(clamp(rough + 0.25 * (m.r - 0.5), 0.12, 1.0), 0.95, g);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
