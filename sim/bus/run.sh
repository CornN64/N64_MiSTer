#!/bin/bash
# Compares memorymux, PI/PI_DD (DMA) and savestates (load into the CPU) with the version from git commit REF. Latency may differ, order and data may not.
# usage: run.sh [accesses per seed] [PI operations per seed] [seeds...]     default: 40000 800 1 2 3 4
# REFDIR=folder: use this folder instead of commit REF. SELFTEST=true: test broken copies, every one must be found. CESTRICT=true: more accesses lost at a pause than before is an error
set -e
N=${1:-40000}; shift $(($# < 1 ? $# : 1)); P=${1:-800}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build/${NAME:-run}"; rm -rf "$B"; mkdir -p "$B/ref" "$B/src"; cd "$B"
if [ -n "$REFDIR" ]; then cp "$REFDIR"/*.vhd ref/; else git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1; fi
cp "$RTL"/*.vhd src/
# no export to R:, an unmapped access does not end the simulation
sed -i 's/goutput *: if 1 = 1 generate/goutput : if 1 = 0 generate/' {ref,src}/PI.vhd
sed -i 's/report "Accessed unmapped memory mux area" severity failure/null/; s/report to_hstring(mem_address)/null/' {ref,src}/memorymux.vhd
C="vcom -quiet -suppress 1236 -2008"
comp() ( # directory
   cd "$1"; for l in mem old work; do vlib $l >/dev/null; vmap $l $l >/dev/null; done
   $C -work mem ../ref/functions.vhd ../ref/dpram.vhd
   $C -work old ../ref/{functions,dpram,memorymux,PI_DD,PI,savestates}.vhd
   $C src/{functions,dpram,memorymux,PI_DD,PI,savestates,MI,RI,RDRAMRegs}.vhd "$HERE"/{tb_pkg,side_mux,side_pi,tb_mux,tb_pi,tb_ss}.vhd
)
JOBS=${JOBS:-4}
sim() { # directory, log, top level, generics
   while [ "$(jobs -rp | wc -l)" -ge $JOBS ]; do sleep 0.3; done
   ( cd "$1"; l=$2; t=$3; shift 3; vsim -c -quiet -t ps -wlf $l.wlf "$@" $t -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > $l.log 2>&1 || true ) &
}
if [ "${SELFTEST:-false}" = true ]; then
   # name, testbench, file, sed command
   cat > broken.txt <<'X'
mux_done_early|tb_mux|memorymux|/when WAITBUS =>/,/when WAITRAM =>/s/if (bus_done = '1') then/if (bus_done = '1' or bus_slow = 0) then/
mux_range|tb_mux|memorymux|s/mem_request = '1' and mem_address >= 16#1FD00000#/mem_request = '1' and mem_address >= 16#1FE00000#/
mux_write_not_cleared|tb_mux|memorymux|/bus_RI_write  *<= '0';/d
mux_old_address|tb_mux|memorymux|s/bus_SI_addr  *<= mem_address(19/bus_SI_addr <= last_addr(19/
pi_dd_write_early|tb_pi|PI|s/when state = DMA_USERDRAM and dd_dma_reg/when state = DMA_WAITRDRAM and rdram_done = '1' and dd_dma_reg/
pi_flash_data_late|tb_pi|PI|s/flash_DataInA   <= dma_rdramData;/flash_DataInA <= rdram_dataRead(15 downto 0);/
pi_halfword|tb_pi|PI|s/dma_rdramData <= rdram_dataRead(47 downto 32)/dma_rdramData <= rdram_dataRead(31 downto 16)/
ss_wren_early|tb_ss|savestates|s/SS_wren_93  *<= SS_wren_93_1;/SS_wren_93 <= SS_wren;/
X
   while IFS='|' read -r n t f s; do
      mkdir -p "$n"; cp -r src "$n/src"; sed -i "$s" "$n/src/$f.vhd"; cmp -s "$n/src/$f.vhd" "src/$f.vhd" && { echo "$n: not changed"; exit 1; }
      comp "$n"; case $t in tb_mux) sim $n sim $t -gN=3000;; tb_pi) sim $n sim $t -gN=100;; *) sim $n sim $t;; esac
   done < broken.txt; wait
   R=0
   while IFS='|' read -r n t f s; do
      if grep -q 'TB done.* mismatches 0$' $n/sim.log || ! grep -q 'TB done.* mismatches [1-9]' $n/sim.log; then echo "$n: NOT FOUND"; R=1; else echo "$n: found, $(grep -ho 'mismatches [0-9]*' $n/sim.log)"; fi
   done < broken.txt
   [ $R = 0 ] && echo PASS || echo FAIL; exit $R
fi
mkdir new; mv src new/; comp new
for k in "$@"; do sim new mux$k tb_mux -gSEED=$k -gN=$N; sim new pi$k tb_pi -gSEED=$k -gN=$P; done
sim new ss1 tb_ss -gFAST=false; sim new ss2 tb_ss -gFAST=true; sim new ce tb_mux -gN=880 -gCETEST=true; wait
grep -hE "LAT|DMA" new/{mux,pi}$1.log | sed 's/.*Note: //'
grep -h "SS new\|SOFTRESET" new/ss1.log | sed 's/.*Note: //'
echo "accesses without answer (lost) or with an answer after the pause (late), when ce goes off k clocks after mem_request:"; grep -h "CE k" new/ce.log | sed 's/.*Note: //'
lost() { grep -h "CE k=.* new=$1 " new/ce.log | sed 's/.*lost \([0-9]*\) .*/\1/' | awk '{s+=$1} END {print s+0}'; }
R=0; if [ $(lost 1) -gt $(lost 0) ]; then echo "WARNING: accesses are lost at more clocks around a pause than before: $(lost 1) instead of $(lost 0)"; [ "${CESTRICT:-false}" = false ] || R=1; fi
grep -h "TB done\|first diff" new/*.log | sed 's/.*Note: //'
[ "$(cat new/*.log | grep -cE 'TB done.* mismatches 0\s*$')" = $(($# * 2 + 2)) ] && [ $R = 0 ] && echo PASS || { echo FAIL; exit 1; }
