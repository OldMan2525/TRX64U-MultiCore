#!/bin/bash
# T170 F1/F2: what the application's drive library leaves in the drive of the C128 after the 1571 ROM and a disk image are in (mk_drvdisk.cc), for run_drive71.sh. Mac (or any host with
# a C++ compiler and python3), repository root. The ROM and the image are taken by path and stay outside the repository.
#   sh cores/c128/sim/mk_drvdisk.sh <1571.rom> <image .d64/.d71/.g64/.g71> <outdir>
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd); export ROOT
rom=${1:?1571 ROM}; img=${2:?image}; out=${3:?outdir}
mkdir -p "$out/tab"
source "$ROOT/cores/c128/app/tests/c128_drv.sh"
c128_drv_dir "$out/tab" > /dev/null
c++ -std=gnu++11 -w -DTEST_APP_C128=1 -I "$ROOT/cores/c128/app/lib" -I "$out/tab/drv" -I "$ROOT/coreapp/src" -I "$ROOT/app/lib/cbm1541" -I "$ROOT/app/video" -I "$ROOT/app/loaders" -I "$ROOT/coreapp/cores" \
  -o "$out/mk_drvdisk" "$ROOT/cores/c128/sim/mk_drvdisk.cc" "$ROOT/app/lib/cbm1541/d1541_drive.cc" "$ROOT/app/lib/cbm1541/d1541_gcr.cc" "$ROOT/app/lib/cbm1541/d1541_fs.cc" \
  "$ROOT/app/lib/cbm1541/d1541_wd.cc" "$ROOT/coreapp/src/newfile.cc" "$ROOT/coreapp/src/textcopy.cc"
"$out/mk_drvdisk" "$rom" "$img" "$out"
