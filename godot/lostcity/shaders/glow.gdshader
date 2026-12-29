shader_type spatial;
render_mode unshaded;
uniform vec3 col : source_color = vec3(1.0, 0.6, 0.2);
uniform float power = 3.0;
varying vec3 wp; varying vec3 o;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; o = MODEL_MATRIX[3].xyz; }
void fragment() { float h = fract(sin(dot(floor(wp / 4.0 + 0.01), vec3(12.9, 78.2, 37.7))) * 43758.5); float f = 0.8 + 0.2 * sin(TIME * (0.6 + h) + h * 40.0); ALBEDO = col * power * f * (0.55 + 0.75 * h); }
