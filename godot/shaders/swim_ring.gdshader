// Play-test 1, bug 10: what swimming leaves on the water (scripts/atmos/swimfx.gd). One MultiMesh, three kinds,
// chosen per instance by INSTANCE_CUSTOM.g:
//   0 = ripple ring (strokes, landing, climbing out): a thin ring that grows and fades
//   1 = wake foam: a soft broken patch of white that spreads behind you and fades over a few seconds
//   2 = splash crown ring: a bright thick ring of churned water where you landed
// INSTANCE_CUSTOM.r = start time, .b = size (m).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform float now = 0.0;

varying float v_age;
varying float v_kind;
varying float v_seed;

void vertex() {
	v_age = now - INSTANCE_CUSTOM.r;
	v_kind = INSTANCE_CUSTOM.g;
	v_seed = fract(INSTANCE_CUSTOM.r * 7.31);
	float size = INSTANCE_CUSTOM.b;
	float life = v_kind > 0.5 && v_kind < 1.5 ? 3.2 : (v_kind > 1.5 ? 1.6 : 1.4);
	float s;
	if (v_kind < 0.5) s = size * (0.25 + v_age * 1.1);
	else if (v_kind < 1.5) s = size * (0.6 + v_age * 0.35);
	else s = size * (0.5 + v_age * 1.6);
	VERTEX = vec3(VERTEX.x * s, 0.0, VERTEX.y * s);
	if (v_age < 0.0 || v_age > life) VERTEX = vec3(0.0, -1000.0, 0.0);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float r = length(c);
	float day = atm_sun_col.a;
	vec3 col = mix(vec3(0.22, 0.26, 0.32), vec3(0.92, 0.95, 0.98), day * 0.9 + 0.1);
	float a;
	if (v_kind < 0.5) {
		a = smoothstep(0.07, 0.0, abs(r - 0.82)) * (1.0 - v_age / 1.4) * 0.5;
		a += smoothstep(0.05, 0.0, abs(r - 0.55)) * (1.0 - v_age / 1.0) * 0.25 * step(v_age, 1.0);
	} else if (v_kind < 1.5) {
		float n = atm_noise(c * 3.2 + v_seed * 17.0 + vec2(now * 0.15, 0.0));
		float n2 = atm_noise(c * 7.0 - v_seed * 5.0);
		a = smoothstep(0.45, 0.75, n * 0.7 + n2 * 0.3) * smoothstep(1.0, 0.35, r) * (1.0 - v_age / 3.2) * 0.7;
	} else {
		float n = atm_noise(vec2(atan(c.y, c.x) * 3.0 + v_seed * 9.0, r * 4.0));
		a = smoothstep(0.16, 0.0, abs(r - 0.7)) * (0.55 + 0.45 * n) * (1.0 - v_age / 1.6) * 0.85;
		a += smoothstep(0.6, 0.0, r) * (1.0 - smoothstep(0.0, 0.5, v_age)) * 0.7;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
