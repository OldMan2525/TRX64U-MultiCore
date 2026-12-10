#!/bin/sh
# T170 F1/F2: the C128's drive A (cores/c128/drive/ on Gideon's files of cores/c64u/gideon/, as core_sources.tcl reads them) turned into Verilog by `ghdl synth` for the
# Verilator machine bench (tb_c128.v, -DSIM_DRV71): the entity c128_drive_sim (bench copy of c128_drive_l2 with the CPU debug port). Usage (repository root, in trx64-sim-env):
#   sh cores/c128/sim/build_drive_v.sh <out.v>
set -e
root=$(cd "$(dirname "$0")/../../.." && pwd)
out=${1:?out.v}
g=$root/cores/c64u/gideon
d=$root/cores/c128/drive
w=$(mktemp -d)
names="io_bus_pkg io_bus_splitter c1541_timing pkg_6502_defs pkg_6502_decode proc_control bit_cpx_cpy shifter alu implied data_oper proc_registers proc_interrupt proc_core cpu6502 via6522 cia_pkg cia_timer tl_string_util_pkg cia_registers sync_fifo stepper mem_bus_pkg wd177x noise_generator floppy_stream pseudo_dpram_8x32 c64u_pseudo_dpram_8x32_x7 endianness_pkg floppy_param_mem floppy_mem floppy floppy_sound c1541_pkg mem_bus_arbiter_pri mem_to_mem32 bin2gcr gcr2bin gcr_codec"
files=""
for n in $names; do files="$files $g/$n.vhd"; done
files="$files $d/mm_drive_cpu.vhd $d/drive_registers.vhd $d/mm_drive.vhd $g/c64u_drive_mem.vhd $root/cores/c128/sim/c128_drive_sim.vhd"
# the bench copy equals the core's entity apart from its generics and the debug port
sed -n '/^entity/,$p' "$d/c128_drive_l2.vhd" | grep -v -e '^ *--' > "$w/core.vhd"
sed -n '/^entity/,$p' "$root/cores/c128/sim/c128_drive_sim.vhd" | grep -v -e '^ *--' > "$w/sim.vhd"
diff "$w/core.vhd" "$w/sim.vhd" > "$w/entity.diff" || true
cd "$w"
ghdl synth --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide --out=verilog $files -e c128_drive_sim > "$out" 2> "$w/synth.log" || { tail -40 "$w/synth.log"; echo "FAIL ghdl synth"; exit 1; }
echo "wrote $out ($(wc -l < "$out") lines)"
