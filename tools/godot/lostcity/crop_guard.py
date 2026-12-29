"""Cuts the two-headed serpent sheet (Ask and Answer) into cast/guard_*.webp. usage: crop_guard.py SHEET.png CASTDIR/"""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import label,binary_dilation,binary_fill_holes,gaussian_filter,binary_opening
D=sys.argv[2]
im=np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(float)[:388]
# lavender paper: colour of the empty paper row by row, from the pixels nearest to it
bg=np.zeros_like(im)
for y in range(im.shape[0]):
    r=im[y]; q=r[(r.min(1)>195)&(r[:,2]-r[:,0]<40)&(r[:,2]-r[:,0]>=0)]; q=q if len(q)>25 else r[:0]; bg[y]=np.median(q,0) if len(q) else bg[y-1]
bg=gaussian_filter(bg,(6,0,0))
d=np.abs(im-bg).sum(2); m=d>48
sat=im.max(2)-im.min(2)
sh=(im.min(2)>120)&(im[:,:,2]>im[:,:,0]+6)&(np.arange(388)[:,None]>340)
m&=~sh
cuts=[(0,468),(470,890),(895,1312),(1314,1715),(1717,2172)]
out=[]
for a,b in cuts:
    s=m[:,a:b]; L,n=label(binary_dilation(s,iterations=2)); z=np.bincount(L.ravel()); z[0]=0
    s=s&(L==z.argmax()); s=s|((~s)&binary_fill_holes(s)&(d[:,a:b]>22))
    ys,xs=np.where(s); out.append((a,s,xs.min(),ys.min(),xs.max(),ys.max()))
for nm,(a,s,x0,y0,x1,y1) in zip(['front','right','back','left','three'],out):
    w,h=x1-x0+1,y1-y0+1; sq=int(max(w,h)*1.08); al=np.clip(gaussian_filter(binary_dilation(s).astype(float),.6),0,1)[y0:y1+1,x0:x1+1,None]
    c=im[y0:y1+1,a+x0:a+x1+1]*al+255*(1-al); o=Image.new('RGB',(sq,sq),'white'); o.paste(Image.fromarray(c.astype(np.uint8)),((sq-w)//2,(sq-h)//2))
    o.resize((1024,1024),3).save(D+f'guard_{nm}.webp',quality=92); print(nm,w,h)
