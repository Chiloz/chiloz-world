import numpy as np,glob
from PIL import Image
from scipy.ndimage import label,binary_dilation
D='/mnt/user-data/uploads/ideas/'
S={'fighter':('Mermaid Fighter*',0,1650,575),'thug':('Citizen B*',0,1500,575),'brute':('Citizen C*',0,1550,575),'fins':('Hammerhead*',0,2172,615),'queen':('Queen*',0,2172,615),'king':('Lionfish*',0,2172,615),'mfinshi':('Kraken*',0,2172,615),'bwelo':('Bwelo*',0,2172,615),'fista':('FISTA*',0,2172,615),'voltoka':('Voltoka*',0,2172,615),'lantela':('Lantela*',0,2172,615),'drift':('Sister*',0,2172,615),'mapu':('MAPU*',0,2172,615),'pincho':('Pincho*',0,2172,615),'sala':('SALA*',0,2172,615)}
for k,(g,x0,x1,y1) in S.items():
    im=np.asarray(Image.open(glob.glob(D+g)[0]).convert('RGB')).astype(int)[:y1,x0:x1]
    bg=np.median(im[:60,:].reshape(-1,3)[im[:60,:].reshape(-1,3).sum(1)>660],0); m=np.abs(im-bg).sum(2)>70
    if k in('fighter','thug','brute'): m[560:]=False
    m0=m.copy(); mass=np.convolve(m.sum(0),np.ones(7)/7,'same'); W=m.shape[1]; xs=np.where(mass>3)[0]; a,b=xs[0],xs[-1]; cuts=[a]
    for q in range(1,5):
        c=a+(b-a)*q/5; w=int((b-a)*.075); lo=int(c-w); seg=mass[lo:int(c+w)]+np.abs(np.arange(lo,int(c+w))-c)*.02; cuts.append(lo+int(seg.argmin()))
    cuts.append(b+1); L=np.zeros(m.shape,int); 
    for q in range(5): L[:,cuts[q]:cuts[q+1]]=q+1
    out=[];big=[1,2,3,4,5]
    LL,n=label(binary_dilation(m,iterations=2)); 
    for q in big:                                 # drop slivers of the neighbour that poke into this strip
        R=np.where((L==q)&m,LL,0); sub,nn=label(R>0); sz=np.bincount(sub.ravel()); sz[0]=0; keep=np.isin(sub,np.where(sz>sz.max()*.02)[0]); m[(L==q)&~keep]=False
        ys,xs=np.where((L==q)&m); out.append((xs.min(),ys.min(),xs.max(),ys.max()))
    L=np.where(m,L,0)
    H=max(b[3]-b[1] for b in out)
    for nm,i,b in zip(('front','right','back','left','three'),big,out):
        w,h=b[2]-b[0],b[3]-b[1]; sq=int(max(w,h)*1.08); c=np.full((h+1,w+1,3),255,np.uint8); sel=binary_dilation(L==i,iterations=1)[b[1]:b[3]+1,b[0]:b[2]+1]; c[sel]=im[b[1]:b[3]+1,b[0]:b[2]+1][sel]
        o=Image.new('RGB',(sq,sq),'white'); o.paste(Image.fromarray(c),((sq-w)//2,(sq-h)//2)); o.resize((1024,1024),3).save(f'views/{k}_{nm}.png')
    print(k,[(int(b[2]-b[0]),int(b[3]-b[1])) for b in out])
