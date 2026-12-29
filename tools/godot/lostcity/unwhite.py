"""Paints out the white paper Tripo leaves on the edges of a skin. usage: unwhite.py in.glb out.glb"""
import sys,json,struct,io
import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation,label,distance_transform_edt,binary_opening
b=open(sys.argv[1],'rb').read(); n=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+n]); bin_=b[20+n+8:]
m=j['materials'][0]; t=m['pbrMetallicRoughness']['baseColorTexture']['index']; i=j['textures'][t].get('source'); 
if i is None: i=list(j['textures'][t]['extensions'].values())[0]['source']
V=j['bufferViews']; v=V[j['images'][i]['bufferView']]; o=v.get('byteOffset',0)
im=Image.open(io.BytesIO(bin_[o:o+v['byteLength']])).convert('RGB'); a=np.asarray(im).astype(int); print(im.size,j['images'][i].get('mimeType'))
r,g,bl=a[...,0],a[...,1],a[...,2]; w=(g>=r-3)&(g>=bl-6)&(a.min(2)>92)&(a.max(2)-a.min(2)<36)   # the paper comes out grey-green; skin, gold and eyes never do
w=binary_opening(w,iterations=1)
L,k=label(w); z=np.bincount(L.ravel()); print('white share',round(w.mean()*100,2),'%, biggest',sorted(z[1:])[-6:])
if sys.argv[2]!='-':
    bad=binary_dilation(w,iterations=7)
    idx=distance_transform_edt(bad,return_distances=False,return_indices=True); c=a[idx[0],idx[1]].astype(np.uint8)
    f=io.BytesIO(); Image.fromarray(c).save(f,'JPEG',quality=95); f=f.getvalue()
    out=bytearray(); 
    for q,vv in enumerate(V):
        s=vv.get('byteOffset',0); d=f if q==j['images'][i]['bufferView'] else bin_[s:s+vv['byteLength']]
        while len(out)%4: out.append(0)
        vv['byteOffset']=len(out); vv['byteLength']=len(d); out+=d
    while len(out)%4: out.append(0)
    j['images'][i]['mimeType']='image/jpeg'; j['buffers'][0]['byteLength']=len(out); J=json.dumps(j,separators=(',',':')).encode(); J+=b' '*(-len(J)%4)
    open(sys.argv[2],'wb').write(struct.pack('<4sII',b'glTF',2,28+len(J)+len(out))+struct.pack('<I4s',len(J),b'JSON')+J+struct.pack('<I4s',len(out),b'BIN\0')+out)
