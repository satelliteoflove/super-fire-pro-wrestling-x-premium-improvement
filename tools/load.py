#!/usr/bin/env python3
"""Summarize what tools/load.lua recorded.

  tools/load.py build/load_br/load.csv [--window 600] [--csv]

Load = (work + NMI handler) / one vblank's master clocks: above 1.0 the pass cannot fit
and a frame is dropped.  Prints totals, a histogram of load, and speed per window.
"""
import argparse, csv, statistics, sys

VB = 357366.0     # NTSC, 262 lines of 1364 master clocks (less a little on some frames)


def load(path):
    rows = []
    for r in csv.DictReader(open(path)):
        rows.append({k: int(v) for k, v in r.items()})
    return rows


def summary(rows):
    n = len(rows); vb = sum(r['vblanks'] for r in rows)
    ld = sorted((r['work'] + r['nmi']) / VB for r in rows)
    q = lambda p: ld[min(n - 1, int(p * n))]
    return dict(frames=n, vblanks=vb, speed=n / vb, fps=60.0988 * n / vb, late=sum(1 for r in rows if r['vblanks'] > 1),
                dropped=vb - n, mean=statistics.fmean(ld), p50=q(.5), p90=q(.9), p99=q(.99), max=ld[-1],
                over=sum(1 for x in ld if x > 1.0), nmi=statistics.fmean(r['nmi'] for r in rows) / VB,
                maxvb=max(r['vblanks'] for r in rows))


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('csv'); ap.add_argument('--window', type=int, default=600)
    ap.add_argument('--hist', action='store_true'); a = ap.parse_args()
    rows = load(a.csv); s = summary(rows)
    print('game frames %(frames)d in %(vblanks)d vblanks: speed %(speed).3f (%(fps).1f fps), %(late)d late passes, '
          '%(dropped)d vblanks dropped, longest pass %(maxvb)d vblanks' % s)
    print('load (share of a vblank): mean %(mean).3f  median %(p50).3f  90%% %(p90).3f  99%% %(p99).3f  max %(max).3f; '
          'NMI handler %(nmi).3f' % s)
    if a.hist:
        b = {}
        for r in rows:
            k = int((r['work'] + r['nmi']) / VB * 10); b[k] = b.get(k, 0) + 1
        for k in sorted(b): print('  %.1f-%.1f %6d %5.1f%% %s' % (k / 10, k / 10 + .1, b[k], 100 * b[k] / len(rows), '#' * (60 * b[k] // len(rows))))
    w = a.window; v0 = rows[0]['vblank']; cur = []; out = []
    for r in rows:
        if r['vblank'] >= v0 + w:
            out.append((v0, cur)); cur = []
            while r['vblank'] >= v0 + w: v0 += w
        cur.append(r)
    if cur: out.append((v0, cur))
    print('per %d vblanks: start, game frames, speed, mean load, max load' % w)
    for v, c in out:
        vb = sum(r['vblanks'] for r in c); ld = [(r['work'] + r['nmi']) / VB for r in c]
        print('  %6d %4d  %.2f  %.2f  %.2f' % (v, len(c), len(c) / vb, statistics.fmean(ld), max(ld)))


if __name__ == '__main__':
    main()
