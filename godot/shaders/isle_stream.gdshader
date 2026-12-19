// 2026-12-19 (night): the stream on the floating islands (Josaphat: "the water on the floating island is so fake").
// The Gemini model's stream was one glossy sheet with a still tiling texture. This makes it real running water:
//   * FLOW: skyisles.gd works out which way every point runs (downhill, toward the falls at the island's edge) and
//     stores it in UV2; the ripples are a flow map (two phases that cross-fade, the Valve / Vlachos technique), so
//     the surface really moves downstream, faster where the bed is steeper.
//   * the bed seen through it (refraction from the screen texture), coloured by how much water it shines through,
//     clear and glassy at the banks, green-blue in the middle;
//   * the real sky reflected (shaders/atmos.gdshaderinc, the same sun, clouds and storm as the sky) + sun glints;
//   * white water: foam lines along the banks and on the rapids where it runs fast, bubbles drifting downstream;
//   * rain rings when it rains. Works on Compatibility and Forward+.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, unshaded;

#include "res://shaders/atmos.gdshaderinc"

uniform vec4 shallow : source_color = vec4(0.30, 0.66, 0.62, 1.0);
uniform vec4 deep : source_color = vec4(0.04, 0.22, 0.24, 1.0);
uniform vec3 absorb = vec3(0.9, 0.32, 0.36);       // per metre: a mountain stream, very clear
uniform float speed = 1.0;                         // overall flow speed
uniform float scale = 1.0;                         // world units per model unit (the island's scale)
uniform float refraction = 0.03;
uniform float ripples = 1.0;                       // rain rings (Settings: splashes)

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 wpos;
varying vec2 vflow;        // world xz flow (m/s-ish)
varying float edge;        // 0 at the banks .. 1 mid-stream (vertex alpha)

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// UV2 = flow direction (model x, z) * speed; turn it into world space with the island's turn
	vec3 f = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 0.0)).xyz / max(scale, 0.001);
	vflow = f.xz;
	edge = COLOR.a;
}

vec3 view_pos(vec2 uv, float d, mat4 inv_proj) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv * 2.0 - 1.0, d * 2.0 - 1.0);
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return v.xyz / v.w;
}

float hgt(vec2 p) {
	return atm_noise(p * 0.85) + 0.5 * atm_noise(p * 2.1 + 7.3) + 0.25 * atm_noise(p * 4.7 - 3.1);
}

vec3 nrm(vec2 p, float s) {
	float e = 0.06;
	float h0 = hgt(p);
	return normalize(vec3((h0 - hgt(p + vec2(e, 0.0))) * s, e * 2.2, (h0 - hgt(p + vec2(0.0, e))) * s));
}

vec2 rain_rings(vec2 p, float t) {
	vec2 g = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (2.2 + float(i) * 1.3) + float(i) * 7.0;
		vec2 c = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = atm_hash12(c + float(i) * 31.0);
		vec2 o = vec2(atm_hash12(c + 5.0), atm_hash12(c + 9.0)) - 0.5;
		float age = fract(t * (0.7 + h * 0.6) + h);
		vec2 d = f - o * 0.5;
		float r = length(d);
		float ring = sin((r - age * 0.5) * 60.0) * smoothstep(0.08, 0.0, abs(r - age * 0.5)) * (1.0 - age);
		g += normalize(d + 1e-4) * ring * step(h, atm_rain);
	}
	return g;
}

void fragment() {
	float t = TIME * speed;
	vec2 fl = vflow;
	float fast = clamp(length(fl) / 2.5, 0.0, 1.0);              // 0 calm pool .. 1 rapids
	// flow map: two phases half a cycle apart, cross-faded so the stretching never shows
	float ph0 = fract(t * 0.45);
	float ph1 = fract(t * 0.45 + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * ph0);
	vec2 p = wpos.xz * 0.45;
	float s = 0.35 + fast * 0.75;
	vec3 n0 = nrm(p - fl * ph0 * 1.4, s);
	vec3 n1 = nrm(p - fl * ph1 * 1.4 + 3.7, s);
	vec3 n = normalize(mix(n1, n0, w0));
	if (atm_rain > 0.01 && ripples > 0.5) {
		vec2 rr = rain_rings(wpos.xz, TIME);
		n = normalize(n + vec3(rr.x, 0.0, rr.y) * 0.35 * min(atm_rain * 2.0, 1.0));
	}
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 v = normalize(cam - wpos);
	float cos_v = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - cos_v, 5.0);

	// ---- the bed through the water
	float d0 = texture(depth_tex, SCREEN_UV).r;
	vec3 vp0 = view_pos(SCREEN_UV, d0, INV_PROJECTION_MATRIX);
	float thick0 = max(-vp0.z + VERTEX.z, 0.0);
	vec2 uv = SCREEN_UV + n.xz * refraction * clamp(thick0, 0.0, 1.0);
	float d1 = texture(depth_tex, uv).r;
	vec3 vp1 = view_pos(uv, d1, INV_PROJECTION_MATRIX);
	if (-vp1.z < -VERTEX.z) { uv = SCREEN_UV; vp1 = vp0; }
	float thick = max(-vp1.z + VERTEX.z, 0.0);
	if (d1 >= 0.99999) thick = 6.0;
	vec3 behind = textureLod(screen_tex, uv, 0.0).rgb;
	float day = atm_sun_col.a;
	float light = 0.12 + 0.88 * day;
	vec3 trans = exp(-absorb * thick);
	float vdepth = thick * clamp(v.y, 0.1, 1.0);
	vec3 scatter = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 1.6, vdepth)) * light * (1.0 - atm_storm * 0.45);
	vec3 body = behind * trans + scatter * (1.0 - trans);

	// ---- sky and sun
	vec3 r = reflect(-v, n);
	r.y = abs(r.y);
	vec3 sky = atm_sky(r, 2);
	float sun_up = smoothstep(-0.02, 0.05, atm_sun_dir.y);
	float spec = pow(max(dot(r, atm_sun_dir), 0.0), 400.0) * 8.0 * sun_up + pow(max(dot(r, atm_sun_dir), 0.0), 40.0) * 0.2 * sun_up;
	vec3 col = mix(body, sky, fres * 0.6) + atm_sun_col.rgb * spec * (1.0 - atm_cloud * 0.85);

	// ---- white water: bank lines, rapids, bubbles carried downstream
	vec2 q = wpos.xz - fl * t * 0.9;
	float fn = atm_noise(q * 2.6) * 0.6 + atm_noise(q * 6.1 + 4.0) * 0.4;
	float bank = (1.0 - smoothstep(0.0, 0.55, edge)) * smoothstep(0.45, 0.7, fn + 0.15);
	float thin = (1.0 - smoothstep(0.0, 0.22, vdepth)) * smoothstep(0.5, 0.75, fn);
	float rapid = fast * smoothstep(0.68, 0.86, fn) * 0.45;
	vec2 bq = wpos.xz * 5.0 - fl * t * 3.0;
	float bub = step(0.993, atm_hash12(floor(bq))) * smoothstep(0.35, 0.0, length(fract(bq) - 0.5)) * (0.4 + fast);
	float foam = clamp(bank * 0.8 + thin * 0.5 + rapid + bub, 0.0, 1.0);
	col = mix(col, vec3(0.9, 0.95, 0.96) * light, foam * 0.75);
	col += vec3(0.5, 0.55, 0.7) * atm_flash * 0.2;
	ALBEDO = col;
	// melt into the bank instead of a hard plastic edge
	ALPHA = clamp(smoothstep(0.0, 0.18, edge) * 0.6 + smoothstep(0.0, 0.25, thick) * 0.4 + foam * 0.3, 0.0, 1.0);
}
