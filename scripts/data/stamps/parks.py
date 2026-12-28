from lib import *
from art import _p
P={}
def park(name):
    def d(f): P[name]=f; return f
    return d
def lm(v): return v.land.astype(np.float32)
def finish(a,seed,**k): sky(a,seed,None,**k); return a

@park('acadia')
def _():
    a=Art(); v=view(44.352,-68.226,270,10500,40,fov=44,top=.30,bot=.66,near=4200,vmax=5,despike=90)
    land(a,v,3,'rock',tl=230,tlw=60,ftone=.20,fk=.62,fsx=1.5,fsy=6,mist=50,bias=-.03,big=14)
    y=int(.655*H); treeline(a,y,20,46,4,ratio=.45); sea(a,y,H,8)
    # near granite ledge with spruces
    boulders(a,[(120,1010,420,210),(330,1090,360,170),(60,1130,460,210),(500,1160,330,120),(230,1180,420,130)],31,'v',R=46,sy=6,tone=-.06)
    big_conifer(a,95,.42*H,980,190,5); big_conifer(a,235,.55*H,1015,140,6); surf(a,480,690,1196,4)
    return finish(a,21,cloud=.5)
@park('american-samoa')
def _():
    a=Art(); v=view(-14.268,-170.655,225,5200,20,fov=46,top=.27,bot=.68,near=1500,vmax=3,despike=220,flat0=0)
    land(a,v,4,'rock',tl=620,tlw=120,ftone=.12,fk=.80,fsx=1.6,fsy=5,mist=60,water=0,big=12)
    y=int(.68*H); sea(a,y,H,9); surf(a,0,W,y+4,6,6)
    m=poly(np.array([(W*.55,H),(W*.68,1120),(W*.85,1085),(W+5,1060),(W+5,H)])); a.put(m,hlines(np.full((H,W),.12,np.float32)*(noise(5,30,4)>.45),12,6)*m); a.add(lines([np.array([(W*.55,H),(W*.68,1120),(W*.85,1085),(W+5,1060)])],3))
    palm(a,1190,1130,680,3,lean=-.20); palm(a,1290,1150,520,4,lean=-.12)
    grass(a,960,W,H,50,7,300)
    return finish(a,22,cloud=.42)
@park('arches')
def _():
    a=Art(); v=view(38.44,-109.23,128,34000,60,fov=30,top=.44,bot=.66,near=11000,vmax=5)
    land(a,v,5,'rock',bias=-.10,mist=40,open_=.2)
    y=.655*H
    m=(YY>y+8*np.sin(XX/190)+10*(noise(4,120,9)-.5)).astype(np.float32); t=.24+.25*(noise(6,70,8)-.5)+.12*(YY-y)/(H-y); a.put(m,hlines(cl(t),12.5,7,6)*m); a.ink=np.maximum(a.ink,(noise(8,3,2)>.985)*m*.9)
    # freestanding arch
    out=curve([(330,1075),(318,930),(352,720),(410,540),(520,405),(690,350),(860,395),(975,520),(1020,700),(1040,880),(1075,1070)],160)
    inn=curve([(905,1070),(890,900),(880,760),(842,640),(770,560),(690,528),(610,556),(548,640),(520,770),(512,920),(525,1075)],140)
    r=rng(3); w=lambda c,s:c+np.stack([np.interp(np.arange(len(c)),np.arange(0,len(c),6),rng(s).normal(0,7,len(range(0,len(c),6)))),np.interp(np.arange(len(c)),np.arange(0,len(c),7),rng(s+1).normal(0,5,len(range(0,len(c),7))))],1)
    m=poly(np.concatenate([w(out,1),w(inn,3)])); b=strata_noise(YY+(noise(3,90,30)-.5)*40,26,4)*.16
    solid(a,m,95,5,'v',bump=9,bs=22,extra=b,contrast=1.2,sx=1.6,sy=9,halo=9)
    led=hlines(((strata_noise(YY+(noise(3,90,30)-.5)*40,30,8)>.9)*.35).astype(np.float32),30,9,8)*m; a.add(led*(noise(4,30,3)>.4))
    boulders(a,[(300,1110,230,120),(420,1130,180,90),(1090,1105,260,130),(960,1125,170,80),(700,1165,120,50),(560,1180,90,40)],41,'v',R=34,sy=7)
    grass(a,0,W,H-4,40,7,240,env=lambda x:.5+.5*abs(x/W-.5)*2)
    return finish(a,23,cloud=.5)
@park('badlands')
def _():
    a=Art(); v=view(43.76,-101.97,48,2500,22,fov=46,top=.31,bot=.74,near=900,vmax=9)
    land(a,v,6,'strata',band=6,bandamp=.42,bias=-.05,contrast=1.35,mist=40,g=1.2)
    y=int(.735*H); g=lambda x:y+10*np.sin(x/170+1); m=(YY>g(XX)).astype(np.float32); a.put(m,np.zeros((H,W),np.float32))
    meadow(a,g,60,24,14,62)
    return finish(a,24,cloud=.55)
@park('big-bend')
def _():
    a=Art(); v=view(29.265,-103.30,135,9500,100,fov=42,top=.27,bot=.78,near=3300)
    land(a,v,7,'rock',mist=60,bias=0)
    y=int(.775*H); m=(YY>y+10*np.sin(XX/200)).astype(np.float32); a.put(m,hlines(cl(.16+.3*(noise(7,60,8)-.5)),13,8,5)*m)
    boulders(a,[(150,1130,260,130),(330,1160,190,90),(1120,1150,230,110)],51,'v',R=36,sy=7)
    # ocotillo wands and century plants
    r=rng(5)
    for x0,yb,h,n in((1090,1130,560,13),(1215,1160,430,10)):
        for i in range(n):
            d=(i/(n-1)-.5)*1.05; u=np.linspace(0,1,30); c=np.c_[x0+d*h*(u**1.35)*.8,yb-h*u*(1-.22*abs(d))*r.uniform(.8,1)]
            a.erase(dil(lines([c],5),3)); 
        for i in range(n):
            d=(i/(n-1)-.5)*1.05; hh=h*r.uniform(.8,1); u=np.linspace(0,1,40); c=np.c_[x0+d*h*(u**1.35)*.8,yb-hh*u*(1-.22*abs(d))]
            th=[ [q,(q[0]+s*8,q[1]-5)] for q in c[3::1] for s in(-1,1)]; a.add(lines([c],5)); a.add(lines([np.array(t) for t in th],1)); a.occ=np.maximum(a.occ,dil(lines([c],5),5)); a.add(poly(taper([c[-1],(c[-1][0]+d*20,c[-1][1]-38)],9,1)))
    tuft(a,420,1150,120,8,46,8,5,175,1,4,.2); tuft(a,640,1190,90,9,40,7,5,175,1,4,.2)
    grass(a,0,W,H,36,9,260)
    return finish(a,25,cloud=.5)
@park('biscayne')
def _():
    a=Art(); y=int(.60*H)
    sea(a,y,H,10,base=.36,refl=.75)
    # low mangrove island
    m=np.zeros((H,W),np.float32)
    for i,(x,w,h) in enumerate([(300,300,90),(470,260,110),(640,300,96),(800,240,120),(960,260,84),(1090,200,60)]): m=np.maximum(m,canopy_shape(x,y-h*.62,w,h*1.15,70+i,34))
    m=m*(YY<y+2); solid(a,m,46,12,'dot',tone=.16,bump=16,bs=15,contrast=1.2)
    r=rng(6); R_=[]
    for x in np.arange(190,1170,11): 
        q=x+r.normal(0,4); R_.append(curve([(q,y-26),(q+r.normal(0,8),y-8),(q+r.normal(0,16),y+12)],8))
    a.erase(((YY>y-24)&(YY<y+8)&(XX>190)&(XX<1175)).astype(np.float32)*.75); a.add(lines(R_,3)); 
    for x,h,l,s in((560,300,.12,3),(640,390,-.10,4),(735,270,.16,5),(400,240,-.14,8)): palm(a,x,y-50,h,s,lean=l,fr=.40,w=15)
    lk=Art(); lake(a,y+10,int(H),11,p=12.5,base=.34,refl=.75,shore=False,spark=.5)
    sea2=0
    birds(a,[(1000,330,30),(1075,385,22),(930,400,18)])
    # small sail
    a.put(poly([(1010,y+150),(1010,y-10),(1100,y+140)]),hlines(np.full((H,W),.18,np.float32),9,5)); a.add(lines([np.array([(1010,y-14),(1010,y+168)]),np.array([(1010,y-10),(1102,y+142),(1010,y+150)])],3)); a.put(poly([(1000,y+140),(945,y+140),(1000,y+15)]),np.zeros((H,W),np.float32)); a.add(lines([np.array([(1000,y+140),(945,y+140),(1000,y+15),(1000,y+140)])],2)); a.put(poly([(930,y+160),(1125,y+156),(1090,y+186),(955,y+186)]),np.ones((H,W),np.float32))
    return finish(a,26,cloud=.40,sun=(.24,.36,.062))
@park('black-canyon-of-the-gunnison')
def _():
    a=Art(); v=view(38.575,-107.725,92,2500,150,fov=50,top=.21,bot=.98,near=1000,vmax=1.5,vmin=.8)
    land(a,v,9,'rock',mist=90,bias=.10,contrast=1.0,len_=34,open_=.10,big=0)
    # the river, far below
    river(a,[(540,930),(560,980),(588,1050),(606,1130),(618,H+10)],8,84,4,power=1.2,amp=2)
    return finish(a,27,cloud=.5)
@park('bryce-canyon')
def _():
    a=Art(); v=view(37.62,-112.16,225,3200,70,fov=46,top=.25,bot=.56,near=1500,vmax=3.4)
    land(a,v,10,'strata',band=18,bandamp=.36,mist=60,bias=-.16,far=.45,tl=2330,tlw=60,ftone=.22)
    r=rng(8)
    def slope(pts,s,tone=.16):
        m=poly(rough(np.array(pts,float),4,s)); m=np.maximum(m,poly(np.array(pts,float))); a.erase(dil(m,6)); a.occ=np.maximum(a.occ,m); n=uni(noise(s,1.5,13)*.6+noise(s+1,3.4,26)*.4); b=strata_noise(YY+(noise(s,120,30)-.5)*24,15,s)*.10; ly=hlines((.10+.34*(strata_noise(YY+(noise(s+3,140,40)-.5)*46,20,s)>.55)).astype(np.float32),12.5,s+4,9)*(noise(s+5,40,4)>.34); a.ink=np.maximum(a.ink*(1-m),np.maximum(cut(n,cl(tone*.6+b+.25*(noise(s+2,40,40)-.5))),ly)*m); a.add(lines([rough(np.array(pts[:-2],float),4,s)],3))
    def spire(x,yb,h,w,s,skirt=1.5):
        q=rng(s); y=0.0; W_=[]
        while y<h: 
            bl=q.uniform(.07,.22)*h; k=.34+.62*(y/h)**.75; ww=w*k*q.uniform(.80,1.16); W_.append((y,ww*.94)); W_.append((min(h,y+bl*.35),ww*1.05)); W_.append((min(h,y+bl*.74),ww)); W_.append((min(h,y+bl*.88),ww*q.uniform(.74,.94))); y+=bl
        W_[0]=(0,w*.16); W_[-1]=(h,w*skirt); t=np.array(W_); dx=q.normal(0,w*.035,len(t)); L_=np.c_[x-t[:,1]/2+dx,yb-h+t[:,0]]; R_=np.c_[x+t[:,1]/2+dx,yb-h+t[:,0]]; m=poly(rough(np.r_[L_,R_[::-1]],1.8,s,step=5))
        u=(XX-x)/(w*.5); sh=cl(.10+.80*ss(-.25,.55,u+.25*(noise(s,14,20)-.5)))
        yy=YY+7*np.sqrt(np.clip(1.2-u*u,0,1.2))+(noise(s+1,30,8)-.5)*8; b=strata_noise(yy,12,s); n=uni(noise(s+2,1.4,9)*.65+noise(s+3,3,20)*.35)
        a.erase(np.maximum(blur(dil(m,8),1),m)); ink=cut(n,cl(sh+b*.10)*.96); bot=ss(yb,yb-h*.10,YY); 
        for y_ in t[2::4,0]: ink=np.maximum(ink,(np.abs(yy-(yb-h+y_+6))<2.2+1.6*ss(-.5,.8,u))*(noise(s+5,16,4)>.18))
        a.ink=np.maximum(a.ink*(1-m),ink*m*(.0+1*(bot>.25))); a.add(lines([L_,R_],2)*0); e=cv2.dilate(m,np.ones((3,3)))-cv2.erode(m,np.ones((2,2))); a.ink=np.maximum(a.ink,blur(e,.6)*(bot>.4)); a.occ=np.maximum(a.occ,m)
    slope([(-20,760),(180,700),(420,740),(640,790),(860,745),(1120,700),(1340,740),(1340,H),(-20,H)],41,.12)
    for i,(x,yb,h,w) in enumerate([(430,800,300,62),(520,815,370,70),(610,830,300,64),(700,835,350,70),(790,815,280,62),(880,800,330,66)]): spire(x,yb,h,w,500+i)
    slope([(-20,800),(200,785),(430,778),(560,798),(660,808),(790,796),(900,775),(1100,770),(1340,790),(1340,H),(-20,H)],42,.15)
    for i,(x,yb,h,w) in enumerate([(300,960,440,96),(1025,960,460,98),(180,940,560,112),(1150,930,540,112),(50,960,500,108),(1275,950,600,120)]): spire(x,yb,h,w,520+i)
    slope([(-20,930),(150,905),(330,930),(520,1000),(690,1030),(860,1000),(1030,930),(1200,900),(1340,920),(1340,H),(-20,H)],43,.20)
    for i,(xx,yt,w) in enumerate([(640,860,116),(745,940,92),(545,960,80),(840,1020,64),(455,1040,58)]): big_conifer(a,xx,yt,H+10,w,300+i)
    grass(a,0,W,H,40,9,460)
    return finish(a,28,cloud=.5)
@park('canyonlands')
def _():
    a=Art(); v=view(38.27,-109.85,135,8500,150,fov=44,top=.30,bot=.84,near=2500,vmax=3)
    land(a,v,11,'strata',band=45,bandamp=.42,mist=60,bias=-.03,contrast=1.3)
    m=poly(np.array([(-5,1010),(90,985),(210,1000),(300,1050),(360,1120),(470,1150),(640,1160),(820,1150),(980,1100),(1100,1085),(1200,1040),(W+5,1030),(W+5,H+5),(-5,H+5)])); solid(a,m,60,13,'h',bump=12,bs=20,extra=strata_noise(YY,16,4)*.2,sx=1.4,sy=9)
    # juniper
    fluted(a,curve([(170,1010),(190,930),(150,860),(180,800)],24),np.linspace(34,14,24),4,sp=5,wob=.5); fluted(a,curve([(185,935),(240,890),(270,840)],16),np.linspace(18,9,16),5,sp=5,wob=.5)
    leafy(a,150,770,170,130,6,.18,30); leafy(a,270,810,130,90,7,.18,24); leafy(a,80,840,110,70,8,.18,20)
    grass(a,0,W,H,36,9,220)
    return finish(a,29,cloud=.5)

@park('capitol-reef')
def _():
    a=Art(); v=view(38.295,-111.265,2,2600,40,fov=46,top=.24,bot=.80,near=950,vmax=3.2)
    land(a,v,12,'strata',band=20,bandamp=.36,bias=-.02,contrast=1.3,mist=40)
    y=int(.795*H); m=(YY>y+10*np.sin(XX/220)).astype(np.float32); a.put(m,hlines(cl(.14+.3*(noise(7,60,8)-.5)),13,8,5)*m); a.ink=np.maximum(a.ink,(noise(8,3,2)>.988)*m)
    boulders(a,[(1180,1110,260,140),(1050,1150,150,80),(90,1170,220,90)],61,'v',R=36,sy=7)
    for i,(x,yb,h) in enumerate([(250,1130,300),(430,1085,170),(80,1070,160),(560,1060,110)]): broad(a,x,yb,h,5+i,w=h*.8,tone=.12,trunk=.07)
    r=rng(4)
    for i in range(12): tuft(a,r.uniform(20,W-20),r.uniform(1040,1190),r.uniform(16,30),90+i,34,3,-5,185,1,3,.35)
    grass(a,0,W,H,34,9,300)
    return finish(a,30,cloud=.5)
@park('carlsbad-caverns')
def _():
    a=Art(); r=rng(8)
    # chamber wall: ribbed rock around a pale opening
    o=curve([(330,860),(350,700),(420,560),(560,455),(700,430),(850,470),(960,580),(1000,720),(1010,870)],80); hole=poly(np.r_[o,[(1010,900),(330,900)]])
    o=rough(o,9,5); hole=poly(np.r_[o,[(1010,900),(330,900)]]); d=dist_to(hole); q=np.arctan2(YY-700,XX-670); wall=1-hole
    top=ss(.10*H,.30*H,YY+60*(noise(4,60,30)-.5)+55*np.abs(XX/W-.5)*2)
    tn=cl(.25+.75*ss(0,330,d)+ .5*(noise(5,40,40)-.5))*top
    n=uni(noise(6,1.5,16)*.6+noise(7,3,30)*.4); a.put(wall*(top>0.02),cut(n,tn*.96)*wall); a.occ=np.maximum(a.occ,wall*(top>.3))
    # daylight, a far hill and swallows or bats
    a.occ[:]=np.maximum(a.occ,hole*0)
    sk=Art(); sky(sk,31,np.zeros((H,W),np.float32)+wall,cloud=.45,top=(-.4,-.2)); a.ink=np.where(hole>.5,sk.ink,a.ink)
    v=view(31.877,-104.857,0,9000,60,fov=60,tx=.53,top=.50,bot=.70,near=3500); b=Art(); land(b,v,3,'rock',bias=-.08); mm=hole*lm(v); a.ink=a.ink*(1-mm)+b.ink*mm
    a.ink=np.maximum(a.ink,lines([o],4))
    # bats
    for i in range(34):
        u=i/33; x=930-560*u+r.normal(0,26); y=760-330*u**1.4+r.normal(0,24); s=6+9*(1-abs(u-.5)); 
        p_=[(x-s*1.6,y-s*.2),(x-s*.8,y-s*.8),(x-s*.25,y-s*.1),(x,y-s*.45),(x+s*.25,y-s*.1),(x+s*.8,y-s*.8),(x+s*1.6,y-s*.2),(x+s*.9,y+s*.1),(x+s*.4,y+s*.45),(x,y+s*.35),(x-s*.4,y+s*.45),(x-s*.9,y+s*.1)]
        a.add(poly(np.array(p_)))
    # floor and pool
    fl=(YY>870+16*np.sin(XX/120)+20*(noise(9,50,9)-.5)).astype(np.float32); a.put(fl,cut(uni(noise(10,12,1.5)*.6+noise(11,24,3)*.4),cl(.25+.6*ss(.0,.6,np.abs(XX/W-.5)*1.4)+.15*(YY-870)/340))*fl)
    pool=((np.abs((XX-660)/300)**2.2+np.abs((YY-1090)/62)**2.2)<1).astype(np.float32); lake(a,1024,1156,12,p=11,base=.3,refl=.3,mask=blur(pool,.8),shore=False); a.add(cl(1.4-np.abs((np.abs((XX-660)/300)**2.2+np.abs((YY-1090)/62)**2.2)-1)*45))
    # stalactites and stalagmites
    def spike(x,y0,y1,w,s,down=True):
        n=40; u=np.linspace(0,1,n); ww=w*(1-u)**.75+5; ww*=1+.10*np.sin(u*26+s); fluted(a,np.c_[np.full(n,x)+3*np.sin(u*6+s),y0+(y1-y0)*u],ww,s,sp=8,halo=7,wob=.3,brk=.25,shade_=(.12,.95))
    for i,(x,l,w,t) in enumerate([(70,520,84,250),(170,330,60,235),(255,430,70,240),(345,250,50,250),(430,170,38,260),(520,120,30,270),(1010,190,40,255),(1090,360,66,245),(1180,260,52,235),(1262,540,88,250),(880,130,32,265)]): spike(x,70,t+l,w,40+i)
    for i,(x,l,w,b_) in enumerate([(130,360,140,1185),(300,190,92,1130),(1190,430,160,1195),(1040,210,100,1130),(420,110,60,1040),(935,120,64,1050)]): spike(x,b_,b_-l,w,60+i)
    topfade(a,.10,.33,14)
    return a
@park('channel-islands')
def _():
    a=Art(); y=int(.64*H); sea(a,y,H,13)
    # a chain of steep islets, one pierced by an arch
    def isle(pts,s,**k): m=poly(np.array(pts)); solid(a,m,k.pop('R',60),s,'v',bump=12,bs=24,contrast=1.25,extra=strata_noise(YY+XX*.12,16,s)*.14,**k); return m
    isle(rough(np.array([(540,y+2),(566,690),(640,668),(655,628),(800,618),(905,604),(925,560),(1060,548),(1170,556),(1190,600),(1290,612),(W+10,622),(W+10,y+2)]),6,5),5,tone=-.14)
    isle(rough(np.array([(-10,y+8),(-10,400),(70,392),(190,404),(248,398),(262,455),(330,470),(380,476),(392,560),(470,575),(498,650),(560,672),(590,730),(604,y+8)]),8,6),6)
    out=rough(np.array([(636,y+16),(650,716),(640,664),(664,600),(730,588),(820,598),(858,622),(870,690),(862,730),(888,y+16)]),6,7); hol=rough(curve([(828,y+16),(816,750),(798,708),(762,692),(728,706),(706,748),(694,y+16)],40),4,8); isle(np.r_[out,hol],7,R=40)
    isle(rough(np.array([(958,y+22),(978,722),(972,680),(1000,628),(1034,618),(1050,664),(1046,700),(1076,y+22)]),5,9),8,R=34)
    for x0,x1 in((-10,612),(632,712),(812,896),(948,1084)): surf(a,x0,x1,y+12,int(x0)+20,8)
    birds(a,[(760,380,34),(860,330,26),(690,300,20),(930,420,18)],3)
    # near bluff with giant coreopsis
    b=np.array([(-5,H+5),(-5,985),(90,970),(200,1000),(310,1040),(420,1110),(500,H+5)]); solid(a,poly(b),60,21,'v',bump=9,bs=20)
    for i,(x,yb,h) in enumerate([(70,985,150),(175,1005,120),(270,1040,95)]):
        fluted(a,curve([(x,yb),(x+6,yb-h*.5),(x+2,yb-h)],14),np.linspace(20,13,14),70+i,sp=5); 
        for k,(dx,dy) in enumerate([(-40,-10),(38,-14),(0,-40),(-20,-34),(24,-36)]): tuft(a,x+dx,yb-h+dy,30,80+i*5+k,34,3,-20,200,1,3,.4)
    return finish(a,31,cloud=.5)
@park('congaree')
def _():
    a=Art(); y=int(.735*H)
    treeline(a,y,230,420,14,dens=1.3,dark=.0,shapes=conifer_small,ratio=.2) if False else None
    # misty wall of far trunks
    r=rng(4); n=uni(noise(5,2.0,60)*.75+noise(6,5,14)*.25); f=ss(.20*H,.36*H,YY+70*(noise(7,70,40)-.5)); lt=1-.62*np.exp(-((XX-700)/230)**2-((YY-620)/330)**2); a.put((YY<y)*(f>0)*1.0,cut(n,.62*f*lt)); 
    a.occ=np.maximum(a.occ*0,(YY<y)*(f>.02))
    for i,x in enumerate([380,505,600,820,905,1010]): 
        w=[40,30,24,26,34,44][i]; bigtrunk(a,x,-20,y+6,w*.7,w,120+i,sp=7,flare=1.0,base=-.05,halo=8)
    lake(a,y,H,15,p=12,base=.35,refl=1.0,spark=.45)
    def cyp(x,w,yb,s):
        n=80; u=np.linspace(0,1,n); ww=w*(.72+.28*u)+w*1.35*np.clip((u-.62)/.38,0,1)**2.2; fluted(a,np.c_[np.full(n,x)+4*np.sin(u*4+s),-20+(yb+20)*u],ww,s,sp=11,halo=9,wob=.4,brk=.35,shade_=(.14,.95))
    cyp(165,120,1080,5); cyp(1130,150,1120,6)
    for i,(x,h,yb) in enumerate([(300,120,1090),(345,76,1100),(395,100,1075),(60,90,1130),(965,110,1125),(920,70,1130),(1010,60,1150),(1270,130,1140),(250,60,1120),(560,60,1010),(700,44,985)]):
        u=np.linspace(0,1,20); fluted(a,np.c_[np.full(20,x),yb-h+h*u],h*.12+h*.34*u**1.6,130+i,sp=6,cap=None,halo=5,shade_=(.2,.95))
    # water rings at the feet
    for x,yb,w in((165,1086,170),(1130,1126,210)): 
        for k in range(3): a.add(lines([np.c_[x+np.linspace(-1,1,40)*(w+26*k),yb+k*9+ (14+5*k)*np.sqrt(1-np.linspace(-1,1,40)**2)]],2))
    # hanging moss from boughs at the top edge
    topfade(a,.06,.34,14,2,50,120)
    M=[]
    topfade(a,.06,.40,18,2.2,60,130)
    return a
@park('crater-lake')
def _():
    a=Art(); v=view(42.939,-122.146,300,3900,190,fov=44,top=.27,bot=.95,near=1100,vmax=3.2,tx=.56)
    lv=float(np.median(v.Z[int(.85*H)])); far=v.D>5200
    land(a,v,16,'rock',water=lv,wt=.24,bias=-.06,mist=36,tl=2040,tlw=70,ftone=.34,fk=.6,fsx=1.3,fsy=6)
    # deep water: darker away from the island
    big_conifer(a,95,.36*H,H+20,250,3); big_conifer(a,250,.62*H,H+20,130,4); big_conifer(a,1255,.62*H,H+20,170,5)
    grass(a,0,W,H,40,6,420); return finish(a,32,cloud=.5)
@park('cuyahoga-valley')
def _():
    a=Art(); r=rng(5)
    v=view(41.265,-81.56,0,4200,30,fov=46,top=.40,bot=.60,near=1500,vmax=9)
    land(a,v,17,'hill',ftone=.30,fk=.5,fsx=2.4,fsy=4,mist=50)
    # sandstone ledge with a broad veil of water
    fac=poly(np.array([(-5,560),(300,575),(430,590),(900,590),(1020,570),(W+5,550),(W+5,990),(-5,990)])); solid(a,fac,900,18,'h',bump=10,bs=26,extra=strata_noise(YY+(noise(3,90,30)-.5)*18,15,3)*.34,tone=.12,sx=1.6,sy=14,outline=0)
    fall_=np.array([(438,588),(470,580),(640,576),(860,580),(896,590),(930,720),(955,860),(985,1000),(350,1000),(385,860),(412,720)],float); m=poly(fall_); a.erase(blur(dil(m,6),1)); 
    vv=uni(noise(19,2.0,46)*.7+noise(20,5,70)*.3); e=np.abs(XX-668)/300; a.ink=np.maximum(a.ink,cut(vv,cl(.10+.24*e+.20*ss(850,620,YY)*0+.16*(np.sin((YY-590)/47)>.93)))*m); 
    for k,(yy,x0,x1) in enumerate([(662,432,640),(690,700,905),(765,410,600),(800,560,935),(890,395,720)]):
        x=np.linspace(x0,x1,50); e=6*np.sin(x/21+k)+4*np.sin(x/9); w=np.sin(np.linspace(0,np.pi,50))**.5; a.erase(poly(np.r_[np.c_[x,yy+e-9*w],np.c_[x,yy+e+5*w][::-1]])); a.add(poly(np.r_[np.c_[x,yy+e+5*w],np.c_[x,yy+e+5*w+5*w*(noise(40+k,3,3)[5,:50])][::-1]]))
    y=985; lake(a,y,H,21,p=12,base=.28,refl=.6,shore=False); 
    mst=canopy_shape(668,985,640,60,9,60); a.erase(mst); a.add(cl(blur((cv2.Canny((mst>.5).astype(np.uint8)*255,50,150)/255.).astype(np.float32),.7)*1.1)*(noise(3,9,9)>.45))
    boulders(a,[(210,1010,300,130),(90,1090,280,150),(1110,1010,320,140),(1250,1090,280,170),(420,1060,150,60),(930,1066,170,66),(700,1110,130,44)],81,'h',R=34,sy=7)
    treeline(a,lambda x:575,50,110,8,x0=-10,x1=430,ratio=.5); treeline(a,lambda x:570,50,120,9,x0=905,x1=W+10,ratio=.5)
    for i,(x,yb,h) in enumerate([(70,1010,640),(1262,1000,700),(190,940,420),(1150,930,430)]): broad(a,x,yb,h,90+i,w=h*.62,tone=.10,trunk=.055)
    grass(a,0,380,H,60,5,240); grass(a,960,W,H,60,6,240); return finish(a,33,cloud=.5)
@park('death-valley')
def _():
    a=Art(); v=view(36.17,-117.09,270,19000,40,fov=46,top=.27,bot=.60,near=9000,vmax=4)
    land(a,v,18,'rock',mist=60,bias=-.04); a.ink*=1-.0; q=ss(.60*H,.52*H,YY+30*(noise(3,60,20)-.5)); a.ink*=cl((q*1.1-noise(4,2,9))/.12+.6)
    y=int(.60*H); m=(YY>=y).astype(np.float32); a.put(m,np.zeros((H,W),np.float32))
    # cracked salt: polygons seen in perspective
    from scipy.spatial import Voronoi
    r=rng(9); P0=np.c_[r.uniform(-14,14,1500),r.uniform(1,16,1500)]
    for _ in range(3):
        V=Voronoi(P0); P0=np.array([V.vertices[V.regions[q]].mean(0) if -1 not in V.regions[q] and len(V.regions[q]) else p for p,q in zip(P0,V.point_region)]).clip([-16,.8],[16,18])
    V=Voronoi(P0); f=(H-y)*1.12
    def pj(p,h=0): z=p[1]; return (W/2+p[0]/z*760,y+(1-h)*f/z*1.0)
    for i,j in V.ridge_vertices:
        if i<0 or j<0: continue
        p,q=V.vertices[i],V.vertices[j]
        if min(p[1],q[1])<.9 or max(p[1],q[1])>17: continue
        n=9; u=np.linspace(0,1,n); c=p+(q-p)*u[:,None]+np.c_[r.normal(0,.010,n),r.normal(0,.010,n)]; z=c[:,1].mean(); S_=np.array([pj(k) for k in c]); w=min(15,19/z)
        a.erase(poly(taper(S_-[0,w*.55],w*1.5,w*1.5))); a.add(poly(taper(S_+[w*.1,w*.35],max(1.2,w*.55),max(1.2,w*.4)))); 
        if z<6: a.add(lines([S_-[0,w*.9]],1))
    st=hlines((.16*(noise(12,40,6)>.55)*ss(y,y+60,YY)).astype(np.float32),12,3,3)*m; a.add(st*(1-dil(a.ink*m,3)))
    a.ink[y-2:y+2]=1
    return finish(a,34,cloud=.55,sun=None)

@park('denali')
def _():
    a=Art(); v=view(63.069,-151.007,180,36000,250,fov=38,top=.22,bot=.73,near=14000,vmax=3.4)
    land(a,v,19,'rock',bias=-.10,contrast=1.35,mist=70,far=.0,len_=30,open_=.2)
    y=int(.735*H); g=lambda x:y+12*np.sin(x/210+2)
    treeline(a,g,24,70,6,ratio=.30,dens=.8); m=(YY>g(XX)).astype(np.float32); meadow(a,g,61,12,12,34,gapf=.3)
    t_=np.linspace(0,2*np.pi,90); pl=rough(np.c_[760+430*np.cos(t_)*(1+.12*np.sin(3*t_)),1070+70*np.sin(t_)*(1+.2*np.cos(2*t_+1))],6,3,closed=True); k=poly(pl); lake(a,998,1142,9,p=11,base=.25,refl=.75,mask=blur(k,.8),shore=False,comp=1.6); a.add(lines([pl],3))
    big_conifer(a,130,.50*H,H+10,130,4); big_conifer(a,235,.64*H,H+10,96,5); big_conifer(a,48,.62*H,H+10,100,6)
    grass(a,0,W,H,50,7,560); return finish(a,35,cloud=.52)
@park('dry-tortugas')
def _():
    a=Art(); y=int(.66*H); sea(a,y,H,14,base=.30,refl=.7)
    # low brick fort: two tiers of openings, receding side walls
    def wall(x0,x1,t0,t1,b0,b1,n,dark,s):
        m=poly([(x0,t0),(x1,t1),(x1,b1),(x0,b0)]); u=(XX-x0)/(x1-x0); tp=t0+(t1-t0)*u; bt=b0+(b1-b0)*u; q=(YY-tp)/(bt-tp); a.erase(dil(m,5)); a.put(m,hatch((q*17).astype(np.float32),cl(dark+.18*(noise(s,30,4)-.5)))*m)
        for r0,r1 in((.20,.44),(.58,.90)):
            for i in range(n):
                c=(i+.5)/n; w=.27/n; h_=r1-r0; arch=((np.abs(u-c)<w)&(q<r1)&(q>r0+h_*.38*(1-np.sqrt(np.clip(1-((u-c)/w)**2,0,1))))).astype(np.float32); ed=((np.abs(u-c)<w*1.45)&(q<r1)&(q>r0-h_*.12+h_*.38*(1-np.sqrt(np.clip(1-((u-c)/(w*1.45))**2,0,1))))).astype(np.float32); a.erase(blur(ed,.7)*m); a.ink=np.maximum(a.ink,blur(arch*(1-.0),.7)*m)
        a.add(lines([[(x0,t0),(x1,t1)],[(x0,b0),(x1,b1)]],4)); a.add(lines([[(x0,t0+ (b0-t0)*.10),(x1,t1+(b1-t1)*.10)]],2)); a.add(lines([[(x0,t0),(x0,b0)],[(x1,t1),(x1,b1)]],3)); a.occ=np.maximum(a.occ,dil(m,2))
    wall(150,420,600,574,y+2,y+8,6,.52,1); wall(420,960,574,574,y+8,y+8,9,.16,2); wall(960,1200,574,604,y+8,y+2,6,.60,3)
    # lighthouse on the corner
    fluted(a,np.array([(420,470+i*5) for i in range(22)],float),np.linspace(38,54,22),5,sp=7,halo=6); a.put(poly([(396,470),(444,470),(444,462),(396,462)]),np.ones((H,W),np.float32)); a.put(poly([(404,462),(436,462),(436,428),(404,428)]),hatch((XX/9).astype(np.float32),np.full((H,W),.3,np.float32))); a.add(lines([[(404,462),(404,428),(436,428),(436,462)]],3)); a.put(poly([(398,430),(442,430),(420,402)]),np.ones((H,W),np.float32))
    for x,yb,h,s,l in((700,574,150,5,.1),(770,574,110,6,-.12),(600,574,96,8,.12)): palm(a,x,yb,h,s,lean=l,fr=.46,w=8,n=9)
    # moat wall and beach
    b=rough(np.array([(60,y+34),(200,y+24),(480,y+30),(900,y+30),(1160,y+22),(1290,y+36),(1290,y+44),(900,y+50),(400,y+52),(60,y+44)]),2,4,closed=True); m=poly(b); a.erase(dil(m,4)); a.put(m,hlines(np.full((H,W),.2,np.float32),8,3)*m); a.add(lines([np.r_[b,b[:1]]],2))
    birds(a,[(960,350,40),(1050,410,28),(880,430,22),(250,370,26)],3); return finish(a,36,cloud=.42,sun=None)
@park('everglades')
def _():
    a=Art(); y=int(.60*H); r=rng(3); sx,sy=.62,.47
    lake(a,y,H,15,p=12.5,base=.36,refl=.7,spark=.5); 
    # sun track
    t=np.exp(-((XX-sx*W)/(40+.42*(YY-y).clip(0)))**2)*(YY>y); a.ink*=1-cl(t*1.5*(noise(4,16,3)>.30))
    for x0,x1,h0,h1,s in((-10,520,40,130,4),(900,W+10,30,110,5),(380,960,10,34,6)):
        for x in np.arange(x0,x1,34): 
            u=(x-x0)/(x1-x0); e=(1-u if s==4 else u if s==5 else .6)**.8; h=(h0+(h1-h0)*e)*r.uniform(.75,1.2); m=canopy_shape(x,y-h*.5,h*1.15+30,h*.95,int(s*1000+x),20)*(YY<y+2); solid(a,m,34,int(x)+50,'dot',tone=.26,bump=12,bs=12,halo=2,outline=2)
    for x,h,s,l in((150,330,5,.10),(265,250,6,-.10),(1190,290,7,-.12),(60,230,8,.08)): palm(a,x,y-30,h,s,lean=l,fr=.40,w=13,n=11)
    sky(a,37,None,cloud=.38,sun=(sx,sy,.085),dens=.27)
    m=(YY>=y).astype(np.float32); a.ink[y-1:y+2]=1
    # sawgrass and a wading heron
    def heron(x,yb,k):
        S=lambda p:[(x+q[0]*k,yb+q[1]*k) for q in p]
        nk=curve(S([(6,-150),(-10,-190),(12,-222),(-2,-256),(-20,-262)]),30); bd=poly(curve(S([(0,-158),(30,-150),(74,-108),(96,-78),(60,-88),(20,-100),(-6,-130),(0,-158)]),40)); 
        hd=np.array(S([(-8,-268),(-26,-270),(-78,-254),(-26,-256),(-8,-254)])); m_=np.maximum.reduce([poly(taper(nk,15*k,9*k)),bd,poly(hd),lines([S([(26,-100),(20,-52),(26,0)]),S([(44,-96),(52,-50),(44,0)])],max(2,int(4*k)))]); a.erase(blur(dil(m_,5),1)); a.add(m_); a.add(poly(np.array(S([(-10,-268),(26,-262),(-6,-260)])))); a.occ=np.maximum(a.occ,m_)
    heron(930,1105,1.15); 
    for k in range(3): u=np.linspace(-1,1,40); a.add(lines([np.c_[970+u*(70+34*k),1104+6*k+(9+4*k)*np.sqrt(1-u*u)]],2))
    e=lambda x:1.15-1.0*ss(0,520,x)+.95*ss(1010,1330,x)
    for k in range(4): grass(a,-10,W+10,H-6-k*2,[190,170,130,90][k],70+k,[190,220,260,300][k],env=lambda x:max(.12,e(x)),curl=.16,w=3)
    return a
@park('gates-of-the-arctic')
def _():
    a=Art(); v=view(67.905,-150.62,135,9500,90,fov=42,top=.22,bot=.79,near=3600,vmax=3.2)
    land(a,v,20,'rock',bias=-.03,contrast=1.35,mist=60)
    y=int(.785*H); g=lambda x:y+10*np.sin(x/180); treeline(a,g,30,84,8,ratio=.26,dens=.8); meadow(a,g,62,14,14,46,gapf=.25)
    big_conifer(a,1235,.56*H,H+10,120,5); big_conifer(a,1130,.68*H,H+10,84,6)
    return finish(a,38,cloud=.5)
@park('gateway-arch')
def _():
    a=Art(); y=int(.80*H)
    # river bank, trees and a plain skyline
    r=rng(6); x=-10
    while x<W: 
        w=r.uniform(38,96); h=r.uniform(50,190)*(1-.72*np.exp(-((x-660)/230)**2)); b=poly([(x,y),(x,y-60-h),(x+w,y-60-h),(x+w,y)]); d=x>660 and .42 or .30
        a.erase(b); wn=((((XX-x)%14)<6)&(((YY-(y-60-h))%17)<9)&(XX>x+6)&(XX<x+w-6)&(YY>y-52-h)).astype(np.float32); a.put(b,np.maximum(wn*.95*(noise(int(x)+20,5,5)>.35),hatch((YY/9).astype(np.float32),np.full((H,W),.10,np.float32))*0)*b); s_=poly([(x+w*.74,y),(x+w*.74,y-60-h),(x+w,y-60-h),(x+w,y)]); a.add(s_*hatch(((XX+YY)/7).astype(np.float32),np.full((H,W),.5,np.float32))); a.add(lines([[(x,y),(x,y-60-h),(x+w,y-60-h),(x+w,y)]],2)); x+=w+r.uniform(-4,10)
    # courthouse-like dome under the arch
    c=660; B=y-40; a.erase(poly([(c-120,B),(c-120,B-74),(c+120,B-74),(c+120,B)])); a.add(lines([[(c-120,B),(c-120,B-74),(c+120,B-74),(c+120,B)]],3)); a.add(hatch(((XX-c)/15).astype(np.float32),np.full((H,W),.40,np.float32))*poly([(c-112,B),(c-112,B-60),(c+112,B-60),(c+112,B)]))
    a.put(poly([(c-34,B-74),(c-34,B-116),(c+34,B-116),(c+34,B-74)]),hatch(((XX-c)/9).astype(np.float32),np.full((H,W),.4,np.float32))); a.add(lines([[(c-34,B-74),(c-34,B-116),(c+34,B-116),(c+34,B-74)]],3)); u=np.linspace(0,np.pi,30); dm=np.c_[c-38*np.cos(u),B-116-46*np.sin(u)]; solid(a,poly(dm),30,3,'v',halo=3,sy=6); a.add(lines([[(c,B-160),(c,B-196)]],4)); a.occ=np.maximum(a.occ,poly([(c-120,B),(c-120,B-74),(c-40,B-80),(c,B-196),(c+40,B-80),(c+120,B-74),(c+120,B)]))
    treeline(a,y,34,76,9,ratio=.8,shapes=lambda x,yb,h,w,r:np.c_[x+w*.55*np.cos(np.linspace(0,6.28,18))*(1+.12*r.standard_normal(18)),yb-h*.5+h*.5*np.sin(np.linspace(0,6.28,18))*(1+.1*r.standard_normal(18))])
    # the arch: weighted catenary, three-sided section, two faces
    u=np.linspace(-1,1,240); C=2.9; top=165; hw=430; hy=y+8-top; Y=top+hy*(np.cosh(C*u)-1)/(np.cosh(C)-1); X=c+hw*u; p=np.c_[X,Y]; d=np.gradient(p,axis=0); d/=np.hypot(*d.T)[:,None]; N=np.c_[-d[:,1],d[:,0]]
    w=24+50*(np.abs(u))**1.3*1.0; w=26+44*((Y-top)/hy); out=p-N*w[:,None]*.5; inn=p+N*w[:,None]*.5; mid=p-N*w[:,None]*(.5-np.where(u<0,.62,.38))[:,None]
    m=poly(np.r_[out,inn[::-1]]); a.erase(dil(m,8)); left=poly(np.r_[out,mid[::-1]]); right=poly(np.r_[mid,inn[::-1]])
    # panels: short bands across the steel
    s_=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))]; bands=[ [out[i],inn[i]] for i in range(0,240,3)]
    sh=np.zeros((H,W),np.float32)
    dk=poly(np.r_[mid[u>=0],inn[u>=0][::-1]]); dl=poly(np.r_[out[u<0],mid[u<0][::-1]])
    n=uni(noise(7,1.6,26)); a.add(cl(np.maximum(dil(dk,0)*cut(n,np.full((H,W),.86,np.float32)),poly(np.r_[mid[u<0],inn[u<0][::-1]])*cut(n,np.full((H,W),.62,np.float32))))); a.add(lines(bands,1)*m*(1-dk)*.8); a.add(poly(np.r_[out[u>=0],mid[u>=0][::-1]])*cut(n,np.full((H,W),.16,np.float32)))
    a.add(lines([out,inn],4)); a.add(lines([mid],2)); a.occ=np.maximum(a.occ,m)
    lake(a,y+10,H,16,p=12,base=.34,refl=.85,spark=.45); a.put(((YY>=y-2)&(YY<y+12)).astype(np.float32),np.ones((H,W),np.float32))
    # a small paddle steamer shape kept plain
    return finish(a,39,cloud=.5,top=(.0,.13))
@park('glacier')
def _():
    a=Art(); v=view(48.775,-113.70,225,5600,40,fov=46,top=.21,bot=.77,near=2100,vmax=2)
    land(a,v,21,'rock',tl=1690,tlw=130,ftone=.30,fk=.45,mist=60,bias=-.05,contrast=1.35,big=10)
    y=int(.775*H); treeline(a,y,40,100,8); lake(a,y,H,17,comp=1.1,base=.28,refl=.6,spark=.45)
    big_conifer(a,1250,.40*H,H+20,240,5); big_conifer(a,1110,.62*H,H+20,130,6); boulders(a,[(120,1160,220,90),(300,1190,160,60),(30,1120,150,80)],71,'v',R=30,sy=6)
    grass(a,760,W,H,46,6,420); return finish(a,40,cloud=.5)
@park('glacier-bay')
def _():
    a=Art(); v=view(58.906,-137.526,48,25000,60,fov=42,top=.21,bot=.66,near=11000,vmax=4)
    land(a,v,22,'rock',bias=-.12,contrast=1.3,mist=70,open_=.22,tl=420,tlw=200,ftone=.45)
    y=int(.655*H); 
    # tidewater glacier front
    f=np.array([(330,y+4),(338,y-72),(420,y-84),(540,y-70),(660,y-88),(800,y-76),(905,y-84),(940,y-60),(952,y+4)],float); f[1:-1]=f[1:-1]; f=rough(f,6,4); m=poly(f); a.erase(dil(m,6)); n=uni(noise(23,2.2,26)*.7+noise(24,6,30)*.3); a.ink=np.maximum(a.ink,cut(n,.34+.25*ss(y-60,y,YY))*m); a.add(lines([f],3)); a.occ=np.maximum(a.occ,m)
    u=poly(np.array([(430,y-84),(560,y-72),(700,y-88),(820,y-78),(760,y-150),(700,y-210),(640,y-250),(600,y-210),(540,y-150)])); a.erase(blur(u,3)*.9); L=[curve([(470+i*52,y-86),(560+i*28,y-150),(612+i*10,y-240)],20) for i in range(7)]; a.add(lines(L,2)*(noise(5,8,8)>.35)*u)
    sea(a,y,H,18,base=.32,refl=.7)
    for i,(x,yb,w,h) in enumerate([(240,1000,150,80),(1010,960,190,96),(620,1120,250,104),(1180,1130,170,74),(420,930,80,34),(840,900,70,28),(90,1150,130,54),(760,985,60,26)]):
        r=rng(90+i); t=np.linspace(0,1,9); p=np.c_[x-w/2+w*t,yb-h*np.interp(t,[0,.12,.35,.55,.75,.92,1],[0,.45,1,.62,.85,.35,0])*r.uniform(.75,1.15,9)]; p=np.r_[p,[(x+w*.42,yb+h*.10),(x-w*.40,yb+h*.12)]]; solid(a,poly(p),h*.6,90+i,'v',tone=-.16,bump=8,bs=10,halo=5,sy=8); a.add(hlines(np.full((H,W),.42,np.float32),9,4)*poly(np.array([(x-w*.45,yb+h*.14),(x+w*.45,yb+h*.12),(x+w*.3,yb+h*.38),(x-w*.32,yb+h*.38)])))
    return finish(a,41,cloud=.5)
@park('grand-canyon')
def _():
    a=Art(); v=view(36.135,-112.10,88,9000,130,fov=44,top=.22,bot=.90,near=3000,vmax=2.7)
    land(a,v,23,'strata',band=48,bandamp=.45,bias=-.03,contrast=1.3,mist=60)
    m=poly(rough(np.array([(-5,1040),(120,1030),(240,1062),(330,1110),(470,1130),(560,1165),(760,1178),(900,1165),(1010,1125),(1130,1100),(1220,1050),(W+5,1030),(W+5,H+5),(-5,H+5)]),5,4)); solid(a,m,50,13,'v',bump=12,bs=20,extra=strata_noise(YY+(noise(3,90,30)-.5)*20,15,4)*.22,sx=1.5,sy=8)
    fluted(a,rough(curve([(1190,1060),(1170,960),(1215,880),(1190,800)],26),3,4),np.linspace(34,12,len(rough(curve([(1190,1060),(1170,960),(1215,880),(1190,800)],26),3,4))),4,sp=5,wob=.5); leafy(a,1195,770,190,130,6,.18,30); leafy(a,1105,850,120,80,7,.18,24); leafy(a,1270,850,100,80,8,.18,20)
    grass(a,0,W,H,36,9,260); return finish(a,42,cloud=.5)
@park('grand-teton')
def _():
    a=Art(); v=view(43.741,-110.802,270,14000,60,top=.215,bot=.77,near=6000)
    land(a,v,3,'rock',tl=2350,tlw=230,ftone=.40,fk=.35,bias=-.0,contrast=1.2)
    y=int(.775*H); treeline(a,y,45,110,4); lake(a,y,H,8,comp=1.1)
    big_conifer(a,60,.37*H,H+20,240,3); big_conifer(a,205,.6*H,H+20,130,5); grass(a,150,W*.8,H,50,6,460,env=lambda x:1.1-.7*(x/W)); return finish(a,11,cloud=.47)
@park('great-basin')
def _():
    a=Art(); v=view(38.986,-114.314,225,8200,150,fov=42,top=.23,bot=.86,near=3000,vmax=3.2)
    land(a,v,24,'rock',tl=2900,tlw=130,ftone=.24,fk=.45,mist=80,bias=-.14,contrast=1.3,big=16)
    m=poly(rough(np.array([(-5,1080),(200,1050),(430,1090),(700,1130),(950,1100),(1150,1040),(W+5,1010),(W+5,H+5),(-5,H+5)]),5,4)); solid(a,m,60,13,'v',bump=11,bs=18,sx=1.5,sy=6,tone=-.08)
    # bristlecone pine: twisted bare trunk, a few living boughs
    tr=curve([(1120,1130),(1075,1010),(1130,900),(1090,770),(1140,650),(1120,560)],80); fluted(a,rough(tr,3,3),np.linspace(150,16,len(rough(tr,3,3)))*1.0,5,sp=8,wob=.8,brk=.35,halo=7,shade_=(.15,.95))
    for i,(pts,w0) in enumerate([([(1100,930),(1010,860),(960,770),(900,730)],50),([(1115,800),(1200,740),(1230,650),(1290,610)],44),([(1105,760),(1030,690),(1020,610),(975,560)],32),([(1130,660),(1180,590),(1175,520)],20),([(975,790),(960,700),(925,660)],20),([(1225,690),(1290,700),(1330,680)],18)]): 
        c=rough(curve(pts,40),3,i); fluted(a,c,np.linspace(w0,5,len(c)),20+i,sp=6,wob=.7,brk=.3,halo=5,shade_=(.2,.95))
    for i,(x,y,w,h) in enumerate([(880,705,150,80),(1290,585,130,84),(930,640,110,64),(1175,500,120,70)]): leafy(a,x,y,w,h,40+i,.22,24)
    boulders(a,[(180,1140,230,110),(330,1180,170,70),(840,1170,180,80)],71,'v',R=30,sy=6); grass(a,0,W,H,34,9,240); return finish(a,43,cloud=.52)
@park('great-sand-dunes')
def _():
    a=Art(); v=view(37.80,-105.50,38,16000,60,fov=44,top=.22,bot=.56,near=7000,vmax=4.5)
    land(a,v,25,'rock',mist=60,bias=-.02,contrast=1.25)
    treeline(a,int(.555*H),14,34,5,ratio=.5)
    dune2d(a,[(1130,560),(980,610),(820,680),(640,730)],[(1130,560),(1150,640),(1100,730),(1140,820)],[(1130,560),(1230,600),(1340,640)],11,860)
    dune2d(a,[(300,585),(180,625),(60,680),(-30,700)],[(300,585),(330,680),(270,770),(300,860)],[(300,585),(430,650),(600,720),(760,770)],12,900)
    dune2d(a,[(760,600),(620,690),(430,800),(200,900),(-30,960)],[(760,600),(800,720),(720,850),(800,980),(700,1110),(740,H+10)],[(760,600),(880,690),(1040,790),(1200,860),(1350,890)],13)
    dune2d(a,[(1190,930),(1040,990),(860,1070),(600,1150),(330,H+10)],[(1190,930),(1210,1010),(1130,1090),(1160,H+10)],[(1190,930),(1270,960),(1350,1000)],14)
    grass(a,30,230,H,90,5,90,curl=.3,lean=.15); grass(a,250,340,H,54,7,40,curl=.3,lean=.15); return finish(a,44,cloud=.5)
@park('great-smoky-mountains')
def _():
    a=Art(); v=view(35.654,-83.437,180,15000,350,fov=42,top=.26,bot=.93,near=4500,vmax=4.5,smooth=5)
    land(a,v,26,'hill',ftone=.74,fk=.40,fsx=1.5,fsy=6,mist=130,out=.03,mfloor=.05)
    r=rng(3); b=lambda x:H+10
    for i,(x,yb,h) in enumerate([(70,H+30,420),(1255,H+30,470)]): broad(a,x,yb,h,90+i,w=h*.70,tone=.10,trunk=.06)
    for i in range(12): x=190+i*85+r.normal(0,14); h=r.uniform(90,170)*(1-.35*math.sin((x-150)/1050*3.14)); leafy(a,x,H-h*.42,h*1.2,h,120+i,.14,22,halo=5)
    return finish(a,45,cloud=.5)
@park('guadalupe-mountains')
def _():
    a=Art(); v=view(31.88,-104.857,45,5200,50,fov=46,top=.23,bot=.80,near=2100,vmax=3)
    land(a,v,27,'rock',bias=0,contrast=1.25,mist=50,big=8)
    y=int(.795*H); g=lambda x:y+10*np.sin(x/200+1); m=(YY>g(XX)).astype(np.float32); a.put(m,hlines(cl(.13+.3*(noise(7,60,8)-.5)),13,8,5)*m)
    for i,(x,yy,r_) in enumerate([(170,1100,110),(330,1150,72),(1160,1130,120),(980,1170,66),(560,1050,34),(720,1080,40),(860,1040,30),(440,1030,26)]):
        if r_>60: 
            s=curve([(x,yy),(x+8,yy-r_*1.5),(x+4,yy-r_*2.9)],12); a.erase(dil(lines([s],5),3)); a.add(lines([s],5)); [solid(a,poly(np.c_[x+5+dx+13*np.cos(np.linspace(0,6.2,12)),yy-r_*q+10*np.sin(np.linspace(0,6.2,12))]),8,3,'v',halo=2,outline=2) for q in np.linspace(1.9,3.0,8) for dx in(-13,11)]
        tuft(a,x,yy,r_,200+i,70,6 if r_>60 else 4,-8,188,1,4,.25)
    grass(a,0,W,H,34,9,360); return finish(a,46,cloud=.5)
@park('haleakala')
def _():
    a=Art(); v=view(20.715,-156.205,88,5200,130,fov=44,top=.25,bot=.90,near=2500,vmax=3.2)
    land(a,v,28,'rock',bias=-.06,contrast=1.3,mist=60)
    m=poly(rough(np.array([(-5,1090),(180,1060),(380,1110),(620,1150),(860,1140),(1100,1070),(W+5,1030),(W+5,H+5),(-5,H+5)]),5,4)); a.put(m,cut(noise(5,3,2),cl(.22+.5*(noise(6,40,14)-.5)))*m); a.add(lines([rough(np.array([(-5,1090),(180,1060),(380,1110),(620,1150),(860,1140),(1100,1070),(W+5,1030)]),5,4)],3)); a.occ=np.maximum(a.occ,m)
    # silverswords, one in flower
    s=np.array([(1130,1080-i*13) for i in range(27)],float); q=np.linspace(0,1,27); st=poly(taper(s,0,62*np.sin(np.clip(q*1.05+.12,0,1)*np.pi)**.6+4)); solid(a,st,26,7,'dot',tone=.12,bump=9,bs=8,halo=6)
    for i,(x,y,r_) in enumerate([(1130,1095,120),(960,1150,74),(1270,1160,80),(210,1130,96),(90,1170,62),(370,1175,50)]): tuft(a,x,y,r_,300+i,110,5,-12,192,.8,4,.2)
    return finish(a,47,cloud=.44)

@park('hawaii-volcanoes')
def _():
    a=Art(); r=rng(5)
    # long shield of Mauna Loa behind
    v=view(19.42,-155.29,300,9000,60,fov=60,top=.40,bot=.62,near=3500,vmax=6); land(a,v,29,'rock',bias=-.16,big=10)
    # spatter cone, rendered as terrain
    side=1100; half=500.; c=2*half/side; y,x=np.mgrid[0:side,0:side].astype(np.float32)*c-500
    def nz(s,k): n=blur(rng(s).standard_normal((side,side)),k/c); return n/n.std()
    d=np.hypot(x+3*nz(3,20),y+3*nz(4,20)); G=np.where(d<34,70-22*(1-(d/34)**2),(70-(d-34)*.62).clip(0)*(1+.10*nz(5,9)))+3*nz(6,40)+1.5*nz(7,8); G=G-ss(60,-10,np.hypot(x-14,y-52))*16*ss(0,30,y)
    b=Art(); vv=view(0,0,0,420,26,fov=44,top=.36,bot=1.0,near=130,far=620,vmax=2.6,half=half,Gin=G.astype(np.float32),tx=.52); land(b,vv,30,'rock',bias=.06,contrast=1.2,len_=26); m=lm(vv); a.erase(dil(m,6)); a.put(m,b.ink)
    # fountain and plume
    top=np.where(vv.land.any(0),vv.land.argmax(0),H); cx=int(.52*W); yb=int(top[cx-60:cx+60].max())+6
    steam(a,cx+6,yb-90,.13*H,90,330,6,drift=.34,jet=False)
    J=[]
    for i in range(150):
        an=r.normal(0,.30); l=r.uniform(90,300); u=np.linspace(0,1,14); J.append(np.c_[cx+math.sin(an)*l*u*1.0,yb-math.cos(an)*l*1.35*u+l*.62*u*u])
    f=lines(J,2); a.erase(blur(dil(f,3),1)*.8); a.add(f); a.occ=np.maximum(a.occ,dil(f,4)); a.add(sum((lines([[(q[-1][0],q[-1][1]),(q[-1][0]+1,q[-1][1]+1)]],5) for q in J[::4]),np.zeros((H,W),np.float32)))
    # lava stream, left open between dark banks
    st=rough(curve([(cx+18,yb+70),(cx+60,yb+190),(cx-10,yb+330),(cx+70,yb+470),(cx-60,H+10)],70),7,3); w=np.linspace(26,150,len(st)); q=poly(taper(st,0,w)); a.erase(blur(dil(q,3),.8)); a.add(lines([st+np.c_[w*k,0*w] for k in(-.5,.5)],4)); a.add(lines([rough(st+np.c_[w*k,0*w],3,i) for i,k in enumerate((-.3,-.1,.12,.32))],2)*(noise(4,9,14)>.4))
    # tree ferns
    for i,(x,yb_,h) in enumerate([(95,H-10,330),(235,H,210),(1235,H,300),(1110,H+5,190)]): palm(a,x,yb_,h,330+i,lean=.04*(-1)**i,fr=.52,w=22,n=13)
    grass(a,0,W,H,40,8,360); return finish(a,48,cloud=.42)
@park('hot-springs')
def _():
    a=Art(); v=view(34.515,-93.055,45,3600,60,fov=46,top=.26,bot=.62,near=1400,vmax=5.5)
    land(a,v,31,'hill',ftone=.50,fk=.55,fsx=2.0,fsy=5,mist=80,out=.03)
    y=int(.62*H); treeline(a,y+4,60,130,5,ratio=.8,dens=.9,shapes=lambda x,yb,h,w,r:np.c_[x+w*.55*np.cos(np.linspace(0,6.28,20))*(1+.12*r.standard_normal(20)),yb-h*.55+h*.5*np.sin(np.linspace(0,6.28,20))*(1+.1*r.standard_normal(20))])
    # tufa terraces with hot water running down
    r=rng(4); lv=[(y+10,330,1010),(y+80,270,1060),(y+160,200,1120),(y+250,120,1190),(y+350,40,1290)]
    m=(YY>y).astype(np.float32); a.put(m,forest(9,.55+.25*(noise(8,40,20)-.5),2.2,3)*m)
    for i in range(len(lv)-1,-1,-1): pass
    for i,(yy,x0,x1) in enumerate(lv):
        h=[84,96,104,116,90][i]; x=np.linspace(x0,x1,70); s=np.sin(np.linspace(0,np.pi,70)); lip=yy+26*s+6*np.sin(x/33+i); f=np.r_[np.c_[x,lip],np.c_[x,lip+h*(.55+.45*s)][::-1]]; mm=poly(f)
        solid(a,mm,40,200+i,'v',bump=10,bs=14,halo=4,tone=-.02,sx=1.6,sy=16); p=poly(np.r_[np.c_[x,lip-20*s-2],np.c_[x,lip][::-1]]); a.put(p,hlines(np.full((H,W),.22,np.float32),7,3)*p); a.add(lines([np.c_[x,lip-20*s-2],np.c_[x,lip]],2))
        for k in range(int((x1-x0)/70)): 
            sx=r.uniform(x0+40,x1-40); w=r.uniform(10,30); q=poly(np.array([(sx-w*.4,yy+20),(sx+w*.4,yy+20),(sx+w*.6,yy+h+18),(sx-w*.6,yy+h+18)]))*mm; a.erase(blur(q,1)); a.add(lines([[(sx-w*.2,yy+26),(sx-w*.25,yy+h)],[(sx+w*.15,yy+30),(sx+w*.2,yy+h+4)]],1)*mm)
    for i,(x,yb,yt,w) in enumerate([(560,y+30,.30*H,120),(830,y+110,.42*H,90),(330,y+190,.52*H,80)]): steam(a,x,yb,yt,w*.4,w*1.5,20+i,drift=.16,jet=False)
    for i,(x,yb,h) in enumerate([(55,H,560),(1275,H+10,640)]): broad(a,x,yb,h,350+i,w=h*.6,tone=.12,trunk=.06)
    grass(a,0,300,H,60,5,160); grass(a,1050,W,H,60,6,160); return finish(a,49,cloud=.5)
@park('indiana-dunes')
def _():
    a=Art(); y=int(.56*H); lake(a,y,H,18,p=12.5,base=.30,refl=.2,spark=.5); sea(a,y,int(.86*H),18,base=.26,wave=.7)
    # far shore haze and gulls
    birds(a,[(420,300,36),(520,350,26),(330,370,22),(650,310,18)],3)
    b=Art(); v=dunes(b,17,.29,1.02,dist=330,camh=24,az=62,near=70,far=620,tone=-.14,sun=(-.6,-.5,.5),grid=dict(wl=230,amp=26,warp=70,big=22),vmax=5)
    ed=curve([(200,H+20),(330,1080),(480,930),(640,800),(800,640),(980,470),(1130,400),(1240,372),(W+30,350)],120); m=poly(np.r_[ed,[(W+30,H+20)]]); 
    n=uni(noise(3,2,12)); t=tone_of(v)
    # one great dune drawn directly: windward ripples left, slip face right
    cr=curve([(1240,372),(1130,520),(1080,680),(1130,860),(1060,1010),(1100,H+20)],90); dk=poly(np.r_[cr,[(W+30,H+20),(W+30,350)]]); a.erase(dil(m,6)); a.occ=np.maximum(a.occ,m)
    d=(YY*1.0+XX*.42+(noise(5,90,50)-.5)*110+18*np.sin(XX/120))/13; rp=hatch(d.astype(np.float32),cl(.10+.24*noise(6,60,30)+.10*ss(W*.5,W*.85,XX))*(noise(7,40,6)>.30)); a.ink=np.maximum(a.ink,rp*m*(1-dk))
    d2=((XX*.55-YY*.9+(noise(8,60,60)-.5)*50)/10).astype(np.float32); a.ink=np.maximum(a.ink,cut(uni(noise(9,2.0,14)),cl(.52+.35*(noise(10,70,70)-.5)))*0+hatch(d2,cl(.50+.45*(noise(10,70,70)-.5)))*dk)
    a.add(lines([ed],3)); a.add(lines([cr],2))
    surf(a,0,470,935,4,8)
    # marram grass tufts and a cottonwood
    r=rng(9)
    for i,(x,yb,s) in enumerate([(700,1000,1),(860,1100,1.3),(560,1130,1.3),(960,820,.7),(780,860,.7),(1000,640,.5),(420,1190,1.4),(1230,1150,1.3),(1180,900,.8),(1190,620,.5),(660,1190,1.5),(1080,1190,1.4)]): grass(a,x-46*s,x+46*s,yb,100*s,400+i,int(46*s+12),curl=.42,lean=.28,w=2)
    broad(a,1190,420,190,5,w=170,tone=.12,trunk=.06); broad(a,1285,390,150,6,w=140,tone=.12,trunk=.06); broad(a,1075,460,100,7,w=100,tone=.12)
    grass(a,250,W,H,64,8,240,curl=.4,lean=.25); return finish(a,50,cloud=.46,sun=(.27,.33,.06))
@park('isle-royale')
def _():
    a=Art(); v=view(47.995,-88.90,45,16000,30,fov=44,top=.40,bot=.60,near=7000,vmax=9,flat0=183)
    land(a,v,32,'hill',ftone=.50,fk=.5,fsx=1.6,fsy=6,mist=60); y=int(.60*H); treeline(a,y,18,44,5,ratio=.4)
    lake(a,y,H,19,p=12.5,base=.28,refl=.75,spark=.5)
    def islet(x0,x1,yb,h,tmin,tmax,s,n):
        x=np.linspace(x0,x1,40); s_=np.sin(np.linspace(0,np.pi,40))**.55; tp=np.c_[x,yb-h*s_]; tp=rough(tp,4,s); m=poly(np.r_[tp,[(x1,yb+3),(x0,yb+3)]]); r=rng(s)
        for i in range(n): u=(i+.5)/n; xx=x0+(x1-x0)*(.10+.80*u)+r.normal(0,8); hh=r.uniform(tmin,tmax)*(.55+.6*math.sin(math.pi*u)); big_conifer(a,xx,yb-h*.8-hh,yb-h*.35,hh*.40,s*10+i,halo=4)
        solid(a,m,h*.8,s,'h',bump=8,bs=14,halo=4,tone=.02,sx=1.4,sy=10); 
        rf=((YY>yb+3)&(YY<yb+3+(tmax+h)*.55)&(XX>x0+20)&(XX<x1-20)).astype(np.float32); u=(XX-x0)/(x1-x0); rf=rf*ss(0,.35,np.sin(np.pi*u.clip(0,1))-(YY-yb)/((tmax+h)*.75)); a.ink=np.maximum(a.ink,hlines(cl(.62+.5*(noise(s,7,4)-.5)),11.5,s,1.5)*rf); surf(a,x0-10,x1+10,yb+4,s,5)
    islet(640,1130,930,46,210,400,5,9); islet(120,420,840,28,90,190,6,7); islet(1110,1300,810,20,70,130,7,5)
    # loon
    lp=np.array([(300,1070),(330,1052),(400,1050),(440,1062),(452,1040),(446,1022),(462,1012),(480,1018),(506,1024),(480,1030),(474,1050),(470,1076),(420,1088),(340,1086)],float); m=poly(curve(lp,60)); a.erase(dil(m,5)); a.put(m,np.ones((H,W),np.float32)); a.ink*=1-poly([(350,1064),(430,1070),(430,1076),(350,1074)])*.9; a.ink*=1-(((XX*.5+YY)%9<3)*poly([(350,1052),(420,1054),(420,1062),(350,1062)])); a.erase(poly([(446,1046),(470,1048),(470,1056),(446,1054)])); a.add(lines([np.c_[np.linspace(270,520,40),1092+5*np.sin(np.linspace(0,9,40))],np.c_[np.linspace(230,580,40),1106+5*np.sin(np.linspace(1,9,40))]],2))
    boulders(a,[(70,1150,260,120),(230,1190,200,70)],71,'h',R=36,sy=8); grass(a,0,240,H,60,6,120); return finish(a,51,cloud=.46)
@park('joshua-tree')
def _():
    a=Art(); v=view(33.93,-116.05,315,6500,50,fov=44,top=.40,bot=.66,near=2300,vmax=4.5)
    land(a,v,33,'rock',bias=-.10,contrast=1.2,mist=50)
    y=int(.655*H); m=(YY>y+8*np.sin(XX/200)).astype(np.float32); a.put(m,hlines(cl(.12+.3*(noise(7,60,8)-.5)),13,8,5)*m)
    r=rng(6); R_=[]
    for i in range(34):   # a pile of rounded granite blocks
        t=i/33; w=r.uniform(90,190)*(1-.35*t); x=1000+r.normal(0,1)*150*(1-t*.72); yb=1010-330*t+r.normal(0,14); R_.append((x,yb,w,w*r.uniform(.6,.95)))
    R_.sort(key=lambda q:-(-q[1])*-1); boulders(a,R_,500,'v',bump=5,bs=16,sy=6,tone=-.06)
    joshua(a,330,1130,700,12); joshua(a,700,1010,260,5); joshua(a,120,1010,240,7); joshua(a,560,960,150,9)
    for i,(x,yy,r_) in enumerate([(620,1160,60),(860,1140,48),(1120,1170,64),(90,1180,54),(480,1060,28),(1270,1100,36)]): tuft(a,x,yy,r_,200+i,46,4,-5,185,1,4,.25)
    grass(a,0,W,H,32,9,240); return finish(a,52,cloud=.5)
@park('katmai')
def _():
    a=Art(); v=view(58.354,-155.09,0,15000,100,fov=42,top=.25,bot=.70,near=5000,vmax=3.4)
    land(a,v,34,'rock',bias=-.08,contrast=1.35,mist=60,open_=.18)
    tp=np.where(v.land.any(0),v.land.argmax(0),H); cx=int(np.argmin(tp[300:1000]))+300; steam(a,cx,int(tp[cx])+4,.11*H,26,170,7,drift=.42,jet=False)
    y=int(.695*H); treeline(a,y,24,60,5,ratio=.34); lake(a,y,int(.86*H),20,base=.32,refl=.7)
    # rapids over a low ledge, and a brown bear
    yy=int(.855*H); m=(YY>yy+5*np.sin(XX/60)).astype(np.float32); n=uni(noise(9,2.2,16)*.6+noise(10,7,24)*.4); a.put(m*(YY<yy+66),cut(n,.30+.12*np.sin(XX/70))*m); lake(a,yy+62,H,23,base=.30,refl=.2,shore=False); f=canopy_shape(660,yy+66,1500,26,5,120)*(YY>yy+40); a.erase(f*.95); a.add(cv2.Canny((f>.5).astype(np.uint8)*255,50,150)/255.*(noise(11,8,8)>.5)); a.add(lines([np.c_[np.arange(0,W,8),yy+5*np.sin(np.arange(0,W,8)/60)]],3))
    B=lambda P_:np.array([(300+q[0]*1.25,yy-2+q[1]*1.25) for q in P_],float)
    body=curve(B([(0,-70),(30,-98),(84,-104),(128,-116),(168,-104),(196,-100),(214,-118),(238,-112),(262,-90),(282,-78),(278,-66),(250,-60),(226,-52),(214,-34),(206,4),(182,6),(176,-28),(140,-34),(96,-32),(84,4),(58,6),(52,-26),(34,-22),(26,4),(4,4),(6,-34),(0,-70)]),160); m=poly(body); solid(a,m,40,5,'v',tone=.26,bump=5,bs=7,halo=7,sx=1.3,sy=7,contrast=.9); m2=np.zeros((H,W),np.uint8); q=B([(214,-120)])[0]; cv2.circle(m2,(int(q[0]),int(q[1])),10,255,-1,cv2.LINE_AA); a.add(m2/255.)
    boulders(a,[(1130,yy+30,220,110),(1270,yy+70,180,120),(80,yy+60,200,90)],71,'v',R=30,sy=6); grass(a,980,W,H,56,6,200); return finish(a,53,cloud=.46)
@park('kenai-fjords')
def _():
    a=Art(); v=view(59.87,-149.60,270,11500,40,fov=46,top=.25,bot=.60,near=4200,vmax=4,flat0=0,despike=150)
    land(a,v,35,'rock',bias=-.07,contrast=1.35,mist=60,open_=.18,tl=260,tlw=130,ftone=.40,water=0,wt=.3); y=int(.595*H); sea(a,y,H,24,base=.32,refl=.6)
    # sea stacks with spruces
    def stack(x,yb,w,h,s,trees):
        r=rng(s); k=9; t=np.linspace(0,1,k); L_=[(x-w*(.5-.16*u**1.4)*r.uniform(.92,1.08),yb-h*u) for u in t]; R_=[(x+w*(.5-.20*u**1.4)*r.uniform(.92,1.08),yb-h*u) for u in t]; p=rough(np.array(L_+R_[::-1]),5,s)
        for i in range(trees): u=(i+.5)/trees; big_conifer(a,x-w*.30+w*.58*u,yb-h-r.uniform(.28,.55)*w-10,yb-h+18,w*.17+12,s*20+i,halo=4)
        solid(a,poly(p),w*.42,s,'v',bump=10,bs=18,halo=7,contrast=1.3,sy=16); surf(a,x-w*.62,x+w*.62,yb,s,9)
    stack(1010,985,250,400,5,4); stack(1205,1040,190,250,6,3); stack(790,930,110,170,7,1); stack(150,900,150,130,8,3)
    # an orca's back and fin
    m=np.maximum(poly(curve([(310,1122),(360,1096),(430,1082),(520,1088),(600,1108),(640,1122),(310,1122)],70)),poly(np.r_[curve([(426,1090),(446,1040),(462,985)],20),curve([(462,985),(480,1030),(512,1092)],20)])); a.erase(dil(m,5)); a.put(m,np.ones((H,W),np.float32)); a.add(lines([np.c_[np.linspace(270,680,60),1126+4*np.sin(np.linspace(0,14,60))],np.c_[np.linspace(230,730,60),1144+4*np.sin(np.linspace(2,14,60))]],2)); a.ink*=1-poly(curve([(530,1100),(566,1098),(590,1108),(556,1110),(530,1100)],20))
    birds(a,[(640,400,26),(700,440,20),(560,450,18)],3); return finish(a,54,cloud=.5)
@park('kings-canyon')
def _():
    a=Art(); v=view(36.795,-118.405,180,4200,70,fov=46,top=.21,bot=.79,near=1500,vmax=3.2)
    land(a,v,36,'rock',bias=-.08,contrast=1.35,mist=70,tl=3230,tlw=60,ftone=.36,fk=.4)
    y=int(.785*H); treeline(a,y,40,105,7,ratio=.33); lake(a,y,H,25,comp=1.1,base=.32,refl=.75)
    boulders(a,[(1080,1120,250,120),(1230,1090,220,140),(1180,1185,260,90),(930,1170,150,70)],71,'v',R=34,sy=6,tone=-.08); big_conifer(a,1255,.42*H,1060,200,5); big_conifer(a,1120,.62*H,1080,120,6); grass(a,0,900,H,42,6,360,env=lambda x:1.1-.7*x/900); return finish(a,55,cloud=.48)
@park('kobuk-valley')
def _():
    a=Art(); v=view(67.32,-159.0,0,26000,60,fov=44,top=.34,bot=.52,near=10000,vmax=7)
    land(a,v,37,'rock',bias=-.10,contrast=1.25,mist=50); y=int(.52*H); treeline(a,y+4,16,44,5,ratio=.32)
    dune2d(a,[(1060,560),(900,620),(700,690),(560,720)],[(1060,560),(1090,660),(1030,760),(1080,880)],[(1060,560),(1200,610),(1350,650)],31,1080)
    dune2d(a,[(420,590),(300,660),(120,750),(-30,800)],[(420,590),(460,700),(390,820),(450,940),(420,1080)],[(420,590),(560,680),(760,780),(960,860),(1140,900),(1350,930)],32,1080)
    # the river in front, with willow and two caribou
    e=lambda x:.875*H+14*np.sin(x/140+1); m=(YY>e(XX)).astype(np.float32); t=np.full((H,W),0,np.float32); lake(a,int(.84*H),H,26,base=.30,refl=.5,mask=m,shore=False); a.add(lines([np.c_[np.arange(0,W+8,8),e(np.arange(0,W+8,8))]],4))
    def caribou(x,yb,k,s=1):
        S=lambda P_:np.array([(x+s*q[0]*k,yb+q[1]*k) for q in P_],float)
        body=poly(curve(S([(-2,-78),(6,-92),(30,-96),(66,-94),(92,-100),(112,-112),(126,-126),(138,-128),(150,-118),(164,-104),(160,-98),(144,-102),(134,-98),(124,-78),(112,-66),(76,-60),(30,-62),(8,-62),(-2,-78)]),110)); L_=[S(q) for q in([(8,-74),(10,-48),(2,-34),(6,0)],[(22,-68),(24,-46),(18,-32),(24,0)],[(92,-72),(92,-44),(90,-30),(96,0)],[(108,-74),(112,-46),(108,-30),(112,0)])]; L_=np.maximum.reduce([poly(taper(curve(q,16),13*k,4.5*k)) for q in L_]); A=lines([curve(S(q),20) for q in([(130,-126),(108,-146),(100,-176),(122,-204)],[(134,-126),(124,-154),(130,-184),(150,-200)],[(104,-158),(90,-166),(86,-180)],[(106,-186),(96,-198),(98,-210)],[(126,-168),(138,-176),(140,-188)],[(134,-124),(148,-136),(156,-150)])],max(2,int(3.4*k)))
        m=np.maximum.reduce([body,L_,A]).astype(np.float32); a.erase(blur(dil(m,4),1)); a.put(m,np.ones((H,W),np.float32)*(m>0)); a.ink*=1-poly(curve(S([(112,-104),(124,-116),(130,-100),(122,-84),(112,-88),(112,-104)]),20))*.9; a.occ=np.maximum(a.occ,m)
    caribou(820,1012,1.05); caribou(560,985,.78); caribou(1080,975,.66,-1)
    grass(a,0,330,H,90,6,170); grass(a,1010,W,H,80,7,150); return finish(a,56,cloud=.44)
@park('lake-clark')
def _():
    a=Art(); v=view(60.485,-152.742,318,18500,80,fov=42,top=.21,bot=.74,near=6500,vmax=3.4,despike=400)
    land(a,v,38,'rock',bias=-.08,contrast=1.35,mist=70,open_=.18); y=int(.735*H); treeline(a,y,40,110,6,ratio=.32); lake(a,y,H,27,comp=1.15,base=.30,refl=.8)
    big_conifer(a,90,.40*H,H+10,220,5); big_conifer(a,245,.60*H,H+10,130,6)
    grass(a,150,W,H,44,6,420,env=lambda x:1.1-.6*x/W); return finish(a,57,cloud=.48)
@park('lassen-volcanic')
def _():
    a=Art(); v=view(40.488,-121.505,135,7200,60,fov=42,top=.22,bot=.76,near=2700,vmax=3.2)
    land(a,v,39,'rock',tl=2330,tlw=150,ftone=.36,fk=.4,bias=-.05,contrast=1.3,mist=60,big=10); y=int(.755*H); treeline(a,y,50,120,6); lake(a,y,H,28,comp=1.1,base=.30,refl=.8)
    big_conifer(a,1235,.36*H,H+10,240,5); big_conifer(a,1085,.60*H,H+10,130,6); grass(a,520,W,H,48,6,420,env=lambda x:.4+.7*(x-520)/800); boulders(a,[(130,1160,240,100),(320,1190,170,60)],71,'v',R=30,sy=6); return finish(a,58,cloud=.5)

def leafrow(a,y,h0,h1,s,dens=.9,x0=0,x1=W,env=None):
    treeline(a,y,h0,h1,s,ratio=.8,dens=dens,x0=x0,x1=x1,env=env,dark=.9,shapes=lambda x,yb,h,w,r:np.c_[x+w*.58*np.cos(np.linspace(0,6.28,26))*(1+.10*r.standard_normal(26)),yb-h*.5+h*.52*np.sin(np.linspace(0,6.28,26))*(1+.08*r.standard_normal(26))])
def fern(a,x,yb,h,seed,n=9,sp=1.0):
    r=rng(seed); 
    for an in np.linspace(18,162,n)+r.normal(0,5,n):
        t=math.radians(an); l=h*r.uniform(.85,1.15); u=np.linspace(0,1,20); px=x+math.cos(t)*l*u*sp; py=yb-math.sin(t)*l*u+l*.42*u**2.4; rb=np.c_[px,py]; d=np.gradient(rb,axis=0); d/=np.hypot(*d.T)[:,None]; G=[]
        for k in range(2,20):
            q=l*.20*math.sin(min(1,k/19*.9+.12)*math.pi)**.7
            for s in(-1,1): dx=d[k][0]*.5+s*-d[k][1]; dy=d[k][1]*.5+s*d[k][0]; z=math.hypot(dx,dy); G.append(taper([(px[k],py[k]),(px[k]+dx/z*q,py[k]+dy/z*q)],4.5,1))
        m=np.zeros((H,W),np.uint8)
        for s in G: cv2.fillPoly(m,[_p(s)],255,cv2.LINE_AA,4)
        m=np.maximum(m/255.,lines([rb],2)).astype(np.float32); a.erase(blur(dil(m,3),.8)); a.add(m); a.occ=np.maximum(a.occ,m)
@park('mammoth-cave')
def _():
    a=Art(); r=rng(4)
    # wooded slope with a wide limestone mouth
    n=noise(5,3,8); sl=ss(.17*H,.26*H,YY+70*(noise(6,60,40)-.5)+70*np.cos((XX/W-.5)*3.1)-70); a.put(sl,forest(7,cl(.40+.45*(noise(8,50,30)-.5)+.10),2.2,6)*sl)
    for i in range(40): x=r.uniform(-20,W+20); y=r.uniform(.30,.47)*H; h=r.uniform(90,170); leafy(a,x,y,h*1.1,h,600+i,r.uniform(-.05,.18),16,halo=5)
    for i,(x,yb,w) in enumerate([(70,760,34),(200,700,26),(1130,700,28),(1255,770,36),(330,650,18),(1010,650,18)]): bigtrunk(a,x,.20*H,yb,w*.6,w,700+i,sp=6,halo=5)
    for i,(x,y,h) in enumerate([(60,300,230),(230,330,170),(1120,320,180),(1270,290,230)]): leafy(a,x,y,h*1.2,h,650+i,.10,22,halo=5)
    ro=rough(curve([(-30,760),(120,700),(300,640),(480,600),(680,585),(880,600),(1050,650),(1210,715),(W+30,780)],80),7,3); ri=rough(curve([(170,H+10),(190,960),(280,840),(430,760),(660,722),(890,762),(1030,850),(1110,970),(1130,H+10)],80),8,4)
    rock_=poly(np.r_[ro,[(W+30,H+20),(-30,H+20)]]); solid(a,rock_,900,9,'h',bump=16,bs=30,contrast=1.25,extra=strata_noise(YY+.10*np.abs(XX-660)+(noise(3,90,30)-.5)*26,16,5)*.30,sx=1.6,sy=13,halo=6)
    hole=poly(ri); a.ink=a.ink*(1-hole)+hole*cut(uni(noise(11,14,2)),cl(1.18-.62*ss(980,H,YY)*np.exp(-((XX-650)/300)**2)-.30*ss(120,0,cv2.distanceTransform((hole>.5).astype(np.uint8),cv2.DIST_L2,5)))); a.add(lines([ri],4))
    # stair going down, with rails, and a thin fall of water from the lip
    for k in range(13):
        t=k/12; yy=880+(H-880)*t**1.35; w=66+150*t**1.2; hh=8+16*t; q=poly([(650-w,yy),(650+w,yy),(650+w*1.03,yy+hh),(650-w*1.03,yy+hh)]); a.erase(q); a.add(lines([[(650-w,yy),(650+w,yy)],[(650-w*1.03,yy+hh),(650+w*1.03,yy+hh)]],2))
    for s in(-1,1):
        top=np.array([(650+s*(66+150*t**1.2),880+(H-880)*t**1.35-54-46*t) for t in np.linspace(0,1,14)]); a.erase(dil(lines([top],4),4)); a.add(lines([top],4)); a.add(lines([[q,(q[0],q[1]+54+46*i/13)] for i,q in enumerate(top)],3))
    for i,(x,yb,h) in enumerate([(80,H+6,170),(235,H+10,130),(1235,H+6,180),(1110,H+10,120),(330,H+12,90)]): fern(a,x,yb,h,720+i)
    topfade(a,.10,.30,15,3,9,60); return a
@park('mesa-verde')
def _():
    a=Art(); r=rng(6)
    # mesa top with junipers, sandstone brow, alcove with a stone village
    rim=rough(curve([(-20,430),(200,400),(480,382),(800,392),(1080,376),(W+20,410)],80),5,3); rk=poly(np.r_[rim,[(W+20,H+10),(-20,H+10)]])
    b=strata_noise(YY+(noise(3,140,30)-.5)*30+.00012*(XX-660)**2,24,5); solid(a,rk,900,9,'v',bump=16,bs=34,contrast=1.2,extra=b*.20,sx=1.5,sy=14,halo=6)
    for i in range(22): x=r.uniform(-10,W+10); h=r.uniform(40,86); leafy(a,x,np.interp(x,rim[:,0],rim[:,1])-h*.38,h*1.2,h,800+i,.16,14,halo=4)
    up=rough(curve([(40,900),(110,740),(280,610),(520,540),(780,535),(1040,590),(1220,710),(1290,880)],90),5,7); lo=[(1290,1010),(40,1010)]; al=poly(np.r_[up,lo]); d=cv2.distanceTransform((al>.5).astype(np.uint8),cv2.DIST_L2,5)
    a.ink=a.ink*(1-al)+al*cut(uni(noise(11,16,2.0)*.6+noise(12,30,4)*.4),cl(1.22-.0052*(YY-535).clip(0)-.10)); a.add(lines([up],4))
    def block(x,yb,w,h,s,side=.24,win=None,top=0):
        q=poly([(x,yb),(x,yb-h),(x+w,yb-h-top),(x+w,yb)]); a.erase(blur(dil(q,4),.8)); fr=poly([(x,yb),(x,yb-h),(x+w*(1-side),yb-h-top*(1-side)),(x+w*(1-side),yb)]); sd=q*(1-fr)
        cr=9.0; row=np.floor((YY-yb)/cr); br=((np.abs((YY-yb)%cr)<1.6)|(np.abs((XX+(row%2)*9+7*np.sin(row*3.1))%19)<1.4)).astype(np.float32)*(noise(s,7,5)>.45); a.ink=np.maximum(a.ink,br*fr*.95); a.ink=np.maximum(a.ink,cut(noise(s+1,3,1.6),np.full((H,W),.68,np.float32))*sd)
        a.add(lines([[(x,yb),(x,yb-h),(x+w,yb-h-top),(x+w,yb)],[(x+w*(1-side),yb),(x+w*(1-side),yb-h-top*(1-side))]],3))
        for (wx,wy,ww,wh) in win or []: a.add(poly([(x+w*wx,yb-h*wy),(x+w*wx,yb-h*wy-wh),(x+w*wx+ww,yb-h*wy-wh),(x+w*wx+ww,yb-h*wy)]))
    def tower(cx,yb,w,h,s,win=()):
        c=np.array([(cx,yb-h+i*(h/24)) for i in range(25)]); m=fluted(a,c,np.linspace(w*.90,w,25),s,sp=w/9,brk=1.0,halo=5,shade_=(.0,.0)); m=poly([(cx-w*.45,yb-h),(cx+w*.45,yb-h),(cx+w*.5,yb),(cx-w*.5,yb)]); cr=9.0; row=np.floor((YY-yb)/cr); u=(XX-cx)/(w*.5); br=((np.abs((YY-yb+5*np.sqrt(np.clip(1-u*u,0,1)))%cr)<1.6)|(np.abs((np.arcsin(np.clip(u,-1,1))*w*.5+(row%2)*9)%18)<1.4)).astype(np.float32)*(noise(s,7,5)>.45); a.erase(m); a.ink=np.maximum(a.ink,br*m*.95); a.ink=np.maximum(a.ink,cut(noise(s+1,3,1.8),cl(.1+.85*ss(.15,1,u)+.3*ss(-.8,-1,u)))*m); a.add(lines([[(cx-w*.45,yb-h),(cx-w*.5,yb)],[(cx+w*.45,yb-h),(cx+w*.5,yb)],np.c_[cx+w*.45*np.cos(np.linspace(0,np.pi,20)),yb-h-5*np.sin(np.linspace(0,np.pi,20))],np.c_[cx+w*.45*np.cos(np.linspace(0,np.pi,20)),yb-h+5*np.sin(np.linspace(0,np.pi,20))]],3))
        for wx,wy,ww,wh in win: a.add(poly([(cx+w*wx,yb-h*wy),(cx+w*wx,yb-h*wy-wh),(cx+w*wx+ww,yb-h*wy-wh),(cx+w*wx+ww,yb-h*wy)]))
    B=block
    B(190,930,120,120,1,win=[(.2,.5,14,22),(.5,.5,14,22)]); B(300,930,110,190,2,win=[(.25,.68,14,22),(.55,.35,14,24)]); B(860,930,130,170,3,win=[(.2,.62,14,22),(.5,.62,14,22),(.32,.2,18,34)]); B(985,930,120,230,4,win=[(.22,.75,14,20),(.5,.5,14,20),(.22,.3,14,20)]); B(1095,935,100,120,5,win=[(.3,.45,14,22)])
    B(410,935,130,140,6,win=[(.15,.55,14,22),(.48,.55,14,22)]); B(740,935,130,120,7,win=[(.3,.4,16,26)]); tower(620,940,120,300,8,[(-.10,.74,15,24),(.05,.46,15,24),(-.22,.2,17,32)]); 
    B(230,1000,150,90,9,win=[(.3,.25,18,34)]); B(400,1005,120,76,10,win=[(.35,.3,14,22)]); B(690,1005,160,96,11,win=[(.2,.3,16,26),(.52,.3,16,26)]); B(930,1005,170,84,12,win=[(.3,.25,18,32)]); B(120,985,90,84,13,win=[(.3,.4,13,20)])
    # terrace wall, kiva ring, ladder
    tw=poly(rough(np.array([(20,1010),(1300,1010),(1310,1070),(1100,1090),(660,1100),(200,1090),(10,1070)]),3,5,closed=True)); a.erase(tw); a.ink=np.maximum(a.ink,((np.abs(YY%11)<1.7)|(np.abs((XX+(np.floor(YY/11)%2)*12)%25)<1.5))*(noise(13,8,5)>.45)*tw); a.add(lines([[(20,1010),(1300,1010)]],4))
    for s in(0,20): a.add(lines([[(560+s,1090),(580+s*.8,930)]],4))
    a.add(lines([[(562+i*2.2,1078-i*17),(579+i*1.9,1078-i*17)] for i in range(9)],3))
    lowr=(YY>1085+10*np.sin(XX/120)).astype(np.float32); a.put(lowr,cut(uni(noise(15,10,2)*.6+noise(16,24,5)*.4),cl(.36+.4*(noise(17,60,20)-.5)))*lowr)
    leafy(a,70,1140,230,150,31,.16,26); leafy(a,1240,1150,240,150,32,.16,26); grass(a,0,W,H,36,9,260); return finish(a,59,cloud=.5)
@park('mount-rainier')
def _():
    a=Art(); v=view(46.853,-121.76,0,12500,90,fov=44,top=.20,bot=.79,near=4200,vmax=2.4)
    land(a,v,40,'rock',tl=1950,tlw=150,ftone=.42,fk=.35,bias=-.13,contrast=1.4,mist=70,open_=.22,big=5); y=int(.785*H); treeline(a,y,50,130,6); lake(a,y,H,29,comp=1.15,base=.28,refl=.8)
    big_conifer(a,75,.40*H,H+10,220,3); big_conifer(a,215,.62*H,H+10,130,4); big_conifer(a,1270,.52*H,H+10,190,5); grass(a,250,W,H,44,6,420); return finish(a,60,cloud=.5)
@park('new-river-gorge')
def _():
    a=Art(); v=view(38.069,-81.083,315,3000,100,fov=46,top=.32,bot=1.0,near=1270,vmax=2.6)
    land(a,v,41,'hill',ftone=.50,fk=.62,fsx=1.9,fsy=5,mist=80,out=.03)
    # river: a tapering ribbon with rapids
    river(a,[(664,846),(652,890),(690,970),(640,1090),(700,H+10)],22,520,5); boulders(a,[(560,1150,90,46),(800,1130,110,56),(720,1050,60,30),(610,1020,44,22),(860,1185,130,60)],61,'v',R=18,sy=5)
    # steel arch bridge
    x0,x1,yd=120,1200,432; xs=np.linspace(x0,x1,200); u=(xs-660)/540; up=yd+34+250*u**2; dn=yd+72+330*np.abs(u)**2.05; 
    deck=poly([(-10,yd),(W+10,yd-6),(W+10,yd+16),(-10,yd+22)]); band=poly(np.r_[np.c_[xs,up],np.c_[xs,dn][::-1]]); a.erase(np.maximum(blur(dil(np.maximum(deck,band),7),1),0)); 
    P_=[]
    for q in np.linspace(-10,W+10,29): 
        yb=np.interp(q,xs,up) if x0<q<x1 else 720+abs(q-660)*.02-90; a.erase(dil(lines([[(q,yd+18),(q,yb)]],4),5)*(1-0)); P_.append([(q,yd+18),(q,yb)])
    a.add(lines(P_,4)); a.add(lines([np.c_[xs,up],np.c_[xs,dn]],6)); k=np.linspace(0,199,37).astype(int); Z=[[(xs[i],up[i]),(xs[i],dn[i])] for i in k]+[[(xs[i],up[i]),(xs[j],dn[j])] if xs[i]<660 else [(xs[i],dn[i]),(xs[j],up[j])] for i,j in zip(k[:-1],k[1:])]; a.add(lines(Z,2)); a.put(deck,np.ones((H,W),np.float32)); a.ink*=1-poly([(-10,yd+8),(W+10,yd+2),(W+10,yd+5),(-10,yd+11)])*.95; a.occ=np.maximum(a.occ,dil(band,2))
    for i,(x,yb,h) in enumerate([(50,H+10,420),(1280,H+10,470),(190,H+20,230),(1130,H+20,240)]): broad(a,x,yb,h,360+i,w=h*.72,tone=.12,trunk=.06)
    return finish(a,61,cloud=.5)
@park('north-cascades')
def _():
    a=Art(); v=view(48.831,-121.603,135,6800,90,fov=44,top=.20,bot=.77,near=2700,vmax=2.4)
    land(a,v,42,'rock',tl=1450,tlw=120,ftone=.40,fk=.4,bias=-.05,contrast=1.4,mist=60,open_=.18); y=int(.765*H); treeline(a,y,50,130,7); lake(a,y,H,30,comp=1.15,base=.3,refl=.8)
    big_conifer(a,1240,.38*H,H+10,230,3); big_conifer(a,1095,.58*H,H+10,140,4); big_conifer(a,60,.56*H,H+10,170,5); grass(a,0,W,H,44,6,460); return finish(a,62,cloud=.5)
@park('olympic')
def _():
    a=Art(); v=view(47.801,-123.71,90,24000,60,fov=44,top=.36,bot=.56,near=9000,vmax=6); land(a,v,43,'rock',bias=-.10,contrast=1.2,mist=50,tl=1100,tlw=250,ftone=.42)
    y=int(.555*H); treeline(a,y,14,34,3,ratio=.45); sea(a,y,int(.90*H),31,base=.30,refl=.6)
    def stack(x,yb,w,h,s,trees,top=.30):
        r=rng(s); t=np.linspace(0,1,9); L_=[(x-w*(.5-top*.5*u**1.3)*r.uniform(.92,1.08),yb-h*u) for u in t]; R_=[(x+w*(.5-top*u**1.2)*r.uniform(.92,1.08),yb-h*u*(1-.10*(u==1))) for u in t]; p_=rough(np.array(L_+R_[::-1]),6,s); xa,xb=L_[-1][0],R_[-1][0]
        for i in range(trees): u=(i+.5)/trees; hh=r.uniform(.22,.42)*min(w,300)+22; big_conifer(a,xa+(xb-xa)*u,yb-h-hh,yb-h+26,hh*.46,s*20+i,halo=4)
        solid(a,poly(p_),w*.40,s,'v',bump=12,bs=20,halo=8,contrast=1.3,sy=18,extra=.10*ss(yb-70,yb,YY)); surf(a,x-w*.62,x+w*.62,yb,s,10)
    stack(300,860,330,430,5,6); stack(560,800,120,250,6,2); stack(1010,820,260,300,7,5); stack(1200,790,110,170,8,1); stack(760,770,70,96,9,0)
    # wet beach with foam line, cobbles and a drift log
    e=lambda x:.885*H+16*np.sin(x/170+.6)+7*np.sin(x/61); m=(YY>e(XX)).astype(np.float32); a.put(m,hlines(cl(.14+.35*(noise(7,50,6)-.5)),12,8,3)*m); X=np.arange(0,W+8,8); a.erase(poly(np.r_[np.c_[X,e(X)-16],np.c_[X,e(X)+12][::-1]])); a.add(lines([np.c_[X,e(X)+12],np.c_[X,e(X)-16]],2)*(noise(9,14,14)>.3))
    boulders(a,[(90,1140,120,60),(200,1170,90,44),(1240,1150,130,64),(1140,1180,80,40),(330,1190,60,30)],71,'v',R=20,sy=5)
    c=curve([(560,1170),(800,1140),(1060,1120)],40); fluted(a,c,np.linspace(56,34,40),9,sp=7,wob=.4,brk=.4,halo=6,ends=True); fluted(a,curve([(640,1160),(610,1110),(570,1085)],14),np.linspace(20,6,14),10,sp=5,halo=4)
    birds(a,[(700,330,30),(780,370,24),(640,390,18)],3); return finish(a,63,cloud=.46)
@park('petrified-forest')
def _():
    a=Art(); v=view(35.07,-109.79,92,3000,40,fov=46,top=.32,bot=.70,near=1100,vmax=9)
    land(a,v,44,'strata',band=7,bandamp=.62,bias=-.04,contrast=1.3,mist=40); y=int(.69*H); m=(YY>y+10*np.sin(XX/220)).astype(np.float32); a.put(m,hlines(cl(.13+.3*(noise(7,60,8)-.5)),13,8,5)*m); a.ink=np.maximum(a.ink,(noise(8,3,2)>.985)*m)
    # stone logs with ringed ends
    def log(p0,p1,w,s):
        c=curve([p0,((p0[0]+p1[0])/2,(p0[1]+p1[1])/2-6),p1],50); fluted(a,c,np.linspace(w,w*.92,50),s,sp=9,wob=.5,brk=.35,halo=8,shade_=(.15,.95),ends=True); d=np.subtract(p1,p0); an=math.degrees(math.atan2(d[1],d[0])); r=rng(s)
        for q,sg in((p0,1),):
            z=np.zeros((H,W),np.uint8); ax=(int(w*.26*16),int(w*.52*16)); cv2.ellipse(z,(int(q[0]*16),int(q[1]*16)),ax,an,0,360,255,-1,cv2.LINE_AA,4); z=(z/255.).astype(np.float32); a.erase(dil(z,3)); a.occ=np.maximum(a.occ,z); e=np.zeros((H,W),np.uint8)
            for k in(1,.80,.60,.40,.22): cv2.ellipse(e,(int(q[0]*16),int(q[1]*16)),(int(ax[0]*k),int(ax[1]*k)),an+r.normal(0,3),0,360,255,3 if k==1 else 2,cv2.LINE_AA,4)
            a.add(e/255.*((noise(s,6,6)>.22)|(dil(z,2)-cv2.erode(z,np.ones((5,5)))>.3))); co=math.cos(math.radians(an)); si=math.sin(math.radians(an)); a.add(lines([[(q[0]+(math.cos(t)*w*.26*.3*co-math.sin(t)*w*.52*.3*si),q[1]+(math.cos(t)*w*.26*.3*si+math.sin(t)*w*.52*.3*co)),(q[0]+(math.cos(t)*w*.25*co-math.sin(t)*w*.50*si),q[1]+(math.cos(t)*w*.25*si+math.sin(t)*w*.50*co))] for t in r.uniform(0,6.28,9)],2))
        for t in r.uniform(.2,.85,3): i=int(t*49); n_=np.array([-d[1],d[0]])/np.hypot(*d); a.erase(lines([[c[i]-n_*w*.5,c[i]+n_*w*.5+(6,0)]],5)); a.add(lines([[c[i]-n_*w*.5+(5,0),c[i]+n_*w*.5+(11,0)]],3))
    log((760,930),(1130,890),70,6); log((90,1010),(420,950),92,5); log((590,1090),(1240,1010),150,7); log((190,1150),(500,1165),84,8)
    boulders(a,[(1200,1150,120,60),(1050,1180,80,44),(60,1160,90,56),(520,1010,54,30),(700,1190,60,30)],81,'v',R=22,sy=5); grass(a,0,W,H,34,9,240); return finish(a,64,cloud=.5)
@park('pinnacles')
def _():
    a=Art(); v=view(36.49,-121.205,95,3700,80,fov=44,top=.24,bot=.78,near=1500,vmax=4)
    land(a,v,45,'rock',bias=0,contrast=1.3,mist=70); y=int(.775*H); g=lambda x:y+12*np.sin(x/170); m=(YY>g(XX)).astype(np.float32); a.put(m,hlines(cl(.14+.3*(noise(7,60,8)-.5)),13,8,5)*m); r=rng(5)
    leafrow(a,lambda x:g(x)+14,34,70,8,dens=.45); 
    for i in range(7): x=60+i*150+r.normal(0,30); broad(a,x,g(x)+r.uniform(40,110),r.uniform(90,150),900+i,w=r.uniform(100,150),tone=.2,trunk=.09)
    broad(a,1170,H,470,5,w=390,tone=.12,trunk=.075); grass(a,0,W,H,60,9,560)
    # condor
    P0=np.array([(0,0),(-16,-12),(-60,-26),(-120,-22),(-176,-34),(-200,-46),(-186,-26),(-206,-28),(-184,-12),(-198,-8),(-170,4),(-120,14),(-60,16),(-22,18),(-26,44),(0,52),(26,44),(22,18),(60,16),(120,14),(170,4),(198,-8),(184,-12),(206,-28),(186,-26),(200,-46),(176,-34),(120,-22),(60,-26),(16,-12),(8,-26),(-2,-28)],float)*.62; an=math.radians(-12); R=np.array([[math.cos(an),-math.sin(an)],[math.sin(an),math.cos(an)]]); q=P0@R.T+(330,250); m=poly(q); a.erase(blur(dil(m,8),1)); a.put(m,np.ones((H,W),np.float32)); w1=poly((np.array([(-30,-6),(-110,-6),(-150,-12),(-110,4),(-34,6)],float)*.62)@R.T+(330,250)); w2=poly((np.array([(30,-6),(110,-6),(150,-12),(110,4),(34,6)],float)*.62)@R.T+(330,250)); a.ink*=1-np.maximum(w1,w2); return finish(a,65,cloud=.5)
@park('redwood')
def _():
    a=Art(); y=int(.60*H); r=rng(5)
    # sea and headland seen between the trunks
    sea(a,y,int(.80*H),33,base=.30,refl=.4); hd=rough(np.array([(400,y+4),(470,y-20),(560,y-60),(640,y-120),(730,y-190),(850,y-240),(1000,y-280),(1200,y-300),(W+10,y-310),(W+10,y+60),(980,y+60),(820,y+34),(640,y+14)]),7,4); m=poly(hd); solid(a,m,120,5,'v',bump=16,bs=24,contrast=1.25,halo=6,sy=12); 
    treeline(a,lambda x:np.interp(x,[560,640,730,850,1000,1320],[y-56,y-116,y-186,y-236,y-276,y-306])+6,34,80,6,x0=640,x1=W,ratio=.42)
    solid(a,poly(rough(np.array([(500,y+30),(512,y-40),(540,y-70),(566,y-40),(584,y+30)]),4,7)),30,8,'v'); surf(a,470,610,y+28,4,7); surf(a,600,1000,y+50,5,8)
    fl=(YY>.775*H+18*np.sin(XX/190)).astype(np.float32); a.put(fl,forest(9,.42+.3*(noise(8,40,16)-.5),3,4)*fl)
    for i,(x,yb,w) in enumerate([(395,1010,64),(870,1000,58),(980,1030,84)]): bigtrunk(a,x,-20,yb,w*.72,w,740+i,sp=9,halo=10)
    bigtrunk(a,170,-20,1130,190,250,750,sp=13,halo=12,flare=.5); bigtrunk(a,1180,-20,1150,170,220,751,sp=13,halo=12,flare=.5); bigtrunk(a,660,-20,1060,56,84,752,sp=9,halo=10) if False else None
    for i,(x,yb,h) in enumerate([(40,H+6,190),(330,H+10,170),(500,H+14,140),(640,H+8,180),(800,H+14,130),(960,H+8,190),(1080,H+12,130),(1290,H+6,200),(210,H+16,130),(720,1130,90),(560,1100,80),(420,1090,80)][::-1]): fern(a,x,yb,h,760+i)
    topfade(a,.05,.36,15,2.2,60,90); return finish(a,66,cloud=.46)

@park('rocky-mountain')
def _():
    from rmnp import make
    b=make(); f=ss(250,330,XX)*ss(1060,985,XX); k=ss(78,84,YY); b=b*(1-f*(1-k)); b*=1-((YY<18)&(((XX>40)&(XX<105))|((XX>1205)&(XX<1285)))); a=Art(); a.ink=b; return a
@park('saguaro')
def _():
    a=Art(); v=view(32.274,-111.148,45,7500,60,fov=44,top=.36,bot=.70,near=2800,vmax=5)
    land(a,v,46,'rock',bias=-.04,contrast=1.25,mist=60); y=int(.69*H); g=lambda x:y+12*np.sin(x/190+1); m=(YY>g(XX)).astype(np.float32); a.put(m,hlines(cl(.12+.3*(noise(7,60,8)-.5)),13,8,5)*m); r=rng(4)
    for i in range(22): x=r.uniform(0,W); saguaro(a,x,g(x)+r.uniform(0,30),r.uniform(46,110),i,arms=((-1,.45,.36,.75),) if i%3 else ((1,.5,.34,.8),(-1,.4,.36,.7)),w=9)
    for i in range(13): x=r.uniform(0,W); yy=g(x)+r.uniform(30,190); tuft(a,x,yy,r.uniform(20,46),900+i,40,3,0,180,.8,3,.3)
    saguaro(a,300,H-34,860,71,arms=((-1,.42,.34,.72),(1,.50,.32,.86)),w=92); saguaro(a,1040,1090,560,72,arms=((1,.46,.36,.80),(-1,.36,.34,.62)),w=60); saguaro(a,1215,1040,330,73,arms=((-1,.46,.40,.76),),w=38)
    # prickly pear pads
    for i,(x,yy,s) in enumerate([(560,1150,1.0),(120,1150,.8),(840,1180,.7)]):
        for k,(dx,dy,an) in enumerate([(0,0,0),(-44,-14,-28),(44,-16,30),(-18,-66,-12),(30,-72,16),(-66,-70,-34),(72,-74,38)]):
            t=np.linspace(0,2*np.pi,30); c,s_=math.cos(math.radians(an)),math.sin(math.radians(an)); q=np.c_[27*np.cos(t),36*np.sin(t)]*s; q=np.c_[q[:,0]*c-q[:,1]*s_,q[:,0]*s_+q[:,1]*c]+(x+dx*s,yy+dy*s); solid(a,poly(q),22*s,i*10+k,'v',tone=-.18,bump=1,halo=4,sy=6)
            a.add(lines([[(x+dx*s+a_,yy+dy*s+b_),(x+dx*s+a_+3,yy+dy*s+b_-4)] for a_ in(-12*s,0,12*s) for b_ in(-18*s,0,18*s)],2))
    grass(a,0,W,H,38,9,360); return finish(a,67,cloud=.48)
@park('sequoia')
def _():
    a=Art(); v=view(36.526,-118.478,270,14500,300,fov=40,top=.27,bot=.72,near=6000,vmax=3); land(a,v,47,'rock',bias=-.10,contrast=1.35,mist=60,open_=.18)
    y=int(.715*H); treeline(a,y,70,170,6,ratio=.30); m=(YY>y).astype(np.float32); a.put(m,forest(9,.30+.4*(noise(8,50,16)-.5),2.6,3)*m); grass(a,0,W,y+60,40,5,420); 
    # giant sequoias, with a small cabin-high young tree for scale
    for i,(x,yb,w) in enumerate([(395,980,62),(1000,960,58)]): bigtrunk(a,x,-20,yb,w*.7,w,770+i,sp=8,halo=10)
    bigtrunk(a,190,-20,1140,200,270,780,sp=14,halo=13,flare=.55); bigtrunk(a,1160,-20,1120,170,232,781,sp=13,halo=13,flare=.55)
    # burn scar at the foot of the big one
    c=rough(curve([(150,1150),(168,1010),(205,900),(236,1010),(262,1150)],50),4,3); m=poly(c); a.erase(dil(m,4)); a.put(m,cut(noise(4,1.6,14),np.full((H,W),.93,np.float32))*m)
    big_conifer(a,620,820,1130,130,5); big_conifer(a,745,900,1110,92,6); big_conifer(a,500,930,1100,80,7)
    for i,(x,yb,h) in enumerate([(60,H+8,120),(350,H+8,130),(960,H+10,130),(1290,H+6,140),(480,H+14,90),(820,H+14,100)]): fern(a,x,yb,h,790+i)
    grass(a,0,W,H,54,9,420); topfade(a,.05,.34,15,2.2,60,90); return finish(a,68,cloud=.5)
@park('shenandoah')
def _():
    a=Art(); v=view(38.5517,-78.3144,272,6500,160,fov=44,top=.27,bot=.72,near=2300,vmax=3.8,smooth=3)
    land(a,v,48,'hill',ftone=.62,fk=.45,fsx=1.7,fsy=5,mist=110,out=.03,mfloor=.08); y=int(.70*H); leafrow(a,y+10,40,90,6)
    # meadow, split-rail fence, one deer
    g=lambda x:y+8+10*np.sin(x/200); meadow(a,g,63,18,14,56,gapf=.30)
    P_=[(-10+i*150,int(1010+22*math.sin(i*.8)+i*4)) for i in range(10)]
    R_=[]
    for i,(x,yy) in enumerate(P_): zz=yy+(26 if i%2 else -14); R_.append((x,zz))
    for h in(78,50,22): 
        for (xa,ya),(xb,yb) in zip(R_[:-1],R_[1:]): c=curve([(xa-14,ya-h),((xa+xb)/2,(ya+yb)/2-h+3),(xb+14,yb-h)],14); fluted(a,c,np.linspace(15,13,14),int(xa)+h+40,sp=5,halo=3,brk=.3,ends=True)
    for x,yy in R_: fluted(a,np.array([(x,yy-100),(x+2,yy-50),(x,yy+8)],float),[18,19,20],int(x)+60,sp=5,halo=3,ends=True)
    broad(a,1180,1130,640,5,w=440,tone=.12,trunk=.065); grass(a,0,W,H,60,9,560); return finish(a,69,cloud=.5)
@park('theodore-roosevelt')
def _():
    a=Art(); v=view(46.95,-103.45,42,3400,60,fov=42,top=.31,bot=.72,near=1500,vmax=8); land(a,v,49,'strata',band=9,bandamp=.42,bias=-.03,contrast=1.35,mist=60,big=8)
    y=int(.69*H); g=lambda x:y+12*np.sin(x/210+2); meadow(a,g,64,22,14,60,gapf=.28)
    def bison(x,yb,k,s=1):
        S=lambda Q:np.array([(x+s*q[0]*k,yb+q[1]*k) for q in Q],float)
        b=curve(S([(-108,-70),(-100,-96),(-70,-106),(-30,-108),(6,-128),(40,-150),(70,-146),(92,-122),(112,-104),(130,-84),(138,-58),(128,-36),(112,-28),(100,-40),(92,-46),(84,-36),(80,0),(62,0),(58,-34),(20,-34),(-20,-38),(-54,-38),(-62,-30),(-60,0),(-80,0),(-86,-36),(-104,-46),(-108,-70)]),200); m=poly(b); solid(a,m,60*k,int(x),'v',tone=.24,bump=4,bs=9,halo=10,sx=1.3,sy=7,contrast=.8); q=poly(curve(S([(10,-130),(44,-152),(74,-146),(98,-118),(120,-98),(140,-72),(134,-36),(118,-18),(106,-30),(96,-24),(80,-28),(66,-50),(34,-64),(14,-92),(10,-130)]),90)); a.ink=np.maximum(a.ink,q*cut(uni(noise(int(x)+3,2.0,5)),np.full((H,W),.86,np.float32))); hn=curve(S([(104,-100),(116,-112),(114,-126)]),10); a.erase(dil(lines([hn],5),3)); a.add(poly(taper(hn,8,2))); a.add(lines([curve(S([(-106,-84),(-120,-66),(-122,-44)]),10)],4)); a.add(poly(curve(S([(-128,-46),(-122,-52),(-116,-44),(-122,-26),(-128,-46)]),14))); e=S([(118,-74)])[0]; a.erase(poly(np.c_[e[0]+4*np.cos(np.linspace(0,6.2,10)),e[1]+3*np.sin(np.linspace(0,6.2,10))]))
    bison(1010,985,.62,-1); bison(860,955,.42,1); bison(480,1130,1.6,1); grass(a,220,760,1150,30,6,130); grass(a,0,W,H,56,9,520); return finish(a,70,cloud=.5)
@park('virgin-islands')
def _():
    a=Art(); v=view(18.35,-64.765,180,4600,30,fov=46,top=.33,bot=.60,near=1500,vmax=4,flat0=0,despike=170)
    land(a,v,50,'rock',tl=900,tlw=50,ftone=.20,fk=.70,fsx=1.7,fsy=5,mist=60,water=0,big=12); y=int(.595*H); sea(a,y,int(.93*H),34,base=.26,refl=.5)
    # small cay in the bay
    m=canopy_shape(860,y+34,300,70,5,40)*(YY<y+62); solid(a,m,40,5,'dot',tone=.16,bump=12,bs=13); surf(a,700,1020,y+62,5,7)
    # curved beach
    e=curve([(-20,1010),(180,1040),(420,1100),(640,1150),(900,1180),(W+20,1196)],90); m=poly(np.r_[e,[(W+20,H+20),(-20,H+20)]]); a.put(m,hlines(cl(.10+.3*(noise(7,50,6)-.5)),13,8,3)*m); a.erase(poly(np.r_[e-(0,16),(e+(0,10))[::-1]])); a.add(lines([e+(0,10),e-(0,16)],2))
    palm(a,190,1130,800,6,lean=.26,fr=.40,w=34,n=12); palm(a,90,1170,600,7,lean=.10,fr=.42,w=30,n=11); palm(a,300,1190,430,8,lean=.34,fr=.42,w=24,n=10)
    grass(a,0,420,H,70,6,240)
    X0,Y0=1050,860; S=lambda Q:np.array([(X0+q[0],Y0+q[1]) for q in Q],float); a.put(poly(S([(0,60),(0,-130),(96,52)])),hlines(np.full((H,W),.16,np.float32),9,5)); a.put(poly(S([(-10,54),(-70,54),(-10,-96)])),np.zeros((H,W),np.float32)); a.add(lines([S([(0,-134),(0,78)]),S([(0,-130),(96,52),(0,60)]),S([(-10,54),(-70,54),(-10,-96),(-10,54)])],3)); a.put(poly(S([(-88,72),(116,68),(84,100),(-62,100)])),np.ones((H,W),np.float32))
    birds(a,[(930,300,30),(1010,340,24),(860,360,18)],3); return finish(a,71,cloud=.46)
@park('voyageurs')
def _():
    a=Art(); y=int(.56*H); r=rng(4); treeline(a,y,40,96,5,ratio=.32); treeline(a,y,20,50,6,ratio=.4,x0=400,x1=900)
    lake(a,y,H,36,p=12.5,base=.27,refl=.85,spark=.5)
    def islet(x0,x1,yb,h,s,T):
        x=np.linspace(x0,x1,40); s_=np.sin(np.linspace(0,np.pi,40))**.5; tp=rough(np.c_[x,yb-h*s_],5,s); m=poly(np.r_[tp,[(x1,yb+3),(x0,yb+3)]])
        for i,(xx,hh,k) in enumerate(T): 
            if k: big_conifer(a,xx,yb-h*.8-hh,yb-h*.3,hh*.34,s*10+i,halo=4)
            else: # windswept white pine: bare trunk with flat tiers of needles
                b_=yb-h*.6; fluted(a,curve([(xx,b_),(xx+6,b_-hh*.5),(xx+2,b_-hh)],24),np.linspace(hh*.045,4,24),s*10+i,sp=4,halo=4)
                for q in range(7): u=.30+.70*q/6; w=hh*.27*(1-.62*(u-.3)/.7)*r.uniform(.8,1.2); sx=xx+w*.30*(1 if q%2 else -.35); m2=canopy_shape(sx,b_-hh*u,w*1.5,hh*.062,s*100+i*10+q,16); solid(a,m2,14,s+q,'dot',tone=.22,bump=6,bs=8,halo=3,outline=2)
        solid(a,m,h*.8,s,'h',bump=9,bs=16,halo=4,sx=1.5,sy=11); u=(XX-x0)/(x1-x0); rf=((YY>yb+3)&(YY<yb+230)&(u>0)&(u<1))*ss(0,.4,np.sin(np.pi*u.clip(0,1))-(YY-yb)/300); a.ink=np.maximum(a.ink,hlines(cl(.62+.5*(noise(s,7,4)-.5)),11.5,s,1.5)*rf); surf(a,x0-10,x1+10,yb+4,s,5)
    islet(90,560,910,60,5,[(180,230,1),(262,420,1),(345,290,1),(425,350,1),(490,190,1)]); islet(930,1240,800,34,6,[(985,130,1),(1050,230,1),(1120,170,1),(1180,110,1)])
    # a canoe
    X0,Y0=880,1040; S=lambda Q:np.array([(X0+q[0],Y0+q[1]) for q in Q],float); h=poly(np.r_[curve(S([(-190,-34),(-150,-8),(-60,2),(60,2),(150,-8),(190,-34)]),50),curve(S([(190,-34),(150,24),(60,34),(-60,34),(-150,24),(-190,-34)]),50)]); a.erase(dil(h,6)); a.put(h,cut(uni(noise(5,12,1.4)),cl(.35+.5*ss(Y0,Y0+34,YY)))*h); a.add(lines([curve(S([(-190,-34),(-150,-8),(-60,2),(60,2),(150,-8),(190,-34)]),50),curve(S([(190,-34),(150,24),(60,34),(-60,34),(-150,24),(-190,-34)]),50)],3))
    for dx,hh in((-74,70),(78,74)): 
        b=poly(curve(S([(dx-20,0),(dx-22,-34),(dx-12,-54),(dx+10,-54),(dx+20,-34),(dx+20,0)]),30)); z=np.zeros((H,W),np.uint8); cv2.circle(z,(int(X0+dx),int(Y0-68)),13,255,-1,cv2.LINE_AA); z=z/255.; q=np.maximum(b,z).astype(np.float32)*(YY<Y0+2); a.erase(dil(q,4)); a.add(q); a.add(poly(S([(dx-20,-74),(dx+24,-74),(dx+12,-90),(dx-10,-90)])))
        a.add(lines([S([(dx+6,-58),(dx+58,44)])],4)); a.add(poly(curve(S([(dx+52,34),(dx+62,30),(dx+74,66),(dx+62,68),(dx+52,34)]),14)))
    a.ink=np.maximum(a.ink,hlines(cl(.62+.4*(noise(6,8,4)-.5)),11,3)*poly(S([(-150,40),(150,40),(110,72),(-110,72)])))
    birds(a,[(700,300,30),(770,335,22),(640,350,18)],3); return finish(a,72,cloud=.44)
@park('white-sands')
def _():
    a=Art(); v=view(32.78,-106.53,270,19000,40,fov=46,top=.36,bot=.52,near=9000,vmax=6); land(a,v,51,'rock',mist=40,bias=-.02,contrast=1.2)
    dune2d(a,[(980,600),(800,630),(560,660),(330,672)],[(980,600),(1010,650),(940,700),(1000,770)],[(980,600),(1140,632),(1340,660)],41,900,lit=.10,dark=.42)
    dune2d(a,[(330,640),(200,672),(60,700),(-30,712)],[(330,640),(362,716),(290,790),(340,880)],[(330,640),(480,690),(700,740),(900,770)],42,980,lit=.10,dark=.42)
    dune2d(a,[(900,730),(700,800),(420,880),(180,940),(-30,980)],[(900,730),(950,820),(860,930),(940,1050),(880,H+10)],[(900,730),(1060,790),(1220,830),(1350,850)],43,lit=.12,dark=.46)
    dune2d(a,[(250,960),(150,1000),(50,1040),(-30,1070)],[(250,960),(290,1040),(230,1120),(270,H+10)],[(250,960),(420,1040),(640,1110),(900,1170),(1100,H+10)],44,lit=.12,dark=.46)
    # soaptree yuccas
    def yucca(x,yb,h,r_,s): 
        fluted(a,curve([(x,yb),(x+4,yb-h*.5),(x,yb-h)],16),np.linspace(24,20,16),s,sp=5,halo=4); st=curve([(x,yb-h),(x+6,yb-h-r_*1.5),(x+2,yb-h-r_*2.7)],14); a.erase(dil(lines([st],5),3)); a.add(lines([st],5)); 
        for q in np.linspace(1.6,2.75,9): 
            for dx in(-12,12): solid(a,poly(np.c_[x+5+dx*(1.25-.25*(q-1.6))+11*np.cos(np.linspace(0,6.2,12)),yb-h-r_*q+9*np.sin(np.linspace(0,6.2,12))]),7,3,'v',halo=2,outline=2,tone=-.2)
        tuft(a,x,yb-h,r_,s,130,4,-50,230,1,4,.22)
    yucca(1120,1010,150,96,5); yucca(1240,1050,90,74,6); yucca(520,760,46,34,7); tuft(a,1060,1035,50,8,50,3,0,180,1,3,.25)
    grass(a,960,W,H,56,6,150,curl=.25); return finish(a,73,cloud=.5)
@park('wind-cave')
def _():
    a=Art(); r=rng(7)
    # cave wall hung with boxwork: thin crossing fins; the natural hole looks out on prairie hills
    hole=poly(rough(curve([(380,1000),(330,860),(372,700),(500,600),(680,566),(860,610),(980,720),(1000,870),(940,1000),(660,1040),(380,1000)],120),8,5)); wall=1-hole; d=dist_to(hole)
    from scipy.spatial import Voronoi
    P0=[]; 
    while len(P0)<330:
        q=r.uniform([-80,60],[W+80,H+80]); dd=max(26,.17*np.hypot(q[0]-670,q[1]-800)+8)
        if all(np.hypot(*(q-k))>dd*.62 for k in P0): P0.append(q)
        elif r.random()<.02 and len(P0)>150: break
    P0=np.array(P0); V=Voronoi(P0); tn=cl(.90-.0*d); n=uni(noise(9,2.4,3)); base=cut(uni(noise(10,2,5)),cl(.86-.25*(noise(11,60,60)-.5)))
    a.put(wall,base*wall); F_=[]; E_=[]
    for i,j in V.ridge_vertices:
        if i<0 or j<0: continue
        p_,q=V.vertices[i],V.vertices[j]
        if max(abs(p_[0]-660),abs(q[0]-660))>1500: continue
        m_=(p_+q)/2; w=np.clip(5+.020*np.hypot(m_[0]-670,m_[1]-800),5,17); c=rough(np.array([p_,m_+r.normal(0,4,2),q]),2,int(r.integers(1e6)),step=12); F_.append(taper(c,w,w)); E_.append(c+(w*.30,w*.42))
    f=np.zeros((H,W),np.uint8)
    for s in F_: cv2.fillPoly(f,[_p(s)],255,cv2.LINE_AA,4)
    f=f/255.*wall; a.ink=a.ink*(1-f); a.ink=np.maximum(a.ink,lines(E_,2)*f*(noise(12,8,8)>.35)); a.occ=np.maximum(a.occ,wall)
    # the view
    v=view(43.57,-103.48,300,9000,90,fov=60,top=.60,bot=.70,near=2600,vmax=7); b=Art(); land(b,v,3,'hill',ftone=.35,fk=.5,mist=30); yy=int(.695*H); treeline(b,yy,24,60,4,ratio=.42,x0=360,x1=1000); meadow(b,yy,65,14,12,44,gapf=.3); sky(b,74,None,cloud=.45,top=(-.4,-.2)); a.ink=np.where(hole>.5,b.ink,a.ink)
    e=cv2.dilate(hole,np.ones((5,5)))-cv2.erode(hole,np.ones((3,3))); a.erase(cl(dil(hole,9)-hole)); a.add(blur(e,.7)); 
    topfade(a,.09,.34,15,5,6,130); return a
@park('wrangell-saint-elias')
def _():
    a=Art(); v=view(60.293,-140.929,45,29000,200,fov=42,top=.20,bot=.68,near=12000,vmax=3.4); land(a,v,52,'rock',bias=-.12,contrast=1.4,mist=70,open_=.22,big=5)
    y=int(.675*H); treeline(a,y,20,56,5,ratio=.34); m=(YY>y).astype(np.float32); a.put(m,hlines(cl(.10+.3*(noise(7,60,7)-.5)),13,8,4)*m)
    # braided river over gravel
    river(a,[(700,y+22),(560,900),(420,980),(200,1050),(-60,1100)],8,90,7,power=1); river(a,[(800,y+22),(900,880),(980,960),(1140,1060),(1380,1140)],8,96,8,power=1); river(a,[(750,y+6),(700,900),(820,990),(700,1090),(560,H+10)],10,260,6)
    boulders(a,[(430,1130,70,34),(330,1160,100,46),(900,1110,60,30),(1010,1170,90,40)],91,'v',R=16,sy=5); big_conifer(a,1240,.42*H,H+10,210,3); big_conifer(a,1105,.62*H,H+10,120,4); big_conifer(a,60,.60*H,H+10,140,5); grass(a,0,300,H,60,6,150); grass(a,1000,W,H,56,7,170); return finish(a,75,cloud=.5)
@park('yellowstone')
def _():
    a=Art(); v=view(44.70,-110.87,0,10000,100,fov=44,top=.34,bot=.66,near=3500,vmax=4.5); land(a,v,53,'hill',ftone=.42,fk=.5,fsx=1.6,fsy=7,mist=70)
    y=int(.66*H); treeline(a,y+6,60,150,5,ratio=.30); m=(YY>y+4).astype(np.float32); a.put(m,hlines(cl(.10+.32*(noise(7,60,7)-.5)),13,8,4)*m)
    # sinter cone with terraces, runoff, and the eruption
    tr=[]; 
    for k in range(9): u=np.linspace(0,2*np.pi,90); tr.append(rough(np.c_[640+(120+k*62)*np.cos(u),1000+k*7+(20+k*17)*np.sin(u)],3,k,closed=True))
    a.add(lines(tr[1:],2)*(YY>y+20)*(noise(9,26,9)>.30)); cn=poly(rough(curve([(420,1030),(540,985),(590,930),(690,930),(745,985),(870,1030)],50),4,3)); cn=np.maximum(cn,poly([(420,1028),(870,1028),(800,1060),(500,1060)])); solid(a,cn,46,5,'v',bump=8,bs=12,sy=7,halo=6,tone=-.05)
    steam(a,640,935,.10*H,70,250,9,drift=.15,jet=True); r=rng(3)
    J=[]
    for i in range(70): q=r.normal(0,1); l=r.uniform(260,640); u=np.linspace(0,1,16); J.append(np.c_[640+q*16+q*70*u**1.3+30*u*u,935-l*u+l*.16*u**3])
    a.add(lines(J,2)*(noise(11,3,16)>.42)); 
    river(a,[(700,1050),(810,1085),(760,1130),(860,H+10)],10,170,12,power=1.2)
    big_conifer(a,1225,.34*H,H+10,230,3); big_conifer(a,1085,.58*H,1160,130,4); big_conifer(a,70,.46*H,H+10,190,5); big_conifer(a,205,.66*H,1170,100,6); grass(a,0,420,H,50,6,220); grass(a,980,W,H,50,7,190); return finish(a,76,cloud=.44)
@park('yosemite')
def _():
    a=Art(); v=view(37.746,-119.533,88,6200,130,fov=52,top=.20,bot=.80,near=1900,vmax=1.7); land(a,v,54,'rock',tl=1420,tlw=120,ftone=.45,fk=.35,bias=.07,contrast=1.15,mist=60,big=3,open_=.08)
    y=int(.795*H); treeline(a,y,60,140,6,ratio=.30); lake(a,y,H,37,comp=1.1,base=.28,refl=.8); big_conifer(a,1245,.36*H,H+10,230,3); big_conifer(a,1100,.60*H,H+10,130,4); grass(a,0,900,H,50,6,420,env=lambda x:1.1-.6*x/900); boulders(a,[(90,1160,200,90),(260,1190,130,50)],71,'v',R=26,sy=6); return finish(a,77,cloud=.5)
@park('zion')
def _():
    a=Art(); v=view(37.187,-112.98,180,3300,50,fov=48,top=.20,bot=.80,near=1100,vmax=2.4); land(a,v,55,'strata',band=60,bandamp=.36,bias=.05,contrast=1.25,mist=60)
    y=int(.79*H); m=(YY>y).astype(np.float32); a.put(m,forest(9,.34+.4*(noise(8,50,14)-.5),2.6,3)*m); leafrow(a,y+26,50,120,6)
    river(a,[(660,y+30),(610,1000),(740,1080),(640,H+10)],16,380,9)
    boulders(a,[(420,1130,110,50),(880,1140,130,60),(560,1080,60,30),(960,1180,110,50),(760,1160,70,30)],91,'v',R=18,sy=5)
    broad(a,120,H,560,5,w=360,tone=.10,trunk=.06); broad(a,1215,H,600,6,w=370,tone=.10,trunk=.06); grass(a,0,460,H,60,6,220); grass(a,930,W,H,60,7,200); return finish(a,78,cloud=.5)
