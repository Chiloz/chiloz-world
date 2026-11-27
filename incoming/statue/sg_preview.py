"""sg_preview.py - studio lights + Cycles preview renders (NOT exported to the GLB)."""
import bpy, math
from mathutils import Vector
from sg_common import *

def _look(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()

def setup(res=(640, 480), samples=14):
    sc = bpy.context.scene; col = collection("_Preview")
    sc.render.engine = 'CYCLES'; sc.cycles.samples = samples; sc.cycles.device = 'CPU'
    try: sc.cycles.use_denoising = False
    except Exception: pass
    sc.render.resolution_x, sc.render.resolution_y = res; sc.render.resolution_percentage = 100
    w = bpy.data.worlds.new("SG_Studio"); sc.world = w
    try: w.use_nodes = True
    except Exception: pass
    nt = w.node_tree; nt.nodes.clear()
    tc = nt.nodes.new('ShaderNodeTexCoord'); sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    ramp = nt.nodes.new('ShaderNodeValToRGB'); bg = nt.nodes.new('ShaderNodeBackground'); out = nt.nodes.new('ShaderNodeOutputWorld')
    nt.links.new(tc.outputs['Generated'], sep.inputs[0]); nt.links.new(sep.outputs['Z'], ramp.inputs[0])
    e = ramp.color_ramp.elements; e[0].position = 0.35; e[0].color = (0.12, 0.10, 0.09, 1); e[1].position = 0.62; e[1].color = (0.95, 0.92, 0.88, 1)
    nt.links.new(ramp.outputs['Color'], bg.inputs['Color']); bg.inputs['Strength'].default_value = 1.6
    nt.links.new(bg.outputs['Background'], out.inputs['Surface'])
    for loc, energy in (((-3, -4, 4), 260), ((4, -2, 3), 140), ((0, 4, 3), 120)):
        L = bpy.data.lights.new("L", 'AREA'); L.energy = energy; L.size = 3.0
        o = bpy.data.objects.new("L", L); o.location = loc; col.objects.link(o); _look(o, (0, 0, 0.5))
    cam = bpy.data.cameras.new("Cam"); co = bpy.data.objects.new("Cam", cam); col.objects.link(co); sc.camera = co
    cam.lens = 50
    return co

def render_set(prefix, only=None):
    co = setup()
    views = None
    views = views or {"front": (0.9, -3.6, 1.35), "three_quarter": (2.9, -2.6, 1.7), "top": (0.01, -1.4, 4.6), "back": (-2.2, 3.4, 1.5),
                      "head_close": (0.9, -1.9, 0.95), "plate": (0.0, -2.2, 0.50)}
    if only: views = {k: v for k, v in views.items() if k in only}
    tgt = {"head_close": (0, -0.9, 0.74), "plate": (0, -0.6, 0.22), "top": (0, 0, 0.5)}
    for name, loc in views.items():
        co.location = loc; _look(co, tgt.get(name, (0, 0, 0.62)))
        co.data.lens = 85 if name in ("head_close", "plate") else 50
        bpy.context.scene.render.filepath = f"{prefix}_{name}.png"; bpy.ops.render.render(write_still=True)
        log("rendered", name)
