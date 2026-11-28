#!/usr/bin/env python3
"""Apply an IPS patch, or list what it changes.

  tools/ips.py apply ROM PATCH.ips OUT
  tools/ips.py list PATCH.ips            # offset, length of every record
"""
import sys


def records(p):
    d = open(p, 'rb').read()
    assert d[:5] == b'PATCH', 'not an IPS file'
    i = 5
    while d[i:i + 3] != b'EOF' or i + 3 < len(d) - 3:
        off = int.from_bytes(d[i:i + 3], 'big'); n = int.from_bytes(d[i + 3:i + 5], 'big'); i += 5
        if n == 0:
            n = int.from_bytes(d[i:i + 2], 'big'); yield off, bytes([d[i + 2]]) * n; i += 3
        else:
            yield off, d[i:i + n]; i += n
        if d[i:i + 3] == b'EOF' and i + 3 >= len(d) - 3: break


def main():
    if sys.argv[1] == 'list':
        for off, data in records(sys.argv[2]): print('%06X %5d' % (off, len(data)))
    else:
        rom = bytearray(open(sys.argv[2], 'rb').read())
        for off, data in records(sys.argv[3]):
            if off + len(data) > len(rom): rom.extend(b'\0' * (off + len(data) - len(rom)))
            rom[off:off + len(data)] = data
        open(sys.argv[4], 'wb').write(rom)


if __name__ == '__main__':
    main()
