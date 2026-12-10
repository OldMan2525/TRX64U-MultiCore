#!/bin/sh
# T259 D36 S19: the special-key hold of the ZX Spectrum Next core (trx/zxn_keyhold.v) against the machine's hotkey sampling, with the 28 MHz enable gated as under Freeze.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
iverilog -g2012 -o "$out/tb.vvp" "$here/tb_keyhold.v" "$root/cores/zxnext/trx/zxn_keyhold.v"
vvp -n "$out/tb.vvp" | tee "$out/log"
grep -q '^PASS keyhold' "$out/log"
