#!/usr/bin/env python3
"""Run a named match from power-on, on any ROM, with nobody at the pad once it starts.

  tools/scenario.py ROM NAME --frames N [--lua file.lua ...] [--every K] [--out dir] [--save path]

--frames counts vblanks from the moment the versus screen is left (the match's intro
begins about 300 later).  Lua files see MATCH0, the run's frame number at that moment.
Everything is typed in from the title screen, so the same scenario runs on the Japanese
ROM, the translation and any build of the patch, as long as its menus take the same time.

--ai 1..8 sets the AI level and --ring 0..8 the ring (HWA, HWF, Random, New Japan, All Japan,
FMW+IWA, W.A.R., Michinoku, Heisei).

Scenarios (all four corners played by the computer):
  br     Hyper Battle Royal: four wrestlers, every man for himself
  tag    One Night Dream Match, tag: two in the ring, two on the apron
  1v1    One Night Dream Match, singles
"""
import argparse, os, subprocess, sys

HOLD = 4
PICK4 = 'b b w90 right b b w90 right right b b w90 right right right b b w90 w90 w90'
SCEN = {
    # name: (main menu, versus mode on the set-up screen, wrestler select)
    'br':  ('down*5 start w140', 'left', PICK4),
    'tag': ('down start w140', 'right*6', PICK4 + ' w90'),
    '1v1': ('down start w140', 'right*2', 'b b w90 right b b w90 w90 w90 w90'),
}
RINGS = 'HWA HWF Random NewJapan AllJapan FMW+IWA WAR Michinoku Heisei'.split()
TITLE = 1300      # Start is pressed here
MENU = 1560       # the main menu is up


def schedule(name, ai=1, ring=0):
    """-> (input string for tools/run.py, vblank at which the match is started)"""
    inp = ['%d-%d:start' % (TITLE, TITLE + HOLD)]; f = MENU
    menu, mode, pick = SCEN[name]
    setup = mode                       # set-up rows: Vs Mode, Rules, Time, Matches, Ring, AI Level, Skip
    if ring or ai > 1:
        setup += ' down*4' + (' right*%d' % ring if ring else '') + ' down' + (' right*%d' % (ai - 1) if ai > 1 else '')
    for steps, gap in ((menu, 24), (setup + ' start w150', 24), (pick, 30)):
        f += 10
        for s in steps.split():
            n = 1
            if '*' in s: s, n = s.split('*'); n = int(n)
            for _ in range(n):
                if s[0] == 'w' and s[1:].isdigit(): f += int(s[1:])
                else: inp.append('%d-%d:%s' % (f, f + HOLD - 1, s)); f += HOLD + gap
    f += 20; inp.append('%d-%d:b' % (f, f + HOLD))      # "press any button" on the versus screen
    return ';'.join(inp), f


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('rom'); ap.add_argument('name', choices=sorted(SCEN)); ap.add_argument('--frames', type=int, default=3600)
    ap.add_argument('--lua', action='append', default=[]); ap.add_argument('--every', type=int, default=0)
    ap.add_argument('--out', default=None)
    ap.add_argument('--ai', type=int, default=1, help='AI level, 1 to 8')
    ap.add_argument('--ring', type=int, default=0, help='ring, 0 to 8: ' + ' '.join(RINGS)); ap.add_argument('--save'); ap.add_argument('--timeout', type=int, default=3600)
    a = ap.parse_args()
    inp, f0 = schedule(a.name, a.ai, a.ring)
    out = a.out or 'build/run_' + a.name
    os.makedirs(out, exist_ok=True)
    pre = os.path.join(out, 'match0.lua')
    open(pre, 'w').write('MATCH0 = %d\n' % f0)
    cmd = [sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'run.py'), a.rom,
           '--frames', str(f0 + a.frames), '--input', inp, '--out', out, '--timeout', str(a.timeout), '--lua', pre]
    if a.every: cmd += ['--shot', ','.join(str(f0 + k) for k in range(a.every, a.frames + 1, a.every))]
    if a.save: cmd += ['--save', '%d:%s' % (f0 + a.frames, a.save)]
    for l in a.lua: cmd += ['--lua', l]
    sys.exit(subprocess.call(cmd))


if __name__ == '__main__':
    main()
