from eng import *
SS=2
EQ=.35
def rng(s): return np.random.default_rng(s)
def cl(a,lo=0,hi=1): return np.clip(a,lo,hi)
def ss(a,b,x): t=cl((x-a)/(b-a)); return t*t*(3-2*t)
def blur(a,sx,sy=None): return cv2.GaussianBlur(a.astype(np.float32),(0,0),sigmaX=sx,sigmaY=sy or sx)
def uni(a,m=None):
    """rank-equalise to 0..1 (over mask)"""
    x=a if m is None else a[m]; q=np.quantile(x[::7] if x.size>7000 else x,np.linspace(0,1,257)); q=q+np.arange(257)*1e-7
    return np.interp(a,q,np.linspace(0,1,257)).astype(np.float32)
def noise(seed,sx,sy=None,shape=None):
    n=rng(seed).standard_normal(shape or (H,W)).astype(np.float32); return uni(blur(n,sx,sy))
YY,XX=np.mgrid[0:H,0:W].astype(np.float32)
class Art:
    def __init__(s): s.ink=np.zeros((H,W),np.float32); s.occ=np.zeros((H,W),np.float32)
    def put(s,mask,pat): s.ink=s.ink*(1-mask)+pat*mask; s.occ=np.maximum(s.occ,mask)
    def erase(s,mask): s.ink=s.ink*(1-mask)
    def add(s,pat): s.ink=np.maximum(s.ink,pat)
# ---------- vector helpers
def _p(pts): return np.round(np.asarray(pts,np.float64)*16).astype(np.int32).reshape(-1,1,2)
def poly(pts,shape=None):
    m=np.zeros(shape or (H,W),np.uint8); L_=pts if isinstance(pts,list) and len(pts) and np.ndim(pts[0])==2 else [pts]
    cv2.fillPoly(m,[_p(p) for p in L_],255,cv2.LINE_AA,4); return m.astype(np.float32)/255
def lines(L_,w=2,shape=None):
    """polylines, integer width at 2x"""
    m=np.zeros(shape or (H,W),np.uint8); cv2.polylines(m,[_p(p) for p in L_],False,255,int(w),cv2.LINE_AA,4); return m.astype(np.float32)/255
def taper(pts,w0,w1):
    """closed outline of a stroke whose width runs w0 -> w1"""
    p=np.asarray(pts,float); d=np.gradient(p,axis=0); n=np.stack([-d[:,1],d[:,0]],1); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9
    w=np.linspace(w0,w1,len(p))[:,None]/2 if np.isscalar(w1) else np.asarray(w1)[:,None]/2
    return np.concatenate([p+n*w,(p-n*w)[::-1]])
def dil(m,r):
    k=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(2*int(r)+1,)*2); return cv2.dilate(m,k)
def dist_to(m): return cv2.distanceTransform((m<.5).astype(np.uint8),cv2.DIST_L2,5)
# ---------- hatching
def hatch(phase,tone,soft=None):
    """engraved lines along integer values of phase, thickness follows tone 0..1"""
    f=np.abs((phase-np.floor(phase))-.5)*2      # 0 at line centre
    if soft is None:
        gy,gx=np.gradient(phase); soft=np.hypot(gx,gy)*2.0+1e-4
    t=np.maximum(tone,0)
    return cl((t-f)/soft+.5)*ss(0.02,.1,tone)
def hlines(tone,p,seed,wob=2.0,y=None):
    y=YY if y is None else y
    w=(noise(seed,90,14)-.5)*2*wob
    return hatch((y+w)/p,tone)
# ---------- sky
def sky(a,seed,skyline,p=13.4,cloud=.45,halo=11,top=(.0,.16),sun=None,dens=.25,y1=None,streak=1):
    """broken horizontal lines, open clouds, fading out to the top"""
    c=noise(seed,150,26)*.72+noise(seed+1,60,7)*.28; c=uni(c)
    t=dens*ss(cloud-.13,cloud+.14,c)*(.75+.5*noise(seed+2,40,5))
    # each line starts and stops on its own: quantise the cloud mask per line
    row=np.clip(np.round(YY[:,0]/p-.5)*p+p/2,0,H-1).astype(int); t=t[row]
    y=YY/H; side=np.abs(XX/W-.5)*2
    f=ss(top[0]+.05,top[1],y+(.09*side**2)); t=t*f
    d=dist_to(a.occ if skyline is None else skyline); t=t*ss(halo*.55,halo*1.5,d)
    if sun:
        sx,sy,r=sun; q=np.hypot(XX-sx*W,YY-sy*H)
        t=np.where(q<r*W,0,np.maximum(t,dens*ss(r*W*2.6,r*W*1.2,q)*.9)*ss(r*W,r*W+7,q))
    s=hlines(t,p,seed+3,1.3); s=s*(1-a.occ) if skyline is None else s*(1-skyline)
    a.ink=np.maximum(a.ink,s)
    if sun: a.ink=np.maximum(a.ink,cl(1.6-np.abs(np.hypot(XX-sx*W,YY-sy*H)-r*W))*(1-a.occ))
# ---------- land
def outlines(v,rel=.035,w=2,minpx=0):
    D=v.D; land=D>0
    up=np.zeros_like(D); up[1:]=D[:-1]
    e=land&((up==0)|(up>D*(1+rel)))
    e[0]=False
    sk=land&(up==0); sk[0]=False
    k=np.ones((w,w),np.uint8)
    m=cv2.dilate(e.astype(np.uint8)*255,k); s=cv2.dilate(sk.astype(np.uint8)*255,np.ones((w+1,w+1),np.uint8))
    m=np.maximum(m,s); return blur(m/255.,.7)*1.25
def fall(v,len_=24,seed=1,g=1.1,jump=.03,wob=0):
    """noise smeared down the slope: the strokes of the engraving"""
    ca,sa=math.cos(v.a),math.sin(v.a)
    r=v.sx*ca-v.sy*sa; fo=v.sx*sa+v.sy*ca
    d=np.maximum(v.D,1); sl=r*r+fo*fo+1e-9
    # downhill step: (-r,-fo) in plan, -sl in height
    vx=-r*v.f/d; vy=v.S*(sl)/d+ (-fo)*(-(v.y0-YY))/d*-1*-1*0 + (-(-fo))*(YY-v.y0)/d*1.0
    m=np.hypot(vx,vy)+1e-9; vx=(vx/m).astype(np.float32); vy=(vy/m).astype(np.float32)
    s=np.sign(vy)+(vy==0); vx*=s; vy*=s
    vx=blur(vx,2.2); vy=blur(vy,2.2); m=np.hypot(vx,vy)+1e-6; vx/=m; vy/=m
    n=blur(rng(seed).standard_normal((H,W)),g); out=np.zeros((H,W),np.float32)
    n=np.ascontiguousarray(n/n.std(),np.float32); vx=np.ascontiguousarray(vx,np.float32); vy=np.ascontiguousarray(vy,np.float32)
    L.lic(P(n),P(vx),P(vy),P(v.D),W,H,int(len_),F(jump),P(out))
    return uni(out,v.land),vx,vy
def tone_of(v,lo=4,hi=94,gam=1.0,ve=None,light=(-.62,-.25,.6),big=0):
    s=shade(v,light,ve or min(v.ve,2.2))
    if big: s=s*.6+blur(np.where(v.land,s,s[v.land].mean()),big)*.4
    a_,b=np.percentile(s[v.land],[lo,hi]); return cl(1-(s-a_)/(b-a_))**gam
def cut(noise_,tone,soft=.13): return cl((tone-noise_)/soft+.5)
def rock(v,seed=1,len_=26,tone=None,g=1.15,contrast=1.2,bias=-.03,open_=.12,jump=.03):
    t=tone_of(v) if tone is None else tone
    n,vx,vy=fall(v,len_,seed,g,jump); n2,_,_=fall(v,int(len_*2.2),seed+7,g*2.2,jump)
    n=uni(n*.62+n2*.38,v.land)
    t=cl((t-.5)*contrast+.5+bias); t=np.where(t<open_,t*.35,t)
    return cut(n,t*.93)
def forest(seed,tone,sx=1.5,sy=9,soft=.16):
    n=uni(noise(seed,sx,sy)*.7+noise(seed+1,sx*2.3,sy*2)*.3); return cut(n,tone,soft)
# ---------- trees
def conifer_small(x,yb,h,w,r,lean=0):
    """jagged little conifer outline"""
    n=max(5,int(h/9)); L_=[];R=[]
    for i in range(n+1):
        t=i/n; ww=w*.5*t**.85; y=yb-h+h*t
        L_+= [(x-ww*(1+.25*r.random()),y),(x-ww*.55,y+1.5)] if 0<i<n else [(x-ww,y)]
        R+= [(x+ww*(1+.25*r.random()),y),(x+ww*.55,y+1.5)] if 0<i<n else [(x+ww,y)]
    return np.array(L_[::1]+R[::-1]) if True else None
def treeline(a,base,hmin,hmax,seed,dens=1.0,x0=0,x1=W,dark=.97,env=None,fill=True,shapes=conifer_small,ratio=.36):
    """row of dark trees standing on y=base (number or function of x), pale edge between them"""
    r=rng(seed); b=base if callable(base) else (lambda x:base)
    n=int((x1-x0)/((hmin+hmax)*.5*ratio)*1.9*dens); xs=r.uniform(x0,x1,n); hs=r.uniform(hmin,hmax,n)
    if env is not None: hs=hs*np.array([env(x) for x in xs])
    o=np.argsort(-hs)
    body=np.zeros((H,W),np.uint8); ink=np.zeros((H,W),np.uint8); g=[]
    for i in o:
        if hs[i]<6: continue
        p=shapes(xs[i],b(xs[i])+2,hs[i],hs[i]*ratio*r.uniform(.8,1.2),r); q=_p(p)
        cv2.polylines(ink,[q],True,0,3,cv2.LINE_AA,4); cv2.polylines(body,[q],True,255,3,cv2.LINE_AA,4)
        cv2.fillPoly(ink,[q],255,cv2.LINE_AA,4); cv2.fillPoly(body,[q],255,cv2.LINE_AA,4)
        # lit left edge: a few pale strokes
        xx,h=xs[i],hs[i]
        for k in range(int(h/16)):
            t=r.uniform(.3,.95); y=b(xx)-h+h*t; ww=h*ratio*.5*t
            cv2.line(ink,(int((xx-ww*.75)*16),int(y*16)),(int((xx-ww*.35)*16),int((y-h*.09)*16)),0,1,cv2.LINE_AA,4)
    m=body/255.; a.put(m.astype(np.float32),(ink/255.*dark).astype(np.float32))
def big_conifer(a,x,yt,yb,w,seed,gap=.0,halo=5,dens=1.0):
    """the tall engraved conifer of the design: trunk, drooping boughs, hanging needles"""
    r=rng(seed); h=yb-yt; body=np.zeros((H,W),np.uint8); N=[];B=[]
    n=int(h/19); sil=[]
    for i in range(n):
        t=(i+.35)/n; y=yt+h*t; ww=w*.5*(t**.8)*(1-.12*(t>.93)) 
        for sgn in(-1,1):
            l=ww*r.uniform(.78,1.18); sag=l*(.10+.30*t)*r.uniform(.7,1.3); k=max(5,int(l/5))
            u=np.linspace(0,1,k); bx=x+sgn*l*u; by=y+sag*u**1.4-6*np.sin(u*3.1)*(1-t)
            B.append(np.stack([bx,by],1))
            m=int(l/3.0*dens)+2
            for q in r.uniform(.04,1.03,m):
                px=x+sgn*l*q; py=y+sag*q**1.4; ln=(7+11*t)*(1.12-q*.62)*r.uniform(.7,1.25)
                N.append([(px,py-1),(px+sgn*ln*.45,py+ln)])
                if r.random()<.35: N.append([(px,py),(px+sgn*ln*.7,py-ln*.35)])
            sil.append(np.array([(x,y-10),(x+sgn*l*1.05,y+sag*.9),(x+sgn*l*1.0,y+sag+10),(x,y+22)]))
    nd=lines(N,1); br=lines(B,2); core=poly(taper([(x,yt-8),(x,yt+h*.3),(x,yb)],1.5,max(5,w*.05)))
    m=np.zeros((H,W),np.uint8)
    for s in sil: cv2.fillPoly(m,[_p(s)],255,cv2.LINE_AA,4)
    m=m.astype(np.float32)/255
    a.erase(np.maximum(blur(dil(m,halo),1.0),m)); a.occ=np.maximum(a.occ,m)
    # inner shade: darker on the right and near the trunk
    q=cl(1-np.abs(XX-x)/(w*.5*np.maximum((YY-yt)/h,.02)**.8+1)); sh=ss(.35,.95,q+ (XX>x)*.10)
    dk=blur(rng(seed+1).standard_normal((H,W)),1.2,3.5); dk=uni(dk)
    a.add(np.maximum.reduce([nd,br,core,m*cut(dk,sh*.75)]))
def grass(a,x0,x1,yb,h,seed,n,env=None,bg=True,lean=.0,w=2,curl=.35):
    r=rng(seed); G=[]
    for i in range(n):
        x=r.uniform(x0,x1); hh=h*r.uniform(.45,1.1)*(env(x) if env else 1)
        if hh<4: continue
        y=(yb(x) if callable(yb) else yb)+r.uniform(-2,4); d=(r.normal(0,curl)+lean)*hh; u=np.linspace(0,1,6)
        G.append(np.stack([x+d*u**1.8,y-hh*u*(1-.12*u*abs(d)/hh)],1))
    g=lines(G,w)
    if bg: a.erase(blur(dil(g,3),.8))
    a.add(g); return g
# ---------- water
def lake(a,y0,y1,seed,p=11.5,refl=.8,base=.42,src=None,x=None,spark=.35,mask=None,comp=.9,wob=1.6,shore=True):
    """flat water: horizontal lines, broken by light, darker where the land is mirrored"""
    y0=int(y0);y1=int(y1); t=np.zeros((H,W),np.float32)
    S=blur(a.ink,16,7) if src is None else src
    rows=np.arange(y0,y1); s=np.clip(y0-6-(rows-y0)*comp*(y0/H/.5),0,H-1).astype(int); t[y0:y1]=S[s]
    dep=(YY-y0)/max(1,(y1-y0))
    t=base*(1-refl)+t*refl*.85+.08
    # vertical slurs of light, broken into dashes
    v1=noise(seed,9,3)*.55+noise(seed+4,26,5)*.45; v1=uni(v1)
    t=t*(1-spark)+spark*1.3*t*ss(.25,.62,v1)*1.5-.22*ss(.78,.93,v1)
    t=cl(t,0.0,.86); persp=p*(.62+.62*dep); ph=np.zeros((H,W),np.float32)
    yy=(YY[:,0]-y0).clip(0); step=1/(p*(.62+.62*(yy/max(1,y1-y0)))); ph=np.cumsum(step)[:,None]+(noise(seed+2,90,10)-.5)*2*wob/p
    pat=hatch(ph.astype(np.float32),t); m=((YY>=y0)&(YY<y1)).astype(np.float32)
    if mask is not None: m=m*mask
    a.put(m,pat)
    if shore: a.ink[y0-2:y0+2]=np.maximum(a.ink[y0-2:y0+2],m[y0:y0+1]*.95)
def groundline(a,w=5): a.ink[H-w:]=1
# ---------- output
def save(a,name,levels=4,base=True):
    if base: groundline(a)
    x=cl(a.ink); g=cv2.resize(x,(W//2,H//2),interpolation=cv2.INTER_AREA)
    g=cl((g-.5)*1.25+.5)
    q=np.round(g*3).astype(np.uint8)
    # drop specks of the faintest grey: smaller file, cleaner look
    im=Image.fromarray(q,'P'); im.putpalette([0]*12); f=f'/tmp/w/art/out/{name}.png'
    im.save(f,'PNG',bits=2,optimize=True,transparency=bytes([0,85,170,255])); return os.path.getsize(f)
def alpha(n): return np.asarray(Image.open(f'/tmp/w/art/out/{n}.png').convert('RGBA'))[...,3:]/255.
def preview(names,f,cols=3,scale=1.0):
    ink=np.array([0x12,0x38,0xb8]);pa=np.array([0xf5,0xef,0xe0]); T=[]
    for n in names:
        al=alpha(n)
        im=Image.fromarray((pa*(1-al)+ink*al).astype(np.uint8))
        if scale!=1: im=im.resize((int(im.width*scale),int(im.height*scale)),Image.LANCZOS)
        T.append(im)
    w,h=T[0].size; g=12; r=math.ceil(len(T)/cols); S=Image.new('RGB',(cols*(w+g)+g,r*(h+g)+g),tuple(pa))
    for i,t in enumerate(T): S.paste(t,(g+i%cols*(w+g),g+i//cols*(h+g)))
    S.save(f)
