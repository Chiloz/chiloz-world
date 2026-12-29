shader_type spatial;
render_mode cull_disabled;
#include "res://lostcity/shaders/sea.gdshaderinc"
// Tripo models: 1 unit tall, looking along +X. The body is moved here, no skeleton needed. kind 0 = mermaid, 1 = kraken, 3 = Mfinshi (upright: only arms' ends and legs, which are tentacles, move), 2 = on its feet (breathes, no more until it has a skeleton)
uniform sampler2D albedo_t : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_t : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_t : filter_linear_mipmap_anisotropic;
uniform float kind = 0.0;
uniform float light_up = 1.35;
instance uniform float phase = 0.0;
instance uniform float speed = 1.0;
varying vec3 wp;
vec3 move(vec3 p, float t) {
	if (kind < 0.5) {
		float d = clamp((0.05 - p.y) / 0.55, 0.0, 1.0);                       // hips to fin
		p.x += sin(t * 3.0 - d * 3.6) * 0.105 * d * d + sin(t * 3.0) * 0.008;
		p.y += cos(t * 3.0 - d * 3.6) * 0.018 * d;
		float hair = smoothstep(-0.03, -0.20, p.x) * smoothstep(-0.12, 0.05, p.y);
		p.z += sin(t * 1.5 + p.y * 9.0) * 0.022 * hair; p.x += sin(t * 1.1 + p.y * 7.0) * 0.018 * hair;
		float arm = smoothstep(0.10, 0.20, abs(p.z)) * smoothstep(-0.05, 0.02, p.y) * smoothstep(-0.10, 0.0, p.x);
		p.x += sin(t * 1.5 + sign(p.z)) * 0.030 * arm; p.y += cos(t * 1.5 + sign(p.z)) * 0.012 * arm;
	} else if (kind > 2.5) {
		float r = length(p.xz), a = atan(p.z, p.x), k = smoothstep(-0.02, -0.30, p.y) * smoothstep(0.08, 0.40, r);
		p.xz += vec2(-sin(a), cos(a)) * sin(t * 0.7 + p.y * 9.0 + a * 2.0) * 0.022 * k; p.y += max(0.0, sin(t * 0.55 + a * 3.0)) * 0.020 * k * smoothstep(0.25, 0.42, r);
		float beard = smoothstep(0.17, 0.24, p.x) * smoothstep(0.38, 0.24, p.y) * smoothstep(0.08, 0.14, p.y); p.x += sin(t * 1.1 + p.z * 30.0) * 0.010 * beard; p.z += sin(t * 0.9 + p.y * 14.0) * 0.008 * beard;
		p.xz *= 1.0 + 0.016 * sin(t * 0.8) * smoothstep(0.0, 0.2, p.y) * smoothstep(0.42, 0.30, p.y);      // the chest breathes
	} else if (kind > 1.5) {
		float up = smoothstep(-0.35, 0.35, p.y); p.xz *= 1.0 + 0.010 * sin(t * 1.3) * up; p.x += sin(t * 0.65) * 0.006 * up;
	} else {
		float r = length(p.xz + vec2(0.05, 0.0)), k = smoothstep(0.16, 0.50, r) * smoothstep(0.42, 0.10, p.y), a = atan(p.z, p.x);
		p.y += sin(t * 0.9 - r * 9.0 + a * 2.0) * 0.050 * k; p.xz += vec2(-sin(a), cos(a)) * sin(t * 0.7 - r * 7.0 + a * 3.0) * 0.040 * k;
		float br = smoothstep(0.0, 0.3, p.y) * smoothstep(0.1, -0.2, p.x); p *= 1.0 + 0.022 * sin(t * 0.8) * br;      // the head breathes
	}
	return p;
}
void vertex() {
	float t = TIME * speed + phase; vec3 p = VERTEX, n = NORMAL, a = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), b = cross(n, a);
	VERTEX = move(p, t); vec3 m = cross(move(p + a * 0.004, t) - VERTEX, move(p + b * 0.004, t) - VERTEX);
	if (length(m) > 1e-9) { NORMAL = normalize(m) * (dot(m, n) < 0.0 ? -1.0 : 1.0); }
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 c = texture(albedo_t, UV).rgb, o = texture(orm_t, UV).rgb; float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	ALBEDO = c * light_up; ROUGHNESS = clamp(o.g, 0.25, 1.0); METALLIC = o.b * 0.7; NORMAL_MAP = texture(normal_t, UV).rgb;
	float eye = (kind > 0.5 && kind < 1.5) || kind > 2.5 ? smoothstep(0.30, 0.55, c.r - c.b) * smoothstep(0.18, 0.38, c.g) : 0.0;
	EMISSION = vec3(0.10, 0.45, 0.55) * rim * 0.22 + (kind < 0.5 ? c * 0.22 : vec3(0.0)) + c * vec3(1.0, 0.75, 0.35) * eye * 3.2;
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
