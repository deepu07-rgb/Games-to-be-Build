import sys; sys.path.insert(0,'.'); from mlib import *
OUT={}
# ---------- "Team Room": calmer menu piece, 92 bpm, santoor and bansuri over hand drums
s=Song(92,8); bt=60/92
def tab(bar,n):
    for b in range(n):
        for t,k,v in ((0,'b',.5),(.75,'t',.35),(1,'t',.5),(1.5,'b',.3),(2,'t',.45),(2.5,'b',.45),(3,'t',.55),(3.5,'t',.3),(3.75,'t',.25)): s.audio((bar+b)*4+t,BOOM[b%3] if k=='b' else TASHA[(int(t*4)+b)%6],v*(.55 if k=='b' else .35),-.15 if k=='b' else .2)
ch=['A3+D4+F#4','G3+B3+D4','E3+G3+B3','A3+C#4+E4']*2+['B3+D4+F#4','G3+B3+D4','A3+D4+F#4','A3+C#4+E4']*2; ro=['D2','G1','E2','A1']*2+['B1','G1','D2','A1']*2
for i,(c,r) in enumerate(zip(ch,ro)):
    for p in c.split('+'): s.note('pad',48,i*4,p,4.1,56)
    s.note('bass',32,i*4,r,1.6,84); s.note('bass',32,i*4+2.5,nn(r)+12,.5,70); s.note('bass',32,i*4+3,r,.9,76)
    a=[nn(p)+12 for p in c.split('+')]; 
    for j,k in enumerate((0,1,2,1,3,2,1,2)): s.note('sant',15,i*4+j*.5,a[k%3]+(12 if k==3 else 0),.5,64+8*(j%2==0))
tab(0,16)
M="D5:1.5 E5:.5 F#5:2 | E5:.5 D5:.5 B4:1 D5:2 | G5:1 F#5:.5 E5:.5 D5:1 B4:1 | C#5:1 E5:1 A4:2 |"; M2="F#5:1 A5:1 B5:1 A5:1 | G5:.5 F#5:.5 D5:1 E5:2 | F#5:1.5 E5:.5 D5:1 C5:.5 B4:.5 | A4:1 C#5:1 D5:2 |"
s.line('flute',77 if 0 else 73,16,M,80,orn=1); s.line('flute',73,32,M2,84,orn=1); s.line('sitar',104,48,M2,74,tr=-12,orn=1)
L=64*bt; y=s.mix(L+3,{'pad':(-5,0,.6),'bass':(2,0,.05),'sant':(-5,.3,.5),'flute':(0,-.1,.6),'sitar':(-3,.2,.4)},.26,drum=.9); y=master(y,-17); y=y[:int((L+2.6)*SR)]; y[-int(1.2*SR):]*=np.linspace(1,0,int(1.2*SR))[:,None]; wr('m_room',y,88); OUT['m_room']=L
# ---------- "Down to the Wire": plays under a close finish, 100 bpm, builds without ever resolving
s=Song(100,5); bt=.6
for b in range(8):
    r=['D2','D2','Bb1','C2'][b//2]
    for j in range(8): s.note('ost',48,b*4+j*.5,nn(r)+(12 if j in (0,3,6) else 24 if j==7 else 12),.35,76+12*(j in (0,3,6)))
    for j in range(16): s.note('tick',0,b*4+j*.25,70,.1,40+20*(j%4==0),ch=9)
    for t,v in ((0,1),(.5,.55),(2,.9),(2.5,.5)): s.audio(b*4+t,BOOM[b%3],.55*v)
    s.note('low',43,b*4,r,4,80); s.note('drone',20,b*4,nn(r)+24,4.1,44)
    if b%2: s.audio(b*4+3,TASHA[1],.3); s.audio(b*4+3.5,TASHA[3],.35); s.audio(b*4+3.75,TASHA[2],.3)
s.line('trem',44,0,"A4:8 Bb4:8 A4:4 G4:4 F4:4 E4:4",56); s.line('lead',111,16,"D5:1 Eb5:1 D5:2 | C5:1 D5:3 | A4:4 | -:4",52,orn=2)
L=32*bt; y=s.mix(L+3,{'ost':(1,0,.3),'tick':(-17,.2,.1),'low':(1,0,.2),'drone':(-9,0,.4),'trem':(-4,.1,.6),'lead':(-7,-.3,.9)},.26); y=master(y,-18); y=y[:int((L+2.6)*SR)]; y[-int(1.2*SR):]*=np.linspace(1,0,int(1.2*SR))[:,None]; wr('m_wire',y,80); OUT['m_wire']=L
# ---------- third umpire: clock, low pulse, held strings
s=Song(75,6); bt=.8
for b in range(4):
    for t in range(4): s.note('tick',0,b*4+t,76 if t%2 else 77,.1,70,ch=9); s.audio(b*4+t,BOOM[0],.42 if t%2==0 else .2)
    s.note('low',43,b*4,['D2','D2','Bb1','A1'][b],4,70)
s.line('trem',44,0,"D4+A4:4 D4+Bb4:4 D4+F4+Bb4:4 C#4+E4+A4:4",60)
L=16*bt; y=s.mix(L+2.5,{'tick':(-12,.1,.4),'low':(0,0,.3),'trem':(-2,0,.6)},.3); y=master(y,-19); y=y[:int((L+2.2)*SR)]; y[-int(1*SR):]*=np.linspace(1,0,int(1*SR))[:,None]; wr('m_drs',y,64); OUT['m_drs']=L
json.dump(OUT,open('L_beds.json','w')); print(OUT)
