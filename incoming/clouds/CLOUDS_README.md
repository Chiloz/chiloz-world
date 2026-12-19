# Cloud fix pack - what's in here

    tools/fix_clouds.py          Prompt 1: rebuilds the 9 GLBs (run from project root)
    tools/clouds_preview.png     3x3 contact sheet of the fixed meshes
    tools/godot_render_*.png     real Godot renders of the shader (noon / sunset)
    assets/clouds/*.glb          the 9 FIXED clouds (drop-in, already generated)
    shaders/cloud.gdshader       Prompt 2: cloud shader
    scenes/clouds/Cloud.tscn/.gd         one cloud (LODs, drift, shared material)
    scenes/clouds/CloudField.tscn/.gd    seeded sky around the island

## Install
1. Copy the folders into your Godot project (keep the paths: res://assets/clouds, res://shaders, res://scenes/clouds).
2. Select the GLBs -> Import dock -> Meshes: turn OFF "Generate LODs" and "Create Shadow Meshes" (they already have LODs and
   never cast shadows) -> Reimport.
3. Drop scenes/clouds/CloudField.tscn into your main world scene as a direct child of the root Node3D (same level as the island,
   NOT under the island if it moves/rotates), at position (0,0,0). In the inspector set `island_path` to your island node
   (any Node3D with CollisionShape3D children). No island? Set island_center / island_top_y instead.
4. Day/night: call Cloud.set_time_of_day(t) (0 midnight, .25 dawn, .5 noon, .75 sunset). Every other shader uniform lives on
   Cloud.get_shared_material().

## Re-running the GLB fix
    pip install trimesh fast-simplification scipy rtree embreex manifold3d matplotlib numpy
    python tools/fix_clouds.py            # all 9 (or: python tools/fix_clouds.py 02 09)
Originals are copied to assets/clouds/_original/ first and never overwritten; re-runs always start from them.

## Vertex colours (read by cloud.gdshader)
R = height 0..1, G = baked AO, B = side factor, A = 1. Godot hands COLOR to custom shaders as-is.
