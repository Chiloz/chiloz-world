// The view under water (water.gd puts this on a full-screen rectangle while the camera is below a surface):
// the picture wobbles a little, turns bluer/greener and darker the deeper you are, light rays slant down from the
// surface near the top, and the edges fall into murk. Settings -> Atmosphere -> Under water effects (off = tint only).
shader_type canvas_item;

#include "res://shaders/atmos.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float depth = 0.0;          // metres under the surface
uniform float amount = 0.0;         // 0 above water .. 1 under
uniform vec4 tint : source_color = vec4(0.05, 0.32, 0.38, 1.0);
uniform float fx = 1.0;             // rays and wobble on/off

void fragment() {
	vec2 uv = SCREEN_UV;
	if (fx > 0.5) {
		uv += vec2(sin(uv.y * 18.0 + TIME * 1.7), cos(uv.x * 14.0 + TIME * 1.3)) * 0.0025 * amount;
	}
	vec3 c = texture(screen_tex, uv).rgb;
	float day = atm_sun_col.a;
	float dd = clamp(depth / 35.0, 0.0, 1.0);
	vec3 deepc = mix(tint.rgb, vec3(0.005, 0.03, 0.07), dd);
	// absorb with depth (reds first) and wash toward the water's own colour
	c *= mix(vec3(1.0), vec3(0.35, 0.75, 0.9), clamp(0.4 + dd, 0.0, 1.0));
	c = mix(c, deepc * (0.25 + 0.75 * day), clamp(0.3 + dd * 0.45, 0.0, 0.72));
	c *= 1.0 - dd * 0.4;                          // darker with depth, but capped: you and the floor near you stay visible
	// light rays from the surface: slanted bands that sway, brightest near the top and in shallow water
	if (fx > 0.5) {
		float x = uv.x + (1.0 - uv.y) * 0.25 * atm_sun_dir.x;
		float rays = atm_noise(vec2(x * 18.0 + TIME * 0.15, TIME * 0.2)) * atm_noise(vec2(x * 7.0 - TIME * 0.1, 3.0));
		rays = smoothstep(0.25, 0.7, rays) * pow(1.0 - uv.y, 1.6) * (1.0 - smoothstep(2.0, 22.0, depth));
		c += vec3(0.5, 0.75, 0.75) * rays * 0.35 * day * (1.0 - atm_cloud * 0.6);
	}
	// murky edges
	float vig = smoothstep(1.25, 0.35, length(uv - 0.5) * 1.6);
	c *= mix(1.0, vig, 0.55 * amount);
	vec3 above = texture(screen_tex, SCREEN_UV).rgb;
	COLOR = vec4(mix(above, c, amount), 1.0);
}
