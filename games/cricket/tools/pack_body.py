# Packs the body made by ../../cricket-godot/tools/make_player.py for the browser: assets/body.json
# usage: python3 pack_body.py player_export.json skeleton.json body.json
# skeleton.json holds the bones and measuring points every animation is written for.
import base64, json, sys
import numpy as np

src, skel, out = sys.argv[1:4]
d, sk = json.load(open(src)), json.load(open(skel))
raw = lambda s, t: np.frombuffer(base64.b64decode(s), t)
blob, size = [], 0


def put(a):  # every array starts on a multiple of four bytes
    global size
    b = a.tobytes()
    b += b'\0' * (-len(b) % 4)
    at = size
    blob.append(b)
    size += len(b)
    return at


def deltas(l):  # small movements share one scale
    a = np.stack([raw(x, '<f4').reshape(-1, 3) for x in l])
    m = float(np.abs(a).max()) or 1.0
    t, k = ('<i2', 32767) if m > .03 else ('i1', 127)
    return {'at': put(np.round(a / m * k).astype(t)), 's': m, 'n': len(l), 'b': 2 if k > 127 else 1}


parts = {}
for name, p in d['parts'].items():
    P = raw(p['P'], '<f4').reshape(-1, 3)
    lo, hi = P.min(0), P.max(0)
    n = len(P)
    N = raw(p['N'], '<f4').reshape(-1, 3)
    T = raw(p['T'], '<f4').reshape(-1, 4)
    q = lambda a: np.clip(np.round(a * 127), -127, 127).astype('i1')
    W = raw(p['W'], '<f4').reshape(-1, 4)
    W = np.round(W / np.maximum(W.sum(1, keepdims=True), 1e-6) * 255).astype(int)
    W[:, 0] += 255 - W.sum(1)
    o = {'n': n, 'lo': [round(float(x), 5) for x in lo], 'sz': [round(float(x), 5) for x in hi - lo]}
    o['P'] = put(np.round((P - lo) / np.maximum(hi - lo, 1e-6) * 65535).astype('<u2'))
    o['N'] = put(q(N))
    o['T'] = put(q(T))
    o['U'] = put(np.round(np.clip(raw(p['U'], '<f4'), 0, 1) * 65535).astype('<u2'))
    A = np.round(np.clip(raw(p['A'], '<f4').reshape(-1, 2), 0, 1) * 255)
    o['A'] = put(np.column_stack([raw(p['Q'], '<f4'), A]).astype('u1'))
    o['J'] = put(raw(p['J'], '<i4').astype('u1'))
    o['W'] = put(W.astype('u1'))
    I = raw(p['I'], '<i4')
    o['I'] = put(I.astype('<u2'))
    o['ni'] = len(I)
    o['D'] = deltas(p['D'])
    for k in ('F', 'FN', 'E', 'EN'):
        if k in p:
            o[k] = deltas(p[k])
    parts[name] = o
json.dump({'parts': parts, 'headC': d['headC'], 'headR': d['headR'], **sk, 'bin': base64.b64encode(b''.join(blob)).decode()}, open(out, 'w'), separators=(',', ':'))
print(len(parts), 'parts', size, 'bytes')
