#!/usr/bin/env python3
"""Summarize what tools/load.lua recorded.

  tools/load.py build/load_br/load.csv [--window 600] [--hist]
  tools/load.py build/load_br/load.csv --whatif draw=0.5,shadow=0.5,pack=0.5,logic=0.9

Load = (work + NMI handler) / one vblank's master clocks: above 1.0 the pass cannot fit
and a frame is dropped.  Prints totals, a histogram of load, and speed per window.

--whatif scales parts of each pass's recorded work (draw = building the sprite table,
shadow = the shadows' window tables, pack = packing the sprite table's size bits, a fixed
PACK clocks; logic = the rest of the work) and counts the frames that would then be dropped.
It is an estimate: a pass that fits in one vblank is assumed to play the same game.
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


PACK = 10000      # clocks: $80:DCFC and $80:DD39, the same every pass


def whatif(rows, f):
    """-> (passes, vblanks they would take, passes over one vblank)"""
    vb = late = 0
    for r in rows:
        draw = r.get('draw', 0); sh = r.get('shadow', 0)
        logic = r['work'] - draw - sh - PACK
        ld = (r['nmi'] + logic * f.get('logic', 1) + draw * f.get('draw', 1) + sh * f.get('shadow', 1) + PACK * f.get('pack', 1)) / VB
        k = max(1, -(-ld // 1)); vb += k; late += k > 1
    return len(rows), int(vb), late


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('csv'); ap.add_argument('--window', type=int, default=600)
    ap.add_argument('--hist', action='store_true'); ap.add_argument('--whatif', action='append', default=[])
    a = ap.parse_args()
    rows = [r for r in load(a.csv) if r['vblanks'] <= 3 and r['work'] < 3 * VB]      # leave out loading between scenes
    s = summary(rows)
    if a.whatif:
        n, vb, late = whatif(rows, {})
        print('as recorded: speed %.3f; the model gives %.3f (%d late)' % (s['speed'], n / vb, late))
        for w in a.whatif:
            f = {k: float(v) for k, v in (x.split('=') for x in w.split(','))}
            n, vb, late = whatif(rows, f)
            print('  %-40s speed %.3f, %d late passes (%.2f%%)' % (w, n / vb, late, 100 * late / n))
        return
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
