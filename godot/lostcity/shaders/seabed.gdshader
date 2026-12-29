shader_type spatial;
#include "res://lostcity/shaders/sea.gdshaderinc"
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_m : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_m : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp; varying vec3 wn;
void vertex() { wp = VERTEX; wn = NORMAL; }
float line(float x, float w, float px) { return 1.0 - smoothstep(w, w + 0.05 + px, min(fract(x), 1.0 - fract(x))); }
void fragment() {
	vec3 n = normalize(wn), b = tri_w(n); float r = length(wp.xz), dist = length(VERTEX), px = dist * 0.0009;
	vec4 sm = texture(sand_m, wp.xz / 15.0), sb = texture(sand_m, wp.xz / 118.0).garb, st = tri(stone_m, wp / 13.0, b), s5 = tri(stone_m, wp / 4.0, b);
	// paved roads: rings run round, avenues run out from the palace
	float a = atan(wp.x, wp.z), k = round(a / (PI / 4.0)), al = r * cos(a - k * PI / 4.0), cr = r * sin(a - k * PI / 4.0);
	float w = k == 0.0 ? 15.5 : (mod(k, 2.0) == 0.0 ? 10.0 : 7.0);
	float ave = (1.0 - smoothstep(w - 0.4, w, abs(cr))) * step(60.0, al) * (k == 0.0 ? 1.0 : 1.0 - smoothstep(405.0, 420.0, al));
	float d = min(abs(r - 118.0) - 10.0, min(abs(r - 250.0) - 8.0, abs(r - 372.0) - 8.0)); float ring = max(1.0 - smoothstep(-0.4, 0.0, d), step(r, 106.0));
	vec2 q = ave > 0.5 ? vec2(cr / 2.6, al / 2.1) : vec2(a * max(floor(r / 2.6), 1.0) * 1.0, r / 2.6); q.x += 0.5 * mod(floor(q.y), 2.0);
	float road = max(ave, ring), fade = clamp(1.4 - dist / 210.0, 0.0, 1.0); float joint = max(line(q.x, 0.022, px), line(q.y, 0.022, px)) * road * fade;
	float id = fract(sin(dot(floor(q), vec2(41.3, 289.1))) * 43758.5);
	float curb = max(1.0 - smoothstep(0.25, 0.55, abs(abs(cr) - w + 0.9)), 0.0) * ave;
	float sandy = smoothstep(0.50, 0.74, sb.r * 0.62 + sm.r * 0.18 + id * 0.12 + 0.13); road *= 1.0 - sandy * 0.93;
	float rocky = smoothstep(0.80, 0.62, n.y);
	vec3 sand = mix(vec3(0.25, 0.23, 0.18), vec3(0.46, 0.42, 0.32), sm.r * 0.45 + sb.g * 0.6);
	vec3 pave = mix(vec3(0.20, 0.22, 0.21), vec3(0.44, 0.42, 0.35), st.r * 0.7 + id * 0.35) * (1.0 - 0.7 * joint) * (1.0 - 0.45 * s5.g); pave = mix(pave, vec3(0.45, 0.33, 0.12), curb * 0.65);
	pave = mix(pave, vec3(0.07, 0.15, 0.09), smoothstep(0.55, 0.8, st.b * 0.7 + joint * 0.35) * 0.7);
	vec3 rk = mix(vec3(0.10, 0.12, 0.12), vec3(0.30, 0.29, 0.25), st.r) * (1.0 - 0.5 * s5.g); rk = mix(rk, vec3(0.09, 0.17, 0.09), smoothstep(0.45, 0.8, st.b + n.y * 0.3) * 0.7);
	vec3 c = mix(mix(sand, pave, road), rk, rocky); ALBEDO = c;
	vec3 sn = texture(sand_n, wp.xz / 15.0).xyz * 2.0 - 1.0; vec3 nn = normalize(n + vec3(sn.x, 0.0, sn.y) * 0.55 * (1.0 - road) * (1.0 - rocky));
	nn = normalize(nn + (tri_n(stone_n, wp / 5.0, n, b, 0.5) - n) * max(road, rocky)); nn = normalize(nn + (tri_n(stone_n, wp / 31.0, n, b, 1.1) - n) * rocky);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz); ROUGHNESS = mix(0.96, 0.7, road); SPECULAR = 0.4;
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
