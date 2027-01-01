import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from common import *
import bpy, bmesh, time
from mathutils import Vector
from mathutils.bvhtree import BVHTree
t0=time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
def toB(P): P=np.asarray(P); return np.stack([P[:,0],-P[:,2],P[:,1]],1)
def mk(name,P,faces):
    me=bpy.data.meshes.new(name); me.from_pydata(toB(P).tolist(),[],faces); me.update()
    o=bpy.data.objects.new(name,me); sc.collection.objects.link(o); return o
def sub(W,fi):
    ids=sorted({v for i in fi for v in FV[i]}); m={v:k for k,v in enumerate(ids)}
    return W[ids],[[m[v] for v in FV[i]] for i in fi],np.array(ids)
bodyF=[i for i,g in enumerate(FG) if g=='body']; tF=[i for i,g in enumerate(FG) if g=='helper-tights']
P,f,_=sub(B0,bodyF); body=mk('body',P,f)
print({k:J(k).round(3).tolist() for k in ['joint-l-shoulder','joint-l-elbow','joint-l-hand','joint-l-upper-leg','joint-l-knee','joint-l-ankle','joint-pelvis','joint-spine-4','joint-spine-1','joint-neck','joint-head','joint-head-2','joint-l-eye','joint-mouth','joint-l-toe-2-4','joint-l-clavicle']})
cen=np.array([B0[FV[i]].mean(0) for i in range(len(F))])
def armT(p,s):
    a,b=J(f'joint-{s}-shoulder'),J(f'joint-{s}-elbow'); d=b-a; return ((p-a)@d)/(d@d)
SH=J('joint-l-shoulder');UL=J('joint-l-upper-leg');NK=J('joint-neck')
def region(i):
    c=cen[i]; s='l' if c[0]>0 else 'r'; t=armT(c,s)
    isarm=abs(c[0])>abs(SH[0])*.98 and t>0.05
    if isarm: return 'shirt' if t<.72 else None
    if c[1]>UL[1]-.05: return 'shirt'
    return None
shF=[i for i in tF if region(i)=='shirt']
WY=J('joint-spine-4')[1]
trF=[i for i in tF if abs(cen[i][0])<.4 and cen[i][1]<WY+.03 and cen[i][1]>.075 and not (abs(cen[i][0])>abs(SH[0])*.98 and cen[i][1]>UL[1]-.0 )]
ftF=[i for i in tF if cen[i][1]<.12 and abs(cen[i][0])<.4]
# trousers: arms may hang in A pose near hips? exclude by x
print('faces',len(shF),len(trF),len(ftF),'waist',WY,'legtop',UL)
def cloth(name,fi,offs,shape=None,pin=None,shrink=-.05,frames=34,sublev=2,bend=.4):
    P,f,ids=sub(B0,fi)
    o=mk(name,P,f); bpy.context.view_layer.objects.active=o; o.select_set(True)
    me=o.data
    n=np.array([v.normal[:] for v in me.vertices]); co=np.array([v.co[:] for v in me.vertices])
    co=co+n*offs(co)[:,None]
    if shape is not None: co=shape(co)
    me.vertices.foreach_set('co',co.ravel()); me.update()
    m=o.modifiers.new('s','SUBSURF'); m.levels=sublev; m.render_levels=sublev
    bpy.ops.object.modifier_apply(modifier='s')
    co=np.array([v.co[:] for v in o.data.vertices])
    vg=o.vertex_groups.new(name='pin')
    w=pin(co)
    for i,x in enumerate(w):
        if x>0: vg.add([i],float(x),'REPLACE')
    c=o.modifiers.new('c','CLOTH'); s=c.settings
    s.quality=5; s.mass=.25; s.tension_stiffness=20; s.compression_stiffness=18; s.shear_stiffness=8; s.bending_stiffness=bend
    s.vertex_group_mass='pin'; s.shrink_min=shrink; s.shrink_max=shrink; s.air_damping=2
    c.collision_settings.distance_min=.003; c.collision_settings.use_self_collision=False; c.collision_settings.collision_quality=2
    c.point_cache.frame_end=frames
    return o
def coll(o,th=.004):
    m=o.modifiers.new('col','COLLISION'); o.collision.thickness_outer=th; o.collision.cloth_friction=8
coll(body)
def z(co): return co[:,2]
leg=[J('joint-l-upper-leg'),J('joint-l-knee'),J('joint-l-ankle')]
def trShape(co):
    out=co.copy()
    for i,p in enumerate(co):
        s=1 if p[0]>0 else -1; h=p[2]
        A,K,N=leg
        if h>A[1]-.06: continue
        if h>K[1]: t=(A[1]-h)/(A[1]-K[1]); c=A*(1-t)+K*t
        else: t=(K[1]-h)/(K[1]-N[1]); c=K*(1-t)+N*t
        cx,cy=c[0]*s,-c[2]
        tt=np.clip((A[1]-h)/(A[1]-N[1]),0,1)
        # target radius: thigh .098 -> knee .088 -> hem .088
        R=.105*(1-tt)+.082*tt if tt<1 else .082
        R=max(R,.084)
        if h<N[1]+.02: cy-= .02
        dx,dy=p[0]-cx,p[1]-cy; r=math.hypot(dx,dy)+1e-6
        k=np.clip((A[1]-.06-h)/.12,0,1)
        nr=r+(max(r+.006,R)-r)*k
        out[i,0]=cx+dx/r*nr; out[i,1]=cy+dy/r*nr
        if out[i,0]*s<.004: out[i,0]=.004*s
    return out
tr=cloth('trousers',trF,lambda c:np.full(len(c),.006),trShape,lambda c:np.clip((c[:,2]-(WY-.05))/.04,0,1),shrink=-.05,frames=30,bend=.6)
for fr in range(1,31): sc.frame_set(fr)
def freeze(o):
    dg=bpy.context.evaluated_depsgraph_get(); ev=o.evaluated_get(dg); me=bpy.data.meshes.new_from_object(ev)
    o.modifiers.clear(); o.data=me; return o
freeze(tr); print('trousers',time.time()-t0,len(tr.data.vertices))
co=np.array([v.co[:] for v in tr.data.vertices]); print(co.min(0),co.max(0))
bpy.context.view_layer.objects.active=tr; coll(tr,.003)
def shOff(c):
    h=c[:,2]; belly=np.clip((SH[1]-.12-h)/.25,0,1)
    return .010+.012*belly
def shShape(co):
    out=co.copy()
    for i,p in enumerate(co):
        s=1 if p[0]>0 else -1; a=J('joint-l-shoulder').copy();b=J('joint-l-elbow').copy()
        a=np.array([a[0]*s,-a[2],a[1]]); b=np.array([b[0]*s,-b[2],b[1]]); d=b-a; L=np.linalg.norm(d); d/=L
        t=((p-a)@d)/L
        if abs(p[0])>SH[0]*.98 and t>.05:
            ax=a+d*t*L; r=p-ax; rl=np.linalg.norm(r)+1e-6; k=np.clip((t-.05)/.5,0,1)
            out[i]=ax+r/rl*(rl+(max(rl+.004,.082)-rl)*k)
        elif p[2]<UL[1]+.12:
            k=np.clip((UL[1]+.12-p[2])/.15,0,1)
            out[i,0]*=1+.05*k; out[i,1]=out[i,1]*(1+.08*k)
    return out
def shPin(c):
    # collar and shoulder seam line
    return np.clip((c[:,2]-(NK[1]-.035))/.02,0,1)*(np.abs(c[:,0])<.09)
sh=cloth('shirt',shF,shOff,shShape,shPin,shrink=-.06,frames=40,bend=.25)
for m in sh.modifiers:
    if m.type=='CLOTH': m.point_cache.frame_start=1
sc.frame_set(1)
for fr in range(1,41): sc.frame_set(fr)
freeze(sh); print('shirt',time.time()-t0,len(sh.data.vertices))
for o in list(bpy.data.objects):
    o.modifiers.clear()
P,f,_=sub(B0,ftF); sho=mk('foot',P,f)
bpy.ops.wm.save_as_mainfile(filepath=S+'build/cloth.blend')
print('saved',time.time()-t0)
