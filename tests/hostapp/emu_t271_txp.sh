#!/usr/bin/env bash
# T271 S2, S5, S6, S8 (pictures for the UX review): the real host application in ue2emu with a stick that holds two vendor-style firmwares, patches and damaged
# patches (tests/hostapp/mktxptest.py), and an SD card image (/SD/patches/ is made by the host). No vendor bytes.
#   run 0: no SD card: P on a .txp says so.
#   run 1: A on both firmwares, P on every patch (registered, offered by, replace?, no fit, damaged, name too long), F1, RIGHT (the Config menu with the patch rows),
#          A on a patch (auto), RETURN on the patch that needs ESP32 1.30 (the firmware question, then the ESP32 question).
#   run 2: the first firmware's file is replaced by the other firmware: its auto patch is greyed ("changed: press R"), after R (the full check) "does not fit".
#
#   tests/hostapp/emu_t271_txp.sh <images dir with hostapp_emu.elf> <out dir> [SD image (scripts/make-sd-image.sh of u64-emulator, 64 MB)]
# EMU_SCREEN=480p60 | 720p60 | 1080p60 sets the monitor; the pictures are <out>/t271-<screen>-*.png.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
source "$ROOT/ci/lib.sh"
img="${1:?usage: emu_t271_txp.sh <images dir> <out dir> [SD image]}"; out="${2:?usage: emu_t271_txp.sh <images dir> <out dir> [SD image]}"; sd0="${3:-}"
UE2EMU="${UE2EMU:-$ROOT/ci/ue2emu.sh}"
kit="$(ue2emu_kit)" || { echo "no emulator kit" >&2; exit 77; }
mkdir -p "$out"; out="$(cd "$out" && pwd -P)"; img="$(cd "$img" && pwd -P)"
scr="${EMU_SCREEN:-1080p60}"
w="$out/work-$scr"; rm -rf "$w"; mkdir -p "$w/cors" "$w/profiles" "$w/stick/cores" "$w/gen"
python3 -I "$HERE/mktxptest.py" "$w/gen" || exit 1
c="$w/stick/cores"
cp "$w/gen/fw121.ue2" "$c/a_fw121.ue2"; cp "$w/gen/fw130.ue2" "$c/b_fw130.ue2"
cp "$w/gen/good.txp" "$c/c_prkl_p19.txp"; cp "$w/gen/good_p12.txp" "$c/d_prkl_p12.txp"; cp "$w/gen/nofit.txp" "$c/e_prkl_needs_132.txp"
cp "$w/gen/bad_app_sha.txp" "$c/f_prkl_damaged.txp"; cp "$w/gen/esp130.txp" "$c/g_prkl_esp130.txp"
cp "$w/gen/good.txp" "$c/h_this_patch_file_name_is_too_long.txp"
P="$out/t271-$scr"
FAIL=0
# the browser opens on the boot menu; F3, USB0 (second row of the roots), cores
nav() { printf 'wait 15000\nkey space\nwait 800\nkey f3\nwait 1500\nkey down\nwait 500\nkey down\nwait 500\nkey return\nwait 2500\nkey down\nwait 500\nkey return\nwait 3000\n'; }
emu() {   # emu NAME CTL [--sd IMG]
    local name=$1 ctl=$2; shift 2
    ( cd "$w" && nice -n 15 timeout 900 "$UE2EMU" run --board c64u --caps 24E40226 --trx-io=on --icap --cor-dir "$w/cors" --core-dir "$w/profiles" --firmware "$img/hostapp_emu.elf" \
        --roms "$kit/roms" --flash "$out/flash-$scr.bin" --usb-dir "$w/stick" --usb-dir-work "$w/usbwork-$name" --headless --speed max --screen "$scr" "$@" --script "$ctl" \
        --max-seconds 800 > "$out/t271-$scr-$name.log" 2>&1 )
    local rc=$?
    [ $rc -eq 0 ] || { echo "FAIL T271 $name: the emulator exited $rc (see $out/t271-$scr-$name.log)"; FAIL=1; }
}
cp "$kit/flash.bin" "$out/flash-$scr.bin"
# run 0: no SD card
{ nav; printf 'key down\nwait 500\nkey down\nwait 500\nkey down\nwait 2500\npng %s-0a-browse-txp.png\nkey p\nwait 3000\npng %s-0b-no-sd.png\nquit\n' "$P" "$P"; } > "$w/f0.ctl"
emu run0 "$w/f0.ctl"
[ -z "$sd0" ] && { echo "no SD image: only run 0 was made"; ls "$P"-*.png; exit $FAIL; }
cp "$sd0" "$out/sd-$scr.img"
# run 1: rows of the stick: 1 a_fw121.ue2  2 b_fw130.ue2  3 c (good)  4 d (p12)  5 e (needs 1.3.2)  6 f (damaged)  7 g (ESP32 1.30)  8 h (name too long)
{ nav
  printf 'key down\nwait 800\nkey a\nwait 15000\nkey down\nwait 800\nkey a\nwait 15000\n'          # A on both firmwares
  printf 'key down\nwait 2500\npng %s-1a-browse-txp.png\nkey p\nwait 6000\npng %s-1b-registered.png\n' "$P" "$P"
  printf 'key p\nwait 4000\npng %s-1c-replace-ask.png\nkey y\nwait 6000\npng %s-1d-replaced.png\n' "$P" "$P"
  printf 'key down\nwait 800\nkey p\nwait 6000\n'                                                  # d
  printf 'key down\nwait 800\nkey p\nwait 6000\npng %s-1e-no-fit.png\n' "$P"                       # e
  printf 'key down\nwait 800\nkey p\nwait 6000\npng %s-1f-damaged.png\n' "$P"                      # f
  printf 'key down\nwait 800\nkey p\nwait 6000\n'                                                  # g
  printf 'key down\nwait 800\nkey p\nwait 4000\npng %s-1g-long-name.png\n' "$P"                    # h
  printf 'key f1\nwait 2500\npng %s-1h-menu.png\nkey right\nwait 2500\npng %s-1i-config.png\n' "$P" "$P"
  printf 'key down\nwait 800\nkey down\nwait 800\nkey a\nwait 1500\npng %s-1j-config-auto.png\n' "$P"
  printf 'key down\nwait 800\npng %s-1k-config-last.png\nkey return\nwait 4000\npng %s-1l-start-ask.png\nkey return\nwait 4000\npng %s-1m-esp-question.png\nkey n\nwait 3000\npng %s-1n-after-no.png\nquit\n' "$P" "$P" "$P" "$P"; } > "$w/f1.ctl"
emu run1 "$w/f1.ctl" --sd "$out/sd-$scr.img"
# run 2: the first firmware's file is now the other firmware
cp "$w/gen/fw130.ue2" "$c/a_fw121.ue2"; touch "$c/a_fw121.ue2"
{ printf 'hold cbm\nwait 3000\nrelease cbm\nwait 15000\nkey f1\nwait 2500\nkey right\nwait 2500\npng %s-2a-config-changed.png\nkey left\nwait 1000\nkey r\nwait 25000\nkey right\nwait 2500\npng %s-2b-config-no-fit.png\nkey down\nwait 800\nkey return\nwait 3000\npng %s-2c-no-fit-return.png\nquit\n' "$P" "$P" "$P"; } > "$w/f2.ctl"
emu run2 "$w/f2.ctl" --sd "$out/sd-$scr.img"
bad=""; for n in 0a-browse-txp 0b-no-sd 1a-browse-txp 1b-registered 1c-replace-ask 1d-replaced 1e-no-fit 1f-damaged 1g-long-name 1h-menu 1i-config 1j-config-auto 1l-start-ask 1m-esp-question 2a-config-changed 2b-config-no-fit 2c-no-fit-return; do
    [ -s "$P-$n.png" ] || bad="$bad $n(missing)"; done
[ -z "$bad" ] && echo "PASS T271 pictures ($scr): $P-*.png" || { echo "FAIL T271 pictures ($scr):$bad"; FAIL=1; }
rm -rf "$w" "$out/flash-$scr.bin" "$out/sd-$scr.img"
exit $FAIL
