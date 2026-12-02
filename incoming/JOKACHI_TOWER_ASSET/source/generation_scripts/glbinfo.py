import json,struct,sys
def load(p):
    d=open(p,'rb').read()
    l=struct.unpack('<I',d[12:16])[0]
    j=json.loads(d[20:20+l]); return j
def tris(j):
    t=0
    for m in j.get('meshes',[]):
        for pr in m['primitives']:
            if 'indices' in pr: t+=j['accessors'][pr['indices']]['count']//3
            else: t+=j['accessors'][pr['attributes']['POSITION']]['count']//3
    return t
if __name__=='__main__':
    for p in sys.argv[1:]:
        j=load(p)
        print(p, 'tris',tris(j),'nodes',len(j['nodes']),'meshes',len(j['meshes']),'mats',len(j.get('materials',[])),'images',len(j.get('images',[])))
        print(' extUsed',j.get('extensionsUsed'),' req',j.get('extensionsRequired'))
        for m in j['materials']:
            print('  ',m['name'],m.get('alphaMode'),m.get('doubleSided'),list(m.get('extensions',{}).keys()), m.get('emissiveFactor'))
