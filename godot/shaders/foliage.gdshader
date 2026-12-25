// Trees that move with the wind (scripts/trees.gd puts this on every tree when Settings -> Wind sway is on).
// The whole tree bends away from the global wind (atm_wind), more at the top, swaying with gusts; leaves also flutter.
// Each tree has its own rhythm (from its position). Same look as the trees' own materials otherwise.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

#include "res://shaders/atmos.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform bool has_tex = false;
uniform bool use_vcol = false;
uniform bool leaf = false;
uniform float scissor = 0.4;
uniform float top = 10.0;          // the model's height in its own units
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float roughness_v = 0.85;
uniform float snow = 0.0;                                     // Christmas (scripts/world/xmas.gd)
varying float v_up;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = clamp(VERTEX.y / top, 0.0, 1.0);
	float scale = length(MODEL_MATRIX[1].xyz);
	float tall = top * scale;                                     // the tree's real height (m)
	float ph = dot(origin.xz, vec2(0.137, 0.173));
	float s = atm_wind.z;
	float gust = 0.6 + 0.4 * atm_wind.w;
	float sway = 0.55 + 0.45 * sin(TIME * (0.9 + s * 0.8) + ph);
	float bend = h * h * tall * (0.006 + 0.03 * s) * gust * sway;
	vec3 off = vec3(atm_wind.x, 0.0, atm_wind.y) * bend;
	// a little side-to-side wobble even on a calm day
	off += vec3(-atm_wind.y, 0.0, atm_wind.x) * sin(TIME * 1.7 + ph * 1.3) * h * h * tall * 0.004 * (0.3 + s);
	if (leaf) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		off += vec3(sin(TIME * 6.0 + wp.x * 1.7 + wp.y), sin(TIME * 7.3 + wp.z * 1.9) * 0.6, cos(TIME * 5.1 + wp.z * 1.3)) * 0.05 * (0.25 + s) * h;
	}
	off.y -= length(off.xz) * 0.25 * h;                           // bending also lowers the top a little
	v_up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
}

void fragment() {
	vec4 c = albedo;
	if (has_tex) c *= texture(albedo_tex, UV * uv_scale + uv_offset);
	if (use_vcol) c *= COLOR;
	c.rgb = mix(c.rgb, vec3(0.90, 0.93, 1.0), snow * (leaf ? 0.35 + 0.5 * smoothstep(-0.1, 0.7, v_up) : 0.9 * smoothstep(0.25, 0.7, v_up)));
	ALBEDO = c.rgb * (1.0 - atm_wet * 0.15);
	ROUGHNESS = mix(roughness_v, 0.45, atm_wet);
	if (leaf) {
		ALPHA = c.a;
		ALPHA_SCISSOR_THRESHOLD = scissor;
	}
}
