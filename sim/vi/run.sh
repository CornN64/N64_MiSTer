#!/bin/bash
# Compares the video interface (VI_filter alone and the whole VI_videoout) with the version from git commit REF.
# usage: run.sh [configs per seed] [seeds...]     default: 12 1 2 3 4     (seeds from 100: random settings only; odd seeds clk1x 93.75 MHz, even seeds 62.5 MHz)
#   BREAK=name run.sh ...  puts a bug into the copy of the new files, the run must end with FAIL
#   run.sh broken          runs all of them and checks that each one is found
#                          (BREAKS_ONLY="name name" runs some of them)
#   OUTWAIT=n run.sh ...   sets out_wait in the copy, to find the smallest value that works
#   env: RTL, REF, MODELSIM, NF = clocks per seed of the VI_filter test (0 = skip), BUILD, REALRAM=1
set -e
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
BREAKS="x_early y_early border_early inv_c_early pen_mid_early dedither_comb pix_early mulsmall mulfrac out_wait_4"
if [ "$1" = broken ]; then
   bad=0
   for b in ${BREAKS_ONLY:-$BREAKS}; do
      case $b in out_wait*|mulfrac) n=1; nf=0;; x_early|pen_mid_early) n=2; nf=20000;; *) n=0; nf=20000;; esac # simulation is slow, use what is needed
      if BREAK=$b NF=$nf BUILD="$HERE/build/broken_$b" "$0" $n 1 > "$HERE/broken.tmp" 2>&1; then r="NOT FOUND"; bad=1
      elif grep -qE "TB done.* mismatches [1-9]" "$HERE/broken.tmp"; then r="found by:$(grep -oE 'TB done [a-z]+ .* mismatches [1-9][0-9]*$' "$HERE/broken.tmp" | sed -E 's/TB done ([a-z]+) .* mismatches ([0-9]+)/ \1(\2)/' | tr -d '\r\n')"
      else r="ERROR, did not run"; bad=1; fi
      echo "$b: $r"; rm -f "$HERE/broken.tmp"
   done
   [ $bad = 0 ] && echo PASS || { echo FAIL; exit 1; }
   exit
fi
N=${1:-12}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4
NF=${NF:-400000}; B="${BUILD:-$HERE/build}"; rm -rf "$B"; mkdir -p "$B/ref" "$B/new"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
FILES="functions dpram VI_package VI_sqrt VI_overlay VI_filter_pen VI_filter VI_linefetch VI_lineProcess VI_outProcess VI_videoout_async VI_videoout"
for f in $FILES; do cp "$RTL/$f.vhd" new/; done
# no trace files; noise generator restarted with every line, it runs free and would differ with every change in latency
for d in ref new; do
   sed -i 's/: if 1 = 1 generate/: if 1 = 0 generate/' $d/VI_*.vhd
   sed -i "s/^\( *\)if (startOut = '1') then/&\n\1   lfsr <= 13x\"0AB5\" \& fetch_y;/" $d/VI_outProcess.vhd
   grep -q '13x"0AB5"' $d/VI_outProcess.vhd
done
sed -i 's/library mem;/library oldmem;/; s/entity mem\./entity oldmem./' ref/VI_*.vhd
edit() { cp new/$1.vhd t; sed -i "$2" new/$1.vhd; ! cmp -s t new/$1.vhd || { echo "edit of $1 had no effect"; exit 2; }; }
case "${BREAK:-}" in
   "") ;;
   x_early)       edit VI_filter 's/stage0_x  *<= stageS_x/stage0_x <= proc_x/';;
   y_early)       edit VI_filter 's/stage0_y  *<= stageS_y/stage0_y <= proc_y/';;
   border_early)  edit VI_filter 's/stage0_border  *<= stageS_border/stage0_border <= proc_border/';;
   pix_early)     edit VI_filter 's/stage0_ena  *<= stageS_ena/stage0_ena <= proc_pixel/';;
   inv_c_early)   edit VI_filter 's/- stageS_Mid.c/- proc_pixel_Mid.c/';;
   pen_mid_early) edit VI_filter_pen 's/(i) \([<>]\) mid_color_1(i)/(i) \1 mid_color(i)/';;
   dedither_comb) edit VI_filter 's/+ dedither_add(c)/+ dedither_new(c)/';;
   out_wait_4)    edit VI_linefetch 's/out_wait <= 16;/out_wait <= 4;/';;
   mulsmall)      edit VI_filter "s/resize(value & '0', 13)/resize(value, 13)/";;
   mulfrac)       edit VI_outProcess 's/part(3) + part(4)/part(3) + part(3)/';;
   *) echo "unknown BREAK"; exit 2;;
esac
[ -z "$OUTWAIT" ] || edit VI_linefetch "s/out_wait <= 16;/out_wait <= $OUTWAIT;/"
vlib old >/dev/null; vlib work >/dev/null; vlib oldmem >/dev/null; vlib mem >/dev/null
VC="vcom -quiet -suppress 1236 -2008"
# REALRAM=1 uses the altsyncram model from Altera, more than 10 times slower
if [ -n "$REALRAM" ]; then M1=ref/dpram.vhd; M2=new/dpram.vhd; else M1="$HERE/dpram_sim.vhd"; M2=$M1; fi
$VC -work oldmem ref/functions.vhd "$M1"; $VC -work mem new/functions.vhd "$M2"
$VC -work old $(for f in $FILES; do echo ref/$f.vhd; done)
$VC $(for f in $FILES; do echo new/$f.vhd; done) "$HERE/tb_filter.vhd" "$HERE/tb.vhd"
want=0
# the multiplications made of additions, all input values; the functions are taken out of the new files
if grep -q "function mulSmall" new/VI_filter.vhd && grep -q "function mulFrac" new/VI_outProcess.vhd; then
   { echo 'library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use std.env.all;'
     echo 'entity tb_mul is end entity;'; echo 'architecture sim of tb_mul is'
     tr -d '\r' < new/VI_filter.vhd | sed -n '/function mulSmall/,/end function;/p'
     tr -d '\r' < new/VI_outProcess.vhd | sed -n '/function mulFrac/,/end function;/p'
     cat <<'EOF'
begin
   process variable n, e : integer := 0; begin
      for a in -512 to 511 loop for b in 0 to 7 loop
         n := n + 1; if (mulSmall(to_signed(a, 10), to_unsigned(b, 3)) /= to_signed(a * b, 13)) then e := e + 1; end if;
      end loop; end loop;
      for a in -256 to 255 loop for b in 0 to 31 loop
         n := n + 1; if (mulFrac(to_signed(a, 9), to_unsigned(b, 5)) /= to_signed(a * b, 15)) then e := e + 1; end if;
      end loop; end loop;
      report "TB done mul products " & integer'image(n) & " mismatches " & integer'image(e) severity note;
      finish; wait;
   end process;
end architecture;
EOF
   } > tb_mul.vhd
   $VC tb_mul.vhd; vsim -c -quiet -wlf m.wlf tb_mul -do "run -all; quit -f" > m.log 2>&1; want=1
fi
if [ $NF -gt 0 ]; then
   for k in "$@"; do vsim -c -quiet -wlf f$k.wlf -gSEED=$k -gN=$NF tb_filter -do "set NumericStdNoWarnings 1; run -all; quit -f" > f$k.log 2>&1 & done; wait; want=$((want + $#))
fi
if [ $N -gt 0 ]; then
   for k in "$@"; do vsim -c -quiet -t ps -wlf v$k.wlf -gSEED=$k -gN=$N -gFAST=$((k % 2)) tb -do "set NumericStdNoWarnings 1; run -all; quit -f" > v$k.log 2>&1 & done; wait; want=$((want + $#))
fi
grep -h "TB done" *.log || true
[ "$(cat *.log | tr -d '\r' | grep -cE 'TB done.* mismatches 0$')" = $want ] && echo PASS || { echo FAIL; exit 1; }
