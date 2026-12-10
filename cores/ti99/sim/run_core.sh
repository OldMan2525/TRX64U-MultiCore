#!/bin/sh
# T259 D38: the whole ti99_core (no console ROM) at a System Mode (default 1 = NTSC): pix_y's raster as av_rgb.v reads it, the frame writer's rows. sh cores/ti99/sim/run_core.sh [MODE 0..3]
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
iverilog -g2005 -s tb_core -Ptb_core.MODE=${1:-1} -o core.vvp $(ls src/*.v src/*/*.v) $c/rtl/trx/*.v "$here/tb_core.v"
vvp -n core.vvp > core.log
grep -E "^ok|FAIL|PASS|T259|^frame" core.log
grep -q "^PASS ti99_core" core.log
