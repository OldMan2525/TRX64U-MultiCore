# T291 — The D24 ledger holds no trx64u lines any more

**Status:** PROPOSED (2026-12-10).
**Repo:** TRX64U-MultiCore — `coreapp/cores/`, `coreapp/src/`, `tools/d24_ledger.txt`.
**Number:** T291.
**Origin:** T239.3 S9, split off when T239.3 was closed (Alex, 2026-12-10: "ja" to "S9 as a small task of its own").
**Depends on:** nothing.
**Milestone:** M2.

Open (one line, as in the TODO table): Split off T239.3 12-10 (Alex); not started

---

## §1 The problem

trx64u's code left the shared app (T239.3 P2-6), but `tools/d24_ledger.txt` still carries its lines, read 2026-12-10:

- `exception coreapp/cores/c64_cart.cc +192 T228-R20` and `exception coreapp/cores/c64_cart.h +9 T228-R20` (Alex 2026-11-18: "repair. It has to work if it is there").
- `ids coreapp/src/newdisk.cc trx64u 1`: a core name in generic code.

- **P1** Find who still uses `c64_cart.cc/.h` (which cores link it); move or remove it so the exception lines go.
- **P2** Remove the core name from `newdisk.cc`.

## §2 Scenarios — what proves it is solved

- **S1** `tools/check_d24.py` passes with the three lines removed from the ledger (lint stage).
- **S2** Every core that used `c64_cart` still builds its app (`tools/dev.sh riscv`) and its cartridge path behaves as before (the core's emulator test).

## §3 The decision

Nothing decided yet.

## §4 Out

Nothing decided yet.

## §5 Building

Not started.
