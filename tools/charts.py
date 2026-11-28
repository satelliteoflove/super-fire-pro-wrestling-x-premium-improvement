"""SVG charts for tools/report.py.  Plain strings, no libraries; colors come from CSS
variables the page defines (--s1..--s5, --ink, --ink2, --grid, --axis, --surface), so the
same markup serves light and dark.  Every mark carries data-tip for the page's tooltip."""
from html import escape

FONT = 'font-family="system-ui,-apple-system,Segoe UI,sans-serif"'


def _txt(x, y, s, cls='t2', anchor='start', size=12, weight=None):
    w = ' font-weight="%s"' % weight if weight else ''
    return '<text x="%.1f" y="%.1f" class="%s" text-anchor="%s" font-size="%d"%s>%s</text>' % (x, y, cls, anchor, size, w, escape(s))


def _bar_h(x, y, w, h, cls, tip, r=4):
    """Horizontal bar from x, square at the baseline, rounded at the data end."""
    w = max(w, 0.5); r = min(r, w, h / 2)
    d = 'M%.1f,%.1f h%.1f a%d,%d 0 0 1 %d,%d v%.1f a%d,%d 0 0 1 -%d,%d h-%.1f z' % (x, y, w - r, r, r, r, r, h - 2 * r, r, r, r, r, w - r)
    return '<path d="%s" class="%s" data-tip="%s"/>' % (d, cls, escape(tip, quote=True))


def _col(x, y, w, h, cls, tip, r=3):
    """Column standing on its baseline (y + h), rounded on top."""
    if h <= 0: return ''
    r = min(r, w / 2, h)
    d = 'M%.1f,%.1f v-%.1f a%.1f,%.1f 0 0 1 %.1f,-%.1f h%.1f a%.1f,%.1f 0 0 1 %.1f,%.1f v%.1f z' % (
        x, y + h, h - r, r, r, r, r, w - 2 * r, r, r, r, r, h - r)
    return '<path d="%s" class="%s" data-tip="%s"/>' % (d, cls, escape(tip, quote=True))


def legend(items):
    """items: (css class of the swatch, label[, 'dot'|'line'])"""
    out = ['<div class="legend">']
    for it in items:
        kind = it[2] if len(it) > 2 else 'box'
        out.append('<span class="key"><span class="sw %s %s"></span>%s</span>' % (kind, it[0], escape(it[1])))
    out.append('</div>')
    return ''.join(out)


def speed_bars(rows, width=760):
    """rows: (group label or '', row label, average speed 0..1, slowest second 0..1, note).
    A bar for the average, a dot for the slowest second, one axis (percent of full speed)."""
    left, right, rh, top = 250, 60, 30, 26
    pw = width - left - right; h = top + rh * len(rows) + 30
    X = lambda v: left + pw * v
    o = ['<svg viewBox="0 0 %d %d" width="100%%" role="img" aria-label="Game speed by match type and Shadows setting" %s>' % (width, h, FONT)]
    for v in (0, .25, .5, .75, 1):
        o.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" class="%s"/>' % (X(v), top - 6, X(v), h - 26, 'axis' if v == 0 else 'grid'))
        o.append(_txt(X(v), h - 10, '%d%%' % (v * 100), anchor='middle', size=11))
    for i, (grp, lab, avg, worst, note) in enumerate(rows):
        y = top + i * rh
        if grp: o.append(_txt(0, y + 15, grp, cls='t1', size=13, weight=600))
        o.append(_txt(left - 10, y + 15, lab, anchor='end', size=12))
        tip = '%s%s: %.1f%% of full speed on average (%.1f frames a second); slowest second %.0f%%' % (grp + ', ' if grp else '', lab, avg * 100, avg * 60.1, worst * 100)
        o.append('<rect x="%d" y="%d" width="%d" height="%d" fill="transparent" data-tip="%s"/>' % (left, y, pw + right, rh, escape(tip, quote=True)))
        o.append(_bar_h(X(0), y + 5, pw * avg, 16, 'f1', tip))
        o.append('<circle cx="%.1f" cy="%.1f" r="5" class="f2 ring" data-tip="%s"/>' % (X(worst), y + 13, escape(tip, quote=True)))
        o.append(_txt(X(1) + 14, y + 17, '%.0f%%' % (avg * 100) if avg < .995 else '100%', cls='t1', size=12, weight=600))
    o.append('</svg>')
    return ''.join(o)


def histograms(panels, width=760):
    """panels: (title, subtitle, bins) with bins = 20 counts for load 0.40-1.40 in steps of 0.05."""
    n = len(panels); gap = 28; pw = (width - gap * (n - 1)) / n; ph = 120; top = 44
    o = ['<svg viewBox="0 0 %d %d" width="100%%" role="img" aria-label="How much of a frame each pass of the game loop needs" %s>' % (width, top + ph + 34, FONT)]
    for k, (title, sub, bins) in enumerate(panels):
        x0 = k * (pw + gap); tot = sum(bins) or 1; mx = max(bins) / tot
        o.append(_txt(x0, 14, title, cls='t1', size=13, weight=600)); o.append(_txt(x0, 30, sub, size=11))
        bw = pw / 20
        o.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" class="axis"/>' % (x0, top + ph, x0 + pw, top + ph))
        for i, c in enumerate(bins):
            lo = .4 + i * .05; frac = c / tot
            hgt = ph * frac / mx if mx else 0
            if c and hgt < 1.5: hgt = 1.5
            tip = '%s: %.1f%% of passes need %.2f to %.2f of a frame%s' % (title, frac * 100, lo, lo + .05, ' (a frame is dropped)' if lo >= .999 else '')
            o.append(_col(x0 + i * bw + 1, top + ph - hgt, bw - 2, hgt, 'f2' if lo >= .999 else 'f1', tip, r=2))
        xl = x0 + bw * 12                                       # load 1.0
        o.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" class="rule"/>' % (xl, top - 4, xl, top + ph + 4))
        for v in (.5, 1.0):
            o.append(_txt(x0 + bw * (v - .4) / .05, top + ph + 16, '%.1f' % v, anchor='middle', size=11))
        o.append(_txt(x0 + pw, top + ph + 16, '1.4', anchor='end', size=11))
        over = sum(bins[12:]) / tot
        o.append(_txt(xl + 5, top + 8, '%.1f%% over' % (over * 100) if over else 'none over', cls='t1', size=11, weight=600))
    o.append(_txt(0, top + ph + 31, 'Share of one frame\'s time a pass needs (1.0 = all of it)', size=11))
    o.append('</svg>')
    return ''.join(o)


def stacked(rows, parts, width=760, vmax=1.3):
    """rows: (label, {part: value}); parts: (key, css class, name).  One axis: shares of a frame."""
    left, right, rh, top = 200, 20, 34, 24
    pw = width - left - right; h = top + rh * len(rows) + 30
    X = lambda v: left + pw * v / vmax
    o = ['<svg viewBox="0 0 %d %d" width="100%%" role="img" aria-label="Where a frame\'s time goes" %s>' % (width, h, FONT)]
    for v in (0, .25, .5, .75, 1.0):
        o.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%d" class="%s"/>' % (X(v), top, X(v), h - 26, 'axis' if v == 0 else ('rule' if v == 1 else 'grid')))
        o.append(_txt(X(v), h - 10, '%.2f' % v if v not in (0, 1) else ('0' if v == 0 else '1.0'), anchor='middle', size=11))
    o.append(_txt(X(1), 12, 'one frame', anchor='middle', size=11))
    for i, (lab, vals) in enumerate(rows):
        y = top + i * rh + 6; x = 0.0
        o.append(_txt(left - 10, y + 14, lab, anchor='end', size=12))
        for key, cls, name in parts:
            v = vals.get(key, 0)
            if v <= 0: continue
            w = pw * v / vmax
            tip = '%s: %s takes %.3f of a frame on average' % (lab, name.lower(), v)
            o.append('<rect x="%.1f" y="%d" width="%.1f" height="20" rx="2" class="%s" data-tip="%s"/>' % (X(x) + 1, y, max(w - 2, 1), cls, escape(tip, quote=True)))
            x += v
        o.append(_txt(X(x) + 6, y + 14, '%.2f' % x, cls='t1 halo', size=12, weight=600))
    o.append('</svg>')
    return ''.join(o)


def timeline(series, width=760, ymin=.4, marks=()):
    """series: (css class suffix, name, values per 10 seconds of play); marks: (minute, label)
    for moments of the first series' run worth pointing at."""
    left, right, top, ph = 44, 170, 12, 190
    pw = width - left - right; n = max(len(s[2]) for s in series)
    X = lambda i: left + pw * i / (n - 1); Y = lambda v: top + ph * (1 - (v - ymin) / (1 - ymin))
    o = ['<svg viewBox="0 0 %d %d" width="100%%" role="img" aria-label="Game speed over ten minutes of play" %s>' % (width, top + ph + 34, FONT)]
    for v in (.4, .5, .6, .7, .8, .9, 1.0):
        o.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" class="%s"/>' % (left, Y(v), left + pw, Y(v), 'axis' if v == ymin else 'grid'))
        o.append(_txt(left - 8, Y(v) + 4, '%d%%' % round(v * 100), anchor='end', size=11))
    for m in range(0, 11, 2):
        i = m * 6
        if i <= n - 1: o.append(_txt(X(i), top + ph + 16, '%d min' % m if m else '0', anchor='middle', size=11))
    for at, lab in marks:
        x = left + pw * (at * 6) / (n - 1)
        if x > left + pw: continue
        o.append('<line x1="%.1f" y1="%d" x2="%.1f" y2="%.1f" class="rule"/>' % (x, top + 12, x, top + ph))
        o.append(_txt(x, top + 8, lab, anchor='middle', size=11))
    ends = []
    for cls, name, vals in series:
        pts = ' '.join('%.1f,%.1f' % (X(i), Y(max(v, ymin))) for i, v in enumerate(vals))
        o.append('<polyline points="%s" class="l%s"/>' % (pts, cls))
        ends.append([Y(max(vals[-1], ymin)), cls, name, X(len(vals) - 1), vals[-1]])
    ends.sort()
    for j in range(1, len(ends)):                               # keep the end labels apart
        if ends[j][0] - ends[j - 1][0] < 15: ends[j][0] = ends[j - 1][0] + 15
    for y, cls, name, x, v in ends:
        o.append('<circle cx="%.1f" cy="%.1f" r="4" class="f%s ring"/>' % (x, Y(max(v, ymin)), cls))
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" class="grid"/>' % (x + 6, Y(max(v, ymin)), left + pw + 12, y))
        o.append(_txt(left + pw + 16, y + 4, name, cls='t1', size=12))
    # hover: one transparent column per sample
    for i in range(n):
        tip = 'Minute %d:%02d to %d:%02d — ' % (i // 6, i % 6 * 10, (i + 1) // 6, (i + 1) % 6 * 10) + '; '.join(
            '%s %.0f%%' % (name, vals[i] * 100) for cls, name, vals in series if i < len(vals))
        o.append('<rect x="%.1f" y="%d" width="%.1f" height="%d" fill="transparent" data-tip="%s"/>' % (X(i) - pw / (n - 1) / 2, top, pw / (n - 1), ph, escape(tip, quote=True)))
    o.append(_txt(left, top + ph + 31, 'Time into the match (each point is 10 seconds of play)', size=11))
    o.append('</svg>')
    return ''.join(o)
