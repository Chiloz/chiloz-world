// The floors under the water (scripts/atmos/deepwater.gd): the seabed off Samfya Beach, the park lake's bowl and
// the pools. mode 0 = sea (sand -> seagrass -> reef rock -> dark deep silt by depth), 1 = lake (mud, pebbles),
// 2 = pool (tiles with a lane line). Caustics (the dancing light nets) show in shallow water by day.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform float mode = 0.0;
uniform float surface_y = -0.323;
uniform float caustics = 1.0;       // Settings -> Under water effects
uniform vec4 tile_a : source_color = vec4(0.82, 0.92, 0.96, 1.0);
uniform vec4 tile_b : source_color = vec4(0.12, 0.3, 0.6, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float caustic(vec2 p, float t) {
	// two layers of warped cells: bright thin lines where they meet
	float c = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (1.2 + float(i) * 0.7) + vec2(sin(t * 0.7 + p.y * 0.8), cos(t * 0.6 + p.x * 0.7)) * 0.35;
		vec2 g = floor(q);
		vec2 f = fract(q);
		float m1 = 8.0;
		float m2 = 8.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 o = vec2(float(x), float(y));
				vec2 h = vec2(atm_hash12(g + o + float(i) * 11.0), atm_hash12(g + o + 5.3 + float(i) * 7.0));
				h = 0.5 + 0.45 * sin(t * (0.9 + float(i) * 0.4) + 6.2831 * h);
				float d = length(o + h - f);
				if (d < m1) { m2 = m1; m1 = d; } else if (d < m2) { m2 = d; }
			}
		}
		c += pow(clamp(1.0 - (m2 - m1) * 4.0, 0.0, 1.0), 9.0);
	}
	return c;
}

void fragment() {
	float depth = max(surface_y - wpos.y, 0.0);
	float n1 = atm_fbm(wpos.xz * 0.15, 4);
	float n2 = atm_noise(wpos.xz * 1.3);
	vec3 col;
	float rough = 0.9;
	if (mode < 0.5) {
		vec3 sand = mix(vec3(0.78, 0.7, 0.52), vec3(0.66, 0.58, 0.42), n2 * 0.6 + n1 * 0.4);
		// sand ripples near the shore
		sand *= 0.92 + 0.08 * sin(wpos.x * 2.2 + n1 * 6.0);
		vec3 grass = mix(vec3(0.16, 0.26, 0.12), vec3(0.3, 0.36, 0.16), n2);
		vec3 rock = mix(vec3(0.36, 0.33, 0.3), vec3(0.5, 0.42, 0.36), n2);
		rock = mix(rock, vec3(0.62, 0.36, 0.38), smoothstep(0.62, 0.75, atm_noise(wpos.xz * 0.6)) * 0.7);   // coral
		vec3 silt = mix(vec3(0.14, 0.16, 0.17), vec3(0.22, 0.22, 0.2), n2);
		col = sand;
		col = mix(col, grass, smoothstep(2.0, 3.5, depth) * (1.0 - smoothstep(5.5, 7.0, depth)) * smoothstep(0.45, 0.6, n1));
		col = mix(col, rock, smoothstep(5.5, 7.5, depth));
		col = mix(col, silt, smoothstep(10.0, 30.0, depth));
		col = mix(col, rock * 0.7, smoothstep(0.55, 0.85, 1.0 - wnrm.y) * step(5.0, depth));     // cliff faces
	} else if (mode < 1.5) {
		vec3 mud = mix(vec3(0.3, 0.27, 0.2), vec3(0.2, 0.2, 0.15), n1);
		vec3 pebble = mix(vec3(0.5, 0.47, 0.42), vec3(0.38, 0.36, 0.32), n2);
		col = mix(pebble, mud, smoothstep(0.8, 2.5, depth));
		col = mix(col, col * vec3(0.7, 0.85, 0.6), smoothstep(0.55, 0.7, n1) * smoothstep(1.0, 2.0, depth));
	} else {
		// tiles: pick the two axes along the surface
		vec3 a = abs(wnrm);
		vec2 uv = a.y > 0.5 ? wpos.xz : (a.x > a.z ? wpos.zy : wpos.xy);
		vec2 g = fract(uv / 0.25);
		float grout = 1.0 - smoothstep(0.03, 0.06, min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y)));
		col = mix(tile_a.rgb * (0.94 + 0.06 * atm_hash12(floor(uv / 0.25))), vec3(0.55, 0.62, 0.66), grout * 0.7);
		if (a.y > 0.5) {
			float lane = smoothstep(0.18, 0.15, abs(fract(wpos.x / 4.0) - 0.5) * 4.0);
			col = mix(col, tile_b.rgb, lane * 0.9);
		}
		rough = 0.35;
	}
	if (caustics > 0.5 && depth > 0.02) {
		float c = caustic(wpos.xz * 1.5, TIME * 1.1);
		float k = (1.0 - smoothstep(0.5, 10.0, depth)) * atm_sun_col.a * (1.0 - atm_cloud * 0.7) * smoothstep(0.0, 0.2, atm_sun_dir.y);
		EMISSION = vec3(0.7, 0.9, 0.85) * c * k * 0.32 * clamp(wnrm.y, 0.2, 1.0);
	}
	ALBEDO = col * (1.0 - atm_wet * 0.0);
	ROUGHNESS = rough;
}
