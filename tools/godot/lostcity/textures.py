"""Lost city textures, all generated here (no outside licences). Everything tiles: noise is filtered in Fourier space."""
import numpy as np, sys
from PIL import Image
OUT=sys.argv[1]; N=2048; rng=np.random.default_rng(1958)
fx=np.fft.fftfreq(N)*N; FX,FY=np.meshgrid(fx,fx); K=np.hypot(FX,FY)+1e-6
def noise(beta,lo=1,hi=1e9,ax=1,ay=1):
    k=np.hypot(FX*ax,FY*ay)+1e-6
    f=np.fft.fft2(rng.normal(size=(N,N)))*k**(-beta)*((k>=lo)&(k<=hi))
    a=np.fft.ifft2(f).real; a-=a.mean(); return a/a.std()
n01=lambda a:np.clip((a-np.percentile(a,.5))/(np.percentile(a,99.5)-np.percentile(a,.5)),0,1)
def normal(h,s):
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))*s; dy=(np.roll(h,-1,0)-np.roll(h,1,0))*s
    n=np.dstack([-dx,dy,np.ones_like(h)]); n/=np.linalg.norm(n,axis=2,keepdims=True); return ((n*.5+.5)*255).astype(np.uint8)
def save(name,a,q=93): Image.fromarray(a if a.dtype==np.uint8 else (np.clip(a,0,1)*255).astype(np.uint8)).save(f"{OUT}/{name}",quality=q)
# stone: soft erosion, pits, hairline cracks
big=noise(1.5,1,40); mid=noise(1.2,6,200); fine=noise(.7,60,900)
w=noise(1.6,2,30)
crack=np.exp(-(np.abs(noise(1.75,2,60))/.028)**1.0)*(n01(w)>.45)
pit=np.clip(noise(.9,40,260)-1.35,0,None); pit/=pit.max()
h=n01(big*.5+mid*.45+fine*.13)-.45*crack-.5*pit
save("stone_n.png",normal(h,26))
save("stone_m.png",np.dstack([n01(big*.8+mid*.5+fine*.2),np.clip(crack+pit,0,1),n01(noise(1.3,3,120))]))   # tone, dirt in holes, growth
# sand: wind-like current ripples + grain
yy,xx=np.mgrid[0:N,0:N]/N
r=np.sin(2*np.pi*(22*yy+3*xx)+noise(1.9,1,12)*1.5); r=np.sign(r)*np.abs(r)**.8
h=.55*r+.25*noise(1.3,4,200)*.5+.12*fine
save("sand_n.png",normal(n01(h),18)); save("sand_m.png",np.dstack([n01(h),n01(noise(1.5,1,60)),n01(fine)]))
# caustics: shine a grid of rays through a wavy surface and count where they land
def caustic(seed,depth):
    g=np.random.default_rng(seed); M=1024; k=np.fft.fftfreq(M)*M; A,B=np.meshgrid(k,k); q=np.hypot(A,B)+1e-6
    f=np.fft.fft2(g.normal(size=(M,M)))*np.exp(-((q-7)/4.5)**2); H=np.fft.ifft2(f).real; H/=H.std()
    S=4; idx=np.arange(M*S)/S; X,Y=np.meshgrid(idx,idx)
    from scipy.ndimage import map_coordinates,gaussian_filter
    gx=(np.roll(H,-1,1)-np.roll(H,1,1))/2; gy=(np.roll(H,-1,0)-np.roll(H,1,0))/2
    s=lambda a:map_coordinates(a,[Y,X],order=1,mode='wrap')
    px=((X+s(gx)*depth)%M).astype(int); py=((Y+s(gy)*depth)%M).astype(int)
    d=np.bincount((py%M*M+px%M).ravel(),minlength=M*M).reshape(M,M).astype(float)
    d=gaussian_filter(d,.8,mode='wrap'); return np.clip(d/np.percentile(d,99.3),0,1)**1.15
save("caustics.png",np.dstack([caustic(1,330),caustic(2,330),caustic(3,240)]))
