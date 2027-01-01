"""Minimal glTF/GLB skeletal animation sampler (numpy only)."""
import json, struct

def load_glb(path):
    b = open(path, 'rb').read()
    magic, ver, ln = struct.unpack('<III', b[:12])
    assert magic == 0x46546C67
    off = 12
    js = None
    bin_chunk = None
    while off < len(b):
        clen, ctype = struct.unpack('<II', b[off:off + 8])
        data = b[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(data)
        elif ctype == 0x004E4942:
            bin_chunk = data
        off += 8 + clen
    return js, bin_chunk

CT = {5120: ('b', 1), 5121: ('B', 1), 5122: ('h', 2), 5123: ('H', 2), 5125: ('I', 4), 5126: ('f', 4)}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

def read_accessor(js, bin_chunk, idx):
    acc = js['accessors'][idx]
    bv = js['bufferViews'][acc['bufferView']]
    fmt, sz = CT[acc['componentType']]
    n = NC[acc['type']]
    count = acc['count']
    stride = bv.get('byteStride') or sz * n
    base = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
    out = []
    for i in range(count):
        o = base + i * stride
        out.append(struct.unpack_from('<' + fmt * n, bin_chunk, o))
    if n == 1:
        out = [x[0] for x in out]
    return out

def quat_to_mat(q):
    x, y, z, w = q
    return [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]

def mat_mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

def mat_vec(m, v):
    return [sum(m[i][k] * v[k] for k in range(3)) for i in range(3)]

def node_local(n):
    if 'matrix' in n:
        m = n['matrix']
        # column major 4x4
        return [[m[0], m[4], m[8]], [m[1], m[5], m[9]], [m[2], m[6], m[10]]], [m[12], m[13], m[14]]
    t = n.get('translation', [0, 0, 0])
    r = n.get('rotation', [0, 0, 0, 1])
    s = n.get('scale', [1, 1, 1])
    m = quat_to_mat(r)
    m = [[m[i][j] * s[j] for j in range(3)] for i in range(3)]
    return m, list(t)

class Anim:
    def __init__(self, path):
        js, bc = load_glb(path)
        self.js = js
        self.nodes = js['nodes']
        self.name_to_idx = {n.get('name', ''): i for i, n in enumerate(self.nodes)}
        self.parent = {}
        for i, n in enumerate(self.nodes):
            for c in n.get('children', []):
                self.parent[c] = i
        anim = js['animations'][0]
        self.channels = {}
        self.times = None
        for ch in anim['channels']:
            node = ch['target']['node']
            path_ = ch['target']['path']
            samp = anim['samplers'][ch['sampler']]
            t = read_accessor(js, bc, samp['input'])
            v = read_accessor(js, bc, samp['output'])
            self.times = t
            self.channels[(node, path_)] = (t, v, samp.get('interpolation', 'LINEAR'))

    def _sample(self, node, path_, t):
        key = (node, path_)
        if key not in self.channels:
            n = self.nodes[node]
            default = {'translation': n.get('translation', [0, 0, 0]),
                       'rotation': n.get('rotation', [0, 0, 0, 1]),
                       'scale': n.get('scale', [1, 1, 1])}[path_]
            return default
        times, vals, interp = self.channels[key]
        # linear search (small)
        n = len(times)
        if t <= times[0]:
            return vals[0]
        if t >= times[-1]:
            return vals[-1]
        lo, hi = 0, n - 1
        while hi - lo > 1:
            mid = (lo + hi) // 2
            if times[mid] <= t:
                lo = mid
            else:
                hi = mid
        u = (t - times[lo]) / max(times[hi] - times[lo], 1e-9)
        a, b = vals[lo], vals[hi]
        if path_ == 'rotation':
            # nlerp with shortest arc
            d = sum(a[i] * b[i] for i in range(4))
            if d < 0:
                b = [-x for x in b]
                d = -d
            if d > 0.9995:
                q = [a[i] + (b[i] - a[i]) * u for i in range(4)]
                return q
            th0 = __import__('math').acos(max(-1.0, min(1.0, d)))
            th = th0 * u
            s0 = __import__('math').sin(th0 - th) / __import__('math').sin(th0)
            s1 = __import__('math').sin(th) / __import__('math').sin(th0)
            return [a[i] * s0 + b[i] * s1 for i in range(4)]
        return [a[i] + (b[i] - a[i]) * u for i in range(len(a))]

    def skeleton_at(self, t, bone_names=None):
        """returns dict name -> (world_mat3, world_pos)"""
        cache = {}

        def local_of(i):
            n = self.nodes[i]
            tr = self._sample(i, 'translation', t)
            rot = self._sample(i, 'rotation', t)
            sc = self._sample(i, 'scale', t)
            m = quat_to_mat(rot)
            m = [[m[r][c] * sc[c] for c in range(3)] for r in range(3)]
            return m, list(tr)

        def world(i):
            if i in cache:
                return cache[i]
            m, tr = local_of(i)
            if i in self.parent:
                pm, pp = world(self.parent[i])
                # parent transform may include scale; assume unit-ish for mixamo (scale 1 or 0.01)
                wm = mat_mul(pm, m)
                col = mat_vec(pm, tr)
                wp = [pp[k] + col[k] for k in range(3)]
            else:
                wm, wp = m, tr
            cache[i] = (wm, wp)
            return wm, wp

        out = {}
        names = bone_names or list(self.name_to_idx.keys())
        for nm in names:
            i = self.name_to_idx.get('mixamorig:' + nm) or self.name_to_idx.get(nm)
            if i is not None:
                out[nm] = world(i)
        return out

    def duration(self):
        return max(self.times)
