#!/bin/sh
# T170 F1/F2 (S8, S9): the C128 machine with the REAL drive A on its serial bus: the core's drive gateware (cores/c128/drive, Gideon's mm_drive with the 1571 bundle) as Verilog by ghdl,
# the real 1571 ROM and a real disk image as the application's own drive library places them (mk_drvdisk.sh), the real C128 ROMs. Local bench, never in CI: the ROMs and the disk
# image live outside the repository. A BASIC line is typed into the keyboard buffer (mk_drvscript.py) and the machine's load pointer is watched ("mon|" lines, tb_c128.v +MONMS).
#   C128_ROMDIR=<dir with the VICE-named ROM files> sh cores/c128/sim/run_drive71.sh <memdir> <ms> <type at us> <step>... [-- <plusargs of tb_c128>]
#   <memdir>: drv_mem.hex, drv_regs.txt (mk_drvdisk.sh). step: t:<ms> or k:<text up to 10 characters; \r = RETURN> (mk_drvscript.py).
#   e.g.  sh cores/c128/sim/run_drive71.sh /w/u4 14000 6000000 'k:LOAD"$",8\r' t:5000 'k:LIST\r' -- +SHOT_AT=13000000
# The machine runs in 40 columns (the 40/80 key is not held): the "scr|" lines are $0400. C128_BUILD, JOBS, C128_SIM_DEFS as in run_machine.sh.
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
: "${C128_ROMDIR:?set C128_ROMDIR to the directory with the ROM files}"
mem=${1:?memdir}; ms=${2:?ms}; at=${3:?type at us}; shift 3
steps=""; extra=""
while [ $# -gt 0 ]; do
  if [ "$1" = "--" ]; then shift; extra="$*"; break; fi
  steps="$steps
$1"; shift
done
build=${C128_BUILD:-$here/build}.drv71
defs=${C128_SIM_DEFS:-"Z80 SID_REDIP NO_TURBO NO_REU VDC_WHOLE VDC64 TRX_SIM_ROMS SIM_DRV71"}
mkdir -p "$build"
if [ ! -x "$build/obj/tb_c128" ]; then
  sh "$here/build_drive_v.sh" "$build/drive_sim.v" || exit 1
  # a machine of 100+ MHz of clocks: the C++ at -O3 (C128_VFLAGS replaces it)
  C128_SIM_DEFS="$defs" sh "$here/build_machine.sh" "$build" "$build/drive_sim.v" ${C128_VFLAGS:--CFLAGS -O3} || exit 1
fi
run="$build/run_${C128_RUN:-$$}"   # C128_RUN names the run directory (two containers can have the same pid); rm -rf "$run"; mkdir -p "$run"; cp -a "$build/run/." "$run/"
python3 "$root/tools/c128_rom_image.py" "$C128_ROMDIR" "$run/mem/c128_rom.mem" --mem > /dev/null || exit 1
cp "$mem/drv_mem.hex" "$mem/drv_regs.txt" "$run/mem/"; [ -f "$mem/drv_mem2.hex" ] && cp "$mem/drv_mem2.hex" "$run/mem/"
set -f; IFS='
'; python3 "$here/mk_drvscript.py" "$run/mem/prgscript.txt" $steps; set +f; unset IFS
(cd "$run" && "$build/obj/tb_c128" +MS="$ms" +PRG_AT="$at" +SCREEN $extra) > "$run/log" 2>&1
grep -E "^(cycles|mon\||prg\||drv\||drvw\||drvc\||scr\||evt\|)" "$run/log" | grep -vE "^scr\| *$"
echo "log: $run/log"
