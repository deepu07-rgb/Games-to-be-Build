import numpy as np, json, gzip, os, math
import os
D=os.environ.get('MPFB','mpfb2/src/mpfb/data/')  # data folder of github.com/makehumancommunity/mpfb2
S=os.environ.get('WORK','work/')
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
def build(eth,muscle,weight,extra=()):
    W=V.copy()
    for k,w in eth.items(): app(W,f'macrodetails/{k}-male-young',w)
    for m,mw in muscle.items():
        for q,qw in weight.items(): app(W,f'macrodetails/universal-male-young-{m}muscle-{q}weight',mw*qw)
    for n,w in extra: app(W,n,w)
    W=W/10
    gy=W[grp('body')][:,1].min(); W[:,1]-=gy
    return W
M=[('chin/chin-jaw-drop-decr',.0)]
def opt(l):
    return [(n,w) for n,w in l if os.path.exists(D+'targets/'+n+'.target.gz')]
BUILDS=[build({'caucasian':.55,'african':.15,'asian':.30},{'average':.4,'max':.6},{'average':1},opt([('head/head-square',.45),('chin/chin-prominent-incr',.5),('chin/chin-width-incr',.5),('chin/chin-height-incr',.3),('chin/chin-prominent-in',.0),('eyebrows/eyebrows-trans-down',.7),('eyebrows/eyebrows-trans-forward',.4),('forehead/forehead-nubian-decr',.3),('nose/nose-scale-horiz-incr',.25),('nose/nose-hump-incr',.35),('neck/neck-scale-horiz-incr',.6),('neck/neck-scale-depth-incr',.4),('head/head-age-incr',.35)])),
        build({'caucasian':.9,'asian':.1},{'average':.7,'max':.3},{'average':.6,'min':.4},opt([('head/head-rectangular',.6),('chin/chin-prominent-incr',.6),('chin/chin-width-incr',.4),('eyebrows/eyebrows-trans-down',.9),('eyebrows/eyebrows-trans-forward',.5),('nose/nose-scale-vert-incr',.4),('nose/nose-hump-incr',.5),('neck/neck-scale-horiz-incr',.4),('head/head-age-incr',.45),('cheek/l-cheek-volume-decr',.5),('cheek/r-cheek-volume-decr',.5)])),
        build({'african':.8,'caucasian':.2},{'max':.9,'average':.1},{'average':.75,'max':.25},opt([('head/head-square',.6),('chin/chin-width-incr',.6),('eyebrows/eyebrows-trans-down',.6),('neck/neck-scale-horiz-incr',.8),('neck/neck-scale-depth-incr',.5),('head/head-age-incr',.3)]))]
B0=BUILDS[0]
def J(n,W=B0): return W[grp(n)].mean(0)
