// Christmas snow (2026-12-25), animated on the GPU like the rain: every instance is a flake in a box that wraps round the camera.
// snow_map (world/snow_map.res): the height of the first thing seen from the sky, 1 m cells: no flake falls through a roof.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform;
#include "res://shaders/atmos.gdshaderinc"
uniform vec3 box = vec3(44.0, 24.0, 44.0);
uniform float amount = 1.0;
uniform float shelter = 0.0;
uniform sampler2D snow_map : filter_nearest, repeat_disable;
uniform vec2 map_origin = vec2(-520.0);
uniform float map_size = 1040.0;
varying float v_a;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;
	float h = fract(seed.x * 13.1 + seed.y * 7.3 + seed.z * 3.7);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = seed * box;
	p.y -= TIME * (0.9 + 0.8 * h);
	p.xz += atm_wind.xy * (0.25 + atm_wind.z * 2.5) * TIME;
	p.xz += vec2(sin(TIME * (0.6 + h) + h * 40.0), cos(TIME * (0.5 + h * 0.8) + h * 70.0)) * 0.45;
	vec3 lo = cam - box * 0.5;
	p = lo + mod(p - lo, box);
	float d = length(p - cam);
	v_a = step(h, amount) * smoothstep(0.5, 1.6, d) * (1.0 - smoothstep(box.x * 0.36, box.x * 0.5, d));
	vec2 u = (p.xz - map_origin) / map_size;
	if (all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)))) v_a *= step(textureLod(snow_map, u, 0.0).r, p.y);
	else v_a *= 1.0 - shelter * (1.0 - smoothstep(5.0, 11.0, d));
	float s = (0.03 + 0.038 * fract(h * 17.0)) * (1.0 + d * 0.035);
	if (v_a <= 0.001) p = cam + vec3(0.0, -1000.0, 0.0);
	vec3 v = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	v.xy += (UV * 2.0 - 1.0) * s;
	VERTEX = v;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float day = atm_sun_col.a;
	ALBEDO = mix(vec3(0.42, 0.47, 0.6), vec3(0.97, 0.98, 1.0), day);
	ALPHA = v_a * (1.0 - smoothstep(0.35, 1.0, r)) * 0.95;
}
