"""sg_materials.py - glTF-safe PBR materials (Principled BSDF only, no procedural nodes)."""
import bpy

GOLD = {   # name: (linear base colour, roughness)  - all metallic = 1
    "SG_Gold_Polished": ((1.000, 0.766, 0.336), 0.16),   # mirror-ish 24k : vertebral scutes, claws, lids
    "SG_Gold_Warm":     ((0.955, 0.620, 0.280), 0.26),   # deeper 22k     : marginals, beads
    "SG_Gold_Satin":    ((0.980, 0.730, 0.320), 0.38),   # satin          : pleurals, skin, plastron
    "SG_Gold_Antique":  ((0.430, 0.265, 0.080), 0.58),   # patina         : seams, engraving, crevices
}

def _bsdf(m):
    try: m.use_nodes = True          # deprecated (always on) in 5.x, required on 4.x
    except Exception: pass
    nt = m.node_tree
    b = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if b is None:
        b = nt.nodes.new('ShaderNodeBsdfPrincipled')
        out = next((n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL'), None) or nt.nodes.new('ShaderNodeOutputMaterial')
        nt.links.new(b.outputs['BSDF'], out.inputs['Surface'])
    return b

def build_materials():
    mats = {}
    for name, (col, rough) in GOLD.items():
        m = bpy.data.materials.new(name); b = _bsdf(m)
        b.inputs['Base Color'].default_value = (*col, 1.0)
        b.inputs['Metallic'].default_value = 1.0
        b.inputs['Roughness'].default_value = rough
        m.diffuse_color = (*col, 1.0); m.metallic = 1.0; m.roughness = rough
        mats[name] = m
    m = bpy.data.materials.new("SG_Obsidian"); b = _bsdf(m)
    b.inputs['Base Color'].default_value = (0.012, 0.012, 0.016, 1.0)
    b.inputs['Metallic'].default_value = 0.0
    b.inputs['Roughness'].default_value = 0.10
    m.diffuse_color = (0.012, 0.012, 0.016, 1.0)
    mats["SG_Obsidian"] = m
    return mats
