"""City plan + seabed. usage: python3 layout.py OUTDIR   -> plan.json, seabed.bin (float32 heights, N x N, STEP m)"""
import numpy as np, json, sys
from scipy.ndimage import gaussian_filter, map_coordinates
OUT=sys.argv[1]; N=561; STEP=2.5; HALF=(N-1)*STEP/2; rng=np.random.default_rng(1958); TAU=2*np.pi
ax=np.linspace(-HALF,HALF,N); X,Z=np.meshgrid(ax,ax); R=np.hypot(X,Z); A=np.arctan2(X,Z)     # A=0 is the south avenue (+z)
def fbm(s,b=1.7,lo=1):
    g=np.random.default_rng(s); f=np.fft.fftfreq(N)*N; a,c=np.meshgrid(f,f); k=np.hypot(a,c)+1e-6; h=np.fft.ifft2(np.fft.fft2(g.normal(size=(N,N)))*k**-b*(k>=lo)).real; return h/h.std()
S=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
RINGS=[(118,11),(250,9),(372,9)]; AVE=[(k*TAU/8,17 if k==0 else (11 if k%2==0 else 8)) for k in range(8)]
road=np.zeros_like(R)
for r,w in RINGS: road=np.maximum(road,1-S(w,w+9,np.abs(R-r)))
for a,w in AVE:
    al=X*np.sin(a)+Z*np.cos(a); cr=np.abs(X*np.cos(a)-Z*np.sin(a)); road=np.maximum(road,(1-S(w,w+9,cr))*(al>60)*(1-S(410,440,al) if a else 1))
base=9*(1-S(104,190,R))
dunes=fbm(3,1.9)*1.7+fbm(4,1.5,8)*.35
rid=1-np.abs(fbm(8,1.55,2))/1.9; edge=S(455,640,R+fbm(5,1.9)*28)
cany=1-S(26,95,np.abs(X))*1.0; cany=np.where(Z>0,cany,0)                       # the canyon the avenue comes in through
H=base+dunes*(1-road)*S(95,135,R)+(edge**1.5*(115+58*rid)+edge*fbm(9,1.3,5)*7)*(1-cany*.93)
H=np.where(R<104,9.,H); H.astype('<f4').tofile(f'{OUT}/seabed.bin')
hgt=lambda x,z:float(map_coordinates(H,[[(z+HALF)/STEP],[(x+HALF)/STEP]],order=1)[0])
P={}
def put(m,x,z,ry=0,s=1.0,dy=0.,rx=0.): P.setdefault(m,[]).append([round(float(q),3) for q in (x,hgt(x,z)+dy,z,ry,s,rx)])
used=[]
def free(x,z,r):
    if any((x-a)**2+(z-b)**2<(r+c)**2 for a,b,c in used): return False
    for a,w in AVE:
        if x*np.sin(a)+z*np.cos(a)>40 and abs(x*np.cos(a)-z*np.sin(a))<w+r+1.5: return False
    d=np.hypot(x,z); return all(abs(d-q)>w+r*.9 for q,w in RINGS)
put('palace',0,0); used.append((0,0,92)); put('gate',0,398); used+=[(-21,398,13),(21,398,13)]
KX,KZ=-62.,196.                                                      # the tower the kraken holds, left of the main avenue
put('tower_2',KX,KZ,.4); put('tentacle_0',KX,KZ,2.3,1.08); used.append((KX,KZ,20))
used+=[(-78,268,42),(-46,300,17)]                       # the kraken's own nest, beside the tower it holds (lostcity.gd KRAKEN)
put('tentacle_1',74,262,3.6,.95); used.append((74,262,16)); put('tentacle_2',-118,330,.5,.9); used.append((-118,330,22))
def ring(r,n,kinds,rad,jit,sc=(.9,1.1),face=0):
    for i in range(n):
        a=(i+.5)/n*TAU+rng.uniform(-jit,jit); d=r+rng.uniform(-7,7); x,z=d*np.sin(a),d*np.cos(a)
        if free(x,z,rad): put(str(rng.choice(kinds)),x,z,a+face+(rng.integers(0,4)*np.pi/2 if face is None else 0),rng.uniform(*sc),-.4); used.append((x,z,rad))
T=[f'tower_{i}' for i in range(5)]; Hs=[f'house_{i}' for i in range(6)]
ring(152,30,T,15,.02,(.82,1.12)); ring(182,44,Hs+T[:2],11.5,.02,(.8,1.0)); ring(212,40,Hs+T,13,.03,(.75,1.05)); ring(228,60,Hs,10.5,.03,(.8,1.0),np.pi)
ring(277,62,Hs+T,13,.02,(.8,1.05)); ring(306,60,Hs+Hs+T,12.5,.03,(.75,1.0)); ring(338,70,Hs,11.5,.02,(.7,1.0),np.pi); ring(398,64,Hs+['ruin_0','ruin_1'],12.5,.03,(.7,1.0)); ring(430,54,['ruin_0','ruin_1']+Hs[:2],12.5,.04,(.7,1.1))
for z in np.arange(112,386,17.):                                     # lamps down the avenue
    for s in(-1,1): put('lamp',s*18.5,z,0,1.25)
for z in np.arange(425,640,24.):
    for s in(-1,1): put('ruin_0' if rng.random()<.5 else 'ruin_1',s*24,z,rng.uniform(0,6),1.15)
for r,w in RINGS[1:]:
    for i in range(int(TAU*r/34)):
        a=i*34/r
        if min(abs(((a-q+np.pi)%TAU)-np.pi)*r-w2 for q,w2 in AVE)<3: continue
        put('lamp',(r+w)*np.sin(a),(r+w)*np.cos(a),0,1.1)
C=['coral_branch','coral_branch2','coral_brain','coral_tube','coral_fan']; K=['kelp_0','kelp_1']; Rk=['rock_0','rock_1','rock_2']
def scatter(n,kinds,sc,lo=100,hi=640,dy=0,pad=2,clump=None):
    c=0;t=0
    while c<n and t<n*30:
        t+=1
        if clump is not None and rng.random()<.85: q=clump[rng.integers(len(clump))]; x,z=np.array(q)+rng.normal(size=2)*11
        else: a,d=rng.uniform(0,TAU),np.sqrt(rng.uniform(lo**2,hi**2)); x,z=d*np.sin(a),d*np.cos(a)
        if np.hypot(x,z)<lo or max(abs(x),abs(z))>HALF-20: continue
        if not free(x,z,pad): continue
        s=rng.uniform(*sc); put(str(rng.choice(kinds)),x,z,rng.uniform(0,TAU),s,dy*s); c+=1
cl=[]; 
for z in np.arange(125,640,20.): cl+=[(s*(26+rng.uniform(0,9)),z) for s in(-1,1)]
for _ in range(120): a,d=rng.uniform(0,TAU),rng.uniform(120,470); cl.append((d*np.sin(a),d*np.cos(a)))
scatter(260,Rk,(.35,1.5),clump=cl,dy=-.8,pad=1); scatter(90,Rk,(2.2,6.),lo=440,dy=-1.5,pad=3)
scatter(1500,C,(.5,1.9),clump=cl,pad=.5); scatter(620,K,(.65,1.35),lo=120,clump=cl[::3],pad=1.5)
json.dump({'n':N,'step':STEP,'rings':RINGS,'items':P},open(f'{OUT}/plan.json','w'),separators=(',',':')); print({k:len(v) for k,v in P.items()}, H.min(),H.max())
