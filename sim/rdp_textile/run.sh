#!/bin/bash
# Compares RDP_TexTile with the version from git commit REF on random inputs.
# usage: run.sh [steps per seed] [seeds...]     default: 300000 1 2 3 4
set -e
N=${1:-300000}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build"; rm -rf "$B"; mkdir -p "$B/ref" "$B/new"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
cp "$RTL"/{functions,RDP_package,RDP_TexTile}.vhd new/
vlib old >/dev/null; vlib work >/dev/null
vcom -quiet -2008 -work old ref/functions.vhd ref/RDP_package.vhd ref/RDP_TexTile.vhd
vcom -quiet -2008 new/functions.vhd new/RDP_package.vhd new/RDP_TexTile.vhd ../tb.vhd
for k in "$@"; do vsim -c -quiet -wlf w$k.wlf -gSEED=$k -gN=$N tb -do "run -all; quit -f" > s$k.log 2>&1 & done; wait
grep -h "TB done" s*.log
[ "$(grep -hE 'TB done.* mismatches 0$' s*.log | wc -l)" = $# ] && echo PASS || { echo FAIL; exit 1; }
