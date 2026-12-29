shader_type spatial;
render_mode cull_disabled;
#include "res://lostcity/shaders/sea.gdshaderinc"
varying vec3 wp; varying float h;
void vertex() { vec3 o = MODEL_MATRIX[3].xyz; h = VERTEX.y / 23.0; float p = dot(o.xz, vec2(0.05, 0.07)); VERTEX.x += (sin(TIME * 0.55 + p + h * 3.2) * 2.4 + 1.6) * h * h; VERTEX.z += cos(TIME * 0.43 + p + h * 2.6) * 1.7 * h * h; wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { if (!FRONT_FACING) NORMAL = -NORMAL; ALBEDO = mix(vec3(0.05, 0.10, 0.03), vec3(0.36, 0.34, 0.06), h); ROUGHNESS = 0.5; EMISSION = vec3(0.10, 0.16, 0.03) * h * h * 0.35; }
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
