import re,cv2,numpy as np
s=open('t3.py').read(); s=s.split("def make(")[0]; exec(s)
im=np.full((H,W),227,np.float32); im=im*(1-0)
f=lambda m:cv2.resize(m,(W,H),interpolation=cv2.INTER_AREA).astype(np.float32)/255
im=im*(1-f(park))+210*f(park); im=im*(1-f(water))+200*f(water); mm=np.maximum(f(minor),f(mwy)); im=im*(1-mm)+255*mm
des=np.asarray(Image.open('/mnt/project-files/milebook/handoff/images/screens/turn-on-tracking.png').convert('L').crop((48,197,1134,1001))).astype(np.float32)
mask=np.ones((H,W),np.uint8)*255; mask[420:570,120:900]=0
k=1.087; M=np.array([[1/.96,0,(915-921/.96)*k],[0,1/.96,(62-100/.96)*k]],np.float32)
g=lambda a:cv2.GaussianBlur(a,(0,0),2.0)
for b in (9,5,3):
    cc,M=cv2.findTransformECC(cv2.GaussianBlur(des,(0,0),b),cv2.GaussianBlur(im,(0,0),b),M,cv2.MOTION_AFFINE,(3,400,1e-7),mask,5); print(b,cc,M.tolist())
# M maps design px -> our px; invert
A=np.vstack([M,[0,0,1]]); Ai=np.linalg.inv(A); print('scale',Ai[0,0],Ai[1,1],'shear',Ai[0,1],Ai[1,0]); p=Ai@np.array([x0,y0,1]); print('sx',sx*Ai[0,0],'sy',sy*Ai[1,1],'x0y0',p)
