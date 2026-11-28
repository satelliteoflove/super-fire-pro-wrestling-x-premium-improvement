#!/usr/bin/env python3
"""Draw the README's chart: how long passes take, the original against the latest build.

  tools/readme_chart.py [SCENARIO]        (default br_on; writes docs/img/pass-times-{light,dark}.svg)

The same data as the progress page's "How long passes take" (progress/data/runs.jsonl), as two
static pictures, since GitHub shows a README's images but runs none of its scripts.
"""
import json, os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAMES = {'br_on': 'Four-wrestler battle royal, Shadows on', 'tag_on': 'Tag match, Shadows on'}
THEMES = {'light': dict(ink='#191919', ink2='#666666', grid='#e7e7e7', orig='#8e8e8e', new='#257de0', late='#f6f6f6'),
          'dark': dict(ink='#efefef', ink2='#9c9c9c', grid='#303030', orig='#8a8a8a', new='#338ced', late='#161b22')}
W, H, L, R, T, B = 760, 380, 52, 16, 74, 62
N, LO, STEP = 20, 0.40, 0.05                      # the bins tools/summarize.py makes: load 0.40 to 1.40


def bar(x, y, w, base, r=3):                      # rounded at the top, square on the baseline
    r = min(r, w / 2, base - y)
    return 'M%.1f,%.1f V%.1f Q%.1f,%.1f %.1f,%.1f H%.1f Q%.1f,%.1f %.1f,%.1f V%.1f Z' % (
        x, base, y + r, x, y, x + r, y, x + w - r, x + w, y, x + w, y + r, base)


def draw(scn, orig, new, c):
    so = [v / sum(orig['bins']) for v in orig['bins']]; sn = [v / sum(new['bins']) for v in new['bins']]
    late_o = sum(so[12:]); late_n = sum(sn[12:])
    pw, ph = W - L - R, H - T - B; bw = pw / N; ymax = 0.25; base = T + ph
    Y = lambda v: T + ph * (1 - v / ymax); X = lambda load: L + (load - LO) / STEP * bw
    s = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d" role="img" '
         'aria-label="%s: share of passes by how long they take, original and patched">' % (W, H, W, H, NAMES[scn]),
         '<style>text{font:13px system-ui,-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;fill:%s}.d{fill:%s}.t{font-size:15px;font-weight:600}'
         '.g{stroke:%s;stroke-width:1}</style>' % (c['ink'], c['ink2'], c['grid']),
         '<text class="t" x="%d" y="20">%s: how long each pass of the game\'s work takes</text>' % (L, NAMES[scn]),
         '<rect x="%d" y="38" width="12" height="12" rx="3" fill="%s"/><text class="d" x="%d" y="49">Original</text>' % (L, c['orig'], L + 18),
         '<rect x="%d" y="38" width="12" height="12" rx="3" fill="%s"/><text class="d" x="%d" y="49">Patched</text>' % (L + 92, c['new'], L + 110),
         '<rect x="%.1f" y="%d" width="%.1f" height="%d" fill="%s"/>' % (X(1.0), T, W - R - X(1.0), ph, c['late'])]
    for v in (0, .05, .10, .15, .20, .25):
        s.append('<line class="g" x1="%d" x2="%d" y1="%.1f" y2="%.1f"/><text class="d" x="%d" y="%.1f" text-anchor="end">%d%%</text>' % (L, W - R, Y(v), Y(v), L - 8, Y(v) + 4, round(v * 100)))
    w = (bw - 6) / 2
    for i in range(N):
        x0 = L + i * bw + 2
        for j, (v, col) in enumerate(((so[i], c['orig']), (sn[i], c['new']))):
            if v * ph / ymax >= 0.5: s.append('<path d="%s" fill="%s"/>' % (bar(x0 + j * (w + 2), Y(v), w, base), col))
    s.append('<line x1="%d" x2="%d" y1="%.1f" y2="%.1f" stroke="%s" stroke-width="1"/>' % (L, W - R, base, base, c['ink2']))
    for v in (0.4, 0.6, 0.8, 1.0, 1.2, 1.4):
        s.append('<text class="d" x="%.1f" y="%d" text-anchor="%s">%d%%</text>' % (X(v), base + 18, 'end' if v > 1.39 else 'middle', round(v * 100)))
    s.append('<text class="d" x="%.1f" y="%d" text-anchor="middle">time to finish one pass, as a share of one video frame (a 60th of a second)</text>' % (L + pw / 2, H - 12))
    s.append('<text class="d" x="%d" y="%d">share of passes</text>' % (L - 44, T - 10))
    s.append('<line x1="%.1f" x2="%.1f" y1="%d" y2="%.1f" stroke="%s" stroke-width="1.5" stroke-dasharray="2 4"/>' % (X(1.0), X(1.0), T, base, c['ink']))
    tx = X(1.0) + 10
    s.append('<text x="%.1f" y="%d" font-weight="600">Too late: the frame is missed</text>' % (tx, T + 16))
    s.append('<text class="d" x="%.1f" y="%d">Original: %.0f%% of passes</text>' % (tx, T + 35, 100 * late_o))
    s.append('<text class="d" x="%.1f" y="%d">Patched: %.1f%%</text>' % (tx, T + 53, 100 * late_n))
    s.append('</svg>')
    return '\n'.join(s) + '\n'


def main():
    scn = sys.argv[1] if len(sys.argv) > 1 else 'br_on'
    seen = {}; order = []
    for line in open(os.path.join(ROOT, 'progress', 'data', 'runs.jsonl')):
        r = json.loads(line)
        if r['scenario'] != scn: continue
        seen[r['build']] = r
        if r['build'] not in order: order.append(r['build'])
    orig, new = seen['original'], seen[order[-1]]
    out = os.path.join(ROOT, 'docs', 'img'); os.makedirs(out, exist_ok=True)
    for name, c in THEMES.items():
        open(os.path.join(out, 'pass-times-%s.svg' % name), 'w').write(draw(scn, orig, new, c))
    print('%s: original %d passes, %s %d passes' % (scn, orig['passes'], order[-1], new['passes']))


if __name__ == '__main__':
    main()
