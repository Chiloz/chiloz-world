shader_type spatial;
render_mode blend_add, cull_disabled, depth_draw_never, unshaded;
varying float h; varying vec3 hue;
void vertex() { vec3 o = MODEL_MATRIX[3].xyz; float p = o.x * 0.3 + o.z * 0.2, b = sin(TIME * 1.7 + p); h = VERTEX.y; float k = smoothstep(1.1, -0.4, h); VERTEX.xz *= 1.0 + 0.16 * b * k * step(-0.3, h); VERTEX.x += sin(h * 1.4 + TIME * 1.1 + p) * 0.2 * max(-h, 0.0) * 0.6; VERTEX.y += b * 0.12; hue = mix(vec3(0.25, 0.75, 1.0), vec3(1.0, 0.35, 0.85), step(0.5, fract(p * 3.7))); }
void fragment() { float r = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 1.8); ALBEDO = hue * (0.10 + 0.9 * r) * mix(1.0, 0.45, smoothstep(0.0, -4.0, h)); ALPHA = 1.0; }
