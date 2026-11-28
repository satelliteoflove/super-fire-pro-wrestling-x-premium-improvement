#!/bin/zsh
# Ten-minute CPU-only matches on a ROM, in parallel, recorded for the progress page.
#   tools/bench.sh BUILD ROM PREFIX [scenario ...]      e.g. tools/bench.sh v2-pair build/sfpwxp-fast-en.sfc f2 br_on tag_on
build=$1; rom=$2; pre=$3; shift 3
[ $# -eq 0 ] && set -- br_on tag_on br_auto tag_auto
for n in "$@"; do
  m=${n%_*}; sh=${n#*_}
  python3 tools/scenario.py $rom $m --shadows $sh --frames 36000 --lua tools/load.lua --out build/${pre}_$n > build/${pre}_$n.log 2>&1 &
done
wait
for n in "$@"; do python3 tools/progress.py run $build $n build/${pre}_$n/load.csv --note "${NOTE:-}"; done
