import numpy as np, math, ctypes, os, sys, io, urllib.request, cv2
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
from scipy import ndimage as ndi
sys.path.insert(0,'/tmp/w'); import terr
L=ctypes.CDLL('/tmp/w/art/src/r.so'); F=ctypes.c_float; P=lambda a:a.ctypes.data_as(ctypes.POINTER(F)); I=ctypes.c_int
W,H=1320,1212
def zgrid(lat,lon,half,side):
    """metres grid centred on lat,lon; row0 north"""
    f=f'/tmp/w/art/g/{lat:.4f}_{lon:.4f}_{int(half)}_{side}.npy'
    if os.path.exists(f): return np.load(f)
    c=2*half/side
    z=int(np.clip(math.ceil(math.log2(156543*math.cos(math.radians(lat))/c)),5,14))
    kx=111320*math.cos(math.radians(lat)); ky=110950
    la=lat+np.linspace(half,-half,side)/ky; lo=lon+np.linspace(-half,half,side)/kx
    N=2**z*256; X=(lo+180)/360*N-.5; Y=(1-np.arcsinh(np.tan(np.radians(la)))/math.pi)/2*N-.5
    x0,x1=int(X[0])//256,int(X[-1]+1)//256; y0,y1=int(Y[0])//256,int(Y[-1]+1)//256
    T=[(x,y) for x in range(x0,x1+1) for y in range(y0,y1+1)]
    def g(t):
        for _ in range(4):
            try:
                fn=f'/tmp/w/tc/{z}_{t[0]%2**z}_{t[1]}.png'
                if not os.path.exists(fn):
                    b=urllib.request.urlopen(f'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{t[0]%2**z}/{t[1]}.png',timeout=40).read(); tmp=fn+f'.{os.getpid()}'; open(tmp,'wb').write(b); os.replace(tmp,fn)
                return terr.tile(z,t[0]%2**z,t[1])
            except Exception as e: err=e
        print('tile fail',z,t,err); return np.zeros((256,256),np.float32)
    with ThreadPoolExecutor(16) as ex: R=list(ex.map(g,T))
    M=np.zeros(((y1-y0+1)*256,(x1-x0+1)*256),np.float32)
    for (x,y),a in zip(T,R): M[(y-y0)*256:(y-y0+1)*256,(x-x0)*256:(x-x0+1)*256]=a
    mx,my=np.meshgrid((X-x0*256).astype(np.float32),(Y-y0*256).astype(np.float32))
    G=cv2.remap(M,mx,my,cv2.INTER_CUBIC); np.save(f,G); return G
class View: pass
def view(lat,lon,az,dist,camh=300,fov=42,tx=.5,top=.27,bot=.76,near=None,far=None,vmax=4,vmin=1,side=2400,smooth=0,despike=0,Gin=None,extra=None,w=W,h=H,half=None,camabs=None,ve=None,flat0=None):
    """camera sits dist metres from the target, looking along az (deg)."""
    half=half or dist*1.9; far=far or dist*2.7; near=near or dist*.25
    if Gin is not None: G=Gin; side=G.shape[0]
    else: G=zgrid(lat,lon,half,side)
    c=2*half/side
    if despike:
        q=max(3,int(despike/c)|1); k=cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(q,q)); o=cv2.morphologyEx(G,cv2.MORPH_OPEN,k); G=np.where(G-o>25,o,G); G=np.maximum(G,-5).astype(np.float32); G=cv2.GaussianBlur(G,(0,0),1.2)
    if extra is not None: G=extra(G,c)
    if flat0 is not None: G=np.maximum(G,flat0)
    if smooth: G=cv2.GaussianBlur(G,(0,0),smooth)
    a=math.radians(az); n=side
    cx=n/2-math.sin(a)*dist/c; cy=n/2+math.cos(a)*dist/c
    cg=G[int(np.clip(cy,0,n-1)),int(np.clip(cx,0,n-1))]; zc=camabs if camabs is not None else float(cg)+camh
    f=w/2/math.tan(math.radians(fov/2)); x0=w*tx; r=1.0012
    tm=np.zeros(w,np.float32); tn=np.zeros(w,np.float32)
    G=np.ascontiguousarray(G,np.float32)
    L.elev(P(G),n,F(c),F(cx),F(cy),F(zc),F(a),F(f),F(x0),w,F(near),F(far),F(r),P(tm),P(tn))
    t1=float(tm.max()); t0=float(np.percentile(tn,30))
    S=(bot-top)*h/max(t1-t0,1e-6)
    S=min(max(S,vmin*f),vmax*f) if ve is None else ve*f
    y0=bot*h+S*t0
    D=np.zeros((h,w),np.float32);GX=D.copy();GY=D.copy()
    L.render(P(G),n,F(c),F(cx),F(cy),F(zc),F(a),F(f),F(x0),F(S),F(y0),w,h,F(near),F(far),F(r),P(D),P(GX),P(GY))
    v=View(); v.D=D;v.GX=GX;v.GY=GY;v.G=G;v.c=c;v.a=a;v.S=S;v.f=f;v.y0=y0;v.zc=zc;v.x0=x0;v.ve=S/f;v.w=w;v.h=h;v.cx=cx;v.cy=cy
    v.land=D>0
    sm=lambda A:cv2.remap(A,GX,GY,cv2.INTER_LINEAR)
    v.Z=sm(G)
    gy,gx=np.gradient(G,c); gy=-gy   # east, north slopes
    v.sx=sm(gx.astype(np.float32)); v.sy=sm(gy.astype(np.float32))
    return v
def shade(v,light=(-.62,-.25,.6),ve=1.6):
    """light in camera frame: right, forward, up"""
    ca,sa=math.cos(v.a),math.sin(v.a)
    r=v.sx*ca-v.sy*sa; fo=v.sx*sa+v.sy*ca   # slope along right / forward
    r=r*ve; fo=fo*ve
    n=np.sqrt(1+r*r+fo*fo); l=np.array(light)/np.linalg.norm(light)
    return (-r*l[0]-fo*l[1]+l[2])/n
