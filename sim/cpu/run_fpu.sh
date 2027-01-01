#!/bin/bash
# Runs the reference FPU and the current FPU in lockstep. usage: run_fpu.sh [operations] [seeds...]     default: 20000 1 2 3 4
set -e
OPS=${1:-20000}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd); RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build/${NAME:-fpu}"; rm -rf "$B"; mkdir -p "$B/ref"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
for l in old work; do vlib $l >/dev/null; vmap $l $l >/dev/null; done
for f in cpu_FPU_sqrt cpu_FPU; do sed 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' ref/$f.vhd > o_$f.vhd; sed 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' "$RTL"/$f.vhd > n_$f.vhd; done
( vcom -quiet -2008 -work old ref/functions.vhd o_cpu_FPU_sqrt.vhd o_cpu_FPU.vhd ) & ( vcom -quiet -2008 "$RTL"/functions.vhd n_cpu_FPU_sqrt.vhd n_cpu_FPU.vhd ) & wait
vcom -quiet -2008 ../../tb_fpu.vhd
for k in "$@"; do ( vsim -c -quiet -wlf w$k.wlf -gSEED=$k -gOPS=$OPS tb_fpu -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > s$k.log 2>&1 || true ) & done; wait
grep -h "RESULT\|MISMATCH\|NOT DONE" s*.log | head -20
if [ $(grep -h "RESULT.* mismatches 0 " s*.log | wc -l) = $# ] && ! grep -q "NOT DONE" s*.log; then echo PASS; else echo FAIL; exit 1; fi
