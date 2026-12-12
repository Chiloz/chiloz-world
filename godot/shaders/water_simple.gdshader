// Chiloz World water, the light version (Settings -> Atmosphere -> Water: Simple / Good). No screen or depth texture:
// the colour comes from the body's own tints, the reflection from the same sky function as the sky
// (atmos.gdshaderinc). Waves follow the wind and storms like the full version (water.gdshader) when `waves` is on.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

#include "res://shaders/atmos.gdshaderinc"

uniform vec4 shallow : source_color = vec4(0.16, 0.62, 0.66, 1.0);
uniform vec4 deep : source_color = vec4(0.03, 0.2, 0.36, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.62, 0.78, 0.92, 1.0);
uniform vec3 absorb = vec3(0.45, 0.1, 0.07);
uniform float wave_height = 0.12;
uniform float wave_scale = 0.08;
uniform float speed = 0.6;
uniform float alpha = 0.86;
uniform float fall = 0.0;
uniform float kind = 0.0;
uniform float foam_width = 0.9;
uniform float refraction = 0.04;
uniform float ripples = 1.0;
uniform float waves = 1.0;

varying vec3 wpos;

float sea_x(float z) { return 276.0 + 7.0 * sin(z * 0.028) + 3.0 * sin(z * 0.071 + 1.0); }

float wave(vec2 p, float t) {
	return sin(p.x * 1.0 + t) * 0.5 + sin(p.y * 1.3 - t * 0.8) * 0.35 + sin((p.x + p.y) * 2.1 + t * 1.6) * 0.15;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float amp = wave_height * (0.7 + atm_wind.z * 1.4 + atm_storm * 3.2) * waves * (1.0 - fall);
	if (kind < 0.5) amp *= smoothstep(2.0, 30.0, wpos.x - sea_x(wpos.z));
	VERTEX.y += wave(wpos.xz * wave_scale, TIME * speed) * amp;
}

void fragment() {
	float t = TIME * speed;
	if (fall > 0.5) {
		float col = floor((wpos.x * 0.8 + wpos.z * 0.6) * 5.0);
		float h = fract(sin(col * 12.9898) * 43758.5453);
		float streak = fract(wpos.y * (0.22 + h * 0.18) + TIME * (1.5 + h * 1.1) + h * 7.0);
		float foam = smoothstep(0.15, 1.0, streak) * (0.55 + 0.45 * h) + 0.2;
		vec3 lit = mix(vec3(0.08, 0.1, 0.14), vec3(1.0), atm_sun_col.a * 0.9 + 0.1);
		ALBEDO = mix(vec3(0.62, 0.78, 0.82), vec3(0.95, 0.98, 1.0), foam) * lit;
		ALPHA = clamp(0.5 + 0.4 * foam, 0.0, 0.95);
	} else {
		vec2 p = wpos.xz * wave_scale * 4.0;
		float e = 0.15;
		float h0 = wave(p, t * 1.7) + 0.5 * wave(p * 2.3 + 7.0, -t * 2.1);
		float hx = wave(p + vec2(e, 0.0), t * 1.7) + 0.5 * wave((p + vec2(e, 0.0)) * 2.3 + 7.0, -t * 2.1);
		float hz = wave(p + vec2(0.0, e), t * 1.7) + 0.5 * wave((p + vec2(0.0, e)) * 2.3 + 7.0, -t * 2.1);
		vec3 n = normalize(vec3(h0 - hx, e * 3.0, h0 - hz));
		vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
		bool below = CAMERA_POSITION_WORLD.y < wpos.y;
		float cos_v = clamp(abs(dot(n, v)), 0.0, 1.0);
		float fres = 0.02 + 0.98 * pow(1.0 - cos_v, 5.0);
		float light = 0.12 + 0.88 * atm_sun_col.a;
		vec3 body = mix(shallow.rgb, deep.rgb, clamp(0.55 + h0 * 0.12, 0.0, 1.0)) * light * (1.0 - atm_storm * 0.45);
		vec3 r = reflect(-v, n);
		r.y = abs(r.y);
		vec3 col = below ? deep.rgb * 0.4 * light : mix(body, atm_sky(r, 1), fres);
		if (!below) col += atm_sun_col.rgb * pow(max(dot(r, atm_sun_dir), 0.0), 600.0) * 30.0 * (1.0 - atm_cloud * 0.85) * smoothstep(-0.02, 0.05, atm_sun_dir.y);
		ALBEDO = col;
		ALPHA = below ? 0.8 : mix(alpha, 1.0, fres);
	}
}
