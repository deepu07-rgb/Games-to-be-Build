import subprocess,numpy as np,os,sys
SR=44100; F='fs/'; O='snd/'
def rd(i,a=None,b=None):
    r=['-ss',str(a),'-to',str(b)] if a is not None else []
    x=np.frombuffer(subprocess.run(['ffmpeg','-v','error',*r,'-i',F+i+'.mp3','-ac','2','-ar',str(SR),'-f','f32le','-'],capture_output=True).stdout,np.float32).reshape(-1,2).astype(np.float64); return x-x.mean(0)
def hp(x,f):
    from scipy.signal import butter,sosfiltfilt; return sosfiltfilt(butter(2,f,'hp',fs=SR,output='sos'),x,axis=0)
def lp(x,f):
    from scipy.signal import butter,sosfiltfilt; return sosfiltfilt(butter(2,f,'lp',fs=SR,output='sos'),x,axis=0)
def flat(x,w=1.2,k=.8): # even out slow level changes so a loop does not pump
    e=np.sqrt(np.convolve((x**2).mean(1),np.ones(int(w*SR))/int(w*SR),'same')+1e-9); return x*(np.median(e)/e)[:,None]**k
def loop(x,c=2.0):
    n=int(c*SR); u=np.linspace(0,1,n)[:,None]; y=x[n:].copy(); y[-n:]=x[-n:]*np.cos(u*np.pi/2)+x[:n]*np.sin(u*np.pi/2); return y
def fade(x,a=.03,b=.6):
    x=x.copy(); n=int(a*SR); m=int(b*SR); x[:n]*=np.linspace(0,1,n)[:,None]; x[-m:]*=(np.cos(np.linspace(0,np.pi,m))*.5+.5)[:,None]; return x
def rms(x,db): # loudest half second sits at the given level
    w=SR//2; p=(x**2).mean(1); e=max(np.sqrt(p[i:i+w].mean()) for i in range(0,max(1,len(p)-w),w//4)); y=x*10**(db/20)/e; return np.tanh(y*.9)/.9 if abs(y).max()>.9 else y
def wr(n,x,br=80,ch=2):
    x=np.clip(x,-.98,.98); subprocess.run(['ffmpeg','-y','-v','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-ac',str(ch),'-ar','44100','-c:a','libmp3lame','-b:a',f'{br}k',O+n+'.mp3'],input=x.astype(np.float32).tobytes(),check=True); print(n,round(len(x)/SR,1),'s',os.path.getsize(O+n+'.mp3')//1024,'KB')
def wide(x,t=.017): y=x.copy(); d=int(t*SR); y[d:,1]=x[:-d,1]; return y
H=lambda x:hp(x,70)
wr('buzz',rms(loop(flat(H(rd('829456',152,182)))),-19),72)
wr('tense',rms(loop(flat(H(rd('612131',3,28)))),-18),72)
for n,a,b,db in [('four1',0,5.7,-12),('four2',6.9,12.9,-12),('four3',21.8,30.5,-12),('rise',45.9,52.6,-15)]: wr(n,rms(fade(H(rd('829453',a,b)),.02,1.4 if n!='rise' else .25),db),80)
wr('six1',rms(fade(H(rd('829455',14.9,27)),.01,4),-9),80); wr('six2',rms(fade(H(rd('829455',37.4,50)),.01,4),-9),80)
wr('wkt1',rms(fade(H(rd('829455',57.9,68.3)),.02,3),-9),80); wr('wkt2',rms(fade(H(rd('494352',5.0,14.5)),.05,3),-9),80); wr('wkt3',rms(fade(H(rd('829455',0,13.8)),.02,4),-9),80)
# a near miss: a stadium "oooh" with closer voices on top
ooh=rd('494362',2.9,7.6); g=rd('763993',.85,2.9); g=rms(hp(g,120),-16); s=rd('324898',.6,3.4); y=rms(H(ooh),-13); y=fade(y,.12,1.6); y[int(.25*SR):int(.25*SR)+len(g)]+=g*.5; wr('ooh1',rms(y,-12),72)
y=rms(H(ooh),-16); y=fade(y,.1,1.6); z=rms(hp(s,120),-14); y[:len(z)]+=z*.6; wr('ooh2',rms(y,-12),72)
# a let-down: the sigh recording is quiet, so it is layered with itself to make a full stand
q=hp(rd('764215',.6,5.6),110); q=rms(q,-16); z=rd('870631'); z=rms(hp(z,90),-16); y=np.zeros((int(5.0*SR),2))
for d,gn,sp in [(0,1,1),(.11,.8,.94),(.19,.7,1.07)]:
    idx=np.arange(0,len(q)-1,sp); k=np.stack([np.interp(idx,np.arange(len(q)),q[:,c]) for c in (0,1)],1)*gn; o=int(d*SR); m=min(len(k),len(y)-o); y[o:o+m]+=k[:m]
    idx=np.arange(0,len(z)-1,sp*.97); k=np.stack([np.interp(idx,np.arange(len(z)),z[:,c]) for c in (0,1)],1)*gn*.5; m=min(len(k),len(y)-o); y[o:o+m]+=k[:m]
b=rms(H(rd('494362',0,5)),-22); y[:len(b)]+=b[:len(y)]; wr('groan',rms(fade(y,.05,1.4),-13),72)
wr('clapA',rms(fade(H(rd('819358',49.3,56.2)),.15,2.2),-16),72); wr('clapB',rms(fade(H(rd('819358',168.5,175.6)),.3,2),-16),72)
wr('chant',rms(loop(flat(hp(rd('438396',22,46),140),2,.5)),-18),64)
wr('dhol1',rms(loop(hp(rd('712286',54,71),45),.4),-16),64)
# one crowd clap, cut from people clapping in time; the game plays it faster and faster in the run-up
x=rd('735578'); e=np.convolve(abs(hp(x,1500)).mean(1),np.ones(400)/400,'same'); seg=e[int(5*SR):int(8.9*SR)]; P=[]; i=0
while i<len(seg):
    j=i+int(np.argmax(seg[i:i+int(.14*SR)])); 
    if seg[j]==seg[max(0,j-int(.09*SR)):j+int(.09*SR)].max(): P.append(j)
    i+=int(.07*SR)
P=sorted(set(P)); print('claps at',[round(5+p/SR,2) for p in P][:40])
import json; json.dump([5+p/SR for p in P],open('claps.json','w'))
