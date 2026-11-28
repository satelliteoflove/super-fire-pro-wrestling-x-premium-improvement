#!/usr/bin/env python3
"""Make or apply a BPS patch.

  tools/bps.py create ORIGINAL MODIFIED OUT.bps
  tools/bps.py apply ORIGINAL PATCH.bps OUT        # refuses a ROM whose CRC32 isn't the one the patch was made from
  tools/bps.py info PATCH.bps

A patch made here holds only the bytes that differ (as "read from the patch" runs) and "same as the
original" runs for everything else, so nothing of the original ROM is in it.
"""
import sys, zlib


def varint(n):
    out = bytearray()
    while True:
        x = n & 0x7F; n >>= 7
        if n == 0: out.append(0x80 | x); return bytes(out)
        out.append(x); n -= 1


def create(src, dst):
    assert len(src) == len(dst), 'this tool only handles ROMs of the same size'
    out = bytearray(b'BPS1') + varint(len(src)) + varint(len(dst)) + varint(0)
    i, n = 0, len(dst)
    while i < n:
        j = i
        if src[i] == dst[i]:
            while j < n and src[j] == dst[j]: j += 1
            out += varint((j - i - 1) << 2 | 0)                    # same as the original
        else:
            while j < n and src[j] != dst[j]: j += 1
            out += varint((j - i - 1) << 2 | 1) + dst[i:j]         # read from the patch
        i = j
    out += zlib.crc32(src).to_bytes(4, 'little') + zlib.crc32(dst).to_bytes(4, 'little')
    return bytes(out + zlib.crc32(out).to_bytes(4, 'little'))


class Reader:
    def __init__(self, d): self.d, self.i = d, 4

    def num(self):
        data, shift = 0, 1
        while True:
            x = self.d[self.i]; self.i += 1
            data += (x & 0x7F) * shift
            if x & 0x80: return data
            shift <<= 7; data += shift


def header(p):
    assert p[:4] == b'BPS1', 'not a BPS file'
    assert zlib.crc32(p[:-4]) == int.from_bytes(p[-4:], 'little'), 'the patch file is damaged'
    r = Reader(p); ssize, tsize, msize = r.num(), r.num(), r.num(); r.i += msize
    return r, ssize, tsize, int.from_bytes(p[-12:-8], 'little'), int.from_bytes(p[-8:-4], 'little')


def apply(src, p):
    r, ssize, tsize, scrc, tcrc = header(p)
    assert len(src) == ssize and zlib.crc32(src) == scrc, 'this is not the ROM the patch was made from (wants CRC32 %08X, got %08X)' % (scrc, zlib.crc32(src))
    out = bytearray(); srel = trel = 0
    while r.i < len(p) - 12:
        v = r.num(); act, n = v & 3, (v >> 2) + 1
        if act == 0: out += src[len(out):len(out) + n]
        elif act == 1: out += p[r.i:r.i + n]; r.i += n
        else:
            v = r.num(); off = (-1 if v & 1 else 1) * (v >> 1)
            if act == 2: srel += off; out += src[srel:srel + n]; srel += n
            else:
                trel += off
                for _ in range(n): out.append(out[trel]); trel += 1
    assert len(out) == tsize and zlib.crc32(out) == tcrc, 'the result is not what the patch says it should be'
    return bytes(out)


def main():
    cmd = sys.argv[1]
    if cmd == 'create':
        p = create(open(sys.argv[2], 'rb').read(), open(sys.argv[3], 'rb').read()); open(sys.argv[4], 'wb').write(p)
        print('%s: %d bytes' % (sys.argv[4], len(p)))
    elif cmd == 'apply':
        open(sys.argv[4], 'wb').write(apply(open(sys.argv[2], 'rb').read(), open(sys.argv[3], 'rb').read()))
    else:
        p = open(sys.argv[2], 'rb').read(); _, ssize, tsize, scrc, tcrc = header(p)
        print('for a ROM of %d bytes with CRC32 %08X; gives %d bytes with CRC32 %08X' % (ssize, scrc, tsize, tcrc))


if __name__ == '__main__':
    main()
