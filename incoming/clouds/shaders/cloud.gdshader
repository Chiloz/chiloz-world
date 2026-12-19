// cloud.gdshader - Godot 4.x spatial shader for the baked cloud GLBs (see tools/fix_clouds.py).
//
// Vertex colours baked into the meshes:   R = height 0..1 (base -> top)
//                                         G = baked ambient occlusion (1 = open, 0 = crevice)
//                                         B = side factor (sides ~1, tops/bottoms ~0)
// No real transparency is used (it is expensive and sorts badly): the soft silhouette is
// a dithered discard, which also plays nicely with visibility-range fading.
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_disabled, depth_draw_opaque;

group_uniforms colors;
uniform vec3 top_color : source_color = vec3(1.0, 1.0, 1.0);                    // #FFFFFF
uniform vec3 bottom_color : source_color = vec3(0.7216, 0.7686, 0.8392);        // #B8C4D6 bluish-grey belly
uniform float ao_strength : hint_range(0.0, 1.0) = 1.0;

group_uniforms lighting;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.5;
uniform vec3 sun_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float scatter_strength : hint_range(0.0, 4.0) = 1.0;
uniform float scatter_power : hint_range(1.0, 16.0) = 4.0;
uniform vec3 rim_color : source_color = vec3(0.85, 0.92, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;

group_uniforms shape;
uniform float wobble_amount : hint_range(0.0, 0.05) = 0.03;                     // hard-capped at 0.05 in vertex()
uniform bool soft_edges = true;
uniform float edge_softness : hint_range(0.05, 1.0) = 0.35;

group_uniforms day_night;
// 0.0 = midnight, 0.25 = dawn, 0.5 = noon, 0.75 = sunset, 1.0 = midnight again.
// Drive this from your day/night script: material.set_shader_parameter("time_of_day", t)
uniform float time_of_day : hint_range(0.0, 1.0) = 0.5;
uniform vec3 night_color : source_color = vec3(0.1647, 0.2000, 0.3137);         // #2A3350
uniform vec3 dawn_color : source_color = vec3(1.0, 0.8235, 0.6824);             // #FFD2AE soft orange
uniform vec3 noon_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 sunset_color : source_color = vec3(1.0, 0.7490, 0.6902);           // #FFBFB0 pink-orange
uniform vec3 night_sun : source_color = vec3(0.2000, 0.2800, 0.5000);           // cool moonlight
uniform vec3 dawn_sun : source_color = vec3(1.0, 0.5490, 0.2900);
uniform vec3 noon_sun : source_color = vec3(1.0, 0.9490, 0.8500);
uniform vec3 sunset_sun : source_color = vec3(1.0, 0.4800, 0.4000);

varying float v_height;
varying float v_ao;
varying float v_side;

const float BAYER4[16] = float[16](
	0.0, 8.0, 2.0, 10.0,
	12.0, 4.0, 14.0, 6.0,
	3.0, 11.0, 1.0, 9.0,
	15.0, 7.0, 13.0, 5.0
);

// night -> dawn -> noon -> sunset -> night
vec3 day_gradient(float t, vec3 night, vec3 dawn, vec3 noon, vec3 sunset) {
	t = fract(t);
	vec3 c = night;
	c = mix(c, dawn, smoothstep(0.18, 0.26, t));
	c = mix(c, noon, smoothstep(0.30, 0.40, t));
	c = mix(c, sunset, smoothstep(0.62, 0.72, t));
	c = mix(c, night, smoothstep(0.76, 0.86, t));
	return c;
}

void vertex() {
	v_height = COLOR.r;
	v_ao = COLOR.g;
	v_side = COLOR.b;
	// Puffy breathing, only on the sides, never more than 0.05 units.
	float amp = min(wobble_amount, 0.05);
	VERTEX += NORMAL * sin(TIME * 0.4 + VERTEX.x * 0.8 + VERTEX.z * 0.6) * amp * COLOR.b;
}

void fragment() {
	vec3 tod = day_gradient(time_of_day, night_color, dawn_color, noon_color, sunset_color);
	vec3 top = top_color * tod;
	vec3 bottom = bottom_color * tod;

	float h = smoothstep(0.0, 0.7, v_height);
	vec3 col = mix(bottom, top, h);
	col *= mix(1.0, mix(0.55, 1.0, v_ao), ao_strength);
	ALBEDO = col;
	ROUGHNESS = 1.0;

	// Soft fresnel rim.
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 3.0);
	EMISSION += rim * rim_color * tod * rim_strength;

	// Dithered soft silhouette (opaque pipeline, no sorting problems).
	if (soft_edges) {
		float edge_alpha = smoothstep(0.0, edge_softness, ndv);
		int bx = int(mod(FRAGCOORD.x, 4.0));
		int by = int(mod(FRAGCOORD.y, 4.0));
		float threshold = (BAYER4[by * 4 + bx] + 0.5) / 16.0;
		if (edge_alpha < threshold) {
			discard;
		}
	}
}

void light() {
	// Wrap lighting: soft terminator, no harsh dark side.
	float ndl = dot(NORMAL, LIGHT);
	float diff = clamp((ndl + light_wrap) / (1.0 + light_wrap), 0.0, 1.0);
	vec3 lit = LIGHT_COLOR * ATTENUATION;
	DIFFUSE_LIGHT += diff * lit / PI;

	// Fake back-scatter: glow along the sides when the sun is behind the cloud.
	vec3 sun = sun_tint * day_gradient(time_of_day, night_sun, dawn_sun, noon_sun, sunset_sun);
	float back = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), scatter_power);
	DIFFUSE_LIGHT += sun * lit * back * v_side * scatter_strength;
}
