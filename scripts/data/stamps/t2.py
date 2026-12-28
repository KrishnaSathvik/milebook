import numpy as np, cv2
from PIL import Image
from scipy.ndimage import map_coordinates
im=np.asarray(Image.open('/mnt/project-files/milebook/handoff/images/screens/bring-history.jpg').convert('RGB')).astype(np.float32); X0,Y0=80,600
A=im[Y0:1390,X0:1179]; L=A.mean(2)
F=np.array([(22,114),(259,42),(499,108),(757,18),(994,78),(994,630),(757,576),(499,666),(259,594),(22,654)],float)
B=np.array([(994,236),(1059,219),(1024,722),(800,772),(547,688),(304,732),(312,620)],float)   # exposed part of the grey sheet
def fit(p,q,t0,t1,ctr):
    d=q-p; n=np.array([d[1],-d[0]])/np.hypot(*d); 
    if n@(p-ctr)<0: n=-n
    off=np.arange(-7,9,.25); R=[]
    for tt in np.linspace(t0,t1,9):   # local fits
        S=[]
        for t in tt+np.linspace(-.02,.02,15): c=p+d*t; S.append(map_coordinates(L,[c[1]+n[1]*off,c[0]+n[0]*off],order=1,mode='nearest'))
        s=np.median(S,0); k=np.argmin(np.where(np.abs(off)<4.5,s,999)); bg=np.median(s[-6:]); h=(s[k]+bg)/2
        j=k
        while j<len(off)-1 and s[j]<h: j+=1
        o=off[j-1]+(h-s[j-1])/(s[j]-s[j-1]+1e-6)*.25; R.append((tt,o))
    R=np.array(R); a,b=np.polyfit(R[:,0],R[:,1],1); print(np.round(R[:,1],2)); P=p+n*b; Q=q+n*(a+b); return P,Q
def inter(l1,l2):
    (a,b),(c,d)=l1,l2; M=np.array([b-a,-(d-c)]).T; s=np.linalg.solve(M,c-a); return a+(b-a)*s[0]
cf=F.mean(0); n=len(F); rng_=[(.08,.92)]*n; rng_[4]=(.05,.24); rng_[5]=(.1,.9); rng_[7]=(.3,.7) ; rng_[8]=(.08,.92)
Lf=[]
for i in range(n):
    if i in(5,6,7): # against the grey sheet: offset the drawn centre line by half its width
        p,q=F[i],F[(i+1)%n]; Lf.append((p,q)); continue
    Lf.append(fit(F[i],F[(i+1)%n],*rng_[i],cf))
P=[inter(Lf[i-1],Lf[i]) for i in range(n)]
cb=np.array([700.,560.]); Lb=[fit(B[i],B[i+1],.12,.88,cb) for i in range(len(B)-1)]
Lb[5]=fit(np.array([304.,732.]),np.array([312.,620.]),.1,.85,cb)
Q=[inter(Lb[i-1],Lb[i]) for i in range(1,6)]
Q=[Lb[0][0]-(0*1),*Q,Lb[5][1]]; Q=np.array([[700,300],*([Q[0]-(Q[1]-Q[0])*.5]),*Q[1:-1],Q[-1]+(Q[-1]-Q[-2])*.5]) if False else np.array([(700.,Q[0][1]+(700-Q[0][0])*(Q[1][1]-Q[0][1])/(Q[1][0]-Q[0][0])),*Q[1:-1],Q[-1]+(Q[-1]-Q[-2])*.3])
P=np.array(P); print(P.round(1).tolist(),Q.round(1).tolist())
K=8; h,w=L.shape
def mask(p): m=np.zeros((h*K,w*K),np.uint8); cv2.fillPoly(m,[np.round((p+.5)*K).astype(int)],255); return cv2.resize(m,(w,h),interpolation=cv2.INTER_AREA).astype(np.float32)/255
IN=.45  # pull in a hair so no background light is left on the rim
def shrink(p,c): return p
al=np.maximum(mask(P),mask(Q))
# un-mix the page colour from half covered edge pixels
bg=np.array([250,249,245],np.float32); a3=np.maximum(al,.15)[...,None]; C=np.clip((A-bg*(1-a3))/a3,0,255); solid=al>.995
C=np.where(solid[...,None],A,C)
# edge pixels: take the colour of the nearest fully covered pixel's line
k=np.ones((3,3)); ed=(al>0)&~solid; near=cv2.erode(A,k); C=np.where(ed[...,None],np.minimum(C,near+18),C)
rim=(cv2.erode((al>.999).astype(np.uint8),k.astype(np.uint8))==0)&(al>0); C=np.where(rim[...,None],cv2.erode(np.where(solid[...,None],A,255).astype(np.float32),np.ones((5,5))),C); C[al==0]=C[al==0]*0+110
out=np.dstack([C,al*255]).round().clip(0,255).astype(np.uint8); ys,xs=np.where(al>0); b=(xs.min(),ys.min(),xs.max()+1,ys.max()+1); print('box on screen',b[0]+X0,b[1]+Y0,b[2]+X0,b[3]+Y0)
Image.fromarray(out,'RGBA').crop(b).save('/tmp/w/art/out/paper-map.png',optimize=True)
# dark version: paper at 78 %, route blue and orange kept, white casing and markers softened a little
R,G,Bl=[C[...,i] for i in range(3)]; blue=np.clip((Bl-np.minimum(R,G)-20)/150,0,1); org=np.clip((R-Bl-40)/150,0,1); v=np.maximum(blue,org)
pap=C*.78; 
tb=np.array([0x2E,0x63,0xFF],np.float32); to=np.array([0xFF,0x6A,0x1F],np.float32)
D=pap*(1-v[...,None])+(tb*blue[...,None]+to*org[...,None])/np.maximum(blue+org,1e-3)[...,None]*v[...,None]
out=np.dstack([D,al*255]).round().clip(0,255).astype(np.uint8); Image.fromarray(out,'RGBA').crop(b).save('/tmp/w/art/out/paper-map-dark.png',optimize=True)
S=Image.new('RGB',(w,h*2),(250,249,245)); S.paste(Image.new('RGB',(w,h),(9,10,12)),(0,h))
i1=Image.open('/tmp/w/art/out/paper-map.png'); i2=Image.open('/tmp/w/art/out/paper-map-dark.png'); T=Image.new('RGB',(w*2,h),(9,10,12)); T.paste(i1,(20,5),i1); T.paste(i2,(w+20,5),i2); T.save('/tmp/w/art/m.png'); print(i1.size)
T.crop((980,0,1099,300)).resize((476,1200),0).save('/tmp/w/art/mm.png')
