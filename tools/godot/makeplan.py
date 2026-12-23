#!/usr/bin/env python3
"""THE MASTER PLAN OF CHILOZ WORLD (Godot): one place that decides where roads, plots, moved houses and hills are.

Josaphat, 2026-12-22: "the whole game needs a better road network looking orderly", villas beside his own villa on little
hills, the mini houses of that area in neat rows behind Mini Town, no ring road round the stadium.

    python3 tools/godot/makeplan.py [--map plan.png]        (needs numpy, pillow)

reads   godot/world/world_*.glb (the baked web world), godot/data/roads.json, homes.json, lamps.json
writes  godot/data/plan.json      roads, junctions, lots, moved houses, pieces to drop, new street lights
        godot/data/ground.bin     501 x 501 int16 (cm), 2 m apart from (-500,-500): how much the ground is raised or lowered
tools/world_import.gd applies both while Godot imports the world; scripts/world/worldplan.gd reads them in the game.
AFTER RUNNING IT: tools/godot/freshworld.sh (re-imports the world chunks), then re-bake the minimap (tools/mapshot.gd).
"""
import json, math, os, struct, sys
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
G = os.path.join(ROOT, "godot")
HALF = 2.6                      # road half width
N, S0, STEP = 501, -500.0, 2.0

# ------------------------------------------------------------------------------------------------ reading the baked world
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

def tris(f):
    """[(node name, Nx3x3 world triangles)] of a .glb"""
    b = open(f, "rb").read(); n = struct.unpack("<I", b[12:16])[0]
    j, bn = json.loads(b[20:20+n]), b[28+n:]
    def acc(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; k = NC[a["type"]]; t = CT[a["componentType"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0); st = v.get("byteStride"); w = k*t().itemsize
        if st and st != w:
            r = np.frombuffer(bn, np.uint8, st*(a["count"]-1)+w, o)
            idx = (np.arange(a["count"])[:, None]*st + np.arange(w)).ravel()
            return np.frombuffer(r[idx].tobytes(), t).reshape(-1, k)
        return np.frombuffer(bn, t, a["count"]*k, o).reshape(-1, k)
    def loc(nd):
        if "matrix" in nd: return np.array(nd["matrix"], float).reshape(4, 4).T
        M = np.eye(4)
        if "rotation" in nd:
            x, y, z, w = nd["rotation"]
            M[:3, :3] = [[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]]
        if "scale" in nd: M[:3, :3] = M[:3, :3]*np.array(nd["scale"])
        if "translation" in nd: M[:3, 3] = nd["translation"]
        return M
    out = []
    def walk(i, T):
        nd = j["nodes"][i]; T = T @ loc(nd)
        if "mesh" in nd:
            for p in j["meshes"][nd["mesh"]]["primitives"]:
                P = acc(p["attributes"]["POSITION"]).astype(float)
                I = acc(p["indices"]).ravel() if "indices" in p else np.arange(len(P))
                P = P @ T[:3, :3].T + T[:3, 3]
                out.append((nd.get("name", ""), P[I[:len(I)//3*3]].reshape(-1, 3, 3)))
        for c in nd.get("children", []): walk(c, T)
    for r in j["scenes"][0]["nodes"]: walk(r, np.eye(4))
    return out

def base_grid():
    """the baked ground on its 4 m lattice (the skirts under the chunk edges are lower, so the highest point wins)"""
    H = np.full((251, 251), -np.inf)
    for nm, T in tris(f"{G}/world/world_terrain.glb"):
        if nm != "terrain": continue
        p = T.reshape(-1, 3)
        ix, iz = (p[:, 0]+500)/4, (p[:, 2]+500)/4
        k = (np.abs(ix-ix.round()) < 1e-3) & (np.abs(iz-iz.round()) < 1e-3)
        np.maximum.at(H, (iz[k].round().astype(int), ix[k].round().astype(int)), p[k, 1])
    assert np.isfinite(H).all()
    return H

BASE4 = base_grid()
def base(x, z):
    fx, fz = np.clip((np.asarray(x, float)+500)/4, 0, 249.999), np.clip((np.asarray(z, float)+500)/4, 0, 249.999)
    i, k = fx.astype(int), fz.astype(int); a, b = fx-i, fz-k
    return (BASE4[k, i]*(1-a)+BASE4[k, i+1]*a)*(1-b) + (BASE4[k+1, i]*(1-a)+BASE4[k+1, i+1]*a)*b

# ------------------------------------------------------------------------------------------------ roads
def smooth_line(P, spacing=2.0):
    P = [np.array(p, float) for p in P]; D = []
    for i in range(len(P)-1):
        p0, p1, p2, p3 = P[max(0, i-1)], P[i], P[i+1], P[min(len(P)-1, i+2)]
        # centripetal Catmull-Rom: no loops or kinks where the points are unevenly spaced
        t = [0.0]
        for a, b in ((p0, p1), (p1, p2), (p2, p3)): t.append(t[-1] + max(1e-6, np.linalg.norm(b-a))**.5)
        if i == 0: p0, t[0] = p1-(p2-p1), t[1]-(t[2]-t[1])
        if i == len(P)-2: p3, t[3] = p2+(p2-p1), t[2]+(t[2]-t[1])
        for u in np.linspace(t[1], t[2], 24, endpoint=False):
            A1 = (t[1]-u)/(t[1]-t[0])*p0+(u-t[0])/(t[1]-t[0])*p1; A2 = (t[2]-u)/(t[2]-t[1])*p1+(u-t[1])/(t[2]-t[1])*p2
            A3 = (t[3]-u)/(t[3]-t[2])*p2+(u-t[2])/(t[3]-t[2])*p3
            B1 = (t[2]-u)/(t[2]-t[0])*A1+(u-t[0])/(t[2]-t[0])*A2; B2 = (t[3]-u)/(t[3]-t[1])*A2+(u-t[1])/(t[3]-t[1])*A3
            D.append((t[2]-u)/(t[2]-t[1])*B1+(u-t[1])/(t[2]-t[1])*B2)
    D.append(P[-1]); D = np.array(D)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(D, axis=0), axis=1))]; n = max(2, round(L[-1]/spacing))
    s = np.linspace(0, L[-1], n+1)
    return np.c_[np.interp(s, L, D[:, 0]), np.interp(s, L, D[:, 1])]

old = json.load(open(f"{G}/data/roads.json"))
R = {k: np.array(old["roads"][k]["pts"], float) for k in
     ("trunk", "cityS", "cityE", "cityN", "cityW", "coffee", "hotel", "mall", "east", "villa", "park", "hollow", "north")}
ring = np.array(old["roads"]["ring"]["pts"], float)
at = lambda p, Q=ring: int(np.argmin(np.linalg.norm(Q-np.array(p, float), axis=1)))
PNW, PNE, PSE, PW = (-45, 161), (92, 167), (85, 290), (-61, 177)
# the park ring is no longer a ring: the south side (200 m of nothing) is gone, the rest are three real streets
R["parknorth"] = ring[0:at(PNE)+1]
R["parkeast"] = ring[at(PNE):at(PSE)+1]
R["parkwest"] = np.vstack([ring[at(PW):], ring[:1]]) if at(PW) > 10 else ring[:1]
near = lambda name, x, z: tuple(R[name][at((x, z), R[name])])

# the market road used to scrape past the fire station: a little wider round it
R["market"] = smooth_line([(-120, 200), (-106, 198), (-95, 190), (-82, 180), (-72, 177), tuple(ring[at(PW)])])
# Stadium Avenue: from the city's south-west corner, over the stream, past the stadium forecourt, down to Mini Town
R["stadium"] = smooth_line([(-72, -60), (-90, -53), (-112, -45), (-138, -35), (-162, -29.5), (-185, -28), (-215, -28), (-240, -25), (-258, -13), (-269, 8), (-271, 32), (-270, 50), (-270, 60)])
R["town"] = smooth_line([near("stadium", -170, -28), (-170, -10), (-170, 16)])
# West End: Mini Town's streets carry on west, with houses on both sides, joined by one curved street
R["westend"] = smooth_line([(-282, 65), (-310, 65), (-338, 65), (-355, 69), (-364.5, 82), (-367, 110), (-364.5, 138), (-355, 151), (-338, 155), (-310, 155), (-282, 155)])
R["westmid"] = smooth_line([(-282, 110), (-320, 110), near("westend", -367, 110)])
# Riverside Crescent: off the east road and back to it
R["riverside"] = smooth_line([near("east", 104, 44), (121, 45), (134, 50), (140, 63), (140, 92), (140, 121), (134, 135), (120, 142), near("east", 97, 146)])
# Kopala Heights: a curving drive between Josaphat's villa and the hills, ending in a turning circle above the beach
R["heights"] = smooth_line([near("villa", 128, 300), (127, 316), (131, 336), (146, 356), (166, 371), (180, 390), (183, 414), (172, 438), (150, 454)])

ROUNDS = [(-72, -60), (112, -60)]              # roundabouts at the city's southern corners (roadnet.gd, traffic.gd)
J = [(-72, -228), (112, -228), (158, -40), (104, 5.5), PNW, PNE, PSE, PW]
J += [near("stadium", -170, -28), near("westend", -367, 110), near("east", 104, 44), near("east", 97, 146), near("villa", 128, 300)]
CIRCLES = [tuple(R["heights"][-1])]          # turning circles at the end of a drive

# ------------------------------------------------------------------------------------------------ plots
def rect(cx, cz, yaw, hx, hz):
    """corners; local +Z points along yaw (sin, cos)"""
    f, r = np.array([math.sin(yaw), math.cos(yaw)]), np.array([math.cos(yaw), -math.sin(yaw)])
    return np.array([np.array([cx, cz])+r*a*hx+f*b*hz for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
def overlap(A, B, gap=0.0):
    for P in (A, B):
        for i in range(4):
            e = P[(i+1) % 4]-P[i]; n = np.array([-e[1], e[0]])/np.linalg.norm(e)
            a, b = A@n, B@n
            if a.max()+gap <= b.min() or b.max()+gap <= a.min(): return False
    return True
def road_dist(x, z, names=None):
    q = np.array([x, z]); return min(np.linalg.norm(R[k]-q, axis=1).min() for k in (names or R))

DRIVE = [1, 1, -1, 1, -1, -1]
LOTS = []                                    # Kopala Heights: 30 x 30 m plots, fronts on the drive
VILLA_PLOT = rect(187, 337.5, 0, 28, 19.5)
hp = R["heights"]
def lots():
    T = np.gradient(hp, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    want = 6
    for i in range(6, len(hp)-3):
        for side in (1, -1):
            if len(LOTS) >= want: return
            n = np.array([-T[i][1], T[i][0]])*side; c = hp[i]+n*25.4
            yaw = math.atan2(-n[0], -n[1]); A = rect(*c, yaw, 15, 15)
            if A[:, 0].max() > 226 or overlap(A, VILLA_PLOT, 3): continue
            if any(overlap(A, l["rect"], 2.5) for l in LOTS): continue
            grid = [(a, b) for a in np.linspace(0, 1, 7) for b in np.linspace(0, 1, 7)]
            if min(road_dist(*(A[0]+(A[1]-A[0])*a+(A[3]-A[0])*b)) for a, b in grid) < 7.5: continue
            LOTS.append({"rect": A, "x": c[0], "z": c[1], "yaw": yaw, "road": i})
lots()

# ------------------------------------------------------------------------------------------------ moved mini houses
homes = {h["id"]: h for h in json.load(open(f"{G}/data/homes.json"))["homes"] if h["kind"] == "town"}
ids = [int(k.split("-")[1]) for k in homes]
slots = []
for z in (65, 110, 155):
    for x in (-298, -313, -328, -343):
        for dz, rot in ((-12, 0.0), (12, math.pi)):
            if (z, x, dz) != (110, -343, -12): slots.append((x, z+dz, rot))           # the corner shop stands there
river = [(140+dx, z, rot) for z in (62, 77, 92, 107, 122) for dx, rot in ((12, -math.pi/2), (-12, math.pi/2))]
MOVES = []
for hid, s in list(zip([i for i in ids if 34 <= i <= 55], slots)) + list(zip([i for i in ids if 16 <= i <= 33], river)):
    b = homes[f"home-{hid}"]["box"]
    MOVES.append({"id": f"home-{hid}", "ox": b["x"], "oz": b["z"], "orot": b["rot"], "ofy": b["fy"], "x": s[0], "z": s[1], "rot": s[2], "hw": b["hw"]})

# ------------------------------------------------------------------------------------------------ the ground
gx, gz = np.meshgrid(S0+STEP*np.arange(N), S0+STEP*np.arange(N))
B2 = base(gx, gz)
ss = lambda a, b, x: (lambda t: t*t*(3-2*t))(np.clip((x-a)/(b-a), 0, 1))

def hill(x, z):                             # Kopala Heights rolls: two round hills and a saddle, 0 at the villa road and beach
    h = 7.5*np.exp(-((x-112)**2/(2*30**2)+(z-388)**2/(2*34**2))) + 8.5*np.exp(-((x-196)**2/(2*26**2)+(z-420)**2/(2*34**2))) \
        + 5.0*np.exp(-((x-140)**2/(2*34**2)+(z-466)**2/(2*22**2)))
    return h*ss(306, 340, z)*(1-ss(222, 240, x))*(1-ss(484, 497, z))
STADIUM_Y = 0.928                           # scripts/world/stadium.gd stands on this height; its front used to end in a 1.5 m drop
def front(x, z):                            # the avenue and the forecourt climb gently to the gates
    w = ss(-290, -245, x)*(1-ss(-155, -112, x))*(1-ss(-26, 4, z))*ss(-52.5, -51.5, z)
    return (STADIUM_Y-base(x, z))*w
def raw(x, z):
    x, z = np.asarray(x, float), np.asarray(z, float); return base(x, z)+hill(x, z)+front(x, z)

prof = {}
def profile(P):
    h = raw(P[:, 0], P[:, 1]); n = len(h); k = np.exp(-(np.arange(-12, 13)*2.0)**2/(2*9.0**2)); k /= k.sum()
    e = np.r_[2*h[0]-h[1:13][::-1], h, 2*h[-1]-h[-13:-1][::-1]] if n > 13 else np.r_[[h[0]]*12, h, [h[-1]]*12]
    s = np.convolve(e, k, "valid"); d = np.minimum(np.arange(n), np.arange(n)[::-1])*2.0
    return h+(s-h)*ss(0, 14, d)                       # the ends stay where they are (they meet something)
for k in R: prof[k] = profile(R[k])
for j in J+ROUNDS:                                    # everything meets at one height at a junction
    v = [(k, int(np.argmin(np.linalg.norm(R[k]-np.array(j), axis=1)))) for k in R]
    v = [(k, i) for k, i in v if np.linalg.norm(R[k][i]-np.array(j)) < 5]
    y = np.mean([prof[k][i] for k, i in v])
    if j in ROUNDS: y = max(y, -1.136-0.05+0.04)          # the city's paving slab (top -1.136) reaches under both: the tarmac lies 4 cm over it
    for k, i in v:
        d = np.linalg.norm(R[k]-np.array(j), axis=1); near_i = np.abs(np.arange(len(d))-i)*2.0
        w = 1-ss(9, 34, near_i); prof[k] = prof[k]*(1-w)+y*w          # flat for 9 m, then ease out

A = np.c_[np.vstack([R[k] for k in R]), np.concatenate([prof[k] for k in R])]
for j in J+CIRCLES+ROUNDS:                                   # level ground under the whole junction
    y = min((np.linalg.norm(R[k][i]-np.array(j)), prof[k][i]) for k in R for i in range(len(R[k])))[1]
    rr = 15.5 if j in ROUNDS else 8.5 if j in CIRCLES else 6.0
    A = np.vstack([A]+[[j[0]+r*math.cos(t), j[1]+r*math.sin(t), y] for r in (0, rr/2, rr) for t in np.linspace(0, 2*math.pi, 20)])
W = np.zeros((N, N)); acc_h = np.zeros((N, N)); near_d = np.full((N, N), 1e9)
for x, z, h in A:
    i0, i1 = max(0, int((x-16-S0)/STEP)), min(N, int((x+16-S0)/STEP)+2); k0, k1 = max(0, int((z-16-S0)/STEP)), min(N, int((z+16-S0)/STEP)+2)
    d = np.hypot(gx[k0:k1, i0:i1]-x, gz[k0:k1, i0:i1]-z); w = np.exp(-(d/2.2)**2)+1e-9
    m = d < 16
    W[k0:k1, i0:i1] += w*m; acc_h[k0:k1, i0:i1] += w*m*h; near_d[k0:k1, i0:i1] = np.minimum(near_d[k0:k1, i0:i1], d)
road_h = np.where(W > 0, acc_h/np.maximum(W, 1e-12), 0)

target = raw(gx, gz)
def rect_d(cx, cz, yaw, hx, hz):
    f, r = (math.sin(yaw), math.cos(yaw)), (math.cos(yaw), -math.sin(yaw))
    a, b = np.abs((gx-cx)*r[0]+(gz-cz)*r[1])-hx, np.abs((gx-cx)*f[0]+(gz-cz)*f[1])-hz
    return np.hypot(np.maximum(a, 0), np.maximum(b, 0))
pads = []
for l in LOTS:
    # the plot sits at the height of the road where its drive comes out (DRIVE: on which side of its pool, +1 or -1;
    # keep in step with MIRROR in scripts/world/villas.gd)
    f, r = np.array([math.sin(l["yaw"]), math.cos(l["yaw"])]), np.array([math.cos(l["yaw"]), -math.sin(l["yaw"])])
    dr = np.array([l["x"], l["z"]])+f*22-r*11.5*DRIVE[LOTS.index(l)]
    l["y"] = float(prof["heights"][at(dr, R["heights"])]); pads.append((rect_d(l["x"], l["z"], l["yaw"], 15.5, 15.5), l["y"], 9.0))
for m in MOVES:
    st = min(R, key=lambda k: np.linalg.norm(R[k]-np.array([m["x"], m["z"]]), axis=1).min())
    m["up"] = float(np.clip(m["ofy"]-base(m["ox"], m["oz"]), .3, .75)); m["y"] = float(prof[st][at((m["x"], m["z"]), R[st])]); pads.append((rect_d(m["x"], m["z"], m["rot"], 6.2, 6.0), m["y"], 6.0))
FORE = {"x": -200.0, "z": -41.5, "hx": 40.0, "hz": 9.5}
FORE["y"] = STADIUM_Y
pads.append((rect_d(FORE["x"], FORE["z"], 0, FORE["hx"], FORE["hz"]), FORE["y"], 5.0))
num, den = np.zeros((N, N)), np.zeros((N, N)); keep = np.ones((N, N))
for d, y, blend in pads:
    w = 1-ss(0, blend, d); num += w**2*y; den += w**2; keep *= 1-w
target = np.where(den > 0, target*keep+(num/np.maximum(den, 1e-12))*(1-keep), target)
wr = 1-ss(5.0, 13.0, near_d)
target = target*(1-wr)+road_h*wr
delta = target-B2

# never touch the water's edge, or the ground under buildings that stay where they are
wet = np.full((N, N), 1e9)
def push(P, reach):
    for x, z in P:
        i0, i1 = max(0, int((x-reach-S0)/STEP)), min(N, int((x+reach-S0)/STEP)+2); k0, k1 = max(0, int((z-reach-S0)/STEP)), min(N, int((z+reach-S0)/STEP)+2)
        wet[k0:k1, i0:i1] = np.minimum(wet[k0:k1, i0:i1], np.hypot(gx[k0:k1, i0:i1]-x, gz[k0:k1, i0:i1]-z))
for nm, T in tris(f"{G}/world/world_water.glb"):
    if any(s in nm for s in ("stream", "lake")):
        c = np.vstack([T[:, 0], T[:, 1], T[:, 2], T.mean(1)])[:, [0, 2]]; push(np.unique(c.round(0), axis=0), 16)
FIXED = [(20, -144, 89.5, 81.5), (15, 45, 69, 69), (187, 337.5, 27, 18.5), (-195, 110, 82, 98), (-343, 101, 6.5, 6), (215, -100, 38, 62), (194, 0, 18, 18), (-200, -110, 70, 58)]
fx = np.min([rect_d(a, b, 0, c, d) for a, b, c, d in FIXED], axis=0)
delta *= ss(5, 14, wet)*np.where(near_d < 7, ss(0, 2.0, fx), ss(0, 7, fx))
ROUND_TOP = []
for j in ROUNDS:                                              # no ground may come up through the tarmac of a roundabout
    y = min((np.linalg.norm(R[k][i]-np.array(j)), prof[k][i]) for k in R for i in range(len(R[k])))[1]
    ROUND_TOP.append(round(float(y-.03), 3))                  # world_import.gd holds every ground point under this
    near = np.hypot(gx-j[0], gz-j[1]) < 13.5
    delta[near] = np.minimum(delta[near], (y-0.03-B2)[near])
delta[np.abs(delta) < .004] = 0
np.round(np.clip(delta, -300, 300)*100).astype("<i2").tofile(f"{G}/data/ground.bin")

def delta_at(x, z):
    fx_, fz_ = np.clip((np.asarray(x, float)-S0)/STEP, 0, N-1.001), np.clip((np.asarray(z, float)-S0)/STEP, 0, N-1.001)
    i, k = fx_.astype(int), fz_.astype(int); a, b = fx_-i, fz_-k
    return (delta[k, i]*(1-a)+delta[k, i+1]*a)*(1-b)+(delta[k+1, i]*(1-a)+delta[k+1, i+1]*a)*b

# ------------------------------------------------------------------------------------------------ what has to go
LANES = [((-350, 10), (-350, 364)), ((-282, 110), (-352, 110)), ((100, 320), (100, 440)), ((100, 344), (158, 344)), ((140, 60), (140, 138)),
         ((190, 38), (190, 98)), ((-251, -110), (-272, -105))]
def blocked(x, z, m=0.0):
    if road_dist(x, z) < HALF+1.0+m: return True
    p = np.array([x, z])
    for l in LOTS:
        f, r = np.array([math.sin(l["yaw"]), math.cos(l["yaw"])]), np.array([math.cos(l["yaw"]), -math.sin(l["yaw"])]); q = p-[l["x"], l["z"]]
        if abs(q@r) < 15.6+m and -15.6-m < q@f < 23+m: return True
    for h in MOVES:
        if abs(x-h["x"]) < 7.5+m and abs(z-h["z"]) < 7.5+m: return True
    return abs(x-FORE["x"]) < FORE["hx"]+m and abs(z-FORE["z"]) < FORE["hz"]+m
drops = []                                   # [x0, x1, z0, z1]: loose baked pieces (benches, stalls) standing in the way
drops.append([-119.0, -116.0, 178.0, 184.0])   # the fuel station's price board stood on Mini Town's eastern street
def pieces(T):
    """connected groups of triangles"""
    key = {}; par = list(range(len(T)))
    def fd(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    for i, t in enumerate(T.round(2)):
        for v in t:
            k = tuple(v)
            if k in key: par[fd(i)] = fd(key[k])
            else: key[k] = i
    g = {}
    for i in range(len(T)): g.setdefault(fd(i), []).append(i)
    return [T[v].reshape(-1, 3) for v in g.values()]
for f in ("town", "park"):
    for nm, T in tris(f"{G}/world/world_{f}.glb"):
        if not any(s in nm for s in ("trim", "park", "Play", "Mesh", "cabins")): continue
        for q in pieces(T):
            lo, hi = q.min(0), q.max(0); c = (lo+hi)/2; sz = hi-lo
            if max(sz[0], sz[2]) > 6 or sz[1] < .02: continue
            if any(math.hypot(c[0]-m["ox"], c[2]-m["oz"]) < 11 for m in MOVES): continue     # moves with its house
            if blocked(c[0], c[2]): drops.append([round(float(v), 2) for v in (lo[0]-.05, hi[0]+.05, lo[2]-.05, hi[2]+.05)])

# ------------------------------------------------------------------------------------------------ street lights
lamps, lamp_drops, old_l = [], [], []
GONE = [np.array(old["roads"][k]["pts"], float) for k in ("ring", "pitch", "pitchlink", "town")]
STAD = lambda x, z: -271 < x < -131 and -169 < z < -51
def seg_d(x, z, a, b):
    a, b, p = np.array(a, float), np.array(b, float), np.array([x, z]); t = np.clip((p-a)@(b-a)/((b-a)@(b-a)), 0, 1); return np.linalg.norm(p-a-(b-a)*t)
for l in json.load(open(f"{G}/world/lamps.json")):       # a baked lamp goes when its road went, or when something new stands there
    x, z = l[0], l[2]; d = road_dist(x, z)
    gone = min(np.linalg.norm(P-[x, z], axis=1).min() for P in GONE) < 6 or min(seg_d(x, z, *q) for q in LANES) < 5
    if STAD(x, z) or d < HALF-.1 or (gone and d > 6.5) or (d > 6.5 and blocked(x, z)): lamp_drops.append([round(x, 2), round(z, 2)])
    else: old_l.append(l)
def lamp_row(k, gap, first=8):
    P = R[k]; T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); s = 1
    for i in range(first//2, len(P)-2, gap//2):
        for side in (s, -s):
            q = P[i]+np.array([-T[i][1], T[i][0]])*side*(HALF+1.1)
            d = min([road_dist(*q, [k2]) for k2 in R if k2 != k])
            if d < HALF+1.5 or any(math.hypot(l[0]-q[0], l[2]-q[1]) < 12 for l in old_l): continue
            if ss(5, 14, wet[int((q[1]-S0)/STEP), int((q[0]-S0)/STEP)]) < .9: continue
            if any(math.hypot(m["x"]-q[0], m["z"]-q[1]) < 7 for m in MOVES): continue
            n = -np.array([-T[i][1], T[i][0]])*side
            lamps.append([round(float(q[0]), 2), round(float(q[1]), 2), round(math.atan2(n[0], n[1]), 3)]); s = -side; break
for k, gap in (("stadium", 26), ("town", 24), ("westend", 26), ("westmid", 28), ("riverside", 26), ("heights", 24)): lamp_row(k, gap)

# Mini Town's own streets are baked (7.2 m wide); traffic.gd only needs their centre lines
STREETS = {f"ave{i}": [[x, a], [x, 200]] for i, (x, a) in enumerate(((-120, 20), (-170, 20), (-220, 20), (-270, 65)))}
STREETS.update({f"str{i}": [[a, z], [-120, z]] for i, (z, a) in enumerate(((20, -220), (65, -282), (110, -282), (155, -282), (200, -282)))})

# ------------------------------------------------------------------------------------------------ jacarandas along the town roads
# in the footpath, 1.3 m from the kerb (roadnet.gd PAVE); never before a gate, near a crossing, a lamp or a wall
solid = set()
for f in ("town", "city", "mall", "hotel", "villa", "park", "terrain"):
    for nm, T in tris(f"{G}/world/world_{f}.glb"):
        if nm in ("terrain", "town_tar", "town_tarPlain", "town_market") or "streetlights" in nm or "WATER" in nm: continue
        c = np.vstack([T[:, 0], T[:, 1], T[:, 2], T.mean(1), (T[:, 0]+T[:, 1])/2, (T[:, 1]+T[:, 2])/2, (T[:, 0]+T[:, 2])/2])
        c = c[c[:, 1] > base(c[:, 0], c[:, 2])+delta_at(c[:, 0], c[:, 2])+.9]
        solid.update(map(tuple, np.unique((c[:, [0, 2]]/2).round().astype(int), axis=0)))
def door_of(h):
    m = next((m for m in MOVES if m["id"] == h["id"]), None); x, z = h["door"]["x"], h["door"]["z"]
    if not m: return x, z
    a = m["rot"]-m["orot"]; dx, dz = x-m["ox"], z-m["oz"]; return m["x"]+dx*math.cos(a)+dz*math.sin(a), m["z"]-dx*math.sin(a)+dz*math.cos(a)
doors = [door_of(h) for h in json.load(open(f"{G}/data/homes.json"))["homes"]]+[(l["x"]+math.sin(l["yaw"])*21+math.cos(l["yaw"])*11.5*s, l["z"]+math.cos(l["yaw"])*21-math.sin(l["yaw"])*11.5*s) for l in LOTS for s in (1, -1)]
cross = [(s[0][0], t[0][1]) for a, s in STREETS.items() if a[0] == "a" for b, t in STREETS.items() if b[0] == "s"]
street_trees = []
def tree_row(P, h, gap, off, names, first=7, both=True):
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); s = 1; run = {1: 0.0, -1: gap/2}
    for i in range(first, len(P)-first):
        for side in ((1, -1) if both else (1,)):
            run[side] += 2.0
            if run[side] < gap: continue
            q = P[i]+np.array([-T[i][1], T[i][0]])*side*off
            if any(math.hypot(q[0]-a, q[1]-b) < 14 for a, b in J+CIRCLES+cross) or any(math.hypot(q[0]-a, q[1]-b) < 20 for a, b in ROUNDS): continue
            if any(math.hypot(q[0]-a, q[1]-b) < 5.5 for a, b in doors) or abs(q[0]-FORE["x"]) < FORE["hx"]+2 and abs(q[1]-FORE["z"]) < FORE["hz"]+2: continue
            if any(math.hypot(q[0]-l[0], q[1]-l[-1]) < 5 for l in [(l[0], l[2]) for l in old_l]+[(l[0], l[1]) for l in lamps]): continue
            if road_dist(*q, [k for k in R if k not in names]) < 6: continue
            if ss(5, 14, wet[int((q[1]-S0)/STEP), int((q[0]-S0)/STEP)]) < .8: continue
            k = (q/2).round().astype(int)
            if any((k[0]+a, k[1]+b) in solid for a in (-1, 0, 1) for b in (-1, 0, 1)): continue
            street_trees.append([round(float(q[0]), 2), round(float(q[1]), 2), round(float(h[i])+.17, 3), round(.68+.16*((i*7+side) % 5)/5, 2)]); run[side] = 0.0
for k, gap in (("stadium", 15), ("cityS", 16), ("cityE", 16), ("cityN", 18), ("cityW", 16), ("town", 13), ("mall", 20), ("hotel", 17), ("heights", 17), ("market", 18), ("westend", 22), ("riverside", 24)):
    tree_row(R[k], prof[k]+.05, gap, 4.35, [k])
for k, s in STREETS.items():
    a, b = np.array(s[0], float), np.array(s[1], float); n = int(np.linalg.norm(b-a)/2); P = a+(b-a)*np.linspace(0, 1, n+1)[:, None]
    tree_row(P, np.full(n+1, -.53), 17, 4.5, [], 5)

r2 = lambda v: round(float(v), 3)
plan = {"note": "Generated by tools/godot/makeplan.py. Do not edit by hand.", "halfW": HALF,
    "roads": {k: {"pts": [[r2(p[0]), r2(p[1])] for p in R[k]], "h": [r2(v) for v in prof[k]], "loop": False} for k in R},
    "streets": STREETS, "junctions": [[r2(a), r2(b)] for a, b in J], "circles": [[r2(a), r2(b)] for a, b in CIRCLES], "rounds": ROUNDS, "round_top": ROUND_TOP, "street_trees": street_trees,
    "lots": [{"x": r2(l["x"]), "z": r2(l["z"]), "y": r2(l["y"]), "yaw": r2(l["yaw"])} for l in LOTS],
    "moves": [{k: (v if isinstance(v, str) else r2(v)) for k, v in m.items()} for m in MOVES],
    "forecourt": {k: r2(v) for k, v in FORE.items()}, "lanes": LANES, "drops": drops, "lamps": lamps, "lamp_drops": lamp_drops}
json.dump(plan, open(f"{G}/data/plan.json", "w"), separators=(",", ":"))
km = sum(len(R[k])*2 for k in R)/1000
print(f"{len(R)} roads {km:.1f} km, {len(J)} junctions, {len(LOTS)} lots, {len(MOVES)} houses moved, {len(drops)} pieces dropped, {len(street_trees)} street trees, {len(lamps)} new lamps, {len(lamp_drops)} old lamps dropped")
print("ground moved: %.2f .. %.2f m, %d nodes" % (delta.min(), delta.max(), (delta != 0).sum()))
for k in R:
    g = np.abs(np.diff(prof[k]))/2; print(f"  {k:10s} {len(R[k])*2:4d} m  steepest {g.max()*100:4.1f}%")

if "--map" in sys.argv:
    from PIL import Image, ImageDraw
    s = 1.6; im = Image.new("RGB", (int(820*s), int(1000*s)), (96, 128, 80)); X = lambda x, z: ((x+460)*s, (z+480)*s)
    d = np.clip(delta*14+110, 0, 255).astype(np.uint8); hm = Image.fromarray(np.stack([d, np.full_like(d, 128), 200-d//2], -1)).resize((int(1000*s),)*2)
    im.paste(hm.crop((int(40*s), int(20*s), int(860*s), int(1020*s)))); D = ImageDraw.Draw(im)
    for f, col in (("town", (150, 120, 90)), ("mall", (160, 160, 165)), ("villa", (240, 240, 240)), ("hotel", (190, 170, 130)), ("park", (120, 160, 110)), ("city", (180, 175, 160))):
        for nm, T in tris(f"{G}/world/world_{f}.glb"):
            for t in T[::3]: D.polygon([X(v[0], v[2]) for v in t], fill=col)
    for k in R: D.line([X(*p) for p in R[k]], fill=(40, 40, 46), width=int(5.2*s)); D.text(X(*R[k][len(R[k])//2]), k, fill=(255, 255, 0))
    for l in LOTS: D.polygon([X(*p) for p in l["rect"]], outline=(255, 255, 255), fill=(250, 240, 210))
    for m in MOVES: D.polygon([X(*p) for p in rect(m["x"], m["z"], m["rot"], m["hw"], 3.2)], fill=(200, 60, 40))
    for l in lamps: x, y = X(l[0], l[1]); D.ellipse((x-2, y-2, x+2, y+2), fill=(255, 220, 90))
    D.polygon([X(-240, -51), X(-160, -51), X(-160, -32), X(-240, -32)], outline=(255, 180, 0))
    im.save(sys.argv[sys.argv.index("--map")+1])
