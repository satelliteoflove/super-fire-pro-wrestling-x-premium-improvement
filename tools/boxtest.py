#!/usr/bin/env python3
"""Try the patch's box test (BoxCheck in src/speed.asm) against the original's per-sprite
arithmetic, away from the emulator: random poses, places, flips and ropes' numbers, many of
them chosen so the ropes' lines and the screen's edges run through the figure.  Whenever the
box test says yes, every sprite of the pose must be wholly on screen and get the figure's
own priority from the original's test.  Both sides are done in 16-bit arithmetic with the
carry as the 65816 has it.

  python3 tools/boxtest.py ROM [cases]
"""
import sys, random
sys.path.insert(0, __import__('os').path.dirname(__file__))
import boxes

M = 0xFFFF


def boxcheck(k, figx, figy, flip, xr, xl, yr, yl, n=1):
    """the assembly, line for line; k = the kind's four words.  Returns (plain, far)."""
    if not flip:
        x0 = (k[0] + figx) & M; x1 = (k[1] + figx) & M
    else:
        x0 = (figx - k[1] - 12) & M; x1 = (figx - k[0] - 12) & M
    if x1 >= 0x100:
        return False, (x1 < 0xFFF1 and x1 >= x0 and x0 >= 0x100 and n != 0)
    if x0 & 0x8000: return False, False
    y0 = (k[2] + figy) & M
    if y0 & 0x8000: return False, False
    if ((k[3] + figy) & M) >= 0xF0: return False, False
    t0 = (x0 + 0x10) >> 1; t1 = (x1 + 0x10) >> 1
    if t1 >= xr:
        if not ((t1 - y0 + yr + 1) & 0x8000): return False, False
        if (yr + 0x4000) & 0x8000: return False, False
    if t0 >= xl: return True, False
    return ((y0 + t0) & M) >= yl, False


def xdropped(sx, small, figx, flip):
    """the original drops a sprite for its x when that is $0100 to $FFF0"""
    k = 4 if small else 0
    x = ((figx - sx - 16 + k) if flip else (figx + sx + k)) & M
    return 0x100 <= x <= 0xFFF0


def sprite(sx, sy, small, figx, figy, flip, xr, xl, yr, yl):
    """the original ($C1:1943 on): None = not wholly on screen, else True = own priority"""
    k = 4 if small else 0
    x = ((figx - sx - 16 + k) if flip else (figx + sx + k)) & M
    y = (figy + sy + k) & M
    if x >= 0x100 or y >= 0xF0: return None
    t = (x + 0x10) >> 1
    if t >= xr:
        d = t - y; c = 1 if t >= y else 0
        return bool((d + yr + c) & 0x8000)
    if t >= xl: return True
    return ((t + y) & M) >= yl


def main():
    rom = open(sys.argv[1], 'rb').read(); cases = int(sys.argv[2]) if len(sys.argv) > 2 else 2000000
    index, kinds = boxes.table(rom, None)
    sb = lambda b: b - 256 if b >= 128 else b
    poses = []
    for p, ki in enumerate(index):
        off = boxes.POSES + 4 * p; ptr = int.from_bytes(rom[off:off + 3], 'little') & 0x3FFFFF; n = rom[off + 3]
        if not n: continue
        for v in (1, 2, 3):
            poses.append((ki, [(sb(rom[ptr + 2 * n * v + 2 * i]), sb(rom[ptr + 2 * n * v + 2 * i + 1]), (rom[ptr + 2 * i + 1] & 15) == 8) for i in range(n)]))
    rnd = random.Random(1); yes = bad = fars = 0
    for c in range(cases):
        ki, sp = rnd.choice(poses); k = kinds[ki]
        flip = rnd.random() < 0.5
        mode = rnd.random()
        if mode < 0.45:      # anywhere near the screen
            figx = rnd.randint(-80, 340); figy = rnd.randint(-40, 300)
        elif mode < 0.9:     # with the box right at an edge of the screen
            figx = rnd.choice([-k[0], 255 - k[1], k[1] + 12, 255 + k[0] + 12]) + rnd.randint(-2, 2)
            figy = rnd.choice([-k[2], 239 - k[3]]) + rnd.randint(-2, 2)
            if rnd.random() < 0.5: figx = rnd.randint(60, 200)
            elif rnd.random() < 0.5: figy = rnd.randint(60, 180)
        else:                # anything a 16-bit number can be
            figx = rnd.randint(-32768, 32767); figy = rnd.randint(-32768, 32767)
        if rnd.random() < 0.2:   # the box just off the left or right side, or near the ends of the numbers
            figx = rnd.choice([-16 - k[1], 256 - k[0], -16 + k[0] + 12, 256 + k[1] + 12, 0x8000, 0x7F80, 0xFF00]) + rnd.randint(-3, 3)
        figx &= M; figy &= M
        r = rnd.random()
        if r < 0.8:          # the ropes' lines somewhere through or near the figure
            fx = figx if figx < 0x8000 else figx - 65536; fy = figy if figy < 0x8000 else figy - 65536
            tm = (fx + 16) >> 1
            xr = (tm + rnd.randint(-70, 70)) & M; xl = (tm + rnd.randint(-70, 70)) & M
            yr = (fy - tm + rnd.randint(-90, 90)) & M; yl = (tm + fy + rnd.randint(-90, 90)) & M
        elif r < 0.9:
            xr = rnd.randint(0, 200); xl = rnd.randint(0, 200); yr = rnd.randint(-400, 400) & M; yl = rnd.randint(0, 500)
        else:
            xr, xl, yr, yl = (rnd.randint(0, M) for _ in range(4))
        if rnd.random() < 0.03: xr, xl = 0xFFFF, 0     # as the patch sets them for a figure outside the ring
        if rnd.random() < 0.05: yr = rnd.choice([0x7FFF - rnd.randint(0, 300), 0x8000 + rnd.randint(0, 300)]); xr = rnd.randint(0, 60)   # where the sum overflows
        plain, far = boxcheck(k, figx, figy, flip, xr, xl, yr, yl, len(sp))
        if far:
            fars += 1
            if not all(xdropped(sx, sm, figx, flip) for sx, sy, sm in sp):
                bad += 1
                if bad <= 5: print('WRONG (off to one side): box', k, 'fig', figx, figy, 'flip', flip)
        if not plain: continue
        yes += 1
        res = [sprite(sx, sy, sm, figx, figy, flip, xr, xl, yr, yl) for sx, sy, sm in sp]
        if not all(r is True for r in res):
            bad += 1
            if bad <= 5: print('WRONG: box', k, 'fig', figx, figy, 'flip', flip, 'ropes', xr, xl, yr, yl, res)
    print('%d cases, the box test said "plain" in %d and "off to one side" in %d, wrong in %d' % (cases, yes, fars, bad))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
