// Play-test 1: Samfya Beach sand for the Low preset (see sand.gdshader / sand.gdshaderinc).
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#define SAND_CHEAP
#include "res://shaders/sand.gdshaderinc"
