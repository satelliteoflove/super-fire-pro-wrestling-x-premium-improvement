#!/usr/bin/env python3
"""A box around every pose's sprites, for the patch's short sprite loop (src/speed.asm, BoxCheck).

A pose (table at $DB:8002: list pointer and sprite count) has one list of tile words and
three lists of x and y offsets after it (which of the three goes by the wrestler's build).
The box is the smallest that holds every sprite's offsets in all three, with 4 added to the
far sides for the 8x8 sprites, which are drawn 4 further in.  There is room in the ROM for a
byte per pose, so the boxes are merged into at most 249 kinds (each merge takes the two whose
joint box costs the poses in them the least growth), and the byte says which kind.  Kind 0
is a box nothing fits in, for poses with no sprites.

  boxes.table(rom) -> (list of kind per pose, list of (x0, x1, y0, y1) per kind)
  python3 tools/boxes.py ROM      # prints how much the merging cost
"""
import sys, zlib, os, json
import numpy as np

POSES = 0x1B8002
KINDS = 250
NEVER = (0x7FFF, 0x7FFF, 0x7FFF, 0x7FFF)


def exact(rom):
    """[(x0, x1, y0, y1) or None] per pose"""
    out = []; lo = 1 << 30
    sb = lambda b: b - 256 if b >= 128 else b
    while True:
        off = POSES + 4 * len(out)
        ptr = int.from_bytes(rom[off:off + 3], 'little'); n = rom[off + 3]
        if (ptr >> 16) < 0xC0 or off >= lo: break
        fo = ptr & 0x3FFFFF; lo = min(lo, fo)
        if not n: out.append(None); continue
        xs = [sb(rom[fo + 2 * n * v + 2 * k]) for v in (1, 2, 3) for k in range(n)]
        ys = [sb(rom[fo + 2 * n * v + 2 * k + 1]) for v in (1, 2, 3) for k in range(n)]
        out.append((min(xs), max(xs) + 4, min(ys), max(ys) + 4))
    return out


def merge(boxes, want):
    """boxes: {box: number of poses}.  Returns {box: merged box}."""
    keys = list(boxes); n = len(keys)
    b = np.array(keys, dtype=np.int32); w = np.array([boxes[k] for k in keys], dtype=np.float32)
    alive = np.ones(n, dtype=bool); parent = list(range(n))

    def cost(i):
        x0 = np.minimum(b[:, 0], b[i, 0]); x1 = np.maximum(b[:, 1], b[i, 1]); y0 = np.minimum(b[:, 2], b[i, 2]); y1 = np.maximum(b[:, 3], b[i, 3])
        per = (x1 - x0) + (y1 - y0)
        c = w * (per - (b[:, 1] - b[:, 0]) - (b[:, 3] - b[:, 2])) + w[i] * (per - (b[i, 1] - b[i, 0]) - (b[i, 3] - b[i, 2]))
        c = c.astype(np.float32); c[~alive] = np.inf; c[i] = np.inf
        return c
    C = np.empty((n, n), dtype=np.float32)
    for i in range(n): C[i] = cost(i)
    rmin = C.min(1); rarg = C.argmin(1)
    left = n
    while left > want:
        i = int(rmin.argmin()); j = int(rarg[i])
        b[i] = (min(b[i, 0], b[j, 0]), max(b[i, 1], b[j, 1]), min(b[i, 2], b[j, 2]), max(b[i, 3], b[j, 3])); w[i] += w[j]
        alive[j] = False; parent[j] = i; left -= 1
        C[j, :] = np.inf; C[:, j] = np.inf; rmin[j] = np.inf
        v = cost(i); C[i, :] = v; C[:, i] = v
        stale = np.where(alive & ((rarg == i) | (rarg == j)))[0]
        for k in stale: rmin[k] = C[k].min(); rarg[k] = C[k].argmin()
        better = alive & (v < rmin); rmin[better] = v[better]; rarg[better] = i
        rmin[i] = v.min(); rarg[i] = v.argmin()

    def root(k):
        while parent[k] != k: k = parent[k]
        return k
    return {keys[k]: tuple(int(x) for x in b[root(k)]) for k in range(n)}


def table(rom, cache=None):
    ex = exact(rom)
    crc = '%08X' % zlib.crc32(repr(ex).encode())
    if cache and os.path.exists(cache):
        j = json.load(open(cache))
        if j.get('crc') == crc and j.get('kinds') == KINDS: return j['index'], [tuple(k) for k in j['kindlist']]
    count = {}
    for e in ex:
        if e: count[e] = count.get(e, 0) + 1
    m = merge(count, KINDS - 1)
    kindlist = [NEVER] + sorted(set(m.values()))
    num = {k: i for i, k in enumerate(kindlist)}
    index = [num[m[e]] if e else 0 for e in ex]
    for e, i in zip(ex, index):          # every pose's own box lies inside its kind's
        if e: k = kindlist[i]; assert k[0] <= e[0] and k[1] >= e[1] and k[2] <= e[2] and k[3] >= e[3]
    if cache: json.dump({'crc': crc, 'kinds': KINDS, 'index': index, 'kindlist': kindlist}, open(cache, 'w'))
    return index, kindlist


def asm(rom, cache=None):
    index, kinds = table(rom, cache)
    s = '; made by tools/boxes.py from the ROM: %d poses, %d kinds of box\n' % (len(index), len(kinds))
    s += 'BoxKind:\n' + ''.join('db ' + ','.join('$%02X' % b for b in index[i:i + 32]) + '\n' for i in range(0, len(index), 32))
    s += 'BoxTab:\n' + ''.join('dw ' + ','.join('$%04X' % (v & 0xFFFF) for v in k) + '\n' for k in kinds)
    return s


if __name__ == '__main__':
    rom = open(sys.argv[1], 'rb').read()
    ex = exact(rom); index, kinds = table(rom)
    grow = sorted((kinds[i][1] - kinds[i][0]) - (e[1] - e[0]) + (kinds[i][3] - kinds[i][2]) - (e[3] - e[2]) for e, i in zip(ex, index) if e)
    print('%d poses with sprites, %d kinds; a box grew (width + height) by: median %d, nine in ten under %d, most %d' % (
        len(grow), len(kinds), grow[len(grow) // 2], grow[len(grow) * 9 // 10], grow[-1]))
