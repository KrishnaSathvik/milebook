import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S=3072
def spline(P,n=60):
    P=[np.array(p,float) for p in P]; P=[2*P[0]-P[1]]+P+[2*P[-1]-P[-2]]; o=[]
    for i in range(1,len(P)-2):
        for t in np.linspace(0,1,n,endpoint=False):
            a,b,c,d=P[i-1:i+3]; o.append(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3))
    return o+[P[-2]]
# a route that reads as an M
pts=[(222,762),(240,640),(230,520),(262,396),(308,296),(374,322),(430,430),(512,560),(598,436),(648,318),(724,276),(764,384),(806,512),(790,642),(810,762)]
line=[tuple(p*S/1024) for p in spline(pts)]
def dots(d,w,c):
    for x,y in line: d.ellipse((x-w/2,y-w/2,x+w/2,y+w/2),fill=c)
def contours(bg,fg):
    y,x=np.mgrid[0:S//2,0:S//2]*2/S
    r=np.random.default_rng(4); h=np.zeros_like(x)
    for _ in range(26):
        cx,cy=r.uniform(-.1,1.1,2); s=r.uniform(.10,.26); h+=r.uniform(.4,1)*np.exp(-((x-cx)**2+(y-cy)**2)/(2*s*s))
    h*=9; g=np.hypot(*np.gradient(h)); off=np.abs(h-np.round(h))/np.maximum(g,1e-6); a=np.clip(2.6-off,0,1)
    im=np.array(bg)[None,None]*(1-a[...,None])+np.array(fg)[None,None]*a[...,None]
    return Image.fromarray(im.astype('uint8')).resize((S,S),Image.LANCZOS)
def make(name,bg,co,case,route,dot,ring,start):
    im=contours(bg,co); d=ImageDraw.Draw(im); k=S/1024
    dots(d,128*k,case); dots(d,80*k,route)
    def disk(p,r,c): x,y=p; d.ellipse((x-r*k,y-r*k,x+r*k,y+r*k),fill=c)
    disk(line[0],58,route); disk(line[0],30,start)
    disk(line[-1],92,ring); disk(line[-1],66,dot)
    im.resize((1024,1024),Image.LANCZOS).save(name)
make('light.png',(5,64,255),(48,97,255),(5,64,255),(255,255,255),(244,80,10),(255,255,255),(5,64,255))
make('dark.png',(11,14,26),(24,34,72),(11,14,26),(122,152,255),(255,106,31),(246,245,242),(11,14,26))
make('tint.png',(0,0,0),(34,34,34),(0,0,0),(235,235,235),(130,130,130),(255,255,255),(0,0,0))
b=Image.new('RGB',(1560,520),(250,249,246))
for i,n in enumerate(['light','dark','tint']):
    m=Image.new('L',(480,480),0); ImageDraw.Draw(m).rounded_rectangle((0,0,480,480),108,fill=255); b.paste(Image.open(n+'.png').resize((480,480)),(20+520*i,20),m)
b.save('b.png')
