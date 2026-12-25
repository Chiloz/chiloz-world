// Fairy lights (2026-12-25): one MultiMesh of little bulbs, colour per bulb, each blinks slowly in its own time; brighter at night.
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float night = 0.0;
varying vec3 c;
void vertex() {
	float h = fract(dot(MODEL_MATRIX[3].xyz, vec3(12.99, 78.23, 37.72)));
	float t = 0.62 + 0.38 * sin(TIME * (1.2 + h * 1.6) + h * 40.0);
	c = COLOR.rgb * mix(0.75, 2.6, night) * mix(1.0, t, 0.85);
}
void fragment() { ALBEDO = c; }
