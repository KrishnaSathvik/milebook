from art import *
def make():
    im=np.asarray(Image.open('/mnt/project-files/milebook/handoff/images/screens/passport.jpg').convert('RGB')).astype(np.float32)
    ink=np.array([0x12,0x38,0xb8],np.float32); pa=np.array([245,239,223],np.float32); d=((im-pa)@(ink-pa))/((ink-pa)@(ink-pa)); d=np.clip(d,0,1)
    x0,x1,y0,y1=261,918,727,1330
    c=d[y0:y1,x0:x1].copy(); 
    # letters of the park name reach into the top: find them as thick shapes and clear them, then let the lines fade there
    big=cv2.resize(c,(W,H),interpolation=cv2.INTER_CUBIC); big=np.clip(big,0,1)
    return big
if __name__=='__main__':
    b=make(); Image.fromarray(((1-b)*255).astype(np.uint8)).crop((0,0,W,260)).save('/tmp/w/art/rtop.png')
