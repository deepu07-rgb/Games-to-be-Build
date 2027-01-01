import sys,time,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
import bpy, struct
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageFilter
T0=time.time()
def log(*a): print(f'[{time.time()-T0:.1f}]',*a,flush=True)
bpy.ops.wm.open_mainfile(filepath=S+'build/cloth.blend')
sc=bpy.context.scene
toB=lambda P:np.stack([P[:,0],-P[:,2],P[:,1]],1)
toG=lambda P:np.stack([P[:,0],P[:,2],-P[:,1]],1)
# ---------- skeleton ----------
WJ=json.load(open(D+'rigs/standard/weights.game_engine.json'))['weights']
bones=[]; bi={}
def bone(n,par,h): bi[n]=len(bones); bones.append(dict(name=n,parent=bi.get(par,-1),head=[float(x) for x in h]))
bone('pelvis',None,J('joint-pelvis')); bone('spine1','pelvis',J('joint-spine-4')); bone('spine2','spine1',J('joint-spine-3')); bone('spine3','spine2',J('joint-spine-2'))
bone('neck','spine3',J('joint-neck')); bone('head','neck',J('joint-head'))
kn=lambda s,k:np.mean([J(f'joint-{s}-finger-{f}-{k}') for f in (2,3,4,5)],0)
for s in 'lr':
    bone('clav_'+s,'spine3',J(f'joint-{s}-clavicle')); bone('uarm_'+s,'clav_'+s,J(f'joint-{s}-shoulder')); bone('farm_'+s,'uarm_'+s,J(f'joint-{s}-elbow')); bone('hand_'+s,'farm_'+s,J(f'joint-{s}-hand'))
    bone('fing1_'+s,'hand_'+s,kn(s,1)); bone('fing2_'+s,'fing1_'+s,kn(s,2)); bone('thumb_'+s,'hand_'+s,J(f'joint-{s}-finger-1-1'))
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
    if n.startswith('thumb'): return 'thumb_'+s
    return ('fing1_' if '_01_' in n else 'fing2_')+s
BW=np.zeros((len(V),NB))
for n,l in WJ.items():
    b=bi[mapb(n)]
    for i,w in l: BW[i,b]+=w
bs=BW.sum(1); log('unweighted body verts',(bs[grp('body')]<.01).sum(),'tights',(bs[grp('helper-tights')]<.01).sum())
BW[bs>0]/=bs[bs>0][:,None]
bodyF=[i for i,g in enumerate(FG) if g=='body']
bvh=BVHTree.FromPolygons([Vector(p) for p in B0],[FV[i] for i in bodyF])
DB=[BUILDS[1]-B0,BUILDS[2]-B0]
def nearest(P):
    """weights and build deltas for arbitrary points from nearest body face"""
    W=np.zeros((len(P),NB)); D1=np.zeros((2,len(P),3))
    for i,p in enumerate(P):
        co,no,fi,d=bvh.find_nearest(Vector(p)); f=FV[bodyF[fi]]; q=B0[f]
        w=1/(np.linalg.norm(q-np.array(co),axis=1)+1e-4)**2; w/=w.sum()
        W[i]=w@BW[f]; D1[0,i]=w@DB[0][f]; D1[1,i]=w@DB[1][f]
    return W,D1
def smooth(vals,faces,n,it):
    nb=[set() for _ in range(n)]
    for f in faces:
        for a,b in zip(f,list(f[1:])+[f[0]]): nb[a].add(b); nb[b].add(a)
    nb=[list(x) or [i] for i,x in enumerate(nb)]
    for _ in range(it): vals=.5*vals+.5*np.array([vals[x].mean(0) for x in nb])
    return vals
PARTS=dict(skin=0,lips=1,eyew=2,iris=3,pupil=4,hair=5,shirt=6,shtrim=7,trouser=8,shoe=9,sole=10,cap=11,captrim=12,helmet=13,grille=14,pad=15,padtrim=16,glove=17,glovetrim=18)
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
# ---------- skin ----------
HX0,HY0,HS=.635,.145,1.25
def headUV(u): return np.array([(u[0]-HX0)*HS,(u[1]-HY0)*HS])
def limbUV(u):
    x,y=u
    if y<.25: # hands
        return np.array([(x-.36)*.6,.865+y*.62]) if x<.56 else np.array([.125+(x-.565)*.6,.865+y*.62])
    if x<.3: return np.array([.25+x*.8,.865+(y-.78)*.9])
    return np.array([.37+(x-.6)*.8,.865+(y-.78)*.9])
lipmask=np.asarray(Image.open(D+'textures/mpfb_lips.jpg').convert('L'))/255.; inm=np.asarray(Image.open(D+'textures/mpfb_inside-mouth.jpg').convert('L'))/255.
eyelid=np.asarray(Image.open(D+'textures/mpfb_eyelids.jpg').convert('L'))/255.
samp=lambda im,u:im[int(np.clip((1-u[1])*2048,0,2047)),int(np.clip(u[0]*2048,0,2047))]
cen=np.array([B0[f].mean(0) for f in FV]); cuv=np.array([UV[f].mean(0) for f in FT])
isHead=lambda i:cuv[i][0]>.63 and cuv[i][1]>.15 and cuv[i][1]<.83 and abs(cen[i][0])<.12
NK=J('joint-neck')
headF=[i for i in bodyF if isHead(i) and samp(inm,cuv[i])<.5]
# neck part belongs to the body island: take everything above collar base
neckF=[i for i in bodyF if not isHead(i) and cen[i][1]>NK[1]-.075 and abs(cen[i][0])<.085 and samp(inm,cuv[i])<.5 and cuv[i][1]>.8 and .2<cuv[i][0]<.56]
def armT(p,s):
    a,b=J(f'joint-{s}-shoulder'),J(f'joint-{s}-elbow'); d=b-a; return ((p-a)@d)/(d@d)
def wrT(p,s):
    a,b=J(f'joint-{s}-elbow'),J(f'joint-{s}-hand'); d=b-a; return ((p-a)@d)/(d@d)
armF=[];handF=[]
for i in bodyF:
    c=cen[i]
    if abs(c[0])<.2 or c[1]<.8: continue
    s='l' if c[0]>0 else 'r'
    if cuv[i][1]<.25: handF.append(i)
    elif armT(c,s)>.5: armF.append(i)
def patch(name,fi,uvf):
    ids=sorted({v for i in fi for v in FV[i]}); m={v:k for k,v in enumerate(ids)}
    return newobj(name,B0[ids],[[m[v] for v in FV[i]] for i in fi],[uvf(UV[t]) for i in fi for t in FT[i]])
head=patch('head',headF,headUV); 
neck=patch('neck',neckF,lambda u:np.array([.02+(u[0]-.2)*.6*.3,.857]))
arms=patch('arms',armF,limbUV); hands=patch('hands',handF,limbUV)
headHi=dup(head,'headHi'); applymod(headHi,'SUBSURF',levels=1)
for o,t in((head,5200),(arms,560),(hands,2300),(neck,260)):
    bpy.context.view_layer.objects.active=o; decim(o,t)
LIPC=None
def skinpart(o):
    me=o.data; ul=me.uv_layers.active.data
    def f(t):
        u=np.mean([ul[l].uv[:] for l in t.loops],0); u=(u[0]/HS+HX0,u[1]/HS+HY0)
        return PARTS['lips'] if samp(lipmask,u)>.45 else 0
    return f
def finish(name,o,partf=None,part=None,sm=0,W=None,rigid=None):
    P,T,U,src,N=fromObj(o,partf)
    n=len(o.data.vertices); VP=toG(np.array([v.co[:] for v in o.data.vertices]))
    w,d=nearest(VP)
    if sm:
        fs=[list(p.vertices) for p in o.data.polygons]; w=smooth(w,fs,n,sm); d=np.stack([smooth(d[0],fs,n,sm),smooth(d[1],fs,n,sm)])
    if rigid is not None: w=np.zeros((n,NB)); w[:,bi[rigid]]=1
    vi=src[:,0]; pt=src[:,1] if partf else np.full(len(P),PARTS[part])
    addmod(name,P,T,U,pt,w[vi],d[:,vi],N)
finish('head',head,skinpart(head)); finish('neck',neck,part='skin'); finish('arms',arms,part='skin'); finish('hands',hands,part='skin')
# eyes
E=[];ET=[];EP=[]
for s,g in((1,'helper-l-eye'),(-1,'helper-r-eye')):
    q=B0[grp(g)]; c=(q.min(0)+q.max(0))/2; r=(q[:,0].max()-q[:,0].min())/2; 
    log('eye',c,r)
    rings=[0,.21,.21,.50,.50,1.0,1.45]; seg=12; base=len(E)
    for k,a in enumerate(rings):
        for j in range(seg):
            t=2*math.pi*j/seg; E.append(c+r*1.0*np.array([math.sin(a)*math.cos(t),math.sin(a)*math.sin(t),math.cos(a)]))
            EP.append(PARTS['pupil'] if k<2 else PARTS['iris'] if k<4 else PARTS['eyew'])
    for k in(0,2,4,5):
        for j in range(seg):
            a=base+k*seg+j;b=base+k*seg+(j+1)%seg; ET+=[[a,a+seg,b+seg],[a,b+seg,b]]
w=np.zeros((len(E),NB)); w[:,bi['head']]=1; _,d=nearest(np.array(E))
d[:]=np.stack([np.where(np.array(E)[:,0:1]>0,d[k][np.array(E)[:,0]>0].mean(0),d[k][np.array(E)[:,0]<0].mean(0)) for k in(0,1)])
addmod('eyes',E,ET,[NEU]*len(E),EP,w,d)
# ---------- hair ----------
HV=B0[sorted({v for i in headF for v in FV[i]})]; top=HV[HV[:,1]>1.63]
HC=np.array([0,1.665,(top[:,2].min()+top[:,2].max())/2]); HR=np.array([abs(HV[(HV[:,1]>1.66)][:,0]).max(),HV[:,1].max()-1.665,(top[:,2].max()-top[:,2].min())/2]); log('head ellipsoid',HC,HR)
def hairline(p):
    a=np.degrees(np.arctan2(abs(p[...,0]),p[...,2]-HC[2]))
    return EY+np.interp(a,[0,25,42,55,68,80,92,105,125,180],[.066,.067,.064,.050,.034,-.004,.012,.000,-.030,-.062])
def hdist(p): return p[...,1]-hairline(p)
EY=J('joint-l-eye')[1]
def vnoise(P,f,seed):
    r=np.random.RandomState(seed); s=np.zeros(len(P))
    for _ in range(6):
        k=r.normal(size=3)*f; s+=np.sin(P@k+r.rand()*6.28)
    return s/6
def hairshell(name,thick,top,sides,tris,amp):
    o=dup(headHi,name); me=o.data; co=toG(np.array([v.co[:] for v in me.vertices])); no=toG(np.array([v.normal[:] for v in me.vertices]))
    hd=hdist(co); ear=(abs(co[:,0])>HR[0]*1.02)
    k=np.clip(hd/.018,0,1); k=k*k*(3-2*k)
    up=np.clip((co[:,1]-1.69)/.07,0,1); fr=np.clip((co[:,2]-HC[2])/.09,0,1)
    t=(sides+(top-sides)*up*(.75+.5*fr))*k*thick+.0012
    t+=amp*vnoise(co*np.array([1,1,.5]),160,3)*k+amp*.7*vnoise(co,330,5)*k
    co2=co+no*t[:,None]+np.array([0,0,.35])*0
    me.vertices.foreach_set('co',toB(co2).ravel())
    import bmesh
    bm=bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    dl=[f for f in bm.faces if min(hd[v.index] for v in f.verts)<-.004 or max(1 if (abs(co[v.index][0])>.0775 and co[v.index][1]<1.645) else 0 for v in f.verts)>0]
    bmesh.ops.delete(bm,geom=dl,context='FACES'); bm.to_mesh(me); bm.free(); me.update()
    decim(o,tris); finish(name,o,part='hair'); return o
hS=hairshell('hairShort',1,.014,.006,900,.0018); hF=hairshell('hairFull',1,.034,.013,1100,.0045)
# ---------- cloth ----------
def box(o,x0,y0,x1,y1):
    act(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(70),island_margin=.012); bpy.ops.object.mode_set(mode='OBJECT')
    ul=o.data.uv_layers.active.data; u=np.array([l.uv[:] for l in ul]); mn,mx=u.min(0),u.max(0); u=(u-mn)/(mx-mn); u=u*[x1-x0-.008,y1-y0-.008]+[x0+.004,y0+.004]
    ul.foreach_set('uv',u.ravel())
shirt=bpy.data.objects['shirt']; trous=bpy.data.objects['trousers']
for o in(shirt,trous):
    for p in o.data.polygons: p.use_smooth=True
    while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
# fold the stand collar over: polo collar module built from top loop
sLo=dup(shirt,'shLo'); decim(sLo,2000); box(sLo,.5,.45,1,1)
tLo=dup(trous,'trLo'); decim(tLo,1500); box(tLo,.5,.065,1,.445)
SHj=J('joint-l-shoulder')
def shpart(t):
    return PARTS['shirt']
import bmesh as _bm
_b=_bm.new(); _b.from_mesh(tLo.data); _bm.ops.delete(_b,geom=[f for f in _b.faces if f.calc_center_median().z>.955],context='FACES'); _b.to_mesh(tLo.data); _b.free(); tLo.data.update()
finish('shirt',sLo,part='shirt',sm=6); finish('trousers',tLo,part='trouser',sm=5)
# shoes from the foot part of the clothing helper
foot=bpy.data.objects['foot']; me=foot.data; co=np.array([v.co[:] for v in me.vertices]); no=np.array([v.normal[:] for v in me.vertices])
co=co+no*.008; co[:,2]=np.maximum(co[:,2],.012); me.vertices.foreach_set('co',co.ravel()); me.update()
decim(foot,620)
while foot.data.uv_layers: foot.data.uv_layers.remove(foot.data.uv_layers[0])
box(foot,.5,0,.8,.058)
for p in foot.data.polygons: p.use_smooth=True
finish('shoes',foot,part='shoe')
SP=[];STr=[];SW=[]
for s in(1,-1):
    q=toG(co); q=q[(q[:,0]*s>0)&(q[:,1]<.06)][:,[0,2]]
    from mathutils.geometry import convex_hull_2d
    h=convex_hull_2d([Vector(p) for p in q]); h=q[h]; c=h.mean(0)
    ang=np.arctan2(h[:,1]-c[1],h[:,0]-c[0]); h=h[np.argsort(ang)]
    # resample 18
    L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(np.r_[h,h[:1]],axis=0),axis=1))]; H=np.r_[h,h[:1]]; tt=np.linspace(0,L[-1],19)[:-1]
    r=np.stack([np.interp(tt,L,H[:,k]) for k in(0,1)],1); n=len(r); b=len(SP)
    for y,sc_ in((0,.985),(.004,1.0),(.022,1.0),(.026,.975)):
        for p in r: SP.append([c[0]+(p[0]-c[0])*sc_,y,c[1]+(p[1]-c[1])*sc_])
    for k in range(3):
        for j in range(n):
            a=b+k*n+j;d_=b+k*n+(j+1)%n; STr+=[[a,a+n,d_+n],[a,d_+n,d_]]
    for j in range(1,n-1): STr+=[[b,b+j,b+j+1]]
W_,D_=nearest(np.array(SP)); addmod('soles',SP,STr,[NEU]*len(SP),[PARTS['sole']]*len(SP),W_,D_)
# collar + placket
def grid(P,cl=False):
    """P[rows][cols] -> verts, tris"""
    r,c=len(P),len(P[0]); v=np.array(P).reshape(-1,3); t=[]
    for i in range(r-1):
        for j in range(c if cl else c-1):
            a=i*c+j;b=i*c+(j+1)%c; t+=[[a,b,b+c],[a,b+c,a+c]]
    return v,t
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
        d=np.zeros((2,len(P),3))
        for k in(0,1):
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
G_=Gear()
shv=toG(np.array([v.co[:] for v in shirt.data.vertices])); 
rows=[]
nc=26
def neckR(a,y):
    m=shv[(abs(shv[:,1]-y)<.012)&(abs(shv[:,0])<.12)]; c=np.array([0,NK[2]-.005]); an=np.arctan2(m[:,0],m[:,2]-c[1]); dd=np.abs((an-a+np.pi)%(2*np.pi)-np.pi); k=np.argsort(dd)[:6]; return np.hypot(m[k,0],m[k,2]-c[1]).mean()
def topY(a):
    c=np.array([0,NK[2]-.005]); mm=shv[(abs(shv[:,0])<.11)&(shv[:,1]>NK[1]-.09)&(np.hypot(shv[:,0],shv[:,2]-c[1])<.105)]; an=np.arctan2(mm[:,0],mm[:,2]-c[1]); dd=np.abs((an-a+np.pi)%(2*np.pi)-np.pi); return np.sort(mm[dd<.16][:,1])[-3:].mean()
tops=[];rs_=[]
for j in range(nc):
    a2=math.radians(5)+(j/(nc-1))*(2*math.pi-math.radians(10)); aw=(a2+math.pi)%(2*math.pi)-math.pi; ty=topY(aw); fr=abs(aw); pt_=.014*max(0,1-fr/.55)
    tops.append(ty); rs_.append([(ty+.003,.0025),(ty+.005,.007),(ty-.010,.0125),(ty-.026-pt_*.5,.0125),(ty-.040-pt_*1.6,.0115)])
tops=np.array(tops)
for k in range(5):
    row=[]
    for j in range(nc):
        a2=math.radians(5)+(j/(nc-1))*(2*math.pi-math.radians(10)); aw=(a2+math.pi)%(2*math.pi)-math.pi; y_,o_=rs_[j][k]; fr=abs(aw); sp_=max(0,1-fr/.35)*.10*k/4*(1 if aw>0 else -1)
        r=neckR(aw+sp_,min(y_,tops[j]-.006)); row.append([math.sin(aw+sp_)*(r+o_),y_,NK[2]-.005+math.cos(aw+sp_)*(r+o_)])
    rows.append(row)
v,t=grid(rows); G_.add(v,t,'shtrim',lambda p:{'spine3':.75,'neck':.25}); G_.done('collar')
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
g=Gear(); (v,t),_=dome(Rcap,capy); g.add(v,t,'cap',{'head':1}); v,t=peak(capy,Rcap,.082,62,.022); g.add(v,t,'captrim',{'head':1})
v,t=tube([[0,HC[1]+Rcap[1]-.001,HC[2]],[0,HC[1]+Rcap[1]+.006,HC[2]]],.008,8); g.add(v,t,'captrim',{'head':1}); g.headDelta('cap')
g=Gear(); Rh=Rcap+[.004,.006,.004]; (v,t),e=dome(Rh,capy); g.add(v,t,'cap',{'head':1})
rows=[]
for k in range(5):
    f=k/4; rows.append([[HC[0]+(p[0]-HC[0])*(1+f*.72),p[1]-.004-.030*f**1.5+.006*math.sin(3*2*math.pi*j/24)*f,HC[2]+(p[2]-HC[2])*(1+f*.62)] for j,p in enumerate(e)])
v,t=grid(rows,True); g.add(v,t,'cap',{'head':1})
rows=[[[HC[0]+(p[0]-HC[0])*1.012,p[1]+dy,HC[2]+(p[2]-HC[2])*1.012] for p in e] for dy in(.018,-.002)]; v,t=grid(rows,True); g.add(v,t,'captrim',{'head':1}); g.headDelta('hat')
Rm=HR+np.array([.026,.030,.030]); 
def hy(ph):
    a=abs((ph+math.pi)%(2*math.pi)-math.pi); return float(np.interp(math.degrees(a),[0,45,58,72,100,125,180],[1.668,1.664,1.640,1.592,1.585,1.60,1.598]))
g=Gear(); (v,t),e=dome(Rm,hy,28,8); g.add(v,t,'helmet',{'head':1})
rows=[[[HC[0]+(p[0]-HC[0])*k,p[1]+dy,HC[2]+(p[2]-HC[2])*k] for p in e] for k,dy in((1,0),(1.012,.003),(1.012,-.004),(.93,-.003),(.90,.03))]; v,t=grid(rows,True); g.add(v,t,'captrim',{'head':1})
v,t=peak(hy,Rm,.058,50,.012); g.add(v,t,'helmet',{'head':1})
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
def pads(name,ytop,thick,rin):
    g=Gear()
    for s,sg in(('l',1),('r',-1)):
        A=J(f'joint-{s}-ankle');K=J(f'joint-{s}-knee'); nph=17; ny=22; ymin=.055
        def ctr(y):
            t=(y-A[1])/(K[1]-A[1]); return np.array([A[0]+(K[0]-A[0])*t,y,A[2]+(K[2]-A[2])*min(t,1)+.004])
        out=[];inn=[]
        for i in range(ny+1):
            y=ymin+(ytop-ymin)*i/ny; c=ctr(y); ro=[];ri=[]; kz=(y-K[1])
            wid=100-28*max(0,(y-.45)/.2)-(18 if y<.09 else 0)*max(0,(.09-y)/.035); wid=max(wid,52)
            for j in range(nph):
                u=-1+2*j/(nph-1); a=math.radians(u*wid); r0=rin+.004*(y>K[1]); 
                roll=.010*abs(math.sin((u+1)*math.pi*3.5)) if abs(u)<.72 else 0
                kn_=.012*abs(math.sin((y-(K[1]-.07))/.15*math.pi*3)) if K[1]-.07<y<K[1]+.08 else 0
                th=thick*(1-.55*abs(u)**3)*(1 if y<ytop-.02 else .6)*(1 if y>.075 else .75)
                f=roll*(0 if kn_ else 1)+kn_*(1-abs(u)**4)
                fw=.0+max(0,y-K[1])*.10
                ri.append(c+[math.sin(a)*r0,0,math.cos(a)*r0+fw]); ro.append(c+[math.sin(a)*(r0+th+f),0,math.cos(a)*(r0+th+f)+fw])
            out.append(ro);inn.append(ri)
        v,t=grid(out); g.add(v,t,'pad',{'calf_'+s:1})
        # rim closing: side and top edges
        ring=[out[i][0] for i in range(ny+1)]+out[ny][1:]+[out[i][-1] for i in range(ny-1,-1,-1)]+out[0][::-1][1:-1]
        rin_=[inn[i][0] for i in range(ny+1)]+inn[ny][1:]+[inn[i][-1] for i in range(ny-1,-1,-1)]+inn[0][::-1][1:-1]
        v,t=grid([rin_,ring],True); g.add(v,t,'padtrim',{'calf_'+s:1})
        v,t=grid([r[::-1] for r in inn]); g.add(v,t,'padtrim',{'calf_'+s:1})
        for y in((.16,.30,.43) if ytop>.6 else (.16,.32)):
            c=ctr(y); rows=[]
            for dy in(-.014,.014): rows.append([c+[math.sin(a)*(rin+.002),dy,math.cos(a)*(rin+.002)] for a in np.radians(np.linspace(88,272,12))])
            v,t=grid(rows); g.add(v,t,'padtrim',{'calf_'+s:1})
    g.done(name)
pads('padsBat',.665,.026,.094); pads('padsKeep',.585,.022,.093)
# gloves
def gloves(name,infl,tris,rolls,cuff):
    o=dup(bpy.data.objects['hands'],name) if False else patch(name,handF,limbUV); me=o.data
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
                    v,t=tube([a2-dd*.03,a2,b2,b2+dd*.03],[.004,.0095,.0095,.004],7,up=dn); g.add(v,t,'glove',{('fing1_' if k==1 else 'fing2_')+s:1})
            for f in(2,3,4,5):
                a=J(f'joint-{s}-finger-{f}-1'); b=H*.45+a*.55; a2=a+dn*(.012+infl*.6);b2=b+dn*(.014+infl*.6); v,t=tube([b2,b2*.9+a2*.1,b2*.1+a2*.9,a2],[.005,.011,.011,.005],7,up=dn); g.add(v,t,'glove',{'hand_'+s:1})
            a,b=J(f'joint-{s}-finger-1-2'),J(f'joint-{s}-finger-1-4'); v,t=tube([a+dn*.012,a*.8+b*.2+dn*.012,b+dn*.012],[.005,.011,.006],7,up=dn); g.add(v,t,'glove',{'thumb_'+s:1})
        else:
            a,b,c=J(f'joint-{s}-finger-1-4'),J(f'joint-{s}-finger-2-3'),(J(f'joint-{s}-finger-1-1')+kI)/2; v=[a,b,c,(a+b)/2*.7+c*.3]; g.add(v,[[0,3,2],[3,1,2],[0,2,3],[3,2,1]],'glovetrim',{'hand_'+s:1})
        E_=J(f'joint-{s}-elbow'); ax=(E_-H)/np.linalg.norm(E_-H); rows=[]; a1=np.cross(ax,dn);a1/=np.linalg.norm(a1)
        for tt,r in((-.012,.036),(.0,.041),(cuff*.5,.045),(cuff,.050),(cuff,.043)): rows.append([H+ax*tt+r*(math.cos(q)*a1*1.02+math.sin(q)*dn*.86) for q in np.arange(14)/14*2*math.pi])
        v,t=grid(rows,True); g.add(v,t,'glovetrim',lambda p:{'hand_'+s:.75,'farm_'+s:.25})
    n=len(P); GP=np.array(g.P); _,gd=nearest(GP)
    addmod(name,np.r_[P,GP],np.r_[T,np.array(g.T)+n],np.r_[np.tile(NEU,(n,1)),np.tile(NEU,(len(GP),1))],np.r_[np.full(n,PARTS['glove']),g.pt],np.r_[w[src[:,0]],np.array(g.W)],np.concatenate([d[:,src[:,0]],gd],1))
    bpy.data.objects.remove(o)
gloves('glovesBat',.0055,1300,True,.055); gloves('glovesKeep',.012,1300,False,.075)
# ---------- low detail versions for distant fielders ----------
def lo(name,o,tris,part,sm=0):
    q=dup(o,'lo_'+name); decim(q,tris); finish('lo_'+name,q,part=part,sm=sm); bpy.data.objects.remove(q)
lo('head',head,700,'skin'); lo('neck',neck,40,'skin'); lo('arms',arms,120,'skin'); lo('hands',hands,240,'skin'); lo('shirt',sLo,520,'shirt',3); lo('trousers',tLo,440,'trouser',2); lo('shoes',foot,130,'shoe'); lo('hairShort',hS,160,'hair')
# ---------- textures ----------
A=2048
def img(n,c=(.5,.5,1,1)):
    im=bpy.data.images.new(n,A,A,float_buffer=False,is_data=True); im.colorspace_settings.name='Non-Color'; im.generated_color=c; return im
nim=img('nrm'); aim=img('ao',(1,1,1,1))
def mat(o):
    m=bpy.data.materials.new('b_'+o.name); m.use_nodes=True; nt=m.node_tree; n1=nt.nodes.new('ShaderNodeTexImage'); n1.image=nim; n1.name='N'; n2=nt.nodes.new('ShaderNodeTexImage'); n2.image=aim; n2.name='A'; o.data.materials.clear(); o.data.materials.append(m); return m
sc.render.engine='CYCLES'; sc.cycles.device='CPU'; sc.cycles.samples=1
for o in bpy.data.objects:
    if o.type=='MESH': o.hide_render=True
def bake(low,high,typ,spp,**k):
    m=mat(low) if not low.data.materials or not low.data.materials[0].name.startswith('b_') else low.data.materials[0]
    m.node_tree.nodes.active=m.node_tree.nodes['N' if typ=='NORMAL' else 'A']; sc.cycles.samples=spp
    for x in bpy.context.selected_objects: x.select_set(False)
    if high: high.hide_render=False; high.select_set(True)
    low.hide_render=False; low.select_set(True); bpy.context.view_layer.objects.active=low
    bpy.ops.object.bake(type=typ,use_clear=False,margin=6,use_selected_to_active=bool(high),**k)
    if high: high.hide_render=True
    if typ=='NORMAL': low.hide_render=True
for l,h in((sLo,shirt),(tLo,trous),(head,headHi)): bake(l,h,'NORMAL',1,cage_extrusion=.02,max_ray_distance=.05)
log('normals')
occ=[head,neck,arms,hands,sLo,tLo,foot]
for o in occ: o.hide_render=False
sc.world=sc.world or bpy.data.worlds.new('w'); sc.world.light_settings.distance=.35
for l in(sLo,tLo,head): bake(l,None,'AO',20)
for o in(hands,arms,foot): bake(o,None,'AO',8)
log('ao')
def arr(im): a=np.zeros(A*A*4,np.float32); im.pixels.foreach_get(a); return a.reshape(A,A,4)[::-1]
NR=arr(nim)[:,:,:3]; AO=arr(aim)[:,:,0]
Aimg=Image.fromarray((np.clip(AO,0,1)*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4)); AO=np.asarray(Aimg)/255.
R=np.clip(AO**.8,0,1).astype(np.float32); Gm=np.zeros((A,A),np.float32); Bm=np.zeros((A,A),np.float32)
# position raster for the head island
pos=np.zeros((A,A,3),np.float32); cov=np.zeros((A,A),bool)
for i in headF:
    vs=FV[i]; us=[headUV(UV[t]) for t in FT[i]]
    for k in range(1,len(vs)-1):
        tri=[0,k,k+1]; u=np.array([us[t] for t in tri])*A; u[:,1]=A-u[:,1]; p=B0[[vs[t] for t in tri]]
        x0,y0=np.floor(u.min(0)).astype(int)-1; x1,y1=np.ceil(u.max(0)).astype(int)+1
        X,Y=np.meshgrid(np.arange(max(x0,0),min(x1,A)),np.arange(max(y0,0),min(y1,A))); 
        if X.size==0: continue
        d=(u[1,1]-u[2,1])*(u[0,0]-u[2,0])+(u[2,0]-u[1,0])*(u[0,1]-u[2,1])
        if abs(d)<1e-9: continue
        a=((u[1,1]-u[2,1])*(X+.5-u[2,0])+(u[2,0]-u[1,0])*(Y+.5-u[2,1]))/d; b=((u[2,1]-u[0,1])*(X+.5-u[2,0])+(u[0,0]-u[2,0])*(Y+.5-u[2,1]))/d; c=1-a-b
        m=(a>-.03)&(b>-.03)&(c>-.03); pos[Y[m],X[m]]=a[m][:,None]*p[0]+b[m][:,None]*p[1]+c[m][:,None]*p[2]; cov[Y[m],X[m]]=True
log('raster',cov.sum())
rs=np.random.RandomState(1)
def fbm(shape,scales,seed):
    r=np.random.RandomState(seed); o=np.zeros(shape,np.float32)
    for s,a in scales: o+=a*(np.asarray(Image.fromarray((r.rand(max(2,shape[0]//s),max(2,shape[1]//s))*255).astype(np.uint8)).resize(shape[::-1],Image.BICUBIC))/255.-.5)
    return o
P3=pos; x=np.abs(P3[...,0]); y=P3[...,1]; zf=P3[...,2]
ss=lambda a,b,v:(lambda t:t*t*(3-2*t))(np.clip((v-a)/(b-a),0,1))
grain=fbm((A,A),[(2,1.0),(4,.6)],2); fine=fbm((A,A),[(8,.6),(32,.6),(128,.5)],3)
hd=hdist(P3); scalp=ss(-.006,.010,hd+.010*fine)*cov
eb=J('joint-l-eye'); bx=(x-.012)/(.054-.012); by=eb[1]+.0185+.0065*np.sin(np.clip(bx,0,1)*math.pi*.72)-.004*np.clip(bx-.6,0,1)
th=.0072*(1-.60*np.clip(bx,0,1)**1.5)*ss(-.05,.12,bx); brow=np.exp(-((y-by)/np.maximum(th,.0008))**2*1.2)*(bx>-.05)*(bx<1.02)*(zf>.08); brow=np.clip(brow*(1.25+grain*.9),0,1)*cov
Gm=np.maximum(scalp*np.clip(.92+grain*.5,0,1),brow)
# lips centre from mask
UVi=None
lipy=np.array([B0[FV[i]].mean(0) for i in headF if samp(lipmask,cuv[i])>.5]); LC=lipy.mean(0); log('lips',LC,lipy.min(0),lipy.max(0))
ang=np.degrees(np.arctan2(x,zf-HC[2]+.02))
chin=HV[(HV[:,2]>.09)][:,1].min()
beardTop=np.interp(ang.ravel(),[0,14,30,48,62,80],[LC[1]+.022,LC[1]+.020,LC[1]+.004,LC[1]+.022,LC[1]+.060,LC[1]+.075]).reshape(A,A)
beard=ss(0,.008,beardTop-y)*ss(chin-.050,chin-.022,y)*ss(100,80,ang)
mz=np.exp(-((y-LC[1])/.0115)**2*1.6)*(x<.030)*ss(.031,.024,x)
beard*=1-np.clip(mz*1.25,0,1); beard*=1-.35*np.exp(-((y-(LC[1]-.016))/.004)**2)*(x>.008)*(x<.02)
Bm=np.clip(beard*(.80+grain*1.1+fine*.4),0,1)*cov
R=np.where(cov,R*(1+fine*.07+grain*.05),R)
# rosy/dark areas: under eyes and nostril edges
ey=np.exp(-(((x-eb[0])/.020)**2+((y-eb[1])/.011)**2)); R=np.where(cov,R*(1-.16*ey),R)
# hair strands in scalp zone
st=fbm((A,A),[(3,.8),(6,.5)],7); st=np.asarray(Image.fromarray(np.uint8(np.clip(st*.5+.5,0,1)*255)).filter(ImageFilter.BoxBlur(1)))/255.-.5
R=np.where((scalp>.4),np.clip(.80+st*1.1+fine*.25,0,1),R)
# cloth weave
cl=np.zeros((A,A),bool); cl[int(A*(1-1)):int(A*(1-.065)),A//2:]=True
R=np.where(cl,np.clip(R*(1+grain*.06),0,1),R)
nx,ny_=int(NEU[0]*A),int((1-NEU[1])*A); R[ny_-25:ny_+25,nx-60:nx+60]=1; NR[ny_-25:ny_+25,nx-60:nx+60]=[.5,.5,1]
OUT=S+'out/'; os.makedirs(OUT,exist_ok=True)
det=np.stack([np.clip(R,0,1),Gm,Bm],-1); Image.fromarray((det*255).astype(np.uint8)).save(OUT+'player_detail.webp',quality=86,method=6)
Image.fromarray((np.clip(NR,0,1)*255).astype(np.uint8)).save(OUT+'player_normal.webp',quality=88,method=6)
Image.fromarray((det*255).astype(np.uint8)).resize((1024,1024)).save(S+'det.png'); Image.fromarray((np.clip(NR,0,1)*255).astype(np.uint8)).resize((1024,1024)).save(S+'nrm.png')
# ---------- write GLB ----------
buf=bytearray(); views=[];acc=[];meshes=[];nodes=[]
def put(a,ct,ty,tgt=None,mm=False,norm=False):
    while len(buf)%4: buf.append(0)
    b=a.tobytes(); v=dict(buffer=0,byteOffset=len(buf),byteLength=len(b)); 
    if tgt: v['target']=tgt
    buf.extend(b); views.append(v); d=dict(bufferView=len(views)-1,componentType=ct,count=len(a),type=ty)
    if norm: d['normalized']=True
    if mm: d['min']=np.atleast_1d(a.min(0)).tolist(); d['max']=np.atleast_1d(a.max(0)).tolist()
    acc.append(d); return len(acc)-1
for i,b in enumerate(bones):
    p=np.array(b['head'])-(np.array(bones[b['parent']]['head']) if b['parent']>=0 else 0); nodes.append(dict(name=b['name'],translation=p.tolist()))
for i,b in enumerate(bones):
    if b['parent']>=0: nodes[b['parent']].setdefault('children',[]).append(i)
ibm=np.zeros((NB,16),np.float32)
for i,b in enumerate(bones): m=np.eye(4); m[3,:3]=-np.array(b['head']); ibm[i]=m.ravel()
ib=put(ibm,5126,'MAT4')
tot=0
for n,m in mods.items():
    W=m['W']; ix=np.argsort(-W,1)[:,:4]; w=np.take_along_axis(W,ix,1); w[w<.03]=0; w/=w.sum(1)[:,None]; w8=np.round(w*255).astype(int); w8[:,0]+=255-w8.sum(1); ix=np.where(w8>0,ix,0)
    uv=m['uv'].copy(); uv[:,1]=1-uv[:,1]
    at=dict(POSITION=put(m['P'].astype(np.float32),5126,'VEC3',34962,True),NORMAL=put(m['N'].astype(np.float32),5126,'VEC3',34962),TEXCOORD_0=put(uv.astype(np.float32),5126,'VEC2',34962),JOINTS_0=put(ix.astype(np.uint8),5121,'VEC4',34962),WEIGHTS_0=put(w8.astype(np.uint8),5121,'VEC4',34962,norm=True),_PART=put(np.asarray(m['part']).astype(np.float32),5126,'SCALAR',34962))
    tg=[dict(POSITION=put(m['D'][k].astype(np.float32),5126,'VEC3',34962,True)) for k in(0,1)]
    meshes.append(dict(name=n,primitives=[dict(attributes=at,indices=put(np.array(m['T']).astype(np.uint16).ravel(),5123,'SCALAR',34963),targets=tg)])); nodes.append(dict(name=n,mesh=len(meshes)-1,skin=0)); tot+=len(m['T'])
root=[0]+list(range(NB,len(nodes)))
g=dict(asset=dict(version='2.0',generator='cricket player builder'),scene=0,scenes=[dict(nodes=root)],nodes=nodes,meshes=meshes,skins=[dict(joints=list(range(NB)),inverseBindMatrices=ib,skeleton=0)],accessors=acc,bufferViews=views,buffers=[dict(byteLength=len(buf))],extras=dict(points=extra,parts=PARTS,headC=HC.tolist(),headR=HR.tolist()))
js=json.dumps(g,separators=(',',':')).encode(); js+=b' '*(-len(js)%4); 
while len(buf)%4: buf.append(0)
open(OUT+'player.glb','wb').write(struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(buf))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(buf),0x004E4942)+bytes(buf))
log('done',tot,'tris',os.path.getsize(OUT+'player.glb'),os.path.getsize(OUT+'player_detail.webp'),os.path.getsize(OUT+'player_normal.webp'))
