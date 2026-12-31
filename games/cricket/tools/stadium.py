# Path-traced stadium panoramas. usage: stad.py design time crowd out W spp [x0 x1]
import sys, json, struct, math, time, numpy as np, bpy
from PIL import Image, ImageDraw, ImageFont
import os
S=os.environ.get('WORK','work/'); GLB=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','assets','player.glb')
design,tm,mood,out=sys.argv[1:5]; WID=int(sys.argv[5]); SPP=int(sys.argv[6]); X0=float(sys.argv[7]) if len(sys.argv)>7 else 0; X1=float(sys.argv[8]) if len(sys.argv)>8 else 1
T0=time.time(); rng=np.random.default_rng(5); TAU=2*math.pi
def log(*a): print(f'[{time.time()-T0:.0f}s]',*a,flush=True)
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
B=lambda P:np.stack([P[...,0],-P[...,2],P[...,1]],-1) # game to blender axes
# ------------------------------------------------ spectators: pose the player mesh with simple FK
buf=open(GLB,'rb').read(); jl=struct.unpack('<I',buf[12:16])[0]; js=json.loads(buf[20:20+jl]); bn=20+jl+8
def acc(i):
    a=js['accessors'][i]; v=js['bufferViews'][a['bufferView']]; n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]; t={5126:'<f4',5121:'u1',5123:'<u2'}[a['componentType']]
    return np.frombuffer(buf,t,a['count']*n,bn+v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
mod={}
for me in js['meshes']:
    p=me['primitives'][0]; A=p['attributes']; mod[me['name']]=dict(P=acc(A['POSITION']).astype(float),J=acc(A['JOINTS_0']).astype(int),W=acc(A['WEIGHTS_0']).astype(float),Q=acc(A['_PART']).ravel(),I=acc(p['indices']).reshape(-1,3).astype(int))
jn=js['skins'][0]['joints']; names=[js['nodes'][j]['name'] for j in jn]; bi={n:i for i,n in enumerate(names)}; par=[-1]*len(jn); loc=[np.array(js['nodes'][j].get('translation',[0,0,0]),float) for j in jn]
for k,j in enumerate(jn):
    for c in js['nodes'][j].get('children',[]):
        if c in jn: par[jn.index(c)]=k
H=[None]*len(jn)
for k in range(len(jn)): H[k]=loc[k]+(H[par[k]] if par[k]>=0 else 0)
H=np.array(H); w0=mod['lo_arms']['W'].sum(1).mean()
def rot(a,b):
    a=a/np.linalg.norm(a); b=np.array(b,float); b/=np.linalg.norm(b); v=np.cross(a,b); c=a@b; K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c+1e-9)
def eul(x,y,z=0):
    cx,sx,cy,sy,cz,sz=math.cos(x),math.sin(x),math.cos(y),math.sin(y),math.cos(z),math.sin(z); return np.array([[cy,0,sy],[0,1,0],[-sy,0,cy]])@np.array([[1,0,0],[0,cx,-sx],[0,sx,cx]])@np.array([[cz,-sz,0],[sz,cz,0],[0,0,1]])
CH={'uarm':'farm','farm':'hand','thigh':'calf','calf':'foot'}
def posed(o):
    R=[None]*len(names); Q=np.zeros((len(names),3)); base=np.array(o.get('hip',[0,H[0][1],0]))
    for k,n in enumerate(names):
        p=par[k]; Rp=R[p] if p>=0 else np.eye(3); Q[k]=base if p<0 else Q[p]+Rp@(H[k]-H[p])
        s=n[-1]; b=n[:-2]
        if b in CH and (b+'_'+s) in o: R[k]=rot(H[bi[CH[b]+'_'+s]]-H[k],o[b+'_'+s])
        elif n in o: R[k]=Rp@eul(*o[n])
        elif b=='hand': R[k]=R[p]
        elif b=='foot': R[k]=eul(0,.2 if s=='l' else -.2)
        else: R[k]=Rp
    return np.array(R),Q
SKIN=[(.55,.33,.22),(.36,.20,.12),(.22,.115,.065),(.44,.26,.165),(.62,.42,.31),(.12,.062,.04)]
SH=[(.035,.10,.34),(.52,.52,.50),(.03,.09,.30),(.34,.045,.045),(.50,.24,.05),(.045,.045,.05),(.05,.13,.08),(.48,.40,.13),(.20,.21,.24),(.04,.07,.18),(.30,.15,.19),(.42,.42,.37)]
TR=[(.03,.04,.08),(.05,.05,.055),(.22,.18,.12),(.10,.13,.20)]
def person(o,k,flag=None):
    R,Q=posed(o); Ps=[];Is=[];Cs=[];n0=0; sk=np.array(SKIN[k%6]); sh=np.array(SH[k%12]); tr=np.array(TR[(k*7)%4]); hr=np.array((.012,.009,.007)) if k%5 else np.array((.16,.09,.04))
    parts=['lo_head','lo_neck','lo_arms','lo_hands','lo_shirt','lo_trousers','lo_shoes','lo_hairShort' if k%4 else 'cap']
    for m in parts:
        M=mod[m]; W=M['W']/M['W'].sum(1,keepdims=True); P=np.zeros_like(M['P'])
        for j in range(4): b=M['J'][:,j]; P+=W[:,j:j+1]*(np.einsum('nij,nj->ni',R[b],M['P']-H[b])+Q[b])
        q=M['Q']; c=np.where((q==6)[:,None],sh,np.where((q==8)[:,None],tr,np.where(((q==5)|(q==11)|(q==12))[:,None],hr if m!='cap' else sh*.8,np.where(((q==9)|(q==10))[:,None],[.45,.45,.45],sk)))); c=np.where((q==7)[:,None],sh*1.3,c)
        if m=='lo_head': c=np.where(((q==2)|(q==3)|(q==4))[:,None],[.05,.04,.04],c)
        Ps.append(P);Is.append(M['I']+n0);Cs.append(c);n0+=len(P)
    if flag is not None:
        h=Q[bi['hand_r']]; x=np.linspace(0,1,9); y=np.linspace(0,1,4); d=np.array(o['farm_r'],float); d/=np.linalg.norm(d); d=np.array([d[0]*.3,1,d[2]*.3]); tip=h+d*1.25
        pole=[h+[-.012,0,0],h+[.012,0,0],tip+[.012,0,0],tip+[-.012,0,0]]; Ps.append(np.array(pole)); Is.append(np.array([[0,1,2],[0,2,3]])+n0); Cs.append(np.full((4,3),.5)); n0+=4
        G=np.array([[tip[0]-a*1.15,tip[1]-b*.72-.10*a+.07*math.sin(a*7),tip[2]+.10*math.sin(a*8+b*2)] for b in y for a in x]); I=[]
        for i in range(3):
            for j in range(8): a=i*9+j; I+= [[a,a+1,a+10],[a,a+10,a+9]]
        cc=np.array([flag[min(2,int(b*3))] for b in y for a in x]); Ps.append(G); Is.append(np.array(I)+n0); Cs.append(cc)
    P=B(np.concatenate(Ps)); I=np.concatenate(Is); C=np.concatenate(Cs); return P,I,C
seat_h=.50
def sit(**k): o=dict(hip=[0,seat_h,0],thigh_l=(.16,-.10,1),thigh_r=(-.16,-.10,1),calf_l=(.03,-1,-.10),calf_r=(-.03,-1,-.10)); o.update(k); return o
def std(**k): o=dict(thigh_l=(.05,-1,.02),thigh_r=(-.05,-1,.02),calf_l=(.02,-1,-.04),calf_r=(-.02,-1,-.04)); o['hip']=[0,H[0][1],.22]; o.update(k); return o
CALM=[sit(spine1=(.12,0),uarm_l=(.25,-1,.35),uarm_r=(-.25,-1,.35),farm_l=(-.25,-.25,1),farm_r=(.25,-.25,1)),sit(spine1=(.35,.1),uarm_l=(.2,-.8,.7),uarm_r=(-.2,-.8,.7),farm_l=(-.5,.1,.8),farm_r=(.5,.1,.8)),sit(spine1=(-.05,-.2),head=(0,.4),uarm_l=(.3,-1,.2),uarm_r=(-.3,-1,.2),farm_l=(-.8,.05,.6),farm_r=(.8,0,.6)),sit(spine1=(.1,.15),head=(.05,-.3),uarm_l=(.2,-.7,.7),uarm_r=(-.25,-1,.3),farm_l=(-.4,.9,.35),farm_r=(.2,-.3,1)),sit(spine1=(.2,0),uarm_l=(.3,-.6,.8),uarm_r=(-.3,-.6,.8),farm_l=(-.6,.65,.4),farm_r=(.6,.65,.4)),sit(spine1=(0,.1),head=(0,-.5),uarm_l=(.3,-1,.1),uarm_r=(-.3,-1,.4),farm_l=(.0,-.35,1),farm_r=(.1,-.1,1)),
 sit(spine1=(.05,-.1),uarm_l=(.7,-.4,.5),uarm_r=(-.3,-1,.3),farm_l=(-.2,1,.2),farm_r=(.4,-.2,1)),std(uarm_l=(.3,-1,.1),uarm_r=(-.3,-1,.1),farm_l=(-.2,-.7,.6),farm_r=(.2,-.7,.6))]
LOUD=[std(uarm_l=(.55,.9,.15),uarm_r=(-.55,.9,.15),farm_l=(.2,1,.1),farm_r=(-.2,1,.1),head=(-.2,0)),std(uarm_l=(.8,.5,.3),uarm_r=(-.8,.5,.3),farm_l=(.35,1,.1),farm_r=(-.35,1,.1),head=(-.15,.2)),std(uarm_l=(.35,.4,.8),uarm_r=(-.35,.4,.8),farm_l=(-.6,.8,.2),farm_r=(.6,.8,.2)),std(uarm_r=(-.4,.95,.1),farm_r=(-.05,1,.1),uarm_l=(.3,-1,.2),farm_l=(-.1,-.4,1),spine1=(0,.2)),std(uarm_l=(.4,-.5,.8),uarm_r=(-.4,-.5,.8),farm_l=(-.6,.6,.4),farm_r=(.6,.6,.4)),std(uarm_l=(1,.35,.0),uarm_r=(-1,.35,.0),farm_l=(.5,.9,.1),farm_r=(-.5,.9,.1),hip=[0,H[0][1]+.12,.22]),std(uarm_l=(.4,.9,.1),farm_l=(0,1,0),uarm_r=(-.8,.3,.4),farm_r=(.2,1,.1),spine1=(0,-.3)),sit(spine1=(.1,0),uarm_l=(.4,.2,.8),uarm_r=(-.4,.2,.8),farm_l=(-.6,.7,.3),farm_r=(.6,.7,.3))]
FL=[[(.8,.32,.03),(.75,.75,.72),(.03,.26,.08)],[(.02,.08,.4),(.75,.75,.75),(.6,.03,.05)],[(.75,.55,.03),(.02,.25,.12),(.75,.55,.03)],[(.02,.16,.5),(.02,.16,.5),(.75,.6,.1)]]
def mat(n,col=None,rough=.7,emit=None,estr=0,attr=False,metal=0,noise=0):
    m=bpy.data.materials.new(n); m.use_nodes=True; nt=m.node_tree; b=next(x for x in nt.nodes if x.type=='BSDF_PRINCIPLED'); b.inputs['Roughness'].default_value=rough; b.inputs['Metallic'].default_value=metal
    if attr:
        a=nt.nodes.new('ShaderNodeVertexColor'); a.layer_name='Col'; src=a.outputs[0]; nt.links.new(src,b.inputs['Base Color'])
        if noise:
            t=nt.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=.9; t.inputs['Detail'].default_value=8; g=nt.nodes.new('ShaderNodeNewGeometry'); nt.links.new(g.outputs['Position'],t.inputs['Vector']); mr=nt.nodes.new('ShaderNodeMapRange'); mr.inputs['To Min'].default_value=1-noise; mr.inputs['To Max'].default_value=1+noise*.4; nt.links.new(t.outputs[0],mr.inputs[0]); mx=nt.nodes.new('ShaderNodeVectorMath'); mx.operation='SCALE'; nt.links.new(src,mx.inputs[0]); nt.links.new(mr.outputs[0],mx.inputs['Scale']); nt.links.new(mx.outputs[0],b.inputs['Base Color'])
    elif col: b.inputs['Base Color'].default_value=(*col,1)
    if emit: b.inputs['Emission Color'].default_value=(*emit,1); b.inputs['Emission Strength'].default_value=estr
    return m
def mesh(name,P,F,mt,C=None,smooth=False):
    me=bpy.data.meshes.new(name); me.from_pydata([],[],[]) if False else None; P=np.asarray(P,'f4'); F=np.asarray(F,'i4'); me.vertices.add(len(P)); me.vertices.foreach_set('co',P.ravel()); k=F.shape[1]; me.loops.add(F.size); me.loops.foreach_set('vertex_index',F.ravel()); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start',np.arange(0,F.size,k,dtype='i4')); me.update(calc_edges=True)
    if C is not None: at=me.color_attributes.new('Col','FLOAT_COLOR','POINT'); at.data.foreach_set('color',np.concatenate([C,np.ones((len(C),1))],1).astype('f4').ravel())
    if smooth: me.polygons.foreach_set('use_smooth',np.ones(len(F),bool))
    me.materials.append(mt); o=bpy.data.objects.new(name,me); return o
mP=mat('people',attr=True,rough=.75); mS=mat('seat',attr=True,rough=.38); mC=mat('conc',attr=True,rough=.88,noise=.35)
pool=bpy.data.collections.new('pool'); NC=12
P0=CALM if mood=='calm' else LOUD
for i,o in enumerate(P0):
    for c in range(NC):
        fl=FL[c%4] if (mood=='loud' and i==0 and c in(0,5)) else None; pp=person(o,c*5+i*7 if False else c+ (i%2)*0,fl); ob=mesh(f'p{i:02d}{c:02d}',pp[0],pp[1],mP,pp[2],True); pool.objects.link(ob)
log('people',len(pool.objects))
# a seat
def box(c,s): c=np.array(c);s=np.array(s)/2; P=np.array([[x,y,z] for x in(-1,1) for y in(-1,1) for z in(-1,1)])*s+c; F=[[0,1,3,2],[4,6,7,5],[0,4,5,1],[2,3,7,6],[0,2,6,4],[1,5,7,3]]; return P,np.array(F)
def join(L):
    P=[];F=[];n=0
    for p,f in L: P.append(p);F.append(f+n);n+=len(p)
    return np.concatenate(P),np.concatenate(F)
seats=bpy.data.collections.new('seats'); SC={'bowl':[(.85,.17,.02),(.02,.10,.42),(.62,.62,.62)],'oval':[(.02,.20,.10),(.60,.60,.58),(.025,.12,.38)]}[design]
for k,c in enumerate(SC):
    p,f=join([box((0,.42,.02),(.44,.05,.40)),box((0,.66,-.19),(.44,.44,.045)),box((0,.2,-.12),(.06,.4,.06))]); o=mesh(f's{k}',B(p),f,mS,np.tile(np.array(c)*rng.uniform(.9,1.1),(len(p),1))); seats.objects.link(o)
def inst(name,pts,yaw,idx,scale,coll):
    me=bpy.data.meshes.new(name); me.vertices.add(len(pts)); me.vertices.foreach_set('co',B(np.asarray(pts)).astype('f4').ravel()); 
    for n,t,v in(('yaw','FLOAT',yaw),('idx','INT',idx),('scl','FLOAT',scale)): a=me.attributes.new(n,t,'POINT'); a.data.foreach_set('value',np.asarray(v))
    ob=bpy.data.objects.new(name,me); sc.collection.objects.link(ob); g=bpy.data.node_groups.new(name,'GeometryNodeTree'); g.interface.new_socket('G',in_out='INPUT',socket_type='NodeSocketGeometry'); g.interface.new_socket('G',in_out='OUTPUT',socket_type='NodeSocketGeometry'); N=g.nodes; gi=N.new('NodeGroupInput'); go=N.new('NodeGroupOutput'); ip=N.new('GeometryNodeInstanceOnPoints'); ci=N.new('GeometryNodeCollectionInfo'); ci.inputs[0].default_value=coll; ci.inputs['Separate Children'].default_value=True; ci.inputs['Reset Children'].default_value=True
    def attr(n,t): a=N.new('GeometryNodeInputNamedAttribute'); a.data_type=t; a.inputs[0].default_value=n; return next(o for o in a.outputs if o.enabled and o.name=='Attribute')
    cx=N.new('ShaderNodeCombineXYZ'); L=g.links; L.new(attr('yaw','FLOAT'),cx.inputs[2]); L.new(gi.outputs[0],ip.inputs['Points']); L.new(ci.outputs[0],ip.inputs['Instance']); ip.inputs['Pick Instance'].default_value=True; L.new(attr('idx','INT'),ip.inputs['Instance Index']); L.new(cx.outputs[0],ip.inputs['Rotation']); L.new(attr('scl','FLOAT'),ip.inputs['Scale']); L.new(ip.outputs[0],go.inputs[0]); m=ob.modifiers.new('g','NODES'); m.node_group=g; return ob
# ------------------------------------------------ structure
R=70.; at=lambda r,y,a:np.stack([np.sin(a)*r,np.broadcast_to(y,np.shape(np.sin(a)*r)),np.cos(a)*r],-1)
VP,VF,VC=[],[],[]; nv=0
def quad(p,c):
    global nv; VP.extend(p); VF.append([nv,nv+1,nv+2,nv+3]); VC.extend([c]*4); nv+=4
def ring(prof,c,N=192,gap=None,mt=None):
    a=np.linspace(0,TAU,N+1)
    for (r0,y0),(r1,y1) in zip(prof[:-1],prof[1:]):
        for i in range(N):
            if gap and gap((a[i]+a[i+1])/2): continue
            quad([at(r0,y0,a[i]),at(r0,y0,a[i+1]),at(r1,y1,a[i+1]),at(r1,y1,a[i])],c)
CON=(.42,.42,.40); DK=(.10,.11,.12); WH=(.72,.73,.72)
TI=[dict(r=79.5,y=1.7,n=18,d=.84,h=.41),dict(r=91.0,y=14.6,n=20,d=.82,h=.56)] if design=='bowl' else [dict(r=79.5,y=1.5,n=16,d=.86,h=.42)]
def frac(a): return (a%TAU)/TAU
NB=48
def gap0(a):
    if design=='bowl': return False
    f=(a%TAU)/TAU*360; return 205<f<255 or 285<f<335 or 20<f<62   # grass banks
def tier(t,ti):
    pts=[];yaw=[];sid=[]; r=t['r'];y=t['y']; ring([(r,0 if ti==0 else y-1.6),(r,y+.95 if ti else y+.8)],CON if ti==0 else WH,gap=gap0)
    for i in range(t['n']):
        r0=r+i*t['d'];y0=y+i*t['h']; ring([(r0,y0-t['h'] if i else y0),(r0,y0),(r0+t['d'],y0)],(.34,.34,.33),gap=gap0)
        n=int(TAU*(r0+.5)/.52); a=(np.arange(n)+.5)/n*TAU; f=(a/TAU*NB)%1; w=.52/(TAU*r0/NB); k=(f>w)&(f<1-w)
        if ti==0 and 6<=i<=9: g2=(np.floor(a/TAU*NB)%3==1)&(f>.36)&(f<.64); k&=~g2
        k&=~np.array([gap0(q) for q in a]); a=a[k]; pts.append(at(r0+(.45 if i else .62),y0,a)); yaw.append(a+math.pi); sid.append((np.floor(a/TAU*NB/4).astype(int)+ti)%3)
    if ti==0: # dark ways out of the stand
        for b in range(NB):
            if b%3!=1: continue
            a0=(b+.37)/NB*TAU;a1=(b+.63)/NB*TAU; ra=r+6*t['d'];ya=y+6*t['h'];rb=r+10*t['d'];yb=y+10*t['h']
            if gap0(a0): continue
            quad([at(ra,ya-.4,a0),at(ra,ya-.4,a1),at(rb,ya-.4,a1),at(rb,ya-.4,a0)],(.2,.2,.2)); quad([at(rb-.4,ya-.4,a0),at(rb-.4,ya-.4,a1),at(rb-.4,yb+.5,a1),at(rb-.4,yb+.5,a0)],(.012,.013,.015)); 
            for s in(a0,a1): quad([at(ra,ya-.4,s),at(rb,ya-.4,s),at(rb,yb+.5,s),at(ra,ya+.6,s)],WH)
    return np.concatenate(pts),np.concatenate(yaw),np.concatenate(sid)
ALL=[tier(t,i) for i,t in enumerate(TI)]
rl=[] # rails
mR=mat('rail',(.55,.57,.6),rough=.35,metal=.8); mG=mat('glass',(.02,.03,.04),rough=.06,metal=.2); mW=mat('warm',(.8,.7,.5),emit=(1,.72,.42),estr={'day':.22,'dusk':.42,'night':.45}[tm])
def tube(name,p,rad,mt):
    c=bpy.data.curves.new(name,'CURVE'); c.dimensions='3D'; c.bevel_depth=rad; c.bevel_resolution=1
    for q in p:
        q=B(np.asarray(q)); s=c.splines.new('POLY'); s.points.add(len(q)-1); s.points.foreach_set('co',np.concatenate([q,np.ones((len(q),1))],1).ravel())
    o=bpy.data.objects.new(name,c); c.materials.append(mt); sc.collection.objects.link(o); return o
aa=np.linspace(0,TAU,361)
if design=='bowl':
    t0,t1=TI; e0=t0['r']+t0['n']*t0['d']; ye0=t0['y']+t0['n']*t0['h']; e1=t1['r']+t1['n']*t1['d']; ye1=t1['y']+t1['n']*t1['h']
    ring([(e0,ye0),(e0,10.2)],(.25,.26,.27)); ring([(e0,10.2),(92.6,10.2)],CON); ring([(92.6,13.0),(91,13.0)],WH); ring([(e1,ye1),(e1,ye1+3.0)],(.20,.22,.24))
    # hospitality boxes behind glass
    BX=[];BY=[]
    for b in range(144):
        a0=(b+.03)/144*TAU;a1=(b+.97)/144*TAU; lit=rng.random()<.42
        r_=95.6 if lit else 92.8
        o=mesh('gl',B(np.array([at(r_,10.3,a0),at(r_,10.3,a1),at(r_,12.95,a1),at(r_,12.95,a0)])),[[0,1,2,3]],mW if lit else mG); sc.collection.objects.link(o)
        if lit:
            quad([at(92.7,10.25,a0),at(92.7,10.25,a1),at(95.7,10.25,a1),at(95.7,10.25,a0)],(.20,.12,.07)); quad([at(92.7,12.98,a0),at(92.7,12.98,a1),at(95.7,12.98,a1),at(95.7,12.98,a0)],(.5,.45,.38))
            for w_ in(a0,a1): quad([at(92.7,10.25,w_),at(95.7,10.25,w_),at(95.7,13,w_),at(92.7,13,w_)],(.45,.40,.33))
            for q in range(rng.integers(2,7)): BX.append((93.1+rng.random()*1.6,a0+(a1-a0)*(.1+.8*rng.random())))
            quad([at(95.5,11.3,a0+(a1-a0)*.30),at(95.5,11.3,a0+(a1-a0)*.62),at(95.5,12.4,a0+(a1-a0)*.62),at(95.5,12.4,a0+(a1-a0)*.30)],(.03,.10,.16))
    bx=np.array(BX); BOXP=(at(bx[:,0],10.27,bx[:,1]),bx[:,1]+math.pi+rng.normal(0,.7,len(bx)))
    tube('r1',[at(91.05,16.1,aa),at(91.05,15.7,aa)],.035,mR); tube('r0',[at(79.5,2.95,aa),at(79.5,2.72,aa)],.03,mR)
    # roof: ribs, purlins, membrane
    mM=mat('membrane',(.46,.48,.50),rough=.6); mM.node_tree.nodes['Principled BSDF'].inputs['Transmission Weight'].default_value=0
    N=64; sub=6; P=[];F=[]; ys=ye1+4.2; rr=[82.5,88,94,100,106,112]; yy=[ys+.9,ys+1.7,ys+2.0,ys+1.8,ys+1.1,ys-.2]
    for i in range(N*sub+1):
        a=i/(N*sub)*TAU; w=math.sin(math.pi*(i%sub)/sub)
        for r_,y_ in zip(rr,yy): P.append(at(r_-w*(1.2 if r_==82.5 else 0),y_-w*.85,a))
    for i in range(N*sub):
        for j in range(5): q=i*6+j; F.append([q,q+1,q+7,q+6])
    mm=mM.node_tree; b=mm.nodes['Principled BSDF']; tr=mm.nodes.new('ShaderNodeBsdfTranslucent'); tr.inputs[0].default_value=(.42,.45,.48,1); mx=mm.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.22; ou=next(n for n in mm.nodes if n.type=='OUTPUT_MATERIAL'); mm.links.new(b.outputs[0],mx.inputs[1]); mm.links.new(tr.outputs[0],mx.inputs[2]); mm.links.new(mx.outputs[0],ou.inputs[0])
    sc.collection.objects.link(mesh('roof',B(np.array(P)),F,mM,None,True)); st=[];br=[]
    for i in range(N):
        a=i/N*TAU; up=[at(r_,y_+.05,a) for r_,y_ in zip(rr,yy)]; dn=[at(r_,y_-d,a) for r_,y_,d in zip(rr,yy,(.5,1.5,2.1,2.2,1.8,1.0))]; st+=[up,dn]; z=[]
        for u,d in zip(up,dn): z+=[u,d]
        br.append(z); br.append([at(112,0,a),at(112,yy[-1],a)])
    tube('purl',[at(r_,y_-.18,aa) for r_,y_ in zip([85,88,91,94,97,100,103,106,109],np.interp([85,88,91,94,97,100,103,106,109],rr,yy))],.09,mR); tube('ribs',st,.16,mR); tube('brace',br,.08,mR); tube('edge',[at(82.4,yy[0]-.1,aa),at(82.4,yy[0]-1.1,aa)],.13,mR)
    ring([(112,0),(112,ye1+1)],(.35,.36,.37)); ztop=ys+4
    # ribbon display on the upper tier
    tx=Image.new('RGB',(8192,64),(6,28,22)); d=ImageDraw.Draw(tx); ft=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',42); x=20
    for i in range(40):
        for s,c in(('PAVILION END',(250,240,215)),('MONSOON TEA',(120,220,170)),('KITE MOBILE',(140,190,255)),('SAFFRON BANK',(255,170,70))): d.text((x,6),s,font=ft,fill=c); x+=d.textlength(s,font=ft)+90
    im=S+'ribbon.png'; tx.save(im); m=bpy.data.materials.new('rib'); m.use_nodes=True; nt=m.node_tree; t=nt.nodes.new('ShaderNodeTexImage'); t.image=bpy.data.images.load(im); e=nt.nodes.new('ShaderNodeEmission'); e.inputs[1].default_value={'day':.9,'dusk':1.1,'night':1.0}[tm]; nt.links.new(t.outputs[0],e.inputs[0]); nt.links.new(e.outputs[0],next(n for n in nt.nodes if n.type=='OUTPUT_MATERIAL').inputs[0])
    n=288; P=[];F=[];U=[]
    for i in range(n): a0=i/n*TAU;a1=(i+1)/n*TAU; q=len(P); P+=[at(90.93,13.25,a0),at(90.93,13.25,a1),at(90.93,14.45,a1),at(90.93,14.45,a0)]; F.append([q,q+1,q+2,q+3]); u0=1-(i%48)/48;u1=1-(i%48+1)/48; U+=[(u0,0),(u1,0),(u1,1),(u0,1)]
    o=mesh('ribbon',B(np.array(P)),F,m); uv=o.data.uv_layers.new(); uv.data.foreach_set('uv',np.array(U,'f4').ravel()); sc.collection.objects.link(o)
else:
    t0=TI[0]; e0=t0['r']+t0['n']*t0['d']; ye0=t0['y']+t0['n']*t0['h']; ring([(e0,ye0),(e0,ye0+2.6),(e0+5,ye0+2.6)],WH,gap=gap0); tube('r0',[at(79.5,2.3,aa[k:k+2]) for k in range(360) if not gap0(aa[k])],.03,mR)
    grass=mat('bank',(.075,.17,.03),rough=.95); P=[];F=[]; nn=360; rs=[78,80,84,90,97,103,118]; hs=[0,.5,2.0,4.2,6.0,6.2,2]
    for i in range(nn+1): P+=[at(r,h+.15*math.sin(i*.9)*(j>1),i/nn*TAU) for j,(r,h) in enumerate(zip(rs,hs))]
    for i in range(nn):
        if gap0((i+.5)/nn*TAU):
            for j in range(6): q=i*7+j; F.append([q,q+1,q+8,q+7])
    sc.collection.objects.link(mesh('bank',B(np.array(P)),F,grass,None,True))
    # pavilion: three storeys, balconies, pitched roof, clock turret
    mBk=mat('brick',(.36,.13,.07),rough=.85); mWh=mat('white',(.78,.78,.74),rough=.6); mRf=mat('tiles',(.17,.06,.04),rough=.8); mWd=mat('dark',(.02,.025,.03),rough=.15)
    def put(c,s,m,yaw,r0): 
        p,f=box(c,s); ca,sa=math.cos(yaw),math.sin(yaw); X=p[:,0]*ca+(p[:,2]+r0)*sa; Z=-p[:,0]*sa+(p[:,2]+r0)*ca; sc.collection.objects.link(mesh('b',B(np.stack([X,p[:,1],Z],1)),f,m))
    for yaw,wd in((math.radians(150),46),(math.radians(0),30)):
        r0=99; put((0,10,8),(wd,20,10),mBk,yaw,r0)
        for f in range(3):
            y=8.6+f*4.0
            if y>17: break
            put((0,y,1.2),(wd+1.5,.28,5),mWh,yaw,r0); put((0,y+1.0,-1.2),(wd+1.5,.07,.07),mWh,yaw,r0)
            for i in range(int(wd/3.2)+1): put((-wd/2+i*3.2,y+1.9,-1.1),(.22,3.8,.22),mWh,yaw,r0); put((-wd/2+i*3.2+1.6,y+1.7,2.95),(2.1,2.7,.12),mWd if (i+f)%3 else mW,yaw,r0)
        put((0,20.4,3),(wd+3,.5,14),mWh,yaw,r0); p=np.array([[-wd/2-1.5,20.6,-4],[wd/2+1.5,20.6,-4],[wd/2-3,26,4],[-wd/2+3,26,4],[-wd/2-1.5,20.6,12],[wd/2+1.5,20.6,12]],float); ca,sa=math.cos(yaw),math.sin(yaw); X=p[:,0]*ca+(p[:,2]+r0)*sa;Z=-p[:,0]*sa+(p[:,2]+r0)*ca; me=bpy.data.meshes.new('rf'); me.from_pydata(B(np.stack([X,p[:,1],Z],1)).tolist(),[],[[0,1,2,3],[4,5,2,3],[0,3,4],[1,5,2]]); me.materials.append(mRf); sc.collection.objects.link(bpy.data.objects.new('rf',me)); put((0,28,4),(4,6,4),mWh,yaw,r0); put((0,28.4,1.95),(2.2,2.2,.1),mWd,yaw,r0)
        q=[at(e0+.8,ye0+.1,yaw+k*.012) for k in range(-18,19)]
    # trees
    leaf=[mat('leaf%d'%i,c,rough=.8) for i,c in enumerate([(.035,.10,.018),(.055,.13,.022),(.025,.075,.02)])]; tc=bpy.data.collections.new('trees')
    for k in range(6):
        n=17000; r=np.random.default_rng(k); bl=[(r.normal(0,2.0),6.5+r.random()*5.5,r.normal(0,2.0),1.6+r.random()*1.8) for _ in range(13)]; idx=r.integers(0,13,n); d=r.normal(size=(n,3)); d/=np.linalg.norm(d,axis=1,keepdims=True); c=np.array([[b[0],b[1],b[2]] for b in bl])[idx]+d*np.array([b[3] for b in bl])[idx][:,None]*(.75+.3*r.random((n,1))); u=r.normal(size=(n,3)); u/=np.linalg.norm(u,axis=1,keepdims=True); v=np.cross(u,d); s=.13+.10*r.random((n,1)); P=np.stack([c-u*s-v*s,c+u*s-v*s,c+u*s+v*s,c-u*s+v*s],1).reshape(-1,3); o=mesh('t%d'%k,B(P),np.arange(n*4).reshape(-1,4),leaf[k%3]); tc.objects.link(o)
        tk,tf=box((0,3.5,0),(.5,7,.5)); 
    n=230; a=rng.random(n)*TAU; r=106+rng.random(n)*45; inst('trees_i',at(r,-1.0,a),a*7,rng.integers(0,6,n),.95+rng.random(n)*.9,tc)
    ztop=30
    # floodlight masts
    for i in range(6):
        a=(i+.5)/6*TAU; tube('mast',[[at(112,0,a),at(112,50,a)]],.55,mR)
o=mesh('struct',B(np.array(VP)),VF,mC,np.array(VC)); sc.collection.objects.link(o)
# floodlights
lampE={'day':0,'dusk':18,'night':40}[tm]; mL=mat('lamp',(.8,.8,.8),emit=(1,.97,.9) if lampE else (.4,.42,.45),estr=lampE or .05)
if design=='bowl':
    L=[box((0,0,0),(1.0,.42,.2))]
    P=[];F=[]
    for i in range(192):
        if i%6 in(0,5): continue
        a=(i+.5)/192*TAU; p,f=box((0,0,0),(1.7,.55,.25)); X=p[:,0]*math.cos(a)+(p[:,2]+82.6)*math.sin(a); Z=-p[:,0]*math.sin(a)+(p[:,2]+82.6)*math.cos(a); F.append(f+len(P)*8); P.append(np.stack([X,p[:,1]+yy[0]-.75,Z],1))
    sc.collection.objects.link(mesh('lamps',B(np.concatenate(P)),np.concatenate(F),mL))
else:
    P=[];F=[]
    for i in range(6):
        a=(i+.5)/6*TAU
        for r_ in range(6):
            for c_ in range(9):
                p,f=box(((c_-4)*1.25,53+(r_-2.5)*1.25,0),(.95,.95,.3)); X=p[:,0]*math.cos(a)+(p[:,2]+111.3)*math.sin(a); Z=-p[:,0]*math.sin(a)+(p[:,2]+111.3)*math.cos(a); F.append(f+len(P)*8); P.append(np.stack([X,p[:,1],Z],1))
    sc.collection.objects.link(mesh('lamps',B(np.concatenate(P)),np.concatenate(F),mL))
# people and seats
pts=np.concatenate([a[0] for a in ALL]); yaw=np.concatenate([a[1] for a in ALL]); sid=np.concatenate([a[2] for a in ALL]); inst('seats_i',pts,yaw,sid,np.ones(len(pts)),seats)
r2=np.random.default_rng(9); n=len(pts); blk=np.floor(yaw/TAU*NB*2); full=(.90 if design=='bowl' else .74)-.25*(np.sin(blk*12.9)*.5+.5)**6; k=r2.random(n)<full; jy=r2.normal(0,.22,n); cl=r2.integers(0,NC,n); ps=np.where(r2.random(n)<.06,7,r2.integers(0,7,n)); sc_=r2.normal(1.0,.055,n)-(r2.random(n)<.1)*.22; inst('people_i',pts[k],(yaw+jy)[k],(ps*NC+cl)[k],sc_[k],pool)
if design=='bowl': n=len(BOXP[0]); inst('box_i',BOXP[0],BOXP[1],7*NC+r2.integers(0,NC,n) if mood=='calm' else 4*NC+r2.integers(0,NC,n),np.ones(n),pool)
if design!='bowl':
    n=1500; a=r2.random(n*3)*TAU; a=a[[gap0(q) for q in a]][:n]; u=r2.random(len(a)); r=81+u*21; h=np.interp(r,rs,hs); ps=np.where(r2.random(len(a))<.45,7,r2.integers(0,7,len(a))); inst('bank_i',at(r,h-np.where(ps==7,0,.38) if mood=='calm' else h,a),a+math.pi+r2.normal(0,.35,len(a)),ps*NC+r2.integers(0,NC,len(a)),r2.normal(1,.05,len(a)),pool)
log('seats',len(pts),'people',int(k.sum()))
g=mesh('ground',B(np.array([[-78,0,-78],[-78,0,78],[78,0,78],[78,0,-78]],float)),[[0,1,2,3]],mat('turf',(.07,.17,.03),rough=.95)); sc.collection.objects.link(g)
g=mesh('outer',B(np.array([[-300,-.1,-300],[-300,-.1,300],[300,-.1,300],[300,-.1,-300]],float)),[[0,1,2,3]],mat('outer',(.09,.12,.05) if design!='bowl' else (.2,.2,.19),rough=.95)); sc.collection.objects.link(g)
# ------------------------------------------------ light
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; nt=w.node_tree; bg=next(n for n in nt.nodes if n.type=='BACKGROUND')
SUN={'day':((-38,62,-34),(1,.955,.87),4.6,.012),'dusk':((-62,24,30),(1,.60,.32),3.0,.02)}
if tm in SUN:
    p,c,e,an=SUN[tm]; f={'day':'kloofendal_48d_partly_cloudy_puresky','dusk':'belfast_sunset_puresky'}[tm]; t=nt.nodes.new('ShaderNodeTexEnvironment'); t.image=bpy.data.images.load(S+f'hdr/{f}.hdr'); mp=nt.nodes.new('ShaderNodeMapping'); tc_=nt.nodes.new('ShaderNodeTexCoord'); nt.links.new(tc_.outputs['Generated'],mp.inputs[0]); nt.links.new(mp.outputs[0],t.inputs[0]); nt.links.new(t.outputs[0],bg.inputs[0]); bg.inputs[1].default_value={'day':.85,'dusk':1.0}[tm]
    from mathutils import Vector
    l=bpy.data.lights.new('sun','SUN'); l.energy=e; l.color=c; l.angle=an; so=bpy.data.objects.new('sun',l); so.rotation_euler=(-Vector(B(np.array(p,float)))).to_track_quat('-Z','Y').to_euler(); sc.collection.objects.link(so)
else: bg.inputs[0].default_value=(.010,.016,.034,1); bg.inputs[1].default_value=1.0
if tm!='day': # spill from the floodlights on to the crowd
    from mathutils import Vector
    for i in range(12):
        a=(i+.5)/12*TAU; l=bpy.data.lights.new('fl','AREA'); l.shape='DISK'; l.size=7; l.energy={'dusk':3500,'night':7600}[tm]; l.color=(.93,.96,1); q=bpy.data.objects.new('fl',l); p=B(at(60,34,a)); q.location=p; q.rotation_euler=(Vector(B(at(100,12,a)))-Vector(p)).to_track_quat('-Z','Y').to_euler(); q.visible_camera=False; sc.collection.objects.link(q)
# ------------------------------------------------ camera
cd=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cd); sc.collection.objects.link(co); sc.camera=co; co.location=(0,0,8); co.rotation_euler=(math.pi/2,0,0); cd.type='PANO'; cd.panorama_type='EQUIRECTANGULAR'
LA0,LA1=-8.0,25.75; cd.latitude_min=math.radians(LA0); cd.latitude_max=math.radians(LA1); cd.longitude_min=-math.pi; cd.longitude_max=math.pi
sc.render.engine='CYCLES'; c=sc.cycles; c.device='CPU'; c.samples=SPP; c.use_adaptive_sampling=True; c.adaptive_threshold=.03; c.max_bounces=4; c.diffuse_bounces=3; c.glossy_bounces=2; c.transmission_bounces=2; c.caustics_reflective=False; c.caustics_refractive=False; c.sample_clamp_indirect=4; c.use_denoising=True; c.denoiser='OPENIMAGEDENOISE'; c.pixel_filter_type='BLACKMAN_HARRIS'; c.filter_width=1.2
sc.render.use_persistent_data=True; sc.render.film_transparent=True; sc.render.resolution_x=WID; sc.render.resolution_y=round(WID*(LA1-LA0)/360); sc.view_settings.view_transform='Standard'; sc.render.image_settings.file_format='OPEN_EXR'; sc.render.image_settings.color_mode='RGBA'; sc.render.image_settings.color_depth='16'
if X1-X0<1: sc.render.use_border=True; sc.render.use_crop_to_border=True; sc.render.border_min_x=X0; sc.render.border_max_x=X1; sc.render.border_min_y=0; sc.render.border_max_y=1
sc.render.filepath=out; log('render'); bpy.ops.render.render(write_still=True); log('done')
