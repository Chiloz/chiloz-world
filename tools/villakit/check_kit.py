"""Overlapping coplanar faces (flicker) + normals check."""
import numpy as np, importlib.util, sys, collections
from shapely.geometry import Polygon
from shapely.strtree import STRtree
sp=importlib.util.spec_from_file_location("k",sys.argv[1]); k=importlib.util.module_from_spec(sp); sp.loader.exec_module(k)
bad=0
for p in k.build_parts():
    pl=collections.defaultdict(list)
    for m,trs in p.tris.items():
        for v,n,c in trs:
            g=np.cross(v[1]-v[0],v[2]-v[0]); a=np.linalg.norm(g)
            if a<1e-9: print("DEGENERATE",p.name,m); bad+=1; continue
            if np.dot(g/a,n)<.99: print("WINDING",p.name,m); bad+=1
            pl[tuple(np.round(n,3)+0.)+(round(float(v[0]@n),3)+0.,)].append((m,v,n))
    for key,L in pl.items():
        if len(L)<2: continue
        n=L[0][2]; u=np.cross(n,[0,1,0] if abs(n[1])<.9 else [1,0,0]); u/=np.linalg.norm(u); w=np.cross(n,u)
        P=[Polygon(np.c_[v@u,v@w]) for _,v,_ in L]; T=STRtree(P); area=0; ms=set()
        for i,q in enumerate(P):
            for j in T.query(q):
                if j>i:
                    a=q.intersection(P[j]).area
                    if a>1e-5: area+=a; ms|={L[i][0],L[j][0]}
        if area>1e-4: print(f"OVERLAP {p.name:26s} n={key[:3]} d={key[3]} area={area:.4f} {sorted(ms)}"); bad+=1
print("problems:",bad)
