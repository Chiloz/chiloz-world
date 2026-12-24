shader_type spatial;
// The fleet's paint (2026-12-24). One material for a whole ship: colour comes from the vertices, roughness and metal from UV
// (tools/boats/build_fleet.py). On top: hull plates, rust and salt under the scuppers, a wet and weedy waterline, and a band of
// chitenge cloth painted round the hull. All drawn in ship space, so it needs no textures and sails with her.
uniform float wl = 5.0;                 // the waterline, metres over the keel
uniform vec2 plates = vec2(0.0, 12.0);  // hull plates between these heights
uniform vec4 band = vec4(0.0);          // chitenge: from y, to y, from z, to z (0 = none)
uniform vec3 ca : source_color = vec3(0.85, 0.62, 0.18);
uniform vec3 cb : source_color = vec3(0.72, 0.29, 0.12);
uniform vec3 cc : source_color = vec3(0.05, 0.36, 0.26);
uniform vec3 cd : source_color = vec3(0.05, 0.12, 0.24);
uniform float night = 0.0;
varying vec3 op;
varying vec3 on;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), u.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), u.x), u.y);
}
vec3 chitenge(vec2 p) {                 // p.y 0..1 over the band, p.x in band heights
	float edge = step(0.86, abs(p.y - 0.5) * 2.0);
	vec2 q = vec2(p.x, (p.y - 0.07) / 0.86);
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	float odd = mod(id.x, 2.0);
	float d = abs(f.x) + abs(f.y);
	float r = length(f);
	vec3 bg = odd > 0.5 ? cc : cb;
	vec3 c = bg;
	c = mix(c, ca, step(d, 0.47));
	c = mix(c, cd, step(d, 0.38));
	c = mix(c, odd > 0.5 ? cb : cc, step(d, 0.27));
	c = mix(c, ca, step(r, 0.11));
	vec2 g = abs(f) - 0.5;              // petals in the corners
	c = mix(c, ca, step(length(g), 0.13));
	vec3 tri = mix(cd, ca, step(abs(fract(p.x * 6.0) - 0.5) * 2.0, 0.5));
	return mix(c, tri, edge);
}
void vertex() {
	op = VERTEX;
	on = NORMAL;
}
void fragment() {
	vec3 c = COLOR.rgb;
	float ro = UV.x;
	float me = UV.y;
	float side = smoothstep(0.35, 0.6, abs(on.x));
	float px = fwidth(op.z) + fwidth(op.y);
	if (band.y > band.x && op.y > band.x && op.y < band.y && op.z > band.z && op.z < band.w && side > 0.05) {
		float hgt = band.y - band.x;
		vec3 k = chitenge(vec2(op.z / hgt, (op.y - band.x) / hgt));
		float fade = smoothstep(band.z, band.z + 22.0, op.z + 6.0 * floor(h2(floor(vec2(op.z / hgt, 0.0))) * 2.0));
		vec3 mean = (ca + cb + cc + cd) * 0.25;
		c = mix(c, mix(k, mean, clamp(px / hgt * 3.0 - 0.3, 0.0, 1.0)), fade);
	}
	if (op.y > plates.x && op.y < plates.y && side > 0.05) {
		float row = floor(op.y / 2.4);
		float z = op.z / 9.0 + 0.5 * mod(row, 2.0);
		float see = clamp(1.0 - px * 6.0, 0.0, 1.0) * side;
		float seam = max(1.0 - smoothstep(0.0, 0.006, abs(fract(z + 0.5) - 0.5)), 1.0 - smoothstep(0.0, 0.02, abs(fract(op.y / 2.4 + 0.5) - 0.5)));
		c *= 1.0 - 0.22 * seam * see;
		c *= 0.965 + 0.05 * h2(vec2(floor(z), row));
		float st = smoothstep(0.62, 0.95, vn(vec2(op.z * 1.7, op.y * 0.16))) * smoothstep(plates.y, wl, op.y);
		c = mix(c, vec3(0.30, 0.13, 0.06), st * 0.28 * side);
		ro += st * 0.2;
	}
	c *= 0.93 + 0.1 * vn(op.xz * 0.35 + op.y * 0.7);
	float wet = 1.0 - smoothstep(0.0, 0.7, op.y - wl - 0.25 * vn(op.zy * 0.9));
	c = mix(c, c * 0.55, wet);
	c = mix(c, vec3(0.03, 0.07, 0.03), wet * 0.6 * smoothstep(0.35, 0.8, vn(op.zy * vec2(1.3, 3.0))));
	ro = mix(ro, 0.18, wet);
	ALBEDO = c;
	ROUGHNESS = clamp(ro, 0.04, 1.0);
	METALLIC = me;
	SPECULAR = 0.5;
	EMISSION = c * night * 0.035;        // the deck lamps' spill, so she is never a black hole on the water
}
