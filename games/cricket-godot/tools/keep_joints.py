"""The strong and athletic body shapes come from MakeHuman with their shoulders, elbows and hips in other places.
The skeleton is the same for everyone, so only the change in girth may stay: the movement of each joint is taken out again.
make_player.py uses this on its way out; on its own it repairs an export: python3 keep_joints.py player_export.json"""
import base64, json, sys
import numpy as np

BODY = ('arms', 'hands', 'shirt', 'trousers', 'shoes', 'neck')


def joints(parts):  # parts: name -> (deltas [n,3], weights [n,bones]); the average sideways and forward movement of each bone
    s, n = 0, 0
    for k in BODY:
        d, w = parts[k]
        s, n = s + w.T @ d, n + w.sum(0)
    return s / np.maximum(n, 1e-6)[:, None]


def keep(parts):
    b = joints(parts)
    b[:, 1] = 0
    b[parts['eyes'][1].sum(0).argmax()] = 0  # the head stays as it is
    return {k: (d - w @ b * (np.abs(d).max() > 1e-6)) * [1, 0, 1] for k, (d, w) in parts.items()}


if __name__ == '__main__':
    f = sys.argv[1]
    js = json.load(open(f))
    raw = lambda s, t, c: np.frombuffer(base64.b64decode(s), t).reshape(-1, c)
    W = {}
    nb = 1 + max(int(raw(p['J'], '<i4', 4).max()) for p in js['parts'].values())
    for k, p in js['parts'].items():
        j, w = raw(p['J'], '<i4', 4), raw(p['W'], '<f4', 4)
        m = np.zeros((len(j), nb))
        for c in range(4):
            np.add.at(m, (np.arange(len(j)), j[:, c]), w[:, c])
        W[k] = m
    for b in range(len(js['parts']['shirt']['D'])):
        for k, d in keep({k: (raw(p['D'][b], '<f4', 3), W[k]) for k, p in js['parts'].items()}).items():
            js['parts'][k]['D'][b] = base64.b64encode(d.astype('<f4').tobytes()).decode()
    json.dump(js, open(f, 'w'))
