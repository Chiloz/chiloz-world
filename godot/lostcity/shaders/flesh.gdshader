shader_type spatial;
#include "res://lostcity/shaders/sea.gdshaderinc"
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_m : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float sucker = 0.0; uniform float whale = 0.0;
varying vec3 wp; varying vec3 lp; varying vec3 ln;
void vertex() {
	if (whale > 0.5) { float t = VERTEX.z / 46.0 + 0.45; float k = t * t; VERTEX.y += sin(TIME * 0.9 - t * 3.0) * 3.4 * k; if (abs(VERTEX.x) > 4.6 && t < 0.6) VERTEX.y += sin(TIME * 0.9 + 1.0) * (abs(VERTEX.x) - 4.6) * 0.22; }
	else { float g = clamp(VERTEX.y / 80.0, 0.0, 1.0); VERTEX.xz *= 1.0 + 0.02 * sin(TIME * 0.7 + VERTEX.y * 0.09) * g; }
	lp = VERTEX; ln = NORMAL; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(ln), b = tri_w(n); vec4 m = tri(stone_m, lp / 9.0, b), f = tri(stone_m, lp / 2.6, b); float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	vec3 c = mix(vec3(0.15, 0.022, 0.035), vec3(0.42, 0.085, 0.06), m.r); c = mix(c, vec3(0.055, 0.015, 0.05), smoothstep(0.52, 0.68, m.b)); c = mix(c, vec3(0.78, 0.50, 0.40), sucker);
	vec3 w = mix(vec3(0.045, 0.075, 0.10), vec3(0.10, 0.15, 0.18), m.r); w = mix(w, vec3(0.50, 0.55, 0.54), smoothstep(0.1, -0.75, n.y) * 0.8); w = mix(w, vec3(0.55, 0.58, 0.55), smoothstep(0.80, 0.95, f.b) * 0.5);
	ALBEDO = mix(c, w, whale) * (0.75 + 0.4 * f.r); ROUGHNESS = mix(0.32, 0.55, max(f.r, whale)); SPECULAR = 0.6;
	EMISSION = mix(vec3(0.5, 0.06, 0.09), vec3(0.05, 0.25, 0.3), whale) * rim * 0.22;
	vec3 nn = tri_n(stone_n, lp / 6.0, n, b, 0.55); NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nn, 0.0)).xyz) * (FRONT_FACING ? 1.0 : -1.0);
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
