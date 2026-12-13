#!/bin/sh
# T280: the TI-99/4A core's benches (iverilog; Rick's, OldMan2525, PR #102): the clock enables of every System Mode, the keyboard map, the app's ROM/GROM
# load path, the picture writer, the register block, the DMA window. A bench counts by its PASS line; the clock bench prints measurements, checked here (1 %).
set -e
here=$(cd "$(dirname "$0")" && pwd)
c=$here/..
out=${OUT:-$here/build}
mkdir -p "$out"
cd "$out"
fail=0
for t in keys regs win pixw tape crom; do
  case $t in
    keys) src="$c/rtl/trx/ti99_keys.v" ;;
    regs) src="$c/rtl/trx/ti99_regs.v" ;;
    win)  src="$c/rtl/trx/ti99_win.v" ;;
    pixw) src="$c/rtl/trx/ti99_pixw.v" ;;
    tape) src="$c/rtl/trx/ti99_tape.v" ;;
    crom) src="$c/rtl/src/cartridge_rom.v $c/rtl/trx/ti99_crom_cache.v" ;;
  esac
  iverilog -g2012 -o "$t.vvp" $src "$here/tb_$t.v"
  vvp -n "$t.vvp" > "$t.log"
  if grep -q '^PASS' "$t.log" && ! grep -q 'FAIL' "$t.log"; then grep '^PASS' "$t.log"; else echo "FAIL ti99_$t"; tail -5 "$t.log"; fail=1; fi
done
iverilog -g2012 -o load.vvp "$c/rtl/trx/ti99_win.v" "$c/rtl/src/grom_storage_bram.v" "$here/tb_load.v"
vvp -n load.vvp > load.log
if grep -q '^PASS' load.log && ! grep -q 'FAIL' load.log; then grep '^PASS' load.log; else echo "FAIL ti99_load"; tail -5 load.log; fail=1; fi
for m in 0 1 2 3; do
  iverilog -g2005 -Ptb.MODE=$m -o clk$m.vvp "$c/rtl/trx/clkgen_nco.v" "$here/tb_clkgen.v"
  vvp -n clk$m.vvp > clk$m.log
  awk -v m=$m '
    function chk(name, got, want) { d = (got - want) / want; if (d < 0) d = -d; if (d > 0.01) { printf("FAIL ti99_clkgen mode %d: %s %f want %f\n", m, name, got, want); bad = 1 } }
    /vdp  .* MHz/ { chk("vdp", $2, 5.369318); chk("vga", $7, 10.738635) }
    /sgc  .* MHz/ { chk("sgc", $2, 3.579545); chk("cpu", $7, 3.0) }
    /grom .* kHz/ { chk("grom", $2, 447.443); n++ }
    END { if (n != 1 || bad) { if (!bad) print "FAIL ti99_clkgen mode " m ": no measurement"; exit 1 } print "PASS ti99_clkgen mode " m ": vdp, vga, sgc, cpu and grom enables within 1 % of the TI-99/4A rates" }
  ' clk$m.log || fail=1
done
exit $fail
