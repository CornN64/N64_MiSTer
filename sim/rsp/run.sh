#!/bin/bash
# Runs random programs on the RSP from before dual issue and on the current RSP, and compares them.
# usage: run.sh [fast|real|x] [seed] [programs per shard] [shards]     see README.md
set -e
MODE=${1:-fast}; SEED=${2:-1}; N=${3:-15}; NS=${4:-4}
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=${ROOT:-$(cd "$HERE/../.." && pwd)}
RTL=${RTL:-$ROOT/rtl}          # RSP under test
REF=${REF:-5725381}            # commit with the single issue reference RSP
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
case $MODE in
  real) ;;
  fast) MLAB=RamMLAB;;
  x)    MLAB=RamMLABx;;
  *) echo "unknown mode $MODE"; exit 2;;
esac

B="$HERE/build/${NAME:-$MODE}"; rm -rf "$B"; mkdir -p "$B/old" "$B/src_old" "$B/src_new" "$B/rtl"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C old
cp "$RTL"/*.vhd rtl/
# switch off the trace export of the RSP, it is not used here
for f in RSP RSP_core; do
  sed 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' old/rtl/$f.vhd > src_old/$f.vhd
  sed 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' rtl/$f.vhd > src_new/$f.vhd
done

F="../../fast"; V="vcom -quiet -2008"; O=old/rtl
vlib mem >/dev/null; vlib old_lib >/dev/null; vlib work >/dev/null; vmap old old_lib >/dev/null
if [ $MODE = real ]; then
  $V rtl/functions.vhd rtl/dpram.vhd
  $V -work mem rtl/functions.vhd rtl/RamMLAB.vhd rtl/RamMLAB_be.vhd rtl/SyncFifoFallThrough.vhd
  $V -work old $O/functions.vhd $O/dpram.vhd
else
  $V rtl/functions.vhd $F/ram.vhd
  $V -work mem rtl/functions.vhd $F/$MLAB.vhd $F/RamMLAB_be.vhd rtl/SyncFifoFallThrough.vhd
  $V -work old $O/functions.vhd $F/ram.vhd $F/dif.vhd
fi
$V -work old $O/RSP_package.vhd $O/RSP_divtable.vhd $O/RSP_divsqrt.vhd $O/RSP_vector.vhd src_old/RSP_core.vhd src_old/RSP.vhd
$V rtl/RSP_package.vhd rtl/RSP_divtable.vhd rtl/RSP_divsqrt.vhd rtl/RSP_vector.vhd src_new/RSP_core.vhd src_new/RSP.vhd ../../tb.vhd

python ../../gen.py $SEED $N $NS
for ((k=0; k<NS; k++)); do
  ( vsim -c -quiet -wlf w$k.wlf -gK=$k ${DBG:+-gDBG=true} tb -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > sim$k.log 2>&1 || true
    python ../../check.py $k > res$k.txt 2>&1 || true ) &
done; wait

python - $N $NS <<'PY'
import re,sys
N,NS=map(int,sys.argv[1:]); t=[0]*8; ok=True
for k in range(NS):
    log=open(f'sim{k}.log').read(); res=open(f'res{k}.txt').read()
    if 'TB done' not in log or re.search(r'\*\* (Error|Fatal|Failure)',log):
        ok=False; print(f'shard {k}: simulation did not finish cleanly, see sim{k}.log')
    for l in res.splitlines():
        if l.startswith(f'shard {k}:'): t=[a+int(b) for a,b in zip(t,re.findall(r'\d+',l)[1:])]
        else: print(l)
print('programs %d (self halted %d)  state mismatches %d  cycle mismatches %d  cycles %d -> %d  pairs %d  stored bytes %d'%tuple(t))
ok=ok and t[0]==N*NS and t[2]==0 and t[3]==0
print('PASS' if ok else 'FAIL'); sys.exit(not ok)
PY
