#!/bin/sh
# T257 fault 10 (#122 retest): interlaced TEXT, the field the writer weaves a field into follows the VDC's sync. Busted Boulders' text geometry (R4 $33, R5 7, R9 9: 480
# rows) and Rogue-C128's register table (R4 $20, R5 0, R9 $0F: 400 rows) with a synthetic font, every woven row of the buffer compared with the line a monitor shows; see
# tb_c128_iltext.sv. Final line PASS or FAIL. Run in the sim container (trx64-sim-env: verilator), from anywhere: sh cores/c128/sim/run_iltext.sh [build dir]
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
x=$root/cores/c128
out=${1:-$here/build/iltext}
mkdir -p "$out"
fail=0
files="$x/c128_x.v $x/c128_rgbi.v $x/c128_pixw.v $x/vdc/vdc_top.sv $x/vdc/vdc_signals.sv $x/vdc/vdc_signals_h.sv $x/vdc/vdc_signals_v.sv $x/vdc/vdc_ramiface.sv $x/vdc/vdc_video.sv $x/vdc/vdcram.v"
if [ ! -x "$out/main/Vtb_c128_iltext" ] || [ -n "$REBUILD" ]; then
  # -UVERILATOR: kept, as in the other C128 runners
  nice -n 15 verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -UVERILATOR --x-assign 0 --x-initial 0 -j 2 \
    -DVDC_WHOLE -DVDC64 --top-module tb_c128_iltext -I"$here" -Mdir "$out/main" "$here/tb_c128_iltext.sv" $files > "$out/main.build.log" 2>&1 \
    || { tail -30 "$out/main.build.log"; echo "FAIL build"; exit 1; }
fi
for cfg in 0 1; do
  if [ $cfg = 0 ]; then what="Busted Boulders, 480 rows"; else what="Rogue-C128, 400 rows"; fi
  echo "== T257 fault 10, cfg $cfg ($what)"
  ( cd "$out" && nice -n 15 main/Vtb_c128_iltext +cfg=$cfg ) > "$out/cfg$cfg.log" 2>&1 || { tail -5 "$out/cfg$cfg.log"; echo "FAIL run cfg $cfg"; exit 1; }
  grep -v "^- " "$out/cfg$cfg.log"
  grep -q "^PASS tb_c128_iltext" "$out/cfg$cfg.log" || fail=1
done
if [ $fail = 0 ]; then echo "PASS run_iltext"; else echo "FAIL run_iltext"; exit 1; fi
