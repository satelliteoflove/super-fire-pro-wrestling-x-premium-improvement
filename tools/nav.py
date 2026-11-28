#!/usr/bin/env python3
"""Step through menus: a list of button presses, a screenshot after each.

  tools/nav.py ROM [--load state.mss] [--save out.mss] [--gap 24] [--hold 4] [--out dir] STEP...

A STEP is a button name (or several joined by '+'), 'wN' to wait N frames, or
'btn*K' to press K times.  After every step a screenshot is taken; the sheet shows them
in order.  With --save the state after the last step is written.  --print shows the
equivalent --input string for tools/run.py (frames counted from the start of the run).
"""
import argparse, os, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument('rom'); ap.add_argument('steps', nargs='*')
ap.add_argument('--load'); ap.add_argument('--save'); ap.add_argument('--gap', type=int, default=24)
ap.add_argument('--hold', type=int, default=4); ap.add_argument('--out', default='build/shots_nav')
ap.add_argument('--start', type=int, default=10); ap.add_argument('--print', action='store_true')
ap.add_argument('--lua', action='append', default=[])
ap.add_argument('--quiet-shots', action='store_true', help='screenshot only after the last step')
a = ap.parse_args()
f = a.start; inp = []; shots = []
for s in a.steps:
    n = 1
    if '*' in s: s, n = s.split('*'); n = int(n)
    for _ in range(n):
        if s[0] == 'w' and s[1:].isdigit(): f += int(s[1:])
        elif s[0] == 'h' and ':' in s:           # hN:btn  hold btn for N frames
            k, b = s[1:].split(':'); inp.append('%d-%d:%s' % (f, f + int(k) - 1, b)); f += int(k)
        else:
            inp.append('%d-%d:%s' % (f, f + a.hold - 1, s)); f += a.hold + a.gap
        shots.append(f)
if a.quiet_shots: shots = shots[-1:]
spec = ';'.join(inp)
if a.print: print(spec, file=sys.stderr)
cmd = [sys.executable, os.path.join(os.path.dirname(__file__), 'run.py'), a.rom, '--frames', str(f + 1),
       '--input', spec, '--shot', ','.join(map(str, shots)), '--out', a.out]
if a.load: cmd += ['--load', a.load]
if a.save: cmd += ['--save', '%d:%s' % (f, a.save)]
for l in a.lua: cmd += ['--lua', l]
sys.exit(subprocess.call(cmd))
