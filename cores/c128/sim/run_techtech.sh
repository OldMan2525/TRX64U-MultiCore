#!/bin/sh
# T257 fault 5 reopened (board 2026-12-06): the fine scroll R25[3:0] written once per line moves the captured row dot by dot (the tech-tech of the CREST part), through the VDC and the
# frame writer's window (c128_x, c128_pixw); a synthetic one-dot font only, see tb_c128_techtech.sv. Final line PASS or FAIL. Run in the sim container (trx64-sim-env: verilator), from anywhere:
#   sh cores/c128/sim/run_techtech.sh [build dir]
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
x=$root/cores/c128
out=${1:-$here/build/techtech}
mkdir -p "$out"
fail=0
cx=${C128X:-$x/c128_x.v}      # C128X: another c128_x.v (the tree before a change), to measure it against the same bench
files="$cx $x/c128_rgbi.v $x/c128_pixw.v $x/vdc/vdc_top.sv $x/vdc/vdc_signals.sv $x/vdc/vdc_signals_h.sv $x/vdc/vdc_signals_v.sv $x/vdc/vdc_ramiface.sv $x/vdc/vdc_video.sv $x/vdc/vdcram.v"
if [ ! -x "$out/main/Vtb_c128_techtech" ] || [ -n "$REBUILD" ]; then
  # -UVERILATOR: kept, as in the other C128 runners
  nice -n 15 verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -UVERILATOR --x-assign 0 --x-initial 0 -j 2 \
    -DVDC_WHOLE -DVDC64 -DW_HOLD_N=12 --top-module tb_c128_techtech -I"$here" -Mdir "$out/main" "$here/tb_c128_techtech.sv" $files > "$out/main.build.log" 2>&1 \
    || { tail -30 "$out/main.build.log"; echo "FAIL build"; exit 1; }
fi
for h in 7 0 3 8 9 10 11 12 13 14; do
  case $h in 8) what="sweep, one value per line";; 9) what="sweep, every frame at another phase";; 10) what="split screen: static rows R25 \$47, scroller h per frame";; 11) what="uniform scroller, h per frame";; 12) what="R25[3:0] 0, then 5: the held anchor rises";; 14) what="mode change R25 \$40 to \$07: the held ps resets";; 13) what="geometry change R0 \$7D to \$7F: the anchor follows at once";; *) what="constant R25[3:0] = $h";; esac
  echo "== T257 fault 5 tech-tech, $what"
  ( cd "$out" && nice -n 15 main/Vtb_c128_techtech +hss=$h ) > "$out/hss$h.log" 2>&1 || { tail -5 "$out/hss$h.log"; echo "FAIL run hss $h"; exit 1; }
  grep -v "^- " "$out/hss$h.log"
  grep -q "^PASS tb_c128_techtech" "$out/hss$h.log" || fail=1
done
if [ $fail = 0 ]; then echo "PASS run_techtech"; else echo "FAIL run_techtech"; exit 1; fi
