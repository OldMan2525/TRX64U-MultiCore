#!/bin/sh
# T257 fault 9 (#122 retest): where a VDC picture sits in the frame writer's buffer. The capture window follows the VDC's syncs (R1/R2, R4-R7, R9 move a picture as on a monitor);
# the standard 80-column screens (NTSC, PAL) stay at 0, 0, a 40-character screen with a centring R2 is centred, rfovdc2's plasma registers sit 96 dots and 12 lines from the standard
# screen. A synthetic solid-cell font only; see tb_c128_vdcpos.sv. Final line PASS or FAIL. Run in the sim container (trx64-sim-env: verilator), from anywhere:
#   sh cores/c128/sim/run_vdcpos.sh [build dir]
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
x=$root/cores/c128
out=${1:-$here/build/vdcpos}
mkdir -p "$out"
fail=0
files="$x/c128_x.v $x/c128_rgbi.v $x/c128_pixw.v $x/vdc/vdc_top.sv $x/vdc/vdc_signals.sv $x/vdc/vdc_signals_h.sv $x/vdc/vdc_signals_v.sv $x/vdc/vdc_ramiface.sv $x/vdc/vdc_video.sv $x/vdc/vdcram.v"
if [ ! -x "$out/main/Vtb_c128_vdcpos" ] || [ -n "$REBUILD" ]; then
  # -UVERILATOR: kept, as in the other C128 runners
  nice -n 15 verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -UVERILATOR --x-assign 0 --x-initial 0 -j 2 \
    -DVDC_WHOLE -DVDC64 --top-module tb_c128_vdcpos -I"$here" -Mdir "$out/main" "$here/tb_c128_vdcpos.sv" $files > "$out/main.build.log" 2>&1 \
    || { tail -30 "$out/main.build.log"; echo "FAIL build"; exit 1; }
fi
for cfg in 0 1 2 3 4; do
  case $cfg in
    0) what="standard 80-column screen, NTSC (R0 \$7E R4 \$20 R7 \$1D)";;
    1) what="standard 80-column screen, PAL (R0 \$7F R4 \$26 R7 \$20)";;
    2) what="40-character screen, R2 \$52 (centred)";;
    3) what="rfovdc2 plasma (R1 \$38 R2 \$5A R4 \$4D R5 4 R6 \$30 R7 \$3D R9 3)";;
    4) what="information: the 40-character screen with R0 \$7E";;
  esac
  echo "== T257 fault 9, cfg $cfg: $what"
  ( cd "$out" && nice -n 15 main/Vtb_c128_vdcpos +cfg=$cfg ) > "$out/cfg$cfg.log" 2>&1 || { tail -5 "$out/cfg$cfg.log"; echo "FAIL run cfg $cfg"; exit 1; }
  grep -v "^- " "$out/cfg$cfg.log"
  grep -q "^PASS tb_c128_vdcpos" "$out/cfg$cfg.log" || fail=1
done
if [ $fail = 0 ]; then echo "PASS run_vdcpos"; else echo "FAIL run_vdcpos"; exit 1; fi
