#!/usr/bin/env python3
"""Report a time profile recorded by tools/prof.lua.

  tools/prof.py report build/prof_br/prof.txt [--top 30]      # routines, exclusive time
  tools/prof.py lines  build/prof_br/prof.txt C118E7 C11A47   # annotated listing of a range
  tools/prof.py banks  build/prof_br/prof.txt                 # time by bank, and clocks per instruction

Times are in vblanks (357,366 master clocks) per vblank profiled, i.e. shares of all CPU time.
A routine is everything from a JSR/JSL target to the next one in the same bank.
"""
import argparse, bisect, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dis import decode, is_rom
VB = 357366.0
ROM = 'build/sfpwxp-en.sfc'


def load(path):
    prof = {}; total = 0
    for line in open(path):
        if line.startswith('#'): total = int(line.split()[2]); continue
        f = line.split(); prof[int(f[0], 16)] = (int(f[1]), int(f[2]), int(f[3], 16))
    return prof, total


def entries(rom, prof):
    es = set()
    for ad, (c, t, p) in prof.items():
        if not is_rom(ad): continue
        ln, txt, tgt, _ = decode(rom, ad, p)
        if tgt is not None and txt[:3] in ('JSR', 'JSL'): es.add(tgt)
    return sorted(es)


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('cmd', choices=['report', 'lines', 'banks']); ap.add_argument('prof')
    ap.add_argument('range', nargs='*'); ap.add_argument('--top', type=int, default=30); ap.add_argument('--rom', default=ROM)
    a = ap.parse_args()
    rom = open(a.rom, 'rb').read(); prof, total = load(a.prof)
    if a.cmd == 'banks':
        b = {}
        for ad, (c, t, p) in prof.items():
            k = ad >> 16; x = b.setdefault(k, [0, 0]); x[0] += c; x[1] += t
        for k in sorted(b): print('$%02X  %5.1f%%  %9d instructions  %.1f clocks each' % (k, 100 * b[k][1] / total, b[k][0], b[k][1] / b[k][0]))
        n = sum(x[0] for x in b.values()); print('all  %d instructions, %.2f clocks each' % (n, total / n))
        return
    if a.cmd == 'report':
        es = entries(rom, prof); tot = {}
        for ad, (c, t, p) in prof.items():
            i = bisect.bisect_right(es, ad) - 1
            e = es[i] if i >= 0 and (es[i] >> 16) == (ad >> 16) else (ad & 0xFF0000)
            x = tot.setdefault(e, [0, 0]); x[0] += t; x[1] += c
        acc = 0
        for e, (t, c) in sorted(tot.items(), key=lambda kv: -kv[1][0])[:a.top]:
            acc += t; print('%06X  %5.1f%%  (cumulative %5.1f%%)  %8d instructions' % (e, 100 * t / total, 100 * acc / total, c))
        return
    lo = int(a.range[0], 16); hi = int(a.range[1], 16) if len(a.range) > 1 else lo + 0x100
    prev = None; st = sc = 0
    for ad in sorted(x for x in prof if lo <= x <= hi):
        c, t, p = prof[ad]; ln, txt, tgt, raw = decode(rom, ad, p)
        if prev is not None and ad != prev: print('        ...')
        print('%06X %7d %9d %5.1f  %-10s %s' % (ad, c, t, t / c, raw.hex().upper(), txt)); prev = ad + ln; st += t; sc += c
    print('range: %d clocks, %.2f%% of all, %d instructions' % (st, 100 * st / total, sc))


if __name__ == '__main__':
    main()
