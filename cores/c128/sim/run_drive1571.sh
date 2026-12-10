#!/bin/sh
# T170 D8, S6: the C128's drive A as a 1571 (cores/c128/drive/): tb_drive1571.vhd runs a test program on the drive's 6502 and checks the drive type register, the
# side line, the 2 MHz mode and the fast serial burst out and in; ghdl also elaborates c128_drive_l2 (the entity layer2_c128.v instantiates). Run from the repository
# root; needs ghdl (OSS CAD Suite, the sim image).
set -e
root=$(pwd)
out=${TMPDIR:-/tmp}/c128_drive1571
mkdir -p "$out"
g=$root/cores/c64u/gideon
d=$root/cores/c128/drive
names="io_bus_pkg io_bus_splitter c1541_timing pkg_6502_defs pkg_6502_decode proc_control bit_cpx_cpy shifter alu implied data_oper proc_registers proc_interrupt proc_core cpu6502 via6522 cia_pkg cia_timer tl_string_util_pkg cia_registers sync_fifo stepper mem_bus_pkg wd177x noise_generator floppy_stream pseudo_dpram_8x32 c64u_pseudo_dpram_8x32_x7 endianness_pkg floppy_param_mem floppy_mem floppy floppy_sound c1541_pkg mem_bus_arbiter_pri mem_to_mem32 bin2gcr gcr2bin gcr_codec"
files=""
for n in $names; do files="$files $g/$n.vhd"; done
# the drive files of the C128's own copy (the 1571 bundle back) are read in place of the c64u ones
files="$files $d/mm_drive_cpu.vhd $d/drive_registers.vhd $d/mm_drive.vhd"
python3 "$root/cores/c128/sim/mk_rom1571.py" "$out/rom1571.hex"
cd "$out"
rm -f work-obj*.cf
ghdl -a --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide --work=work $files "$root/cores/c128/sim/tb_drive1571.vhd" > ghdl.log 2>&1 || { cat ghdl.log; exit 1; }
ghdl -a --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide --work=work "$g/c64u_drive_mem.vhd" "$d/c128_drive_l2.vhd" >> ghdl.log 2>&1 || { cat ghdl.log; exit 1; }
ghdl -e --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide c128_drive_l2 >> ghdl.log 2>&1 || { cat ghdl.log; exit 1; }
echo "ok   c128_drive_l2 elaborates"
ghdl -e --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide tb_drive1571 >> ghdl.log 2>&1 || { cat ghdl.log; exit 1; }
ghdl -r --std=93c -fsynopsys -fexplicit -frelaxed-rules -Wno-hide tb_drive1571 --stop-time=40ms 2>&1 | tee log | grep -E "ok |FAIL|PASS|delay loop" || true
grep -q "PASS tb_drive1571" log || { grep -v "metavalue" log | tail -30; echo "bench failed"; exit 1; }
echo "PASS run_drive1571"
