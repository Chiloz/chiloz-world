"""python3 tools/staff/build.py [name ...]  ->  godot/characters/staff/*.glb (STAFF_OUT to write elsewhere)"""
import sys, os, time, json
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cast_a
for m in ("cast_b", "cast_c", "cast_d"):
    if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), m + ".py")): __import__(m)
OUT = os.environ.get("STAFF_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../godot/characters/staff"))
def one(n):
    t = time.time(); c = cast_a.CAST[n](); f = os.path.join(OUT, n + ".glb"); tr = c.build(f); k = c.metres/c.px
    info = dict(height=c.metres, lids=c.meta.get("lids", {}), bones=list(c.bones))
    print("%-9s %6d triangles %4d KB %5.1fs" % (n, tr, os.path.getsize(f)//1024, time.time() - t), flush=True); return n, info
if __name__ == "__main__":
    names = sys.argv[1:] or list(cast_a.CAST); os.makedirs(OUT, exist_ok=True)
    with Pool(2) as p: res = dict(p.imap_unordered(one, names))
    j = os.path.join(OUT, "staff_models.json"); old = json.load(open(j)) if os.path.exists(j) else {}
    old.update(res); json.dump(dict(sorted(old.items())), open(j, "w"), indent=1)
