import sys; sys.path.insert(0,'.'); from mlib import *
# ---------- "Under Lights": title theme, 112 bpm, key of D, raag Desh colours over a stadium brass anthem
BP=112; s=Song(BP,4); bt=60/BP; gx,gB,_=groove(54,71,BP); G=[onGrid(gx,gB,i,4,bt) for i in range(0,28,4)]
def dhol(bar,n,g=.8,pat=(0,1,2,3,4,5,6,3)):
    for i in range(n): s.audio((bar+i)*4,G[pat[i%8]%len(G)],g); s.audio((bar+i)*4,BOOM[0],.55); s.audio((bar+i)*4+2.5,BOOM[1],.32)
def fill(bar,g=.55):
    for i,(t,k) in enumerate([(2,0),(2.5,1),(2.75,2),(3,0),(3.25,3),(3.5,4),(3.75,5)]): s.audio(bar*4+t,TASHA[k],g*(.7+.06*i),(-.3,.3)[i%2])
    s.audio(bar*4+3,BOOM[2],.5); s.audio(bar*4+3.5,BOOM[2],.6)
def crash(bar,v=100): s.note('kit',0,bar*4,49,3,v,ch=9); s.audio(bar*4,BELL[bar%4],.35,.2)
def hands(bar,n,v=78):
    for b in range(n):
        for t in (1,3): 
            for j in range(3): s.note('hands',0,(bar+b)*4+t+.012*j,39,.2,v-10*j,ch=9)
        for t in range(8): s.note('shake',0,(bar+b)*4+t*.5,70,.2,58+22*(t%2),ch=9)
def bass(bar,roots,v=92):
    for i,r in enumerate(roots):
        b=(bar+i)*4; rs=r.split('/'); a=rs[0]; c=rs[-1]
        for t,d,p,o in ((0,1.2,a,0),(1.5,.45,a,12),(2,.9,c,0),(3,.4,c,0),(3.5,.4,c,12)): s.note('bass',33,b+t,nn(p)+o,d,v)
def pad(bar,ch,v=70,pr=48,stem='str'):
    for i,c in enumerate(ch):
        cs=c.split('/')
        for k,q in enumerate(cs):
            for p in q.split('+'): s.note(stem,pr,(bar+i)*4+k*4/len(cs),p,4/len(cs)*1.02,v)
A1="A4:1.5 G4:.5 F#4:.5 G4:.5 E4:1 | D4:.5 E4:.5 G4:1 A4:2 | D5:1.5 C5:.5 B4:.5 A4:.5 G4:1 | F#4:.5 G4:.5 E4:1 D4:2"
A2="A4:1 B4:.5 C#5:.5 D5:1 E5:1 | D5:.5 C5:.5 B4:.5 A4:.5 G4:1 A4:1 | B4:.5 C5:.5 A4:.5 G4:.5 F#4:.5 G4:.5 E4:1 | F#4:.5 E4:.5 C#4:.5 E4:.5 D4:2"
CA=['D4+F#4+A4','G3+B3+D4/A3+C#4+E4','B3+D4+F#4/G3+B3+D4','E4+G4/F#3+A3+D4']; RA=['D2','G2/A2','B1/G2','E2/D2']; RB=['D2','G2','G2/A2','A2/D2']; CB=['D4+F#4+A4','G3+B3+D4','G3+B3+E4/A3+C#4+E4','A3+C#4+E4/D4+F#4+A4']
riff="D5:.25 D5:.25 E5:.25 D5:.25 C5:.5 A4:.25 B4:.25 C5:.25 B4:.25 A4:.25 G4:.25 A4:.5 F#4:.25 G4:.25"; riff2="D5:.25 A4:.25 D5:.25 E5:.25 F#5:.5 E5:.25 D5:.25 C5:.25 B4:.25 A4:.25 G4:.25 F#4:.25 E4:.25 D4:.5"
# 0-3 intro: drums walk in, plucked riff, a far horn call
dhol(0,4,.62); s.line('horn',60,0,"D3+A3:3 E3:1 | G3+D4:4 | A3+E4:3 G3:1 | A3+E4:4",70)
for b in (2,3): s.line('sitar',104,b*4,riff if b==2 else riff2,88,orn=.5)
fill(3)
# 4-11 theme on shehnai with strings
crash(4); dhol(4,8,.72); bass(4,RA+RB); pad(4,CA+CB,62); s.line('lead',111,16,A1,92,orn=2); s.line('lead',111,32,A2,94,orn=2)
for b in (5,7,9): s.line('sitar',104,b*4+2,"A4:.25 B4:.25 C5:.25 D5:.25 E5:.25 D5:.25 C5:.25 A4:.25",70,orn=.5)
fill(11)
# 12-19 full brass answers, whole ground claps
crash(12,112); dhol(12,8,.9); hands(12,8); bass(12,RA+RB,100); pad(12,CA+CB,74)
for tr,v in ((0,98),(-12,86)): s.line('brass',61,48,A1,v,tr=tr); s.line('brass',61,64,A2,v,tr=tr)
s.line('tpt',56,48,A1,86,tr=0); s.line('tpt',56,64,A2,92,tr=0)
for b in range(12,20,2): s.line('choir',52,b*4,"D4+A4+D5:3.6",66)
for b in (13,15,17): s.line('hit',48,b*4+2,"A5:.25 G5:.25 F#5:.25 E5:.25 D5:.5 -:.5",84)
fill(19,.7)
# 20-27 anthem: long notes that a crowd could sing
crash(20,110); dhol(20,8,.8,(2,3,2,3,4,5,6,1)); bass(20,['B1','G1','D2','A1','B1','G1','E2/A1','D2'],98); pad(20,['B3+D4+F#4','G3+B3+D4','A3+D4+F#4','A3+C#4+E4','B3+D4+F#4','G3+B3+D4','G3+B3+E4/A3+C#4+E4','A3+D4+F#4'],74)
AN="F#5:3 D5:1 | D5:2 E5:1 D5:1 | F#5:3 A5:1 | E5:4 | F#5:2 G5:1 F#5:1 | D5:2 B4:2 | E5:1 D5:1 C#5:1 E5:1 | D5:4"
s.line('hstr',48,80,AN,92); s.line('choir',52,80,AN,80,tr=-12); s.line('horn',60,80,AN,86,tr=-12)
for b in range(20,28): s.line('sitar',104,b*4,"D5:.25 A4:.25 F#4:.25 A4:.25 "*2+"E5:.25 B4:.25 G4:.25 B4:.25 "*2,58)
fill(27,.7)
# 28-31 drop: drums and hands alone, plucked answer
s.audio(112,BELL[1],.5); dhol(28,4,1.0,(4,5,6,3)); hands(28,4,88); s.line('sitar',104,116,riff,94,orn=.5); s.line('sitar',104,124,riff2,96,orn=.5); s.line('hit',48,116+12,"D4:.5 E4:.5 F#4:.5 G4:.5 A4:.5 B4:.5 C#5:.5 D5:.5",70); fill(31,.8)
# 32-39 last time, everything
crash(32,118); crash(36,104); dhol(32,8,.95); hands(32,8,84); bass(32,RA+RB,104); pad(32,CA+CB,78)
for tr,v in ((0,104),(-12,92)): s.line('brass',61,128,A1,v,tr=tr); s.line('brass',61,144,A2,v,tr=tr)
s.line('lead',111,128,A1,84,tr=12,orn=2); s.line('tpt',56,144,A2,94)
s.line('hstr',48,128,"D5:4 | G5:2 E5:2 | F#5:2 D5:2 | E5:2 D5:2 | F#5:4 | G5:4 | E5:2 C#5:2 | E5:2 D5:2",80)
for b in range(32,40): s.line('choir',52,b*4,"D4+A4:3.6",64)
fill(39,.6)
L=160*bt; y=s.mix(L+3,{'bass':(3,0,.05),'str':(-2,-.15,.5),'hstr':(-1,.2,.55),'lead':(0,-.1,.4),'sitar':(-3,.35,.35),'brass':(-1,.1,.45),'tpt':(-4,-.25,.4),'horn':(-3,-.3,.6),'choir':(-5,0,.7),'hands':(-5,0,.5),'shake':(-15,.3,.1),'kit':(-9,0,.4),'hit':(-3,.25,.5)},.2,drum=.75)
y=master(y,-17); n=int((L+2.6)*SR); y=y[:n]; y[-int(1.2*SR):]*=np.linspace(1,0,int(1.2*SR))[:,None]; wr('m_theme',y,96); print('loop',L)
json.dump({'m_theme':L},open('L_theme.json','w'))
