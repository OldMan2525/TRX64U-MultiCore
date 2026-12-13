#!/usr/bin/env bash
# T271 S4 as T290 D8 reads it: a patch set as the "auto" config of a firmware starts with the firmware whenever the entry is started by Auto and by RETURN on its row;
# RIGHT on the row, "No config" (the list's first row), starts the firmware plain. Nothing starts from the menu by itself.
# The real host application in ue2emu, four runs on one flash image and one SD card image (no vendor bytes: tests/hostapp/mktxptest.py):
#   run 1: the stick holds one vendor-style firmware and one patch for it; A adds the firmware, P registers the patch, F1 > RIGHT opens its Config menu, the patch row is
#          picked and A sets it as the auto entry.
#   run 2: a new boot (the host reads boot.cfg again; no boot= line reads Auto); nothing is pressed: Auto starts the default entry and the log must say that the start went with the patch.
#   run 3: a new boot with C= held (the menu comes); RETURN on the firmware's row: the log must say that the start went with the patch too.
#   run 4: a new boot with C= held; RIGHT on the firmware's row, the first row of the list ("No config"), RETURN: the log must say that no patch was used.
#
#   tests/hostapp/emu_t271_auto.sh <images dir with hostapp_emu.elf> <out dir> <SD image (scripts/make-sd-image.sh of u64-emulator, 64 MB)>
# EMU_SCREEN=480p60 | 720p60 | 1080p60 sets the monitor; the pictures are <out>/t271a-<screen>-*.png.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
source "$ROOT/ci/lib.sh"
img="${1:?usage: emu_t271_auto.sh <images dir> <out dir> <SD image>}"; out="${2:?}"; sd0="${3:?}"
UE2EMU="${UE2EMU:-$ROOT/ci/ue2emu.sh}"
kit="$(ue2emu_kit)" || { echo "no emulator kit" >&2; exit 77; }
mkdir -p "$out"; out="$(cd "$out" && pwd -P)"; img="$(cd "$img" && pwd -P)"
scr="${EMU_SCREEN:-480p60}"
w="$out/work-$scr"; rm -rf "$w"; mkdir -p "$w/cors" "$w/profiles" "$w/stick/cores" "$w/gen"
python3 -I "$HERE/mktxptest.py" "$w/gen" || exit 1
cp "$w/gen/fw121.ue2" "$w/stick/cores/a_fw121.ue2"; cp "$w/gen/good.txp" "$w/stick/cores/b_prkl_p19.txp"
P="$out/t271a-$scr"
FAIL=0
emu() {   # emu NAME CTL
    local name=$1 ctl=$2
    ( cd "$w" && nice -n 15 timeout 900 "$UE2EMU" run --board c64u --caps 24E40226 --trx-io=on --icap --cor-dir "$w/cors" --core-dir "$w/profiles" --firmware "$img/hostapp_emu.elf" \
        --roms "$kit/roms" --flash "$out/flash-$scr.bin" --usb-dir "$w/stick" --usb-dir-work "$w/usbwork-$name" --headless --speed max --screen "$scr" --sd "$out/sd-$scr.img" \
        --script "$ctl" --max-seconds 800 > "$out/t271a-$scr-$name.log" 2>&1 )
    local rc=$?
    # a start of the fake firmware ends in the emulator's halt "IPROG ... holds the bitstream of no large .cor" (exit 1): that is the jump, the end of the run
    [ $rc -eq 0 ] || { [ $rc -eq 1 ] && grep -q "^Error: halted: IPROG" "$out/t271a-$scr-$name.log"; } || { echo "FAIL T271 S4 $name: the emulator exited $rc (see $out/t271a-$scr-$name.log)"; FAIL=1; }
}
cp "$kit/flash.bin" "$out/flash-$scr.bin"; cp "$sd0" "$out/sd-$scr.img"
# the browser opens on the boot menu; F3, USB0 (second row of the roots), cores
nav() { printf 'wait 15000\nkey space\nwait 800\nkey f3\nwait 1500\nkey down\nwait 500\nkey down\nwait 500\nkey return\nwait 2500\nkey down\nwait 500\nkey return\nwait 3000\n'; }
# run 1: row 1 = the firmware, row 2 = the patch
{ nav
  printf 'key down\nwait 800\nkey a\nwait 15000\nkey down\nwait 800\nkey down\nwait 2500\nkey p\nwait 6000\npng %s-1a-registered.png\n' "$P"
  printf 'key f1\nwait 2500\nkey right\nwait 2500\npng %s-1b-config.png\n' "$P"
  printf 'key down\nwait 800\nkey a\nwait 1500\npng %s-1c-config-auto.png\n' "$P"
  printf 'key left\nwait 1000\nkey f5\nwait 2500\npng %s-1d-edit-menu.png\nkey a\nwait 1500\npng %s-1e-edit-auto-again.png\nkey a\nwait 1500\nquit\n' "$P" "$P"; } > "$w/f1.ctl"
emu run1 "$w/f1.ctl"
# run 2: nobody presses a key: Auto starts the default entry (1.5 s "Starting", then the start sequence) with its auto config
printf 'wait 30000\npng %s-2a-auto.png\nquit\n' "$P" > "$w/f2.ctl"
emu run2 "$w/f2.ctl"
# run 3: C= held through the start window brings the menu; RETURN on the firmware's row starts it with its auto config (and RETURN answers the question of a foreign firmware)
printf 'hold cbm\nwait 3000\nrelease cbm\nwait 15000\npng %s-3a-menu.png\nkey return\nwait 2000\npng %s-3b-return-ask.png\nkey return\nwait 15000\nquit\n' "$P" "$P" > "$w/f3.ctl"
emu run3 "$w/f3.ctl"
# run 4: the menu again; RIGHT opens the configs of the row, UP to the first row "No config", RETURN: a plain start (and RETURN on the question)
printf 'hold cbm\nwait 3000\nrelease cbm\nwait 15000\nkey right\nwait 2500\nkey up\nwait 500\nkey up\nwait 500\nkey up\nwait 500\npng %s-4a-configs.png\nkey return\nwait 2000\npng %s-4b-plain-ask.png\nkey return\nwait 15000\nquit\n' "$P" "$P" > "$w/f4.ctl"
emu run4 "$w/f4.ctl"
n2=$(grep -c "start with the patch" "$out/t271a-$scr-run2.log"); n3=$(grep -c "start with the patch" "$out/t271a-$scr-run3.log"); n4=$(grep -c "start with the patch" "$out/t271a-$scr-run4.log")
if [ "$n2" -ge 1 ]; then echo "PASS T271 S4: Auto starts the firmware with its auto config"; else echo "FAIL T271 S4: Auto did not start with the patch (see $out/t271a-$scr-run2.log)"; FAIL=1; fi
if [ "$n3" -ge 1 ]; then echo "PASS T271 S4: RETURN starts the firmware with its auto config"; else echo "FAIL T271 S4: RETURN did not start with the patch (see $out/t271a-$scr-run3.log)"; FAIL=1; fi
if [ "$n4" -eq 0 ] && grep -q "\[host\] legacy: " "$out/t271a-$scr-run4.log"; then echo "PASS T271 S4: RIGHT, No config starts the firmware plain"; else echo "FAIL T271 S4: No config started with the patch or not at all (see $out/t271a-$scr-run4.log)"; FAIL=1; fi
rm -rf "$w" "$out/flash-$scr.bin" "$out/sd-$scr.img"
exit $FAIL
