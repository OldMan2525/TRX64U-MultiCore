#!/bin/sh
# T257 D12 "the VDC runs at 16.000 MHz": a VDC frame is 316,992 dots at 16 MHz (R0 = 126: a line 63.5 us), measured over whole frames in sys clocks in all four System Modes
# (PAL, NTSC, PAL-60, NTSC-50), and in double width. See tb_c128_vdc16.sv. Final line PASS or FAIL. Run in the sim container (trx64-sim-env: verilator), from anywhere:
#   sh cores/c128/sim/run_vdc16.sh [build dir]      (OLD_TREE=<checkout before D12>: the measurement before, built into <build dir>-old)
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
x=${OLD_TREE:-$root}/cores/c128
out=${1:-$here/build/vdc16}
[ -n "$OLD_TREE" ] && out="$out-old"        # the old tree never reuses the new binary
mkdir -p "$out"
fail=0
files="$x/c128_x.v $x/vdc/vdc_top.sv $x/vdc/vdc_signals.sv $x/vdc/vdc_signals_h.sv $x/vdc/vdc_signals_v.sv $x/vdc/vdc_ramiface.sv $x/vdc/vdc_video.sv $x/vdc/vdcram.v"
old=""; [ -n "$OLD_TREE" ] && old="-DOLD_RTL"
if [ ! -x "$out/main/Vtb_c128_vdc16" ] || [ -n "$REBUILD" ]; then
  nice -n 15 verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style -Wno-TIMESCALEMOD -UVERILATOR --x-assign 0 --x-initial 0 -j 2 \
    -DVDC_WHOLE -DVDC64 $old --top-module tb_c128_vdc16 -I"$here" -Mdir "$out/main" "$here/tb_c128_vdc16.sv" $files > "$out/main.build.log" 2>&1 \
    || { tail -30 "$out/main.build.log"; echo "FAIL build"; exit 1; }
fi
for dbl in 0 1; do
  for vm in 0 1 2 3; do
    echo "== T257 D12, System Mode $vm, double width $dbl"
    ( cd "$out" && nice -n 15 main/Vtb_c128_vdc16 +vmode=$vm +dbl=$dbl ) > "$out/vm${vm}_d$dbl.log" 2>&1 || { tail -5 "$out/vm${vm}_d$dbl.log"; echo "FAIL run"; exit 1; }
    grep -v "^- " "$out/vm${vm}_d$dbl.log"
    grep -q "^PASS tb_c128_vdc16" "$out/vm${vm}_d$dbl.log" || fail=1
  done
done
if [ $fail = 0 ]; then echo "PASS run_vdc16"; else echo "FAIL run_vdc16"; exit 1; fi
