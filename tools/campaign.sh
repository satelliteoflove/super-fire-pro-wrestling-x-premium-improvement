#!/bin/sh
# Check the fast routines against the originals over a spread of matches, all at once.
#   tools/campaign.sh TAG [frames]
# Builds the checking ROM once (kept as build/sfpwxp-test-TAG.sfc; one already there under that
# name is used as it is, so the source can be worked on while this waits its turn), plays each
# match below on it with tools/equiv.lua comparing every call, and prints each run's totals.
cd "$(dirname "$0")/.." || exit 1
tag=$1; frames=${2:-30000}
if [ ! -f build/sfpwxp-test-$tag.sfc ]; then
  python3 tools/build.py --test >/dev/null || exit 1
  cp build/sfpwxp-test-en.sfc build/sfpwxp-test-$tag.sfc; cp build/sfpwxp-test-en.sym build/sfpwxp-test-$tag.sym
fi
i=0
for cfg in "br on 1 0" "br on 8 3" "br auto 4 5" "tag on 1 0" "tag on 8 7" "1v1 on 8 8" "br on 5 1" "tag auto 3 4"; do
  set -- $cfg
  i=$((i+1))
  python3 tools/equiv.py $1 --shadows $2 --ai $3 --ring $4 --frames $frames --rom build/sfpwxp-test-$tag.sfc --out build/camp_${tag}_$i > build/camp_${tag}_$i.log 2>&1 &
done
wait
i=0
for cfg in "br on 1 0" "br on 8 3" "br auto 4 5" "tag on 1 0" "tag on 8 7" "1v1 on 8 8" "br on 5 1" "tag auto 3 4"; do
  i=$((i+1)); echo "== $cfg (match, shadows, AI level, ring)"; grep "compared" build/camp_${tag}_$i/equiv.txt | sort -u
done
