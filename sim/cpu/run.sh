#!/bin/bash
# Runs the reference CPU and the current CPU in lockstep on random opcodes and compares them in every clock cycle.
# usage: run.sh [resets per seed] [cycles per reset] [seeds...]     default: 12 700 1 2 3 4
set -e
RUNS=${1:-12}; LEN=${2:-700}; shift $(($# < 2 ? $# : 2)); [ $# -gt 0 ] || set -- 1 2 3 4
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
RTL=${RTL:-$ROOT/rtl}          # CPU under test
REF=${REF:-5725381}            # commit with the reference CPU
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build/${NAME:-run}"; rm -rf "$B"; mkdir -p "$B/ref" "$B/new"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
cp "$RTL"/*.vhd new/
# switch off the trace exports to files
sed -i 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' ref/cpu_*.vhd new/cpu_*.vhd
for l in old work mem; do vlib $l >/dev/null; vmap $l $l >/dev/null; done
comp() { local lib=$1 src=$2; shift 2; vcom -quiet -suppress 1236 -2008 -work $lib "${@/#/$src/}"; }
comp mem ref functions.vhd dpram.vhd RamMLAB.vhd SyncFifoFallThroughMLAB.vhd
F="functions.vhd export.vhd dpram.vhd divider.vhd cpu_FPU_sqrt.vhd cpu_FPU.vhd cpu_TLB_instr.vhd cpu_TLB_data.vhd cpu_instrcache.vhd cpu_datacache.vhd cpu_cop0.vhd cpu.vhd"
cp ref/RamMLAB.vhd . ; for l in old work; do vcom -quiet -2008 -work $l RamMLAB.vhd ../../cpu_mul_sim.vhd; done
( comp old ref $F ) & ( comp work new $F ) & wait
vcom -quiet -2008 ../../tb.vhd
for k in "$@"; do
  ( python ../../gen.py $k op$k.txt
    vsim -c -quiet -wlf w$k.wlf -gK=$k -gSEED=$k -gRUNS=$RUNS -gLEN=$LEN tb -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > s$k.log 2>&1 || true ) &
done; wait
python - "$@" <<'PY'
import re,sys
ok=True; T=[0]*3; C=[0]*17
for k in sys.argv[1:]:
    s=open(f's{k}.log').read(); m=re.search(r'RESULT seed \d+ cycles (\d+) instructions (\d+) mismatches (\d+) codes(.*)',s)
    if not m or 'Fatal' in s: ok=False; print(f'seed {k}: did not finish, see s{k}.log'); continue
    for i in range(3): T[i]+=int(m[i+1])
    for a in m[4].split(): i,n=map(int,a.split(':')); C[i]+=n
    for l in re.findall(r'MISMATCH item \d+',s)[:2]: print(f'seed {k}: {l}')
print('cycles %d  instructions %d  cycles with mismatches %d'%tuple(T)); print('exceptions by cause code:',{i:n for i,n in enumerate(C[:16]) if n},' misaligned jumps:',C[16])
ok=ok and T[2]==0; print('PASS' if ok else 'FAIL'); sys.exit(not ok)
PY
