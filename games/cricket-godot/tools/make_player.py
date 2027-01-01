"""Builds the player for the Godot game: body, seven faces, hair, kit and gear, plus their textures.
Needs Blender's bpy module, the data folder of github.com/makehumancommunity/mpfb2 (env MPFB) and the assets folder of
the npm package ara3d-data (env ARA). Both are CC0. Writes player_export.json and the textures to env OUT.
Then: godot --headless --path . -s tools/build_player.gd -- player_export.json"""
import numpy as np, json, gzip, os, math, time, struct, base64, sys
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageFilter, ImageDraw
D=os.environ['MPFB'].rstrip('/')+'/'; ARA=os.environ['ARA'].rstrip('/')+'/'; OUT=os.environ['OUT'].rstrip('/')+'/'; FAST=bool(os.environ.get('FAST'))
T0=time.time()
def log(*a): print(f'[{time.time()-T0:.1f}]',*a,flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
toB=lambda P:np.stack([P[:,0],-P[:,2],P[:,1]],1)
toG=lambda P:np.stack([P[:,0],P[:,2],-P[:,1]],1)
# ---------- base body ----------
V=[];F=[];FG=[];g=None;UV=[]
for l in open(D+'3dobjs/base.obj'):
    p=l.split()
    if not p: continue
    if p[0]=='v': V.append([float(x) for x in p[1:4]])
    elif p[0]=='vt': UV.append([float(x) for x in p[1:3]])
    elif p[0]=='g': g=p[1]
    elif p[0]=='f': F.append([[int(y)-1 if y else 0 for y in x.split('/')] for x in p[1:]]);FG.append(g)
V=np.array(V);UV=np.array(UV)
FV=[[c[0] for c in f] for f in F]; FT=[[c[1] for c in f] for f in F]
def app(W,n,w):
    for l in gzip.open(D+'targets/'+n+'.target.gz','rt'):
        if l[0] in '#\n': continue
        a=l.split(); W[int(a[0])]+=w*np.array([float(x) for x in a[1:4]])
GR=json.load(open(D+'mesh_metadata/basemesh_vertex_groups.json'))
def grp(n): return np.concatenate([np.arange(a,b+1) for a,b in GR[n]])
def build(eth,muscle,weight,extra=(),age='young'):
    W=V.copy()
    for k,w in eth.items(): app(W,f'macrodetails/{k}-male-{age}',w)
    for m,mw in muscle.items():
        for q,qw in weight.items(): app(W,f'macrodetails/universal-male-{age}-{m}muscle-{q}weight',mw*qw)
    for n,w in extra: app(W,n,w)
    W=W/10
    gy=W[grp('body')][:,1].min(); W[:,1]-=gy
    return W
M=[('chin/chin-jaw-drop-decr',.0)]
def opt(l):
    return [(n,w) for n,w in l if os.path.exists(D+'targets/'+n+'.target.gz')]
# an athlete's frame, which every player shares: shoulders, chest and back from sport, firm arms and stomach
def frame(sh,back,chest,arm,waist,tone): return [('torso/measure-shoulder-dist-incr',sh),('torso/torso-muscle-dorsi-incr',back),('torso/torso-muscle-pectoral-incr',chest),('torso/measure-waist-circ-decr',waist),('stomach/stomach-tone-incr',tone)]+[(f'arms/{s}-{p}-muscle-incr',arm*k) for s in 'lr' for p,k in (('upperarm-shoulder',1.3),('upperarm',1),('lowerarm',.8))]
BASE=({'average':.5,'max':.5},{'average':.85,'min':.15}) # muscle and weight: fielder, spin bowler
BUILDS=[build({'caucasian':.55,'african':.15,'asian':.30},*BASE,opt(frame(.55,.35,.30,.45,.15,.5)+[('head/head-square',.45),('chin/chin-prominent-incr',.5),('chin/chin-width-incr',.5),('chin/chin-height-incr',.3),('chin/chin-prominent-in',.0),('eyebrows/eyebrows-trans-down',.7),('eyebrows/eyebrows-trans-forward',.4),('forehead/forehead-nubian-decr',.3),('nose/nose-scale-horiz-incr',.25),('nose/nose-hump-incr',.35),('neck/neck-scale-horiz-incr',.6),('neck/neck-scale-depth-incr',.4),('head/head-age-incr',.35)])),
        build({'caucasian':.55,'african':.15,'asian':.30},{'max':.95,'average':.05},{'average':.60,'max':.40},opt(frame(.55,.55,.45,.85,0,.4)+[('neck/neck-scale-horiz-incr',.8),('neck/neck-scale-depth-incr',.5)])), # the power batter
        build({'caucasian':.45,'african':.35,'asian':.20},{'max':.9,'average':.1},{'average':.8,'min':.2},opt(frame(.55,.85,.50,.65,.45,.8)+[('neck/neck-scale-horiz-incr',.65),('neck/neck-scale-depth-incr',.4)])), # the fast bowler: wide back, narrow waist
        build({'caucasian':.6,'asian':.4},{'average':.9,'min':.1},{'average':.35,'max':.65},opt(frame(.55,0,0,0,0,0)+[('stomach/stomach-pregnant-incr',.28),('neck/neck-scale-horiz-incr',.6),('neck/neck-scale-depth-incr',.5)]),'old')] # the umpire
NBU=len(BUILDS)-1
B0=BUILDS[0]
def J(n,W=B0): return W[grp(n)].mean(0)
# ---------- faces: differences from the base body, only above the collar ----------
def both(n,w): return [(n.replace('/','/'+s+'-'),w) for s in 'lr']
FACES=[ # skin photo, ethnic mix, features
 ('sa', {'caucasian':.55,'african':.15,'asian':.30}, []),
 ('sa', {'caucasian':.75,'african':.20,'asian':.05}, [('head/head-oval',.7),('nose/nose-hump-incr',.5),('nose/nose-scale-vert-incr',.5),('nose/nose-point-down',.4),('eyes/~eye-scale-incr',.35),('chin/chin-width-decr',.4),('mouth/mouth-lowerlip-volume-incr',.5),('cheek/~cheek-volume-decr',.5)]),
 ('sa', {'caucasian':.45,'african':.30,'asian':.25}, [('head/head-round',.7),('cheek/~cheek-volume-incr',.5),('nose/nose-scale-horiz-incr',.5),('nose/nose-flaring-incr',.4),('chin/chin-height-decr',.3),('mouth/mouth-scale-horiz-incr',.35),('eyebrows/eyebrows-trans-down',.3)]),
 ('af', {'african':.95,'caucasian':.05}, [('head/head-oval',.4),('mouth/mouth-lowerlip-volume-incr',.3),('cheek/~cheek-bones-incr',.5)]),
 ('af', {'african':.80,'caucasian':.20}, [('head/head-square',.5),('chin/chin-width-incr',.4),('nose/nose-scale-vert-incr',.3),('forehead/forehead-scale-vert-incr',.3)]),
 ('eu', {'caucasian':.95,'asian':.05}, [('head/head-rectangular',.5),('chin/chin-prominent-incr',.4),('nose/nose-scale-vert-incr',.3),('cheek/~cheek-volume-decr',.4),('mouth/mouth-upperlip-volume-decr',.3)]),
 ('eu', {'caucasian':1.0}, [('head/head-oval',.5),('nose/nose-point-up',.4),('nose/nose-scale-horiz-decr',.3),('chin/chin-cleft-incr',.5),('eyes/~eye-scale-incr',.2),('head/head-scale-horiz-decr',.3)]),
 ('sa', {'caucasian':.6,'african':.10,'asian':.30}, [('head/head-age-incr',.5),('head/head-round',.4),('nose/nose-scale-horiz-incr',.35),('nose/nose-hump-incr',.3),('cheek/~cheek-volume-incr',.3)],'old'), # the two umpires
 ('sb', {'caucasian':.97,'asian':.03}, [('head/head-age-incr',.6),('head/head-rectangular',.4),('nose/nose-scale-vert-incr',.35),('cheek/~cheek-volume-decr',.3)],'old'),
]
COMMON=[('head/head-square',.25),('chin/chin-prominent-incr',.35),('chin/chin-width-incr',.25),('eyebrows/eyebrows-trans-forward',.12),('eyes/~eye-scale-incr',.28),('forehead/forehead-nubian-decr',.3),('neck/neck-scale-horiz-incr',.6),('neck/neck-scale-depth-incr',.4),('head/head-age-incr',.12),('expression/units/caucasian/mouth-corner-puller',.16),('expression/units/caucasian/eye-left-slit',.10),('expression/units/caucasian/eye-right-slit',.10)]
def feats(l):
    r=[]
    for n,w in l: r+= [(n.replace('~',s+'-'),w) for s in 'lr'] if '~' in n else [(n,w)]
    for n,w in r: assert os.path.exists(D+'targets/'+n+'.target.gz'),n
    return r
NKy=J('joint-neck')[1]
def faceDelta(eth,fe,age='young'):
    W=build(eth,*BASE,feats(COMMON+fe),age); d=W-B0
    hb=grp('body'); # bring the collar line together, then fade
    ring=hb[abs(B0[hb][:,1]-(NKy+.01))<.02]; ring=ring[abs(B0[ring][:,0])<.09]; d=d-d[ring].mean(0)
    k=np.clip((B0[:,1]-(NKy+.0))/.07,0,1); k=(k*k*(3-2*k))*(abs(B0[:,0])<.16); return d*k[:,None]
DF=[faceDelta(*f[1:]) for f in FACES]; log('faces',[float(abs(d).max().round(4)) for d in DF])
# ---------- expressions: how every face moves, mixed live in the game: blink, smile, shout, strain ----------
def expr(l):
    W=np.zeros_like(V)
    for n,w in l:
        for q in ([n.replace('~',k) for k in('left','right')] if '~' in n else [n]): app(W,'expression/units/caucasian/'+q,w)
    return W/10
EXPR=[expr(l) for l in ([('eye-~-closure',1.)],
 [('mouth-corner-puller',.95),('mouth-upward-retraction',.25),('mouth-part-later',.35),('eye-~-slit',.45),('eyebrows-~-up',.12)],
 [('mouth-open',.62),('mouth-corner-puller',.35),('mouth-upward-retraction',.3),('eyebrows-~-down',.45),('eye-~-slit',.4),('nose-compression',.3)],
 [('mouth-retraction',.55),('mouth-compression',.5),('eyebrows-~-down',.75),('eye-~-slit',.45),('nose-compression',.5)])]; NE=len(EXPR); log('expressions',[float(abs(d[grp('body')]).max().round(4)) for d in EXPR])
WJ=json.load(open(D+'rigs/standard/weights.game_engine.json'))['weights']
bones=[]; bi={}
def bone(n,par,h): bi[n]=len(bones); bones.append(dict(name=n,parent=bi.get(par,-1),head=[float(x) for x in h]))
bone('pelvis',None,J('joint-pelvis')); bone('spine1','pelvis',J('joint-spine-4')); bone('spine2','spine1',J('joint-spine-3')); bone('spine3','spine2',J('joint-spine-2'))
bone('neck','spine3',J('joint-neck')); bone('head','neck',J('joint-head'))
FING=('thumb','index','middle','ring','little')
for s in 'lr':
    bone('clav_'+s,'spine3',J(f'joint-{s}-clavicle')); bone('uarm_'+s,'clav_'+s,J(f'joint-{s}-shoulder')); bone('farm_'+s,'uarm_'+s,J(f'joint-{s}-elbow')); bone('hand_'+s,'farm_'+s,J(f'joint-{s}-hand'))
    for f,n in enumerate(FING,1):
        for k in (1,2,3): bone(f'{n}{k}_{s}',f'{n}{k-1}_{s}' if k>1 else 'hand_'+s,J(f'joint-{s}-finger-{f}-{k}'))
    bone('thigh_'+s,'pelvis',J(f'joint-{s}-upper-leg')); bone('calf_'+s,'thigh_'+s,J(f'joint-{s}-knee')); bone('foot_'+s,'calf_'+s,J(f'joint-{s}-ankle')); bone('toe_'+s,'foot_'+s,J(f'joint-{s}-foot-1'))
extra={}
for s in 'lr':
    for f in range(1,6):
        for k in range(1,5): extra[f'f{f}{k}_{s}']=J(f'joint-{s}-finger-{f}-{k}').tolist()
    extra['toeTip_'+s]=J(f'joint-{s}-toe-2-4').tolist()
extra['headTop']=J('joint-head-2').tolist(); extra['eye_l']=J('joint-l-eye').tolist()
NB=len(bones)
def mapb(n):
    if n=='Root': return 'pelvis'
    if n.startswith('spine_0'): return 'spine'+n[-1]
    if n=='neck_01': return 'neck'
    if n in('pelvis','head'): return n
    s=n[-1]
    for a,b in (('clavicle','clav'),('upperarm','uarm'),('lowerarm','farm'),('hand','hand'),('thigh','thigh'),('calf','calf'),('foot','foot'),('ball','toe')):
        if n.startswith(a): return b+'_'+s
    n,k,_=n.split('_'); return dict(pinky='little').get(n,n)+k[-1]+'_'+s # index_02_l is index2_l
BW=np.zeros((len(V),NB))
for n,l in WJ.items():
    b=bi[mapb(n)]
    for i,w in l: BW[i,b]+=w
bs=BW.sum(1); log('unweighted body verts',(bs[grp('body')]<.01).sum(),'tights',(bs[grp('helper-tights')]<.01).sum())
BW[bs>0]/=bs[bs>0][:,None]
bodyF=[i for i,g in enumerate(FG) if g=='body']
bvh=BVHTree.FromPolygons([Vector(p) for p in B0],[FV[i] for i in bodyF])
hk=np.clip((B0[:,1]-NKy)/.07,0,1); hk=(hk*hk*(3-2*hk))*(abs(B0[:,0])<.16)
DB=[(W-B0)*(1-hk[:,None]) for W in BUILDS[1:]]+DF+EXPR; NT=len(DB) # three builds, nine faces, four expressions
def nearest(P):
    """weights and build deltas for arbitrary points from nearest body face"""
    W=np.zeros((len(P),NB)); D1=np.zeros((NT,len(P),3))
    for i,p in enumerate(P):
        co,no,fi,d=bvh.find_nearest(Vector(p)); f=FV[bodyF[fi]]; q=B0[f]
        w=1/(np.linalg.norm(q-np.array(co),axis=1)+1e-4)**2; w/=w.sum()
        W[i]=w@BW[f]
        for k in range(NT): D1[k,i]=w@DB[k][f]
    return W,D1
def smooth(vals,faces,n,it):
    nb=[set() for _ in range(n)]
    for f in faces:
        for a,b in zip(f,list(f[1:])+[f[0]]): nb[a].add(b); nb[b].add(a)
    nb=[list(x) or [i] for i,x in enumerate(nb)]
    for _ in range(it): vals=.5*vals+.5*np.array([vals[x].mean(0) for x in nb])
    return vals

PARTS=dict(skin=0,lips=1,eyew=2,iris=3,pupil=4,hair=5,shirt=6,shtrim=7,trouser=8,shoe=9,sole=10,cap=11,captrim=12,helmet=13,grille=14,pad=15,padtrim=16,glove=17,glovetrim=18,gum=19,teeth=20)
NEU=(.9,.02)
mods={}
def addmod(name,P,tris,uv,part,W,D1,N=None):
    """P per (split) vertex"""
    P=np.asarray(P,float); tris=np.asarray(tris,int); uv=np.asarray(uv,float); part=np.asarray(part)
    if N is None:
        N=np.zeros_like(P); fn=np.cross(P[tris[:,1]]-P[tris[:,0]],P[tris[:,2]]-P[tris[:,0]])
        for k in range(3): np.add.at(N,tris[:,k],fn)
        # weld normals across splits
        key={};
        for i,p in enumerate(np.round(P,5)): key.setdefault(tuple(p),[]).append(i)
        for l in key.values():
            if len(l)>1: N[l]=N[l].sum(0)
        N/=np.linalg.norm(N,axis=1)[:,None]+1e-12
    mods[name]=dict(P=P,T=tris,uv=uv,part=part,W=W,D=D1,N=N); log('mod',name,len(P),'v',len(tris),'t')
def fromObj(o,partf=None):
    me=o.data; me.calc_loop_triangles(); uvl=me.uv_layers.active.data
    vs={};P=[];N=[];U=[];src=[];T=[]
    for t in me.loop_triangles:
        tt=[]
        for li in t.loops:
            vi=me.loops[li].vertex_index; u=tuple(round(x,5) for x in uvl[li].uv); pt=partf(t) if partf else 0; k=(vi,u,pt)
            if k not in vs: vs[k]=len(P); v=me.vertices[vi]; P.append(v.co[:]); N.append(v.normal[:]); U.append(u); src.append((vi,pt))
            tt.append(vs[k])
        T.append(tt)
    return toG(np.array(P)),np.array(T),np.array(U),np.array(src),toG(np.array(N))
def newobj(name,P,faces,uvs=None):
    me=bpy.data.meshes.new(name); me.from_pydata(toB(np.asarray(P)).tolist(),[],[list(map(int,f)) for f in faces])
    if uvs is not None:
        ul=me.uv_layers.new(name='UV'); ul.data.foreach_set('uv',np.asarray(uvs,float).ravel())
    me.update(); o=bpy.data.objects.new(name,me); sc.collection.objects.link(o)
    for p in me.polygons: p.use_smooth=True
    return o
def act(o):
    for x in bpy.context.selected_objects: x.select_set(False)
    bpy.context.view_layer.objects.active=o; o.select_set(True)
def applymod(o,typ,**k):
    act(o); m=o.modifiers.new('m',typ)
    for a,b in k.items(): setattr(m,a,b)
    bpy.ops.object.modifier_apply(modifier='m')
def dup(o,n):
    c=o.copy(); c.data=o.data.copy(); c.name=n; sc.collection.objects.link(c); return c
def decim(o,tris):
    n=sum(len(p.vertices)-2 for p in o.data.polygons); applymod(o,'DECIMATE',ratio=min(1,tris/n),use_collapse_triangulate=True)

# ---------- skin atlas: where each piece of the original photo goes, in pixels ----------
AW,AH=1536,1408
SPOT={'head':(1278,360,1,0,0),'hand':(737,1638,.91,768,0),'neck':(410,40,1,768,370),'armL':(0,210,1,768,745),'armR':(1205,210,1,1118,745)}
def spotUV(u,k): x0,y0,q,ox,oy=SPOT[k]; return np.array([((u[0]*2048-x0)*q+ox)/AW,1-(((1-u[1])*2048-y0)*q+oy)/AH])
def skinUV(k):
    if k=='arm': return lambda u: spotUV(u,'armL' if u[0]<.3 else 'armR')
    return lambda u: spotUV(u,k)
inm=np.asarray(Image.open(D+'textures/mpfb_inside-mouth.jpg').convert('L'))/255.
lipmask=np.asarray(Image.open(D+'textures/mpfb_lips.jpg').convert('L'))/255.
samp=lambda im,u:im[int(np.clip((1-u[1])*2048,0,2047)),int(np.clip(u[0]*2048,0,2047))]
cen=np.array([B0[f].mean(0) for f in FV]); cuv=np.array([UV[f].mean(0) for f in FT])
NK=J('joint-neck')
isHead=lambda i:cuv[i][0]>.63 and cuv[i][1]>.15 and cuv[i][1]<.83 and abs(cen[i][0])<.12
headF=[i for i in bodyF if isHead(i) and samp(inm,cuv[i])<.5]
neckF=[i for i in bodyF if not isHead(i) and cen[i][1]>NK[1]-.11 and abs(cen[i][0])<.12 and samp(inm,cuv[i])<.5 and cuv[i][1]>.8 and .2<cuv[i][0]<.56]
def armT(p,s): a,b=J(f'joint-{s}-shoulder'),J(f'joint-{s}-elbow'); d=b-a; return ((p-a)@d)/(d@d)
armF=[];handF=[]
for i in bodyF:
    c=cen[i]
    if abs(c[0])<.2 or c[1]<.8: continue
    if cuv[i][1]<.25: handF.append(i)
    elif armT(c,'l' if c[0]>0 else 'r')>.42: armF.append(i)
def patch(name,fi,uvf):
    ids=sorted({v for i in fi for v in FV[i]}); m={v:k for k,v in enumerate(ids)}
    return newobj(name,B0[ids],[[m[v] for v in FV[i]] for i in fi],[uvf(UV[t]) for i in fi for t in FT[i]])
for k,f in (('head',headF),('neck',neckF),('hand',handF),('arm',armF)):
    q=np.array([skinUV(k)(UV[t]) for i in f for t in FT[i]]); log(k,len(f),'uv',q.min(0).round(3),q.max(0).round(3)); assert q.min()>-.002 and q.max()<1.002,k
def finish(name,o,partf=None,part=None,sm=0,W=None):
    P,T,U,src,N=fromObj(o,partf); n=len(o.data.vertices); VP=toG(np.array([v.co[:] for v in o.data.vertices]))
    w,d=nearest(VP) if W is None else W
    if sm:
        fs=[list(p.vertices) for p in o.data.polygons]; w=smooth(w,fs,n,sm)
    vi=src[:,0]; pt=src[:,1] if partf else np.full(len(P),PARTS[part])
    addmod(name,P,T,U,pt,w[vi],d[:,vi],N)
head=patch('head',headF,skinUV('head')); neck=patch('neck',neckF,skinUV('neck')); arms=patch('arms',armF,skinUV('arm')); hands=patch('hands',handF,skinUV('hand'))
decim(arms,900); decim(hands,2600); decim(neck,420)
for n,o in (('head',head),('neck',neck),('arms',arms),('hands',hands)): finish(n,o,part='skin')
HV=B0[sorted({v for i in headF for v in FV[i]})]; top=HV[HV[:,1]>1.63]
HC=np.array([0,1.665,(top[:,2].min()+top[:,2].max())/2]); HR=np.array([abs(HV[(HV[:,1]>1.66)][:,0]).max(),HV[:,1].max()-1.665,(top[:,2].max()-top[:,2].min())/2]); log('head ellipsoid',HC,HR)
EY=J('joint-l-eye')[1]
# ---------- things fitted to the body by reference points: hair, brows, lashes, eyes, clothes, shoes ----------
def proxy(n):
    b=gzip.open(ARA+'proxies/'+n+'.pack').read(); h=struct.unpack('<I',b[4:8])[0]; m=json.loads(b[8:8+h]); a={}
    for q in m['arrays']: a[q['name']]=np.frombuffer(b,{'Uint32Array':'<u4','Float32Array':'<f4','Uint8Array':'u1'}[q['type']],q['length'],8+h+q['offset'])
    r=a['refs'].reshape(-1,3).astype(int); w=a['weights'].reshape(-1,3); o=a['offsets'].reshape(-1,3); sc_=m['meta']['scale']
    def fit(W,S=None): # the offsets follow the size of the body they are put on, but not an open mouth
        S=W if S is None else S; k=np.array([abs(S[q[0],i]-S[q[1],i])/q[2] for i,q in enumerate(sc_)]); return (W[r]*w[...,None]).sum(1)+o*k
    P=fit(B0); dl=np.array([fit(B0+d,B0 if i>=NT-NE else None)-P for i,d in enumerate(DB)]); ww=(BW[r]*w[...,None]).sum(1); bad=ww.sum(1)<.5; ww=np.maximum(ww,0)
    if bad.any(): ww[bad]=nearest(P[bad])[0]
    ww/=ww.sum(1)[:,None]; fs=np.cumsum(np.r_[0,a['faceSizes'].astype(int)]); fv=a['faceVerts'].astype(int); fu=a['faceUVs'].astype(int)
    F=[[int(x) for x in fv[fs[i]:fs[i+1]]] for i in range(len(fs)-1)]; FU=[[int(x) for x in fu[fs[i]:fs[i+1]]] for i in range(len(fs)-1)]
    # four-sided lists may hold triangles with a repeated corner
    F,FU=zip(*[zip(*[(v,t) for k,(v,t) in enumerate(zip(f,t_)) if v not in f[:k]]) for f,t_ in zip(F,FU)])
    return dict(P=P,D=dl,W=ww,F=[list(f) for f in F],FU=[list(f) for f in FU],UV=a['uvs'].reshape(-1,2),n=n)
def put(name,q,uvf,part,keep=None,move=None,tris=None,sm=0,rigid=None):
    f=[i for i in range(len(q['F'])) if len(q['F'][i])>2 and (keep is None or keep(q['P'][q['F'][i]].mean(0),q['UV'][q['FU'][i]].mean(0)))]
    ids=sorted({v for i in f for v in q['F'][i]}); m={v:k for k,v in enumerate(ids)}; P=q['P'][ids]
    o=newobj(name,P if move is None else move(P),[[m[v] for v in q['F'][i]] for i in f],[uvf(q['UV'][t]) for i in f for t in q['FU'][i]])
    W=q['W'][ids].copy()
    if rigid: W[:]=0; W[:,bi[rigid]]=1
    if tris: decim(o,tris); finish(name,o,part=part,sm=sm)
    else: finish(name,o,part=part,sm=sm,W=(W,q['D'][:,ids]))
    return o
quad=lambda x,y,s=.5:(lambda u:np.array([x+u[0]*s,1-(y+(1-u[1])*s)]))
hbv=BVHTree.FromPolygons([Vector(p) for p in B0],[FV[i] for i in headF])
def sleek(q,k): # cut closer: every lock keeps its place, at a share of its height above the scalp, and lies flat where the hair begins
    for i,p in enumerate(q['P']):
        a=math.degrees(math.atan2(abs(p[0]),p[2]-HC[2])); hl=EY+np.interp(a,[0,25,42,55,68,80,92,105,125,180],[.060,.061,.058,.044,.028,-.008,.006,-.006,-.036,-.068]); e=np.clip((p[1]-hl)/.034,0,1); kk=k*(.22+.78*e)
        co,no,fi,d=hbv.find_nearest(Vector(p)); co=np.array(co); out=(p-co)@np.array(no)>0
        if out and d>.003: q['P'][i]=co+(p-co)*(.003+(d-.003)*kk)/d
    return q
hp={k:sleek(proxy('hair_'+k),.62) for k in('short01','short04')}
HQ={'short01':quad(0,0),'short04':quad(0,.5)}
SHELL={'short01':lambda c,u:u[0]<.70,'short04':lambda c,u:u[1]>.385} # only the soft-edged shells: the loose clumps on top read as tiles
for i,(k,q) in enumerate(hp.items()): put('hair%d'%i,q,HQ[k],'hair',keep=SHELL[k],rigid='head'); log('shell',k,len(mods['hair%d'%i]['T']))
def brow(q): # fuller, and level instead of drawn down in the middle
    x=abs(q['P'][:,0]); y=q['P'][:,1]; t=np.clip((x-.012)/.045,0,1); c=np.polyval(np.polyfit(t,y,2),t); q['P'][:,1]=c+(y-c)*1.45+.0032*(1-t)-.0012*t; q['P'][:,2]+=.0006; return q
for i,b in enumerate(('001','008','010')): put('brow%d'%i,brow(proxy('eyebrows_eyebrow'+b)),quad(.5+.125*(i%2),.5+.125*(i//2),.125),'hair',rigid='head')
# more cuts: tousled, curly, down to the collar, tied back. 'tail' is what still shows under a cap or a helmet
for i,(k,x,y) in enumerate((('short02',.5,0),('afro01',.75,0),('short03',.5,.25),('ponytail01',.75,.25))):
    q=sleek(proxy('hair_'+k),(.62,.72,.68,.66)[i]); uf=quad(x,y,.25); put('hair%d'%(i+2),q,uf,'hair',rigid='head'); log('hair',k,mods['hair%d'%(i+2)]['T'].shape,q['P'].min(0).round(3),q['P'].max(0).round(3))
    if i>1: put('tail%d'%(i-2),q,uf,'hair',keep=lambda c,u:c[1]<EY+.012 and c[2]<HC[2]+.012,rigid='head')
    if k=='short03': del mods['hair4'] # its fringe hangs over one eye: the collar-length cut is the full one with this at the back
put('lashes',proxy('eyelashes_eyelashes01'),quad(.5,.75,.25),'pupil',rigid='head')
put('eyes',proxy('eyes_low-poly'),lambda u:np.array([(768+u[0]*370)/AW,1-(1002+(1-u[1])*370)/AH]),'eyew',rigid='head')
mouthF=[i for i in bodyF if cen[i][1]>NK[1] and samp(inm,cuv[i])>=.5]; log("mouth faces",len(mouthF),cen[mouthF].min(0) if mouthF else 0,cen[mouthF].max(0) if mouthF else 0); o=patch('mouth',mouthF,lambda u:np.array(u)); [setattr(v.co,'x',math.copysign(min(abs(v.co.x),.021+max(0,abs(v.co.x)-.021)*.25),v.co.x)) for v in o.data.vertices]; finish('mouth',o,part='gum') # inside the mouth, seen when it opens
put('teeth',proxy('teeth_teeth_base'),lambda u:np.array(u),'teeth',tris=900)
m=mods['teeth']; pa=list(range(len(m['P']))) # the upper row stays still and the lower row moves with the jaw in one piece
def root(i):
    while pa[i]!=i: pa[i]=pa[pa[i]]; i=pa[i]
    return i
kp={}
for i,q in enumerate(m['P']): j=kp.setdefault(tuple(np.round(q,5)),i); pa[root(i)]=root(j)
for t in m['T']: pa[root(t[1])]=root(t[0]); pa[root(t[2])]=root(t[0])
rt=np.array([root(i) for i in range(len(pa))]); rows=sorted([(m['P'][rt==c][:,1].mean(),(rt==c).sum(),c) for c in set(rt)]); ymid=(rows[0][0]+rows[-1][0])/2; log('teeth rows',len(rows),[(round(float(a),4),int(b)) for a,b,_ in rows][:6],ymid)
for c in set(rt):
    k=rt==c; low=m['P'][k][:,1].mean()<ymid
    for e in range(NT-NE,NT): D1=m['D'][e]; D1[k]=D1[k].mean(0) if low else 0
m=mods['teeth']; m['T']=[t for t in m['T'] if m['P'][list(t)][:,1].mean()>=ymid] # only the upper row: with both, an open mouth looks like a gum shield
m['T']=np.array(m['T']); m['P'][:,1]-=.0085; m['P'][:,2]-=.001
m=mods['eyes'] # round normals
for s in(1,-1):
    k=m['P'][:,0]*s>0; c=(m['P'][k].min(0)+m['P'][k].max(0))/2; d=m['P'][k]-c; m['N'][k]=d/np.linalg.norm(d,axis=1)[:,None]
def fine(name,q,keep,part,tris):
    """like put, but rounder: subdivided, then thinned where it is flat"""
    o=put(name,q,same,part,keep=keep,sm=2); applymod(o,'SUBSURF',levels=1); decim(o,tris)
    T=[];own=[]
    for f in q['F']:
        for k in range(1,len(f)-1): T.append([f[0],f[k],f[k+1]])
    bv=BVHTree.FromPolygons([Vector(p) for p in q['P']],T); VP=toG(np.array([v.co[:] for v in o.data.vertices])); W=np.zeros((len(VP),NB)); dl=np.zeros((NT,len(VP),3))
    for i,p in enumerate(VP):
        co,no,fi,d=bv.find_nearest(Vector(p)); t=T[fi]; A=q['P'][t]; w=np.linalg.lstsq(np.c_[A,np.ones(3)].T,np.r_[np.array(co),1],rcond=None)[0]; w=np.clip(w,0,1); w/=w.sum(); W[i]=w@q['W'][t]; dl[:,i]=np.einsum('k,nkj->nj',w,q['D'][:,t])
    finish(name,o,part=part,sm=3,W=(W,dl)); return o
suit=proxy('outfit_male_casualsuit06'); same=lambda u:np.array(u)
isShirt=lambda c,u:u[1]>.575
shirt=fine('shirt',suit,isShirt,'shirt',4600); trous=fine('trousers',suit,lambda c,u:not isShirt(c,u),'trouser',3000)
shoeUV=quad(.75,.75,.25); foot=put('shoes',proxy('shoes_shoes02'),shoeUV,'shoe',tris=1800)
log('shirt',mods['shirt']['P'].min(0),mods['shirt']['P'].max(0),'trousers',mods['trousers']['P'].min(0),mods['trousers']['P'].max(0))
# ---------- gear ----------
def grid(P,cl=False):
    r,c=len(P),len(P[0]); v=np.array(P).reshape(-1,3); t=[]
    for i in range(r-1):
        for j in range(c if cl else c-1):
            a=i*c+j;b=i*c+(j+1)%c; t+=[[a,b,b+c],[a,b+c,a+c]]
    return v,t
def facing(v,t,c=None,up=False):
    """turn the triangles so that the sheet faces away from c, or upward"""
    v=np.asarray(v,float); t=np.asarray(t,int); n=np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]]); m=v[t].mean(1)
    k=n[:,1].sum() if up else (n*(m-c)).sum(); return v,(t if k>=0 else t[:,::-1])
class Gear:
    def __init__(s): s.P=[];s.T=[];s.pt=[];s.W=[]
    def add(s,v,t,part,w):
        b=len(s.P); s.P+=[list(x) for x in v]; s.T+=[[a+b for a in q] for q in t]; s.pt+=[PARTS[part]]*len(v)
        for k in range(len(v)):
            ww=np.zeros(NB)
            for n,x in (w(v[k]) if callable(w) else w).items(): ww[bi[n]]+=x
            s.W.append(ww)
    def done(s,name,delta=True):
        P=np.array(s.P); _,d=nearest(P)
        addmod(name,P,s.T,[NEU]*len(P),s.pt,np.array(s.W),d if delta else d*0)
    def headDelta(s,name):
        P=np.array(s.P); hb=HV; ids=sorted({v for i in headF for v in FV[i] if B0[v][1]>1.64}); 
        d=np.zeros((NT,len(P),3))
        for k in range(NT):
            A=np.c_[B0[ids],np.ones(len(ids))]; X,*_=np.linalg.lstsq(A,DB[k][ids],rcond=None); d[k]=np.c_[P,np.ones(len(P))]@X
        addmod(name,P,s.T,[NEU]*len(P),s.pt,np.array(s.W),d)
def tube(path,r,seg=6,up=(0,1,0),caps=True):
    path=np.array(path,float); n=len(path); rows=[]
    for i in range(n):
        d=path[min(i+1,n-1)]-path[max(i-1,0)]; d/=np.linalg.norm(d)+1e-9; a=np.cross(d,up); 
        if np.linalg.norm(a)<.1: a=np.cross(d,(1,0,0))
        a/=np.linalg.norm(a); b=np.cross(a,d); rr=r if np.isscalar(r) else r[i]
        rows.append([path[i]+rr*(math.cos(t)*a+math.sin(t)*b) for t in np.arange(seg)/seg*2*math.pi])
    v,t=grid(rows,True)
    if caps:
        for e in(0,n-1):
            for j in range(1,seg-1): t.append([e*seg,e*seg+j,e*seg+j+1] if e else [0,j+1,j])
    return v,t

# a folded collar for Test clothing and umpires, standing on the neck
def neckR(a,y):
    k=B0[grp('body')]; m=k[(abs(k[:,1]-y)<.014)&(abs(k[:,0])<.10)&(abs(k[:,2]-NK[2])<.10)]; an=np.arctan2(m[:,0],m[:,2]-NK[2]); dd=np.abs((an-a+np.pi)%(2*np.pi)-np.pi); i=np.argsort(dd)[:5]; return np.hypot(m[i,0],m[i,2]-NK[2]).mean()
shP=mods['shirt']['P']
def shR(a,y):
    m=shP[(abs(shP[:,1]-y)<.03)&(abs(shP[:,0])<.16)]; an=np.arctan2(m[:,0],m[:,2]-NK[2]); dd=np.abs((an-a+np.pi)%(2*np.pi)-np.pi); i=np.argsort(dd)[:5]; return np.hypot(m[i,0],m[i,2]-NK[2]).max()
G_=Gear(); rows=[[] for _ in range(6)]; nc=33
for j in range(nc):
    a=math.radians(7)+(j/(nc-1))*(2*math.pi-math.radians(14)); aw=(a+math.pi)%(2*math.pi)-math.pi; fr=max(0,1-abs(aw)/1.1); ty=NK[1]+.020-.055*fr**1.3
    r0=neckR(aw,ty)+.006; r1=neckR(aw,ty-.03)+.012
    for k,(r,y) in enumerate([(r1,ty-.035),(r0,ty-.004),(r0+.003,ty),(r0+.007,ty-.003),(r1+.010,ty-.026-.006*fr),(r1+.016,ty-.046-.020*fr)]): rows[k].append([math.sin(aw)*r,y,NK[2]+math.cos(aw)*r])
v,t=facing(*grid(rows),np.array([0,NK[1]-.03,NK[2]])); v,t=np.asarray(v),t; G_.add(v,t,'shtrim',lambda p:{'spine3':.7,'neck':.3}); G_.done('collar')
# cap / hat / helmet
def dome(R,ybot,nphi=24,nr=7,C=HC):
    rows=[]
    for i in range(nr+1):
        row=[]
        for j in range(nphi):
            ph=2*math.pi*j/nphi; yb=ybot(ph); f=i/nr
            y=C[1]+R[1]-(C[1]+R[1]-yb)*(math.sin(f*math.pi/2)**1.6 if False else (1-math.cos(f*math.pi/2))) if i else C[1]+R[1]
            q=np.clip((y-C[1])/R[1],-1,1); rr=math.sqrt(max(0,1-q*q)) if y>C[1] else 1-.25*((C[1]-y)/R[1])**2
            row.append([C[0]+R[0]*rr*math.sin(ph),y,C[2]+R[2]*rr*math.cos(ph)])
        rows.append(row)
    return grid(rows,True),rows[-1]
Rcap=HR+np.array([.013,.022,.013])
capy=lambda ph:1.672+.018*math.cos(ph)-.012
def peak(ybot,R,ln,wid,drop,n=13,m=4,C=HC):
    rows=[]
    for i in range(m+1):
        row=[]
        for j in range(n):
            u=-1+2*j/(n-1); ph=u*math.radians(wid); y0=ybot(ph); q=(y0-C[1])/R[1]; rr=math.sqrt(max(0,1-q*q)) if y0>C[1] else 1
            e=ln*math.sqrt(max(0,1-u*u*.92))*i/m
            row.append([C[0]+R[0]*rr*math.sin(ph)*(1+e*1.2),y0+.004-drop*(i/m)**1.3-abs(u)**2*.018*(i/m),C[2]+R[2]*rr*math.cos(ph)+e])
        rows.append(row)
    return grid(rows)
# a fitted cap: six panels with seams, a steep front, and a curved peak
Rc=HR+np.array([.008,.015,.010]); rim=lambda ph:1.648+.006*math.cos(ph)
g=Gear(); (v,t),e=dome(Rc,rim,48,10)
def steep(p): # fill out the front panels, which stand up before they fold back
    f=max(0,(p[2]-HC[2])/Rc[2]); h=max(0,(p[1]-1.66)/(Rc[1]+HC[1]-1.66)); k=f*math.sin(min(h,1)*math.pi)**.8; return np.array([p[0]*(1+.05*k),p[1]+.004*k,p[2]+.005*k])
v=np.array([steep(p) for p in v])
ph=np.arctan2(v[:,0],v[:,2]-HC[2]); seam=np.exp(-((np.abs((ph/(math.pi/3)+.5)%1-.5)*math.pi/3)/.05)**2); o_=(v-HC)/np.linalg.norm(v-HC,axis=1)[:,None]; v=v-o_*(seam*.0016)[:,None]
v,t=facing(v,t,HC); g.add(v,t,'cap',{'head':1})
rows=[[[HC[0]+(p[0]-HC[0])*k,p[1]+dy,HC[2]+(p[2]-HC[2])*k] for p in e] for k,dy in((1.004,.022),(1.010,.020),(1.010,.001),(.985,0),(.96,.012))]; v,t=facing(*grid(rows,True),HC); g.add(v,t,'cap',{'head':1})
for th,part in((0,'captrim'),(-.0035,'captrim')):
    rows=[]
    for i in range(7):
        f=i/6; row=[]
        for j in range(21):
            u=-1+2*j/20; a=u*math.radians(62); x0=Rc[0]*1.008*math.sin(a); z0=HC[2]+Rc[2]*1.008*math.cos(a); ln=.074*(1-abs(u)**2.6)**.62
            row.append([x0*(1+.10*f*(1-abs(u))),rim(a)+.005+th-.007*f*f-.026*(x0/.07)**2*f**.7*(1-abs(u)**5),z0+ln*f])
        rows.append(row)
    v,t=facing(*grid(rows),up=True); g.add(v,t if th==0 else t[:,::-1],part,{'head':1})
    if th==0: top_=rows[-1]
    else: v,t=grid([top_,rows[-1]]); g.add(v,t,part,{'head':1})
v,t=tube([[0,HC[1]+Rc[1]-.002,HC[2]],[0,HC[1]+Rc[1]+.003,HC[2]]],.006,8); g.add(v,t,'cap',{'head':1}); g.headDelta('cap')
g=Gear(); Rh=Rcap+[.004,.006,.004]; (v,t),e=dome(Rh,capy); v,t=facing(v,t,HC); g.add(v,t,'cap',{'head':1})
rows=[]
for k in range(5):
    f=k/4; rows.append([[HC[0]+(p[0]-HC[0])*(1+f*.62),p[1]-.004-.030*f**1.5+.006*math.sin(3*2*math.pi*j/24)*f,HC[2]+(p[2]-HC[2])*(1+f*.62)] for j,p in enumerate(e)])
v,t=facing(*grid(rows,True),up=True); g.add(v,t,'cap',{'head':1})
rows=[[[HC[0]+(p[0]-HC[0])*1.012,p[1]+dy,HC[2]+(p[2]-HC[2])*1.012] for p in e] for dy in(.018,-.002)]; v,t=facing(*grid(rows,True),HC); g.add(v,t,'captrim',{'head':1}); g.headDelta('hat')
Rm=HR+np.array([.026,.030,.030]); 
def hy(ph):
    a=abs((ph+math.pi)%(2*math.pi)-math.pi); return float(np.interp(math.degrees(a),[0,45,58,72,100,125,180],[1.668,1.664,1.640,1.592,1.585,1.60,1.598]))
g=Gear(); (v,t),e=dome(Rm,hy,36,10); v,t=facing(v,t,HC); g.add(v,t,'helmet',{'head':1})
rows=[[[HC[0]+(p[0]-HC[0])*k,p[1]+dy,HC[2]+(p[2]-HC[2])*k] for p in e] for k,dy in((1,0),(1.012,.003),(1.012,-.004),(.93,-.003),(.90,.03))]; v,t=facing(*grid(rows,True),HC); g.add(v,t,'captrim',{'head':1})
v,t=facing(*peak(hy,Rm,.058,50,.012),up=True); g.add(v,t,'helmet',{'head':1})
fz=HV[:,2].max()
def bar(y,out,wd,n=11):
    pts=[]
    for j in range(n):
        a=math.radians(-wd+2*wd*j/(n-1)); pts.append([ (Rm[0]+.004)*math.sin(a)*1.02, y+.012*(1-math.cos(a)), HC[2]+(Rm[2]+out)*math.cos(a)])
    return pts
for y,o_ in((1.625,.040),(1.592,.046),(1.560,.046),(1.530,.040)): v,t=tube(bar(y,o_,82 if y>1.55 else 70),.0032,5); g.add(v,t,'grille',{'head':1})
for x in(-.035,.035): v,t=tube([[x,1.662,HC[2]+Rm[2]+.020],[x,1.625,HC[2]+Rm[2]+.036],[x*1.0,1.575,HC[2]+Rm[2]+.041],[x*.9,1.528,HC[2]+Rm[2]+.034]],.0032,5); g.add(v,t,'grille',{'head':1})
v,t=tube([[0,1.70,HC[2]+Rm[2]-.002],[0,1.70,HC[2]+Rm[2]+.0005]],.02,14,up=(0,1,0)); g.add(v,t,'captrim',{'head':1}); g.headDelta('helmet')
# pads
ss_=lambda a,b,v:(lambda t:t*t*(3-2*t))(min(max((v-a)/(b-a),0),1))
def pads(name,ytop,thick,wd):
    g=Gear(); nph=57; ny=18
    for s,sg in(('l',1),('r',-1)):
        A=J(f'joint-{s}-ankle');K=J(f'joint-{s}-knee'); w_={'calf_'+s:1}
        def ctr(y): t=(y-A[1])/(K[1]-A[1]); return np.array([A[0]+(K[0]-A[0])*t,0,A[2]+(K[2]-A[2])*min(t,1)-.004])
        out=[];inn=[]
        for i in range(ny+1):
            ro=[];ri=[]
            for j in range(nph):
                u=-1+2*j/(nph-1); y0=.062+.030*(1-u*u); y1=ytop-.045*abs(u)**2.5; y=y0+(y1-y0)*i/ny; c=ctr(y); k=y-K[1]; a=u*math.radians(97)
                wx=wd*(1+.07*math.exp(-(k/.07)**2)-.10*ss_(.05,.16,k)); dz=.086+.010*math.exp(-(k/.08)**2)
                front=1-ss_(.60,.74,abs(u)); cane=abs(math.sin((u/.68+1)*math.pi*3.5))**.55*front
                roll=abs(math.sin((k+.075)/.150*math.pi*3))**.5 if -.075<k<.075 else 0
                bulge=.0095*cane*(1-ss_(-.083,-.072,k)*(1-ss_(.072,.083,k)))+.014*roll*(1-.6*abs(u)**3)+.006*(abs(u)>.72)
                th=thick*(1-.45*abs(u)**4)*(.45+.55*ss_(0,.05,y-y0))*(.45+.55*ss_(0,.03,y1-y)); fw=max(0,k)*.16+.035*(1-ss_(.06,.16,y))*math.cos(a)
                n=np.array([math.sin(a)*dz,0,math.cos(a)*wx]); n/=np.linalg.norm(n); q=c+[math.sin(a)*wx,y,math.cos(a)*dz+fw]; ri.append(q); ro.append(q+n*(th+bulge))
            out.append(ro);inn.append(ri)
        v,t=grid(out); g.add(v,t,'pad',w_)
        ring=lambda q:[q[i][0] for i in range(ny+1)]+list(q[ny][1:])+[q[i][-1] for i in range(ny-1,-1,-1)]+list(q[0][::-1][1:-1])
        v,t=grid([ring(inn),ring(out)],True); g.add(v,t,'padtrim',w_)
        v,t=grid([r[::-1][::4] for r in inn[::3]]); g.add(v,t,'sole',w_)
        for y in((.17,.31,.44) if ytop>.6 else (.17,.34)):
            c=ctr(y); rows=[[c+[math.sin(a)*(wd-.016),y+dy,math.cos(a)*.074] for a in np.radians(np.linspace(84,276,15))] for dy in(-.016,.016)]
            v,t=grid(rows); g.add(v,t,'padtrim',w_)
    g.done(name)
pads('padsBat',.655,.017,.088); pads('padsKeep',.560,.014,.086)
# gloves
def gloves(name,infl,tris,rolls,cuff):
    o=patch(name,handF,skinUV('hand')); me=o.data
    applymod(o,'SMOOTH',factor=.5,iterations=2 if rolls else 6)
    co=np.array([v.co[:] for v in me.vertices]); no=np.array([v.normal[:] for v in me.vertices]); co=co+no*infl; me.vertices.foreach_set('co',co.ravel()); me.update()
    decim(o,tris); P,T,U,src,N=fromObj(o); VP=toG(np.array([v.co[:] for v in o.data.vertices])); w,d=nearest(VP)
    # mix gear
    g=Gear()
    for s in 'lr':
        H=J(f'joint-{s}-hand'); kI=J(f'joint-{s}-finger-2-1'); kP=J(f'joint-{s}-finger-5-1'); mid=J(f'joint-{s}-finger-3-1'); fd=mid-H; fd/=np.linalg.norm(fd); ac=kI-kP
        dn=np.cross(fd,ac); dn/=np.linalg.norm(dn); tip=J(f'joint-{s}-finger-3-4'); 
        if dn@(tip-mid)>0: dn=-dn   # curled fingers point to palm side
        extra['dorsal_'+s]=dn.tolist()
        if rolls:
            for f in(2,3,4,5):
                for k in(1,2,3):
                    a,b=J(f'joint-{s}-finger-{f}-{k}'),J(f'joint-{s}-finger-{f}-{k+1}'); dd=b-a; a2=a+dd*.12+dn*(.010+infl*.6);b2=a+dd*.88+dn*(.010+infl*.6)
                    v,t=tube([a2-dd*.03,a2,b2,b2+dd*.03],[.004,.0095,.0095,.004],7,up=dn); g.add(v,t,'glove',{f'{FING[f-1]}{k}_{s}':1})
            for f in(2,3,4,5):
                a=J(f'joint-{s}-finger-{f}-1'); b=H*.45+a*.55; a2=a+dn*(.012+infl*.6);b2=b+dn*(.014+infl*.6); v,t=tube([b2,b2*.9+a2*.1,b2*.1+a2*.9,a2],[.005,.011,.011,.005],7,up=dn); g.add(v,t,'glove',{'hand_'+s:1})
            a,b=J(f'joint-{s}-finger-1-2'),J(f'joint-{s}-finger-1-4'); v,t=tube([a+dn*.012,a*.8+b*.2+dn*.012,b+dn*.012],[.005,.011,.006],7,up=dn); g.add(v,t,'glove',{'thumb2_'+s:.6,'thumb3_'+s:.4})
        else:
            a,b,c=J(f'joint-{s}-finger-1-4'),J(f'joint-{s}-finger-2-3'),(J(f'joint-{s}-finger-1-1')+kI)/2; v=[a,b,c,(a+b)/2*.7+c*.3]; web={tuple(np.round(a,5)):{'thumb3_'+s:1},tuple(np.round(b,5)):{'index2_'+s:1},tuple(np.round(c,5)):{'hand_'+s:1}}; g.add(v,[[0,3,2],[3,1,2]],'glovetrim',lambda p:web.get(tuple(np.round(p,5)),{'hand_'+s:.4,'thumb2_'+s:.3,'index1_'+s:.3}))
        E_=J(f'joint-{s}-elbow'); ax=(E_-H)/np.linalg.norm(E_-H); rows=[]; a1=np.cross(ax,dn);a1/=np.linalg.norm(a1)
        for tt,r in((-.012,.034),(.0,.038),(cuff*.5,.041),(cuff,.044),(cuff,.038)): rows.append([H+ax*tt+r*(math.cos(q)*a1*1.02+math.sin(q)*dn*.86) for q in np.arange(14)/14*2*math.pi])
        v,t=grid(rows,True); t=[q[::-1] for q in t]; g.add(v,t,'glovetrim',lambda p:{'hand_'+s:.75,'farm_'+s:.25})
    n=len(P); GP=np.array(g.P); _,gd=nearest(GP)
    addmod(name,np.r_[P,GP],np.r_[T,np.array(g.T)+n],np.r_[np.tile(NEU,(n,1)),np.tile(NEU,(len(GP),1))],np.r_[np.full(n,PARTS['glove']),g.pt],np.r_[w[src[:,0]],np.array(g.W)],np.concatenate([d[:,src[:,0]],gd],1))
    bpy.data.objects.remove(o)
gloves('glovesBat',.0055,1300,True,.055); gloves('glovesKeep',.012,1300,False,.075)

# ---------- simple versions for players far away ----------
def lo(name,o,tris,part,sm=0):
    q=dup(o,'lo_'+name); decim(q,tris); finish('lo_'+name,q,part=part,sm=sm); bpy.data.objects.remove(q)
lo('head',head,800,'skin'); lo('neck',neck,60,'skin'); lo('arms',arms,160,'skin'); lo('hands',hands,260,'skin'); lo('shirt',shirt,800,'shirt',2); lo('trousers',trous,640,'trouser',2); lo('shoes',foot,160,'shoe')
# hair as one closed shell for the distance: the part of the head above the hair line, a little larger
sf=[i for i in headF if cen[i][1]>EY+np.interp(math.degrees(math.atan2(abs(cen[i][0]),cen[i][2]-HC[2])),[0,42,68,80,105,125,180],[.072,.070,.042,.020,.005,-.028,-.060])]
q=patch('lo_hair',sf,lambda u:np.array([.1,.1]))
for v in q.data.vertices: v.co=v.co+v.normal*.011
decim(q,220); finish('lo_hair',q,part='hair')
# beards with length: the skin of the jaw again, standing off it and hanging from the chin, covered in strands
lp=np.array([B0[FV[i]].mean(0) for i in headF if samp(lipmask,cuv[i])>.5]); LY=lp.mean(0)[1]; LZ=lp.mean(0)[2]
for nb,(thick_,drop) in enumerate(((.011,.018),(.019,.062))):
    def bt(p): a=math.degrees(math.atan2(abs(p[0]),p[2]-HC[2]+.02)); return float(np.interp(a,[0,14,30,48,62,80],[LY-.010,LY-.010,LY-.006,LY+.006,LY+.030,LY+.060])),a
    hf=[i for i in headF if (lambda c:(lambda t,a:c[1]<t+.006 and a<88)(*bt(c)))(B0[FV[i]].mean(0))]; ids=sorted({v for i in hf for v in FV[i]}); mp={v:k for k,v in enumerate(ids)}; P0=B0[ids]
    nn=np.zeros_like(P0)
    for i in hf:
        t=[mp[v] for v in FV[i]]; n_=np.cross(P0[t[1]]-P0[t[0]],P0[t[2]]-P0[t[0]]); nn[t]+=n_/(np.linalg.norm(n_)+1e-9)
    nn/=np.linalg.norm(nn,axis=1)[:,None]+1e-9; Q=[]
    for p,n_ in zip(P0,nn):
        t,a=bt(p); k=float(np.clip((t-p[1])/.022,0,1)); k=k*k*(3-2*k)*float(np.clip((88-a)/22,0,1)); under=float(np.clip((LY-.028-p[1])/.030,0,1)); fr=float(np.clip((62-a)/50,0,1))*float(np.clip((p[2]-HC[2]-.02)/.05,0,1))
        Q.append(p+n_*(thick_*k-.0025)+np.array([0,-drop*under*fr,.010*under*fr]))
    Q=np.array(Q); yb,yt=Q[:,1].min(),LY+.06
    uvs=[[.75+.25*(.5+float(np.clip(math.atan2(Q[mp[v]][0],Q[mp[v]][2]-HC[2]+.03)/1.7,-1,1))*.48),1-(.5+.25*(.02+.95*(yt-Q[mp[v]][1])/(yt-yb)))] for i in hf for v in FV[i]]
    o=newobj('beard%d'%nb,Q,[[mp[v] for v in FV[i]] for i in hf],uvs); applymod(o,'SUBSURF',levels=1); decim(o,900); finish('beard%d'%nb,o,part='hair')
# ---------- how much open sky each point sees, and how far it is from an open edge ----------
def tree(names):
    P=[];T=[];b=0
    for n in names: m=mods[n]; P.append(m['P']); T.append(m['T']+b); b+=len(m['P'])
    return BVHTree.FromPolygons([Vector(p) for p in np.concatenate(P)],[list(map(int,t)) for t in np.concatenate(T)])
BODY=['head','neck','arms','hands','shirt','trousers','shoes']
rs=np.random.RandomState(4); RAYS=rs.normal(size=(20 if FAST else 56,3)); RAYS/=np.linalg.norm(RAYS,axis=1)[:,None]
def occlusion(m,bv,far=.22):
    out=np.ones(len(m['P'])); memo={}
    for i,(p,n) in enumerate(zip(m['P'],m['N'])):
        k=tuple(np.round(np.r_[p,n*.3],3))
        if k not in memo:
            o=Vector(p+n*.004); a=0;tot=0
            for r in RAYS:
                c=r@n
                if c<0: r=-r; c=-c
                tot+=c; h=bv.ray_cast(o,Vector(r),far)
                if h[0] is not None: a+=c*(1-(h[3]/far))**.7
            memo[k]=1-a/max(tot,1e-6)
        out[i]=memo[k]
    return out
trees={}
for n,m in mods.items():
    with_=tuple(BODY+([n] if n not in BODY and not n.startswith('lo_') else []))
    if n.startswith('gloves'): with_=tuple(x for x in with_ if x!='hands')
    if with_ not in trees: trees[with_]=tree(with_)
    m['ao']=occlusion(m,trees[with_],.10 if n.startswith(('hair','tail','beard','gloves','pads','eyes','brow','lash')) else .22)
for n in('collar',): mods[n]['ao']=np.maximum(mods[n]['ao'],.72)
for n in('collar','cap','padsBat','shirt','hat'): m=mods[n]; log('outward',n,float(((m['P']-m['P'].mean(0))*m['N']*[1,0,1]).sum(1).mean().round(4)))
log('occlusion')
def edge(m,cut=.10):
    key={}; ids=np.array([key.setdefault(tuple(np.round(p,5)),len(key)) for p in m['P']]); cnt={}
    for t in ids[m['T']]:
        for a,b in((0,1),(1,2),(2,0)): e=tuple(sorted((t[a],t[b]))); cnt[e]=cnt.get(e,0)+1
    pos=np.zeros((len(key),3)); pos[ids]=m['P']; seg=[(pos[a],pos[b]) for (a,b),c in cnt.items() if c==1]; A=np.array([s[0] for s in seg]); B=np.array([s[1] for s in seg])
    d=np.full(len(pos),9.)
    for i,p in enumerate(pos):
        ab=B-A; t=np.clip(((p-A)*ab).sum(1)/((ab*ab).sum(1)+1e-12),0,1); d[i]=np.linalg.norm(p-A-ab*t[:,None],axis=1).min()
    return np.clip(d[ids]/cut,0,1)
for n,m in mods.items(): m['edge']=edge(m) if n in('shirt','trousers','lo_shirt','lo_trousers') else np.ones(len(m['P']))
# ---------- textures ----------
def lin(a): a=np.asarray(a,np.float32)/255.; return np.where(a<.04045,a/12.92,((a+.055)/1.055)**2.4)
def srgb(a): a=np.clip(a,0,1); return (np.where(a<.0031308,a*12.92,1.055*a**(1/2.4)-.055)*255+.5).astype(np.uint8)
def blur(a,r):
    """gaussian blur, edges mirrored"""
    a=np.asarray(a,np.float32); n=int(3*r+1); k=np.exp(-.5*(np.arange(-n,n+1)/r)**2); k/=k.sum()
    for ax in(0,1):
        q=np.pad(a,[(n,n) if i==ax else (0,0) for i in(0,1)],'reflect'); L=q.shape[ax]; f=np.fft.rfft(k,L); f=f[:,None] if ax==0 else f[None]
        q=np.fft.irfft(np.fft.rfft(q,axis=ax)*f,L,axis=ax); a=np.take(q,np.arange(2*n,2*n+a.shape[ax]),axis=ax).astype(np.float32)
    return a
def save(a,n,q=90): Image.fromarray(a).save(OUT+n+'.webp',quality=q,method=6,exact=True) if a.shape[-1]==4 else Image.fromarray(a).save(OUT+n+'.webp',quality=q,method=6)
def atlas(src,fill):
    o=np.empty((AH,AW)+src.shape[2:],src.dtype); o[:]=fill; im=Image.fromarray(src)
    for k,(x0,y0,q,ox,oy) in SPOT.items():
        w,h={'head':(768,1396),'hand':(840,397),'neck':(737,372),'armL':(345,255),'armR':(343,255)}[k]; r=im.crop((x0,y0,min(x0+w,2048),y0+h)).resize((int((min(x0+w,2048)-x0)*q),int(h*q)),Image.LANCZOS); a=np.asarray(r); a=a[:AH-oy,:AW-ox]; o[oy:oy+a.shape[0],ox:ox+a.shape[1]]=a
    return o
FACEBOX=(slice(900,1160),slice(1640,1960)) # cheeks, nose and mouth in the photo
eyes=[Image.open(ARA+'textures/eyes_'+k+'.png').convert('RGBA').resize((370,370),Image.LANCZOS) for k in('darkbrown','blue')]
for name,f in (('sa','middleage_asian_male'),('sb','middleage_caucasian_male'),('af','young_african_male'),('ag','middleage_african_male'),('eu','young_caucasian_male')):
    im=np.asarray(Image.open(ARA+'textures/skin_'+f+'.jpg').convert('RGB')).copy(); im[1530:,1985:]=im[1500,2030] # the maker's mark in the corner
    L=lin(im); mean=np.median(L[FACEBOX].reshape(-1,3),0); log('photo',name,mean.round(3)); Y=L@[.3,.6,.1]; y0=mean@[.3,.6,.1]; r=(Y/y0)[...,None]; ch=(L/mean)/np.maximum(r,1e-3); ch=np.clip(ch,.25,4)**(.55 if y0<.2 else .85); r=np.where(r>1.25,1.25+.55*np.tanh((r-1.25)/.8),r); v=r*ch*.35
    for k,(x0,y0,w,h) in {'neck':(560,120,400,150),'armL':(60,270,220,100),'armR':(1260,270,220,100),'hand':(900,1780,500,120)}.items(): # bring body and face to the same tone
        X,Y,_,_,_=SPOT[k]; bw,bh={'hand':(840,410)}.get(k,(760 if k=='neck' else 345,372 if k=='neck' else 255)); q=v[Y:Y+bh,X:X+bw]; q*=1+.85*(.325/np.median(v[y0:y0+h,x0:x0+w].reshape(-1,3),0)-1)
    a=srgb(v); a=atlas(a,np.median(a[FACEBOX].reshape(-1,3),0).astype(np.uint8))
    for i,e in enumerate(eyes): bg=Image.new('RGBA',e.size,(200,190,182,255)); bg.alpha_composite(e); a[1002:1372,768+i*380:1138+i*380]=np.asarray(bg.convert('RGB'))
    save(a,'skin_'+name,91)
# where hair grows, drawn hair by hair over the head photo; and pores, creases and lips as a surface
pos=np.zeros((AH,768,3),np.float32); cov=np.zeros((AH,768),bool)
for i in headF:
    vs=FV[i]; us=np.array([skinUV('head')(UV[t]) for t in FT[i]])*[AW,AH]; us[:,1]=AH-us[:,1]
    for k in range(1,len(vs)-1):
        tri=[0,k,k+1]; u=us[tri]; p=B0[[vs[t] for t in tri]]; x0,y0=np.floor(u.min(0)).astype(int)-1; x1,y1=np.ceil(u.max(0)).astype(int)+1
        X,Y=np.meshgrid(np.arange(max(x0,0),min(x1,768)),np.arange(max(y0,0),min(y1,AH)))
        d=(u[1,1]-u[2,1])*(u[0,0]-u[2,0])+(u[2,0]-u[1,0])*(u[0,1]-u[2,1])
        if X.size==0 or abs(d)<1e-9: continue
        a=((u[1,1]-u[2,1])*(X+.5-u[2,0])+(u[2,0]-u[1,0])*(Y+.5-u[2,1]))/d; b=((u[2,1]-u[0,1])*(X+.5-u[2,0])+(u[0,0]-u[2,0])*(Y+.5-u[2,1]))/d; c=1-a-b; m=(a>-.03)&(b>-.03)&(c>-.03)
        pos[Y[m],X[m]]=a[m][:,None]*p[0]+b[m][:,None]*p[1]+c[m][:,None]*p[2]; cov[Y[m],X[m]]=True
x=np.abs(pos[...,0]); y=pos[...,1]; zf=pos[...,2]; ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
lipy=np.array([B0[FV[i]].mean(0) for i in headF if samp(lipmask,cuv[i])>.5]); LC=lipy.mean(0); log('lips',LC,lipy.min(0),lipy.max(0))
lip=np.exp(-((y-LC[1])/.0125)**4)*ss(.033,.024,x)*(zf>LC[2]-.05)*cov
ang=np.degrees(np.arctan2(x,zf-HC[2]+.02)); chin=HV[(HV[:,2]>.09)][:,1].min()
beardTop=np.interp(ang.ravel(),[0,14,30,48,62,80],[LC[1]+.022,LC[1]+.019,LC[1]+.002,LC[1]+.020,LC[1]+.055,LC[1]+.080]).reshape(x.shape)
n1=blur(rs.rand(*x.shape),9); n1=(n1-n1.mean())/n1.std()
beard=ss(-.001,.011,beardTop-y+.0015*n1)*ss(chin-.050,chin-.018,y)*ss(98,76,ang)*(1-np.clip(lip*1.3,0,1))*cov
beard*=1-.45*np.exp(-((y-(LC[1]-.017))/.004)**2)*(x>.009)*(x<.022)
a_=np.degrees(np.arctan2(x,zf-HC[2])); hl=EY+np.interp(a_.ravel(),[0,25,42,55,68,80,92,105,125,180],[.057,.059,.057,.044,.029,-.008,.008,-.004,-.034,-.066]).reshape(x.shape)
scalp=ss(-.009,.014,y-hl+.0015*n1)*cov
def strokes(dens,n,ln,seed):
    r=np.random.RandomState(seed); im=Image.new('L',(768*2,AH*2)); d=ImageDraw.Draw(im); Y,X=np.nonzero(dens>.02); i=r.randint(0,len(X),n); i=i[r.rand(n)<dens[Y[i],X[i]]]
    for a,b in zip(X[i],Y[i]):
        l=r.uniform(.5,1)*ln*2; an=r.normal(0,.35)+ (b-700)/700*.25; px,py=a*2+r.rand(),b*2+r.rand(); c=int(r.uniform(150,255)); d.line([(px,py),(px+l*.5*math.cos(an),py+l*.5*math.sin(an)),(px+l*math.cos(an*1.5),py+l*math.sin(an*1.5))],fill=c,width=2)
    return np.asarray(im.resize((768,AH),Image.LANCZOS))/255.
bst=strokes(beard,90000,8,1); beardM=np.clip(beard*(.30+.9*bst),0,1)
ph=np.asarray(Image.open(ARA+'textures/skin_middleage_caucasian_male.jpg').convert('L')).astype(np.float32); ph[1530:,1985:]=ph[1500,2030]
hgt=(ph-blur(ph,7)); hgt=np.clip(hgt,-14,10)*(1.0); hgt=atlas(hgt,0.); hgt[1000:,768:]=0
gy,gx=np.gradient(blur(hgt,.6)); k=.045; nx,ny=-gx*k,gy*k; nl=np.sqrt(nx*nx+ny*ny+1); m4=np.zeros((AH,AW,4),np.uint8); m4[...,0]=np.clip(nx/nl*127.5+127.5,0,255); m4[...,1]=np.clip(ny/nl*127.5+127.5,0,255)
m4[:,:768,2]=(beardM*255).astype(np.uint8); m4[:,:768,3]=(np.clip(1-.5*scalp-.5*(lip>.5)*0,0,1)*255).astype(np.uint8); m4[:,768:,3]=255
save(m4,'skin_mask',90); log('skin')
# clothes: folds (x, y) and the shade inside them
nm=np.asarray(Image.open(ARA+'textures/outfit_male_casualsuit06_normal.jpg').convert('RGB')).astype(np.float32)/127.5-1; A=2048
p_=-nm[...,0]/np.maximum(nm[...,2],.2); q_=nm[...,1]/np.maximum(nm[...,2],.2) # slopes to the right and down
fx=np.fft.fftfreq(A)[None,:]*2*np.pi; fy=np.fft.fftfreq(A)[:,None]*2*np.pi; den=fx*fx+fy*fy; den[0,0]=1
H=np.real(np.fft.ifft2((-1j*fx*np.fft.fft2(p_)-1j*fy*np.fft.fft2(q_))/den)); cav=sum(w*(H-blur(H,r)) for r,w in((6,.5),(18,.35),(45,.2))); log('fold height',H.std(),cav.std())
cav=np.clip(.62+cav/cav.std()*.16,0,1); cl=np.stack([np.clip(nm[...,0]*127.5+127.5,0,255),np.clip(nm[...,1]*127.5+127.5,0,255),cav*255],-1).astype(np.uint8); 
def soft(im,r): return np.asarray(Image.fromarray(im).filter(ImageFilter.GaussianBlur(r)))
wk=np.zeros((A,A),np.uint8); wk[878:,:1565]=255; wk=soft(wk,3)[...,None]/255.; cl=(cl*(1-wk)+soft(cl,11)*wk).astype(np.uint8); cl[1900:,1620:]=cl[1500,1800] # cricket trousers: the folds stay, the pockets and stitching of the source go
save(cl,'cloth',90)
# hair strands, brows, lashes and a white shoe in one sheet; grey, coloured in the game
bits=np.zeros((2048,2048,4),np.uint8); bits[...,:3]=110
def sheet(f,x,y,s,flat=None,gain=.42):
    im=Image.open(ARA+'textures/'+f).convert('RGBA'); a=np.asarray(im).astype(np.float32); al=a[...,3]/255; g=lin(a[...,:3]).mean(-1); on=al>.5; mu=g[on].mean(); v=np.where(al>.03,g/mu,1)*gain; v=np.where(al>.3,v,gain)
    if flat: v[:]=flat
    if f.startswith('hair'): al=al.copy(); al[2048-90:,:330]=0; al[2048-90:,2048-330:]=0; al[:60,:330]=0 if 'afro' in f else al[:60,:330]; al[:60,1700:]=0 if 'pony' in f else al[:60,1700:]
    o=np.dstack([srgb(v)]*3+[(al*255).astype(np.uint8)]); bits[y:y+s,x:x+s]=np.asarray(Image.fromarray(o).resize((s,s),Image.LANCZOS))
sheet('hair_short01.png',0,0,1024); sheet('hair_short04.png',0,1024,1024); sheet('hair_short02.png',1024,0,512); sheet('hair_afro01.png',1536,0,512); sheet('hair_short03.png',1024,512,512); sheet('hair_ponytail01.png',1536,512,512)
def whiskers(seed=5): # strands hanging down, thinning to loose tips
    r=np.random.RandomState(seed); z=1024; g=Image.new('L',(z,z),0); al=Image.new('L',(z,z),0); dg,da=ImageDraw.Draw(g),ImageDraw.Draw(al); da.rectangle([0,0,z,int(z*.62)],fill=255); dg.rectangle([0,0,z,z],fill=70)
    for i in range(9000):
        x=r.rand()*z; y=r.rand()**.8*z*.86-40; l=r.uniform(90,260); ph=r.rand()*6; am=r.uniform(2,11); y1=min(y+l,z*r.uniform(.80,.985)); pts=[(x+am*math.sin(ph+k*.9)+r.normal(0,1),y+(y1-y)*k/7) for k in range(8)]; c=int(np.clip(r.normal(108,42),22,235)); w=int(r.choice([2,3,3])); dg.line(pts,fill=c,width=w); da.line(pts,fill=255,width=w)
    v=np.asarray(g.resize((512,512),Image.LANCZOS)).astype(np.float32)/255; a=np.asarray(al.resize((512,512),Image.LANCZOS)); v=np.clip(.42*v/v.mean(),0,1); return np.dstack([srgb(v)]*3+[a]).astype(np.uint8)
bits[1024:1536,1536:2048]=whiskers()
for i,b in enumerate(('001','008','010')): sheet(f'eyebrows_eyebrow{b}.png',1024+256*(i%2),1024+256*(i//2),256,.3)
sheet('eyelashes_eyelashes01.png',1024,1536,512,.3)
g=lin(Image.open(ARA+'textures/outfit_shoes02.jpg').convert('RGB')).mean(-1); gb=blur(g,40)+.012; v=np.clip(.62+.30*np.clip(g/gb-1,-1,1.6),.06,.95); o=np.dstack([srgb(v)]*3+[np.full(v.shape,255,np.uint8)]); bits[1536:,1536:]=np.asarray(Image.fromarray(o).resize((512,512),Image.LANCZOS))
save(bits,'bits',90)
# a small repeating piece of sports knit
n=256; yy,xx=np.mgrid[0:n,0:n]/n; c=32; h=np.zeros((n,n))
for oy in(0,.5): h=np.maximum(h,np.exp(-((((xx*c+oy)%1-.5)/.30)**2+(((yy*c*.5+oy)%1-.5)/.42)**2)*1.6))
h=(h-h.min())/(h.max()-h.min()); gx=(np.roll(h,-1,1)-np.roll(h,1,1))*.9; gy=(np.roll(h,-1,0)-np.roll(h,1,0))*.9; nl=np.sqrt(gx*gx+gy*gy+1); save(np.stack([-gx/nl*127.5+127.5,gy/nl*127.5+127.5,h*255],-1).astype(np.uint8),'knit',92); log('textures')
# ---------- write ----------
b64=lambda a,t:base64.b64encode(np.ascontiguousarray(a,t).tobytes()).decode()
def tangents(m):
    P,T,U=m['P'],m['T'],m['uv'].copy(); U[:,1]=1-U[:,1]; e1=P[T[:,1]]-P[T[:,0]]; e2=P[T[:,2]]-P[T[:,0]]; d1=U[T[:,1]]-U[T[:,0]]; d2=U[T[:,2]]-U[T[:,0]]; r=d1[:,0]*d2[:,1]-d2[:,0]*d1[:,1]; r=np.where(abs(r)<1e-12,1e-12,r)
    t=(e1*d2[:,1:]-e2*d1[:,1:])/r[:,None]; b=(e2*d1[:,:1]-e1*d2[:,:1])/r[:,None]; tt=np.zeros_like(P); bb=np.zeros_like(P); ok=abs(r)>1e-11
    for k in range(3): np.add.at(tt,T[ok,k],t[ok]/(np.linalg.norm(t[ok],axis=1)[:,None]+1e-9)); np.add.at(bb,T[ok,k],b[ok]/(np.linalg.norm(b[ok],axis=1)[:,None]+1e-9))
    N=m['N']; tt-=N*(tt*N).sum(1)[:,None]; l=np.linalg.norm(tt,axis=1); bad=l<1e-5; tt[bad]=np.cross(N[bad],[0,1,.01]); tt/=np.linalg.norm(tt,axis=1)[:,None]+1e-9
    return np.c_[tt,np.where((np.cross(N,tt)*-bb).sum(1)<0,-1.,1.)]
def normals(m,P):
    T=m['T']; fn=np.cross(P[T[:,1]]-P[T[:,0]],P[T[:,2]]-P[T[:,0]]); N=np.zeros_like(P); key={}; ids=np.array([key.setdefault(tuple(np.round(p,5)),len(key)) for p in m['P']]); W=np.zeros((len(key),3))
    for k in range(3): np.add.at(W,ids[T[:,k]],fn)
    N=W[ids]; return N/(np.linalg.norm(N,axis=1)[:,None]+1e-12)
HEADY=('mouth','teeth','beard','tail','head','neck','eyes','hair','brow','lash','cap','hat','helmet','lo_head','lo_neck')
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from keep_joints import keep
for b in range(NBU):
    for n,d in keep({n:(m['D'][b],m['W']) for n,m in mods.items()}).items(): mods[n]['D']=np.array(mods[n]['D']); mods[n]['D'][b]=d
out={};tot=0
for n,m in mods.items():
    W=m['W']; ix=np.argsort(-W,1)[:,:4]; w=np.take_along_axis(W,ix,1); w[w<.03]=0; w/=w.sum(1)[:,None]; ix=np.where(w>0,ix,0); uv=m['uv'].copy(); uv[:,1]=1-uv[:,1]
    o=dict(P=b64(m['P'],'<f4'),N=b64(m['N'],'<f4'),T=b64(tangents(m),'<f4'),U=b64(uv,'<f4'),A=b64(np.c_[m['ao'],m['edge']],'<f4'),J=b64(ix,'<i4'),W=b64(w,'<f4'),I=b64(m['T'],'<i4'),Q=b64(m['part'],'<f4'),D=[b64(d,'<f4') for d in m['D'][:NBU]])
    if n.startswith(HEADY):
        o['F']=[b64(d,'<f4') for d in m['D'][NBU:NT-NE]]
        if n in('head','lo_head'): bn=normals(m,m['P']); o['FN']=[b64(normals(m,m['P']+d)-bn,'<f4') for d in m['D'][NBU:NT-NE]]
    if n.startswith(('mouth','teeth','beard','head','brow','lash')): # the parts that move with an expression
        o['E']=[b64(d,'<f4') for d in m['D'][NT-NE:]]
        if n=='head': o['EN']=[b64(normals(m,m['P']+d)-normals(m,m['P']),'<f4') for d in m['D'][NT-NE:]]
    out[n]=o; tot+=len(m['T'])
bl=[[b['name'],b['parent'],[x-y for x,y in zip(b['head'],bones[b['parent']]['head'] if b['parent']>=0 else (0,0,0))]] for b in bones]
json.dump(dict(parts=out,bones=bl,faces=[f[0] for f in FACES],headC=HC.tolist(),headR=HR.tolist()),open(OUT+'player_export.json','w')); json.dump(dict(bones=bl,points=extra),open(OUT+'skeleton.json','w')); log('done',tot,'triangles')
