#!/usr/bin/env python3
"""
fix_clouds.py - turns the 9 raw marching-cubes cloud GLBs into game-ready, Y-up,
LOD'd, vertex-baked GLBs for Godot 4.x.

Usage (from the project root):
    pip install trimesh fast-simplification scipy rtree embreex manifold3d matplotlib numpy
    python tools/fix_clouds.py

Behaviour:
  * Finds cloud_0N_*.glb anywhere in the project (ignoring _original/).
  * Copies the originals to assets/clouds/_original/ FIRST (never overwritten afterwards;
    re-running always processes the pristine originals, so the script is idempotent).
  * Writes the fixed files to assets/clouds/ (same file names).
  * Writes tools/clouds_preview.png (3x3 contact sheet).

Pipeline per cloud (see PROMPT 1 in the fix pack):
  load/merge -> junk removal + normal fix -> Z-up to Y-up -> recentre (pivot = base)
  -> Taubin smoothing -> per-cloud shape fix -> decimate to LOD0/1/2 -> smooth normals
  -> bake vertex colours (R height, G AO, B side factor, A 1) -> export one GLB.

NOTE on Taubin: trimesh SUBTRACTS `nu` internally (vertices -= nu * delta), so the
textbook nu = -0.53 is passed as +0.53 here. One trimesh "iteration" is one pass of the
alternating shrink/inflate filter (so 12 iterations = 6 shrink + 6 inflate pairs).

NOTE 2 (post-decimation smoothing): the wrinkles on these meshes are 0.3-0.5 units wide,
far wider than the ~0.04 vertex spacing of the raw files, so even 250+ Taubin passes at full
density barely change the look. The brief's per-cloud smoothing is applied exactly as written
(step 5); then POST_ITERS extra Taubin passes run on the decimated LOD0 (where one pass
reaches ~4x further), still gated by the 5% bbox-shrink rule. This is what turns "rock" into
"soft puffs". LOD1/LOD2 are derived from the smoothed LOD0.
"""
import json
import shutil
import struct
import sys
import time
from pathlib import Path

import numpy as np
import scipy.sparse as sp
import trimesh
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "clouds"
ORIG_DIR = OUT_DIR / "_original"
PREVIEW = ROOT / "tools" / "clouds_preview.png"

LAMB, NU = 0.5, 0.53          # Taubin (trimesh sign convention, see docstring)
POST_ITERS = 24               # extra Taubin on the decimated LOD0 (see NOTE 2 in the docstring)
LOD1_FRAC, LOD2_FRAC = 0.40, 0.15
AO_RAYS = 24
AO_LEN_FRAC = 0.25
MAX_SHRINK = 0.05             # bbox may not shrink more than 5% from smoothing
SEED = 1337

# stem -> (taubin iterations, LOD0 target tris, extra fix id)
TUNING = {
    "cloud_01_broad_cumulus":            (12, 8000,  None),
    "cloud_02_towering_cumulus":         (14, 12000, "crown"),
    "cloud_03_horizontal_stratocumulus": (10, 6000,  "undulate"),
    "cloud_04_compact_cumulus":          (12, 6000,  None),
    "cloud_05_flattened_cloud_ring":     (10, 10000, "ring"),
    "cloud_06_layered_cloud_bank":       (10, 6000,  "layers"),
    "cloud_07_turret_cumulus":           (12, 9000,  "turret"),
    "cloud_08_broad_billowing_cumulus":  (12, 9000,  None),
    "cloud_09_grand_towering_cumulus":   (14, 12000, "crown"),
}
RING_HOLE_RADIUS = 1.8


# --------------------------------------------------------------------------- utils
def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _hash01(ix, iy, iz, seed):
    h = (ix.astype(np.int64) * 73856093) ^ (iy.astype(np.int64) * 19349663) \
        ^ (iz.astype(np.int64) * 83492791) ^ np.int64(seed * 2654435761 & 0xFFFFFFFF)
    h &= 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h ^= h >> 16
    return (h & 0xFFFF).astype(np.float64) / 65535.0


def value_noise(p, freq=1.0, seed=SEED):
    """3D value noise in [0, 1]; p is (N, 3)."""
    q = np.asarray(p, dtype=np.float64) * freq
    i = np.floor(q)
    f = q - i
    u = f * f * (3.0 - 2.0 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) \
                    * (u[:, 2] if dz else 1 - u[:, 2])
                out = out + w * _hash01(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def contrast(n, k=1.6):
    """Stretch value-noise (which clusters near 0.5) to use the full 0..1 range."""
    return np.clip((n - 0.5) * k + 0.5, 0.0, 1.0)


def area_weighted_vertex_normals(m):
    v, f = m.vertices, m.faces
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])  # |c| = 2 * area
    n = np.zeros_like(v)
    for k in range(3):
        np.add.at(n, f[:, k], c)
    l = np.linalg.norm(n, axis=1, keepdims=True)
    bad = (l[:, 0] < 1e-12) | ~np.isfinite(l[:, 0])
    n[bad] = (0.0, 1.0, 0.0)
    l[bad] = 1.0
    return n / l


def vertex_adjacency(m):
    e = m.edges_unique
    n = len(m.vertices)
    a = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n))
    a = (a + a.T).tocsr()
    deg = np.asarray(a.sum(axis=1)).ravel()
    deg[deg == 0] = 1.0
    return sp.diags(1.0 / deg) @ a


# --------------------------------------------------------- normals / orientation
def outward_pct_centroid(m, ring=False, up=1):
    """The metric from the brief: dot(face normal, face centroid - mesh centroid) > 0.
    For the ring the reference point is the ring's core circle (a plain centroid sits
    in the empty hole and would mislabel every face). Informational only: concave
    cumulus lumps legitimately score < 100% here even with perfect winding."""
    fc, fn = m.triangles_center, m.face_normals
    c = m.centroid
    if not ring:
        return float(((fn * (fc - c)).sum(1) > 0).mean() * 100)
    h = [a for a in range(3) if a != up]
    d = fc[:, h] - c[h]
    r = np.linalg.norm(d, axis=1, keepdims=True)
    R = float(np.mean(np.linalg.norm(m.vertices[:, h] - c[h], axis=1)))
    ref = np.zeros_like(fc)
    ref[:, h] = c[h] + d / np.maximum(r, 1e-9) * R
    ref[:, up] = c[up]
    return float(((fn * (fc - ref)).sum(1) > 0).mean() * 100)


def outward_pct_raycast(m, samples=3000, rng=None):
    """Ground-truth test: a face is outward if stepping a hair along its normal lands
    OUTSIDE the solid (ray along the normal crosses the surface an even number of
    times). Sampled for speed."""
    rng = rng or np.random.default_rng(SEED)
    idx = rng.choice(len(m.faces), size=min(samples, len(m.faces)), replace=False)
    n = m.face_normals[idx]
    eps = 1e-3 * float(m.extents.max())
    o = m.triangles_center[idx] + n * eps
    _, ir, _ = m.ray.intersects_location(o, n, multiple_hits=True)
    counts = np.bincount(ir, minlength=len(idx))
    return float((counts % 2 == 0).mean() * 100)


def component_labels(m):
    import trimesh.graph as g
    return g.connected_component_labels(m.face_adjacency, node_count=len(m.faces))


def orient_components_outward(m):
    """Flip any connected component whose signed volume is negative (inside-out)."""
    lab = component_labels(m)
    v, f = m.vertices, m.faces
    vol = np.einsum("ij,ij->i", v[f[:, 0]], np.cross(v[f[:, 1]], v[f[:, 2]])) / 6.0
    faces = m.faces.copy()
    flipped = 0
    for c in np.unique(lab):
        sel = lab == c
        if vol[sel].sum() < 0:
            faces[sel] = faces[sel][:, ::-1]
            flipped += 1
    if flipped:
        m = trimesh.Trimesh(m.vertices.copy(), faces, process=False)
    return m


def fix_orientation(m):
    m = m.copy()
    trimesh.repair.fix_normals(m, multibody=True)
    m = orient_components_outward(m)
    m.fix_normals()
    return m


def clean_mesh(m, ring=False, up=2):
    """Step 2: junk removal + normal repair."""
    comps = m.split(only_watertight=False)
    total = sum(len(c.faces) for c in comps)
    keep = [c for c in comps if len(c.faces) >= 0.02 * total]
    final = []
    for i, c in enumerate(keep):
        hidden = False
        for j, o in enumerate(keep):
            if i == j or len(o.faces) <= len(c.faces):
                continue
            inside = np.all(c.bounds[0] >= o.bounds[0]) and np.all(c.bounds[1] <= o.bounds[1])
            if inside and outward_pct_centroid(c) < 50.0:
                hidden = True
        if not hidden:
            final.append(c)
    out = trimesh.util.concatenate(final) if len(final) > 1 else final[0]
    out.merge_vertices()
    out.update_faces(out.nondegenerate_faces())
    out.remove_unreferenced_vertices()
    return fix_orientation(out), len(comps) - len(final)


# ------------------------------------------------------------------- geometry ops
def rotate_zup_to_yup(m):
    m = m.copy()
    m.apply_transform(trimesh.transformations.rotation_matrix(-np.pi / 2, [1, 0, 0]))
    return m


def ground_and_centre(m):
    """X/Z bbox-centred on 0, bottom at Y = 0. Returns (mesh, translation)."""
    b = m.bounds
    t = np.array([-(b[0, 0] + b[1, 0]) / 2, -b[0, 1], -(b[0, 2] + b[1, 2]) / 2])
    m = m.copy()
    m.apply_translation(t)
    return m, t


def taubin_limited(m, iters, extra_height_limit=None):
    """Taubin smooth, lowering iterations until the bbox shrinks < 5% (and optional
    height limit). Returns (mesh, iterations actually used)."""
    ext0 = m.extents.copy()
    n = iters
    while True:
        s = m.copy()
        if n > 0:
            trimesh.smoothing.filter_taubin(s, lamb=LAMB, nu=NU, iterations=n)
        ok = np.all(s.extents >= ext0 * (1 - MAX_SHRINK))
        if ok and extra_height_limit is not None:
            ok = s.extents[1] >= ext0[1] * (1 - extra_height_limit)
        if ok or n == 0:
            return s, n
        n -= 2


def dome_crown(m, amount=0.25):
    """Cauliflower domes: push the top 25% of vertices outward along normals by 3D value noise."""
    m = m.copy()
    v = m.vertices.copy()
    n = area_weighted_vertex_normals(m)
    y0, y1 = v[:, 1].min(), v[:, 1].max()
    h = (v[:, 1] - y0) / (y1 - y0)
    w = smoothstep(0.72, 0.84, h)
    noise = contrast(value_noise(v, 0.6, seed=7), 1.8)
    v += n * (amount * w * noise)[:, None]
    m.vertices = v
    s, _ = taubin_limited_nogate(m, 3)
    return s


def taubin_limited_nogate(m, iters):
    s = m.copy()
    trimesh.smoothing.filter_taubin(s, lamb=LAMB, nu=NU, iterations=iters)
    return s, iters


def undulate_strato(m):
    """03: low humps along the top edge + both X ends tapered to 70% thickness."""
    m = m.copy()
    v = m.vertices.copy()
    y0 = v[:, 1].min()
    hx = np.abs(v[:, 0]).max()
    noise = contrast(value_noise(np.c_[v[:, 0] * 0.35, np.zeros(len(v)), np.zeros(len(v))], 1.0, seed=3), 1.6)
    f = 0.75 + 0.5 * noise
    taper = 1.0 - 0.3 * smoothstep(0.55, 1.0, np.abs(v[:, 0]) / hx)
    v[:, 1] = y0 + (v[:, 1] - y0) * f * taper
    v[:, 2] *= taper
    m.vertices = v
    return m


def layer_bank(m):
    """06: two stacked layers - lower half Y squashed to 0.8, upper half shifted +0.4 in X (blended)."""
    m = m.copy()
    v = m.vertices.copy()
    y0, y1 = v[:, 1].min(), v[:, 1].max()
    mid = (y0 + y1) / 2
    low = v[:, 1] < mid
    ny = v[:, 1].copy()
    ny[low] = y0 + (v[low, 1] - y0) * 0.8
    ny[~low] = v[~low, 1] - 0.2 * (mid - y0)      # keep the halves joined
    v[:, 1] = ny
    h = (v[:, 1] - v[:, 1].min()) / (v[:, 1].max() - v[:, 1].min())
    v[:, 0] += 0.4 * smoothstep(0.38, 0.62, h)
    m.vertices = v
    return m


def vary_ring(m):
    """05: thickness (Y) varies 0.7-1.2 around the ring via noise of the angle."""
    m = m.copy()
    v = m.vertices.copy()
    cx, cz = (v[:, 0].max() + v[:, 0].min()) / 2, (v[:, 2].max() + v[:, 2].min()) / 2
    a = np.arctan2(v[:, 2] - cz, v[:, 0] - cx)
    n = contrast(value_noise(np.c_[np.cos(a) * 1.3, np.sin(a) * 1.3, np.zeros(len(v))], 1.0, seed=11), 1.7)
    s = 0.7 + 0.5 * n
    y0 = v[:, 1].min()
    v[:, 1] = y0 + (v[:, 1] - y0) * s
    m.vertices = v
    return m


RING_CUT_RADIUS = 2.1          # cut wider than the 1.8 requirement: smoothing drifts the rim inward


def cut_ring_hole(m):
    """The raw 'ring' is a filled disc with a shallow dimple (a thin floor across the middle),
    not a through-hole. Boolean-cut a real hole (manifold engine keeps it watertight); the
    Taubin passes that follow round the sharp rim into a soft cloud lip."""
    y0, y1 = m.bounds[0, 1], m.bounds[1, 1]
    cyl = trimesh.creation.cylinder(radius=RING_CUT_RADIUS, height=(y1 - y0) + 4.0, sections=64)
    cyl.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
    cyl.apply_translation([0.0, (y0 + y1) / 2, 0.0])
    cut = trimesh.boolean.difference([m, cyl], engine="manifold")
    cut.merge_vertices()
    return cut


def enforce_ring_hole(m, radius=RING_HOLE_RADIUS):
    """Keep the middle open: nothing (vertex or face centre) closer than `radius` in X/Z."""
    m = m.copy()
    v = m.vertices.copy()
    r = np.linalg.norm(v[:, [0, 2]], axis=1)
    bad = r < radius
    if bad.any():
        v[bad, 0] *= radius / np.maximum(r[bad], 1e-9)
        v[bad, 2] *= radius / np.maximum(r[bad], 1e-9)
        m.vertices = v
    return m


def ring_min_face_radius(m):
    fc = m.triangles_center
    return float(np.linalg.norm(fc[:, [0, 2]], axis=1).min())


def decimate(m, target):
    target = int(min(target, len(m.faces) - 1))
    d = m.simplify_quadric_decimation(face_count=target)
    d.merge_vertices()
    d.update_faces(d.nondegenerate_faces())
    d.remove_unreferenced_vertices()
    return fix_orientation(d)


# ----------------------------------------------------------------- vertex colours
def bake_ao(lod0, points, normals, rng):
    """Fraction of AO_RAYS hemisphere rays (len = 25% of largest dim) that miss the mesh."""
    L = AO_LEN_FRAC * float(lod0.extents.max())
    eps = 0.01 * float(lod0.extents.max())
    n = len(points)
    # cosine-weighted hemisphere in tangent space, per-vertex random roll to kill banding
    i = np.arange(AO_RAYS) + 0.5
    r = np.sqrt(i / AO_RAYS)
    phi0 = i * 2.399963229728653
    up = np.where(np.abs(normals[:, [1]]) < 0.99, np.array([[0.0, 1.0, 0.0]]), np.array([[1.0, 0.0, 0.0]]))
    t = np.cross(up, normals)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    b = np.cross(normals, t)
    roll = rng.uniform(0, 2 * np.pi, size=(n, 1))
    phi = phi0[None, :] + roll                                    # (n, rays)
    dirs = (t[:, None, :] * (r * np.cos(phi))[..., None]
            + b[:, None, :] * (r * np.sin(phi))[..., None]
            + normals[:, None, :] * np.sqrt(1 - r ** 2)[None, :, None])
    orig = np.repeat((points + normals * eps)[:, None, :], AO_RAYS, axis=1)
    dirs = dirs.reshape(-1, 3)
    orig = orig.reshape(-1, 3)
    hit = np.zeros(len(dirs), dtype=bool)
    B = 40000
    for s in range(0, len(dirs), B):
        loc, ir, _ = lod0.ray.intersects_location(orig[s:s + B], dirs[s:s + B], multiple_hits=False)
        if len(ir):
            d = np.linalg.norm(loc - orig[s:s + B][ir], axis=1)
            hit[s + ir[d <= L]] = True
    return 1.0 - hit.reshape(n, AO_RAYS).mean(axis=1)


def bake_colors(m, normals, ao, y0, y1):
    h = np.clip((m.vertices[:, 1] - y0) / (y1 - y0), 0, 1)
    edge = 1.0 - np.abs(normals[:, 1])
    adj = vertex_adjacency(m)
    for _ in range(3):
        edge = 0.5 * edge + 0.5 * (adj @ edge)
    edge = np.clip(edge, 0, 1)
    rgba = np.zeros((len(h), 4), dtype=np.float64)
    rgba[:, 0], rgba[:, 1], rgba[:, 2], rgba[:, 3] = h, np.clip(ao, 0, 1), edge, 1.0
    return (rgba * 255.0 + 0.5).astype(np.uint8)


# ------------------------------------------------------------------------- export
def patch_glb_material(glb: bytes) -> bytes:
    """Give every primitive ONE material named 'cloud' (white, doubleSided false)."""
    magic, ver, _ = struct.unpack_from("<4sII", glb, 0)
    assert magic == b"glTF" and ver == 2
    jlen, jtype = struct.unpack_from("<II", glb, 12)
    assert jtype == 0x4E4F534A
    j = json.loads(glb[20:20 + jlen].decode("utf-8"))
    rest = glb[20 + jlen:]
    j["materials"] = [{
        "name": "cloud",
        "pbrMetallicRoughness": {"baseColorFactor": [1.0, 1.0, 1.0, 1.0],
                                 "metallicFactor": 0.0, "roughnessFactor": 1.0},
        "doubleSided": False,
    }]
    for mesh in j["meshes"]:
        for prim in mesh["primitives"]:
            prim["material"] = 0
    jb = json.dumps(j, separators=(",", ":")).encode("utf-8")
    jb += b" " * ((4 - len(jb) % 4) % 4)
    total = 12 + 8 + len(jb) + len(rest)
    return struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jb), 0x4E4F534A) + jb + rest


def export_glb(lods, path):
    scene = trimesh.Scene()
    for k, (mesh, normals, colors) in enumerate(lods):
        g = trimesh.Trimesh(mesh.vertices, mesh.faces, process=False)
        g.visual = trimesh.visual.ColorVisuals(g, vertex_colors=colors)
        g.vertex_normals = normals
        name = f"CloudMesh_LOD{k}"
        scene.add_geometry(g, node_name=name, geom_name=name)
    data = scene.export(file_type="glb", include_normals=True)
    Path(path).write_bytes(patch_glb_material(data))


def verify_glb(path):
    b = Path(path).read_bytes()
    jlen, _ = struct.unpack_from("<II", b, 12)
    j = json.loads(b[20:20 + jlen])
    nodes = [n.get("name") for n in j["nodes"] if "mesh" in n]
    prims = [p for m in j["meshes"] for p in m["primitives"]]
    ok = (sorted(nodes) == ["CloudMesh_LOD0", "CloudMesh_LOD1", "CloudMesh_LOD2"]
          and all("NORMAL" in p["attributes"] and "COLOR_0" in p["attributes"] for p in prims)
          and len(j["materials"]) == 1 and j["materials"][0]["name"] == "cloud")
    return ok


# -------------------------------------------------------------------------- main
def find_sources():
    ORIG_DIR.mkdir(parents=True, exist_ok=True)
    found = {}
    for p in ROOT.rglob("cloud_0*.glb"):
        if "_original" in p.parts:
            continue
        found[p.stem] = p
    for stem, p in found.items():
        dst = ORIG_DIR / p.name
        if not dst.exists():
            shutil.copy2(p, dst)             # never overwrite an existing backup
    srcs = {s: ORIG_DIR / f"{s}.glb" for s in TUNING}
    missing = [s for s, p in srcs.items() if not p.exists()]
    if missing:
        sys.exit(f"Missing cloud files: {missing}")
    return srcs


def process(stem, src, rng):
    iters, lod0_target, extra = TUNING[stem]
    ring = extra == "ring"
    t0 = time.time()

    m = trimesh.load(str(src), force="mesh")
    m.merge_vertices()
    tris_before = len(m.faces)
    up_before = 2                                                    # raw files are Z-up
    pct_c_before = outward_pct_centroid(m, ring, up_before)
    pct_r_before = outward_pct_raycast(m)

    m, dropped = clean_mesh(m, ring)
    if ring:                                                          # worst offender: run step 2 twice
        m, d2 = clean_mesh(m, ring)
        dropped += d2

    m = rotate_zup_to_yup(m)
    m, _ = ground_and_centre(m)
    ext_before = m.extents.copy()

    if extra == "turret":
        m, used = taubin_limited(m, iters, extra_height_limit=0.10)
    else:
        m, used = taubin_limited(m, iters)
    if extra == "turret" and used < iters:
        used_note = f"{used} (turrets protected)"
    else:
        used_note = str(used)

    if extra == "crown":
        m = dome_crown(m)
    elif extra == "undulate":
        m = undulate_strato(m)
    elif extra == "layers":
        m = layer_bank(m)
    elif extra == "ring":
        m = vary_ring(m)
        m = cut_ring_hole(m)

    m = fix_orientation(m)
    m, shift = ground_and_centre(m)

    lod0 = decimate(m, lod0_target)
    lod0, post_used = taubin_limited(lod0, POST_ITERS, extra_height_limit=0.10 if extra == "turret" else None)
    lod0 = fix_orientation(lod0)
    lod1 = decimate(lod0, int(len(lod0.faces) * LOD1_FRAC))
    lod2 = decimate(lod0, int(len(lod0.faces) * LOD2_FRAC))
    # one pivot for all LODs: re-ground using LOD0, apply identical shift to the others
    lod0, t = ground_and_centre(lod0)
    for l in (lod1, lod2):
        l.apply_translation(t)
    if ring:        # safety net only: nudges the odd stray vertex, never collapses geometry
        lod0, lod1, lod2 = (enforce_ring_hole(x) for x in (lod0, lod1, lod2))

    y0, y1 = lod0.bounds[0, 1], lod0.bounds[1, 1]
    n0 = area_weighted_vertex_normals(lod0)
    ao0 = bake_ao(lod0, lod0.vertices, n0, rng)
    out = [(lod0, n0, bake_colors(lod0, n0, ao0, y0, y1))]
    tree = cKDTree(lod0.vertices)
    for l in (lod1, lod2):
        nl = area_weighted_vertex_normals(l)
        _, nn = tree.query(l.vertices)
        out.append((l, nl, bake_colors(l, nl, ao0[nn], y0, y1)))

    path = OUT_DIR / f"{stem}.glb"
    export_glb(out, path)
    assert verify_glb(path), f"{path.name}: GLB structure check failed"

    # ---- checks
    ext = lod0.extents
    checks = []
    if stem.endswith("towering_cumulus"):
        checks.append(("Y tall > depth(Z)", ext[1] > ext[2]))
        if stem.startswith("cloud_02"):
            checks.append(("Y tallest axis", int(np.argmax(ext)) == 1))
    checks.append(("base at Y=0", abs(lod0.bounds[0, 1]) < 1e-4))
    pct_c_after = outward_pct_centroid(lod0, ring, 1)
    pct_r_after = outward_pct_raycast(lod0)
    checks.append((f"outward(ray) >= 97% [{pct_r_after:.1f}]", pct_r_after >= 97.0))
    if ring:
        rmin = ring_min_face_radius(lod0)
        checks.append((f"ring hole open (min face r={rmin:.2f})", rmin >= RING_HOLE_RADIUS - 1e-3))
    return dict(stem=stem, before=tris_before, tris=[len(x[0].faces) for x in out],
                c_before=pct_c_before, c_after=pct_c_after, r_before=pct_r_before, r_after=pct_r_after,
                bbox=lod0.extents, size_mb=path.stat().st_size / 1e6, iters=f"{used_note}+{post_used}",
                dropped=dropped, checks=checks,
                lod0=lod0, ao=ao0, secs=time.time() - t0)


def contact_sheet(results):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.collections import PolyCollection

    light = np.array([-0.35, 0.75, 0.55])
    light /= np.linalg.norm(light)
    fig, axes = plt.subplots(3, 3, figsize=(15, 11), dpi=110)
    fig.patch.set_facecolor("#3b6aa8")
    for ax, r in zip(axes.ravel(), results):
        m = r["lod0"]
        f = m.faces
        fn = m.face_normals
        vis = fn[:, 2] > 0                                            # camera at +Z looking -Z
        fg = r["ao"][f].mean(axis=1)
        shade = (0.38 + 0.62 * np.clip(fn @ light, 0, 1)) * (0.55 + 0.45 * fg)
        col = np.clip(shade, 0, 1)[:, None] * np.array([1.0, 1.0, 1.0])
        col = col * 0.94 + np.array([0.0, 0.02, 0.06])
        zc = m.triangles_center[:, 2]
        order = np.argsort(zc)
        order = order[vis[order]]
        polys = m.vertices[f[order]][:, :, :2]
        ax.add_collection(PolyCollection(polys, facecolors=np.clip(col[order], 0, 1),
                                         edgecolors="none", antialiaseds=False))
        b = m.bounds
        pad = 0.6
        ax.set_xlim(b[0, 0] - pad, b[1, 0] + pad)
        ax.set_ylim(-pad, b[1, 1] + pad)
        ax.set_aspect("equal")
        ax.set_facecolor("#5b8fd0")
        ax.set_xticks([]); ax.set_yticks([])
        ax.set_title(f"{r['stem'][6:]}  ({r['tris'][0]} tris)", color="white", fontsize=10)
    fig.tight_layout()
    PREVIEW.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(PREVIEW, facecolor=fig.get_facecolor())
    plt.close(fig)


def main():
    srcs = find_sources()
    rng = np.random.default_rng(SEED)
    results = []
    only = sys.argv[1:]
    for stem in TUNING:
        if only and not any(stem.startswith(f"cloud_{o}") for o in only):
            continue
        print(f"processing {stem} ...", flush=True)
        results.append(process(stem, srcs[stem], rng))
        print(f"  done in {results[-1]['secs']:.1f}s", flush=True)

    hdr = f"{'file':<36}{'tris before -> LOD0/LOD1/LOD2':<34}{'outward% (centroid | ray) b->a':<34}{'bbox x,y,z':<20}{'MB':>6}  taubin pre+post"
    print("\n" + hdr)
    print("-" * len(hdr))
    for r in results:
        bb = ",".join(f"{x:.2f}" for x in r["bbox"])
        t = f"{r['before']//1000}k -> {r['tris'][0]}/{r['tris'][1]}/{r['tris'][2]}"
        o = f"{r['c_before']:.0f}->{r['c_after']:.0f} | {r['r_before']:.0f}->{r['r_after']:.0f}"
        print(f"{r['stem']+'.glb':<36}{t:<34}{o:<34}{bb:<20}{r['size_mb']:>6.2f}  {r['iters']}")
    total = sum(r["tris"][0] for r in results)
    print(f"\nTOTAL LOD0 triangles: {total}  ({'OK' if total < 90000 else 'OVER BUDGET'} vs 90000)")
    bad = [(r["stem"], n) for r in results for n, ok in r["checks"] if not ok]
    print("All checks passed." if not bad else f"FAILED CHECKS: {bad}")
    contact_sheet(results)
    print(f"preview written: {PREVIEW}")
    if bad or total >= 90000:
        sys.exit(1)


if __name__ == "__main__":
    main()
