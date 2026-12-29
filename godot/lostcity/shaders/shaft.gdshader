shader_type spatial;
render_mode blend_add, cull_disabled, depth_draw_never, unshaded, fog_disabled, shadows_disabled;
uniform float power = 0.1; varying float id; varying float cam;
void vertex() { id = INSTANCE_CUSTOM.x; vec3 o = MODEL_MATRIX[3].xyz, up = normalize(vec3(0.30, 0.90, 0.31)), side = normalize(cross(up, CAMERA_POSITION_WORLD - o)); vec3 w = o + side * VERTEX.x * INSTANCE_CUSTOM.y * mix(1.5, 0.7, UV.y) + up * VERTEX.y * 330.0; cam = length(w - CAMERA_POSITION_WORLD); VERTEX = w; POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0); }
void fragment() { float x = UV.x * 2.0 - 1.0; float s = 0.55 + 0.45 * sin(UV.x * 23.0 + id * 50.0 + TIME * 0.35) * sin(UV.x * 11.0 - TIME * 0.22 + id * 20.0); float e = pow(1.0 - x * x, 2.0), v = smoothstep(1.0, 0.45, UV.y) * smoothstep(0.0, 0.1, UV.y); ALBEDO = vec3(0.35, 0.85, 1.0) * e * s * v * power * (0.6 + 0.4 * sin(TIME * 0.3 + id * 30.0)) * smoothstep(12.0, 80.0, cam) * exp(-cam / 420.0); }
