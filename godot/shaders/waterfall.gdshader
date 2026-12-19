// Play-test 1, bug 1: flowing waterfall water. Replaces the old "fall" branch of the water shaders (stripes sliding
// down a flat sheet). The imported fall meshes carry no usable UVs (the world importer re-indexes them), so the flow
// runs in world space: "along" = how far down and downstream a point is (-y + xz . flow), "across" = sideways.
// Layers: a sheer glassy body that thins into gaps, fast white foam streaks (two noise layers at different speeds),
// a dense white churn near the base, a ripple wobble of the sheet, and light from the atmosphere globals (day, storm,
// lightning). Cheap (no screen or depth texture), so the same shader serves every Water quality.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform vec2 flow = vec2(0.0, 1.0);    // horizontal direction the water runs before it drops (waterfall.gd)
uniform float base_y = 0.6;            // the pool surface it falls into
uniform float speed = 7.0;             // m/s down a steep face
uniform float wobble = 0.12;           // how much the sheet ripples (m)
uniform float end_y = -100000.0;       // 2026-12-19 sky isles: a fall that ends in mid-air frays out into mist above this height
uniform float end_fade = 10.0;         // ... over this many metres

varying vec3 wpos;
varying float steep;

float n2(vec2 p) { return atm_noise(p); }

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	steep = 1.0 - abs(wn.y);
	vec2 f = normalize(flow);
	float along = -wp.y + dot(wp.xz, f);
	float across = dot(wp.xz, vec2(-f.y, f.x));
	float w = (n2(vec2(across * 0.7, along * 0.35 - TIME * speed * 0.35)) - 0.5) * wobble * (0.3 + steep);
	wp += wn * w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	wpos = wp;
}

void fragment() {
	vec2 f = normalize(flow);
	float along = -wpos.y + dot(wpos.xz, f);
	float across = dot(wpos.xz, vec2(-f.y, f.x));
	float sp = mix(1.6, speed, smoothstep(0.25, 0.8, steep));
	// streaks: long in the flow direction, narrow across it; two layers so they never line up
	float s1 = n2(vec2(across * 2.6, (along - TIME * sp) * 0.16));
	float s2 = n2(vec2(across * 5.3 + 11.0, (along - TIME * sp * 1.35) * 0.32));
	float s3 = n2(vec2(across * 11.0 + 3.0, (along - TIME * sp * 1.7) * 0.9));
	float streak = s1 * 0.55 + s2 * 0.3 + s3 * 0.15;
	float foam = smoothstep(0.42, 0.78, streak) * mix(0.35, 1.0, steep);
	// the churn at the bottom: everything turns white in the last couple of metres
	float low = 1.0 - smoothstep(0.0, 3.5, wpos.y - base_y);
	foam = clamp(foam + low * (0.55 + 0.45 * s3), 0.0, 1.0);
	// the sheet thins into gaps between streaks on the steep face (you see the rock through it)
	float body = mix(0.78, 0.38 + 0.5 * smoothstep(0.3, 0.7, s1), steep);
	// light: day / night / storm / lightning from the shared atmosphere
	float day = atm_sun_col.a;
	vec3 lit = mix(vec3(0.07, 0.09, 0.13), vec3(1.0), day * 0.9 + 0.1) * (1.0 - atm_storm * 0.35) + vec3(0.7) * atm_flash;
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	float glint = pow(clamp(dot(reflect(-v, vec3(0.0, 1.0, 0.0)), atm_sun_dir), 0.0, 1.0), 24.0) * day * (1.0 - foam);
	vec3 water = mix(vec3(0.16, 0.36, 0.40), vec3(0.42, 0.62, 0.66), steep * 0.6 + 0.2 * s2);
	vec3 c = mix(water, vec3(0.93, 0.97, 1.0), foam) * lit + vec3(glint * 0.6);
	ALBEDO = c;
	ALPHA = clamp(max(body, foam * 0.95), 0.0, 0.96);
	// a fall pouring off a sky isle frays into spray and mist instead of stopping at an edge
	float fray = smoothstep(end_y, end_y + end_fade, wpos.y + (n2(vec2(wpos.x * 0.9 + wpos.z * 0.7, wpos.y * 0.25 + TIME * 2.0)) - 0.5) * end_fade * 0.8);
	ALPHA *= fray;
	ALBEDO = mix(ALBEDO, vec3(0.92, 0.95, 0.97) * max(atm_sun_col.a, 0.15), (1.0 - fray) * 0.7);
}
