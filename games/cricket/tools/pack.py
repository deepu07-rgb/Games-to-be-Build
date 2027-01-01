# EXR panorama -> game texture (premultiplied, 1.5 = white, sRGB), full and half size
import sys,numpy as np,bpy,os
from PIL import Image
S=os.environ.get('WORK','work/')+'out/'; O=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','assets','')
for f in sys.argv[1:]:
    i=bpy.data.images.load(S+f+'.exr'); w,h=i.size; a=np.empty(w*h*4,'f4'); i.pixels.foreach_get(a); a=a.reshape(h,w,4)[::-1]; al=np.clip(a[...,3:],0,1); c=np.clip(a[...,:3]/1.5,0,None); c=np.where(c>.8,.8+.2*(1-np.exp(-(c-.8)/.2)),c); c=np.where(c<=.0031308,c*12.92,1.055*np.power(np.maximum(c,1e-6),1/2.4)-.055)
    im=Image.fromarray((np.concatenate([c,al],-1).clip(0,1)*255+.5).astype('u1'),'RGBA'); im.save(O+f+'.webp',quality=82,method=4,exact=True); im.resize((5120,480),Image.LANCZOS).save(O+f+'_s.webp',quality=80,method=4,exact=True); print(f,w,h,a[...,:3].mean(),os.path.getsize(O+f+'.webp')>>10,os.path.getsize(O+f+'_s.webp')>>10)
