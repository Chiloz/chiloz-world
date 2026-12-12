// Chiloz World atmosphere, shared by the sky (sky.gdshader) and everything that reflects it (water.gdshader).
// The values come from global shader parameters that scripts/atmos/sky.gd and weather.gd set every frame
// (declared in project.godot [shader_globals]), so the water always mirrors the sky you see.

global uniform vec3 atm_sun_dir;      // towards the sun (world space, normalised)
global uniform vec3 atm_moon_dir;     // towards the moon
global uniform vec4 atm_sun_col;      // sun light colour (rgb) and how much daylight (a: 0 night .. 1 day)
global uniform float atm_cloud;       // cloud cover 0 clear .. 1 overcast
global uniform float atm_storm;       // 0 .. 1 storm darkness
global uniform float atm_flash;       // lightning flash 0 .. 1
global uniform vec2 atm_wind_off;     // how far the wind has carried the clouds (m)
global uniform vec4 atm_wind;         // xy = wind direction (world x, z), z = strength 0..1, w = gust 0..1
global uniform float atm_rain;        // rain 0 .. 1
global uniform float atm_wet;         // how wet the ground is 0 .. 1
global uniform float atm_moon_phase;  // 0 new .. 0.5 full .. 1 new

float atm_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float atm_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(atm_hash12(i), atm_hash12(i + vec2(1.0, 0.0)), u.x),
		mix(atm_hash12(i + vec2(0.0, 1.0)), atm_hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float atm_fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 6; i++) {
		if (i >= octaves) break;
		v += a * atm_noise(p);
		p = r * p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

// The clear-sky colour in a direction: blue day, warm sunrise/sunset glow on the sun's side, deep blue night.
vec3 atm_air(vec3 dir) {
	vec3 s = atm_sun_dir;
	float up = clamp(dir.y, 0.0, 1.0);
	float day = smoothstep(-0.12, 0.25, s.y);
	float low = exp(-abs(s.y) * 7.0) * smoothstep(-0.3, -0.02, s.y);           // sun near the horizon
	vec2 dh = normalize(dir.xz + vec2(1e-4));
	vec2 sh = normalize(s.xz + vec2(1e-4));
	float side = dot(dh, sh) * 0.5 + 0.5;                                          // 1 = looking toward the sun
	float hz = pow(1.0 - up, 4.0);                                                 // near the horizon

	vec3 zen_day = vec3(0.16, 0.36, 0.78);
	vec3 hor_day = vec3(0.60, 0.75, 0.92);
	vec3 zen_night = vec3(0.004, 0.008, 0.022);
	vec3 hor_night = vec3(0.018, 0.028, 0.058);
	vec3 col = mix(mix(zen_night, zen_day, day), mix(hor_night, hor_day, day), hz);
	// sunrise / sunset: orange and red near the sun, pink and violet away from it, a warm band low down
	vec3 glow = mix(vec3(0.55, 0.32, 0.48), vec3(1.0, 0.42, 0.12), pow(side, 3.0));
	col = mix(col, glow, low * hz * (0.35 + 0.65 * side));
	col += vec3(0.35, 0.16, 0.08) * low * pow(side, 6.0) * (1.0 - up);
	col = mix(col, col * vec3(0.85, 0.8, 1.0), low * up * 0.6);                    // zenith deepens at dusk
	// the moon's soft halo at night
	float md = max(dot(dir, atm_moon_dir), 0.0);
	col += vec3(0.05, 0.07, 0.11) * pow(md, 24.0) * (1.0 - day) * smoothstep(-0.05, 0.1, atm_moon_dir.y);
	// sun halo (Mie)
	float sd = max(dot(dir, s), 0.0);
	col += atm_sun_col.rgb * (pow(sd, 10.0) * 0.25 + pow(sd, 120.0) * 0.6) * smoothstep(-0.1, 0.05, s.y);
	return col;
}

// Cloud layer as seen in direction dir: x = coverage 0..1, y = lit 0..1 (thin and sunny vs thick and dark).
vec2 atm_clouds(vec3 dir, int octaves, bool shade) {
	if (dir.y <= 0.0) return vec2(0.0);
	vec2 p = dir.xz / (dir.y + 0.08) * 1.4 + atm_wind_off * 0.0035;
	float cover = clamp(atm_cloud + atm_storm * 0.35 + atm_rain * 0.1, 0.0, 1.3);
	float d = atm_fbm(p, octaves);
	d += (atm_noise(p * 0.23 + 3.1) - 0.5) * 0.25;                                   // big weather systems
	float c = smoothstep(0.78 - cover * 0.62, 1.02 - cover * 0.45, d);
	float lit = 1.0 - c * 0.45;
	if (shade) {
		float d2 = atm_fbm(p + normalize(atm_sun_dir.xz + vec2(1e-4)) * 0.12, max(octaves - 2, 2));
		lit = clamp(1.0 - (d2 - d + 0.08) * 3.0, 0.25, 1.0) * (1.0 - c * 0.3);
	}
	c *= smoothstep(0.0, 0.12, dir.y);
	return vec2(c, lit);
}

// The full sky colour: air + clouds (+ storm darkening and lightning). Used by the water's reflections.
vec3 atm_sky(vec3 dir, int octaves) {
	vec3 col = atm_air(dir);
	vec2 cl = atm_clouds(dir, octaves, false);
	float day = atm_sun_col.a;
	vec3 cloud_lit = mix(vec3(0.03, 0.035, 0.05), atm_sun_col.rgb * 0.9 + vec3(0.12, 0.14, 0.18), day);
	cloud_lit = mix(cloud_lit, cloud_lit * vec3(0.32, 0.34, 0.38), atm_storm);
	col = mix(col, cloud_lit * cl.y, cl.x);
	col = mix(col, col * vec3(0.45, 0.48, 0.55) + vec3(0.02), atm_storm * 0.8);
	col += vec3(0.6, 0.65, 0.8) * atm_flash * (0.4 + cl.x);
	return col;
}
