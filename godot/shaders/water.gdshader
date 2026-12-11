// Chiloz World water: sea, lake, stream and pools share it (colours set per body by tools/world_import.gd).
// Gentle rolling waves, a fresnel edge that turns to sky at grazing angles, sparkle from the sun.
// Works on the GL Compatibility renderer (laptops, phones, web).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec4 shallow : source_color = vec4(0.16, 0.62, 0.66, 1.0);
uniform vec4 deep : source_color = vec4(0.03, 0.2, 0.36, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.62, 0.78, 0.92, 1.0);
uniform float wave_height = 0.12;
uniform float wave_scale = 0.08;
uniform float speed = 0.6;
uniform float alpha = 0.86;
uniform float fall = 0.0;        // G6: 1 = a waterfall curtain (white streaks pouring down)

varying vec3 wpos;

float wave(vec2 p, float t) {
	return sin(p.x * 1.0 + t) * 0.5 + sin(p.y * 1.3 - t * 0.8) * 0.35 + sin((p.x + p.y) * 2.1 + t * 1.6) * 0.15;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * speed;
	vec2 p = wpos.xz * wave_scale;
	VERTEX.y += wave(p, t) * wave_height * (1.0 - fall);
}

void fragment() {
	float t = TIME * speed;
	vec2 p = wpos.xz * wave_scale * 4.0;
	// normal from small ripples (finite differences of two wave layers)
	float e = 0.15;
	float h0 = wave(p, t * 1.7) + 0.5 * wave(p * 2.3 + 7.0, -t * 2.1);
	float hx = wave(p + vec2(e, 0.0), t * 1.7) + 0.5 * wave((p + vec2(e, 0.0)) * 2.3 + 7.0, -t * 2.1);
	float hz = wave(p + vec2(0.0, e), t * 1.7) + 0.5 * wave((p + vec2(0.0, e)) * 2.3 + 7.0, -t * 2.1);
	vec3 n_world = normalize(vec3(h0 - hx, e * 3.0, h0 - hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	vec3 body = mix(shallow.rgb, deep.rgb, clamp(0.55 + h0 * 0.12, 0.0, 1.0));
	ALBEDO = mix(body, sky_tint.rgb, fres * 0.65);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.9;
	ALPHA = mix(alpha, 1.0, fres);
	if (fall > 0.5) {
		float col = floor((wpos.x * 0.8 + wpos.z * 0.6) * 5.0);          // thin vertical ropes of water, each its own speed
		float h = fract(sin(col * 12.9898) * 43758.5453);
		float streak = fract(wpos.y * (0.22 + h * 0.18) + TIME * (1.5 + h * 1.1) + h * 7.0);
		float foam = smoothstep(0.15, 1.0, streak) * (0.55 + 0.45 * h) + 0.2;
		ALBEDO = mix(vec3(0.62, 0.78, 0.82), vec3(0.95, 0.98, 1.0), foam);
		ROUGHNESS = 0.3;
		ALPHA = clamp(0.5 + 0.4 * foam, 0.0, 0.95);
	}
}
