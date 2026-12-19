// 2026-12-19 (night): 3D clouds (Airie's 9 cloud models, fixed by the cloud fix pack: tools/fix_clouds.py).
// Started from the pack's cloud.gdshader, made to belong to Chiloz World's sky:
//   * LIT BY THE REAL SKY: the sun and moon direction and colour come from the atmosphere globals (sky.gd), so the
//     clouds turn gold at dawn, pink and orange at sunset, silver-blue under the moon, with no time_of_day to keep
//     in step. The shaded side takes the sky's own colour (atm_air), so a cloud never looks pasted on.
//   * Silver lining: light that comes through the edges when the sun is behind a cloud; brighter tops, cool bellies.
//   * WEATHER: grey and heavy in rain, dark slate in storms, lit from inside by lightning flashes.
//   * FLUFFY EDGES with no sorting problems: the silhouette is eaten away by moving noise and dithered out (opaque
//     pipeline), and a cloud fades away when the camera is about to fly into it instead of showing a hard wall.
//   * Vertex colours from the fix pack: R = height 0..1, G = baked AO, B = side factor.
// Unshaded (the lighting is done here), so it looks the same on Compatibility and Forward+; fog still applies.
shader_type spatial;
// N2 (2026-12-20): soft alpha edges instead of the dithered cut-out (the dither read as "thrown in the sky" pixels);
// families of clouds overlap softly and melt into the painted sky behind.
render_mode unshaded, cull_back, depth_prepass_alpha, blend_mix, shadows_disabled, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform float puff = 0.06;              // how far the surface breathes (model units)
uniform float erode = 0.32;             // how much noise eats the edges (0 = the plain mesh)
uniform float near_fade = 24.0;         // metres: fade out when the camera comes this close
uniform float opacity = 1.0;            // cloudbanks.gd: fading in / out, thinner clouds in clear weather
uniform float seed = 0.0;
uniform float dim = 0.0;                // 0 .. 1 extra greyness (a cloud low and heavy in the bank)

varying float v_h;
varying float v_ao;
varying float v_side;
varying vec3 wpos;
varying vec3 wnrm;

const float BAYER4[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void vertex() {
	v_h = COLOR.r;
	v_ao = COLOR.g;
	v_side = COLOR.b;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = atm_noise(w.xz * 0.035 + vec2(TIME * 0.05 + seed, w.y * 0.03)) - 0.5;
	VERTEX += NORMAL * (n * 2.0 * puff + sin(TIME * 0.35 + VERTEX.x * 0.9 + VERTEX.z * 0.7 + seed) * puff * 0.5) * (0.4 + v_side);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 v = normalize(cam - wpos);
	vec3 n = normalize(wnrm);
	// a little noise in the normal: billows instead of facets
	float b1 = atm_noise(wpos.xz * 0.09 + wpos.y * 0.07 + seed);
	float b2 = atm_noise(wpos.zy * 0.11 - wpos.x * 0.05 + seed * 1.7);
	n = normalize(n + vec3(b1 - 0.5, (b2 - 0.5) * 0.6, b2 - 0.5) * 0.18);

	float day = atm_sun_col.a;
	vec3 sun = atm_sun_dir;
	float sun_up = smoothstep(-0.12, 0.08, sun.y);
	float moon_up = smoothstep(-0.05, 0.12, atm_moon_dir.y) * (1.0 - day);
	float moon_amt = (0.25 + 0.75 * (0.5 - 0.5 * cos(atm_moon_phase * 6.2831853))) * moon_up;
	float heavy = clamp(atm_storm * 0.85 + atm_rain * 0.35 + dim * 0.4, 0.0, 1.0);

	// ambient: the sky's own colour above and around (dark belly, bright top)
	vec3 sky_up = atm_air(normalize(vec3(n.x * 0.5, 1.0, n.z * 0.5)));
	vec3 sky_side = atm_air(normalize(vec3(n.x, 0.15, n.z)));
	float h = smoothstep(0.0, 0.85, v_h);
	vec3 amb = mix(sky_side * 0.75, sky_up * 1.15 + vec3(0.06), h);
	amb = mix(amb, vec3(dot(amb, vec3(0.3, 0.5, 0.2))), 0.45);    // cloud shadows are grey-blue, not sky blue
	amb *= mix(0.6, 1.0, v_ao);
	amb = max(amb, vec3(0.012, 0.016, 0.03));
	// N2: brighter, softer shading (no navy-blue bellies): real cumulus are white on top and light grey underneath
	amb = amb * (1.0 + 0.45 * day) + vec3(0.07, 0.075, 0.08) * day;

	// direct light (wrapped: clouds scatter, there is no hard terminator)
	float ndl = dot(n, sun);
	float wrap = clamp((ndl + 0.85) / 1.85, 0.0, 1.0);
	wrap = wrap * wrap * (3.0 - 2.0 * wrap);
	vec3 sun_col = atm_sun_col.rgb;
	vec3 direct = sun_col * wrap * sun_up * mix(0.6, 1.0, v_ao) * (1.0 - heavy * 0.75);
	float mdl = clamp((dot(n, atm_moon_dir) + 0.5) / 1.5, 0.0, 1.0);
	direct += vec3(0.32, 0.4, 0.62) * mdl * moon_amt * 0.45 * (1.0 - heavy * 0.6);

	// silver lining: the sun shining through the thin edges toward us
	float through = pow(clamp(dot(-v, sun), 0.0, 1.0), 6.0);
	float edge = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.0);
	vec3 lining = sun_col * through * (0.35 + edge * 1.6) * (0.4 + v_side) * sun_up * (1.0 - heavy);

	vec3 base = mix(vec3(0.8, 0.82, 0.88), vec3(1.0), h);            // cool belly, white top
	vec3 col = base * (amb * 0.9 + direct * 1.15) + lining;
	// weather: rain clouds grey, storm clouds slate
	vec3 grey = vec3(dot(col, vec3(0.3, 0.5, 0.2)));
	col = mix(col, grey * vec3(0.55, 0.58, 0.64), heavy);
	col += vec3(0.75, 0.8, 1.0) * atm_flash * (0.5 + 0.5 * v_side);
	// a soft rim of sky colour so the outline melts into the air behind
	col = mix(col, atm_air(-v) * 1.05, edge * 0.45 * (1.0 - heavy));
	// our own haze instead of the ground fog (that fog is made for things on the ground and turns clouds muddy):
	// far clouds melt into the sky colour behind them
	float dist = length(cam - wpos);
	col = mix(col, atm_air(-v), 0.12 + smoothstep(500.0, 3000.0, dist) * 0.68);   // N2: always a little of the sky behind
	ALBEDO = col;

	// ---- fluffy silhouette + near fade, dithered (no transparency sorting)
	float ndv = clamp(dot(normalize(wnrm), v), 0.0, 1.0);
	float wisps = atm_noise(wpos.xz * 0.06 + vec2(TIME * 0.02, wpos.y * 0.05) + seed) * 0.6 + atm_noise(wpos.xy * 0.15 + seed) * 0.4;
	float a = smoothstep(0.0, 0.6, ndv + (wisps - 0.5) * erode * (1.0 - smoothstep(400.0, 1600.0, dist) * 0.7));
	a *= smoothstep(near_fade * 0.25, near_fade, length(cam - wpos));
	a *= opacity;
	ALPHA = clamp(a, 0.0, 1.0) * mix(0.96, 0.88, smoothstep(1200.0, 3000.0, dist));
}
