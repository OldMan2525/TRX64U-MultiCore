#!/bin/sh
# The whole ti99_core running a bank-switched cartridge from DDR2 (tb_cartcore.v). sh cores/ti99/sim/run_cartcore.sh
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
iverilog -g2005 -s tb_cartcore -o cartcore.vvp $(ls src/*.v src/*/*.v) $c/rtl/trx/*.v "$here/tb_cartcore.v"
vvp -n cartcore.vvp > cartcore.log
grep -E "FAIL|PASS|fetched" cartcore.log
grep -q "^PASS cartridge" cartcore.log
