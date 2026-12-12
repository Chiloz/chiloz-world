// Chiloz World water (G11): the sea at Samfya Beach, the park and mountain lakes, the stream, pools and fountains.
//   * Gerstner waves (the technique Boujie Water Shader uses) that follow the wind and grow in storms; calm near the
//     shore of the sea and almost still in pools.
//   * Depth colour: light is absorbed the deeper it goes (red first), so shallow water shows the sand or tiles below
//     and deep water turns dark blue or green; refraction bends what is seen under the surface.
//   * Shore foam where the water gets thin and white caps on stormy crests; rain rings on the surface.
//   * Reflections of the real sky (shaders/atmos.gdshaderinc: the same sun, moon, clouds and storm as the sky).
//   * Seen from under water: Snell's window (the sky through a bright circle overhead, mirror-dark around it).
// The "simple" quality uses shaders/water_simple.gdshader instead (no screen or depth texture). The falls (fall = 1)
// stay a white pouring curtain. Works on the GL Compatibility and Forward+ renderers.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, unshaded;

#include "res://shaders/atmos.gdshaderinc"

uniform vec4 shallow : source_color = vec4(0.16, 0.62, 0.66, 1.0);   // the colour light scatters back (shallow)
uniform vec4 deep : source_color = vec4(0.03, 0.2, 0.36, 1.0);       // ... and in deep water
uniform vec4 sky_tint : source_color = vec4(0.62, 0.78, 0.92, 1.0);  // (kept for old materials)
uniform vec3 absorb = vec3(0.45, 0.1, 0.07);                          // per metre: red goes first
uniform float wave_height = 0.12;
uniform float wave_scale = 0.08;
uniform float speed = 0.6;
uniform float alpha = 0.86;
uniform float fall = 0.0;        // 1 = a waterfall curtain
uniform float kind = 0.0;        // 0 sea, 1 lake, 2 pool, 3 stream (water.gd sets it)
uniform float foam_width = 0.9;
uniform float refraction = 0.04;
uniform float ripples = 1.0;     // rain rings (Settings: splashes)

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 wpos;
varying vec3 wnormal;
varying float crest;

float sea_x(float z) { return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0); }

// one Gerstner wave: adds displacement and its tangent-space derivatives
void gerstner(vec2 dir, float wl, float amp, float steep, vec2 p, float t, inout vec3 disp, inout vec3 tx, inout vec3 tz) {
	float k = 6.2831853 / wl;
	float c = sqrt(9.8 / k);
	float f = k * (dot(dir, p) - c * t);
	float a = amp;
	float q = steep / (k * a * 4.0 + 1e-4);
	disp += vec3(q * a * dir.x * cos(f), a * sin(f), q * a * dir.y * cos(f));
	tx += vec3(-q * dir.x * dir.x * k * a * sin(f), dir.x * k * a * cos(f), -q * dir.x * dir.y * k * a * sin(f));
	tz += vec3(-q * dir.x * dir.y * k * a * sin(f), dir.y * k * a * cos(f), -q * dir.y * dir.y * k * a * sin(f));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = vec3(0.0, 1.0, 0.0);
	crest = 0.0;
	if (fall < 0.5) {
		float t = TIME * speed * 1.6;
		vec2 wd = normalize(atm_wind.xy + vec2(1e-4));
		float storm = atm_storm;
		float amp = wave_height * (0.7 + atm_wind.z * 1.4 + storm * 3.2);
		if (kind < 0.5) amp *= smoothstep(2.0, 30.0, wpos.x - sea_x(wpos.z));       // calm on the beach
		vec3 disp = vec3(0.0);
		vec3 tx = vec3(1.0, 0.0, 0.0);
		vec3 tz = vec3(0.0, 0.0, 1.0);
		vec2 p = wpos.xz;
		float L = 1.0 / max(wave_scale, 0.01);                                     // the body's base wavelength
		gerstner(wd, L * 1.9, amp * 0.5, 0.5 + storm * 0.3, p, t, disp, tx, tz);
		gerstner(normalize(wd + vec2(0.6, -0.4)), L * 1.1, amp * 0.28, 0.45, p, t * 1.1, disp, tx, tz);
		gerstner(normalize(wd + vec2(-0.7, 0.5)), L * 0.7, amp * 0.16, 0.4, p, t * 0.9, disp, tx, tz);
		gerstner(normalize(vec2(-wd.y, wd.x) + wd), L * 0.42, amp * 0.08, 0.35, p, t * 1.3, disp, tx, tz);
		vec3 local = (inverse(mat3(MODEL_MATRIX)) * disp);
		VERTEX += local;
		wnormal = normalize(cross(tz, tx));
		crest = disp.y / max(amp, 1e-3);
		wpos += disp;
	}
}

// small moving ripples: a normal from two layers of scrolling noise (wind direction), stronger in wind
vec3 ripple_normal(vec2 p, float t) {
	vec2 w = atm_wind.xy;
	float e = 0.08;
	vec2 a = p * 0.9 + w * t * 0.6;
	vec2 b = p * 2.3 - vec2(-w.y, w.x) * t * 0.9 + 13.0;
	float h0 = atm_noise(a) + 0.5 * atm_noise(b);
	float hx = atm_noise(a + vec2(e, 0.0)) + 0.5 * atm_noise(b + vec2(e * 2.555, 0.0));
	float hz = atm_noise(a + vec2(0.0, e)) + 0.5 * atm_noise(b + vec2(0.0, e * 2.555));
	float s = 0.35 + atm_wind.z * 0.9 + atm_storm * 0.8;
	return normalize(vec3((h0 - hx) * s, e * 3.0, (h0 - hz) * s));
}

// rain: expanding rings in cells (one drop per cell, random timing)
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

vec3 view_pos(vec2 uv, float d, mat4 inv_proj) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv * 2.0 - 1.0, d * 2.0 - 1.0);
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, d);
#endif
	vec4 v = inv_proj * vec4(ndc, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	if (fall > 0.5) {
		float col = floor((wpos.x * 0.8 + wpos.z * 0.6) * 5.0);
		float h = fract(sin(col * 12.9898) * 43758.5453);
		float streak = fract(wpos.y * (0.22 + h * 0.18) + TIME * (1.5 + h * 1.1) + h * 7.0);
		float foam = smoothstep(0.15, 1.0, streak) * (0.55 + 0.45 * h) + 0.2;
		vec3 lit = mix(vec3(0.08, 0.1, 0.14), vec3(1.0), atm_sun_col.a * 0.9 + 0.1);
		ALBEDO = mix(vec3(0.62, 0.78, 0.82), vec3(0.95, 0.98, 1.0), foam) * lit;
		ALPHA = clamp(0.5 + 0.4 * foam, 0.0, 0.95);
	} else {
		float t = TIME * speed;
		vec3 n = ripple_normal(wpos.xz * (0.35 + wave_scale), t);
		n = normalize(vec3(n.x + wnormal.x * 1.0, n.y * wnormal.y, n.z + wnormal.z * 1.0));
		if (atm_rain > 0.01 && ripples > 0.5) {
			vec2 rr = rain_rings(wpos.xz, TIME);
			n = normalize(n + vec3(rr.x, 0.0, rr.y) * 0.35 * min(atm_rain * 2.0, 1.0));
		}
		vec3 cam = CAMERA_POSITION_WORLD;
		vec3 v = normalize(cam - wpos);                       // towards the eye
		bool below = cam.y < wpos.y - 0.02;
		vec3 nn = below ? -n : n;
		float cos_v = clamp(dot(nn, v), 0.0, 1.0);
		float fres = 0.02 + 0.98 * pow(1.0 - cos_v, 5.0);

		// ---- what is under the surface: refracted scene, absorbed with distance
		float d0 = texture(depth_tex, SCREEN_UV).r;
		vec3 vp0 = view_pos(SCREEN_UV, d0, INV_PROJECTION_MATRIX);
		float thick0 = max(-vp0.z - (-VERTEX.z), 0.0);
		vec2 off = n.xz * refraction * clamp(thick0, 0.0, 1.5);
		vec2 uv = SCREEN_UV + off;
		float d1 = texture(depth_tex, uv).r;
		vec3 vp1 = view_pos(uv, d1, INV_PROJECTION_MATRIX);
		if (-vp1.z < -VERTEX.z) { uv = SCREEN_UV; vp1 = vp0; }    // the offset hit something in front: no bend
		float thick = max(-vp1.z - (-VERTEX.z), 0.0);
		if (d1 >= 0.99999) thick = 80.0;                         // nothing behind (the far sea)
		vec3 behind = textureLod(screen_tex, uv, 0.0).rgb;
		float day = atm_sun_col.a;
		float light = 0.12 + 0.88 * day;
		vec3 trans = exp(-absorb * thick);
		float vdepth = thick * clamp(v.y, 0.05, 1.0);             // roughly how deep it is straight down
		vec3 scatter = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 6.0, vdepth)) * light * (1.0 - atm_storm * 0.45);
		vec3 body = behind * trans + scatter * (1.0 - trans);

		vec3 col;
		if (!below) {
			// ---- reflection of the sky (+ sun glint, moon glint at night)
			vec3 r = reflect(-v, n);
			r.y = abs(r.y);
			vec3 sky = atm_sky(r, 2);
			float sun_spec = pow(max(dot(r, atm_sun_dir), 0.0), 900.0) * 60.0 * smoothstep(-0.02, 0.05, atm_sun_dir.y);
			sun_spec += pow(max(dot(r, atm_sun_dir), 0.0), 80.0) * 0.6 * smoothstep(-0.02, 0.05, atm_sun_dir.y);
			float moon_spec = pow(max(dot(r, atm_moon_dir), 0.0), 400.0) * 3.0 * (1.0 - day) * smoothstep(0.0, 0.1, atm_moon_dir.y) * (0.5 - 0.5 * cos(atm_moon_phase * 6.2831853));
			vec3 spec = atm_sun_col.rgb * sun_spec * (1.0 - atm_cloud * 0.85) + vec3(0.7, 0.8, 1.0) * moon_spec * (1.0 - atm_cloud);
			col = mix(body, sky, fres) + spec;
			// ---- foam: on the shore where the water thins, white caps on stormy crests
			float fn = atm_noise(wpos.xz * 1.7 + vec2(t * 0.4, -t * 0.3)) * 0.6 + atm_noise(wpos.xz * 4.3 - t * 0.5) * 0.4;
			float shore = (1.0 - smoothstep(0.0, foam_width, vdepth)) * smoothstep(0.25, 0.6, fn + (1.0 - vdepth / foam_width) * 0.3);
			float caps = smoothstep(0.7, 1.0, crest) * smoothstep(0.5, 0.75, fn) * (atm_wind.z * 0.3 + atm_storm * 0.7) * step(kind, 0.5) * (1.0 - smoothstep(60.0, 220.0, length(cam - wpos)));
			float foam = clamp(shore * step(kind, 1.5) + caps, 0.0, 1.0);
			col = mix(col, vec3(0.85, 0.9, 0.92) * light, foam * 0.7);
			ALPHA = 1.0;
		} else {
			// ---- from below: Snell's window overhead, a dark mirror outside it
			float window = smoothstep(0.62, 0.72, cos_v);
			vec3 inside = behind * vec3(0.75, 0.9, 0.95) + vec3(0.1, 0.2, 0.25) * light * 0.3;
			vec3 mirror = deep.rgb * 0.35 * light;
			col = mix(mirror, inside, window);
			ALPHA = 1.0;
		}
		col += vec3(0.5, 0.55, 0.7) * atm_flash * 0.2;
		ALBEDO = col;
	}
}
