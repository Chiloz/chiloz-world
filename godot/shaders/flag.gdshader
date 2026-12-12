// A cloth flag that streams and ripples in the global wind (scripts/atmos/flags.gd turns the pole toward the wind).
// The mesh is a PlaneMesh standing up (x = along the flag from the pole, y = up); UV.x = 0 at the pole.
shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/atmos.gdshaderinc"

uniform vec4 top_col : source_color = vec4(0.85, 0.1, 0.08, 1.0);
uniform vec4 bottom_col : source_color = vec4(0.98, 0.82, 0.1, 1.0);
uniform float length_m = 1.4;

void vertex() {
	float u = UV.x;
	float s = clamp(atm_wind.z, 0.05, 1.0);
	float sp = 3.0 + s * 9.0;
	float amp = (0.05 + 0.22 * (1.0 - s * 0.5)) * u;               // limp flags hang and flop, taut ones ripple
	float wave = sin(u * 9.0 - TIME * sp) * amp + sin(u * 17.0 - TIME * sp * 1.6) * amp * 0.3;
	VERTEX.z += wave;
	VERTEX.y -= (1.0 - s) * u * u * length_m * 0.55;                 // hangs down when the wind drops
	VERTEX.x *= 0.55 + 0.45 * s + 0.0;
	NORMAL = normalize(vec3(-cos(u * 9.0 - TIME * sp) * amp * 9.0 / length_m, 0.0, 1.0));
}

void fragment() {
	ALBEDO = UV.y < 0.5 ? top_col.rgb : bottom_col.rgb;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.3);
}
