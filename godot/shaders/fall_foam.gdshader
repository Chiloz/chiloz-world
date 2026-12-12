// Play-test 1, bug 1: the churning foam where the waterfall lands - a white boil in the middle, broken foam that
// drifts outward in rings and fades by the edge of the 16 m plane (scripts/atmos/waterfall.gd).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

void fragment() {
	vec2 p = (UV - 0.5) * 16.0;                  // metres from the plunge
	float r = length(p);
	float a = atan(p.y, p.x);
	// foam carried outward: noise in (angle, radius - time)
	float out1 = atm_noise(vec2(a * 4.0, r * 0.9 - TIME * 1.6));
	float out2 = atm_noise(vec2(a * 9.0 + 5.0, r * 2.2 - TIME * 2.4));
	float bubbles = atm_noise(p * 3.0 + vec2(TIME * 0.7, -TIME * 0.5));
	float boil = 1.0 - smoothstep(1.5, 4.5, r);
	float rings = smoothstep(0.32, 0.62, out1 * 0.65 + out2 * 0.35) * (1.0 - smoothstep(3.5, 7.5, r));
	float lace = smoothstep(0.5, 0.7, bubbles) * (1.0 - smoothstep(4.0, 7.8, r)) * 0.5;
	float foam = clamp(boil * (0.7 + 0.3 * bubbles) + rings * (0.65 + 0.35 * bubbles) + lace, 0.0, 1.0);
	float day = atm_sun_col.a;
	vec3 lit = mix(vec3(0.07, 0.09, 0.13), vec3(1.0), day * 0.9 + 0.1) * (1.0 - atm_storm * 0.3) + vec3(0.7) * atm_flash;
	ALBEDO = vec3(0.92, 0.96, 0.98) * lit;
	ALPHA = foam * 0.85 * (1.0 - smoothstep(6.5, 8.0, r));
}
