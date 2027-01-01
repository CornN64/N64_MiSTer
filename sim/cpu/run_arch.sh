#!/bin/bash
# Runs two CPUs on the same random programs and compares all finished instructions, registers, COP0 and memory writes, but not the clock cycles.
# For changes that need a different number of cycles. No interrupts, COUNT and RANDOM, because these depend on time.
# usage: run_arch.sh [clk1x cycles] [seeds...]     default: 6000 1 2 3 4 5 6
set -e
LEN=${1:-6000}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4 5 6
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}     # CPU under test, commit with the reference CPU
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build/${NAME:-arch}"; rm -rf "$B"; mkdir -p "$B/ref" "$B/new"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
cp "$RTL"/*.vhd new/
sed -i 's/goutput : if 1 = 1 generate/goutput : if 1 = 0 generate/' ref/cpu_*.vhd new/cpu_*.vhd
for k in "$@"; do python ../../gen.py $k op$k.txt notime & done; wait
F="functions.vhd export.vhd dpram.vhd divider.vhd cpu_FPU_sqrt.vhd cpu_FPU.vhd cpu_TLB_instr.vhd cpu_TLB_data.vhd cpu_instrcache.vhd cpu_datacache.vhd cpu_cop0.vhd cpu.vhd"
for d in ref new; do ( cd $d; for l in work mem; do vlib $l >/dev/null; vmap $l $l >/dev/null; done
  vcom -quiet -suppress 1236 -2008 -work mem functions.vhd dpram.vhd RamMLAB.vhd SyncFifoFallThroughMLAB.vhd
  vcom -quiet -suppress 1236 -2008 RamMLAB.vhd ../../../cpu_mul_sim.vhd $F ../../../tb_arch.vhd; cp ../op*.txt . ) & done; wait
for k in "$@"; do for d in ref new; do
  L=$k; while [ $(jobs -r | wc -l) -ge ${JOBS:-8} ]; do sleep 0.3; done; [ $d = new ] && L=$((k + 1000))
  ( cd $d; vsim -c -quiet -wlf w$k.wlf -gK=$k -gSEED=$k -gLAT=$L -gNAME=o -gRUNS=1 -gLEN=$LEN tb_arch -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > s$k.log 2>&1 || true ) &
done; done; wait
python - "$@" <<'PY'
import re,sys,itertools
bad=n=nw=0; short=[]; cy=[0,0]; ins=[0,0]
for k in sys.argv[1:]:
    for j,d in enumerate(('ref','new')):
        m=re.search(r'RESULT cycles (\d+) instructions (\d+)',open(f'{d}/s{k}.log').read())
        if not m: sys.exit(f'FAIL: seed {k}: {d} did not finish, see {d}/s{k}.log')
        cy[j]+=int(m[1]); ins[j]+=int(m[2])
    short.append(m[2])
    for t in 'iw':
        R=[]
        for d in ('ref','new'):
            g={}
            for l in open(f'{d}/o_{t}{k}.txt'): r,x=l.split(' ',1); g.setdefault(r,[]).append(x)
            R.append(g)
        for r in R[0]:
            a,b=R[0][r],R[1].get(r,[])
            for i,(x,y) in enumerate(zip(a,b)):
                same=x==y
                if not same and t=='i':
                    # COP0 is recorded while the instruction finishes, an exception of a later instruction may already be visible -> 2 entries tolerance
                    p,q=x.split(),y.split(); near=[l.split() for l in a[max(0,i-2):i+3]]
                    same=p[:4]==q[:4] and (i+3>len(a) or all(v in [l[j] for l in near] for j,v in enumerate(q) if j>3))
                if not same:
                    bad+=1
                    if bad<6: print(f'seed {k} run {r} {t} entry {i}\n   ref {x}   new {y}   before {a[i-1] if i else ""}')
                    break
                if t=='i': n+=1
                else: nw+=1

print('instructions per seed',*short); print(f'compared instructions {n}  memory writes {nw}  differences {bad}')
print('clock cycles per instruction: ref %.3f  new %.3f'%tuple(c/max(i,1) for c,i in zip(cy,ins)))
ok=bad==0 and n>1000; print('PASS' if ok else 'FAIL'); sys.exit(not ok)
PY
