import numpy as np,struct,subprocess,os,tempfile,json
from scipy.signal import butter,sosfiltfilt,sosfilt,fftconvolve
SR=44100
def filt(x,f,t,o=2): return sosfiltfilt(butter(o,f,t,fs=SR,output='sos'),x,axis=0)
def rd(f,a=None,b=None):
    r=['-ss',str(a),'-to',str(b)] if a is not None else []
    x=np.frombuffer(subprocess.run(['ffmpeg','-v','error',*r,'-i',f,'-ac','2','-ar',str(SR),'-f','f32le','-'],capture_output=True).stdout,np.float32).reshape(-1,2).astype(np.float64); return x-x.mean(0)
N={'C':0,'D':2,'E':4,'F':5,'G':7,'A':9,'B':11}
def nn(s): 
    p=N[s[0]]; i=1
    while i<len(s) and s[i] in '#b': p+=1 if s[i]=='#' else -1; i+=1
    return p+12*(int(s[i:])+1)
def var(n):
    o=[n&127]; n>>=7
    while n: o.append((n&127)|128); n>>=7
    return bytes(o[::-1])
class Song:
    def __init__(s,bpm,seed=1): s.b=60/bpm; s.st={}; s.r=np.random.RandomState(seed); s.au=[]
    def note(s,stem,pr,t,p,d,v=90,orn=None,ch=0,hum=.008):
        p=nn(p) if isinstance(p,str) else p; s.st.setdefault(stem,{'pr':pr,'ch':ch,'n':[]})['n'].append((max(0,t*s.b+s.r.randn()*hum),p,d*s.b,int(np.clip(v+s.r.randn()*5,1,127)),orn))
    def line(s,stem,pr,t,txt,v=90,tr=0,orn=None,leg=.96,**k): # "A4:1.5 G4:.5 -:1"
        for w in txt.split():
            if w=='|': continue
            p,_,d=w.partition(':'); d=float(d or 1)
            if p!='-':
                for q in p.split('+'): s.note(stem,pr,t,nn(q)+tr,d*leg,v,orn,**k)
            t+=d
        return t
    def audio(s,t,x,g=1.0,pan=0): s.au.append((t*s.b,x,g,pan))
    def mix(s,L,gains,rev=.22,seed=3,revlen=1.9,drum=1.0):
        n=int((L+.2)*SR); jobs=[]
        for k,S in s.st.items():
            T=480; tk=lambda sec:int(round(sec/(60/120)*T)); ev=[(0,bytes([0xB0|S['ch'],91,0])),(0,bytes([0xB0|S['ch'],93,0]))]
            if S['ch']!=9: ev.insert(0,(0,bytes([0xC0,S['pr']])))
            for (t,p,d,v,o) in S['n']:
                c=S['ch']; ev.append((tk(t),bytes([0x90|c,p,v]))); ev.append((tk(t+d),bytes([0x80|c,p,0])))
                if o: # slide into the note, then a slow shake on long ones
                    for i in range(9): u=i/8; b=-o*(1-u)**2; ev.append((tk(t+u*.085),bend(c,b)))
                    if d>.42:
                        for i in range(int((d-.22)/.022)): q=t+.22+i*.022; a=min(1,(i*.022)/.25)*.28; ev.append((tk(q),bend(c,a*np.sin(2*np.pi*5.6*(i*.022)))))
                    ev.append((tk(t+d),bend(c,0)))
            ev.sort(key=lambda e:(e[0],0 if e[1][0]&0xF0==0x80 else 1)); out=b''; lt=0
            for t,b in ev: out+=var(t-lt)+b; lt=t
            out+=var(T)+b'\xff\x2f\x00'; mid=b'MThd'+struct.pack('>IHHH',6,0,1,T)+b'MTrk'+struct.pack('>I',len(out)+7)+b'\x00\xff\x51\x03'+struct.pack('>I',500000)[1:]+out
            f=tempfile.mktemp(suffix='.mid',dir='mus'); open(f,'wb').write(mid); w=f[:-4]+'.wav'; jobs.append((k,f,w,subprocess.Popen(['fluidsynth','-ni','-q','-R','0','-C','0','-g','0.5','-r',str(SR),'-F',w,'/usr/share/sounds/sf2/FluidR3_GM.sf2',f],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)))
        dry=np.zeros((n,2)); wet=np.zeros((n,2)); lev={}
        for k,f,w,p in jobs:
            p.wait(); x=rd(w)[:n]; os.remove(f); os.remove(w); g=gains.get(k,(0,0,.3)); g=g+(0,.3)[len(g)-1:] if len(g)<3 else g; e=np.sqrt((x**2).mean(1)); a=np.sqrt((x[e>1e-4]**2).mean()) if (e>1e-4).any() else 1; x=x/a*10**((-22+g[0])/20); pan=g[1]; x=x*np.array([np.cos((pan+1)*np.pi/4),np.sin((pan+1)*np.pi/4)])*1.414; lev[k]=round(20*np.log10(a),1)
            if 'bass' not in k: x=filt(x,90,'hp')
            if k in ('brass','tpt','lead','horn'): x=sosfilt(butter(2,{'brass':3200,'tpt':3800,'lead':4200,'horn':2600}[k],'lp',fs=SR,output='sos'),x,axis=0)*1.15; x=np.tanh(x*1.2)/1.2
            dry[:len(x)]+=x; wet[:len(x)]+=x*g[2]
        for t,x,g,pan in s.au:
            i=int(t*SR); m=min(len(x),n-i)
            if m>0: q=x[:m]*g*drum*np.array([np.cos((pan+1)*np.pi/4),np.sin((pan+1)*np.pi/4)])*1.414; dry[i:i+m]+=q; wet[i:i+m]+=q*.25
        r=np.random.RandomState(seed); m=int(revlen*SR); ir=r.randn(m,2)*np.exp(-np.arange(m)/SR*6.9/revlen)[:,None]; ir[:int(.018*SR)]=0; ir=filt(ir,300,'hp'); ir=filt(ir,6500,'lp'); ir/=np.sqrt((ir**2).sum(0)); y=dry+rev*3.0*fftconvolve(wet,ir,axes=0)[:n]
        return y
def bend(c,semi): v=int(np.clip(8192+semi/2*8192,0,16383)); return bytes([0xE0|c,v&127,v>>7])
def master(y,lufs=-15,tail=None):
    # glue compression, gentle top, then a soft limiter
    e=np.sqrt(np.convolve((y**2).mean(1),np.ones(2205)/2205,'same')+1e-9); th=10**(-17/20); g=np.minimum(1,(th/e)**.22)*1.15; g=np.convolve(g,np.ones(1500)/1500,'same'); y=y*g[:,None]; y=y+.12*filt(y,5000,'hp',1)
    w=int(.4*SR); k=filt(y,120,'hp',1); p=np.array([(k[i:i+w]**2).mean() for i in range(0,max(1,len(k)-w),w//2)]); p=p[p>p.max()*.02]; y=y*10**((lufs-10*np.log10(p.mean()))/20); return np.tanh(y*.95)/.95*.96 if abs(y).max()>.85 else y
def wr(n,x,br=96):
    x=np.clip(x,-.98,.98); subprocess.run(['ffmpeg','-y','-v','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-c:a','libmp3lame','-b:a',f'{br}k','snd/'+n+'.mp3'],input=x.astype(np.float32).tobytes(),check=True); print(n,round(len(x)/SR,2),'s',os.path.getsize('snd/'+n+'.mp3')//1024,'KB','peak',round(abs(x).max(),2),'rms',round(20*np.log10(np.sqrt((x**2).mean())),1))
# ---------------------------------------------------------------- real dhol tasha, cut into single hits and beats
def cut(f,a,d,pk=.8,fo=.06,h=45):
    x=filt(rd(f,a-.03,a+d+.05),h,'hp'); e=abs(x).mean(1); i=int(np.argmax(e>e.max()*.25)); i=max(0,i-60); x=x[i:i+int(d*SR)]; m=int(fo*SR); x[-m:]*=np.linspace(1,0,m)[:,None]; return x/abs(x).max()*pk
D='fs/712286.mp3'
BELL=[cut(D,t,.95,.5,.3) for t in (.11,1.15,2.15,3.11)]
TASHA=[cut(D,t,d,.7) for t,d in ((113.74,.26),(114.04,.14),(114.19,.14),(114.34,.12),(114.47,.13),(114.61,.2))]
def boom(f0=128,f1=58,d=.5,g=.9,seed=0): # the deep head of the dhol, modelled: falling pitch, skin slap, short ring
    t=np.arange(int(d*SR))/SR; f=f1+(f0-f1)*np.exp(-t/.035); x=np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t/.17)+.35*np.sin(2*np.pi*np.cumsum(f*1.59)/SR)*np.exp(-t/.08); n=np.random.RandomState(seed).randn(len(t)); x+=.35*filt(n,[180,1400],'bp')*np.exp(-t/.018); return np.stack([x,x],1)*g/abs(x).max()
BOOM=[boom(seed=i,f1=58+i) for i in range(3)]
def onset(x,lo=60,hi=220):
    b=filt(x,[lo,hi],'bp').mean(1); h=filt(x,1500,'hp').mean(1); H=441; E=lambda s:np.array([np.sqrt((s[i:i+882]**2).mean()) for i in range(0,len(s)-882,H)]); a,b=E(b),E(h); o=np.maximum(0,np.diff(a/a.mean(),prepend=0))+np.maximum(0,np.diff(b/b.mean(),prepend=0)); return o
def groove(a,b,bpm): # a live passage, beat by beat on to an even grid
    x=filt(rd(D,a,b),45,'hp'); o=onset(x); per=None; best=0; 
    for p in np.arange(48,62,.1):
        for ph in np.arange(0,p,1.5):
            i=(ph+np.arange(int((len(o)-ph)/p))*p).astype(int); s=o[i].mean()
            if s>best: best=s; per=p; p0=ph
    B=[p0]
    while B[-1]+per+6<len(o): c=B[-1]+per; w=np.arange(int(c-4),int(c+5)); k=w[np.argmax(o[w]*np.exp(-((w-c)/3)**2))]; B.append(.6*k+.4*c)
    return x,[q*441/SR for q in B],60/(per*.01)
def onGrid(x,B,i,n,beat): # n beats starting with beat i
    L=int((n*beat+.25)*SR); y=np.zeros((L,2)); f=int(.012*SR)
    for k in range(n):
        s=int(B[i+k]*SR)-f; e=int(B[i+k+1]*SR); g=x[max(0,s):e+f].copy(); want=int(beat*SR)+2*f
        if len(g)>want: g=g[:want]
        g[:f]*=np.linspace(0,1,f)[:,None]; g[-f:]*=np.linspace(1,0,f)[:,None]; o=int(k*beat*SR)-f; o0=max(0,-o); y[max(0,o):max(0,o)+len(g)-o0]+=g[o0:]
    return y
