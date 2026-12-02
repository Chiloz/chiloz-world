"""Renders package previews (Cycles CPU). Not part of the asset - reproducible with: python render_previews.py"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *; from interior import *; from prev import *; import prev
bpy.ops.wm.open_mainfile(filepath=PKG + '/source/JOKACHI_TOWER.blend')
P = PKG + '/previews'
def only(show):
    for c in bpy.data.collections:
        if c.children and c.name in ('INTERIORS', 'COMPONENTS', 'COLLISION', 'EXTERIOR'): continue
        vis = c.name in show
        c.hide_render = not vis; c.hide_viewport = not vis
which = sys.argv[1]
if which == 'ext':
    only(['JOKACHI_TOWER_EXTERIOR'])
    bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 0, -0.1)); g = bpy.context.object; gm = bpy.data.materials.new('GROUND'); gm.use_nodes = True; b = gm.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value = (0.20, 0.22, 0.26, 1); b.inputs['Roughness'].default_value = 1.0; b.inputs['Metallic'].default_value = 0.0; g.data.materials.append(gm)
    prev.EXPOSURE = -0.6; setup_world(sky=True, strength=0.45)
    for name, ang in ((() if len(sys.argv) > 2 else (('front', 0), ('rear', 180), ('left', -90), ('right', 90)))):
        a = math.radians(ang)
        render('%s/%s.png' % (P, name), (225 * math.sin(a), 70, 225 * math.cos(a)), (0, 68, 0), res=(900, 1300), lens=50, samples=24)
    render(P + '/top.png', (0, 600, 0.001), (0, 0, 0), res=(1000, 1000), lens=50, samples=24, ortho=90)
    a = math.radians(28)
    render(P + '/perspective.png', (170 * math.sin(a), 45, 170 * math.cos(a)), (0, 62, 0), res=(900, 1300), lens=40, samples=28)
else:
    prev.EXPOSURE = 0.0
    levels = range(0, 26) if which == 'int' else [int(x) for x in sys.argv[2:]]
    for n in levels:
        only([level_file(n)])
        for o in list(bpy.data.objects):
            if o.type == 'LIGHT': bpy.data.objects.remove(o)
        cx, cz, R = plate(n); L = level(n); H = clear_height(n) if n < 25 else CLEAR
        setup_world(sky=(n == 25), strength=0.9 if n == 25 else 0.6)
        if n < 25:
            ld = bpy.data.lights.new('A', 'AREA'); ld.shape = 'DISK'; ld.size = R * 1.4; ld.energy = 9000 * (R / 15) ** 2; ld.color = (1.0, 0.95, 0.88)
            lo = bpy.data.objects.new('A', ld); bpy.context.scene.collection.objects.link(lo); lo.location = conv((cx, L + H - 0.25, cz)); lo.rotation_euler = (0, 0, 0)
        if n == 0: cam, tgt = (0, L + 1.7, 24), (0, L + 2.4, 2)
        elif n == 25: cam, tgt = (0, L + 1.7, 9), (0, L + 3.0, -4)
        else: cam, tgt = (0, L + 1.6, min(R * 0.75, 15)), (0, L + 1.6, -1)
        render('%s/interior_previews/%s.png' % (P, level_file(n)), cam, tgt, res=(640, 400), lens=18, samples=14)
        print('rendered', level_file(n), flush=True)
