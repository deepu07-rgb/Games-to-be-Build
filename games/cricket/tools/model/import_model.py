"""Puts your edited players back into the game.
usage: blender -b players.blend -P import_model.py
   or: python import_model.py players.blend        (needs: pip install bpy numpy)
players.blend can also be a .glb file saved by another 3D program.
Writes assets/body.json for the browser game. The old file is kept as body.backup.json the first time.
It also writes player_export.json, which the Godot version's tools/build_player.gd reads."""
import base64, json, os, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh, numpy as np
from mathutils.kdtree import KDTree
from common import *

if not bpy.data.filepath:
    f = os.path.abspath(next((a for a in sys.argv[1:] if a.lower().endswith(('.blend', '.glb', '.gltf'))), os.path.join(HERE, 'players.blend')))
    if f.lower().endswith('.blend'): bpy.ops.wm.open_mainfile(filepath=f)
    else: bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f)
body = os.path.join(GAME, 'assets', 'body.json')
skel = os.path.join(HERE, '..', 'skeleton.json')
sk = json.load(open(skel)); bones = {b[0]: i for i, b in enumerate(sk['bones'])}; js = json.load(open(body))
toG = lambda a: np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)
b64 = lambda a, t: base64.b64encode(np.ascontiguousarray(a, t).tobytes()).decode()
stop, warn = [], []
arm = bpy.data.objects.get('Skeleton')
if arm and arm.type == 'ARMATURE':
    at = []
    for n, p, o in sk['bones']:
        at.append(np.array(o) + (at[p] if p >= 0 else 0)); b = arm.data.bones.get(n)
        if b and np.abs(toG(np.array(arm.matrix_world @ b.head_local)[None])[0] - at[-1]).max() > .002: warn.append(f'bone {n} was moved. The game keeps its own skeleton, so fit the mesh to the bones instead')


class Old:
    """the part that is in the game now. A new mesh that lacks bone weights, body shapes or soft shadows takes them from the nearest place on it"""
    def __init__(self, name):
        p = js['parts'][name]; raw = base64.b64decode(js['bin']); n = p['n']; get = lambda t, at, k: np.frombuffer(raw, t, n * k, at).reshape(-1, k)
        self.P = np.array(p['lo']) + get('<u2', p['P'], 3) / 65535 * np.array(p['sz']); self.A = get('u1', p['A'], 3)[:, 1:] / 255.; self.W = np.zeros((n, len(bones)), 'f4')
        for c in range(4): np.add.at(self.W, (np.arange(n), get('u1', p['J'], 4)[:, c]), get('u1', p['W'], 4)[:, c] / 255.)
        self.K = {}
        for ks, d in ((BUILDS, p['D']), (FACES, p.get('F'))):
            for i, k in enumerate(ks if d else []): t, w, q = ('<i2', 2, 32767) if d['b'] == 2 else ('i1', 1, 127); self.K[k] = np.frombuffer(raw, t, n * 3, d['at'] + i * n * 3 * w).reshape(-1, 3) * (d['s'] / q)
        self.t = KDTree(n); [self.t.insert(q, i) for i, q in enumerate(self.P)]; self.t.balance()
    def near(self, co):
        """for each point, the four nearest old points, how much each counts, and how far away the nearest is"""
        I, F, D = [], [], []
        for q in co:
            h = self.t.find_n(q, 4); d = np.array([x[2] for x in h]); w = 1 / (d + 1e-5) ** 2; I.append([x[1] for x in h]); F.append(w / w.sum()); D.append(d[0])
        return np.array(I), np.array(F)[..., None], np.array(D)


def grab(ob):
    """corners of every triangle: position, normal, tangent, texture place, shade, kind"""
    me = ob.data.copy(); M = np.array(ob.matrix_world)
    if me.shape_keys: bpy.data.objects.new('tmp', me).shape_key_clear()
    if any(len(p.vertices) > 3 for p in me.polygons):  # keep the hand-set normals when quads are cut into triangles
        cn = np.zeros(len(me.loops) * 3, 'f4'); me.corner_normals.foreach_get('vector', cn); at = me.attributes.new('_n', 'FLOAT_VECTOR', 'CORNER'); at.data.foreach_set('vector', cn)
        bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
        cn = np.zeros(len(me.loops) * 3, 'f4'); me.attributes['_n'].data.foreach_get('vector', cn); me.normals_split_custom_set(cn.reshape(-1, 3).tolist())
    nl, nv = len(me.loops), len(me.vertices)
    vi = np.zeros(nl, int); me.loops.foreach_get('vertex_index', vi)
    co = np.zeros(nv * 3, 'f4'); me.vertices.foreach_get('co', co)
    nn = np.zeros(nl * 3, 'f4'); me.corner_normals.foreach_get('vector', nn)
    uv = np.zeros(nl * 2, 'f4'); T = np.tile([1., 0, 0, 1], (nl, 1))
    if me.uv_layers:
        me.uv_layers[0].uv.foreach_get('vector', uv); me.calc_tangents(uvmap=me.uv_layers[0].name)
        t = np.zeros(nl * 3, 'f4'); me.loops.foreach_get('tangent', t); s = np.zeros(nl, 'f4'); me.loops.foreach_get('bitangent_sign', s); T = np.column_stack([t.reshape(-1, 3), s])
    sh = np.tile([1., 0.], (nl, 1)); c = me.color_attributes.get('shade')
    if c:
        buf = np.zeros(len(c.data) * 4, 'f4'); c.data.foreach_get('color', buf); buf = buf.reshape(-1, 4)[:, :2]; sh = buf if c.domain == 'CORNER' else buf[vi]
    mi = np.zeros(len(me.polygons), int); me.polygons.foreach_get('material_index', mi)
    R = M[:3, :3]; Rn = np.linalg.inv(R).T; unit = lambda a: a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-9)
    out = dict(vi=vi, co=toG(co.reshape(-1, 3) @ R.T + M[:3, 3]), N=toG(unit(nn.reshape(-1, 3) @ Rn.T)), T=np.column_stack([toG(unit(T[:, :3] @ R.T)), T[:, 3]]), U=np.column_stack([uv[::2], 1 - uv[1::2]]), A=sh, mi=np.repeat(mi, 3))
    if not c:
        o = Old(ob.name); I, F, D = o.near(out['co']); out['A'] = np.where(D[:, None] < .03, (o.A[I] * F).sum(1), [[1., 0.]])[vi]
    return out


def smooth(co, tri):
    n = np.zeros_like(co); f = np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]])
    for c in range(3): np.add.at(n, tri[:, c], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


parts = {}
for name, was in js['parts'].items():
    ob = bpy.data.objects.get(name)
    if not ob or ob.type != 'MESH': stop.append(f'there is no mesh called "{name}". Name your new mesh exactly that'); continue
    if [m for m in ob.modifiers if m.type != 'ARMATURE']: warn.append(f'{name}: apply its modifiers first (Object > Apply > All Transforms and Modifiers). They were left out')
    kinds = []
    for s in ob.material_slots:
        k = (s.material.name if s.material else '').split('.')[0]
        if k not in KINDS: stop.append(f'{name}: the material "{k}" is not one the game knows. Use one of: {", ".join(KINDS)}'); k = 'skin'
        kinds.append(KINDS.index(k))
    if not kinds: stop.append(f'{name}: it has no material. Give it one of: {", ".join(KINDS)}'); continue
    if not len(ob.data.polygons): stop.append(f'{name}: the mesh has no faces'); continue
    if not ob.data.uv_layers: warn.append(f'{name}: it has no UV map, so photographs and cloth cannot be drawn on it')
    g = grab(ob); nv = len(g['co']); full = np.zeros((nv, len(bones)), 'f4'); other = set()
    idx = {v.index: v.name for v in ob.vertex_groups}
    for v in ob.data.vertices:
        for e in v.groups:
            n = idx.get(e.group)
            if n in bones: full[v.index, bones[n]] += e.weight
            elif e.weight > 0: other.add(n)
    for s in 'lr':  # a file made when all four fingers shared two bones: each point goes to the finger it lies on
        sh = [i for i, n in idx.items() if n in (f'fing1_{s}', f'fing2_{s}', f'thumb_{s}')]; own = [i for n, i in bones.items() if n[:-3] in ('thumb', 'index', 'middle', 'ring', 'little') and n[-1] == s]
        if sh:
            old_w = np.zeros(nv); [old_w.__setitem__(v.index, sum(e.weight for e in v.groups if e.group in sh)) for v in ob.data.vertices]; at = np.flatnonzero(old_w > 0); o = Old(name); I, F, D = o.near(g['co'][at]); w = (o.W[I] * F).sum(1)[:, own]
            full[np.ix_(at, own)] += w / np.maximum(w.sum(1, keepdims=True), 1e-6) * old_w[at, None]; other -= {idx[i] for i in sh}
    if other: warn.append(f'{name}: these vertex groups are not bones in the game and were left out: {", ".join(sorted(other)[:8])}')
    bare = np.flatnonzero(full.sum(1) < 1e-4); kb = ob.data.shape_keys.key_blocks if ob.data.shape_keys else {}; want = BUILDS + (FACES if 'F' in was else []); lack = [k for k in want if k not in kb]
    if len(bare) or lack:
        o = Old(name); I, F, D = o.near(g['co'])
        if np.percentile(D, 50) > .05: stop.append(f'{name}: it is not where the old one was (about {np.median(D) * 100:.0f} cm away). Move, turn and scale it to fit over the old mesh'); continue
        if len(bare): full[bare] = (o.W[I] * F).sum(1)[bare]; warn.append(f'{name}: {len(bare)} points had no bones, so they follow the same bones as the old mesh')
        if lack: lack = {k: (o.K[k][I] * F).sum(1) for k in lack}; warn.append(f'{name}: body and face shapes were copied from the old mesh')
    J = np.argsort(-full, 1, kind='stable')[:, :4]; W = np.take_along_axis(full, J, 1)
    if name in ('hands', 'lo_hands') and not all(full[:, bones[b + s]].any() for b in ('thumb2_', 'index2_') for s in 'lr'): stop.append(f'{name}: some fingers are not attached to their bones. Remove its vertex groups, and the script will copy them from the old hands')
    W = W / np.maximum(W.sum(1, keepdims=True), 1e-6); J = np.where(W > 0, J, 0)
    key = np.concatenate([g['vi'][:, None], np.round(g['N'] * 120), np.round(g['U'] * 65535), np.round(g['A'] * 255), g['mi'][:, None], np.sign(g['T'][:, 3:])], 1).astype(int)
    _, first, I = np.unique(key, axis=0, return_index=True, return_inverse=True); I = I.ravel(); v = g['vi'][first]; n = len(first)
    if n > 65535: stop.append(f'{name}: {n} points is too many. The most is 65535, and under 5000 keeps phones smooth'); continue
    if n > 3 * max(was['n'], 1500): warn.append(f'{name}: {n} points, the old one had {was["n"]}. Phones may slow down. Use the Decimate modifier')
    M = np.array(ob.matrix_world)[:3, :3]; tri = g['vi'].reshape(-1, 3)
    base = g['co']
    def move(k):
        if k not in kb: return lack[k]
        b = kb[k]
        a = np.zeros(nv * 3, 'f4'); b.data.foreach_get('co', a); return toG(a.reshape(-1, 3) @ M.T + np.array(ob.matrix_world)[:3, 3]) - base
    p = dict(P=b64(base[v], '<f4'), N=b64(g['N'][first], '<f4'), T=b64(g['T'][first], '<f4'), U=b64(g['U'][first], '<f4'), A=b64(g['A'][first], '<f4'), Q=b64(np.array(kinds)[np.minimum(g['mi'][first], len(kinds) - 1)], '<f4'),
             W=b64(W[v], '<f4'), J=b64(J[v], '<i4'), I=b64(I, '<i4'), D=[b64(move(k)[v], '<f4') for k in BUILDS])
    if 'F' in was:
        mv = [move(k) for k in FACES]; p['F'] = [b64(m[v], '<f4') for m in mv]
        if 'FN' in was: s0 = smooth(base, tri); p['FN'] = [b64((smooth(base + m, tri) - s0)[v], '<f4') for m in mv]
    parts[name] = p; print(f'{name:11} {n:5} points  {len(I) // 3:5} faces')
for w in warn: print('NOTE ', w)
if stop:
    for s in stop: print('STOP ', s)
    print('\nNothing was changed in the game. Fix the lines marked STOP and run this again.'); sys.stdout.flush(); os._exit(1)
out = os.path.join(HERE, 'player_export.json')
json.dump({'parts': parts, 'bones': sk['bones'], 'headC': js['headC'], 'headR': js['headR']}, open(out, 'w'))
if not os.path.exists(os.path.join(HERE, 'body.backup.json')): shutil.copy(body, os.path.join(HERE, 'body.backup.json'))
sys.argv = ['pack_body.py', out, skel, body]
exec(compile(open(os.path.join(HERE, '..', 'pack_body.py')).read(), 'pack_body.py', 'exec'), {'__name__': '__main__'})
print('\nDone. The game now uses your models. Reload the page to see them.')
