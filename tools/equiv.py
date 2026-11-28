#!/usr/bin/env python3
"""Build the checking ROM and play a CPU-only match on it, comparing every call of each fast
routine with the original (tools/equiv.lua).

  tools/equiv.py br --shadows on --frames 6000 [--ai 8] [--ring 3] [--out build/eq_br]
  tools/equiv.py --load build/s_x.mss --frames 600      # from a savestate of the checking ROM
"""
import argparse, os, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('name', nargs='?', default='br'); ap.add_argument('--frames', type=int, default=6000)
    ap.add_argument('--shadows', default='on'); ap.add_argument('--ai', default='1'); ap.add_argument('--ring', default='0')
    ap.add_argument('--out'); ap.add_argument('--load'); ap.add_argument('--save'); ap.add_argument('--every', default='0')
    ap.add_argument('--rom', help='a checking ROM built earlier (with its .sym beside it), instead of building one: for several runs at once')
    a = ap.parse_args()
    rom = os.path.abspath(a.rom) if a.rom else os.path.join(ROOT, 'build', 'sfpwxp-test-en.sfc')
    if not a.rom and subprocess.call([sys.executable, os.path.join(ROOT, 'tools', 'build.py'), '--test']): sys.exit(1)
    out = os.path.abspath(a.out) if a.out else os.path.join(ROOT, 'build', 'eq_%s_%s' % (a.name, a.shadows))
    os.makedirs(out, exist_ok=True)
    pre = os.path.join(out, 'equiv_pre.lua')
    open(pre, 'w').write('EQUIV_SYM = "%s"\n' % (os.path.splitext(rom)[0] + '.sym'))
    lua = ['--lua', pre, '--lua', os.path.join(ROOT, 'tools', 'equiv.lua')]
    if a.load:
        cmd = [sys.executable, os.path.join(ROOT, 'tools', 'run.py'), rom, '--load', a.load, '--frames', str(a.frames), '--out', out, '--timeout', '7200'] + lua
    else:
        cmd = [sys.executable, os.path.join(ROOT, 'tools', 'scenario.py'), rom, a.name, '--shadows', a.shadows, '--ai', a.ai, '--ring', a.ring,
               '--frames', str(a.frames), '--out', out, '--timeout', '7200', '--every', a.every] + lua
        if a.save: cmd += ['--save', a.save]
    rc = subprocess.call(cmd)
    print(open(os.path.join(out, 'equiv.txt')).read()[-3000:])
    sys.exit(rc)


if __name__ == '__main__':
    main()
