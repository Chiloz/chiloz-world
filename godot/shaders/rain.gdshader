// Rain streaks, animated entirely on the GPU: each instance of the MultiMesh is one drop whose start point
// (instance origin, 0..1 in a box) falls and drifts with the wind; the box wraps around the camera, so the rain is
// fixed in the world (you walk through it) and never runs out. Drops beyond the current rain amount are hidden.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform vec3 box = vec3(36.0, 22.0, 36.0);
uniform float fall_speed = 9.5;
uniform float amount = 1.0;          // rain x quality (rain.gd)
uniform float shelter = 0.0;         // 1 = under a roof: hide drops near the camera
uniform sampler2D roof_map : filter_nearest, repeat_disable;   // height of the first surface seen from the sky (rain.gd)
uniform vec2 roof_origin = vec2(0.0);
uniform float roof_size = 48.0;
uniform float roof_on = 0.0;

varying float v_alpha;

void vertex() {
	vec3 seed = MODEL_MATRIX[3].xyz;                 // 0..1 per drop
	float h = fract(seed.x * 13.1 + seed.y * 7.3 + seed.z * 3.7);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 wv = atm_wind.xy * (0.5 + atm_wind.z * 7.0);
	float sp = fall_speed * (0.85 + 0.3 * h);
	vec3 p = seed * box;
	p.y -= TIME * sp;
	p.xz += wv * TIME;
	vec3 lo = cam - box * 0.5;
	p = lo + mod(p - lo, box);
	// streak along the drop's velocity, turned to face the camera
	vec3 vel = normalize(vec3(wv.x, -sp, wv.y));
	vec3 to_cam = normalize(cam - p);
	vec3 side = normalize(cross(vel, to_cam)) * 0.012;
	float len = 0.45 + 0.35 * h;
	vec3 wp = p + side * (UV.x * 2.0 - 1.0) + vel * len * (UV.y - 0.5);
	v_alpha = step(h, amount) * (0.16 + 0.12 * h);
	float d = length(p - cam);
	v_alpha *= smoothstep(0.6, 2.0, d) * (1.0 - smoothstep(box.x * 0.35, box.x * 0.5, d));
	v_alpha *= 1.0 - shelter * (1.0 - smoothstep(4.0, 9.0, d)) * (1.0 - roof_on);
	// drops stop at the first surface from the sky: roofs, awnings, bridges - and the ground itself
	vec2 ru = (p.xz - roof_origin) / roof_size;
	if (roof_on > 0.5 && all(greaterThanEqual(ru, vec2(0.0))) && all(lessThan(ru, vec2(1.0)))) {
		float roof = textureLod(roof_map, ru, 0.0).r;
		v_alpha *= step(roof - 0.2, p.y - len * 0.5);
	}
	if (v_alpha <= 0.001) wp = cam + vec3(0.0, -1000.0, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float day = atm_sun_col.a;
	vec3 c = mix(vec3(0.22, 0.25, 0.32), vec3(0.78, 0.82, 0.88), day) * (1.0 - atm_storm * 0.35) + vec3(0.6) * atm_flash;
	ALBEDO = c;
	ALPHA = v_alpha * edge * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.7, UV.y);
}
