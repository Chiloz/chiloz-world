"""The lost city kit, full quality. blender 5.3 (bpy). usage: python3 kit.py OUTDIR
All shapes are written y-up like Godot; mesh() turns them for Blender. Material names are what the Godot shaders key on."""
import bpy, bmesh, numpy as np, sys, json, math
OUT=sys.argv[1]; ONLY=sys.argv[2:] ; TAU=2*np.pi
rng=np.random.default_rng(77)
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS={}
def mat(n):
    if n not in MATS: MATS[n]=bpy.data.materials.new(n)
    return MATS[n]
class M:
    def __init__(s): s.v=[];s.f=[];s.m=[];s.n=0;s.names=[]
    def add(s,v,f,m):
        if m not in s.names: s.names.append(m)
        i=s.names.index(m); s.v.append(np.asarray(v,float)); s.f+= [tuple(a+s.n for a in q) for q in f]; s.m+=[i]*len(f); s.n+=len(v)
    def put(s,o,at=(0,0,0),ry=0,sc=1,rx=0,rz=0):
        v=np.vstack(o.v)*sc
        for a,(i,j) in ((rx,(1,2)),(rz,(0,1)),(ry,(2,0))):
            if a: c,k=np.cos(a),np.sin(a); p,q=v[:,i].copy(),v[:,j].copy(); v[:,i]=c*p-k*q; v[:,j]=k*p+c*q
        v=v+np.array(at); b=s.n; s.v.append(v); s.n+=len(v); s.f+=[tuple(a+b for a in q) for q in o.f]
        for nm in o.names:
            if nm not in s.names: s.names.append(nm)
        mp=[s.names.index(nm) for nm in o.names]; s.m+=[mp[i] for i in o.m]
def grid(P,mt,o,closeu=True,closev=False,flip=False):
    """P[rows][cols] of points -> quads"""
    P=np.asarray(P,float); R,C,_=P.shape; f=[]
    for i in range(R if closev else R-1):
        for j in range(C if closeu else C-1):
            a,b,c,d=i*C+j,i*C+(j+1)%C,(i+1)%R*C+(j+1)%C,(i+1)%R*C+j; f.append((a,d,c,b) if not flip else (a,b,c,d))
    o.add(P.reshape(-1,3),f,mt)
def lathe(o,prof,mt,n=64,mod=None,cap=True,cx=0,cz=0):
    prof=np.asarray(prof,float); a=np.arange(n)/n*TAU
    P=[]
    for r,y in prof:
        rr=np.full(n,r) if mod is None else r*mod(a,y)
        P.append(np.stack([cx+rr*np.cos(a),np.full(n,y),cz+rr*np.sin(a)],1))
    grid(P,mt,o)
    if cap: o.add(P[-1],[tuple(range(n))[::-1]],mt)
def box(o,c,s,mt,bev=.12,ry=0,taper=1.0):
    """bevelled block, c = bottom centre"""
    w,h,d=s; b=min(bev,w*.3,h*.3,d*.3); rows=[]
    for y,ins,t in ((0,b,1),(b,0,1),(h-b,0,taper),(h,b,taper)):
        x,z=w/2*t-ins,d/2*t-ins; e=b*.9 if ins==0 else 0
        rows.append([(x-e,y,-z),(x,y,-z+e),(x,y,z-e),(x-e,y,z),(-x+e,y,z),(-x,y,z-e),(-x,y,-z+e),(-x+e,y,-z)])
    P=np.array(rows,float); q=M(); grid(P,mt,q); q.add(P[-1],[tuple(range(8))[::-1]],mt); o.put(q,c,ry)
def tube(o,pts,rad,mt,n=16,cap=True,mod=None):
    pts=np.asarray(pts,float); rad=np.broadcast_to(rad,len(pts)); T=np.gradient(pts,axis=0); T/=np.linalg.norm(T,axis=1,keepdims=True)
    u=np.cross(T[0],[.31,.9,.22]); u/=np.linalg.norm(u); P=[]; a=np.arange(n)/n*TAU; U=[];V=[]
    for i,t in enumerate(T):
        u=u-t*np.dot(u,t); u/=np.linalg.norm(u); v=np.cross(t,u); U.append(u);V.append(v)
        k=rad[i]*(1 if mod is None else mod(a,i)); k=np.broadcast_to(k,n)
        P.append(pts[i]+np.outer(np.cos(a)*k,u)+np.outer(np.sin(a)*k,v))
    grid(P,mt,o,flip=True)
    if cap: o.add(P[-1],[tuple(range(n))],mt); o.add(P[0],[tuple(range(n))[::-1]],mt)
    return U,V,T
def column(h,r,flutes=24):
    o=M(); sub=5; n=flutes*sub
    fl=lambda a,y:1-.075*np.abs(np.sin(a*flutes/2))**.6*0-.07*np.clip(np.sin(a*flutes),0,1)**.55
    box(o,(0,0,0),(r*3,r*.5,r*3),'stone',r*.08)
    lathe(o,[(r*1.42,r*.5),(r*1.5,r*.62),(r*1.42,r*.8),(r*1.2,r*.88),(r*1.2,r*.96),(r*1.32,r*1.05),(r*1.25,r*1.2),(r*1.02,r*1.25)],'stone',48,cap=False)
    ys=np.linspace(r*1.25,h-r*2.2,9); e=(ys-ys[0])/(ys[-1]-ys[0])
    lathe(o,[(r*(1-.17*k**1.6),y) for k,y in zip(e,ys)],'stone',n,fl,cap=False)
    t=h-r*2.2; q=r*.83
    lathe(o,[(q,t),(q*1.12,t+r*.05),(q*1.12,t+r*.2),(q,t+r*.25)],'gold',48,cap=False)
    # sea-leaf capital: petals flaring out
    lathe(o,[(q,t+r*.25),(q*1.08,t+r*.6),(q*1.3,t+r*1.05),(q*1.75,t+r*1.55),(q*1.8,t+r*1.62)],'stone',96,lambda a,y:1+.12*max(0,(y-t)/r-.4)*np.abs(np.cos(a*8)),cap=True)
    box(o,(0,h-r*.6,0),(r*3.1,r*.6,r*3.1),'stone',r*.08)
    return o
def arch_pts(w,h,k=16):
    r=w/2; a=np.linspace(0,np.pi,k); return np.vstack([[(r,0)],np.stack([r*np.cos(a),h-r+r*np.sin(a)],1),[(-r,0)]])
def window(w,h,dp=.5,glow='glow_warm',fr=.22):
    """frame sticking out of a wall at z=0 (facing +z) with a lit pane and a mullion"""
    o=M(); A=arch_pts(w,h); B=arch_pts(w+2*fr,h+fr); 
    L=[[(x,y,-1.6) for x,y in B],[(x,y,dp) for x,y in B],[(x,y,dp) for x,y in A],[(x,y,.06) for x,y in A]]
    grid(L,'stone',o,closeu=False)
    o.add([(x,y,.08) for x,y in A],[tuple(range(len(A)))],glow)
    box(o,(0,0,.14),(fr*.5,h*.97,fr*.5),'stone',.02); box(o,(0,h*.52,.14),(w*.98,fr*.45,fr*.5),'stone',.02)
    box(o,(0,-fr*1.2,dp*.4),(w+fr*3.4,fr*1.2,dp*1.7),'stone',.04)
    return o
def dome(o,r,y,mt='stone',ribs=16,rib='gold',sq=1.0,cx=0,cz=0):
    k=np.linspace(0,np.pi/2*.97,18); lathe(o,[(r*np.cos(a),y+r*sq*np.sin(a)) for a in k],mt,96,lambda a,yy:1-.02*np.abs(np.sin(a*ribs/2)),cx=cx,cz=cz)
    for i in range(ribs):
        t=i/ribs*TAU; tube(o,[(cx+r*1.005*np.cos(a)*np.cos(t),y+r*1.005*sq*np.sin(a),cz+r*1.005*np.cos(a)*np.sin(t)) for a in k],r*.018,rib,6,False)
def finial(o,x,y,z,s,mt='gold'):
    lathe(o,[(s*.35,y),(s*.5,y+s*.2),(s*.2,y+s*.5),(s*.18,y+s*.8),(s*.55,y+s*1.2),(s*.6,y+s*1.5),(s*.35,y+s*1.9),(s*.12,y+s*2.2),(s*.07,y+s*4),(.01,y+s*4.6)],mt,24,cx=x,cz=z)
def ringblocks(o,r,y,h,d,n,mt='stone',gap=.04):
    for i in range(n):
        a=i/n*TAU; box(o,(r*np.cos(a),y,r*np.sin(a)),(TAU*r/n-gap,h,d),mt,.1,ry=np.pi/2-a)
def trident(s=1.0,mt='gold'):
    o=M(); lathe(o,[(.55*s,0),(.62*s,.5*s),(.42*s,1*s),(.36*s,18*s),(.55*s,18.4*s),(.8*s,19*s),(.5*s,19.7*s)],mt,24)
    for sx in (-1,0,1):
        if sx: p=[(sx*(3.1*np.sin(t*np.pi/2)**.8)*s,(19.2+1.5*(1-np.cos(t*np.pi/2))*1.0+max(0,t-1)*7)*s,0) for t in np.linspace(0,1.9,22)]
        else: p=[(0,(19.2+t*9.5)*s,0) for t in np.linspace(0,1,14)]
        tube(o,p,np.linspace(.42,.3,len(p))*s,mt,12)
        x,y,_=p[-1]; q=[(0,-.4),(1.15,-1.3),(.42,.2),(.02,4.2)]
        # barbed blade
        V=[(x-1.15*s,y-1.1*s,0),(x,y+4*s,0),(x+1.15*s,y-1.1*s,0),(x,y-.1*s,.42*s),(x,y-.1*s,-.42*s)]
        o.add(V,[(0,3,1),(3,2,1),(2,4,1),(4,0,1),(0,4,3),(4,2,3)],mt)
    return o
# ------------------------------------------------------------------ buildings
def palace():
    o=M(); y=0; R=78
    for i in range(7):                                   # stepped crown the palace stands on
        ringblocks(o,R-1.5,y,2.2,3.2,72+0*i); lathe(o,[(R-3,y),(R-3,y+2.05)],'stone',96); y+=2.2; R-=3.4
    R+=3.4-3
    st=M()                                               # the great stair
    for i in range(28): box(st,(0,i*.55,82-i*.98+12-10),(24,.62,2.2),'stone',.06)
    for sx in(-1,1):
        for i in range(4): box(st,(sx*14.2,0,84-i*7.5),(4,3.6+i*4.1,7.4),'stone',.2)
        f=M(); finial(f,0,0,0,2.4); st.put(f,(sx*14.2,3.6,84))
    o.put(st); base=y
    col=column(27,1.75)
    for i in range(32):
        a=(i+.5)/32*TAU; o.put(col,(49*np.cos(a),base,49*np.sin(a)),-a)
    t=base+27
    lathe(o,[(46.2,t),(51.8,t),(51.8,t+1.8),(52.3,t+1.9),(52.3,t+2.5),(51.5,t+2.7),(51.5,t+5.2),(53.4,t+5.9),(53.8,t+6.6),(53.8,t+7.3),(52.6,t+7.5),(30,t+9.5)],'stone',192)
    lathe(o,[(51.65,t+3.0),(51.95,t+3.2),(51.95,t+4.7),(51.65,t+4.9)],'gold',192,lambda a,yy:1+.004*np.sin(a*96),cap=False)
    for i in range(32):
        a=i/32*TAU; f=M(); finial(f,0,0,0,1.5); o.put(f,(52*np.cos(a),t+7.3,52*np.sin(a)))
    # inner wall with tall lit windows
    lathe(o,[(38,base),(39,base+.1),(39,base+2),(38,base+2.3),(38,t+.5)],'stone',128,cap=False)
    w=window(4.6,17,1.0,'glow_warm',.55)
    for i in range(24):
        a=(i+.5)/24*TAU; o.put(w,(38*np.cos(a),base+4,38*np.sin(a)),np.pi/2-a)
    gate=window(11,21,2.4,'glow_warm',1.4); o.put(gate,(0,base,38))
    # second drum
    y2=t+9; lathe(o,[(33,y2),(33,y2+1.6),(31,y2+1.8),(24,y2+2)],'stone',128)
    c2=column(18,1.05,20)
    for i in range(28):
        a=i/28*TAU; o.put(c2,(30*np.cos(a),y2+1.8,30*np.sin(a)),-a)
    lathe(o,[(24.5,y2+1.8),(24.5,y2+20)],'stone',96,cap=False)
    w2=window(2.7,12,.6,'glow_cyan',.35)
    for i in range(28):
        a=(i+.5)/28*TAU; o.put(w2,(24.5*np.cos(a),y2+4,24.5*np.sin(a)),np.pi/2-a)
    t2=y2+19.8; lathe(o,[(28,t2),(32,t2),(32,t2+1.4),(33,t2+2),(33.2,t2+3),(31,t2+3.3),(27,t2+4)],'stone',128)
    ringblocks(o,31.4,t2+3.2,1.7,.8,56)
    dome(o,26.5,t2+3.8,'stone',24,'gold',1.12)
    t3=t2+3.8+26.5*1.12
    lathe(o,[(6.5,t3-2.2),(6.8,t3-1),(6,t3-.4),(5.2,t3)],'gold',64)
    c3=column(8,.45,12)
    for i in range(12):
        a=i/12*TAU; o.put(c3,(4.7*np.cos(a),t3,4.7*np.sin(a)),-a)
    lathe(o,[(.01,t3+1.2),(2.0,t3+2),(2.9,t3+4),(2.0,t3+6),(.01,t3+6.8)],'glow_cyan',32,cap=False)
    lathe(o,[(4.2,t3+8),(5.7,t3+8),(5.7,t3+8.9),(4.8,t3+9.2),(3.4,t3+12),(1.4,t3+15.5),(.9,t3+17)],'gold',64,lambda a,yy:1+.03*np.cos(a*12))
    o.put(trident(.95),(0,t3+16.5,0))
    # four corner turrets
    for k in range(4):
        a=(k+.5)/4*TAU; o.put(tower(46,6.2,3+k,1),(64*np.cos(a),4,64*np.sin(a)),a)
    return o
def tower(h,r,seed,lod=0):
    g=np.random.default_rng(seed); o=M(); ribs=int(g.choice([8,10,12])); tw=g.uniform(.0,.9)*g.choice([-1,1]); y=0
    ringblocks(o,r*1.42,0,h*.03,r*.35,24); lathe(o,[(r*1.5,0),(r*1.5,h*.028),(r*1.28,h*.03),(r*1.2,h*.05)],'stone',64)
    tiers=int(g.integers(2,4)); H=h*.74; rr=r
    for t in range(tiers):
        h0=h*.045+H*t/tiers; h1=h*.045+H*(t+1)/tiers; r1=rr*g.uniform(.74,.84)
        ys=np.linspace(h0,h1-1.4,10)
        lathe(o,[(rr*(1.0-.16*np.sin((yy-h0)/(h1-h0)*np.pi*.5))+.0,yy) for yy in ys],'stone',ribs*12,
              lambda a,yy:1+.055*np.abs(np.cos((a+tw*yy/h*TAU)*ribs/2))**6,cap=False)
        re=rr*.84
        lathe(o,[(re,h1-1.5),(re*1.12,h1-1.2),(re*1.3,h1-.5),(re*1.34,h1-.1),(re*1.34,h1+.35),(re*1.25,h1+.4),(re*.8,h1+.45)],'stone',72)
        lathe(o,[(re*1.345,h1-.02),(re*1.365,h1+.05),(re*1.365,h1+.24),(re*1.345,h1+.3)],'gold',72,cap=False)
        bal=M(); lathe(bal,[(.13,0),(.2,.15),(.1,.4),(.17,.75),(.11,1.05),(.18,1.15)],'stone',8)
        nb=int(re*1.27*TAU/.75)
        for i in range(nb):
            a=i/nb*TAU; o.put(bal,(re*1.27*np.cos(a),h1+.38,re*1.27*np.sin(a)))
        tube(o,[(re*1.27*np.cos(a),h1+1.62,re*1.27*np.sin(a)) for a in np.linspace(0,TAU,49)],.17,'stone',6,False)
        nw=ribs; rows=max(1,int((h1-h0)/7.5)); gl='glow_warm' if g.random()<.6 else 'glow_cyan'
        for q in range(rows):
            yw=h0+1.6+q*(h1-h0-2)/rows; ra=rr*(1-.16*np.sin((yw+.3-h0)/(h1-h0)*np.pi*.5))+.08; ww=min(1.7,ra*.36); w=window(ww,min(4.6,(h1-h0)/rows-2.2),.45,gl,.2)
            for i in range(nw):
                if g.random()<.22: continue
                a=(i+.5)/nw*TAU-tw*(yw+2)/h*TAU; o.put(w,((ra*1.0-.05)*np.cos(a),yw,(ra*1.0-.05)*np.sin(a)),np.pi/2-a)
        rr=r1*.95
    top=h*.045+H; kind=int(g.integers(0,3)); s=h*.21
    if kind==0:      # horn-shell spiral roof
        turns=5; T=np.linspace(0,1,150); rad=rr*.95*(1-T)**.85+.05
        tube(o,[(rad[i]*.55*np.cos(t*turns*TAU),top+t*s,rad[i]*.55*np.sin(t*turns*TAU)) for i,t in enumerate(T)],rad*.62,'shell',18)
        finial(o,0,top+s*.93,0,rr*.16)
    elif kind==1:    # onion
        lathe(o,[(rr*.86,top),(rr*1.12,top+s*.12),(rr*1.2,top+s*.26),(rr*1.02,top+s*.42),(rr*.6,top+s*.58),(rr*.28,top+s*.7),(rr*.12,top+s*.84),(.05,top+s)],'shell',96,lambda a,yy:1+.05*np.abs(np.cos(a*8)))
        finial(o,0,top+s*.86,0,rr*.2)
    else:            # open lantern with a light in it
        c=column(s*.5,rr*.09,10)
        for i in range(8): a=i/8*TAU; o.put(c,(rr*.78*np.cos(a),top+.4,rr*.78*np.sin(a)),-a)
        lathe(o,[(.01,top+s*.1),(rr*.35,top+s*.17),(rr*.45,top+s*.26),(rr*.3,top+s*.36),(.01,top+s*.42)],'glow_cyan',24,cap=False)
        lathe(o,[(rr*.6,top+s*.5),(rr*1.02,top+s*.5),(rr*1.02,top+s*.55),(rr*.7,top+s*.62),(rr*.25,top+s*.8),(.05,top+s)],'shell',64,lambda a,yy:1+.04*np.abs(np.cos(a*8)))
    return o
def house(seed):
    g=np.random.default_rng(seed); o=M(); w,d,h=g.uniform(13,19),g.uniform(12,17),g.uniform(8,12); gl='glow_warm' if g.random()<.65 else 'glow_cyan'
    box(o,(0,0,0),(w+5,1.2,d+8),'stone',.15); box(o,(0,1.2,0),(w+3.6,.7,d+6.5),'stone',.12)
    y=1.9; box(o,(0,y,-1),(w,h,d),'stone',.2); n=int(w/3.4); c=column(h-.4,.55,16)
    for i in range(n+1): o.put(c,(-w/2+.6+i*(w-1.2)/n,y,d/2+1.6))
    box(o,(0,y+h-.4,.8),(w+1.6,1.1,d+5.0),'stone',.15); box(o,(0,y+h+.7,.8),(w+2.6,.6,d+6),'stone',.12); box(o,(0,y+h+.05,d/2+3.32),(w+1.2,.4,.12),'gold',.02)
    o.put(window(2.6,min(5.6,h-2),.5,gl,.35),(0,y,d/2-1)); win=window(1.5,3.4,.4,gl,.2)
    for i in range(n):
        x=-w/2+1.9+i*(w-3.8)/max(1,n-1)
        if abs(x)>2.4: o.put(win,(x,y+2.2,d/2-1))
        o.put(win,(x,y+2.2,-d/2-1),np.pi)
    for sx in(-1,1):
        for i in range(3): o.put(win,(sx*w/2,y+2.2,-1-d/2+(i+.8)*d/3.6),sx*np.pi/2)
    top=y+h+1.3
    if seed%3==0: 
        lathe(o,[(w*.33,top),(w*.33,top+1.6),(w*.35,top+1.7),(w*.35,top+2.2),(w*.32,top+2.3)],'stone',64); dome(o,w*.315,top+2.2,'shell',12); finial(o,0,top+2.1+w*.31,0,.9)
    elif seed%3==1:
        H=h*.62; box(o,(0,top,-1.5),(w*.68,H,d*.62),'stone',.18); box(o,(0,top+H,-1.5),(w*.68+1.4,.8,d*.62+1.4),'stone',.12)
        for i in range(4): o.put(win,(-w*.34+(i+.7)*w*.68/4.4,top+1.2,d*.31-1.5))
        V=[(-w*.37,top+H+.8,d*.34-1.5),(w*.37,top+H+.8,d*.34-1.5),(0,top+H+4.6,d*.34-1.5),(-w*.37,top+H+.8,-d*.34-1.5),(w*.37,top+H+.8,-d*.34-1.5),(0,top+H+4.6,-d*.34-1.5)]
        o.add(V,[(0,1,2),(5,4,3),(0,2,5,3),(2,1,4,5),(1,0,3,4)],'shell'); finial(o,0,top+H+4.3,d*.34-1.6,.6)
    else:
        for sx in(-1,1): 
            lathe(o,[(2.3,top),(2.3,top+3.4),(2.7,top+3.6),(2.7,top+4)],'stone',40,cx=sx*(w/2-2.6),cz=-d/2+2); dome(o,2.4,top+4,'shell',8,cx=sx*(w/2-2.6),cz=-d/2+2); finial(o,sx*(w/2-2.6),top+6.3,-d/2+2,.5)
        for i in range(9): box(o,(-w/2+1+i*(w-2)/8,top,d/2+2.8),(.7,1.3,.7),'stone',.08)
        box(o,(0,top+1.3,d/2+2.8),(w-.8,.3,.9),'stone',.05)
    return o
def gate():
    o=M()
    for sx in(-1,1):
        box(o,(sx*21,0,0),(17,3,17),'stone',.35); box(o,(sx*21,3,0),(14.5,30,13.5),'stone',.35,taper=.95)
        c=column(27,1.15)
        for z in(-8,8):
            for x in(-5,5): o.put(c,(sx*21+x,3,z))
        for z,ry in((6.9,0),(-6.9,np.pi)): o.put(window(4.6,15,.8,'glow_cyan',.5),(sx*21,8,z*.985),ry)
        box(o,(sx*21,30,0),(18,3.4,20),'stone',.3); box(o,(sx*21,33.4,0),(19.5,1.1,21.5),'stone',.2); box(o,(sx*21,31,10.02),(17,1.2,.2),'gold',.04); box(o,(sx*21,31,-10.02),(17,1.2,.2),'gold',.04)
    k=28; a=np.linspace(0,np.pi,k+1)             # voussoirs of the great arch
    for i in range(k):
        a0,a1=a[i]+.004,a[i+1]-.004; rs=(14,18.4 if i%2 else 19.2); z=6.5 if i%2 else 6.9
        P=[(r*np.cos(t),14+r*np.sin(t),s*z) for s in(1,-1) for r,t in((rs[0],a0),(rs[1],a0),(rs[1],a1),(rs[0],a1))]
        o.add(P,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],'stone')
    box(o,(0,33.6,0),(26,5.6,14),'stone',.3); box(o,(0,39.2,0),(64,2,17),'stone',.25); box(o,(0,41.2,0),(48,5,13),'stone',.3); box(o,(0,46.2,0),(51,1.2,15),'stone',.2)
    box(o,(0,42.4,6.55),(44,2.6,.25),'gold',.05); box(o,(0,42.4,-6.55),(44,2.6,.25),'gold',.05)
    o.put(trident(1.05),(0,47,0))
    for sx in(-1,1): o.put(trident(.6),(sx*21,47.2,0)); 
    return o
def lamp():
    o=M(); lathe(o,[(1.1,0),(1.1,.3),(.8,.4),(.7,.9),(.3,1.2),(.22,1.6),(.2,5.6),(.34,5.8),(.5,6.1)],'stone',24)
    for i in range(5):
        a=i/5*TAU; tube(o,[((.35+.75*np.sin(t*np.pi*.8))*np.cos(a),6+t*2.6,(.35+.75*np.sin(t*np.pi*.8))*np.sin(a)) for t in np.linspace(0,1,10)],np.linspace(.13,.04,10),'gold',8)
    lathe(o,[(.01,6.4),(.5,6.65),(.72,7.2),(.5,7.75),(.01,8)],'glow_cyan',20,cap=False); return o
def ruincol(seed):
    g=np.random.default_rng(seed); o=M(); c=column(20,1.3); cut=g.uniform(7,15)
    v=np.vstack(c.v); keep=[i for i,f in enumerate(c.f) if v[list(f),1].max()<cut+ .7]
    q=M(); q.v=[v]; q.n=len(v); q.names=c.names; q.f=[c.f[i] for i in keep]; q.m=[c.m[i] for i in keep]; o.put(q)
    ys=sorted({round(v[list(c.f[i]),1].max(),3) for i in keep}); lathe(o,[(1.1,ys[-1]-.3),(1.0,ys[-1]+.1),(.6,ys[-1]+.45),(.05,ys[-1]+.2)],'stone',14,lambda a,y:1+.15*np.sin(a*3+y*9))
    d=M(); lathe(d,[(1.2,0),(1.27,.1),(1.25,3.2),(1.1,3.4)],'stone',72,lambda a,y:1-.06*np.clip(np.sin(a*24),0,1)); 
    for k in range(3): o.put(d,(g.uniform(3,9)*g.choice([-1,1]),.9,g.uniform(-7,7)),g.uniform(0,6),rx=np.pi/2)
    return o
def tentacle(kind):
    o=M(); n=170; T=np.linspace(0,1,n)
    if kind==0:   # climbs and wraps a tower
        turns=2.7; R=15.5*(1-T*.42); a=T*turns*TAU; p=np.stack([R*np.cos(a),-8+T**.9*86,R*np.sin(a)],1); r0=5.2
        out=np.clip((.16-T)/.16,0,1); p[:,0]+=out**1.4*34; p[:,2]+=out**1.4*18
    elif kind==1: # rears up out of the sand and curls over
        a=T*4.9; p=np.stack([28*np.sin(a*.62)*T**.6+7*np.cos(T*9)*T*T,-6+74*np.sin(T*2.25),14*np.sin(T*5)*T],1); r0=5.0
    else:         # lies over the ground
        p=np.stack([-55+T*118,-3.2+9*np.sin(T*np.pi*3.1)**2+T**4*22,19*np.sin(T*5.2)],1); r0=4.4
    rad=r0*(1-T)**.8+.12; U,V,Tn=tube(o,p,rad,'flesh',40,mod=lambda a,i:1+.035*np.sin(a*3+i*.35)+.02*np.sin(i*1.9))
    su=M(); lathe(su,[(.62,-.35),(1.0,-.05),(1.06,.22),(.94,.42),(.72,.36),(.55,.05),(.3,-.12),(.02,-.16)],'sucker',18,cap=False)
    s=0.
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]); 
    c=p*0; c[:]=[0,0,0]
    while s<L[-1]*.985:
        i=min(n-2,int(np.searchsorted(L,s))); r=rad[i]; t=Tn[i]
        inward=np.array([-p[i][0],0,-p[i][2]]) if kind==0 else (np.array([0,-1,0.]) if kind==2 else np.array([1,-.25,0.])); inward=inward-t*np.dot(inward,t); inward/=np.linalg.norm(inward)+1e-9; side=np.cross(t,inward)
        for sg in(-1,1):
            d=inward*np.cos(.42)+side*np.sin(.42)*sg; 
            if kind==0: d=side*np.cos(.55 if sg>0 else -.0)*1.0+inward*(-.25 if sg<0 else .35)
            d/=np.linalg.norm(d); e1=np.cross(d,t); e1/=np.linalg.norm(e1); e2=np.cross(d,e1)
            v=np.vstack(su.v)*r*.3; w=np.outer(v[:,0],e1)+np.outer(v[:,1],d)+np.outer(v[:,2],e2)+p[i]+d*r*.98; o.add(w,su.f,'sucker')
        s+=max(.35,r*.62)
    return o
# ------------------------------------------------------------------ life
def coral_branch(seed,mt):
    g=np.random.default_rng(seed); o=M()
    def grow(p,d,r,l,dep):
        k=7; pts=[p]; 
        for i in range(k): d=d+g.normal(size=3)*.09+np.array([0,.05,0]); d/=np.linalg.norm(d); pts.append(pts[-1]+d*l/k)
        tube(o,pts,np.linspace(r,r*.72,k+1),mt,10,mod=lambda a,i:1+.08*np.sin(a*4+i*2.1))
        if dep==0:
            q=M(); lathe(q,[(r*.72,0),(r*.9,r*.5),(r*.7,r*1.1),(.01,r*1.3)],'coral_tip',10,cap=False); o.put(q,pts[-1]); return
        for _ in range(int(g.integers(2,4))):
            e=d+g.normal(size=3)*.62; e[1]=abs(e[1])*.8+.25; grow(pts[-1],e/np.linalg.norm(e),r*.72,l*g.uniform(.66,.9),dep-1)
    for i in range(4):
        a=i/4*TAU+g.uniform(-.4,.4); grow(np.array([.25*np.cos(a),-.2,.25*np.sin(a)]),np.array([np.cos(a)*.55,1,np.sin(a)*.55]),.3,1.5,3)
    return o
def coral_brain(seed,mt):
    g=np.random.default_rng(seed); o=M(); n=150; a=np.arange(n)/n*TAU; ph=g.uniform(0,6,8); P=[]
    for t in np.linspace(0,np.pi*.56,64):
        x,y,z=np.sin(t)*np.cos(a),np.full(n,np.cos(t)),np.sin(t)*np.sin(a)
        w=np.sin(9*x+ph[0]+3.1*np.sin(6*y+ph[1])+2.4*np.sin(7*z+ph[2]))+np.sin(10*z+ph[3]+3*np.sin(6*x+ph[4])+2*np.sin(8*y)); rr=2.2*(1+.075*np.tanh(w*1.6)+.07*np.sin(2*x+ph[5])+.06*np.sin(3*z+ph[6]))
        P.append(np.stack([rr*x,rr*y*.82+.25,rr*z],1))
    grid(P,mt,o,flip=True); return o
def coral_tube(seed,mt):
    g=np.random.default_rng(seed); o=M()
    for i in range(15):
        a,q=g.uniform(0,TAU),g.uniform(0,1.3); h=g.uniform(1.5,4.4)*(1.2-q*.4); r=g.uniform(.24,.46); s=M()
        lathe(s,[(r*.6,-.3),(r*.8,h*.3),(r*.95,h*.75),(r*1.25,h),(r*1.18,h+.1),(r*.85,h-.02),(r*.7,h*.6),(.02,h*.45)],mt,22,lambda b,y:1+.05*np.sin(b*7+y*3),cap=False)
        o.put(s,(q*np.cos(a),0,q*np.sin(a)),rx=g.uniform(-.25,.25)+.22*q*np.sin(a),rz=-.22*q*np.cos(a))
    return o
def coral_fan(seed,mt):
    g=np.random.default_rng(seed); o=M()
    def grow(p,a,r,l,d):
        q=[p]; 
        for i in range(5): a+=g.normal()*.09; q.append(q[-1]+np.array([np.sin(a),np.cos(a),g.normal()*.04])*l/5)
        tube(o,q,np.linspace(r,r*.75,6),mt,6)
        if d:
            for s in(-1,1): grow(q[-1],a+s*g.uniform(.2,.5),r*.74,l*g.uniform(.72,.92),d-1)
            if d>2: grow(q[2],a+g.choice([-1,1])*.6,r*.6,l*.7,d-2)
    grow(np.array([0,-.2,0]),0,.17,1.25,6); return o
def kelp(seed):
    g=np.random.default_rng(seed); o=M()
    for s in range(5):
        x,z=g.uniform(-1.3,1.3,2); H=g.uniform(13,25); n=40; T=np.linspace(0,1,n); ph=g.uniform(0,6)
        p=np.stack([x+.7*np.sin(T*5+ph)*T,T*H-.3,z+.7*np.cos(T*4+ph)*T],1); tube(o,p,np.linspace(.09,.03,n),'kelp',5)
        for i in range(2,n-1):
            for sg in(-1,1):
                a=i*1.35+(0 if sg>0 else np.pi)+g.normal()*.3; L=g.uniform(1.4,2.5)*(1-.45*T[i]); W=.2; m=8; P=[]
                for t in np.linspace(0,1,m):
                    c=p[i]+np.array([np.cos(a),0,np.sin(a)])*L*t+np.array([0,.75*t-.5*t*t*1.2,0]); w=W*np.sin(np.pi*min(1,t*.93+.07))**.7; sd=np.array([-np.sin(a),.35*np.sin(t*9+i),np.cos(a)]); P.append([c-sd*w,c+np.array([0,.03,0]),c+sd*w])
                grid(P,'kelp',o,closeu=False)
    return o
def rock(seed):
    g=np.random.default_rng(seed); o=M(); n=96; a=np.arange(n)/n*TAU; D=g.normal(size=(46,3)); D/=np.linalg.norm(D,axis=1,keepdims=True); O=g.uniform(.62,1.0,46); P=[]; F=g.normal(size=(14,3))*4.5; Q=g.uniform(0,6,14)
    for t in np.linspace(.02,np.pi*.72,60):
        d=np.stack([np.sin(t)*np.cos(a),np.full(n,np.cos(t)),np.sin(t)*np.sin(a)],1); c=d@D.T; r=np.min(np.where(c>.15,O/np.maximum(c,.15),9),axis=1); r=np.minimum(r,1.35)+.018*np.sin(d@F.T+Q).sum(1)*.6
        P.append(d*r[:,None]*np.array([5,4.4,4.2])+np.array([0,1.2,0]))
    grid(P,'rock',o,flip=True); o.add([P[0][j] for j in range(n)],[tuple(range(n))[::-1]],'rock'); return o
def swimmer(kind):
    """fish / leviathan / manta. nose at -z (Godot forward). the shader does the swimming"""
    o=M(); n=28; a=np.arange(n)/n*TAU
    if kind=='fish': L,prof,hw,mt=1.0,lambda t:.2*np.sin(np.pi*t**.62)**.9*(1-.25*t)+.012,.42,'fish'
    else: L,prof,hw,mt=46.,lambda t:5.6*np.sin(np.pi*np.clip(t,0,1)**.58)**.85*(1-.45*t)+.35,.92,'whale'
    rows=[]
    for t in np.linspace(.0,1,40 if kind=='fish' else 70):
        r=prof(t); by=np.where(np.sin(a)<0,1.05,.95); gro=0 if kind=='fish' else .012*np.sin(a*26)*(np.sin(a)<-.1)*(t<.55)
        rows.append(np.stack([r*hw*np.cos(a)*(1+gro),r*np.sin(a)*by*(1+gro),np.full(n,(t-.45)*L)],1))
    if kind!='fish':
        n=104; a=np.arange(n)/n*TAU; rows=[]
        for t in np.linspace(0,1,90):
            r=prof(t); low=np.clip(-np.sin(a),0,1); gro=.02*np.sin(a*30)*(low>.1)*np.clip((.6-t)*6,0,1); jaw=1+.12*low*np.clip(1-t*3.2,0,1)
            rows.append(np.stack([r*hw*np.cos(a)*(1+gro)*jaw,r*np.sin(a)*(1+gro)*jaw,np.full(n,(t-.45)*L)],1))
    grid(rows,mt,o,flip=True); o.add(rows[0],[tuple(range(n))[::-1]],mt)
    def fin(pts,th):
        V=[(x,y,z) for x,y,z in pts]; k=len(V); c=np.mean(V,0); nrm=np.cross(np.subtract(V[1],V[0]),np.subtract(V[2],V[0])); nrm/=np.linalg.norm(nrm)
        o.add(V+[tuple(c+nrm*th),tuple(c-nrm*th)],[(i,(i+1)%k,k) for i in range(k)]+[((i+1)%k,i,k+1) for i in range(k)],mt)
    if kind=='fish':
        fin([(0,.0,.5),(0,.2,.72),(0,.23,.78),(0,.06,.66),(0,0,.63),(0,-.06,.66),(0,-.23,.78),(0,-.2,.72)],.012); fin([(0,.16,-.12),(0,.31,.05),(0,.25,.2),(0,.12,.25)],.01); fin([(0,-.15,.05),(0,-.27,.18),(0,-.12,.26)],.01)
        for s in(-1,1): fin([(s*.06,-.05,-.12),(s*.2,-.12,.0),(s*.18,-.14,.06),(s*.06,-.07,-.03)],.006)
    else:
        E=.55*L
        for s in(-1,1):
            fin([(0,.1,E-4),(s*3,.4,E-1),(s*7.5,.9,E+2.8),(s*8.2,1.0,E+4.4),(s*4.5,.6,E+3.2),(0,.3,E+2.0)],.38)
            fin([(s*4.2,-1.6,-10),(s*8.6,-4,-7.6),(s*14.5,-7,-2),(s*15,-7.3,-.4),(s*10,-5,-2.4),(s*4.4,-2,-5.4)],.45)
        fin([(0,3.4,8),(0,5.4,11.2),(0,5.2,12),(0,2.9,12.6)],.2)
        for s in(-1,1): 
            q=M(); lathe(q,[(.01,-.3),(.3,-.15),(.34,.0),(.3,.15),(.01,.3)],'glow_cyan',12,cap=False); o.put(q,(s*4.05,-.4,-14.2))
    return o
def jelly():
    o=M(); lathe(o,[(.02,1.0),(.45,.94),(.8,.72),(.98,.4),(1.02,.1),(.98,-.05),(.86,.02),(.7,.3),(.35,.52),(.02,.6)],'jelly',48,lambda a,y:1+.05*np.cos(a*12)*np.clip(1-y*1.6,0,1),cap=False)
    for i in range(16):
        a=i/16*TAU; r=.92; L=4.5+2*math.sin(i*2.3); tube(o,[(r*(1-.45*t)*np.cos(a)+.08*np.sin(t*14+i),-t*L,r*(1-.45*t)*np.sin(a)+.08*np.cos(t*12+i)) for t in np.linspace(0,1,24)],np.linspace(.022,.006,24),'jelly',4,False)
    for i in range(5):
        a=i/5*TAU; P=[]
        for t in np.linspace(0,1,26):
            c=np.array([.25*np.cos(a)+.12*np.sin(t*11+i),.45-t*3.6,.25*np.sin(a)+.12*np.cos(t*9+i)]); w=.17*(1-t*.8)*(1+.5*np.sin(t*40)); P.append([c-[w*np.sin(a),0,-w*np.cos(a)],c+[w*np.sin(a),0,-w*np.cos(a)]])
        grid(P,'jelly',o,closeu=False)
    return o
KIT={'palace':(palace,28),'gate':(gate,30),'lamp':(lamp,40),
 **{f'tower_{i}':((lambda i=i:tower([92,78,104,66,84][i],[9.5,8.2,10.5,7.6,9][i],[11,23,37,52,64][i])),30) for i in range(5)},
 **{f'house_{i}':((lambda i=i:house(i+30)),30) for i in range(6)},
 **{f'ruin_{i}':((lambda i=i:ruincol(i+3)),35) for i in range(2)},
 **{f'tentacle_{i}':((lambda i=i:tentacle(i)),60) for i in range(3)},
 'coral_branch':(lambda:coral_branch(5,'coral'),60),'coral_branch2':(lambda:coral_branch(9,'coral'),60),'coral_brain':(lambda:coral_brain(2,'coral'),70),'coral_tube':(lambda:coral_tube(4,'coral'),60),'coral_fan':(lambda:coral_fan(6,'coral'),60),
 'kelp_0':(lambda:kelp(1),80),'kelp_1':(lambda:kelp(2),80),**{f'rock_{i}':((lambda i=i:rock(i+40)),38) for i in range(3)},
 'fish':(lambda:swimmer('fish'),50),'whale':(lambda:swimmer('whale'),45),'jelly':(jelly,70)}
AO={'palace','gate','lamp'}
info={}
for name,(fn,ang) in KIT.items():
    if ONLY and name not in ONLY: continue
    o=fn(); v=np.vstack(o.v); me=bpy.data.meshes.new(name)
    me.from_pydata(np.stack([v[:,0],-v[:,2],v[:,1]],1).tolist(),[],o.f)
    for nm in o.names: me.materials.append(mat(nm))
    me.polygons.foreach_set('material_index',np.array(o.m,np.int32)); me.validate(); me.update()
    ob=bpy.data.objects.new(name,me); sc=bpy.context.scene; sc.collection.objects.link(ob); bpy.context.view_layer.objects.active=ob; ob.select_set(True)
    if not name.startswith(('kelp','jelly','coral_fan')):
        bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm,faces=[f for f in bm.faces]) if name.startswith(('fish','whale','rock','tentacle','coral')) else None; bm.to_mesh(me); bm.free()
    me.shade_smooth(); me.set_sharp_from_angle(angle=math.radians(ang))
    stone=name.startswith(('palace','gate','lamp','tower','house','ruin','coral','rock'))
    if stone:                                              # soft contact shade baked into the corners
        ca=me.color_attributes.new('Col','BYTE_COLOR','CORNER'); me.color_attributes.active_color=ca; me.color_attributes.render_color_index=0
        sc.render.engine='CYCLES'; sc.cycles.samples=24; sc.cycles.device='CPU'
        if sc.world is None: sc.world=bpy.data.worlds.new('w')
        sc.world.light_settings.distance=6.0
        try: bpy.ops.object.bake(type='AO',target='VERTEX_COLORS')
        except Exception as e: print('AO',name,e)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb',use_selection=True,export_format='GLB',export_yup=True,export_texcoords=False,export_tangents=False,export_vertex_color='ACTIVE' if stone else 'NONE',export_all_vertex_colors=False,export_animations=False)
    tr=sum(len(p.vertices)-2 for p in me.polygons); info[name]={'tris':tr,'h':round(float(v[:,1].max()),1),'r':round(float(np.hypot(v[:,0],v[:,2]).max()),1)}; print(name,info[name],flush=True)
    bpy.data.objects.remove(ob); 
json.dump(info,open(f'{OUT}/kit.json','w'),indent=1)
