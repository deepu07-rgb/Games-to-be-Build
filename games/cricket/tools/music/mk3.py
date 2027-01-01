import sys; sys.path.insert(0,'.'); from mlib import *
# four crowd claps in one file, .3 s apart; two hooter calls
x=filt(rd('fs/735578.mp3'),350,'hp'); y=np.zeros((int(1.2*SR),2))
for i,t in enumerate((5.36,5.60,5.84,6.09)):
    a=int((t-.05)*SR); s=x[a:a+int(.24*SR)].copy(); s/=abs(s).max(); s[:200]*=np.linspace(0,1,200)[:,None]; s*=np.exp(-np.maximum(0,np.arange(len(s))/SR-.09)/.05)[:,None]; y[int(i*.3*SR):int(i*.3*SR)+len(s)]+=s*.8
wr('claps',y,64)
for n,a,b in (('horn1',5.9,10.6),('horn2',26.3,30.6)): 
    h=filt(filt(rd('fs/554508.mp3',a,b),200,'hp'),3200,'lp'); h/=abs(h).max()/.6; h[-2000:]*=np.linspace(1,0,2000)[:,None]; wr(n,h,48)
