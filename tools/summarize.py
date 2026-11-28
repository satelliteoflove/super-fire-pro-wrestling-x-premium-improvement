#!/usr/bin/env python3
"""Boil the ten-minute runs (build/m_<match>_<shadows>/load.csv, from tools/scenario.py with
tools/load.lua) down to docs/data/measurements.json, which tools/report.py reads.

  tools/summarize.py            # every run it finds
"""
import csv, glob, json, os, statistics, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from load import VB, PACK, whatif

WHATIF = [
    ('Sprite table built 30% faster', dict(draw=.7)),
    ('Sprite table built 40% faster', dict(draw=.6)),
    ('The same, and shadow tables and packing twice as fast', dict(draw=.6, shadow=.5, pack=.5)),
    ('Sprite table twice as fast, shadows and packing twice as fast', dict(draw=.5, shadow=.5, pack=.5)),
    ('The same, and 10% off the game logic', dict(draw=.5, shadow=.5, pack=.5, logic=.9)),
    ('Everything but the vblank handler 3 times as fast (roughly an SA-1)', dict(draw=1 / 3, shadow=1 / 3, pack=1 / 3, logic=1 / 3)),
]


def one(path):
    rows = [{k: int(v) for k, v in r.items()} for r in csv.DictReader(open(path))]
    rows = [r for r in rows if r['vblanks'] <= 3]            # loading between scenes is not play
    # the match itself: from the first pass with wrestlers on screen to the last
    n = len(rows); vb = sum(r['vblanks'] for r in rows)
    t = []
    for r in rows: t += [1] + [0] * (r['vblanks'] - 1)
    worst = {w: min(sum(t[i:i + w]) for i in range(0, len(t) - w, max(1, w // 60))) / w for w in (60, 600)}
    secs = [sum(t[i:i + 60]) / 60 for i in range(0, len(t) - 59, 60)]
    ld = sorted((r['work'] + r['nmi']) / VB for r in rows)
    q = lambda p: ld[min(n - 1, int(p * n))]
    hist = [0] * 16                                            # load 0.0-1.6 in tenths... kept fine: 20ths from 0.4
    bins = [0] * 20                                            # 0.40-1.40 in steps of 0.05
    for x in ld:
        k = int((x - .4) / .05)
        if 0 <= k < 20: bins[k] += 1
    mean = lambda f: statistics.fmean(f(r) for r in rows) / VB
    comp = dict(draw=mean(lambda r: r.get('draw', 0)), shadow=mean(lambda r: r.get('shadow', 0)), pack=PACK / VB,
                nmi=mean(lambda r: r['nmi']))
    comp['logic'] = mean(lambda r: r['work']) - comp['draw'] - comp['shadow'] - comp['pack']
    # speed per 10 seconds, for the timeline
    tl = [sum(t[i:i + 600]) / 600 for i in range(0, len(t) - 599, 600)]
    wi = []
    for name, f in WHATIF:
        a, b, late = whatif(rows, f); wi.append(dict(name=name, speed=a / b, late=late / a))
    a, b, late = whatif(rows, {})
    return dict(passes=n, vblanks=vb, speed=n / vb, fps=60.0988 * n / vb, late=sum(1 for r in rows if r['vblanks'] > 1) / n,
                worst1=worst[60], worst10=worst[600], secs_below_90=sum(1 for s in secs if s < .9) / len(secs),
                secs_below_75=sum(1 for s in secs if s < .75) / len(secs),
                load=dict(mean=statistics.fmean(ld), p50=q(.5), p90=q(.9), p99=q(.99), max=ld[-1]), bins=bins,
                sprites=statistics.fmean(r.get('sprites', 0) for r in rows), comp=comp, timeline=tl,
                model_speed=a / b, whatif=wi, nmi_max=max(r['nmi'] for r in rows) / VB)


def main():
    out = {}
    for p in sorted(glob.glob('build/m_*/load.csv')):
        name = p.split('/')[1][2:]
        out[name] = one(p)
        s = out[name]
        print('%-10s speed %.3f (%.1f fps)  late %.1f%%  worst second %.2f  worst 10 s %.2f  load mean %.2f / 99%% %.2f / max %.2f  sprites %.0f' % (
            name, s['speed'], s['fps'], 100 * s['late'], s['worst1'], s['worst10'], s['load']['mean'], s['load']['p99'], s['load']['max'], s['sprites']))
    os.makedirs('docs/data', exist_ok=True)
    json.dump(out, open('docs/data/measurements.json', 'w'), indent=1)


if __name__ == '__main__':
    main()
