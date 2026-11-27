"""
build_all.py  -  SILENT GOLDY golden tortoise: builds everything and exports GLB.

  blender --background --python build_all.py                      (builds + exports next to this file)
  blender --background --python build_all.py -- --render preview  (also renders preview_*.png)
  or open this file in Blender's Scripting tab (File > Open) and press Run.
"""
import bpy, sys, os, importlib
try:    HERE = os.path.dirname(os.path.abspath(__file__))
except NameError: HERE = os.path.dirname(bpy.path.abspath(bpy.context.space_data.text.filepath))
if HERE not in sys.path: sys.path.insert(0, HERE)
import sg_common, sg_materials, sg_shell, sg_body, sg_pedestal, sg_export, sg_preview
for m in (sg_common, sg_materials, sg_shell, sg_body, sg_pedestal, sg_export, sg_preview): importlib.reload(m)
from sg_common import *

def main(argv):
    out = os.path.join(HERE, OUT_FILE); render = None; stage = "all"
    if "--render" in argv: render = argv[argv.index("--render") + 1]
    if "--stage" in argv: stage = argv[argv.index("--stage") + 1]
    clear_scene()
    root = collection("SilentGoldy")
    cols = dict(carapace=collection("01_Carapace", root), anatomy=collection("02_Anatomy", root),
                pedestal=collection("03_Pedestal", root), decor=collection("04_Decor", root))
    M = sg_materials.build_materials(); objs = []
    if stage in ("all", "shell"):    objs += sg_shell.build(M, cols);    log("STAGE shell    ok")
    if stage in ("all", "body"):     objs += sg_body.build(M, cols);     log("STAGE anatomy  ok")
    if stage in ("all", "pedestal"): objs += sg_pedestal.build(M, cols); log("STAGE pedestal ok")
    root = sg_export.finalize(objs); sg_export.stats(objs)
    if stage == "all": sg_export.export_glb(objs + [root], out)
    if render: sg_preview.render_set(render, argv[argv.index('--views') + 1].split(',') if '--views' in argv else None)

main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
