#!/bin/sh
# T170 F1/F2 (S8, S9): the quick bench - the C128's real drive A gateware with the 1571 (or 1541) ROM and a real disk image behind a model of the C128 KERNAL's serial bus actions (tb_drvhost.v).
# Run from the repository root in trx64-sim-env (ghdl, Verilator). The ROM and the image stay outside the repository: mk_drvdisk.sh makes <memdir> from them.
#   sh cores/c128/sim/run_drvhost.sh <memdir> [plusargs of tb_drvhost.v]         e.g.  sh cores/c128/sim/run_drvhost.sh /w/u4 +NAME='$'
# C128_HBUILD names the build directory (default cores/c128/sim/build.drvhost).
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
mem=${1:?memdir}; shift
build=${C128_HBUILD:-$here/build.drvhost}
mkdir -p "$build"
if [ ! -x "$build/obj/tb_drvhost" ]; then
  sh "$here/build_drive_v.sh" "$build/drive_sim.v" || exit 1
  verilator --binary --timing -j ${JOBS:-2} -O1 --x-assign 0 --x-initial 0 -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-PROCASSWIRE -Wno-TIMESCALEMOD -CFLAGS -O3 \
    --top-module tb_drvhost -I"$here" --Mdir "$build/obj" -o tb_drvhost "$build/drive_sim.v" "$here/tb_drvhost.v" > "$build/verilator.log" 2>&1 \
    || { tail -40 "$build/verilator.log"; echo "FAIL build"; exit 1; }
fi
run="$build/run_${C128_RUN:-$$}"; rm -rf "$run"; mkdir -p "$run/mem"
cp "$mem/drv_mem.hex" "$mem/drv_regs.txt" "$run/mem/"
(cd "$run" && "$build/obj/tb_drvhost" "$@") > "$run/log" 2>&1
grep -E "^(host\||RESULT\||drv\||drvw\||drvc\||line\|)" "$run/log"
echo "log: $run/log"
