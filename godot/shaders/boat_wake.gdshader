shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Foam round a hull and the road of white water behind it (2026-12-24). COLOR.r: 0 at the hull / middle .. 1 at the outer edge,
// COLOR.g: 1 = the wake behind her, UV.y: metres behind the stern.
#include "res://shaders/atmos.gdshaderinc"
uniform float go = 0.0;          // 0 lying still .. 1 full speed
uniform float bend = 0.0;        // the wake curves the way she came (1/m)
uniform float len = 200.0;
varying vec3 wp;
varying vec3 k;
void vertex() {
	k = vec3(COLOR.r, COLOR.g, UV.y);
	VERTEX.x += COLOR.g * bend * UV.y * UV.y * 0.5;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float t = TIME;
	float n = atm_noise(wp.xz * 0.55 + vec2(t * 0.15, -t * 0.1)) * 0.6 + atm_noise(wp.xz * 1.7 - t * 0.3) * 0.4;
	float a;
	if (k.y > 0.5) {
		float far = clamp(k.z / len, 0.0, 1.0);
		float edge = smoothstep(0.55, 0.92, k.x) * (1.0 - smoothstep(0.92, 1.0, k.x));   // the two arms of the V
		float mid = 1.0 - smoothstep(0.12, 0.5, k.x);
		a = (mid * (1.0 - far) * 0.85 + edge * 0.7 * (1.0 - far * far)) * smoothstep(0.25 + far * 0.35, 0.75, n + 0.18 * (1.0 - far));
		a *= go;
	} else {
		a = (1.0 - k.x) * smoothstep(0.3 + 0.35 * k.x, 0.8, n + 0.25 * (1.0 - k.x)) * (0.35 + 0.65 * go);
	}
	float day = mix(0.10, 1.0, atm_sun_col.a);
	ALBEDO = vec3(0.90, 0.96, 0.98) * day;
	ALPHA = clamp(a, 0.0, 0.92);
}
