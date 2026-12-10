#!/bin/sh
# The boot bench (tb_coleco_boot.v): GHDL turns the console into a Verilog netlist, iverilog runs the machine with a test "BIOS" written here (gen_testrom.py, no Coleco code):
# the BIOS goes in through the ROM aperture, a cartridge bank is written and read back, the reset is released, three frames reach the DDR2 model (T259 D38: the raster wraps at least once), the picture and the SN76489 tone are checked.
# Needs ghdl and iverilog (the sims container has both). Run from anywhere: sh cores/coleco/sim/run_boot.sh [MODE 0..3, the System Mode: 1 = NTSC]
set -e
here=$(cd "$(dirname "$0")" && pwd)
out=$here/build/boot
mkdir -p "$out"
cd "$here"
nice -n 15 sh gen_machine_v.sh "$out/coleco_machine_gen.v"
python3 gen_testrom.py "$out/testrom.hex"
nice -n 15 iverilog -g2012 -Ptb.MODE=${1:-1} -o "$out/tb_coleco_boot" "$out/coleco_machine_gen.v" ../rtl/trx/*.v tb_coleco_boot.v
cd "$out"
nice -n 15 vvp -n tb_coleco_boot | tee run.log
grep -q "^PASS: 0 errors" run.log
