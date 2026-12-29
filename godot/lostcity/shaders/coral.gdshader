shader_type spatial;
#include "res://lostcity/shaders/sea.gdshaderinc"
uniform float tip = 0.0;
varying vec3 wp; varying vec3 lp; varying vec3 hue;
vec3 pal(float h) { return h < 0.2 ? vec3(0.85, 0.16, 0.13) : h < 0.4 ? vec3(0.92, 0.38, 0.08) : h < 0.56 ? vec3(0.78, 0.12, 0.46) : h < 0.74 ? vec3(0.36, 0.16, 0.66) : h < 0.88 ? vec3(0.08, 0.50, 0.50) : vec3(0.85, 0.66, 0.14); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; lp = VERTEX; vec3 o = MODEL_MATRIX[3].xyz; hue = pal(fract(sin(dot(floor(o.xz * 3.0), vec2(12.9, 78.2))) * 43758.5)); }
void fragment() {
	float ao = COLOR.r, polyp = sin(lp.x * 42.0) * sin(lp.y * 42.0) * sin(lp.z * 42.0), h = clamp(lp.y / 4.0, 0.0, 1.0), rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 c = hue * mix(0.45, 1.05, h) * (0.88 + 0.22 * polyp); c = mix(c, vec3(0.95, 0.88, 0.8), tip * 0.75);
	ALBEDO = c * mix(0.3, 1.0, ao); ROUGHNESS = 0.75; EMISSION = hue * (0.05 + rim * 0.35 + tip * 0.9); BACKLIGHT = hue * 0.3;
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 c = LIGHT_IS_DIRECTIONAL ? 0.42 + caustic(wp, TIME) : vec3(1.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c / PI;
	vec3 hv = normalize(LIGHT + VIEW); float a = ROUGHNESS * ROUGHNESS, nh = clamp(dot(NORMAL, hv), 0.0, 1.0); float d = nh * nh * (a * a - 1.0) + 1.0;
	SPECULAR_LIGHT += nl * ATTENUATION * LIGHT_COLOR * c * mix(vec3(0.04), ALBEDO, METALLIC) * a * a / (PI * d * d + 1e-4) * 0.25 * 1.0;
}
