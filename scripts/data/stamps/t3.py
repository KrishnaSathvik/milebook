import json, numpy as np, cv2, shapely, math
from PIL import Image
from shapely import wkt
from shapely.ops import linemerge, unary_union
W,H=1086,804; K=4
D=json.load(open('/tmp/w/denver.json')); X=json.load(open('/tmp/w/art/dnv.json')); R=np.array(json.load(open('/tmp/w/dn_paths.json'))['I25|Colfax'])
import sys
sx,sy,x0,y0=14998.3,19508.9,183.1,464.2   # registered against the design's own map
def pj(g): g=np.asarray(g,float); return np.c_[x0+(g[:,0]-R[0,0])*sx, y0-(g[:,1]-R[0,1])*sy]
def ip(p): return np.round((p+.5)*K*16-8).astype(np.int32).reshape(-1,1,2)
RP=pj(R); 
E=805.
# cut the route where the design ends it
i=int(np.argmax(RP[:,0]>=E)); q=RP[i-1]+(RP[i]-RP[i-1])*((E-RP[i-1,0])/(RP[i,0]-RP[i-1,0])); RT=np.r_[RP[:i],[q]]
def polys(kind,ok):
    o=[]
    for n,s,c,w in X[kind]:
        if ok(n,s,c,w): 
            g=wkt.loads(w); o+= [g] if g.geom_type=='Polygon' else list(g.geoms) if g.geom_type=='MultiPolygon' else []
    return o
def fillp(m,L):
    for g in L:
        t=np.zeros(m.shape[:2],np.uint8); cv2.fillPoly(t,[ip(pj(g.exterior.coords))],255,cv2.LINE_8,4)
        for h in g.interiors: cv2.fillPoly(t,[ip(pj(h.coords))],0,cv2.LINE_8,4)
        m[t>0]=255
def strokes(m,L,w):
    cv2.polylines(m,[ip(p) for p in L],False,255,max(1,int(round(w*K))),cv2.LINE_8,4)
    for p in L:
        for e in (p[0],p[-1]): cv2.circle(m,tuple(int(v) for v in np.round((e+.5)*K*16-8)),int(round(w*K/2*16)),255,-1,cv2.LINE_8,4)
WD={'motorway':17.5,'trunk':14,'primary':11,'secondary':9.5,'tertiary':8,'unclassified':4.6,'residential':4.4,'living_street':4.0}
def z(): return np.zeros((H*K,W*K),np.uint8)
park=z(); fillp(park,[g for g in polys('land_use',lambda n,s,c,w:c in('park','golf_course','cemetery','recreation_ground')) if g.area>1.5e-7])
water=z(); fillp(water,polys('water',lambda n,s,c,w:s in('water','pond','lake','river') or (c=='basin' and False)))
wl=[]
for n,s,c,w in X['water']:
    if w.startswith('LINESTRING') and s in('river','stream') : wl.append((pj(wkt.loads(w).coords),7 if s=='river' else 3.5))
for p,w in wl: strokes(water,[p],w)
G={}
for r in D:
    c=r['c']; s=r['s']
    if c not in WD: continue
    w=WD[c]
    if s=='link': w={'motorway':9,'primary':7,'secondary':6.5,'tertiary':5.5}.get(c,6)
    G.setdefault((w,c in('motorway','trunk') ),[]).append(pj(r['g']))
def layer(img,m,col,op=1):
    a=(cv2.resize(m,(W,H),interpolation=cv2.INTER_AREA).astype(np.float32)/255*op)[...,None]; return img*(1-a)+np.array(col,np.float32)*a
h=lambda s:tuple(int(s[i:i+2],16) for i in(1,3,5))
minor=z(); small=z()
for (w,mw),L in G.items():
    if not mw: strokes(small if w<5 else minor,L,w)
mcas=z(); mwy=z()
for (w,mw),L in G.items():
    if mw: strokes(mcas,L,w+2.6); strokes(mwy,L,w)
rc=z(); strokes(rc,[RT],23); rt=z(); strokes(rt,[RT],14.5)
def make(f,bl,st,sm,pk,wa,mc,ro,ca):
    im=np.ones((H,W,3),np.float32)*np.array(h(bl),np.float32)
    im=layer(im,park,h(pk)); im=layer(im,water,h(wa)); im=layer(im,small,h(sm)); im=layer(im,minor,h(st)); im=layer(im,mcas,h(mc)); im=layer(im,mwy,h(st)); im=layer(im,rc,h(ca)); im=layer(im,rt,h(ro))
    Image.fromarray(im.round().clip(0,255).astype(np.uint8)).save(f,optimize=True)
make('/tmp/w/art/out/streets-light.png','#E4E3DE','#FFFFFF','#F6F5F2','#CFD1CA','#BFC6D0','#C9C9C3','#0540FF','#FFFFFF')
make('/tmp/w/art/out/streets-dark.png','#1B1D21','#34383E','#2B2E34','#22282A','#1C2A38','#15171A','#2E63FF','#05070B')
json.dump({'width':W,'height':H,'start':[round(float(RT[0,0]),1),round(float(RT[0,1]),1)],'end':[round(float(RT[-1,0]),1),round(float(RT[-1,1]),1)]},open('/tmp/w/art/out/streets.json','w'))
des=Image.open('/mnt/project-files/milebook/handoff/images/screens/turn-on-tracking.png').convert('RGB').crop((48,197,1134,1001))
S=Image.new('RGB',(W*2+10,H*2+10)); S.paste(des,(0,0)); S.paste(Image.open('/tmp/w/art/out/streets-light.png'),(W+10,0)); S.paste(Image.open('/tmp/w/art/out/streets-dark.png'),(W+10,H+10))
S.paste(Image.blend(des,Image.open('/tmp/w/art/out/streets-light.png'),.5),(0,H+10)); S.save('/tmp/w/art/s.png'); print(open('/tmp/w/art/out/streets.json').read(), des.getpixel((300,452)), RT[:3])
