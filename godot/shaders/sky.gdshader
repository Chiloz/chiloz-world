// Chiloz World sky: day/night air colours, a sun that crosses the sky, a moon with phases, stars and the
// Milky Way that turn with the night, and clouds that drift with the wind and thicken with the weather.
// Driven by scripts/atmos/sky.gd and weather.gd through global shader parameters (atmos.gdshaderinc).
// Works on the GL Compatibility renderer.
shader_type sky;
render_mode use_debanding;

#include "res://shaders/atmos.gdshaderinc"

uniform int cloud_octaves = 5;          // 0 = clouds off (Settings), 3 medium, 5 high
uniform bool cloud_shading = true;      // self-shadowed clouds (High)
uniform bool stars = true;
uniform float star_turn = 0.0;          // the night sky's rotation (radians), from the time of day
uniform float sun_size = 0.9995;        // cos of the sun's radius
uniform float moon_size = 0.035;        // the moon's radius (radians, drawn larger than life)

vec3 rot_x(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z); }
vec3 rot_z(vec3 v, float a) { float c = cos(a), s = sin(a); return vec3(c * v.x - s * v.y, s * v.x + c * v.y, v.z); }

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// one layer of stars on a 3D grid of cells around the viewer
vec3 star_layer(vec3 d, float k, float size) {
	vec3 q = d * k;
	vec3 c = floor(q);
	float h = hash13(c);
	if (h < 0.82) return vec3(0.0);
	vec3 o = vec3(hash13(c + 7.1), hash13(c + 3.7), hash13(c + 11.3)) * 0.8 + 0.1;
	float dist = length(fract(q) - o);
	float b = smoothstep(size, 0.0, dist) * pow((h - 0.82) / 0.18, 2.5);
	float tw = 0.75 + 0.25 * sin(TIME * (1.5 + h * 4.0) + h * 40.0);
	vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.86, 0.7), hash13(c + 5.0));
	return tint * b * tw;
}

void sky() {
	vec3 dir = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		COLOR = atm_sky(dir, 2);
	} else {
		vec3 s = atm_sun_dir;
		float day = atm_sun_col.a;
		vec3 col = atm_air(dir);
		float up = smoothstep(-0.02, 0.08, dir.y);
		// ---- night sky: stars and the Milky Way, turning around the south celestial pole
		float dark = clamp(1.0 - smoothstep(-0.2, 0.05, s.y), 0.0, 1.0);
		if (stars && dark > 0.01) {
			vec3 nd = rot_x(dir, -0.23);                   // Zambia is ~13 degrees south: the pole sits low in the south
			nd = rot_z(nd, star_turn);
			vec3 st = star_layer(nd, 90.0, 0.11) * 2.2 + star_layer(nd, 220.0, 0.16) * 1.1;
			// Milky Way: a soft band with dark dust lanes
			vec3 mwn = normalize(vec3(0.3, 0.55, 0.78));
			float b = dot(nd, mwn);
			float band = exp(-b * b / 0.035);
			float dust = atm_fbm(vec2(atan(nd.z, nd.x) * 3.0, nd.y * 6.0), 4);
			float mw = band * smoothstep(0.35, 0.75, dust) * (0.6 + 0.4 * atm_fbm(nd.xz * 18.0, 3));
			vec3 mwc = vec3(0.09, 0.085, 0.11) * mw + vec3(0.03, 0.025, 0.04) * band;
			st += star_layer(nd, 420.0, 0.22) * band * 1.6;
			float ext = smoothstep(0.0, 0.25, dir.y);    // stars fade into the haze near the horizon
			float moon_glare = 1.0 - 0.6 * pow(max(dot(dir, atm_moon_dir), 0.0), 6.0) * smoothstep(0.0, 0.1, atm_moon_dir.y);
			col += (st + mwc) * dark * ext * moon_glare * (1.0 - atm_cloud * 0.85);
		}
		// ---- the sun's disc
		float sd = dot(dir, s);
		float disc = smoothstep(sun_size - 0.00012, sun_size + 0.00005, sd);
		col += atm_sun_col.rgb * disc * 14.0 * up * (1.0 - atm_cloud * 0.6);
		// ---- the moon, lit from the side by the phase (new 0 / full 0.5)
		vec3 m = atm_moon_dir;
		float md = acos(clamp(dot(dir, m), -1.0, 1.0));
		if (md < moon_size * 1.2) {
			vec3 r = normalize(cross(m, vec3(0.0, 1.0, 0.0)) + vec3(1e-4));
			vec3 u = cross(r, m);
			vec2 uv = vec2(dot(dir - m, r), dot(dir - m, u)) / moon_size;
			float rr = dot(uv, uv);
			if (rr < 1.0) {
				vec3 n = vec3(uv, sqrt(1.0 - rr));
				float ph = atm_moon_phase * 6.2831853;
				vec3 L = vec3(sin(ph), 0.0, -cos(ph));         // the sun's light across the moon
				float lit = smoothstep(-0.06, 0.06, dot(n, L));
				float maria = 0.75 + 0.25 * atm_fbm(uv * 3.0 + 4.0, 4);
				vec3 mc = vec3(0.95, 0.93, 0.86) * maria * (lit * 1.6 + 0.025);
				float edge = smoothstep(1.0, 0.92, rr);
				float vis = up * (1.0 - 0.75 * day) * (1.0 - atm_cloud * 0.8);
				col = mix(col, mc + col * 0.3, edge * vis);
			}
		}
		// ---- clouds
		if (cloud_octaves > 0) {
			vec2 cl = atm_clouds(dir, cloud_octaves, cloud_shading);
			vec3 lit = mix(vec3(0.025, 0.03, 0.045), atm_sun_col.rgb * 0.95 + vec3(0.12, 0.14, 0.18), day);
			lit += vec3(0.05, 0.06, 0.09) * (1.0 - day) * smoothstep(0.0, 0.2, atm_moon_dir.y) * (0.3 + atm_moon_phase * 0.0);
			// silver lining toward the sun, warm undersides at sunrise / sunset
			float toward = pow(max(dot(dir, s), 0.0), 6.0);
			lit += atm_sun_col.rgb * toward * (1.0 - cl.x) * 0.8 * day;
			lit = mix(lit, lit * vec3(0.3, 0.32, 0.36), atm_storm);
			vec3 cc = lit * cl.y;
			cc += vec3(0.7, 0.75, 0.95) * atm_flash * cl.x * 1.5;
			col = mix(col, cc, cl.x);
		} else {
			col = mix(col, mix(vec3(0.03), vec3(0.6, 0.62, 0.66) * atm_sun_col.rgb, day) * 0.8, atm_cloud * 0.6 * up);
		}
		// overcast / storm grey-out
		col = mix(col, col * vec3(0.5, 0.52, 0.58) + vec3(0.015), atm_storm * 0.75);
		col += vec3(0.25, 0.27, 0.35) * atm_flash * 0.35;
		// below the horizon: dark ground haze (mostly hidden by the world and the fog)
		col = mix(mix(vec3(0.02, 0.025, 0.03), atm_air(vec3(dir.x, 0.0, dir.z)) * 0.6, 0.7), col, smoothstep(-0.12, 0.0, dir.y));
		COLOR = col;
	}
}
