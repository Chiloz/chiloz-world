shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, shadows_disabled;
varying float a;
void vertex() { vec3 b = vec3(46.0, 30.0, 46.0), p = INSTANCE_CUSTOM.xyz * b + vec3(TIME * 0.35, -TIME * 0.22, TIME * 0.2) + vec3(sin(TIME * 0.4 + INSTANCE_CUSTOM.w * 40.0), 0.0, 0.0) * 0.6; vec3 c = CAMERA_POSITION_WORLD; p = mod(p - c + b * 0.5, b) - b * 0.5; float d = length(p); a = smoothstep(23.0, 8.0, d) * smoothstep(0.8, 2.5, d); vec3 v = (VIEW_MATRIX * vec4(c + p, 1.0)).xyz + vec3(VERTEX.xy, 0.0) * mix(0.012, 0.04, pow(INSTANCE_CUSTOM.w, 6.0)); POSITION = PROJECTION_MATRIX * vec4(v, 1.0); }
void fragment() { float d = length(UV - 0.5) * 2.0; ALBEDO = vec3(0.55, 0.85, 0.9) * smoothstep(1.0, 0.1, d) * a * 0.38; }
