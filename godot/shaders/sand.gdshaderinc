// Play-test 1: the body of the sand shader, shared by sand.gdshader (full) and sand_low.gdshader (Low: one sample,
// no alpha test so the GPU keeps its early depth test, hard inland edge).
#include "res://shaders/atmos.gdshaderinc"


#define PRINTS 48

uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_rough : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.22, 1.1, 0.86);
uniform float width = 40.0;                 // metres of sand inland from the waterline
uniform vec4 prints[PRINTS];                // x, z, yaw, time made
uniform float now = 0.0;
uniform vec2 print_center = vec2(0.0);
uniform float print_life = 60.0;
uniform float show_prints = 1.0;

varying vec3 wpos;
varying float v_mask;

float sea_x(float z) { return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_mask = COLOR.r;
}

// a penguin's footprint: a webbed, three-toed fan, in the print's own frame (y forward), metres
float foot(vec2 p) {
	p.y += 0.03;
	float heel = 1.0 - smoothstep(0.035, 0.05, length(p * vec2(1.0, 0.8)));
	float fan = 0.0;
	if (p.y > 0.0 && p.y < 0.1) {
		float w = 0.03 + p.y * 0.55;
		fan = (1.0 - smoothstep(w - 0.012, w, abs(p.x))) * (1.0 - smoothstep(0.085, 0.1, p.y));
	}
	return max(heel, fan * 0.8);
}

void fragment() {
	vec2 uv1 = wpos.xz / 3.2;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 uv2 = r * wpos.xz / 9.0 + vec2(0.37, 0.71);
	vec3 a;
	vec3 n;
	float ro;
#ifdef SAND_CHEAP
	a = texture(sand_albedo, uv1).rgb;
	n = texture(sand_normal, uv1).rgb;
	ro = texture(sand_rough, uv1).r;
#else
	{
		float blend = atm_noise(wpos.xz * 0.06);
		a = mix(texture(sand_albedo, uv1).rgb, texture(sand_albedo, uv2).rgb, blend * 0.6);
		n = mix(texture(sand_normal, uv1).rgb, texture(sand_normal, uv2).rgb, blend * 0.6);
		ro = mix(texture(sand_rough, uv1).r, texture(sand_rough, uv2).r, blend * 0.6);
		a *= 0.92 + 0.16 * atm_noise(wpos.xz * 0.15);
	}
#endif
	a *= tint;
	// distance from the waterline (negative = inland)
	float d = wpos.x - sea_x(wpos.z);
	float swash = 1.6 * sin(TIME * 0.55 + wpos.z * 0.045) + 0.8 * sin(TIME * 0.9 - wpos.z * 0.11 + 2.0);
	float edge = -2.0 + swash;
	// 2026-12-19 fix: this used to be 1.0 - smoothstep(...), which made the sand WET far inland and dry at the water.
	// Now: soaked where the waves wash up, a damp band just above it that dries out a few metres inland, dry beyond.
	float damp = smoothstep(-12.0 + swash * 0.4, -3.5 + swash * 0.6, d) * 0.6;
	float wet = max(damp, smoothstep(-6.0, edge, d));
	wet = max(wet, atm_wet * 0.75);
#ifdef SAND_CHEAP
	float lace = 0.0;
#else
	float lace = smoothstep(0.35, 0.0, abs(d - edge)) * smoothstep(0.35, 0.75, atm_noise(vec2(wpos.z * 1.7, TIME * 0.6)));
#endif
	// footprints
	float pressed = 0.0;
	if (show_prints > 0.5 && distance(wpos.xz, print_center) < 45.0) {
		for (int i = 0; i < PRINTS; i++) {
			vec4 p = prints[i];
			float age = now - p.w;
			if (age < 0.0 || age > print_life) continue;
			vec2 q = wpos.xz - p.xy;
			if (dot(q, q) > 0.04) continue;
			float c = cos(p.z), s = sin(p.z);
			vec2 l = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
			pressed = max(pressed, foot(l) * (1.0 - age / print_life) * (1.0 - wet * 0.45));
		}
	}
	a *= 1.0 - wet * 0.42;
	a *= 1.0 - pressed * 0.3;
	a = mix(a, vec3(0.95, 0.97, 1.0), lace * 0.7 * (1.0 - atm_wet * 0.5));
	ALBEDO = a;
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), wet * 0.5);
	NORMAL_MAP_DEPTH = 1.2 + pressed * 1.5;
	ROUGHNESS = mix(clamp(ro * 1.05, 0.6, 1.0), 0.22, wet * 0.85);
	SPECULAR = 0.3 + wet * 0.25;
	// the inland edge: patchy, sand gives way to grass (and nowhere where beach.gd found paving)
#ifndef SAND_CHEAP
	float inland = smoothstep(-width, -width + 7.0, d) * v_mask;
	ALPHA = inland;
	ALPHA_SCISSOR_THRESHOLD = 0.25 + 0.5 * atm_noise(wpos.xz * 0.35);
#endif
}
