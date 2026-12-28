from art import *
from art import _p
def mist_of(v,h=70,rel=.05):
    """0 just above a nearer ridge, 1 well above it"""
    D=v.D; dn=np.zeros_like(D); dn[:-1]=D[1:]; e=(D>0)&(dn>0)&(D>dn*(1+rel))
    q=np.full(W,1e4,np.float32); o=np.ones_like(D)
    for y in range(H-1,-1,-1): q=np.where(e[y],0,q+1); o[y]=q
    return ss(0,h,o)
def strata_noise(z,h,seed,rough=.5):
    r=rng(seed); g=r.standard_normal(4096); g=np.convolve(g,[.25,.5,.25],'same'); g/=g.std()
    x=(z/h)%4095; return np.interp(x,np.arange(4096),g).astype(np.float32)
def land(a,v,seed=1,style='rock',tl=None,tlw=120,bias=-.02,contrast=1.2,len_=26,g=1.15,mist=0,far=0,band=None,bandamp=.33,ftone=.36,fk=.5,fsx=1.5,fsy=9,out=.035,ow=2,big=6,gam=1.0,open_=.12,water=None,wt=.35,mfloor=.4):
    t=tone_of(v,big=big,gam=gam); m=1
    if mist: 
        m=blur(mist_of(v,mist),26,4)*(v.land); t=t*(.35+.65*m)
    if far:   # paler with distance
        d=np.log(np.maximum(v.D,1)); lo,hi=np.percentile(d[v.land],[5,97]); t=t*(1-far*cl((d-lo)/(hi-lo)))
    if style=='rock': ink=rock(v,seed,len_,tone=t,g=g,contrast=contrast,bias=bias,open_=open_)
    elif style=='strata':
        sl=np.hypot(v.sx,v.sy); st=ss(.25,.9,sl*1.0)
        zz=v.Z+(noise(seed+20,30,30)-.5)*band*1.2
        b=strata_noise(zz,band,seed); tt=t+bandamp*.55*b*(.35+.65*st)
        ink=rock(v,seed,len_,tone=cl(tt),g=g,contrast=contrast,bias=bias,open_=open_)
        # thin ledge lines
        ph=(zz/(band*2.2)).astype(np.float32); gy=np.abs(np.gradient(ph,axis=0)); e=hatch(ph,np.where((gy<.11),.13+.25*t,0)*ss(.02,.05,sl)); 
        ink=np.maximum(ink,cl(e)*(noise(seed+9,30,3)>.38))
    elif style=='hill':
        ink=forest(seed,cl(ftone+(t-.5)*fk*1.6)*(mfloor+(1-mfloor)*m),fsx,fsy)
    if tl is not None:
        fm=ss(tlw*.5,-tlw*.5,v.Z-tl-(noise(seed+9,50,25)-.5)*2*tlw*.9)
        sp=noise(seed+30,2.2,6); fm=cut(1-fm+(sp-.5)*.5*(fm>0)*(fm<1),.5,.2)
        ft=cl(ftone+t*fk); 
        if far: ft=ft*(.45+.55*m) if mist else ft
        ink=ink*(1-fm)+forest(seed+5,ft,fsx,fsy)*fm
    if water is not None:
        w=(np.abs(v.Z-water)<1.5)&(np.hypot(v.sx,v.sy)<.02); w=cv2.morphologyEx(w.astype(np.uint8),cv2.MORPH_OPEN,np.ones((3,9),np.uint8))
        w=blur(w.astype(np.float32),.8); v.water=w
        p=12.0; tt=wt+.35*(noise(seed+40,40,6)-.5)+.25*(noise(seed+41,8,3)-.5)
        ink=ink*(1-w)+hlines(cl(tt,0,.8),p,seed+42,1.4)*w
    a.put(v.land.astype(np.float32),ink); a.ink=np.maximum(a.ink,cl(outlines(v,out,ow)))
    return t
def solid(a,mask,R=60,seed=1,kind='v',tone=.0,contrast=1.0,bump=6,bs=14,halo=6,outline=3,p=9,sx=1.4,sy=12,light=(-.62,-.45,.64),phase=None,extra=None,occ=True,open_=.14,flat=0):
    """shade a flat shape as if it were a rounded rock"""
    m=(mask>.5).astype(np.uint8); d=cv2.distanceTransform(m,cv2.DIST_L2,5); q=cl(d/R); z=R*np.sqrt(cl(1-(1-q)**2))
    z=blur(z,3)+bump*(noise(seed,bs,bs*1.6)-.5)*2+bump*.5*(noise(seed+1,bs/2.5,bs/1.5)-.5)*2
    gy,gx=np.gradient(z); n=np.sqrt(1+gx*gx+gy*gy); l=np.array(light)/np.linalg.norm(light)
    s=(-gx*l[0]-gy*l[1]+l[2])/n; w=m>0
    lo,hi=np.percentile(s[w],[4,95]); t=cl(1-(s-lo)/(hi-lo)); t=.55*t+.45*uni(t,w); t=cl((t-.5)*contrast+.5+tone)
    if extra is not None: t=cl(t+extra)
    if flat: t=t*(1-flat)+flat*.5
    t=np.where(t<open_,t*.3,t)
    if kind=='v': ink=cut(uni(noise(seed+3,sx,sy)*.65+noise(seed+4,sx*2.2,sy*2)*.35),t*.93)
    elif kind=='h': ink=cut(uni(noise(seed+3,sy,sx)*.65+noise(seed+4,sy*2,sx*2.2)*.35),t*.93)
    elif kind=='hatch': ink=hatch(phase,t*.85)
    elif kind=='line': ink=hlines(t*.85,p,seed+5,5)
    elif kind=='dot': ink=cut(uni(noise(seed+3,sx*1.6,sx*1.4)*.7+noise(seed+4,sx*3.4,sx*3)*.3),t*.95)
    if halo: a.erase(np.maximum(blur(dil(mask,halo),1),mask))
    k=m*255; e=cv2.dilate(k,np.ones((outline,outline),np.uint8))-cv2.erode(k,np.ones((2,2),np.uint8)) if outline else k*0
    ink=np.maximum(ink*mask,blur(e/255.,.6)); mm=np.maximum(mask,blur(e/255.,.6)); a.ink=a.ink*(1-mask)+ink*mask; a.ink=np.maximum(a.ink,blur(e/255.,.6))
    if occ: a.occ=np.maximum(a.occ,mm)
    return t
def curve(pts,n=60):
    """smooth curve through points"""
    from scipy.interpolate import CubicSpline
    p=np.asarray(pts,float); t=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))]; u=np.linspace(0,t[-1],n)
    return CubicSpline(t,p)(u) if len(p)>2 else np.stack([np.interp(u,t,p[:,0]),np.interp(u,t,p[:,1])],1)
def fluted(a,c,w,seed=1,sp=7,halo=6,shade_=(.12,.85),wob=.25,brk=.3,cap=None,edge=3,base=0.0,occ=True,light=-1,ends=False):
    """a round trunk, column or cactus arm along the curve c, widths w, drawn with long strokes"""
    c=np.asarray(c,float); n=len(c); w=np.broadcast_to(np.asarray(w,float),(n,)).copy()
    if cap=='round':   # domed tip at the start of the curve
        t=np.r_[0,np.cumsum(np.hypot(*np.diff(c,axis=0).T))]; r0=w[min(3,n-1)]*.55; u=np.r_[r0*(1-np.cos(np.linspace(0.06,np.pi/2,12))),np.linspace(r0*1.05,t[-1],n)]; w=np.interp(u,t,w)*np.sqrt(np.clip(1-np.clip(1-u/r0,0,1)**2,0.004,1)); c=np.c_[np.interp(u,t,c[:,0]),np.interp(u,t,c[:,1])]; n=len(c); cap=None; edge=3
    d=np.gradient(c,axis=0); N=np.stack([-d[:,1],d[:,0]],1); N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9
    if N[:,0].mean()<0 and abs(N[:,0].mean())>.1: N=-N
    L_=c+N*w[:,None]/2; R_=c-N*w[:,None]/2; m=poly(np.concatenate([L_,R_[::-1]]))
    if cap=='round':
        for q,ww in((c[0],w[0]),(c[-1],w[-1])):
            z=np.zeros((H,W),np.uint8); cv2.circle(z,(int(q[0]*16),int(q[1]*16)),int(ww*8),255,-1,cv2.LINE_AA,4); m=np.maximum(m,z/255.).astype(np.float32)
    if halo: a.erase(np.maximum(blur(dil(m,halo),.8),m))
    else: a.erase(m)
    r=rng(seed); k=max(3,int(w.max()/sp)); P_=[]; ink=np.zeros((H,W),np.uint8)
    for i in range(k+1):
        u=-1+2*(i+.0)/k; pos=math.sin(u*math.pi/2*.97)   # lines crowd at the edges
        side=N[:,0].mean()>0; right=pos if side else -pos
        tn=shade_[0]+(shade_[1]-shade_[0])*ss(-.35,1,right)+.22*ss(-.75,-1,right); tn=tn+base
        th=max(1.0,tn*sp*.95*math.cos(u*1.25)**.4)
        wb=np.interp(np.arange(n),np.linspace(0,n-1,max(3,n//5)),r.standard_normal(max(3,n//5)))*wob*sp
        q=c+N*(w[:,None]/2*pos)+N*wb[:,None]
        ww=th*np.clip(1+.5*np.interp(np.arange(n),np.linspace(0,n-1,max(3,n//3)),r.standard_normal(max(3,n//3))),.15,2)
        if brk: ww=np.where(np.interp(np.arange(n),np.linspace(0,n-1,max(3,n//3)),r.random(max(3,n//3)))<brk*(1-tn),0.0,ww)
        s=0
        while s<n-1:   # split where broken
            if ww[s]<=0: s+=1; continue
            e=s
            while e<n and ww[e]>0: e+=1
            if e-s>=2: 
                o=taper(q[s:e],0,np.r_[ww[s:e][:-1],.4] if e<n else ww[s:e]); cv2.fillPoly(ink,[_p(o)],255,cv2.LINE_AA,4)
            s=e
    e=np.zeros((H,W),np.uint8); cv2.polylines(e,[_p(L_),_p(R_)],False,255,edge,cv2.LINE_AA,4)
    if ends: cv2.polylines(e,[_p([L_[0],R_[0]]),_p([L_[-1],R_[-1]])],False,255,edge,cv2.LINE_AA,4)
    if cap=='round':
        cs,_=cv2.findContours((m>.5).astype(np.uint8),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE); cv2.drawContours(e,cs,-1,255,edge,cv2.LINE_AA)
    a.ink=np.maximum(a.ink,np.maximum(ink/255.*dil(m,1),e/255.).astype(np.float32))
    if occ: a.occ=np.maximum(a.occ,m)
    return m
def tuft(a,x,y,r_,seed,n=60,w=2,lo=0,hi=360,flat=1.0,halo=4,core=.35):
    """ball of spiky leaves (Joshua tree, yucca)"""
    r=rng(seed); S_=[]
    for i in range(n):
        t=math.radians(r.uniform(lo,hi)); l=r_*r.uniform(.72,1.1); S_.append(taper([(x+math.cos(t)*l*.1,y-math.sin(t)*l*.1*flat),(x+math.cos(t)*l,y-math.sin(t)*l*flat)],w*1.6,.6))
    m=poly(S_); 
    m=np.zeros((H,W),np.uint8)
    for s in S_: cv2.fillPoly(m,[_p(s)],255,cv2.LINE_AA,4)
    m=(m/255.).astype(np.float32); 
    if halo: a.erase(blur(dil(m,halo),.8))
    if core: cv2.circle(m,(int(x),int(y)),int(r_*core),1,-1,cv2.LINE_AA)
    a.add(m); a.occ=np.maximum(a.occ,m)
def joshua(a,x,yb,h,seed,w=None):
    r=rng(seed); w=w or h*.085; T=[]
    def br(p,ang,l,ww,dep):
        q=(p[0]+math.sin(ang)*l,p[1]-math.cos(ang)*l); mid=((p[0]+q[0])/2+r.normal(0,l*.05),(p[1]+q[1])/2)
        fluted(a,curve([p,mid,q],14),np.linspace(ww,ww*.8,14),r.integers(1e6),sp=6,halo=3,brk=.35,wob=.5,shade_=(.3,.95))
        if dep==0 or l<h*.13: T.append((q[0],q[1],h*r.uniform(.085,.11))); return
        for s in((-1,1) if r.random()<.85 else (-1,.1,1)): br(q,ang*.55+s*r.uniform(.42,.75),l*r.uniform(.62,.82),ww*.8,dep-1)
    br((x,yb),r.normal(0,.05),h*.36,w,3)
    for i,(tx,ty,tr) in enumerate(sorted(T,key=lambda q:q[1])): tuft(a,tx,ty-tr*.2,tr,seed*97+i,46,2,-35,215,1,3,.42)
def saguaro(a,x,yb,h,seed,arms=((-1,.45,.32,.75),(1,.38,.30,.62)),w=None):
    w=w or h*.115; n=40
    for s,at,reach,top in arms:
        y0=yb-h*at; X=x+s*(w*.5+h*reach*.42); yt=yb-h*top
        c=curve([(x,y0),(x+s*w*.9,y0+w*.12),(X-s*w*.05,y0-w*.45),(X,y0-w*1.5),(X,yt)],30); fluted(a,c[::-1],np.r_[np.linspace(.55,.78,5),np.full(25,.78)]*w,seed+int(at*100)+s,sp=7,cap='round',halo=4,brk=0,wob=.04,shade_=(.22,.8))
    fluted(a,curve([(x,yb-h),(x,yb-h/2),(x,yb+6)],n),np.r_[np.linspace(.7,1,6),np.linspace(1,1.03,n-14),np.linspace(1,.85,8)]*w,seed,sp=7.5,cap='round',halo=4,brk=0,wob=.04,shade_=(.2,.85))
def palm(a,x,yb,h,seed,lean=.18,w=None,n=11,fr=.36):
    """leaning trunk, separate fronds with hanging leaflets"""
    r=rng(seed); w=w or h*.04; tx=x+lean*h; ty=yb-h; c=curve([(x,yb),(x+lean*h*.35,yb-h*.5),(tx,ty)],40)
    fluted(a,c,np.linspace(w*1.5,w*.8,40),seed,sp=5,halo=4,brk=.2,shade_=(.25,.9))
    A=list(np.linspace(-38,218,n)+r.normal(0,5,n)); A.sort(key=lambda q:-math.sin(math.radians(q)))
    for an in A:
        t=math.radians(an); l=h*fr*r.uniform(.9,1.12)*(1 if math.sin(t)>-.2 else .8); K=26; u=np.linspace(0,1,K)
        px=tx+math.cos(t)*l*u; py=ty-math.sin(t)*l*.80*u+l*.58*u**2.0; rb=np.c_[px,py]; d=np.gradient(rb,axis=0); d/=np.hypot(*d.T)[:,None]; G=[]
        for k in range(2,K):
            q=l*.27*math.sin(min(1,k/(K-1)*.98+.10)*math.pi)**.55*r.uniform(.85,1.1)
            for s in(-1,1):
                dx=d[k][0]*.75+s*-d[k][1]*.62; dy=d[k][1]*.75+s*d[k][0]*.62+.42; z=math.hypot(dx,dy)
                G.append(taper([(px[k],py[k]),(px[k]+dx/z*q*.55,py[k]+dy/z*q*.5),(px[k]+dx/z*q*.92,py[k]+dy/z*q+3)],3.4,.8))
        m=np.zeros((H,W),np.uint8)
        for s in G: cv2.fillPoly(m,[_p(s)],255,cv2.LINE_AA,4)
        m=np.maximum(m/255.,lines([rb],3)).astype(np.float32); full=dil(m,3); a.erase(blur(dil(cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8)),3),.8)); a.add(m); a.occ=np.maximum(a.occ,m)
def canopy_shape(x,y,w,h,seed,n=22):
    r=rng(seed); m=np.zeros((H,W),np.uint8)
    for i in range(n):
        t=r.uniform(0,2*math.pi); q=r.random()**.5; cv2.circle(m,(int(x+math.cos(t)*w*.5*q),int(y+math.sin(t)*h*.5*q)),int(min(w,h)*r.uniform(.12,.24)),255,-1,cv2.LINE_AA)
    return m.astype(np.float32)/255
def leafy(a,x,y,w,h,seed,tone=.08,n=26,halo=4,R=None,bs=16):
    m=canopy_shape(x,y,w,h,seed,n); solid(a,m,R or min(w,h)*.45,seed,'dot',tone=tone,bump=14,bs=bs,halo=halo,outline=2,contrast=1.1); return m
def broad(a,x,yb,h,seed,w=None,tone=.1,trunk=.09):
    w=w or h*.85; fluted(a,curve([(x,yb),(x+3,yb-h*.6)],12),np.linspace(h*trunk,h*trunk*.6,12),seed,sp=5,halo=3)
    leafy(a,x,yb-h*.62,w*.85,h*.66,seed,tone)
def boulders(a,L_,seed,kind='v',R=None,**k):
    """list of (x, y, w, h): rounded rocks"""
    r=rng(seed)
    for i,(x,y,w,h) in enumerate(L_):
        t=np.linspace(0,2*np.pi,26)[:-1]; q=1+.09*r.standard_normal(25); q=np.convolve(np.r_[q,q,q],[.25,.5,.25],'same')[25:50]
        px=np.sign(np.cos(t))*np.abs(np.cos(t))**.75*w/2*q+x; py=np.sign(np.sin(t))*np.abs(np.sin(t))**.75*h/2*q+y
        m=poly(np.stack([px,py],1)); solid(a,m,R or min(w,h)*.42,seed+i,kind,bump=k.get('bump',5),bs=k.get('bs',14),halo=k.get('halo',3),outline=3,tone=k.get('tone',.0),contrast=1.15,sx=k.get('sx',1.3),sy=k.get('sy',8))
def bigtrunk(a,x,yt,yb,w0,w1,seed,sp=12,flare=.35,**k):
    n=60; u=np.linspace(0,1,n); ww=w0+(w1-w0)*u**1.2+w1*flare*np.clip((u-.8)/.2,0,1)**2
    return fluted(a,np.stack([np.full(n,x)+3*np.sin(u*5+seed),yt+(yb-yt)*u],1),ww,seed,sp=sp,wob=.42,brk=k.pop('brk',.42),**k)
def dunes_grid(seed,side=1400,half=700.,wl=170,amp=22,warp=60,big=0,ang=.25,skew=.72):
    """transverse dunes: long windward side, steep slip face"""
    y,x=np.mgrid[0:side,0:side].astype(np.float32)*(2*half/side)
    def nz(s,k): n=blur(rng(s).standard_normal((side,side)),k/(2*half/side)); return n/n.std()
    ph=(y*math.cos(ang)+x*math.sin(ang)+warp*nz(seed,120)+warp*.35*nz(seed+1,45))/wl; f=ph-np.floor(ph)
    h=np.where(f<skew,ss(0,1,f/skew)*.5+.5*f/skew,1-ss(0,1,(f-skew)/(1-skew))*.4-.6*(f-skew)/(1-skew))
    A=amp*(1+.45*nz(seed+2,150)).clip(.25,2.2); return (h*A+big*nz(seed+3,260)).astype(np.float32)
def dunes(a,seed,top,bot,dist=520,camh=16,az=20,fov=50,ripple=1,tone=0.,vmax=5,near=60,grid=None,far=1100,sun=(-.75,-.1,.45),**kw):
    G=dunes_grid(seed,**(grid or {})); v=view(0,0,az,dist,camh,fov,top=top,bot=bot,near=near,far=far,vmax=vmax,vmin=.2,half=700.,Gin=G)
    t=tone_of(v,light=sun,big=3,lo=3,hi=90); t=cl((t-.5)*1.25+.47+tone)
    n,_,_=fall(v,22,seed,1.1,.05); dark=cut(n,np.where(t>.5,t*.98,0))
    # ripples: thin lines that follow the crests, spaced evenly on the paper
    zz=blur(v.Z,1); ph=((YY+ (zz-zz.min())*1.6*v.S/np.maximum(v.D,1)*.35 + (noise(seed+5,70,25)-.5)*16)/11.5).astype(np.float32)
    rp=hatch(ph,cl(.10+.42*t)*(t<.62)*(noise(seed+6,45,4)>.42))*ripple
    a.put(v.land.astype(np.float32),np.maximum(dark,rp)); a.ink=np.maximum(a.ink,cl(outlines(v,.03,2))); return v
def steam(a,x,yb,yt,w0,w1,seed,drift=.2,jet=True,dark=None):
    """white column of steam with soft hatched edges"""
    r=rng(seed); m=np.zeros((H,W),np.uint8); n=46
    for i in range(n):
        u=i/(n-1); y=yb+(yt-yb)*u; w=w0+(w1-w0)*u**.8; cx=x+drift*(yb-yt)*u**1.7
        for k in range(3): cv2.circle(m,(int(cx+r.normal(0,w*.22)),int(y+r.normal(0,6))),int(w*r.uniform(.24,.42)),255,-1,cv2.LINE_AA)
    m=m.astype(np.float32)/255; a.erase(np.maximum(blur(dil(m,5),2),m))
    d=cv2.distanceTransform((m>.5).astype(np.uint8),cv2.DIST_L2,5); z=blur(np.sqrt(d*60),5)+18*(noise(seed+1,26,26)-.5); gy,gx=np.gradient(z); s=(gx*.7+gy*.5); s=uni(s,m>.5)
    t=ss(.55,1,s)*.42*m*ss(0,8,d); ph=((d*1.0+(noise(seed+4,50,50)-.5)*50)/10).astype(np.float32); a.ink=np.maximum(a.ink,hatch(ph,t)*m)
    e=cv2.Canny((m>.5).astype(np.uint8)*255,50,150); a.ink=np.maximum(a.ink,blur(e/255.,.8)*1.2*(noise(seed+6,12,12)>.35)); a.ink=cl(a.ink)
    if jet:
        J=[]
        for i in range(26):
            q=r.normal(0,1); l=(yb-yt)*r.uniform(.25,.75); u=np.linspace(0,1,10); J.append(np.stack([x+q*w0*.13*(1+u*1.6)+drift*l*u**2*.4,yb-l*u],1))
        a.add(lines(J,1)*m)
    a.occ=np.maximum(a.occ,m); return m
def sea(a,y0,y1,seed,p=13,base=.34,spark=.5,refl=.5,wave=1.0,**k):
    """open water: longer swells, crests left open"""
    lake(a,y0,y1,seed,p=p,base=base,spark=spark,refl=refl,wob=3.2,**k)
    r=rng(seed+50); er=np.zeros((H,W),np.uint8); ln=np.zeros((H,W),np.uint8)
    for i in range(int(46*wave)):
        d=r.random()**.7; y=y0+(y1-y0)*(.06+.94*d); l=(26+130*d)*r.uniform(.6,1.4); x=r.uniform(-40,W+40); h=(2+10*d)*r.uniform(.7,1.3); u=np.linspace(-1,1,16)
        top=y-h*(1-np.abs(u)**1.6)*(1+.3*np.sin(u*7+i)); bot_=y+h*.45*(1-u*u)
        cv2.fillPoly(er,[_p(np.r_[np.c_[x+u*l,top-2],np.c_[x+u*l,bot_][::-1]])],255,cv2.LINE_AA,4)
        cv2.fillPoly(ln,[_p(np.r_[np.c_[x+u*l,bot_],np.c_[x+u*l*.96,bot_+h*.55*(1-u*u)][::-1]])],255,cv2.LINE_AA,4); cv2.polylines(ln,[_p(np.c_[x+u*l,top])],False,255,1,cv2.LINE_AA,4)
    m=(YY>=y0+4).astype(np.float32)*(1-(k.get('mask') is not None)*(1-(k.get('mask') if k.get('mask') is not None else 0)))
    a.erase(er/255.*m); a.add((ln/255.*m).astype(np.float32))
def surf(a,x0,x1,y,seed,h=9):
    n=60; x=np.linspace(x0,x1,n); r=noise(seed,6,6)[10,:n]*h; a.erase(poly(np.r_[np.c_[x,y-r*.6],np.c_[x,y+r+3][::-1]])); a.add(lines([np.c_[x,y+r+3]],2))
def birds(a,L_,w=2):
    S=[]
    for x,y,s in L_:
        u=np.linspace(0,1,8); S+= [np.c_[x-s*u,y-s*.42*np.sin(u*2.5)],np.c_[x+s*u,y-s*.42*np.sin(u*2.5)]]
    a.erase(blur(dil(lines(S,w),4),1)); a.add(lines(S,w))

def rough(p,amp,seed,step=6,closed=False):
    """break up a smooth outline"""
    p=np.asarray(p,float); q=np.r_[p,p[:1]] if closed else p; t=np.r_[0,np.cumsum(np.hypot(*np.diff(q,axis=0).T))]; n=max(8,int(t[-1]/step)); u=np.linspace(0,t[-1],n); c=np.c_[np.interp(u,t,q[:,0]),np.interp(u,t,q[:,1])]
    r=rng(seed); o=np.zeros((n,2))
    for k,a_ in((22,1),(9,.55),(4,.32),(1.5,.15)):
        m=max(2,int(n/k)); o+=a_*amp*np.c_[np.interp(np.arange(n),np.linspace(0,n-1,m),r.normal(0,1,m)),np.interp(np.arange(n),np.linspace(0,n-1,m),r.normal(0,1,m))]
    if not closed: w=np.minimum(1,np.minimum(np.arange(n),n-1-np.arange(n))/4)[:,None]; o=o*w
    return c+o
def topfade(a,y0,y1,seed,sx=1.6,sy=20,wave=60):
    """let the picture break up into open strokes towards the top"""
    k=ss(y0*H,y1*H,YY+wave*(noise(seed,60,30)-.5)); n=uni(noise(seed+1,sx,sy)*.7+noise(seed+2,sx*3,sy*2)*.3); a.ink*=cl((k*1.12-.06-n)/.12+.5); a.occ=a.occ*(blur(k,8)>.5)
def meadow(a,top,seed,rows=22,h0=16,h1=64,dens=1.0,lean=.2,gapf=.35,curl=.38):
    """grass that fills the ground from top(x) to the lower edge"""
    f=top if callable(top) else (lambda x:top+0*x); m=(YY>f(XX)).astype(np.float32); a.put(m,np.zeros((H,W),np.float32)); r=rng(seed); y0=float(np.mean(f(np.arange(W))))
    for k in range(rows):
        t=k/(rows-1); base=(H-y0-4)*t**1.25+h0*.6; p1,p2,p3=r.uniform(0,6.28,3); amp=8+10*t
        c=noise(seed+k,70+60*t,9)[int(H/2)]; d=lambda x,c=c:0.0 if c[int(np.clip(x,0,W-1))]<gapf else .45+.7*c[int(np.clip(x,0,W-1))]
        yb=lambda x,base=base,p1=p1,p2=p2,amp=amp:f(x)+base+amp*math.sin(x/190+p1)+amp*.5*math.sin(x/83+p2)
        grass(a,-20,W+20,yb,h0+(h1-h0)*t,seed+100+k,int((520-300*t)*dens),env=d,curl=curl,lean=lean,w=2 if t>.12 else 1)
def dune2d(a,left,crest,right,seed,yb=None,lit=.20,dark=.62,p=12,tl=.35,halo=6,flip=False):
    """a dune drawn by hand: outline left+right of the summit, an S-shaped crest running down between the lit and the shaded side"""
    yb=yb or H+10; L_=curve(left,90); C=curve(crest,90); R_=curve(right,90)      # all start at the summit
    whole=poly(np.r_[L_[::-1],R_,[(R_[-1,0],max(yb,R_[-1,1])),(L_[-1,0],max(yb,L_[-1,1]))]]); dk=poly(np.r_[C[::-1],R_,[(R_[-1,0],max(yb,R_[-1,1])),(C[-1,0],max(yb,C[-1,1]))]])
    if flip: dk=whole*(1-dk)
    a.erase(np.maximum(dil(whole,halo),whole)); a.occ=np.maximum(a.occ,whole); lt=whole*(1-dk); s=-1 if flip else 1
    d=dist_to(1-(lt>.5)*1.0) if False else 0
    w=(noise(seed,90,50)-.5)*120+16*np.sin(XX/115+seed)
    ph=((YY+s*XX*tl+w)/p).astype(np.float32); dc=cv2.distanceTransform((dk<.5).astype(np.uint8),cv2.DIST_L2,5)
    t=cl(lit*(.35+1.1*noise(seed+1,70,30))+.16*ss(160,0,dc)*0)*(noise(seed+2,46,6)>.33)*ss(0,26,dc); a.ink=np.maximum(a.ink,hatch(ph,t)*lt)
    ph2=((s*XX*.62-YY*.78+(noise(seed+3,70,70)-.5)*46)/(p*.80)).astype(np.float32); dl=cv2.distanceTransform((lt<.5).astype(np.uint8),cv2.DIST_L2,5)
    t2=cl(dark+.30*ss(130,0,dl)-.22*ss(60,320,dl)+.35*(noise(seed+4,70,60)-.5)); a.ink=np.maximum(a.ink,hatch(ph2,t2)*dk)
    a.add(lines([L_,R_],3)); a.add(lines([C],3))

def river(a,pts,w0,w1,seed,tone=.26,amp=3,power=1.6,edge=3):
    """a stream that widens towards the viewer: open water with broken lines"""
    c=curve(pts,90); w=w0+(w1-w0)*np.linspace(0,1,90)**power; s=rng(seed); wob=np.interp(np.arange(90),np.arange(0,90,6),s.normal(0,1,15)); x=c[:,0]+wob*amp; w=w*(1+.10*np.interp(np.arange(90),np.arange(0,90,7),s.normal(0,1,13)))
    L_=np.c_[x-w/2,c[:,1]]; R_=np.c_[x+w/2,c[:,1]]; m=poly(np.r_[L_,R_[::-1]]); a.erase(np.maximum(blur(dil(m,5),1),m)); F_=[]; ks=np.arange(90)
    for v_ in np.arange(-.86,.87,.115):   # long strokes that follow the current, broken by light
        g=np.interp(ks,np.arange(0,90,5),s.random(18)); q=np.c_[x+w*v_*.5,c[:,1]]; on=(g>.40)&(w*.115*.5>3.2) if abs(v_)<.8 else (g>.30)
        b=0
        while b<89:
            if not on[b]: b+=1; continue
            e=b
            while e<90 and on[e]: e+=1
            if e-b>2: tk=np.clip(w[b:e]*.024,1.3,7)*np.sin(np.linspace(.15,np.pi-.15,e-b))**.6; F_.append(taper(q[b:e],0,tk))
            b=e
    z=np.zeros((H,W),np.uint8)
    for f in F_: cv2.fillPoly(z,[_p(f)],255,cv2.LINE_AA,4)
    a.ink=np.maximum(a.ink,z/255.*m); a.add(lines([L_,R_],edge)); a.occ=np.maximum(a.occ,m)
