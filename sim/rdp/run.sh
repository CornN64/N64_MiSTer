#!/bin/bash
# Runs random RDP command lists on the reference RDP and the current RDP and compares all memory writes and the debug export.
# usage: run.sh [draw commands per seed] [seeds...]     default: 150 1 2 3 4 5 6 7 8
# LOD=1: with level of detail and its debug export, TLUT=1: mostly with palette, often together with YUV and 32 bit tiles
# FIELDLOAD=1: loads with field scissor on, compared with the reference without field scissor
set -e
N=${1:-150}; shift $(($# < 1 ? $# : 1)); [ $# -gt 0 ] || set -- 1 2 3 4 5 6 7 8
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=${ROOT:-$(cd "$HERE/../.." && pwd)}
RTL=${RTL:-$ROOT/rtl}; REF=${REF:-5725381}; OTHERS=${OTHERS:-true}
export PATH="${MODELSIM:-/c/intelFPGA/20.1/modelsim_ase/win32aloem}:$PATH"
B="$HERE/build/${NAME:-run}"; rm -rf "$B"; mkdir -p "$B/ref" "$B/new"; cd "$B"
git -C "$ROOT" archive "$REF" rtl | tar -x -C ref --strip-components=1
cp "$RTL"/*.vhd new/
comp() (
   cd $1
   # compare the level of detail as well
   if [ "$LOD" = 1 ]; then sed -i "s/--\(export_gpu32( *\(19\|26\),\)/\1/" RDP.vhd; [ $(grep -c "^ *export_gpu32( *\(19\|26\)," RDP.vhd) = 2 ]; fi
   # export to a local file. No export of the framebuffer. Random numbers are constant, they would depend on the latency
   sed -i 's/R:\\\\rdp_n64_sim.txt/export.txt/; s/goutput_fb : if 1 = 1 generate/goutput_fb : if 1 = 0 generate/; s/export not implemented" severity failure/export not implemented" severity note/' RDP.vhd
   sed -i 's/lfsr(22 downto 1) <= lfsr(21 downto 0);/lfsr <= 23x"2B4D93";/; s/lfsr(0) <= not(lfsr(22) xor lfsr(18));//' RDP_pipeline.vhd
   # debug export prints the palette address even without palette, it is the address of some other pixel then
   sed -i "s/^\( *\)exportNext_TexFt_addr <= 20x\"0\" & '1' & unsigned(tex_palette_addr) & \"000\";/&\n\1if (settings_otherModes.enTlut = '0') then exportNext_TexFt_addr <= (others => '0'); end if;/" RDP_TexSingle.vhd
   # with palette enabled the upper texture memories are addressed by the palette index of some other pixel, which only matters for YUV and 32 bit textures(not possible with palette)
   sed -i "s/<= unsigned(tex_data((\(select[0-3]\) mod 4) + 4));/<= unsigned(tex_data((\1 mod 4) + 4)) when (settings_otherModes.enTlut = '0') else (others => '0');/" RDP_TexFetch.vhd
   [ $(grep -c "+ 4)) when (settings_otherModes.enTlut = '0')" RDP_TexFetch.vhd) = 4 ]
   for l in mem work; do vlib $l >/dev/null; vmap $l $l >/dev/null; done
   C="vcom -quiet -suppress 1236 -2008"
   $C -work mem functions.vhd dpram.vhd RamMLAB.vhd Shiftreg.vhd SyncFifoFallThrough.vhd SyncRamDual.vhd SyncFifo.vhd
   $C functions.vhd dpram.vhd RamMLAB.vhd Shiftreg.vhd export.vhd divider.vhd RDP_package.vhd RDP_command.vhd RDP_raster_perspcorr.vhd RDP_raster.vhd RDP_TexCoordClamp.vhd RDP_TexTile.vhd \
      RDP_TexSingle.vhd RDP_TexFetch.vhd RDP_FBread.vhd RDP_DitherFetch.vhd RDP_CombineColor.vhd RDP_CombineAlpha.vhd RDP_BlendColor.vhd RDP_Zbuffer.vhd RDP_DitherCalc.vhd \
      RDP_RGBACorrection.vhd RDP_PerspCorr.vhd RDP_LOD.vhd RDP_pipeline.vhd RDP.vhd DDR3Mux.vhd SDRamMux.vhd ../../../tb.vhd
)
comp ref & P=$!; comp new; wait $P
for k in "$@"; do
   for d in ref new; do
      mkdir -p $d/s$k
      ( cd $d/s$k; python ../../../../gen.py $k $N op$k.txt $([ -n "$FIELDLOAD" ] && { [ $d = new ] && echo 1 || echo 0; }); cp ../modelsim.ini .; sed -i 's#^\(mem\|work\) = \(mem\|work\)#\1 = ../\2#' modelsim.ini
        vsim -c -quiet -gK=$k -gSEED=$k -gOTHERS_ON=$OTHERS tb -do "set NumericStdNoWarnings 1; set StdArithNoWarnings 1; run -all; quit -f" > log.txt 2>&1 || true ) &
      while [ "$(jobs -rp | wc -l)" -ge ${JOBS:-14} ]; do sleep 1; done
   done
done; wait
python "$HERE/check.py" "$@"
