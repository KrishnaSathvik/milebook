import struct,unicodedata,re,os,math
from art import *
from PIL import ImageFont
b=open('/home/user/milebook/Packages/MilebookKit/Sources/MilebookCore/Resources/parks.bin','rb').read(); o=4;n,=struct.unpack_from('<I',b,o);o+=4; C=[]
for i in range(n):
    c,l,r=struct.unpack_from('<BBH',b,o);o+=20; C.append((b[o:o+c].decode(),b[o+c:o+c+l].decode())); o+=c+l
    for _ in range(r): k,=struct.unpack_from('<H',b,o);o+=2+8*k
def slug(s): s=unicodedata.normalize('NFD',s); s=''.join(ch for ch in s if not unicodedata.combining(ch) and ch not in 'ʻ‘’\''); return re.sub(r'[^a-z0-9]+','-',s.lower()).strip('-')
S=[(slug(c),nm) for c,nm in C]; miss=[s for s,_ in S if not os.path.exists(f'/tmp/w/art/out/{s}.png')]; ex=[f for f in os.listdir('/tmp/w/art/out') if f[:-4] not in dict(S)]
tot=sum(os.path.getsize(f'/tmp/w/art/out/{s}.png') for s,_ in S); print(len(S),'missing',miss,'extra',ex,'total bytes',tot,'max',max((os.path.getsize(f'/tmp/w/art/out/{s}.png'),s) for s,_ in S))
ink=np.array([0x12,0x38,0xb8]);pa=np.array([0xf5,0xef,0xe0]); w,h=440,404; cols=7; g=18; th=34; rows=9
im=Image.new('RGB',(cols*(w+g)+g,rows*(h+th+g)+g),tuple(pa)); d=ImageDraw=__import__('PIL.ImageDraw',fromlist=['x']).Draw(im); f=ImageFont.truetype('/usr/share/fonts/opentype/inter/Inter-SemiBold.otf',20)
for i,(s,nm) in enumerate(sorted(S)):
    al=alpha(s); assert al.shape[:2]==(606,660),s; t=Image.fromarray((pa*(1-al)+ink*al).astype(np.uint8)).resize((w,h),Image.LANCZOS); x,y=g+i%cols*(w+g),g+i//cols*(h+th+g); im.paste(t,(x,y)); d.text((x+w/2,y+h+18),nm,fill=tuple(ink),font=f,anchor='mm')
im.save('/tmp/w/art/out/stamps-sheet.jpg',quality=80); print(im.size)
im.crop((0,0,im.width,1400)).save('/tmp/w/art/c0.png'); im.crop((0,1385,im.width,2760)).save('/tmp/w/art/c1.png'); im.crop((0,2750,im.width,im.height)).save('/tmp/w/art/c2.png')
