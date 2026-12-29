// shared underwater light: real caustics, inside the sun's own shadow, plus three sided stone mapping
uniform sampler2D caustics : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float caustic_power = 1.0;
const vec3 SUN = vec3(0.30, 0.90, 0.31);
vec3 caustic(vec3 w, float t) {
	vec2 p = w.xz - SUN.xz / SUN.y * w.y;
	vec2 a = p / 27.0 + vec2(t * 0.013, t * 0.009), b = p / 19.0 + vec2(-t * 0.011, t * 0.014);
	vec2 s = vec2(0.0016, 0.0);
	float r = min(texture(caustics, a + s).r, texture(caustics, b + s).g);
	float g = min(texture(caustics, a).r, texture(caustics, b).g);
	float c = min(texture(caustics, a - s).r, texture(caustics, b - s).g);
	return (vec3(r, g, c) * 6.5 + texture(caustics, p / 61.0 + t * 0.004).b * 0.55) * caustic_power;
}
vec3 tri_w(vec3 n) { vec3 b = pow(abs(n), vec3(5.0)); return b / (b.x + b.y + b.z); }
vec4 tri(sampler2D s, vec3 p, vec3 b) { return texture(s, p.zy) * b.x + texture(s, p.xz) * b.y + texture(s, p.xy) * b.z; }
vec3 tri_n(sampler2D s, vec3 p, vec3 n, vec3 b, float k) {
	vec3 x = texture(s, p.zy).xyz * 2.0 - 1.0, y = texture(s, p.xz).xyz * 2.0 - 1.0, z = texture(s, p.xy).xyz * 2.0 - 1.0;
	return normalize(n + k * (vec3(0.0, x.y, x.x) * b.x + vec3(y.x, 0.0, y.y) * b.y + vec3(z.x, z.y, 0.0) * b.z));
}
