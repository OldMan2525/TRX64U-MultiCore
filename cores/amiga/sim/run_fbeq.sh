#!/bin/sh
# T270 S13: the frame writers (A500 and A1200 copy) write the same (address, data) stream for a non-interlaced screen as before D6-D10 (tb_fbeq.sv): the file as it was at BASE
# (git show; default 3cf10b2d7, the commit before the motion-adaptive weave) is built beside the file of this tree, module renamed amiga_fb_old, one stimulus into both.
# Needs the git history, so it is not in the pipeline (ci/sims_excluded.txt). PASS when both copies print PASS tb_fbeq.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
base=${BASE:-3cf10b2d7}
out=$here/build/fbeq
mkdir -p "$out"
cd "$out"
for c in a500 a1200; do
    if [ $c = a1200 ]; then def=-DA1200; f=cores/amiga1200/rtl/amiga_fb.v; else def=; f=cores/amiga/rtl/trx/amiga_fb.v; fi
    git -C "$root" show "$base:$f" | sed 's/^module amiga_fb /module amiga_fb_old /' > $c.old.v
    iverilog -g2012 $def -o $c.vvp "$here/tb_fbeq.sv" "$root/$f" $c.old.v > $c.build 2>&1 || { head -20 $c.build; echo FAIL build $c; exit 1; }
    vvp -n $c.vvp | grep -v finish | tee $c.run
    grep -q '^PASS tb_fbeq' $c.run || { echo FAIL tb_fbeq $c; exit 1; }
done
echo "PASS tb_fbeq errors=0 (a500 and a1200)"
