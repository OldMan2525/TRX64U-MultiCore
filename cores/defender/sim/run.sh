#!/bin/sh
# T282: the Defender core's benches, in GHDL (no ROM, nothing outside the repository). tb_def_core: the app's path end to end (a 6809 test program written through the host's ROM aperture,
# read back, run; complete frames into a DDR2 model, about 60 Hz). tb_def_inputs: the USB pad bits into the PIA inputs. Needs ghdl on PATH; the Mac runs it in a container:
#   container run --rm -v "$PWD":/w -w /w a8-ghdl sh cores/defender/sim/run.sh
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
v=$root/cores/defender/rtl
out=${OUT:-$here/build}
mkdir -p "$out"
G="nice -n 15 ghdl"
opts="--std=08 -fsynopsys -frelaxed -Wno-hide -Wno-shared -Wno-library"
cd "$out"
$G -i $opts --work=work \
  $v/src/dpram.vhd $v/src/CEGen.vhd $v/src/gen_ram.vhd $v/src/pia6821.vhd $v/src/cpu68.vhd $v/src/cpu09l_128a.vhd \
  $v/src/williams_sound_board.vhd $v/src/defender.vhd \
  $v/trx/def_glue.vhd $v/trx/def_pixw.vhd $v/trx/def_regs.vhd $v/trx/def_core.vhd \
  "$here/tb_def_core.vhd" "$here/tb_def_inputs.vhd" > ghdl_import.log 2>&1 || { tail -20 ghdl_import.log; exit 1; }
$G -m $opts tb_def_core > ghdl_make.log 2>&1 || { tail -30 ghdl_make.log; exit 1; }
$G -m $opts tb_def_inputs >> ghdl_make.log 2>&1 || { tail -30 ghdl_make.log; exit 1; }
$G -r $opts tb_def_core --stop-time=${STOP:-80ms} --ieee-asserts=disable > run.log 2>&1 || true
grep -E "PASS|FAIL|error|Error|frames in|^ok|T259|ok   " run.log | sed 's/^.*(report [a-z]*)://'
$G -r $opts tb_def_inputs --stop-time=20ms --ieee-asserts=disable > run_inputs.log 2>&1 || true
grep -E "PASS|FAIL|error|Error" run_inputs.log | sed 's/^.*(report [a-z]*)://'
grep -q "PASS sysmode" run.log && grep -q "PASS" run_inputs.log && ! grep -q "FAIL" run.log run_inputs.log
