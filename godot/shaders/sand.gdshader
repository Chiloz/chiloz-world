// Play-test 1, bug 8: Samfya Beach sand (scripts/atmos/beach.gd builds the strip, ~40 m wide, over the ground).
//  - Poly Haven "Aerial Beach 01" (Rob Tuytel, CC0): colour, normal and roughness, sampled twice at different scales
//    and angles so the tiling does not show, warmed to the Zambian lake-shore sand colour
//  - wet, darker, shinier sand along the waterline; the edge of the wet band moves with the waves, with a lace of foam
//  - the whole beach darkens in the rain (atm_wet)
//  - footprints: the last PRINTS steps of the player (beach.gd), pressed in and fading out over a minute
//  - the inland edge breaks up into grass (alpha scissor on noise: stays in the opaque pipeline, keeps shadows)
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://shaders/sand.gdshaderinc"
