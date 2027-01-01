"""Turns the game's player file, assets/body.json, into files a 3D program can open: players.blend and players.glb.
usage: python export_model.py [folder]        (needs: pip install bpy numpy)
   or: blender -b --factory-startup -P export_model.py -- [folder]"""
import base64, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy as np
from mathutils import Vector
from common import *

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ([] if bpy.app.background and 'blender' in os.path.basename(sys.argv[0]).lower() else sys.argv[1:])
OUT = os.path.abspath(args[0]) if args else HERE
os.makedirs(OUT, exist_ok=True)
js = json.load(open(os.path.join(GAME, 'assets', 'body.json')))
raw = base64.b64decode(js['bin'])
get = lambda t, at, n: np.frombuffer(raw, t, n, at)
toB = lambda a: np.stack([a[:, 0], -a[:, 2], a[:, 1]], 1)  # the game has Y up, Blender has Z up

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene

# ---- materials: only for looking at. In the game each team, skin tone and sponsor is painted by js/rig.js
def image(name):
    i = bpy.data.images.load(os.path.join(GAME, 'assets', name)); i.pack(); return i
skin, bits = image('skin_sa.webp'), image('bits.webp')
mats = []
for k in KINDS:
    m = bpy.data.materials.new(k); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*COLOUR[k], 1); b.inputs['Roughness'].default_value = .6; m.diffuse_color = (*COLOUR[k], 1)
    if k in ('skin', 'lips', 'eyes', 'hair'):
        t = nt.nodes.new('ShaderNodeTexImage'); t.image = bits if k == 'hair' else skin; t.location = (-400, 200)
        nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        if k == 'hair': nt.links.new(t.outputs['Alpha'], b.inputs['Alpha'])
    mats.append(m)

# ---- skeleton
arm = bpy.data.objects.new('Skeleton', bpy.data.armatures.new('Skeleton')); sc.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='EDIT')
heads, kids = [], {}
for i, (n, p, o) in enumerate(js['bones']):
    heads.append(np.array(o) + (heads[p] if p >= 0 else 0)); kids.setdefault(p, []).append(i)
eb = []
pts = js['points']
for i, (n, p, o) in enumerate(js['bones']):
    e = arm.data.edit_bones.new(n); h = heads[i]; c = [k for k in kids.get(i, []) if not js['bones'][k][0].startswith(('thigh', 'clav', 'thumb', 'index', 'ring', 'little'))]
    s = n[-1]; end = {**{f + '3_' + s: f'f{i}4_{s}' for i, f in enumerate(('thumb', 'index', 'middle', 'ring', 'little'), 1)}, 'toe_' + s: 'toeTip_' + s}.get(n)
    t = heads[c[0]] if c else np.array(pts[end]) if end else h + np.array([0, .18, .0])
    e.head, e.tail = Vector(toB(h[None])[0]), Vector(toB(t[None])[0])
    if p >= 0: e.parent = eb[p]
    eb.append(e)
bpy.ops.object.mode_set(mode='OBJECT'); arm.show_in_front = True; arm.data.display_type = 'STICK'

# ---- parts
names = [b[0] for b in js['bones']]
group = {n: g for g, l in PARTS.items() for n in l}
cols = {}
for g in PARTS:
    cols[g] = bpy.data.collections.new(g); sc.collection.children.link(cols[g])
for name, p in js['parts'].items():
    n = p['n']; lo, sz = np.array(p['lo']), np.array(p['sz'])
    P = lo + get('<u2', p['P'], n * 3).reshape(-1, 3) / 65535 * sz
    N = get('i1', p['N'], n * 3).reshape(-1, 3) / 127.
    U = get('<u2', p['U'], n * 2).reshape(-1, 2) / 65535
    U = np.column_stack([U[:, 0], 1 - U[:, 1]])  # the game counts texture height from the top
    A = get('u1', p['A'], n * 3).reshape(-1, 3)
    J = get('u1', p['J'], n * 4).reshape(-1, 4); W = get('u1', p['W'], n * 4).reshape(-1, 4) / 255.
    I = get('<u2', p['I'], p['ni']).astype(int).reshape(-1, 3)
    def moves(d):
        b = d['b']; return get('<i2' if b == 2 else 'i1', d['at'], d['n'] * n * 3).reshape(d['n'], n, 3) * (d['s'] / (32767 if b == 2 else 127))
    keys = list(zip(BUILDS, moves(p['D']))) + (list(zip(FACES, moves(p['F']))) if 'F' in p else [])
    # the game stores a point once for each texture edge it lies on. Joined here, so that sculpting does not tear the mesh
    full = np.zeros((n, len(names))); [np.add.at(full, (np.arange(n), J[:, c]), W[:, c]) for c in range(4)]
    cell = np.round(np.concatenate([P] + [d for _, d in keys], 1) / 4e-5).astype(int)
    _, first, join = np.unique(np.concatenate([cell, np.round(full * 50).astype(int)], 1), axis=0, return_index=True, return_inverse=True)
    join = join.ravel(); F = join[I]; ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])
    _, once = np.unique(np.sort(F, 1), axis=0, return_index=True); keep = np.zeros(len(F), bool); keep[once] = True; ok &= keep
    F, C = F[ok], I[ok]
    me = bpy.data.meshes.new(name); me.from_pydata(toB(P[first]).tolist(), [], F.tolist())
    ob = bpy.data.objects.new(name, me); cols[group.get(name, 'body')].objects.link(ob)
    used = sorted(set(A[:, 0])); [me.materials.append(mats[k]) for k in used]
    me.polygons.foreach_set('material_index', [used.index(k) for k in A[C[:, 0], 0]]); me.polygons.foreach_set('use_smooth', [True] * len(F))
    uv = me.uv_layers.new(name='UVMap'); q = U[C.ravel()].copy(); uv.uv.foreach_set('vector', q.astype('f4').ravel())
    c = me.color_attributes.new('shade', 'FLOAT_COLOR', 'CORNER'); s = A[C.ravel(), 1:] / 255.
    c.data.foreach_set('color', np.column_stack([s, np.zeros(len(s)), np.ones(len(s))]).astype('f4').ravel())
    me.normals_split_custom_set(toB(N[C.ravel()]).tolist())
    for b in np.unique(J[W > 0]):
        g = ob.vertex_groups.new(name=names[b])
        for v, i in enumerate(first):
            if full[i, b] > 0: g.add([v], float(full[i, b]), 'REPLACE')
    ob.shape_key_add(name='Basis', from_mix=False)
    for k, d in keys:
        sk = ob.shape_key_add(name=k, from_mix=False); sk.data.foreach_set('co', toB(P[first] + d[first]).astype('f4').ravel())
    ob.parent = arm; md = ob.modifiers.new('Skeleton', 'ARMATURE'); md.object = arm
    ob.hide_set(name not in ('head', 'neck', 'arms', 'hands', 'eyes', 'brow0', 'hair1', 'shirt', 'collar', 'trousers', 'shoes'))
    print(f'{name:11} {len(first):5} points {len(F):5} faces')

glb = os.path.join(OUT, 'players.glb')
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', export_image_format='WEBP', export_animations=False, export_morph_normal=False, use_visible=False)
bpy.ops.file.pack_all(); bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'players.blend'), compress=True)
print('wrote', OUT)
