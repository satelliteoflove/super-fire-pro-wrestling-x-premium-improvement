#!/usr/bin/env python3
"""Build the speed patch (src/speed.asm, asar) over a ROM.

  tools/build.py                    # build/sfpwxp-fast-en.sfc from the translated ROM
  tools/build.py --test             # build/sfpwxp-test-en.sfc, the checking ROM (see tools/equiv.lua)
  tools/build.py --rom "Super Fire Pro Wrestling X Premium (Japan).sfc" --out build/sfpwxp-fast-jp.sfc

Writes the labels beside the ROM as .sym (name address).  Before assembling it checks that
the ROM still holds the tables and code the patch was written against.
"""
import argparse, os, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import boxes
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# (address, bytes as hex): things the fast routines hard-code or jump into
EXPECT = [
    (0xC1A95E, '000000000000000000000002000200000000'),      # attribute bits by sprite kind: only kinds 5 and 6 have one ($0200)
    (0xC1A970, '020002000200020002000200020002000000'),      # size by kind: 16x16 except kind 8
    (0xC1A982, '000000000000000000000000000000000400'),      # position adjustment by kind: 4 for kind 8
    (0xC11894, '20e718'),                                    # JSR $18E7 in the object loop
    (0xC118E7, '64813b852c8a1869c600'),                      # start of the single-figure routine
    (0xC11943, 'b79d1bb79a85b6'),                            # its sprite loop
    (0xC56AC5, 'b5b48590b4b0b781'),                          # shadows: start of the loop over a wrestler's lines
    (0xC56B2A, 'a688a90400'),                                # ... and what follows it
    (0xC11881, '209437'),                                    # JSR $3794 (the referee) in the object loop
    (0xC13794, '8bf4007eababb5a6858e'),                      # start of the referee's routine
    (0xC137D0, 'a6bab902002900c01f79a881'),                  # its sprite loop
    (0xC1A879, '002e022e042e062e082e0a2e0c2e0e2e'),          # tile numbers for the referee's first eight sprites
    (0xC1A899, '202e222e242e262e'),                          # ... and the other four
    (0xC0DD15, 'a29e05a02000c2218ae90f00aae220b50c0a0a15080a0a15040a0a150088997e03d0e360'),   # size bit packing loop
    (0xC13914, '8d1621a9c9101be2207a8402'),                  # vblank: first tile upload list
    (0xC13ABD, 'c220ad2a11'),                                # ... what follows it
    (0xC13AC7, '8d1621a92b111be2207a8402'),                  # second list
    (0xC13C75, 'c220ad8c11'),
    (0xC1A93E, '0000030006000900 0c000f0012001500 3000330036003900 3c003f0042004500'.replace(' ', '')),   # upload list offset by sprite slot
    (0xC10B1E, '9c4c10a6beb5100a0a1502'),                    # start of the routine that works out a wrestler's graphics addresses
    (0xC10BB7, '8d4c10b91aac95d2'),                          # ... it notes a change in $104C
    (0xC10BEF, 'a988ee95d660'),                              # ... and its end
    (0xC10C01, '20e117203018'),                              # JSR $17E1 (the object list), JSR $1830 (the object loop)
    (0xC117E1, 'a00000a2feffb9f50f1869120085b8b2b8f008'),    # the object list routine
    (0xC11803, '9ba9ffff99be1084b8a00000bebc10b5aebebe10d5aeb00a'),   # ... its sort
    (0xC118AE, '20471a'),                                    # JSR $1A47 (a figure outside the ring)
    (0xC11A47, '64813b852c8a1869c600858cb5a6858eb5aa8590b5b48594'),   # ... its start (no priority word loaded)
    (0xC11A9F, 'b79d1bb79a85b6eb4a4a4a290600aabd94a98592'),  # ... its loop: priority by layer
    (0xC1A994, '003000200010'),                              # ... from this table
    (0xC118BE, '20c323'),                                    # JSR $23C3 (a hold outside the ring)
    (0xC123C3, '64813b852cb55b85b88a1869c600858cb5a6858eb5aa8590b5b48594'),   # ... its start
    (0xC1253B, 'a58a0900309502'),                            # ... layer 0's priority
    (0xC118A0, '20b81c'),                                    # JSR $1CB8 in the object loop
    (0xC11CB8, '64813b852cb55b85b8'),                        # start of the routine for a pair
] + [(a, bytes([0xB7, p, 0x1B, 0xB7, p - 3, 0x85, 0xB6, 0x29, 0x00, 0x30, 0xC9, 0x00, l]).hex())       # its six loops
     for a, p, l in ((0xC11D6E, 0x9D, 0x00), (0xC11E7C, 0xB1, 0x00), (0xC11F8A, 0x9D, 0x10), (0xC12098, 0xB1, 0x10), (0xC121A6, 0x9D, 0x20), (0xC122B4, 0xB1, 0x20),
                     (0xC12471, 0x9D, 0x00), (0xC12554, 0xB1, 0x00), (0xC12637, 0x9D, 0x10), (0xC12748, 0xB1, 0x10), (0xC12859, 0x9D, 0x20), (0xC1296A, 0xB1, 0x20))] + [
]

# where the patch's code goes: unused space in the original (all $FF or all $00)
FREE = [(0xC16F03, 0x8000 - 0x6F03), (0xC1E4D6, 0x10000 - 0xE4D6), (0xC544F4, 5207), (0xC533DB, 3745), (0xD5C220, 15840)]


def layer_order(rom):
    """A bit per pose (table at $DB:8002: list pointer and sprite count): set when the pose's
    sprite list is already in layer order (layers 0-2, never going down), so the routine for a
    hold can go through it once.  Bit n of byte p is pose 8p + n."""
    base = 0x1B8002; lo = 1 << 30; bits = []
    while True:
        off = base + 4 * len(bits)
        ptr = int.from_bytes(rom[off:off + 3], 'little'); cnt = rom[off + 3]
        if (ptr >> 16) < 0xC0 or off >= lo: break
        fo = ptr & 0x3FFFFF; lo = min(lo, fo)
        ls = [(rom[fo + 2 * k + 1] >> 4) & 3 for k in range(cnt)]
        bits.append(1 if cnt and max(ls) < 3 and all(x <= y for x, y in zip(ls, ls[1:])) else 0)
    while len(bits) % 8: bits.append(0)
    by = [sum(bits[i + n] << n for n in range(8)) for i in range(0, len(bits), 8)]
    return '; made by tools/build.py from the ROM: %d poses\n' % len(bits) + ''.join(
        'db ' + ','.join('$%02X' % b for b in by[i:i + 32]) + '\n' for i in range(0, len(by), 32))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--rom', default=os.path.join(ROOT, 'build', 'sfpwxp-en.sfc')); ap.add_argument('--out')
    ap.add_argument('--test', action='store_true')
    a = ap.parse_args()
    out = a.out or os.path.join(ROOT, 'build', 'sfpwxp-%s-en.sfc' % ('test' if a.test else 'fast'))
    rom = open(a.rom, 'rb').read()
    for ad, hx in EXPECT:
        b = bytes.fromhex(hx)
        if rom[ad & 0x3FFFFF:(ad & 0x3FFFFF) + len(b)] != b: sys.exit('ROM differs from what the patch expects at $%06X' % ad)
    for ad, n in FREE:
        if set(rom[ad & 0x3FFFFF:(ad & 0x3FFFFF) + n]) - {0x00, 0xFF}: sys.exit('ROM has something at $%06X where the patch puts its code' % ad)
    open(os.path.join(ROOT, 'build', 'layerorder.asm'), 'w').write(layer_order(rom))
    open(os.path.join(ROOT, 'build', 'boxes.asm'), 'w').write(boxes.asm(rom, os.path.join(ROOT, 'build', 'boxes.json')))
    if max(rom[boxes.POSES + 4 * p + 3] for p in range(len(boxes.exact(rom)))) > 16: sys.exit('a pose has more than 16 sprites: the upload list code is written for 16')
    shutil.copyfile(a.rom, out)
    sym = os.path.splitext(out)[0] + '.sym'
    r = subprocess.run(['asar', '-DTEST=%d' % (1 if a.test else 0), '--symbols=wla', '--symbols-path=' + sym + '.wla',
                        os.path.join(ROOT, 'src', 'speed.asm'), out], capture_output=True, text=True)
    sys.stdout.write(r.stdout); sys.stderr.write(r.stderr)
    if r.returncode: os.remove(out); sys.exit(r.returncode)
    # wla symbols -> "name address"
    labels = {}; sect = None
    for line in open(sym + '.wla'):
        line = line.strip()
        if line.startswith('['): sect = line; continue
        if sect == '[labels]' and line and not line.startswith(';'):
            ad, name = line.split(None, 1); bank, off = ad.split(':'); labels[name] = (int(bank, 16) << 16) | int(off, 16)
    with open(sym, 'w') as f:
        for n, ad in sorted(labels.items(), key=lambda kv: kv[1]): f.write('%s %06X\n' % (n, ad))
    os.remove(sym + '.wla')
    new = open(out, 'rb').read()
    changed = sum(1 for x, y in zip(rom, new) if x != y)
    print('%s: %d bytes changed, code ends at $%06X' % (os.path.relpath(out, ROOT), changed, labels.get('SpeedEnd', 0)))


if __name__ == '__main__':
    main()
