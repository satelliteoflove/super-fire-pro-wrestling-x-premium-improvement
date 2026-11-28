#!/usr/bin/env python3
"""Boil the ten-minute runs (build/m_<match>_<shadows>/load.csv, from tools/scenario.py with
tools/load.lua) down to docs/data/measurements.json, which tools/report.py reads.

  tools/summarize.py            # every run it finds

Only passes of the match itself count (the ones that built a sprite table), not the results
screen after it.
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
PARTS = ('draw', 'shadow', 'nmi')


def comp(rows):
    if not rows: return None
    m = lambda k: statistics.fmean(r.get(k, 0) for r in rows) / VB
    c = dict(draw=m('draw'), shadow=m('shadow'), pack=PACK / VB, nmi=m('nmi'))
    c['logic'] = m('work') - c['draw'] - c['shadow'] - c['pack']
    c['sprites'] = statistics.fmean(r.get('sprites', 0) for r in rows)
    return c


def stats(rows):
    n = len(rows); vb = sum(r['vblanks'] for r in rows)
    t = []
    for r in rows: t += [1] + [0] * (r['vblanks'] - 1)
    worst = {w: min(sum(t[i:i + w]) for i in range(0, max(1, len(t) - w), max(1, w // 60))) / w for w in (60, 600, 3600) if len(t) >= w}
    secs = [sum(t[i:i + 60]) / 60 for i in range(0, len(t) - 59, 60)]
    ld = sorted((r['work'] + r['nmi']) / VB for r in rows)
    q = lambda p: ld[min(n - 1, int(p * n))]
    bins = [0] * 20                                            # load 0.40-1.40 in steps of 0.05
    for x in ld:
        k = int((x - .4) / .05)
        if 0 <= k < 20: bins[k] += 1
    wi = []
    for name, f in WHATIF:
        a, b, late = whatif(rows, f); wi.append(dict(name=name, speed=a / b, late=late / a))
    a, b, late = whatif(rows, {})
    return dict(passes=n, vblanks=vb, minutes=vb / 3606.0, speed=n / vb, fps=60.0988 * n / vb,
                late=sum(1 for r in rows if r['vblanks'] > 1) / n,
                worst1=worst.get(60), worst10=worst.get(600), worst60=worst.get(3600),
                secs_at_half=sum(1 for s in secs if s < .55) / max(1, len(secs)),
                secs_below_90=sum(1 for s in secs if s < .9) / max(1, len(secs)),
                load=dict(mean=statistics.fmean(ld), p50=q(.5), p90=q(.9), p99=q(.99), max=ld[-1]), bins=bins,
                comp=comp(rows), comp_late=comp([r for r in rows if r['vblanks'] > 1]) if sum(1 for r in rows if r['vblanks'] > 1) >= 50 else None,
                model_speed=a / b, whatif=wi, nmi_max=max(r['nmi'] for r in rows) / VB)


def one(path):
    rows = [{k: int(v) for k, v in r.items()} for r in csv.DictReader(open(path))]
    rows = [r for r in rows if r['vblanks'] <= 3 and r['work'] < 3 * VB]      # loading between scenes is not play
    match = [r for r in rows if r.get('draw', 0) > 0]                         # the match: passes that built a sprite table
    pop = lambda r: bin(r.get('active', 0)).count('1')
    # speed and sprites per 10 seconds through the match, for the timeline
    t = []; sp = []
    for r in match: t += [1] + [0] * (r['vblanks'] - 1); sp += [r.get('sprites', 0)] * r['vblanks']
    tl = [sum(t[i:i + 600]) / 600 for i in range(0, len(t) - 599, 600)]
    spl = [statistics.fmean(sp[i:i + 600]) for i in range(0, len(sp) - 599, 600)]
    out = stats(match)
    # load against sprites on screen: mean load and share of long passes by sprite count, in fives
    by = {}
    for r in match: by.setdefault(r.get('sprites', 0) // 5 * 5, []).append(r)
    out.update(wrestlers=max(pop(r) for r in match), timeline=tl, sprites_timeline=spl,
               by_sprites=[dict(sprites=k, passes=len(v), load=statistics.fmean((r['work'] + r['nmi']) / VB for r in v),
                                late=sum(1 for r in v if r['vblanks'] > 1) / len(v)) for k, v in sorted(by.items()) if len(v) >= 100])
    return out


def main():
    out = {}
    for p in sorted(glob.glob('build/m_*/load.csv')):
        name = p.split('/')[1][2:]
        s = out[name] = one(p)
        print('%-9s %d wrestlers, %4.1f min: speed %.3f (%.1f fps) late %4.1f%%  slowest 1 s %.2f, 10 s %.2f, minute %.2f  load mean %.2f 99%% %.2f max %.2f  sprites %.0f' % (
            name, s['wrestlers'], s['minutes'], s['speed'], s['fps'], 100 * s['late'], s['worst1'], s['worst10'], s['worst60'],
            s['load']['mean'], s['load']['p99'], s['load']['max'], s['comp']['sprites']))
    os.makedirs('docs/data', exist_ok=True)
    json.dump(out, open('docs/data/measurements.json', 'w'), indent=1)


if __name__ == '__main__':
    main()
