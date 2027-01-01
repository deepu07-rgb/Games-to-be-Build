import sys; sys.path.insert(0,'.'); from mlib import *
def run(name,bpm,f,dur,lufs=-17,br=80,drum=.95,rev=.24):
    s=Song(bpm,hash(name)%97 if 0 else sum(map(ord,name))); f(s); y=s.mix(dur,GA,rev,drum=drum); y=master(y,lufs)[:int(dur*SR)]; m=int(min(1.2,dur*.35)*SR); y[-m:]*=(np.cos(np.linspace(0,np.pi,m))*.5+.5)[:,None]; wr(name,y,br)
GA={'brass':(-.5,.1,.4),'tpt':(-3,-.2,.4),'str':(-3,0,.5),'bass':(2,0,.05),'choir':(-5,0,.7),'lead':(0,.1,.4),'sitar':(-1,-.25,.35),'kit':(-7,0,.4),'hands':(-5,0,.5),'timp':(0,0,.3),'low':(0,0,.3),'horn':(-1,-.2,.5),'flute':(-1,.1,.6)}
def boomt(s,L,g=.7): [s.audio(t,BOOM[i%3],g) for i,t in enumerate(L)]
def roll(s,t0,n,st=.25,g=.5): [s.audio(t0+i*st,TASHA[i%6],g*(.55+.45*i/n),(-.3,.3)[i%2]) for i in range(n)]
def hit(s,t,ch,root,d=2.5,v=112):
    for p in ch.split('+'): s.note('brass',61,t,p,d,v); s.note('str',48,t,nn(p)+12,d,v-20); s.note('choir',52,t,p,d,v-30)
    s.note('bass',33,t,root,d,110); s.note('timp',47,t,nn(root)+12,1.5,108); s.note('kit',0,t,49,3,100,ch=9); s.audio(t,BELL[0],.4); s.audio(t,BOOM[0],.9)
# fours: three different short flourishes
def f1(s): roll(s,0,4); s.line('tpt',56,0,"A4:.5 D5:.5 E5:.5 F#5:.5",100); s.line('brass',61,0,"D4:.5 F#4:.5 A4:.5 C#5:.5",92); hit(s,2,'D4+F#4+A4+D5','D2',1.8); boomt(s,(0,1,1.5,3,3.5),.5)
def f2(s): boomt(s,(0,.75,1.5,2,2.75,3.5),.65); roll(s,2.5,6); s.line('sitar',104,0,"D5:.25 E5:.25 F#5:.25 G5:.25 A5:.5 G5:.25 F#5:.25 E5:.5 D5:1.4",104,orn=.5); s.line('str',48,0,"D4+A4:2 C4+G4:1 D4+A4:2",92); s.line('bass',33,0,"D2:2 C2:1 D2:2",104)
def f3(s): roll(s,0,6,.25); s.line('lead',111,0,"A5:.75 G5:.25 F#5:.5 A5:1.8",98,orn=2); s.line('brass',61,0,"G3+B3+D4:1 A3+C#4+E4:.5 D4+F#4+A4:1.8",104); boomt(s,(0,1,1.5,2.5,3),.7); s.note('bass',33,0,'G1',1,108); s.note('bass',33,1.5,'D2',2,110)
# sixes: bigger, longer
def s1(s): roll(s,0,8,.25,.6); s.line('str',48,0,"D4:.25 E4:.25 F#4:.25 G4:.25 A4:.25 B4:.25 C#5:.25 D5:.25",104); hit(s,2,'D4+F#4+A4','D2',1,110); s.line('tpt',56,2,"D5:1 A4:.5 D5:.5 F#5:1 E5:.5 F#5:.5 A5:3",108); s.line('brass',61,3,"A3+D4:1 B3+D4+F#4:1 G3+B3+E4:1 D4+F#4+A4:3",106); s.line('bass',33,3,"D2:1 B1:1 A1:1 D2:3",110); boomt(s,(3,3.5,4,4.75,5,5.5,6,7,7.5,8),.75); s.note('kit',0,6,49,3,112,ch=9); s.audio(6,BELL[2],.5)
def s2(s):
    gx,gB,_=groove(54,71,128); 
    for i in range(3): s.audio(i*4,onGrid(gx,gB,8+i*4,4,60/118),.95)
    hit(s,0,'B3+D4+F#4','B1',1.8); hit(s,2,'G3+B3+D4','G1',1.8); hit(s,4,'A3+C#4+E4','A1',1.8); hit(s,6,'D4+F#4+A4','D2',4); s.line('lead',111,0,"F#5:1 D5:.5 F#5:.5 G5:1 F#5:.5 D5:.5 E5:1 C#5:.5 E5:.5 D5:3",104,orn=2)
def s3(s): boomt(s,(0,.5,1,1.25,1.5,2,2.5,3,3.25,3.5,4,5,6,7),.8); roll(s,3,4,.25,.7); s.line('sitar',104,0,"D5:.25 D5:.25 F#5:.25 A5:.25 G5:.25 F#5:.25 E5:.25 C5:.25 D5:.25 D5:.25 F#5:.25 A5:.25 B5:.25 A5:.25 G5:.25 E5:.25",106,orn=.5); s.line('brass',61,0,"D3+A3:1.5 C4+G4:.5 D4+A4:2",106); hit(s,4,'D4+F#4+A4+D5','D2',4,118)
# wicket for the home side, and against them
def w1(s): hit(s,0,'D4+A4','D2',1,120); hit(s,1.5,'F4+C5','F2',.5,112); hit(s,2,'G4+D5','G2',1,118); hit(s,3.5,'A4+E5','A2',.5,112); hit(s,4,'D4+A4+D5','D2',3.5,122); roll(s,2.5,6,.25,.6); boomt(s,(.5,1,3,4.5,5,6),.7)
def w2(s): roll(s,0,8,.125,.7); hit(s,1,'D4+F#4+A4','D2',.75,118); hit(s,2,'C4+E4+G4','C2',.75,112); hit(s,3,'D4+F#4+A4+D5','D2',4,122); s.line('lead',111,3,"D5:.5 E5:.5 F#5:.5 G5:.5 A5:2",100,orn=2); boomt(s,(1.5,2.5,3.5,4,4.5,5,6),.75)
def wa(s): s.audio(0,BOOM[0],1); s.audio(1.5,BOOM[1],.6); s.line('low',43,0,"D2:2 Bb1:2 A1:3",92); s.line('horn',60,0,"F4:1 D4:1 C4:.5 Bb3:1.5 A3:3",86); s.line('str',48,0,"D4+F4+A4:2 D4+F4+Bb4:2 C#4+E4+A4:3",66)
# between overs: small link pieces
def o1(s): s.line('sitar',104,0,"A4:.5 D5:.5 E5:.25 F#5:.25 E5:.5 D5:.5 B4:.5 A4:1.5",92,orn=.5); s.line('str',48,0,"D4+F#4:2 G3+B3:1.5 D4+A4:2",66); boomt(s,(0,1.5,2,3.5,4),.45); roll(s,1,2,.5,.3); roll(s,3,4,.25,.35)
def o2(s): s.line('tpt',56,0,"D5:.75 C5:.25 B4:.5 G4:.5 A4:1 D5:1.6",88); s.line('brass',61,0,"G3+B3:1 E3+B3:1 A3+C#4:1 D4+F#4:1.6",82); boomt(s,(0,1,1.5,2,3,3.5),.5); roll(s,2.5,4,.25,.35)
def o3(s): s.line('flute',73,0,"F#5:1 E5:.5 D5:.5 B4:1 D5:2",86,orn=1); s.line('str',48,0,"B3+D4:2 G3+B3:1 A3+D4:2",68); boomt(s,(0,1.5,2,3),.4); roll(s,3.5,2,.25,.3)
# landmarks
def fif(s): roll(s,0,8,.25,.5); s.line('brass',61,2,"D4+F#4+A4:1.5 C4+E4+G4:.5 G3+B3+D4:2 E4+G4+B4:1 A3+C#4+E4:1 D4+F#4+A4:4",104); s.line('tpt',56,2,"A4:1 B4:.5 C5:.5 D5:1.5 B4:.5 G5:1 E5:1 F#5:4",102); s.line('bass',33,2,"D2:1.5 C2:.5 G1:2 E2:1 A1:1 D2:4",104); boomt(s,(2,2.5,3.5,4,5,5.5,6,7,8,8.5,9,10,10.5),.65); s.note('kit',0,8,49,3,110,ch=9); s.audio(8,BELL[1],.5); s.line('choir',52,8,"D4+A4+D5:4",80)
def ton(s):
    gx,gB,_=groove(54,71,112); 
    for i in range(6): s.audio(2+i*4,onGrid(gx,gB,4+i*4 if i<6 else 4,4,60/112),.85)
    roll(s,0,8,.25,.6); AN="F#5:3 D5:1 | D5:2 E5:1 D5:1 | F#5:3 A5:1 | E5:4 | F#5:1 G5:1 A5:2 | D6:6"
    s.line('str',48,2,AN,104); s.line('brass',61,2,AN,98,tr=-12); s.line('choir',52,2,AN,88,tr=-12)
    for t,r,c,d in ((2,'B1','B3+D4+F#4',4),(6,'G1','G3+B3+D4',4),(10,'D2','A3+D4+F#4',4),(14,'A1','A3+C#4+E4',4),(18,'G1','G3+B3+D4',2),(20,'A1','A3+C#4+E4',2),(22,'D2','D4+F#4+A4',6)): hit(s,t,c,r,d*.9,98 if t<22 else 118)
def win(s):
    gx,gB,_=groove(54,71,112)
    for i in range(7): s.audio(i*4,onGrid(gx,gB,(i%7)*4,4,60/112),.95)
    A1="A4:1.5 G4:.5 F#4:.5 G4:.5 E4:1 | D4:.5 E4:.5 G4:1 A4:2 | D5:1.5 C5:.5 B4:.5 A4:.5 G4:1 | A4:1 C#5:1 E5:2"; A2="F#5:3 D5:1 | D5:2 E5:2 | D5:7"
    for tr,v in ((0,108),(-12,96)): s.line('brass',61,0,A1,v,tr=tr)
    s.line('tpt',56,0,A1,96); s.line('str',48,16,A2,104); s.line('choir',52,16,A2,92,tr=-12); s.line('brass',61,16,A2,100,tr=-12); s.line('lead',111,16,A2,88,orn=2)
    for t,r,c,d in ((0,'D2','D4+F#4+A4',4),(4,'G1','G3+B3+D4',2),(6,'A1','A3+C#4+E4',2),(8,'B1','B3+D4+F#4',2),(10,'G1','G3+B3+D4',2),(12,'A1','A3+C#4+E4',4),(16,'B1','B3+D4+F#4',4),(20,'G1','G3+B3+D4',2),(22,'A1','A3+C#4+E4',2),(24,'D2','D4+F#4+A4',6)): hit(s,t,c,r,d*.9,92 if t<24 else 120)
def lose(s): s.line('low',43,0,"B1:4 G1:4 E2:2 A1:2 D2:5",84); s.line('str',48,0,"B3+D4+F#4:4 G3+B3+D4:4 G3+B3+E4:2 A3+C#4+E4:2 A3+D4+F#4:5",74); s.line('horn',60,0,"F#4:2 E4:1 D4:1 | B3:3 D4:1 | E4:1 D4:1 C#4:2 | D4:5",84); s.audio(0,BOOM[0],.6); s.audio(8,BOOM[1],.5); s.audio(12,BOOM[0],.6)
def walk(s):
    gx,gB,_=groove(54,71,112)
    for i in range(4): s.audio(i*4,onGrid(gx,gB,i*4,4,60/112),.8)
    s.line('horn',60,0,"D4:2 A4:2 | G4:1 F#4:1 E4:2 | D4:2 C5:1 B4:1 | A4:4 | D5:3",100); s.line('brass',61,8,"D4+F#4:2 C4+G4:1 G3+D4:1 A3+E4:4 D4+A4:3",100); s.line('str',48,0,"D3+A3:4 G3+D4:2 A3+E4:2 D4+A4:4 C#4+A4:4 D4+A4+D5:3",80); s.line('bass',33,0,"D2:4 G1:2 A1:2 D2:2 G1:2 A1:4 D2:3",100); s.audio(8,BELL[0],.4); s.audio(16,BELL[1],.5); s.audio(16,BOOM[0],1); roll(s,14,8,.25,.6)
J=dict(m_four1=(126,f1,2.7),m_four2=(120,f2,2.9),m_four3=(124,f3,2.8),m_six1=(124,s1,5.0),m_six2=(118,s2,5.3),m_six3=(126,s3,4.3),m_wkt1=(116,w1,4.3),m_wkt2=(120,w2,4.3),m_wktA=(84,wa,5.6,-17),m_over1=(108,o1,3.8,-19),m_over2=(116,o2,3.4,-19),m_over3=(100,o3,4.0,-19),m_fifty=(120,fif,6.6),m_ton=(112,ton,15.6),m_win=(112,win,17),m_lose=(84,lose,13,-17),m_walk=(112,walk,11))
import zlib
only=sys.argv[1:]; 
for i,(k,a) in enumerate(J.items()):
    if not only or str(i%3) in only: run(k,a[0],a[1],a[2],*(a[3:] or ()))
