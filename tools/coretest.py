#!/usr/bin/env python3
"""Run a scenario in other emulators (libretro cores) and report the game's speed there.

  tools/coretest.py ROM NAME --shadows on [--frames 36000] [--ai N] [--ring N] [--core bsnes|snes9x|PATH] [--out dir]

--shadows has to be given (on, auto or off) and is printed with the result: it used to default to
auto, and a run meant to be "Shadows on" was once made on Auto without anyone noticing.

The game counts its own passes of the main loop at $7E:0162 (16 bits); speed is that count's
advance over the vblanks run, from 300 vblanks after the versus screen is left.  Matches do
not play out alike in different emulators (the game stirs its random numbers while it waits
for vblank), so compare speeds over long runs, not frame by frame.
"""
import argparse, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import scenario

CORES = {'bsnes': '~/.config/retroarch/cores/bsnes_mercury_accuracy_libretro.so',
         'snes9x': '~/.config/retroarch/cores/snes9x_libretro.so'}


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('rom'); ap.add_argument('name'); ap.add_argument('--frames', type=int, default=36000)
    ap.add_argument('--ai', type=int, default=1); ap.add_argument('--ring', type=int, default=0)
    ap.add_argument('--shadows', required=True, choices=['on', 'auto', 'off']); ap.add_argument('--core', default='bsnes'); ap.add_argument('--out'); ap.add_argument('--every', type=int, default=3600)
    a = ap.parse_args()
    os.environ['SNES_CORE'] = os.path.expanduser(CORES.get(a.core, a.core))
    import emu
    spec, f0 = scenario.schedule(a.name, a.ai, a.ring, a.shadows)
    sched = emu.parse_input(spec)
    out = a.out or 'build/core_%s_%s' % (a.core, a.name); os.makedirs(out, exist_ok=True)
    e = emu.Emu(a.rom, core=os.environ['SNES_CORE'])
    total = f0 + a.frames; start = f0 + 300
    last = None; passes = 0; win = []; wp = 0; secs = []; sp = 0
    for f in range(1, total + 1):
        b = 0
        for lo, hi, mask in sched:
            if lo <= f <= hi: b |= mask
        e.run(1, b)
        c = e.peek16(0x7E0162)
        if f >= start:
            if last is not None: d = (c - last) & 0xFFFF; passes += d; wp += d; sp += d
            if (f - start) % 60 == 0 and f > start: secs.append(sp); sp = 0
            if (f - start) % a.every == 0 and f > start: win.append(wp); wp = 0
        last = c
        if f > f0 and (f - f0) % a.every == 0: e.screenshot(os.path.join(out, 'f%06d.png' % f))
    n = total - start
    print('%s %s, Shadows %s: %d passes in %d vblanks: speed %.3f; per %d vblanks: %s; slowest second %.2f' % (
        a.core, a.name, a.shadows, passes, n, passes / n, a.every, ' '.join('%.2f' % (w / a.every) for w in win), min(secs) / 60))


if __name__ == '__main__':
    main()
