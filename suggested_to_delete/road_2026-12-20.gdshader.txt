shader_type spatial;
// N1 (2026-12-20): one asphalt for every road and junction (scripts/world/roadnet.gd).
// UV.x runs across the road (-1 left edge .. +1 right edge), UV.y along it in metres.
// COLOR.r = 1 where lane paint is allowed (0 at junctions, so lines stop cleanly at the plaza), COLOR.g = skirt (darker).
render_mode cull_disabled;

uniform vec3 tar_col : source_color = vec3(0.215, 0.222, 0.235);
uniform vec3 tar_light : source_color = vec3(0.31, 0.315, 0.325);
uniform vec3 edge_col : source_color = vec3(0.86, 0.85, 0.80);
uniform vec3 mid_col : source_color = vec3(0.93, 0.80, 0.35);
uniform vec3 shoulder_col : source_color = vec3(0.42, 0.38, 0.30);
uniform float wet = 0.0;

varying vec3 wpos;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 w = wpos.xz;
	float n = vnoise(w * 0.35) * 0.5 + vnoise(w * 1.7) * 0.3 + vnoise(w * 9.0) * 0.2;
	float grit = h21(floor(w * 40.0));
	vec3 c = mix(tar_col, tar_light, n * 0.55 + grit * 0.12);
	float u = UV.x, v = UV.y, paint = COLOR.r;
	// worn tyre tracks
	float track = smoothstep(0.22, 0.0, abs(abs(u) - 0.45));
	c *= 1.0 - track * 0.10;
	// dusty shoulders at the very edge
	c = mix(c, shoulder_col, smoothstep(0.93, 1.0, abs(u)) * 0.8);
	// edge lines + dashed centre line (3 m paint, 5 m gap), slightly worn
	float wear = 0.75 + 0.25 * vnoise(w * 3.0);
	float edge = smoothstep(0.012, 0.0, abs(abs(u) - 0.875) - 0.018) * paint;
	float dash = step(fract(v / 8.0), 0.375) * smoothstep(0.012, 0.0, abs(u) - 0.022) * paint;
	c = mix(c, edge_col, edge * 0.85 * wear);
	c = mix(c, mid_col, dash * 0.9 * wear);
	c *= 1.0 - COLOR.g * 0.45;
	ALBEDO = c * (1.0 - wet * 0.35);
	ROUGHNESS = mix(0.92, 0.35, wet) - (edge + dash) * 0.15;
	SPECULAR = 0.35 + wet * 0.3;
}
