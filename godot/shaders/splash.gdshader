// Rain splashes on the ground and ripple rings on water. rain.gd places each instance where a drop lands and
// stores its start time in the instance's custom data (r = start time, g = 1 for a ripple on water).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform float now = 0.0;

varying float v_age;
varying float v_ripple;

void vertex() {
	v_age = now - INSTANCE_CUSTOM.r;
	v_ripple = INSTANCE_CUSTOM.g;
	if (v_ripple > 0.5) {
		// flat ring on the water surface, growing
		float s = 0.08 + v_age * 0.55;
		VERTEX = vec3(VERTEX.x * s, 0.0, VERTEX.y * s);
	} else {
		// a small upright crown that pops and falls back, turned to the camera
		float s = 0.06 + v_age * 0.35;
		vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
		VERTEX = right * VERTEX.x * s * 1.6 + vec3(0.0, (VERTEX.y * 0.5 + 0.5) * s * 1.4 * (1.0 - v_age * 2.2), 0.0);
	}
	if (v_age < 0.0 || v_age > 0.9) VERTEX = vec3(0.0, -1000.0, 0.0);
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float day = atm_sun_col.a;
	vec3 col = mix(vec3(0.25, 0.28, 0.34), vec3(0.85, 0.88, 0.92), day);
	float a;
	if (v_ripple > 0.5) {
		float r = length(c);
		a = smoothstep(0.08, 0.0, abs(r - 0.85)) * (1.0 - v_age / 0.9) * 0.55;
	} else {
		float r = length(c * vec2(1.0, 1.4));
		a = smoothstep(1.0, 0.4, r) * smoothstep(0.0, 0.3, 1.0 - abs(c.x)) * (1.0 - v_age / 0.3) * 0.5;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
