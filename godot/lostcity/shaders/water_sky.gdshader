shader_type sky;
uniform vec3 deep : source_color = vec3(0.004, 0.035, 0.07);
void sky() { float y = EYEDIR.y; vec3 c = mix(deep, vec3(0.006, 0.085, 0.16), smoothstep(-0.25, 0.45, y)); c = mix(c, vec3(0.05, 0.36, 0.50), smoothstep(0.35, 1.0, y)); float s = max(dot(EYEDIR, normalize(vec3(0.30, 0.90, 0.31))), 0.0); COLOR = c + vec3(0.4, 0.9, 1.0) * (pow(s, 6.0) * 0.35 + pow(s, 60.0) * 1.2); }
