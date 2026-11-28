#!/usr/bin/env python3
"""Write docs/slowdown-investigation.html from the measurements.

  tools/summarize.py && tools/report.py

Reads docs/data/measurements.json (tools/summarize.py), docs/data/extra.json (figures typed
in from one-off runs: other emulators, AI levels, rings) and, when they are there, the time
profiles build/prof_br480/prof.txt and build/prof_br_on/prof.txt.  The page is one file with
nothing loaded from outside.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import charts

M = json.load(open('docs/data/measurements.json'))
X = json.load(open('docs/data/extra.json'))
VB = 357366.0

# ---------------------------------------------------------------- profile, by part of the game
GROUPS = [
    ('idle', 'Waiting for vblank', [(0x828000, 0x828023), (0x80D1C3, 0x80D1D9)]),
    # $85:C1AD is called at the end of a pass, but $80:D794 puts the rest of it off until the
    # vblank handler: the shadows' window registers ($C5:6BAA) and the wrestlers' new tiles ($C1:38F3)
    ('nmi', 'Vblank handler (uploads to video memory, sound, pads)', [(0x80D1FE, 0x80DCFB), (0x800000, 0x807FFF), (0x80F200, 0x80F4FF),
                                                                       (0xC138F3, 0xC143DD), (0x85C1AD, 0x85C1BC), (0xC56BAA, 0xC56BFF)]),
    ('draw', 'Building the sprite table', [(0xC10BF5, 0xC138F2)]),
    ('shadow', "Building the shadows' window tables", [(0xC569CD, 0xC56BA9)]),
    ('pack', "Packing the sprite table's size bits", [(0x80DCFC, 0x80DD5D)]),
]


def profile(path):
    if not os.path.exists(path): return None
    tot = 0; per = {}; g = {k: 0 for k, _, _ in GROUPS}; g['logic'] = 0
    for line in open(path):
        if line.startswith('#'): tot = int(line.split()[2]); continue
        f = line.split(); ad = int(f[0], 16); t = int(f[2])
        for k, _, rs in GROUPS:
            if any(lo <= ad <= hi for lo, hi in rs): g[k] += t; break
        else: g['logic'] += t
    return {k: v / tot for k, v in g.items()}, tot / VB


def shot(path, alt):
    """A screenshot, inlined; drawn at twice its size with hard pixels."""
    import base64
    if not os.path.exists(path): return ''
    return '<img src="data:image/png;base64,%s" alt="%s" width="512" height="448">' % (base64.b64encode(open(path, 'rb').read()).decode(), alt)


def pct(v, d=0): return ('%.' + str(d) + 'f%%') % (v * 100)
def fps(v): return '%.0f' % (v * 60.0988)


LABEL = {'br': 'Battle royal (4 wrestlers)', 'tag': 'Tag match (4 wrestlers)', '1v1': 'Singles (2 wrestlers)'}
SH = {'on': 'Shadows on', 'auto': 'Shadows auto', 'off': 'Shadows off'}


def results_table():
    rows = []
    for m in ('br', 'tag', '1v1'):
        for s in ('on', 'auto', 'off'):
            k = '%s_%s' % (m, s)
            if k not in M: continue
            r = M[k]
            note = ''
            if s == 'auto': note = 'drawn' if m == '1v1' else 'not drawn'
            rows.append('<tr><td class="nw"><b>%s</b></td><td class="nw">%s%s</td><td class="n nw">%.1f min</td><td class="n">%s</td><td class="n">%s</td><td class="n">%s</td><td class="n">%s</td><td class="n">%s</td>'
                        '<td class="n">%s</td><td class="n">%.2f</td><td class="n">%.2f</td><td class="n">%.2f</td></tr>' % (
                            LABEL[m].split(' (')[0] if s == 'on' else '', SH[s][8:].capitalize(), ' <span class="dim">(%s)</span>' % note if note else '', r['minutes'],
                            pct(r['speed'], 1), fps(r['speed']), pct(r['late'], 1), pct(r['worst60']), pct(r['worst10']), pct(r['worst1']),
                            r['load']['mean'], r['load']['p99'], r['load']['max']))
    return ('<table><thead><tr><th>Match</th><th>Shadows</th><th class="n">Match length</th><th class="n">Average speed</th><th class="n">Frames a second</th>'
            '<th class="n">Passes that ran long</th><th class="n">Slowest minute</th><th class="n">Slowest 10 seconds</th><th class="n">Slowest second</th>'
            '<th class="n">Load, mean</th><th class="n">Load, 99th pct.</th><th class="n">Load, highest</th></tr></thead><tbody>'
            + ''.join(rows) + '</tbody></table>')


def whatif_table():
    keys = [k for k in ('br_on', 'tag_on', 'br_auto', 'tag_auto') if k in M]
    head = ''.join('<th class="n">%s,<br>%s</th>' % (LABEL[k.split('_')[0]].split(' (')[0], SH[k.split('_')[1]].lower()) for k in keys)
    rows = ['<tr><td>As it is now</td>' + ''.join('<td class="n">%s</td>' % pct(M[k]['speed']) for k in keys) + '</tr>']
    def cell(w):
        v = w['speed']
        return '<td class="n">%s</td>' % ('100%' if w['late'] == 0 else pct(v, 1))
    for i, w in enumerate(M[keys[0]]['whatif']):
        rows.append('<tr><td>%s</td>%s</tr>' % (w['name'], ''.join(cell(M[k]['whatif'][i]) for k in keys)))
    return '<table><thead><tr><th>If&hellip;</th>%s</tr></thead><tbody>%s</tbody></table>' % (head, ''.join(rows))


def comp_rows():
    out = []
    for k, lab in (('1v1_auto', 'Singles, shadows drawn'), ('tag_auto', 'Tag, no shadows'), ('br_auto', 'Battle royal, no shadows'),
                   ('tag_on', 'Tag, shadows on'), ('br_on', 'Battle royal, shadows on')):
        if k in M: out.append((lab, M[k]['comp']))
    return out


PARTS = [('logic', 'f1', 'Game logic'), ('draw', 'f2', 'Building the sprite table'), ('shadow', 'f3', "Shadows' window tables"),
         ('pack', 'f4', 'Packing size bits'), ('nmi', 'f5', 'Vblank handler')]


def comp_table():
    rows = []
    for lab, c in comp_rows():
        tot = sum(c[k] for k, _, _ in PARTS)
        rows.append('<tr><td>%s</td>%s<td class="n"><b>%.2f</b></td></tr>' % (lab, ''.join('<td class="n">%.3f</td>' % c[k] for k, _, _ in PARTS), tot))
    return ('<table><thead><tr><th>Match</th>' + ''.join('<th class="n">%s</th>' % n for _, _, n in PARTS) + '<th class="n">Total</th></tr></thead><tbody>'
            + ''.join(rows) + '</tbody></table>')


def profile_table():
    a = profile('build/prof_br480/prof.txt'); b = profile('build/prof_br_on/prof.txt')
    if not a and not b: return '<p class="dim">(Time profiles not recorded yet.)</p>'
    names = dict((k, n) for k, n, _ in GROUPS); names['logic'] = 'Game logic (everything else)'
    order = ['draw', 'logic', 'shadow', 'nmi', 'pack', 'idle']
    head = '<th>Part of the game</th>'
    if a: head += '<th class="n">Shadows off<br><span class="dim">%d vblanks</span></th>' % round(a[1])
    if b: head += '<th class="n">Shadows on<br><span class="dim">%d vblanks</span></th>' % round(b[1])
    rows = []
    for k in order:
        r = '<td>%s</td>' % names[k]
        if a: r += '<td class="n">%s</td>' % pct(a[0][k], 1)
        if b: r += '<td class="n">%s</td>' % pct(b[0][k], 1)
        rows.append('<tr>%s</tr>' % r)
    return '<table><thead><tr>%s</tr></thead><tbody>%s</tbody></table>' % (head, ''.join(rows))


CSS = '''
:root{color-scheme:light;--page:#f9f9f9;--surface:#fff;--ink:#191919;--ink2:#666;--grid:#e7e7e7;--axis:#c2c2c2;--border:rgba(11,11,11,.10);
--s1:#257de0;--s2:#f47230;--s3:#00b894;--s4:#f2a600;--s5:#ee7fac;--code:#f1f1f1;--note:#f3f7fd;--noteb:#cce3fd}
@media (prefers-color-scheme:dark){:root{color-scheme:dark;--page:#0b0b0b;--surface:#191919;--ink:#efefef;--ink2:#9c9c9c;--grid:#303030;--axis:#474747;
--border:rgba(255,255,255,.10);--s1:#338ced;--s2:#e76624;--s3:#00a888;--s4:#d28e05;--s5:#e24d8b;--code:#262626;--note:#15202e;--noteb:#0e3d7e}}
*{box-sizing:border-box}
body{margin:0;background:var(--page);color:var(--ink);font:16px/1.6 system-ui,-apple-system,"Segoe UI",sans-serif}
main{max-width:880px;margin:0 auto;padding:48px 24px 96px}
h1{font-size:30px;line-height:1.2;margin:0 0 8px;letter-spacing:-.01em}
h2{font-size:21px;margin:56px 0 12px;padding-top:20px;border-top:1px solid var(--grid)}
h3{font-size:16px;margin:28px 0 8px}
p{margin:0 0 14px} .lead{font-size:18px} .dim{color:var(--ink2)} .sub{color:var(--ink2);margin-bottom:28px}
code{font:13px/1.4 ui-monospace,"SF Mono",Menlo,Consolas,monospace;background:var(--code);padding:1px 5px;border-radius:4px;white-space:nowrap}
.card{background:var(--surface);border:1px solid var(--border);border-radius:10px;padding:20px 22px;margin:18px 0 22px}
.card h3{margin:0 0 2px;font-size:15px} .card .cap{color:var(--ink2);font-size:13px;margin:0 0 12px}
.tiles{display:grid;grid-template-columns:repeat(4,1fr);gap:12px;margin:22px 0}
.tile{background:var(--surface);border:1px solid var(--border);border-radius:10px;padding:14px 16px}
.tile .v{font-size:28px;font-weight:600;line-height:1.1} .tile .l{font-size:13px;color:var(--ink2);margin-top:6px;line-height:1.35}
@media (max-width:700px){.tiles{grid-template-columns:repeat(2,1fr)}}
table{border-collapse:collapse;width:100%;font-size:13.5px;margin:6px 0 4px}
th,td{text-align:left;padding:7px 10px;border-bottom:1px solid var(--grid);vertical-align:top}
th{font-weight:600;color:var(--ink2);font-size:12.5px;line-height:1.3;vertical-align:bottom} tbody th{vertical-align:top;white-space:nowrap}
td.n,th.n{text-align:right;font-variant-numeric:tabular-nums} .nw{white-space:nowrap}
.scroll{overflow-x:auto}
.legend{display:flex;flex-wrap:wrap;gap:6px 18px;font-size:12.5px;color:var(--ink2);margin:0 0 10px}
.key{display:inline-flex;align-items:center;gap:6px}.sw{display:inline-block;width:12px;height:12px;border-radius:3px}
.sw.dot{border-radius:50%;width:10px;height:10px}.sw.line{height:2px;width:16px;border-radius:1px}
.sw.f1,.sw.l1{background:var(--s1)}.sw.f2,.sw.l2{background:var(--s2)}.sw.f3,.sw.l3{background:var(--s3)}.sw.f4{background:var(--s4)}.sw.f5{background:var(--s5)}
svg{display:block;overflow:visible}
svg .t1{fill:var(--ink)} svg .t2{fill:var(--ink2)} svg .grid{stroke:var(--grid);stroke-width:1} svg .axis{stroke:var(--axis);stroke-width:1}
svg .rule{stroke:var(--ink2);stroke-width:1}
svg .f1{fill:var(--s1)} svg .f2{fill:var(--s2)} svg .f3{fill:var(--s3)} svg .f4{fill:var(--s4)} svg .f5{fill:var(--s5)}
svg .ring{stroke:var(--surface);stroke-width:2} svg .halo{paint-order:stroke;stroke:var(--surface);stroke-width:4px;stroke-linejoin:round}
svg polyline{fill:none;stroke-width:2;stroke-linejoin:round;stroke-linecap:round} svg .l1{stroke:var(--s1)} svg .l2{stroke:var(--s2)} svg .l3{stroke:var(--s3)}
details{margin:10px 0 0;font-size:13px} summary{cursor:pointer;color:var(--ink2)}
.note{background:var(--note);border-left:3px solid var(--noteb);padding:12px 16px;border-radius:0 8px 8px 0;margin:16px 0;font-size:15px}
ul,ol{margin:0 0 14px;padding-left:22px} li{margin-bottom:6px}
#tip{position:fixed;pointer-events:none;background:var(--ink);color:var(--surface);font-size:12.5px;line-height:1.35;padding:7px 10px;border-radius:6px;max-width:300px;display:none;z-index:9}
.two{display:grid;grid-template-columns:1fr 1fr;gap:18px}@media (max-width:700px){.two{grid-template-columns:1fr}}
.shots{display:grid;grid-template-columns:1fr 1fr;gap:16px;margin:26px 0 8px}.shots figure{margin:0}.shots img{width:100%;height:auto;image-rendering:pixelated;border-radius:8px;display:block}
figcaption{font-size:13px;color:var(--ink2);margin-top:6px;line-height:1.4}@media (max-width:700px){.shots{grid-template-columns:1fr}}
.opt{background:var(--surface);border:1px solid var(--border);border-radius:10px;padding:16px 18px}.opt h3{margin-top:0}
'''

JS = '''
const tip=document.getElementById('tip');
document.addEventListener('mousemove',e=>{const t=e.target.closest('[data-tip]');
 if(!t){tip.style.display='none';return}
 tip.textContent=t.dataset.tip;tip.style.display='block';
 const w=tip.offsetWidth,h=tip.offsetHeight;let x=e.clientX+14,y=e.clientY+14;
 if(x+w>innerWidth-8)x=e.clientX-w-14;if(y+h>innerHeight-8)y=e.clientY-h-14;
 tip.style.left=x+'px';tip.style.top=y+'px'});
'''


def main():
    bo, ba, to, ta, s1 = M['br_on'], M['br_auto'], M['tag_on'], M['tag_auto'], M['1v1_auto']
    boff = M.get('br_off', ba)
    speed_rows = []
    for m in ('br', 'tag', '1v1'):
        first = True
        for s in ('on', 'auto', 'off'):
            k = '%s_%s' % (m, s)
            if k not in M: continue
            lab = SH[s]
            if s == 'auto': lab += ' (shadows drawn)' if m == '1v1' else ' (the game turns them off)'
            speed_rows.append((LABEL[m].split(' (')[0] if first else '', lab, M[k]['speed'], M[k]['worst1'], '')); first = False
    hist = charts.histograms([
        ('Singles', 'shadows drawn', s1['bins']), ('Tag', 'no shadows (auto)', ta['bins']),
        ('Battle royal', 'no shadows (auto)', ba['bins']), ('Battle royal', 'shadows on', bo['bins'])])
    tl = charts.timeline([('2', 'Battle royal, shadows on', bo['timeline']), ('1', 'Battle royal, shadows auto', ba['timeline']),
                          ('3', 'Tag, shadows on', to['timeline'])],
                         )
    stk = charts.stacked(comp_rows(), PARTS)
    wi = {w['name']: w for w in bo['whatif']}
    others = list(X['ai'].values()) + list(X['ring'].values())
    by = lambda m, n: next(b['late'] for b in m['by_sprites'] if b['sprites'] == n)
    late_para = ''
    for k, lab in (('br_on', 'the shadows-on battle royal'), ('br_auto', 'the battle royal without shadows')):
        c = M[k].get('comp_late')
        if c:
            late_para += ('<p>In the passes that ran long in %s, the sprite table took %.2f of a frame (%.0f sprites), game logic %.2f, %sthe packing %.2f '
                          'and the vblank handler %.2f, for %.2f in all.</p>' % (lab, c['draw'], c['sprites'], c['logic'],
                          'the shadows %.2f, ' % c['shadow'] if c['shadow'] > .001 else '', c['pack'], c['nmi'],
                          c['draw'] + c['logic'] + c['shadow'] + c['pack'] + c['nmi']))
    if late_para: late_para = '<p>The averages include the easy stretches. The passes that matter are the ones that go over:</p>' + late_para

    html = f'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Super Fire Pro Wrestling X Premium: where the slowdown comes from</title>
<style>{CSS}</style></head><body><main>

<h1>Super Fire Pro Wrestling X Premium: where the slowdown comes from</h1>
<p class="sub">Investigation notes, November 27, 2026. Nothing in the game has been changed yet; this is the measuring that comes before.</p>

<p class="lead">The slowdown is real, and it has one main trigger: the <b>Shadows</b> setting on the game's Option screen. With shadows on and four
wrestlers in the match, the game runs at about {pct(bo['speed'])} of its proper speed over a whole match, and drops to half speed for stretches when all four are fighting
close together (its slowest minute ran at {pct(bo['worst60'])}). With the default setting it runs at {pct(ba['speed'])} with short stutters. It looks fixable without an SA-1.</p>

<div class="tiles">
<div class="tile"><div class="v">{pct(bo['speed'])}</div><div class="l">four-man battle royal with Shadows on, average over the match ({fps(bo['speed'])} frames a second). Slowest minute: {pct(bo['worst60'])}</div></div>
<div class="tile"><div class="v">{pct(to['speed'])}</div><div class="l">tag match with Shadows on. Slowest minute: {pct(to['worst60'])}</div></div>
<div class="tile"><div class="v">{pct(ba['speed'])}</div><div class="l">battle royal with Shadows on Auto, the default. Slowest second: {pct(ba['worst1'])}</div></div>
<div class="tile"><div class="v">100%</div><div class="l">singles: not one dropped frame in a whole match, shadows and all</div></div>
</div>

<div class="shots">
<figure>{shot('docs/data/shadows-on.png', 'A four-man battle royal with shadows under the wrestlers')}<figcaption>Shadows on: black shadows under the wrestlers, and the match in slow motion.</figcaption></figure>
<figure>{shot('docs/data/shadows-auto.png', 'The same kind of match without shadows')}<figcaption>Shadows on Auto: with four wrestlers the game leaves the shadows out.</figcaption></figure>
</div>

<h2>What was found, in short</h2>
<ul>
<li><b>The game has no slack with four wrestlers.</b> Every frame it does all its work and then waits for the next vertical blank. In a singles match
that work takes about {s1['load']['mean']:.2f} of a frame's time. With four wrestlers and no shadows it takes {ba['load']['mean']:.2f} on average and goes over 1.0 on
{pct(ba['late'], 1)} of frames. With shadows on it averages {bo['load']['mean']:.2f}. Any frame that needs even a little more than 1.0 costs two, which is why the game
drops straight to half speed and not to something in between.</li>
<li><b>The developers knew.</b> "Auto", the default for Shadows, means: draw shadows unless the match has four wrestlers. It is their own
workaround. Someone who sets Shadows to "On" gets the slowdown SCD described. On Auto the four-man matches lose their shadows and still stutter.</li>
<li><b>AI level and ring don't matter much.</b> Battle royals at AI levels 1, 4 and 8 and in five different rings all ran between {pct(min(others))} and
{pct(max(others))} with shadows on Auto. None of them comes near what the Shadows setting does.</li>
<li><b>The Japanese ROM and the translation perform the same,</b> and so do Mesen, bsnes and Snes9x, within a couple of percent.</li>
<li><b>Most of the time goes to drawing, not to wrestling logic.</b> Building the list of sprites for the wrestlers takes {ba['comp']['draw']:.2f} of a frame on
average in a four-man match, against {ba['comp']['logic']:.2f} for everything the game does to decide what happens. Shadows add {bo['comp']['shadow']:.2f}. Both
routines are written in a way that leaves a lot of room.</li>
<li><b>The translation is not in the way.</b> It changes text and font data in three banks and no code that runs during a match. A speed patch
would touch other parts of the ROM.</li>
</ul>

<div class="note"><b>Recommendation.</b> Don't start with the SA-1. Rewrite the three hot routines for the console's own CPU, measure again, and
only then decide whether a chip is still needed. The estimate further down says that making the sprite routine and the two
smaller ones twice as fast takes the shadows-on battle royal from {pct(bo['speed'])} to full speed, and that even a sprite routine only 30% faster takes it to {pct(wi['Sprite table built 30% faster']['speed'])}. That would be a patch that runs on a real
console and on any flash cart or emulator, and it would apply over the Japanese ROM or the translated one.</div>

<h2>The game and the two ROMs</h2>
<div class="scroll"><table><tbody>
<tr><th>Original</th><td><code>Super Fire Pro Wrestling X Premium (Japan).sfc</code>, 4,194,304 bytes, no copier header, CRC32 <code>82DE1380</code>,
SHA-1 <code>1d3b397ce08f88b6787df63d1914bdaeb2c3999c</code>. Internal title <code>SFPX PREMIUM version</code>, checksum <code>$0242</code> (valid).</td></tr>
<tr><th>Mapping</th><td>HiROM, FastROM (map mode <code>$31</code>), 32 Mbit, 32 KB of battery-backed RAM, no extra chip. The game does switch the fast ROM
timing on, and its code runs from the fast banks (<code>$80</code> and up, <code>$C0</code> and up), so there is no cheap gain to be had from a FastROM conversion.</td></tr>
<tr><th>Translation</th><td>The "Brian" translation from RHDN (<code>sfpwxp-brian.ips</code>, in <code>sfpwxp-brian.zip</code>). Applied to the original it gives a ROM
with CRC32 <code>2FC8605A</code>. It leaves the header's checksum as it was, so the checksum no longer matches; emulators don't mind.</td></tr>
<tr><th>What the translation changes</th><td>51,113 bytes, all in three banks: 13 bytes of a table in <code>$C5</code> (at <code>$C5:EBE0</code>), and text, names and font
data in <code>$C8</code> and <code>$C9</code>. Nothing in <code>$C0</code>, <code>$C1</code>, the lower part of <code>$C5</code>, or the banks the engine runs from.</td></tr>
<tr><th>Free space</th><td>About 49 KB in runs of 2 KB or more, among them 4.3 KB at <code>$C1:6F03</code> and 6.9 KB at <code>$C1:E4D6</code> (the bank the sprite
routines live in) and 15.8 KB at <code>$D5:C220</code>. Enough for rewritten routines without growing the ROM.</td></tr>
</tbody></table></div>

<h2>How the game paces itself</h2>
<p>A match is one loop (<code>$C0:2D6D</code> to <code>$C0:3D6D</code>). Each pass moves the wrestlers, decides what the computer's wrestlers do, builds the
sprite table and, if shadows are on, the shadows. It then calls <code>$80:D19E</code>, which waits for the next vertical blank. The vblank handler
(<code>$80:D1FE</code>) sends the sprite table and any new wrestler graphics to video memory and lets the loop go round again.</p>
<p>If a pass is still working when the vertical blank arrives, the handler does nothing that frame and the picture stays as it was. The pass
finishes a little later and then has to wait for the <em>next</em> vertical blank. So a pass either fits in one frame or takes two. The game
doesn't skip anything to catch up: the match clock, the animation and the controls all run slower. That is why the trouble shows up as
slow motion and not as choppiness.</p>
<p>In this document, <b>load</b> is how much of one frame's time a pass needs, with the vblank handler's own time counted in. Under 1.0 the game
runs at full speed. Over 1.0 that pass takes two frames.</p>

<h2>Measurements</h2>
<p>Every match here was played by the computer on all sides, so no one's playing decides the result. The matches are typed in from the title
screen by a script, the same way each time, and run for ten minutes of real time (36,000 vertical blanks) in Mesen 2, which counts the console's
clock exactly. For every pass of the game's loop the script records how long it worked and whether it fit in a frame.</p>
<p>The wrestlers were the first few on the New Japan roster, in the HWA ring, at AI level 1, three-count rules,
15 minutes, unless a line says otherwise.</p>
<p>Only the match itself is counted, from the wrestlers' entrance to the last bell, not the results screen after it. Some matches ended before
the ten minutes were up; "Match length" says how much was measured. A different Shadows setting also means a different match, since a few
frames' difference in the menus changes the game's random numbers.</p>
<p>Averages are over the whole match, and a match isn't equally heavy all the way through. The load follows the number of sprites on screen,
which is highest early on, when everyone is on his feet and close together. In the shadows-on battle royal, passes with 50 to 54 sprites in the table
ran long {pct(by(bo, 50))} of the time, and passes with 65 or more ran long more than half the time. So read the slowest-minute and slowest-ten-seconds columns
as what a busy stretch of a match feels like.</p>

<div class="card"><h3>Game speed by match type and Shadows setting</h3>
<p class="cap">Percent of full speed over a whole match. Hover for details.</p>
{charts.legend([('f1', 'Average over the match'), ('f2', 'Slowest single second', 'dot')])}
{charts.speed_bars(speed_rows)}
</div>

<div class="scroll">{results_table()}</div>
<p class="dim" style="font-size:13px">"Passes that ran long" is the share of passes that needed more than one frame. Load is in frames: 1.00 is all of a frame's time.
Match length is in real minutes; a slowed-down match shows less on its own clock.</p>

<div class="card"><h3>Speed through the match</h3>
<p class="cap">Each point is ten seconds of the match. With shadows on, the battle royal starts out at little more than half speed. It picks up
as the match goes on and fewer sprites are on screen at once ({bo['sprites_timeline'][1]:.0f} on average in its first minute, {bo['sprites_timeline'][-1]:.0f} at the end).</p>
{charts.legend([('l2', 'Battle royal, shadows on', 'line'), ('l1', 'Battle royal, shadows auto', 'line'), ('l3', 'Tag, shadows on', 'line')])}
{tl}
</div>

<div class="card"><h3>How much of a frame each pass needs</h3>
<p class="cap">Share of passes by load. Everything to the right of the line at 1.0 is a pass that took two frames.</p>
{charts.legend([('f1', 'Fits in one frame'), ('f2', 'Takes two frames')])}
{hist}
</div>
<p>The last two panels are the whole story. Without shadows, the four-man match sits just under the line and a few percent of passes
spill over it. Turning shadows on moves the whole hump to the right by about a tenth of a frame, and then half the passes are over.</p>

<h3>Things that turned out not to matter</h3>
<div class="scroll"><table><thead><tr><th>Varied</th><th>Result</th></tr></thead><tbody>
<tr><td>AI level (battle royal, shadows auto)</td><td>Level 1: {pct(X['ai']['1'], 1)}. Level 4: {pct(X['ai']['4'], 1)}. Level 8: {pct(X['ai']['8'], 1)}.</td></tr>
<tr><td>Ring (battle royal, AI level 8, shadows auto)</td><td>HWA {pct(X['ring']['HWA'], 1)}, New Japan {pct(X['ring']['New Japan'], 1)}, FMW+IWA {pct(X['ring']['FMW+IWA'], 1)},
Michinoku {pct(X['ring']['Michinoku'], 1)}, Heisei {pct(X['ring']['Heisei'], 1)}.</td></tr>
<tr><td>Japanese ROM against the translation</td><td>Over the same 20 seconds of a battle royal: {X['rom']['jp']} and {X['rom']['en']} frames a second.</td></tr>
<tr><td>Emulator (shadows auto)</td><td>Battle royal: Mesen 2 {pct(X['emu']['mesen_br'], 1)}, bsnes {pct(X['emu']['bsnes_br'], 1)}, Snes9x {pct(X['emu']['snes9x_br'], 1)}.
Tag: {pct(X['emu']['mesen_tag'], 1)}, {pct(X['emu']['bsnes_tag'], 1)}, {pct(X['emu']['snes9x_tag'], 1)}. (A match doesn't play out the same way in two emulators, because the game stirs its random numbers while it waits for
vblank, so these are three different matches of the same kind.)</td></tr>
</tbody></table></div>
<p class="dim" style="font-size:13px">These were separate runs from the ones in the table above, so the battle royal and tag figures differ from it by a point or so.</p>

<h3>Not measured yet</h3>
<ul>
<li>Matches with people at the pads. A human wrestler should cost the same or a little less than a computer one, but it hasn't been run.</li>
<li>The other modes (World Championship, Exciting Tournament, Mega Fight League, Elimination Match) and edited wrestlers. They use the same match engine.</li>
<li>A real console. Mesen and bsnes are cycle-accurate and agree, so a console should too.</li>
<li>How the picture looks with four shadows. Only two shadows can be drawn in a frame (see below), so the game takes the wrestlers two at a time.</li>
</ul>

<h2>Where the time goes</h2>
<div class="card"><h3>An average pass, by what it is spent on</h3>
<p class="cap">Shares of one frame's time, averaged over each match. What is left before 1.0 is spent waiting.</p>
{charts.legend([(c, n) for _, c, n in PARTS])}
{stk}
<details><summary>The same as a table</summary><div class="scroll">{comp_table()}</div></details>
</div>

{late_para}
<p>And from an exact profile of a few seconds of the battle royal with all four fighting (every instruction timed), as shares of all CPU time:</p>
<div class="scroll">{profile_table()}</div>
<p>The shadows-on column looks odd at first, with nearly half the time spent waiting. That is the half-speed cliff: a pass that runs a little
over one frame then sits idle until the end of the second one. The work itself is the same as in the other column, plus the shadows.</p>

<h3>The sprite table (<code>$C1:0BF5</code>)</h3>
<p>Each wrestler on screen is made of about 13 sprites, so a four-man match with the referee puts 55 to 75 in the table every pass. The routine
goes through the figures (<code>$C1:1830</code>) and for each one walks a list in ROM: two bytes of position and two of tile and flags for every
sprite. It costs about 2,400 master clocks per sprite, which is close to 90 instructions. A tighter version of the same job should manage with about half
of that. Where the time goes:</p>
<ul>
<li>Whether the figure is mirrored, and which way up, is tested again for every sprite, though it is the same for the whole figure.</li>
<li>The position in the table is loaded from memory and stored back for every sprite.</li>
<li>Two wrestlers in a hold are drawn by one routine (<code>$C1:1CB8</code>) that has to interleave their body parts, so an arm can be in front of the other
man's chest. It does this by reading both lists from the start once for each layer, four passes or more, and skipping the sprites that
belong to other layers. Most of the sprites it reads on a pass are skipped.</li>
<li>The size bit and the ninth bit of the horizontal position are written as one byte per sprite and packed into the real table afterwards, by a
separate routine (<code>$80:DCFC</code>) that always packs all 128 entries.</li>
<li>The routine uses the stack pointer as a spare register, and switches the vblank interrupt off while it does.</li>
</ul>

<h3>Shadows (<code>$C5:6A1D</code>)</h3>
<p>Shadows aren't sprites. They are drawn with the console's two window registers, changed on every scan line by HDMA: each shadow is a table
of 32 left and right edges, built by this routine every pass from a shape table in RAM. Since there are only two windows, it builds the tables
for two wrestlers per pass and takes the two pairs in turn. That costs {bo['comp']['shadow']:.2f} of a frame, every pass, however many wrestlers are on screen. The
loop is a straightforward one and spends about 22 instructions on each edge.</p>
<p>The setting is at <code>$15B2</code> (0 auto, 1 on, 2 off). When a match is set up, <code>$C5:11DB</code> turns it into a flag at <code>$103B</code>: on Auto,
shadows are switched off if the match has four wrestlers (<code>$0FA1</code> = 4).</p>

<h3>The vblank handler (<code>$80:D1FE</code>)</h3>
<p>It takes {ba['comp']['nmi']:.2f} of a frame on average and up to {max(ba['nmi_max'], bo['nmi_max']):.2f}. Nearly all of that is copying to video memory, mostly new graphics for wrestlers
whose pose changed. When there is a lot to copy the handler runs past the end of the vertical blank and into the top of the next picture (it keeps the
screen blanked until it is done). That time comes out of the next pass's frame. This part can't be made faster by a quicker CPU, the SA-1 included:
the copying runs at the speed of the console's DMA.</p>

<h3>Game logic</h3>
<p>Everything else, about {ba['comp']['logic']:.2f} of a frame with four wrestlers and {s1['comp']['logic']:.2f} with two. It is spread over many routines and none stands
out the way the sprite table does. It has not been looked at closely.</p>

<h2>What could be done</h2>
<div class="two">
<div class="opt"><h3>A. Rewrite the hot routines for the console's own CPU</h3>
<p>Replace the sprite table routines, the shadow routine and the packing routine with faster ones that produce the same tables. No chip.</p>
<ul>
<li>Small: three routines, perhaps 1&ndash;2 KB of new code, and there is room for it in the ROM.</li>
<li>Easy to prove right: the new routines have to write the same sprite and window tables, byte for byte, as the old ones, and a test can check that on every frame of a match.</li>
<li>Runs on a real console, on every flash cart and in every emulator.</li>
<li>Doesn't touch anything the translation touches.</li>
<li>Limit: it can't make the game logic or the vblank handler faster. If the estimate below is too hopeful, the shadows-on battle royal ends up better but not at full speed.</li>
</ul></div>
<div class="opt"><h3>B. An SA-1 port</h3>
<p>Add the chip and move work onto it, as with Outlander.</p>
<ul>
<li>A HiROM game is a harder fit than Outlander was. The SA-1 maps the banks from <code>$80</code> to <code>$BF</code> differently from HiROM, and this game runs
its engine from them. The ROM would have to be laid out again (probably grown to 6 MB), and the save RAM moved.</li>
<li>The SA-1 can't see the console's work RAM, where the wrestlers' records and the sprite table live. Either that memory moves (thousands of patched
addresses) or it is copied back and forth every pass.</li>
<li>Moving only the sprite routine to the chip probably gains little over option A, because most of what the routine costs is waste that can be removed where it is.</li>
<li>Its advantage would be the game logic as well, which means the larger kind of port.</li>
<li>Needs SA-1 support wherever it is played.</li>
</ul></div>
</div>

<h3>An estimate of what option A buys</h3>
<p>Each pass's recorded time is split into its parts, the parts are scaled, and the passes that would then run long are counted. This is an
estimate from the recorded frames, not a measurement of a patched game.</p>
<div class="scroll">{whatif_table()}</div>
<p class="dim" style="font-size:13px">Each cell is the speed the match would average. 100% means not one pass of the recorded match would run long; 100.0% means a handful still would.</p>
<p>The last line is roughly what a full SA-1 port could do. The lines above it get most of the way there. What stands between option A and full
speed is the vblank handler's worst frames, which neither option helps with, and those are few.</p>

<h3>Open questions</h3>
<ul>
<li>Is the target four wrestlers at full speed <em>with shadows on</em>? That is the harder target and the one SCD's complaint is about. Fixing only
the default setting would be easier.</li>
<li>If it is, should Auto then keep shadows in four-man matches, since the reason for turning them off would be gone?</li>
<li>How should it be released so the translation and the speed patch can be combined? One patch against the Japanese ROM would also apply cleanly
before the translation's IPS, since the two don't overlap. A patch against the translated ROM would be simpler for players who want both.</li>
</ul>

<h2>Reference</h2>
<h3>Addresses</h3>
<div class="scroll"><table><tbody>
<tr><td><code>$80:D000</code></td><td>Reset (the vector at <code>$FFFC</code> points at a stub at <code>$FFE0</code> that jumps here)</td></tr>
<tr><td><code>$80:D1FE</code></td><td>Vblank (NMI) handler. Takes its short path when <code>$C1</code> is not zero, i.e. the main loop has not finished</td></tr>
<tr><td><code>$80:D19E</code></td><td>End of a pass: packs the sprite table's size bits (<code>$80:DCFC</code>), clears <code>$C1</code> and waits for the handler to set it. While it waits it stirs the random number generator (<code>$82:8000</code>)</td></tr>
<tr><td><code>$C0</code>, <code>$C1</code>, <code>$0162</code></td><td>Vblanks to wait per pass (1 in a match); vblanks since the pass ended; count of passes (16 bits)</td></tr>
<tr><td><code>$80:DDF7</code>, <code>$80:E128</code></td><td>The game runs as tasks, each with its own stack. This is the loop that resumes them, and the call a task makes to give way until the next frame</td></tr>
<tr><td><code>$C0:2D6D</code>&ndash;<code>$C0:3D6D</code></td><td>The match's main loop, one pass</td></tr>
<tr><td><code>$C1:0BF5</code></td><td>Builds the sprite table. <code>$C1:1830</code> loops over the figures; <code>$C1:18E7</code> draws one figure, <code>$C1:1CB8</code> two in a hold, <code>$C1:1A47</code> and <code>$C1:3794</code> the other kinds</td></tr>
<tr><td><code>$017E</code>&ndash;<code>$039D</code></td><td>The sprite table as sent to the console; <code>$DA</code> points at the next free entry. <code>$039E</code>&ndash;<code>$059D</code> holds the size bits, one byte per sprite, before packing</td></tr>
<tr><td><code>$C5:6A1D</code></td><td>Builds the shadows' window tables (in RAM at <code>$7E:3600</code>, 66 bytes per wrestler, from shapes at <code>$7E:2600</code>)</td></tr>
<tr><td><code>$15B2</code>, <code>$103B</code>, <code>$0FA1</code></td><td>Shadows setting (0 auto, 1 on, 2 off); shadows-off flag for the current match, set at <code>$C5:11DB</code>; number of wrestlers in the match</td></tr>
<tr><td><code>$0A79</code>, <code>$0B7D</code>, <code>$0C81</code>, <code>$0D85</code></td><td>The four wrestlers' records, <code>$104</code> bytes each</td></tr>
<tr><td><code>$0FA3</code>, <code>$0FA5</code></td><td>Camera position, subtracted from every sprite's position</td></tr>
</tbody></table></div>

<h3>Running the measurements again</h3>
<p>Everything is in <code>tools/</code>. Mesen 2 runs without a window, driven by a Lua script.</p>
<div class="scroll"><table><tbody>
<tr><td><code>tools/ips.py apply ROM sfpwxp-brian.ips build/sfpwxp-en.sfc</code></td><td>Makes the translated ROM</td></tr>
<tr><td><code>tools/scenario.py ROM br|tag|1v1 --shadows on|auto|off --ai N --ring N --frames 36000 --lua tools/load.lua --out DIR</code></td><td>Plays a match from the title screen and records every pass in <code>DIR/load.csv</code></td></tr>
<tr><td><code>tools/load.py DIR/load.csv --hist</code></td><td>Speed, load and a histogram for one run; <code>--whatif draw=0.5,shadow=0.5</code> for the estimate</td></tr>
<tr><td><code>tools/coretest.py ROM br --core bsnes|snes9x</code></td><td>The same match in another emulator, speed only</td></tr>
<tr><td><code>tools/run.py ROM --load STATE --frames 480 --lua tools/prof.lua</code>, <code>tools/prof.py report</code></td><td>Exact time profile (slow: about three seconds per frame)</td></tr>
<tr><td><code>tools/summarize.py</code>, <code>tools/report.py</code></td><td>Rebuild this page from the runs in <code>build/m_*</code></td></tr>
</tbody></table></div>

</main><div id="tip"></div><script>{JS}</script></body></html>
'''
    os.makedirs('docs', exist_ok=True)
    open('docs/slowdown-investigation.html', 'w').write(html)
    print('wrote docs/slowdown-investigation.html (%d KB)' % (len(html) // 1024))


if __name__ == '__main__':
    main()
