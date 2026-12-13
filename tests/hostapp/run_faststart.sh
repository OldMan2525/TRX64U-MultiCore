#!/usr/bin/env bash
# T290: the fast-start record and the header patch of a stock bitstream (test_faststart: pure code) and the record's place in the flash (test_faststart_flash: flashfw.cc against a
# flash that loses its power at every operation).
#   tests/hostapp/run_faststart.sh [scratch dir]          (run.sh calls it with its own)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
source "$ROOT/tests/hostgen.sh"
H="$ROOT/host/app/lib"; HB="$ROOT/coreapp/src"
HS="$ROOT/host-app/software"
T="${1:-}"
if [ -z "$T" ]; then T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; fi
[ -f "$T/sha256.o" ] || cc -c -w -I"$H" -I"$HB" -o "$T/sha256.o" "$HB/sha256.c"
c++ -std=gnu++14 -Wall -I"$H" -o "$T/test_faststart" "$ROOT/tests/hostapp/test_faststart.cc" "$H/faststart.cc" "$H/bitpatch.cc" 2>&1
"$T/test_faststart"
if [ ! -f "$HS/io/flash/flash.h" ]; then
  echo "SKIPPED test_faststart_flash: vendor/gideon/software is missing (tools/gideon_sources.sh)"
  exit 0
fi
INC=(-I"$H" -I"$HB" -I"$HS/io/flash" -I"$HS/components" -I"$HS/infra" -I"$HS/system" -I"$HS/api" -I"$HS/filesystem")
c++ -std=gnu++14 -Wall -Wno-unused-function "${INC[@]}" -o "$T/test_faststart_flash" "$ROOT/tests/hostapp/test_faststart_flash.cc" "$H/faststart.cc" "$H/flashfw.cc" "$T/sha256.o" 2>&1
"$T/test_faststart_flash"
