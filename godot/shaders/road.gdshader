shader_type spatial;
// The tarmac of every road, street and junction (scripts/world/roadnet.gd). 2026-12-22: real asphalt from the road kit
// (tools/roadkit) with patches, cracks and tyre tracks, thick worn paint, zebra crossings and stop lines.
// UV.x across the road (-1 left edge .. +1 right edge, half a road = half_w metres), UV.y along it in metres.
// COLOR.r = lane paint allowed. COLOR.b = 1: a roundabout, UV = metres from its middle.
// UV2.x = metres to the nearest junction with a crossing (99 = none), UV2.y = +1 when it lies ahead (UV.y rising), else -1.
render_mode cull_disabled;

uniform sampler2D tar_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tar_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 white_col : source_color = vec3(0.90, 0.89, 0.85);
uniform vec3 yellow_col : source_color = vec3(0.95, 0.66, 0.12);
uniform vec3 dust_col : source_color = vec3(0.47, 0.36, 0.28);
uniform float half_w = 3.0;
uniform float wet = 0.0;

varying vec3 wpos;
varying vec3 wnor;

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
// a line of half width w round x = 0, never thinner than a pixel (no shimmer far away)
float band(float x, float w) {
	float px = fwidth(x) + 1e-5;
	return clamp((w - abs(x)) / px + 0.5, 0.0, 1.0) * clamp(2.0 * w / px, 0.0, 1.0);
}
float span(float x, float a, float b) { return band(x - (a + b) * 0.5, (b - a) * 0.5); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 w = wpos.xz;
	vec3 c = texture(tar_a, w / 3.0).rgb;
	vec3 n = texture(tar_n, w / 3.0).rgb * 2.0 - 1.0;
	float big = vnoise(w * 0.11);
	float mid = vnoise(w * 0.7 + 7.0);
	c *= 1.02 + big * 0.26 + mid * 0.10;
	float bump = 1.0;
	bool ring = COLOR.b > 0.5;
	float x = UV.x * half_w, v = UV.y;
	// repairs: a few squared-off patches of newer tar with a sealed seam
	vec2 cell = floor(w / vec2(9.0, 7.0));
	float pick = h21(cell + 3.0);
	if (pick > 0.80) {
		vec2 q = fract(w / vec2(9.0, 7.0)) - vec2(0.35 + 0.3 * h21(cell), 0.4 + 0.2 * h21(cell + 9.0));
		vec2 s = vec2(0.10 + 0.13 * h21(cell + 5.0), 0.10 + 0.10 * h21(cell + 6.0));
		vec2 e = (s - abs(q)) * vec2(9.0, 7.0);
		float d = min(e.x, e.y) + (vnoise(w * 5.0) - 0.5) * 0.06;
		float inside = smoothstep(0.0, 0.03, d);
		c = mix(c, c * 0.74, inside);
		c = mix(c, vec3(0.016), smoothstep(0.03, 0.008, abs(d)) * 0.5);
		bump = mix(1.0, 0.6, inside);
	}
	// thin wandering cracks, only here and there
	float cr = abs(vnoise(w * vec2(0.55, 0.8) + 31.0) - 0.5 + 0.10 * (vnoise(w * 6.0) - 0.5));
	c *= 1.0 - smoothstep(0.007, 0.001, cr) * smoothstep(0.62, 0.8, vnoise(w * 0.13 + 60.0)) * 0.45;
	float paint = 0.0;
	vec3 pcol = white_col;
	if (ring) {
		float r = length(UV);
		float a = atan(UV.y, UV.x) / 6.2831853;
		c *= 1.0 - 0.10 * smoothstep(1.4, 0.2, abs(r - 6.6));
		paint = band(r - 9.1, 0.10) * step(fract(a * 36.0), 0.55);
		float y = band(r - 4.28, 0.07);
		pcol = mix(white_col, yellow_col, step(paint, y));
		paint = max(paint, y);
	} else {
		// tyre tracks: polished and a little darker, oil down the middle of each lane; dust against the kerb
		float lane = abs(abs(x) - 1.5);
		c *= 1.0 - 0.13 * smoothstep(0.32, 0.05, abs(lane - 0.72)) * COLOR.r;
		c *= 1.0 - 0.10 * smoothstep(0.30, 0.0, lane) * COLOR.r * (0.5 + 0.5 * mid);
		c = mix(c, dust_col * 0.5, smoothstep(half_w - 0.45, half_w, abs(x)) * (0.35 + 0.4 * mid));
		float m = UV2.x, side = x * UV2.y;                      // side < 0: the lane that drives up to the junction (keep left)
		float cross_ = step(m, 90.0);
		float quiet = cross_ * step(m, 4.6);
		float edge = band(abs(x) - (half_w - 0.32), 0.055) * COLOR.r * (1.0 - cross_ * step(m, 3.2));
		float dash = band(x, 0.06) * step(fract(v / 6.0), 0.34) * COLOR.r * (1.0 - quiet);
		float near_ = band(x, 0.05) * COLOR.r * cross_ * step(4.6, m) * step(m, 12.0);  // solid just before a crossing
		float zebra = span(m, 0.7, 3.0) * step(fract((x + half_w) / 0.857 + 0.25), 0.5) * step(abs(x), half_w - 0.1) * cross_;
		float stop = span(m, 3.6, 3.95) * step(side, -0.12) * step(abs(x), half_w - 0.3) * cross_;
		float yel = max(dash, near_);
		paint = max(max(edge, yel), max(zebra, stop));
		pcol = mix(white_col, yellow_col, step(max(max(edge, zebra), stop), yel) * step(0.001, yel));
	}
	// paint wears off on the stones and where people brake
	float grain = texture(tar_a, w / 3.0).g;
	float worn = smoothstep(0.30, 0.62, vnoise(w * 6.0) * 0.55 + vnoise(w * 1.3 + 4.0) * 0.6);
	paint *= mix(0.62, 0.97, worn) * (1.0 - smoothstep(0.10, 0.22, grain) * 0.25);
	c = mix(c, pcol * (0.86 + 0.14 * mid), paint);
	bump *= 1.0 - paint * 0.5;
	// rain: dark and shiny, puddles in the hollows
	float puddle = wet * smoothstep(0.62, 0.72, vnoise(w * 0.42 + 20.0));
	c *= 1.0 - wet * 0.38;
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.97, 0.75, paint), 0.32, wet);
	ROUGHNESS = mix(ROUGHNESS, 0.05, puddle);
	SPECULAR = wet * 0.55;
	vec3 nn = normalize(wnor * (wnor.y < 0.0 ? -1.0 : 1.0) + vec3(n.x, 0.0, -n.y) * bump * (1.0 - puddle) * 0.45);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
