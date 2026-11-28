#!/bin/sh
# Put the release together in build/release/: the BPS patch against the Japanese ROM, the readme, and a zip of the two.
#   tools/release.sh [VERSION]        (default 0.9, the test release)
# Builds from the source as it is, checks the patch applies back to the same ROM, and checks the CRC32s the readme gives.
set -e
cd "$(dirname "$0")/.."
V=${1:-0.9}
JP="Super Fire Pro Wrestling X Premium (Japan).sfc"
NAME=Super-Fire-Pro-Wrestling-X-Premium-Speed-Improvement-v$V
OUT=build/release
mkdir -p $OUT
python3 tools/build.py --rom "$JP" --out build/sfpwxp-rel-jp.sfc
python3 tools/bps.py create "$JP" build/sfpwxp-rel-jp.sfc $OUT/$NAME.bps
python3 tools/bps.py apply "$JP" $OUT/$NAME.bps build/rel-check.sfc
cmp build/rel-check.sfc build/sfpwxp-rel-jp.sfc
IPS=build/translation/sfpwxp-brian.ips      # the translation, from RHDN; without it the combined ROM isn't checked
if [ -f $IPS ]; then python3 tools/ips.py apply build/rel-check.sfc $IPS build/rel-check-en.sfc; else echo "no $IPS: skipping the check of the patched, then translated ROM"; fi
python3 - "$JP" docs/release/readme.txt <<'PY'
import sys, zlib, hashlib, os
readme = open(sys.argv[2]).read()
for what, f in (('original', sys.argv[1]), ('patched', 'build/rel-check.sfc'), ('patched, then translated', 'build/rel-check-en.sfc')):
    if not os.path.exists(f): continue
    d = open(f, 'rb').read(); crc = '%08X' % zlib.crc32(d); sha = hashlib.sha1(d).hexdigest().upper()
    print('%-25s CRC32 %s  SHA-1 %s' % (what, crc, sha))
    if crc not in readme or sha not in readme: sys.exit('the readme does not give these for the %s ROM' % what)
PY
grep -q "$NAME.bps" docs/release/readme.txt || { echo "the readme names a different patch file"; exit 1; }
cp docs/release/readme.txt $OUT/readme.txt
rm -f $OUT/$NAME.zip build/rel-check.sfc build/rel-check-en.sfc
(cd $OUT && zip -q -X $NAME.zip $NAME.bps readme.txt)
ls -l $OUT
