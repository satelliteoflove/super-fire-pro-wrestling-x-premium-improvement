#!/usr/bin/env python3
"""Print what tools/rw.lua recorded:  tools/rw.py build/rw1/rw.txt [region ...]"""
import collections, sys
W = collections.defaultdict(dict); R = collections.defaultdict(dict); L = collections.defaultdict(list)
for l in open(sys.argv[1]):
    f = l.split()
    if f[0] == 'W': W[f[1]][int(f[2], 16)] = int(f[3])
    elif f[0] == 'R': R[f[1]][int(f[2], 16)] = int(f[3])
    else: L[int(f[1], 16)].append((int(f[2], 16), int(f[3])))


def ranges(d):
    out = []
    for k in sorted(d):
        if out and k == out[-1][1] + 1: out[-1][1] = k
        else: out.append([k, k])
    return ' '.join('%04X' % a if a == b else '%04X-%04X' % (a, b) for a, b in out)


for n in sys.argv[2:] or list(W):
    print(n, 'writes:', ranges(W[n])); print(n, 'reads before writing:', ranges(R[n])); print()
print('written by the sprite code and read afterwards by other code:')
print(' ', ranges(L))
readers = collections.defaultdict(lambda: [0, set()])
for a, rs in L.items():
    for pc, c in rs: readers[pc][0] += c; readers[pc][1].add(a)
for pc, (c, ad) in sorted(readers.items()):
    print('  %06X reads %s (%d times)' % (pc, ranges({a: 1 for a in ad}), c))
