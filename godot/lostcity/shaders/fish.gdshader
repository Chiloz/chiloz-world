shader_type spatial;
render_mode cull_disabled;
varying vec3 lp; varying float id;
void vertex() {
	id = INSTANCE_CUSTOM.x; float t = TIME * (0.055 + 0.02 * INSTANCE_CUSTOM.z) + id * TAU; float z = VERTEX.z + 0.45; lp = VERTEX;
	VERTEX.x += sin(TIME * 9.0 + id * 60.0 - z * 6.0) * 0.09 * z;
	float R = mix(14.0, 27.0, INSTANCE_CUSTOM.y), y = (INSTANCE_CUSTOM.w - 0.5) * 17.0 + sin(t * 3.0 + id * 9.0) * 2.0; float r = R + sin(t * 5.0) * 2.5;
	vec3 c = vec3(cos(t) * r, y, sin(t) * r * 0.72), f = normalize(vec3(-sin(t), 0.0, cos(t) * 0.72)), s = vec3(-f.z, 0.0, f.x);
	float k = 0.9 + INSTANCE_CUSTOM.z; VERTEX = c + (s * -VERTEX.x + vec3(0.0, VERTEX.y, 0.0) - f * VERTEX.z) * k; NORMAL = normalize(s * -NORMAL.x + vec3(0.0, NORMAL.y, 0.0) - f * NORMAL.z);
}
void fragment() { vec3 c = mix(vec3(0.75, 0.80, 0.82), vec3(0.06, 0.16, 0.25), smoothstep(-0.06, 0.1, lp.y)); c = mix(c, vec3(0.95, 0.55, 0.08), smoothstep(0.025, 0.0, abs(lp.y - 0.02))); if (!FRONT_FACING) NORMAL = -NORMAL; ALBEDO = c; METALLIC = 0.55; ROUGHNESS = 0.28; EMISSION = c * 0.05; }
