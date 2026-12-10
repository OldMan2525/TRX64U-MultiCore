#!/bin/sh
# Issue #280: the whole ti99_core with a stand-in console ROM, reset with and without the menu's hold (tb_reset.v). sh cores/ti99/sim/run_reset.sh
set -e
here=$(cd "$(dirname "$0")" && pwd)
c=$here/..
out=${OUT:-$here/build}
mkdir -p "$out"
cd "$out"
# iverilog takes no `task automatic` with non-blocking assignments (the VDP's sprite_ymatch): the bench builds from a copy with `automatic` dropped
mkdir -p src; cp -r $c/rtl/src/* src/
python3 - <<'PY'
p = 'src/tms9918/tms9918_vdp.v'
s = open(p).read()
open(p, 'w').write(s.replace('task automatic', 'task'))
PY
iverilog -g2005 -s tb_reset -o reset.vvp $(ls src/*.v src/*/*.v) $c/rtl/trx/*.v "$here/tb_reset.v"
vvp -n reset.vvp > reset.log
grep -E "FAIL|PASS|before|after" reset.log
grep -q "^PASS reset" reset.log
