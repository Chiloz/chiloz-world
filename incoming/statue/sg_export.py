"""sg_export.py - hierarchy, scale bake, stats, glTF/GLB export (property list is version-checked)."""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
from sg_common import *

def finalize(objs):
    root = bpy.data.objects.new("SilentGoldy_Root", None); root.empty_display_type = 'PLAIN_AXES'
    bpy.context.scene.collection.children['SilentGoldy'].objects.link(root)
    for o in objs:
        if STATUE_SCALE != 1.0: o.data.transform(Matrix.Scale(STATUE_SCALE, 4))
        o.parent = root
    return root

def stats(objs):
    dg = bpy.context.evaluated_depsgraph_get(); tris = verts = 0; lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3)
    for o in objs:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg); me.calc_loop_triangles()
        tris += len(me.loop_triangles); verts += len(me.vertices)
        for v in me.vertices:
            for i in range(3): lo[i] = min(lo[i], v.co[i]); hi[i] = max(hi[i], v.co[i])
        bpy.data.meshes.remove(me)
    log("objects %d | verts %d | tris %d | bbox (m) X %.2f  Y(front-back) %.2f  Z(height) %.2f" % (
        len(objs), verts, tris, hi.x - lo.x, hi.y - lo.y, hi.z - lo.z))
    return tris, (lo, hi)

def export_glb(objs, path):
    for o in bpy.data.objects: o.select_set(False)
    for o in objs: o.select_set(True)
    props = set(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    want = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
                export_materials='EXPORT', export_cameras=False, export_lights=False, export_extras=False,
                export_normals=True, export_texcoords=True, export_vertex_color='NONE', export_draco_mesh_compression_enable=False)
    kw = {k: v for k, v in want.items() if k in props}
    r = bpy.ops.export_scene.gltf(**kw)
    log("GLB written:", path, "%.2f MB" % (os.path.getsize(path) / 1e6), r)
