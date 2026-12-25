// Snow lying on things (2026-12-25): a second pass over the world's own materials (next_pass), only where the surface looks up AND nothing
// is above it (snow_map: height of the first thing seen from the sky). So roofs and streets are white and the floor of the mall is not.
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled;
uniform sampler2D snow_map : filter_nearest, repeat_disable;
uniform vec2 map_origin = vec2(-520.0);
uniform float map_size = 1040.0;
uniform float cover = 1.0;
varying vec3 wp;
varying float up;

float n2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(0.0, 1.0, 57.0, 58.0) + mod(i.x + i.y * 57.0, 4096.0)) * 4375.85);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	float a = smoothstep(0.55, 0.85, up);
	if (a < 0.01) discard;
	float n = n2(wp.xz * 0.55) * 0.65 + n2(wp.xz * 2.7) * 0.35;
	vec2 u = (wp.xz + (vec2(n2(wp.xz * 3.1), n2(wp.zx * 3.1 + 9.0)) - 0.5) * 0.9 - map_origin) / map_size;
	if (any(lessThan(u, vec2(0.0))) || any(greaterThan(u, vec2(1.0)))) discard;
	a *= step(texture(snow_map, u).r - 0.45, wp.y);
	vec2 e = vec2(1.1 / map_size, 0.0);                      // a roof within a metre: a gap in the map, not open sky (no patches on floors)
	float roof = max(max(texture(snow_map, u + e.xy).r, texture(snow_map, u - e.xy).r), max(texture(snow_map, u + e.yx).r, texture(snow_map, u - e.yx).r));
	a *= 1.0 - step(wp.y + 1.9, roof);
	ALBEDO = vec3(0.86, 0.90, 0.98) * (0.93 + 0.07 * n);
	ROUGHNESS = 0.95;
	ALPHA = a * clamp(cover * 1.5 - n * (1.6 - cover) * 0.9, 0.0, 0.96);
}
