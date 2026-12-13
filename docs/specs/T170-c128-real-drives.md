# T170 — The C128 core works with real drives on the board's serial (IEC) port, 1541 and 1571 with fast serial

**Status:** IN PROGRESS (2026-11-23). Built 2026-11-23 (agent, branch `t170-c128-iec`, since merged into `c128-integ` with T257 and T258; ported onto `main` on 2026-11-28, branch `c128-port`, §5 "Port onto main"): the fast serial wiring, the SRQ line on the real port, the bus trace and its place in the bug report. Open: the builder benches, the Vivado run, the testers' board steps (D2).
Open (one line, as in the TODO table): D8-D11 merged; F2-F4 board pass 12-07; F1 (#278, D13) merged 12-10 (#298), board S10 pass
**Repo:** TRX64U-MultiCore — `cores/c128/` (large core), the generic core application (`coreapp/src/`), `tools/` (contract check).
**Number:** T170 (TODO table).
**Origin:** Alex, 2026-10-31, at the Sony TV: "we should support the analogue ports for the floppies (serial port)" (translated); the room for it
comes from T140 D24. Alex, 2026-11-23 (translated): "C128: its own agent please, or several; it should do all of it, only not the black/white."
**Depends on:** T140 D24 (room in the C128 large core), T162 (the bug report).
**Milestone:** M3.

---

## §1 The problem

- P1 `cores/c128/mono/top.v` joins the C128, the app's drive A and the board's IEC port; whether a real 1541 on the port loads, and with which drive
  number next to drive A, was never tested on the board.
- P2 A real 1571 talks fast serial (burst) with the C128: SRQ as the clock and the CIA 1 serial register as data. The port has `IEC_SRQ_I` / `_O`
  (`host/c64u.xdc:460,465`). Before this work the core did not use them: both CIAs had `sp_in` and `cnt_in` tied to 1 (`c64_top_c128.v`), `IEC_SRQ_O` was tied to 0 and
  the top had no `IEC_SRQ_I` port. The KERNAL takes a fast byte when `$DC0D` bit 3 is set (T140 §5, "Other finding": ACPTR at `$E486-$E4B5`), so a 1571 burst could not complete.
- P3 The core is at 85 % LUT and (estimated) 61 of 75 RAMB36 after T140 D25/D27: anything added needs room first (T140 D24).
- P4 Nobody on the team has a drive on the bench (D2). When a tester's load fails, nothing records what the bus did.

## §2 Scenarios

Proof kinds: **bench** = a bench of `ci/sims.txt` on the builder (the coordinator runs it); **board** = a step for a tester with a real drive (D2; the checklists of
T122 / T166); **unit** = a native test. Negative controls only for flash and persistence (T174 D5.4, Alex 2026-11-08); this work has neither, so the "SRQ cut"
control of the first draft is not required and is not built.

```gherkin
Scenario: S1 a real 1541 on the port, C128 mode
  Given a real 1541 on the board's serial port as device 8 (drive A switched off) or 9, a disk in it
  When  LOAD"$",8 (or 9) and LIST are typed, then a program is loaded and run
  Then  the directory lists, the program loads and runs
  # board (tester, D2). Regression of the slow serial path in the core: bench c128_machine, program "iec" (sh cores/c128/sim/run_machine.sh iec c64mode boot)

Scenario: S2 a real 1571 loads with fast serial, faster than slow serial
  Given a real 1571 on the port, a disk with a long file (about 100 blocks)
  When  the file is loaded with the drive in 1571 mode and again in 1541 mode (OPEN15,8,15,"U0>M0": slow serial)
  Then  the burst load works and takes clearly less time than the slow one; the bug report's trace counts SRQ edges (the pin and the line reach the core)
  # board (tester, D2: both times to the issue). The wiring: bench c128_iec (every input of the wiring against the MEGA65 equations; SRQ from the port reaches the core and
  # not drive A; the core's SRQ pull reaches the port). The CIA: bench c128_iec_cia (a stand-in sends 0xA5 on DATA with SRQ as the clock: SDR 0xA5, ICR SP and FLAG set; the CIA sends 0x5A: eight SRQ edges, DATA sampled on them)

Scenario: S3 drive A and a real drive on different numbers
  Given drive A with a disk as device 8 and a real drive on the port as device 9
  When  LOAD"$",8 and LOAD"$",9
  Then  each lists its own disk; neither disturbs the other
  # board (tester). Bench c128_iec: a pull of the board's DATA reaches the core, drive A and the port as one wired AND (the bus part)

Scenario: S4 the bus trace is in the bug report
  Given a load with a real drive (S1 or S2), good or failed
  When  F8 -> Bug report is chosen right after it
  Then  the file has a section "Serial port trace (T170)": the totals, the edge counts of ATN, CLK, DATA and SRQ, the state now, and the newest 96 events with their time
        and the fast serial direction; a core without the page has no section
  # unit: test_iectrace (the page found by "IECT", the events in order, saturated time, a wrapped ring, the counters from one snapshot); test_corereport (the section only with
  # the capability "iec_trace" and the page; a ring depth outside 2^1 .. 2^10 is "invalid"). Gateware: bench c128_iec (the page: events and their times, a burst the ring leaves out and the counters do not, the wrap, snapshot, clear). board (tester): the file of S1 / S2 on the SD card

Scenario: S6 the emulated drive A as a 1571 loads with fast serial (D8)
  Given the 1571 ROM in the core folder, a disk with a long file (about 200 blocks)
  When  the file is loaded in C128 mode, then again as the 1541 (no 1571 ROM in the folder, or the ROM set JiffyDOS)
  Then  the 1571 load works and takes clearly less time than the 1541 load (VICE x128: 1541 433 B/s, 1571 burst about 2.4 KB/s);
        a .d71 mounts and both sides read; C64 mode and the 1541 and 1581 settings load as before
  Proof: bench of the drive's 1571 decode, side and burst lines where it runs; board (Alex) for the load times

Scenario: S5 a C128 in C64 mode and the other cores are not disturbed
  Given the C128 in C64 mode (GO64) with a real 1541, and another core with a real port started afterwards
  Then  C64 mode loads as before (FSDIR in C64 mode never routes the bus to CIA 1); the other core's report has no trace section
  # bench c128_iec (C64 mode: CNT and SP in stay high), bench c128_iec_cia, c128_machine "c64mode"; unit test_corereport (a core whose page does not answer "IECT")
Scenario: S6 the Home screen names the drive the emulation runs (D9)
  Given the C128 with drive 8 emulated as a 1541, a 1571 or a 1581 (by the ROM set and the mounted image, D8)
  Then  F1 Home shows that type as a chip beside the machine's chip ("C128  1571"); it changes when a mount or the ROM set changes it
  Proof: emulator pictures (ux-review, 480p / 720p / 1080p) and a unit test of the chip's value (`MenuCtl::hw_tags`)

Scenario: S7 JiffyDOS on the 1571 (D10)
  Given the ROM set JiffyDOS and `jiffydos_1571.bin` (32 KiB) in the core's ROM folder
  Then  drive 8 is the 1571 with that ROM; without the file the 1541 with the JiffyDOS 1541 ROM as before (D8)
  Proof: unit (the type and the ROM picked); board (Alex): a JiffyDOS load in C128 mode

Scenario: S8 a .d71 reads (F1)
  Given Ultima IV Gold (.d71, Alex's SD) mounted on the emulated 1571, C128 mode
  Then  LOAD"$",8 lists the directory, and the game loads
  Proof: bench of the drive with that image (the image stays out of the repository); board (Alex)

Scenario: S9 the 1571 loads at 1571 speed (F2, #251)
  Given rfovdc2.d64 and Rogue-C128 on the emulated 1571 in C128 mode, ROM set Standard
  Then  the load runs in burst mode at about the speed of VICE x128's 1571 (about 2.4 KB/s, S4), not at 1541 speed or below
  Proof: bench measuring bytes per second of a burst load; board (Alex): Rogue and rfovdc2 load times

Scenario: S10 a .d71 lists after a .d64 and a reset from the menu (F1, #278)
  Given the emulated 1571 with a .d64, a program has left drive A in its own code (a loader), then a .d71 is mounted
  When  the machine is reset from the menu (the Reset task, or REST machine:reboot, which asks there) and LOAD"$",8 is typed
  Then  drive A was reset with the machine, as the real C128's reset line resets the drives, and the .d71's directory lists
  Proof: unit test_c128 (block "T170 F1"); board: tests/c128_f1_board.py (PASS lines per step)
```

```gherkin
Scenario: S11 the same drive reset on the VC-20, C264 and C64 SuperCPU (D13)
  Given drive A on, "reset with the machine" on, a disk mounted, the menu holding the machine
  When  the machine is reset from the menu
  Then  drive A gets its own reset pulse while the machine is held, and no ROM is written again; with "reset with the machine" off, no pulse
  Proof: unit test_cbm1541 (VC-20), test_c264, test_c64scpu (block "T170 F1" in each); board once per core is not required (same call as S10)
```

## §3 Decision

- **D1** (Alex, 2026-10-31): "NO 1571 on the C128 as an emulation." (translated) Only real drives on the port get fast serial; the
  emulated drive A stays a 1541.
- **D8 An emulated 1571 after all (revises D1).** #251 (2026-12-05, reporter 0x444454: the emulated drive "abnormally slow, definitely not 1571 speed",
  1571 wanted as the default). Measured: our drive is a real 1541's speed by its code, a real 1571's burst is about 5.5 times faster (VICE x128); the
  1571 cost 20 LUT for both drive instances when it was removed (T103 §5, 2026-10-17, runs 881 -> 882). Alex, 2026-12-05: "Was kostet sie ? Irgendwo
  hatten wir das und es waren nur ein paar Zeilen." / "Ah Jo. Dann aber probieren wir es via bauen." (translated: "What does it cost? We had that
  somewhere and it was only a few lines." / "Ah yes. Then let's try it by building.") Built: the 1571 bundle of Gideon's `mm_drive_cpu` back (decode,
  VIA1 port A, fast serial, side, 2 MHz) in a copy of the drive files of the C128's own (the c64u core keeps its files and its build key), the GCR floppy's
  side input, drive A's SRQ and fast-serial data into `iec_bus_c128.v` (D4 had none), the drive type 1571, a 1571 ROM row (the user's file, never in the
  repo) and .d71 mounting in the C128's application. Default: 1571 when its ROM is in the core folder, else 1541; a .d81 switches drive A to the
  1581 (the coordinator's choice, 2026-12-05: no drive-type row, the type follows the ROM and the mounted image). If the core does not route or misses timing at 99.6 % slices, that is reported to Alex before anything is cut.
  **Decision 2 (coordinator, 2026-12-06): JiffyDOS wins over 1571.rom.** With the ROM set JiffyDOS (T185) and a JiffyDOS 1541 ROM selected, drive A is the 1541 with the JiffyDOS ROM, whatever 1571.rom is in the folder; with Standard it is the 1571 when its ROM is there, else the 1541; switching the ROM set moves drive A both ways at once. "Set as 1541 ROM" and the JiffyDOS pick take effect through that rule, and the console line (`[c128] drive A runs the ...`) and the answer say what runs. While the 1541 is pinned a .d71 / .g71 is refused with that reason.
- **D2** (Alex, 2026-10-31): "I have no drives in hardware. The testers have to test that, and we may need dumps/logs." (translated)
  Proof on the board comes from the testers (T122, T166 checklists). The core therefore records what happened on the bus: a trace of
  ATN / CLK / DATA / SRQ edges with timestamps and the FSDIR state, written by the core app into the bug report file (T162), so a
  tester's failed load can be read here without the drive.

The design below was chosen while building (agent, 2026-11-23); Alex's decisions are D1 and D2 only.

- **D3 Wiring.** The equations of the MEGA65 C128 core (`fpga64_sid_iec.vhd:1189-1202`, PROVENANCE.md) in `cores/c128/c128_iecfs.v`: FSDIR ($D505 bit 3, the MMU's `fsdiro`, now an output of
  `c128_map` and the arbiter) = 1: CIA 1's CNT drives SRQ, its SP pulls DATA; FSDIR = 0 in C128 mode: the bus's SRQ is CIA 1's CNT, the bus's DATA its SP; FLAG of CIA 1 also sees SRQ. `c64_top_c128.v`
  ties them (`cia1_*`); CIA 2 stays as it was (user port). Polarity of the core's bus (1 = released) is kept.
- **D4 The line on the port (revised by D8: drive A pulls and hears SRQ).** `cores/c128/iec_bus_c128.v` is a copy of `iec_bus_c64u.v` with SRQ (in and out); drive A has no SRQ. `IEC_SRQ_O = 1` pulls low like the other `_O`; `IEC_SRQ_I = 1` while low.
  The ball K14 is constrained in `cores/c128/mono/iec_srq_pins.xdc` (the host's `pins.xdc` is not touched). `layer2_c128.v` gets the two ports beyond the contract's 247: the flat build has no partition, so
  the core's descriptor says so (`layer2_extra` in `cores/c128/mono/core.toml`, a field of `tools/core_toml.py`), and `tools/contract_ports.py` checks that the 247 are unchanged and the extra ones are exactly those named. Alex, 2026-11-23, asked whether this is right or the contract itself should
  grow (a new version, every .cor rebuilt, tie-offs in the partial cores), chose "layer2_extra ok": the field holds for large cores only;
  the contract stays at its version and its 247 ports.
- **D5 The trace.** `cores/c128/c128_iectrace.v`: a ring of 1024 events of 32 bits (one RAMB36), written in `sys_clk`: [31:16] ticks since the event before (saturating), [9] C128 mode, [8] FSDIR,
  [7:4] the board port's lines, [3:0] the bus as the core hears it. Every change of ATN, CLK, FSDIR or the mode is an event; DATA and SRQ changes too, except while SRQ moves (changed less than 256 ticks = 8 us ago, a burst): the
  first edge and the state after the quiet are events. Counters of every edge of the four lines (32 bit) count what the ring leaves out. Without that rule one 20 KB burst would overwrite the ring many times
  over; with it the ring holds the last about 1000 slow events or the last 250 bytes' handshakes, which is where a hang shows. Registers: a page of its own at `cw_addr` 0xF000 (page F of the core window), in `cpu_clk`,
  read after a snapshot (a toggle handshake) so the 32-bit values do not tear; text of record: the header of `c128_iectrace.v`.
- **D6 The application.** Generic, no core data (T192 D24): `coreapp/src/iectrace.{h,cc}` is called by `corereport.cc` when the descriptor has the capability "iec_trace" (declared only by a core whose gateware has the page; the C128 does, in its existing `caps[]` line) **and** the page answers the ID "IECT" at
  0xF000; it prints the newest 96 events (about 4 KB of the 28 KB report). `tools/check_d24.py` is green; `coreapp/cores/c128.cc` only gains the name in `caps[]`. Another core can offer the same page.
- **D7 Time base.** The ticks are the core's `sys_clk`; the page reports it (`TICK_HZ`: 31,527,778 PAL, 32,727,273 NTSC from the System Mode - the nominal values, the NTSC value is the VIC's clock from `vicii_c128.v`, not measured).

- **D9 (Alex, 2026-12-06, translated: "how do I see which drive the emulation is running? That would be an info for the F1 Home
  screen").** F1 Home names the type the drive runs (1541 / 1571 / 1581); generic, read from the drive module (T192 D24). Where, Alex
  2026-12-06 on the first build's picture (the type behind the file name in the Drive A row; translated): "I would simply write beside the
  machine which other hardware it is" - a chip beside the machine's chip in the session panel, the drive row is the file name alone again.
- **D10 (Alex, 2026-12-06, translated: "don't we have JiffyDOS for the 1570/71? Look into the ROM folder on my desktop").** There is
  one (JiffyDOS 1571, the 310654 replacement, 32 KiB). The ROM set JiffyDOS runs drive 8 as the 1571 with `jiffydos_1571.bin` when the
  core's ROM folder has it; without it D8's rule stays (the 1541 with the JiffyDOS 1541 ROM). Revises D8's "JiffyDOS pins the 1541".
  The ROM goes onto the board by hand, never into a repository.
- **D11 (Alex, 2026-12-06, translated: "Which decision? That belongs in the SDK anyway, it makes sense for other machines too").** The chip of
  D9 is an SDK contract, not a C128 feature: every state named `hw.*` that has a value is shown as a chip beside the machine's chip on F1 Home,
  in registration order (`MenuCtl::hw_tags`); a library names the hardware it emulates there (the drive library: `hw.drive_a` = "1541" /
  "1571" / "1581"; later e.g. an REU or an accelerator). SDK `api.md` 6.3, `docs/dev/core-app-guide.md` §3. The drive library's one line in
  `coreapp/cores/cbm1541.cc` is a D24 ledger exception on this decision.
- **D12 (Alex, 2026-12-07, translated: "So known issue, and open an issue as a bug for 0.3.1").** F1's last symptom (a `.d71` after a
  `.d64` lists its directory only after a reset and a reload of the ROMs, board 12-07) ships in 0.3.0 as a known issue (release notes:
  reset after changing a `.d64` for a `.d71`). The fix is planned for 0.3.1: issue #278 (labels bug, core, 0.3.1).
- **D13 (Alex, 2026-12-10): the drive reset of F1's fix goes into every Commodore core with a drive, one line in each core's own app.**
  F1's cause (§5, 2026-12-10): a reset from the menu does not reach a drive left in a program's own code, because the drive is frozen
  while the menu holds the machine. VC-20, C264 and C64 SuperCPU have the same hold and freeze. Asked: (A) one call of
  `CbmDrive::machine_reset()` in each core's own app (`cores/<id>/app/lib`), as in the C128; (B) one generic `drive.*` operation called
  by the menu's reset, which grows `coreapp/cores/cbm1541.cc` and needs a D24 ledger line. Alex: "A ja".
- **F1 (board 2026-12-06, Alex, `c128_1205.cor`):** Ultima IV Gold (.d71) does not even list its directory on the emulated 1571.
- **F2 (board 2026-12-06, Alex; #251, 0x444454: "abnormally slow ... definitely not 1571 speed"):** Rogue-C128 loads for more than
  five minutes with the ROM set Standard (the 1571). Expected: burst speed (S4, S9).

- **F3 (board 2026-12-06, Alex, integration `c128.cor` of run 47672158137; System Mode PAL, Picture shown 80 columns):** "Keep this picture?" (`1920 x 1080, 59.8 Hz`, "In 1 s 1920 x 1080, 50.1 Hz comes") at every start and every reset; Alex: "This comes at every reset and restart. Also wrong."
  - Cause (read in the code, reproduced in `test_c128.cc`): the C128 has a frame buffer, so `picture_extend` gives it no VIC scale (`g_vic_scale` false) and `g_msys`, the family of the Picture list, comes from the host's hand-over (`run.cc` -> `picture_env_read` -> `picture_extend`, `picture_start`); with the host at 60 Hz that is the 60 Hz family although drive A and the System Mode run 50 Hz. `picture_start` then keeps the running 50 Hz row when the gateware does not take the 60 Hz request. The settings apply of the start (`boot_apply_settings` -> `regset_apply`, in the descriptor's order: `c128.set_sysmode`, then the Picture item `picture.apply` -> `picture_apply`) calls `picture_set_system(PAL)`, which returned early (`now_sys == sys`) before it set `g_msys`; `picture_apply` then resolved the stored Picture value in `g_msys` = 60 Hz, `p.sys != nsys` with the gateware present, `apply_mode(60 Hz)` came up, and the Q7 question ran. The same apply runs at every cold reset and restart, and `g_msys` stayed wrong for good, so it asked every time.
  - Fix (`coreapp/src/picture.cc` `picture_set_system`): `g_msys` is set (and the list marked changed) before the early return, as the comment of `Video::set_machine_sys` (T194) always said the family is. Generic: every core whose System / region / rate setting calls `picture_set_system` (T259 D34: C128, NES, SNES, PET, ...) and has a frame buffer had the same path; the VIC-path cores (`g_vic_scale`) take their family from the gateware's row at `picture_start` and were not hit.
  - Test (`test_c128.cc`, the block "T170 F3"): the application's own path (`picture_extend` with the 60 Hz hand-over, `picture_start`, `boot_start`, `boot_cold_reset`, `boot_warm_reset`, `boot_restart`) on a model of the gateware, System Mode PAL, three starts (gateware 50 Hz, 60 Hz, and one that does not take the picture's first request): no question, family PAL after each; `picture_apply` of 720p still asks. Before the fix: 7 checks failed (question at the start and at every reset); after: `CA_GROUP=c128`, `test_c128: 7613 checks, 0 failed`.
- **F4 (board 2026-12-06, Alex):** F5 has no row "JiffyDOS 1571 ROM": D10 added the `[[rom]]` "JiffyDOS 1571 drive" (by file name from the roms folder) and `c128.put_drive_rom_jiffy1571`, not the file row of T185 D4 that the 1541 and 1581 have.
  - Built: `[[core_setting]]` "JiffyDOS 1571 ROM" (file, `when = "reset"`, `apply = "c128.use_jiffy_1571"`) between the 1541 and 1581 rows (`desc.toml`, `c128.cc` settings table, count 15), the operation `c128.use_jiffy_1571` (32768 bytes, checked like the other kit files, kept at once in `d1571` as the JiffyDOS ROM through the same function as the put, so the pin `want_1541` follows; clearing the row takes that ROM away, a `jiffydos_1571.bin` of the roms folder stays) and the file action "Use as JiffyDOS 1571 ROM" for `.bin` and `.rom` (`desc.toml`, `c128.cc`). Goldens `menu_c128.txt`, `ids_c128.txt`, `keywalk_c128.txt` regenerated (`UPDATE_GOLDEN=1`).
  - Test (`test_c128.cc`, block "T170 F4", beside S7): the row picks the file; ROM set JiffyDOS: drive A = 1571 with that ROM (also with a JiffyDOS 1541 ROM selected), Standard: the 1571 with its stock ROM; a 16384-byte file is refused and changes nothing; clearing the row brings the 1541 back. `CA_GROUP=c128`: all 12 units PASS (`test_c128: 7613 checks, 0 failed`, descgen 4196 fields, 0 failed).
  - Review fixes (2026-12-06): B1 the row survived no restart (`regset_apply_setting` skips file rows, `load_kits` skipped the 1571): `load_1571_row` (`c128.cc`) reads the row at every ROM set, also under Standard (there a JiffyDOS-only 1571 pins the 1541 as before the restart), before `apply_drives`. S1 the folder's `jiffydos_1571.bin` is kept apart (`folder1571`), clearing the row (or a later put from the roms folder, `jf1571_kit`) gives it back. S2 a refused file restores the row's previous text and leaves `jf1571_kit` and the drive as they were. S3 `test_picture.cc` `set_system_same_family`. S4 the comment above `use_kit` and the 1571 reply ("drive A runs it while the ROM set is JiffyDOS"; the sibling rows' "used from the next start" is true for them). UX: the browser's actions are ordered C128, C64, 1541, 1571, 1581 as the F5 rows (goldens `menu_c128.txt`).
  - Test additions: block "T170 F4": restart on the stored .cfg (JiffyDOS: 1571 with the row's ROM; Standard with 1571.rom: the stock 1571; Standard without: the 1541), folder file back on clear, refused file keeps the row value.
  - Not checked: the board, the F5 picture (`ux-review` runs after this change: one more row in the list).

## §4 Out

- An emulated 1571 (D1): revised by D8 (2026-12-05).
- A clear of the trace by the application (the register exists for benches and JTAG; the report only reads).
- The trace of drive A's internal bus (it is inside the core; the trace is of the lines at the core's edge, including drive A's pulls, as the C128 hears them).
- CIA 2's SP / CNT (user port: not on the board).
- A separate 1581 proof: a real 1581 uses the same wiring (burst), but only the 1541 and 1571 are in §2.
- A negative control (SRQ cut): not a flash or persistence operation (see §2).

## §5 Built

- **2026-11-23, branch `t170-c128-iec` (agent; nothing pushed, no Vivado run, no board).**
  - Gateware: `c128_iecfs.v`, `iec_bus_c128.v`, `c128_iectrace.v`; `c128_map.v` / `c64_bus_arbiter_c128.v` export FSDIR; `c64_top_c128.v` / `c64_core_c128.v` carry SRQ and FSDIR; `layer2_c128.v`
    (ports, bus, page F); `mono/top.v` (port `IEC_SRQ_I`, `IEC_SRQ_O` from the core, off with `core_decouple`), `mono/iec_srq_pins.xdc`, `mono/top.v.diff` regenerated (it was one line stale); `core_sources.tcl`.
  - Application: `coreapp/src/iectrace.{h,cc}`, `corereport.cc` (the section before "Heap"), the RISC-V Makefile.
  - Tests: `cores/c128/sim/tb_iec.v` (iverilog, **PASS, 38 checks, run here once**), `tb_iec_cia.sv` (Verilator: **written and linted, not run here** - first run is the coordinator's, `sh cores/c128/sim/run_iec_cia.sh`; if a check fails, look at
    the bench's timing first), `tests/coreapp/test_iectrace.cc` (24 checks, PASS) and a block in `test_corereport.cc` (94 checks, PASS). Both benches are in `ci/sims.txt`, `sims.deps`, `sims.lane`.
  - Checks green: `tools/check_todo.py`, `check_d24.py`, `check_c128_tree.py` (and its selftest), `core_toml.py --check`, `contract_ports.py --check` (c128: 247 ports, 2 extra), `ci/orchestrate.py check`; `iverilog -g2012` and `verilator --lint-only` on the changed files, and a scan for any declaration after its first use (review fix 2026-11-23: yosys had accepted a forward use of `it_rdata` / `it_ack` as an implicit net; declared above their use now).
  - Bug found by the bench while building: the trace tap of the port's lines had SRQ and ATN swapped; fixed (`iec_bus_c128.v`).
- **Cost estimate (no Vivado; the last numbers are T164 §5 WP18: 27,670 LUT = 84.9 % in run 1079, about 27,900 LUT = 85.6 % and 61 of 75 RAMB36 estimated since, WNS -0.095 in run 1142).**
  `c128_iectrace`: about 350 LUT (four 32-bit edge counters about 130, the register read mux about 70, event logic and the 16-bit delta about 60, snapshot control and CDC about 40, the rest glue), about 480 FF
  (counters 128, snapshot 170, the rest), **1 RAMB36** (1024 x 32), 0 DSP. `iec_bus_c128` +8 LUT, +14 FF; `c128_iecfs` about 6 LUT; routing of FSDIR and SRQ about 10 LUT. **Total about 380 LUT (+1.2 % of the 32,600), about 500 FF, 1 RAMB36.**
  Next to T257 (the estimate in the research report: 60-100 LUT, about 10 FF, no new BRAM tile): about 28,400 LUT = 87 %. RAMB36: the last build stood at 72.5 of 75, so the ring makes it **73.5 of 75** (the estimate of 61 above is out of date). It fits by these numbers; it is not a placement
  guarantee - the C128 was red on WNS in run 1142 with this density, and Vivado decides. If it does not close: drop the 32-bit counters to 16 bit (about -100 LUT, -64 FF), then the snapshot of the DATA counter.
- **Room (Alex, 2026-11-23, T257 D10, D11).** T257 alone missed timing on the C128 (WNS -0.224 ns, a host path, Slice 99.4 %). Asked what gives way, Alex chose to make room so that T257 and T170 stay whole: the cartridge emulation and the tape streamer leave the C128 build (about 1,490 LUT and 1 RAMB36 by the last report); a real cartridge in the port and the external datasette stay. T170 is built on top of that branch.
- **Risks to look at in the first Vivado run and the first board run:**
  - `IEC_SRQ_I` is a new input (K14, LVCMOS33): its idle level on the board with no drive is not known from the boundary scan. `iec_srq_pins.xdc` sets PULLDOWN, so a released line reads as idle (`_I` = 1 means the line is low). A line stuck low means no FLAG edge and no CNT clock - and it also blocks tape input: CIA 1 FLAG = `srq_bus & srq_out & tape_read` (`c128_iecfs.v:26`), so a stuck-low SRQ holds FLAG low and the tape signal never reaches it.
  - (Closed 2026-11-23) The report no longer probes page F on every core with "iec": it reads it only for a core that declares the capability "iec_trace" (`corereport.cc`), which only the C128 does. No other core's window is read at 0xF000.
  - The trace has not been seen with a drive. Whether the burst rule (8 us) fits a real 1571's bit clock is a guess from the protocol: the counters are right either way; only the ring's content changes.
- **D7 decision (coordinator, 2026-11-23): the time base stays the nominal tick rate** (31,527,778 PAL, 32,727,273 NTSC). The trace serves to read a tester's failed load; the NTSC clock's error of about 48 ppm moves an 8 us burst edge by less than a nanosecond, so the real MMCM value is not measured.
- **Port onto main (2026-11-28, branch `c128-port`, after T257).** The gateware, the benches, `ci/sims.*`, `PROVENANCE.md` and `mono/` are the bytes of `c128-integ` at `182c2ef74`
  (none of these files changed on main since it was cut), except `c128_iectrace.v`: its page is the TOML A block `iectrace` (`cores/c128/app/gateware.toml`, 0x101AF000-0x101AF037) and
  its decode uses the generated `R_IECTRACE_*` (T264 P2; `tools/toml_a_gen.py convert c128` replaced the 42 literals, the offsets are the same). The application moved with the C128's app
  (T239.3 D61): the capability `iec_trace` is in `caps[]` of `cores/c128/app/lib/c128.cc` and in `caps` of `cores/c128/app/desc.toml` (`c128_descgen` compares them); `iectrace.{h,cc}`
  are base code in `coreapp/src`, in the board's Makefile beside `corereport.cc` and in every unit that builds `corereport.cc` (`tests/coreapp/run.sh`, the amiga's and the apple2's
  `units.sh`); `test_iectrace.cc` is a shared unit; the C128 check of `test_c128.cc` is in `cores/c128/app/tests/test_c128.cc`. `tools/core_toml.py`, `contract_ports.py`,
  `test_cfw_core.py` as on `c128-integ`. Proof (Mac, once): `run_iec.sh` `PASS tb_iec` (39 checks), `run_iec_cia.sh` `PASS tb_iec_cia` (7 checks; its first run, it was only linted
  before), units `iectrace`, `corereport`, `amiga_corereport`, `apple2_corereport`, `c128` (and the rest of the C128 group): PASS; `tools/toml_a_gen.py check c128`,
  `tools/toml_a_list.py check c128`, `contract_ports.py --check` (c128: 247 ports, 2 extra), `core_toml.py --check`, `test_cfw_core.py`: green.
- **Open:** the machine bench `c128_machine iec c64mode boot` (builder), the Vivado run, the testers' board steps S1-S3 with a real 1541 and 1571 (D2), the checklist lines in T122 / T166.
- **D8, gateware, 2026-12-05 (branch `t170-c128-1571`, agent; no Vivado run, no board).**
  - `cores/c128/drive/`: `mm_drive_cpu.vhd`, `drive_registers.vhd`, `mm_drive.vhd` are copies of the `cores/c64u/gideon/` files with Gideon's 1571 back (the reverse of commit `18e44da6e`: the three files
    are byte for byte the state before it, checked with `cmp`); `c128_drive_l2.vhd` is the entity `c64u_drive_l2` with the ports `iec_srq_i` / `iec_srq_o` (mm_drive's `fast_clk_i` / `fast_clk_o`).
    `core_sources.tcl` and `mono/build_mono.tcl` read them in place of the c64u files; `layer2_c128.v` instantiates `c128_drive_l2` (four small hunks); `app/gateware.toml` and
    `app/rtl_check_sources.tcl` name it. `cores/c64u/` is untouched (git diff), so its build key and every other core's stay.
  - `iec_bus_c128.v`: drive A pulls SRQ (the CIA's CNT) and hears it, open collector like the other lines; the port gets the drive's SRQ pull too; a real drive's SRQ on the port reaches drive A.
  - Proof: `sh cores/c128/sim/run_iec.sh` (tb_iec, the drive SRQ checks added) PASS; `sh cores/c128/sim/run_drive1571.sh` (new bench `c128_drive1571`, ghdl on the builder, image trx64-sim-env:5, run once): `c128_drive_l2`
    elaborates; the drive type register takes 1 and reads 1 (and 2 / 0 as before); a test program on the drive's 6502 (`mk_rom1571.py`: 70 bytes, not a ROM) shows side 1 / side 0 following VIA 1 port A bit 2,
    the same delay loop at 1,293 us (1 MHz) and 650 us with PA5 (2 MHz: ratio 1.99), a byte sent from the CIA's serial register as eight CNT rising edges on `fast_clk_o` with 0xA5 on `data_o` (MSB first), and a byte
    received (0x5A on `data_i`, eight edges on `fast_clk_i`) in the CIA's serial register: PASS tb_drive1571.
  - Not run: a LOAD with a real 1571 ROM (the private side repository holds no 1571 ROM: its `roms/` has the 1541-II and the C128/PET/Atari parts); the load times are the board's (Alex). No Vivado run.
- **D8, application, 2026-12-05 (same branch), first part: the 1571 as a drive type, single sided.**
  - `app/lib/cbm1541/d1541_drive.{h,cc}`: `attach` probes the drive type register with a 1 (`can_1571()`: reads back 1 only on the C128's gateware; the c64u copy keeps bit 0 at 0, so every other core
    probes false and behaves as before); `put_rom(DT_1571)` is taken when the gateware can be a 1571 (kept nowhere otherwise); the 1571 takes over from the 1541 as soon as its ROM is there (the default of D8),
    not from a 1581 that has its disk in; a .d64 or .g64 mounts into the 1571 when the drive has one (single sided: the 1571 reads it in its 1541 mode), a .d81 switches to the 1581 and the next .d64 back.
    `coreapp/cores/cbm1541.cc`: the operation `drive.put_rom1571`. C128: `desc.toml` and `c128.cc` the `[[rom]]` row "1571 drive" (`1571.rom`, `1571.bin`, `dos1571.rom`, `dos1571`, `dos1571-318047-02.bin`,
    `dos1571-310654-05.bin` (VICE's name, T289), `1571.310654-05.bin` (#251), `dos1571-310654-03.bin`; 32 KiB; not shared), the operation `c128.put_drive_rom1571` (no JiffyDOS choice); `host/app/lib/romreq_table.inc` the row for the host's maintenance page.
  - Units: `test_cbm1541` (VIC-20 group; the 1571 block: a model with `has1571` takes the ROM, becomes a 1571, a .d64 mount keeps it, a later 1541 ROM does not take it back; the c64u-like model and a 1541-only model
    keep 1541), `drive_model.h` (`has1571`). `CA_GROUP=c128`: 13 units PASS; `CA_GROUP=vc20`: PASS (cbm1541, cbm1541_wd among them); `CA_GROUP=c64scpu`: PASS.
- **D8, application, 2026-12-05 (same branch), second part: both sides, .d71 and .g71.**
  - `d1541_gcr.{h,cc}`: `GcrImage(mem, phys, two_sided)` holds `tracks[168]` (side `i / 84`, half track `i % 84`; the parameter RAM element is `gcr_elem(i)` = side * 128 + half track) in `GCR_MAXSIZE2` bytes (`GCR_MAXTRACKLEN` x 160 + the
    168 entry tables); `load` takes `GCR-1571` only when two sided (a drive of one side says "single sided 1541" as before), `build_g64(..., g71)` writes the 168 entry header, `to_bin(bin, d71)` decodes both sides.
    `BinImage` knows 70 tracks (`D71_BUF_SIZE` 351,062, the buffer grows once a .d71 is asked for, `ensure`): `d64_geom.h` has `d71_sectors`, `d71_region`, `d71_sectors_before` (side 1 = tracks 36 .. 70 with the zones of 1 .. 35);
    `from_bin` numbers side 1 headers 36 .. 70; `logical_of(i)` says which track of the file a GcrImage track is (a .d71 has no side 0 track 36 on); `format71` / `d71_blank`: BAM 18/0 (byte 3 = $80, free counts of 36 .. 70 at $DD), bitmaps 53/0, track 53 marked used.
  - `d1541_drive.{h,cc}`: the track memory is `GCR_MAXSIZE2` where the gateware can be a 1571 (the other cores allocate what they did); `set_params` writes elements 0 .. 83 and 128 .. 211; the dirty flags of side 1 are `DR_DIRTY + 64 + track` (`DR_DIRTY_SIDE`):
    `insert_disk_regs` clears and `write_back_tracks` reads both sides; "the head is still writing this track" compares the side register as well (`DR_SIDE`); `failed_tr_[2]` (a bit per track and side), `store_track(side, tr)`, `settle`; `mount` takes `.d71` / `.g71`
    only where `can_1571()` (need = 1571, "No ROM for the 1571" without it; a .d64 file of a .d71's size is refused with a sentence; a drive of one side keeps its old refusals, `.d71` is "no disk image" there); `save` and `create` take d71 / g71 (a .d64 / .g64 saved from a two sided disk says side 1 is not in it); a .d64 or .g64
    in the 1571 leaves side 1 on the empty track.
  - `d1541_fs.{h,cc}`: `DiskReader(f, d81, d71)` reads 70 tracks, `disk_split` takes `.d71` (the directory stays 18/1; a file may lie on side 1). `coreapp/cores/cbm1541.cc`: the enums of save and create take d71 / g71 (the index is the `DiskFormat`), the states `drive.suggest.d71`, `g71`, `save_d71`, `save_g71`.
    C128 (`desc.toml` and `c128.cc`, `c128_descgen` PASS): file types `.d71` (the .d64's actions, browse and Mount & Run) and `.g71`, tasks Create blank D71 / G71 and Save Disk as D71 / G71, the media list with five types. The pieces are in the C128's application
    (`check_d24` clean, the library's descriptor header unchanged).
  - Units (Mac, once, `nice -n 15`): `test_cbm1541` (the .d71 block: blank BAM, both sides' tracks 1, 5, 18, 35, 36, 40, 53, 70 in the parameter RAM and decoding to the image, a write on side 1 and on side 0 reach the right track of the file, busy
    on the other side does not hold a track while busy on the same side does, a write beyond track 35 on side 0 is told, save as .d71 / .g71 / .d64, the .g71 loads again with both sides and is refused by a drive of one side, mount of a .g71 and a write on side 1 back into it, create .d71 / .g71, a .d71 with error bytes, the wrong sizes; the c64u-like model keeps refusing .d71, .g71 and a .d71-sized .d64),
    `d1541_fs` (a .d71 whose second file lies on side 1: directory, size, bytes, the folder of the browser, `disk_split`), `c128_desc` (the T206 walk sees five image types), goldens `menu_c128.txt` and `keywalk_c128.txt` regenerated for the new rows. Result lines (`tests/coreapp/run.sh`, once): `CA_GROUP=c128` 19 test programs passed; `vc20` 17 test programs passed, 12 controls failed as they must (the two controls on `failed_tr_` and the busy test follow the side now, `cores/vc20/app/tests/units.sh`); `c64scpu` 18 passed; `shared` 65 passed, 64 controls; `cross` 7 passed, 8 controls; `c128_romreq` (the generated `romreq_table.inc` compare) PASS; `check_d24.py`, `check_todo.py` clean.
  - Not checked: the board (heap for 1.26 MB of track memory in the C128's app, the load times of S6, real 1571 disks), Vivado, a 1571 ROM in any test (the model is not the drive's CPU).


- **2026-12-06, branch `c128-1205` (review fixes, agent; no Vivado, no board).**
  - JiffyDOS vs 1571 (D8 decision 2): `CbmDrive::set_prefer_1541`, `type_name`; `put_rom` makes the 1541 active over the 1571 while it is pinned and the 1571 does not take over; `mount` takes the 1541 for a .d64 / .g64 then. The C128's `apply_drives`, "Set as 1541 ROM" and the ROM put pin the 1541 when the ROM set is JiffyDOS and a JiffyDOS 1541 ROM is there (a .d71 in the drive blocks the switch to the 1541: "Eject the .d71 or .g71 first").
  - Side 1 of a one-sided image in the 1571: `add_blank_tracks` gives side 1 its own blank whole tracks (40, as side 0) whenever the image has room for both sides; a write there is kept in memory, the disk is unsaved (`side1_mem_`), a save as .d64 / .g64 says "side 1 is not in it", a save as .d71 / .g71 keeps both tracks. Memory: the track memory is one allocation of `GCR_MAXSIZE2` = 1,271,852 bytes (+ the empty track 7,692, + the 1581's buffer) where the gateware can be a 1571, made in `attach` before and after this change; the blank tracks of one side are 283,254 bytes (17 x 7,692 + 7 x 7,142 + 6 x 6,666 + 10 x 6,250), so side 1's blanks lie inside that buffer (a track that does not fit stays on the empty one) and the C128's heap (0x7A0000 = 7,995,392 bytes) takes no more than before.
  - The 1581 now also reaches SRQ (its CIA's CNT, `mm_drive_cpu.vhd:558`), so a 1581 in C128 mode can use burst; no bench covers it (board step).
  - Units (Mac, once): `test_c128` (JiffyDOS set -> 1541 JiffyDOS, Standard -> 1571, back and forth, "Set as 1541 ROM" both ways, `dm.has1571`), `test_cbm1541` (the side-1 block above).

- **D9/D10 (2026-12-06, on `t170-home-jiffy`, agent; no Vivado, no board).**
  - D9, D11: the state `hw.drive_a` (`coreapp/cores/cbm1541.cc`, `CbmDrive::type_name()`: "1541", "1571", "1581"; none while no ROM made the drive one). `MenuCtl::hw_tags` (`menuctl.cc`) lists the values of all states `hw.*` in registration order (generic, no core named); `ui_home` (`ui.cc`) draws one chip per value beside the machine's chip, and the Home head's signature includes them so a change redraws. First build: the tag behind the file name in the Drive A row (`alpha.d64  |  1541`); moved beside the machine at Alex's word (D9), made an SDK contract (D11).
  - D10: `[[rom]]` "JiffyDOS 1571 drive" (`jiffydos_1571.bin` and three more names, optional, 32768 bytes; `desc.toml`, `c128.cc` `roms[11]`, `host/app/lib/romreq_table.inc`), operation `c128.put_drive_rom_jiffy1571`. The C128 keeps both 1571 ROMs in `DriveRomPick d1571` (stock `1571.rom`, JiffyDOS) like the 1541's; `want_1541`: the ROM set JiffyDOS pins the 1541 only with a JiffyDOS 1541 ROM and no JiffyDOS 1571 ROM. Revises D8's "JiffyDOS pins the 1541".
  - Units (Mac, once): `CA_GROUP=c128` 19 programs PASS (`test_c128`: S7 loop with and without the file, Standard and JiffyDOS, .d64 / .d71 / .d81 mounted under each, the put by hand; S6: the state and the Home chip 1541 / 1571 / 1581); `CA_GROUP=shared` 65 programs PASS, `cross` 7 programs PASS, host suite (`tests/hostapp/run.sh`, ROM rows 11) rc 0 PASS (agent, once). After the review (coordinator, Mac): `test_c128: 7530 checks, 0 failed`.
  - UX look (2026-12-06, emulator, `tests/ui/features_cores/t170_c128_drive_chip.feature`, 480p/720p/1080p, pictures saved by the feature as `t170-c128-home-{empty,mounted,long-name}` per mode, copied to the session as `t170-c128-chip-{480p,720p,1080p}-{empty,mounted,long-name}.png`): chip `1541` beside `C128` on one line, no overlap, Drive A row name only, 480p long name cut in the middle. ux-specialist: PASS; finding fixed: `home_signature` now hashes the hw chips (a drive type change redraws the chip). Open for Alex: chip colour (cyan now, the reviewer proposes the machine chip's violet); only the 1541 was shot.
  - Alex, 2026-12-06, on the 480p picture with a disk in (cyan `1541` chip beside `C128`): "Oh das ist gut ... !" (translated: "oh, that is
    good"). The chip stays as shown, cyan; the reviewer's violet proposal is not taken.
  - Review (2026-12-06, one agent) and fixes (coordinator): (1) ROM set Standard with only the JiffyDOS 1571 file (no `1571.rom`) left the JiffyDOS
    ROM running in the 1571; `want_1541` (`c128.cc`) now pins the 1541 under Standard when the 1571 has a JiffyDOS ROM and no stock one (D8), a new
    unit case checks both ROM sets in both start orders (the 1571 with the JiffyDOS ROM, the 1541 with the stock ROM). (2) The put-by-hand step now
    checks the result (a .d64 in, the put, then the 1571 with that ROM). (3) `apply_drives` returns the 1571's refusal too. (4) Stale comments in
    `c128.cc`, `drive_rom_pick.h`, `desc.toml` corrected. The ledger line is in (D11). The SDK `readme.in` gets its "What is new" line with the next
    SDK release, not here; `api.md` 6.3.2 names the limits (11 characters, 4 chips).
  - Open: board S7 (a JiffyDOS load in C128 mode with the real ROM), a 1571 chip picture needs the board or a 1571 in the emulator. The chip on other cores: the VIC-20, C64 SuperCPU and C264 apps link the same drive library, so their Home shows the drive's chip too (D11 means it); their unit groups after the review (Mac, coordinator): `CA_GROUP=vc20` 17, `c64scpu` 18, `c264` 17 programs PASS; no picture of them yet.
- **Board file (2026-12-06):** `/SD/cores/c128.cor` from integration run 47672158137 (#261 D9-D11 and #262, artifact `deliver-c128`, sha256 `d7f257f347846355...`); `/SD/cores/c128/roms/` got `1571.rom` (md5 `dae964d6...`, it was missing there, so Standard ran the 1541) and `jiffydos_1571.bin` (the 310654 replacement). Board steps open: S6 (the Home chip), S7 (JiffyDOS 1571).
- **Board file (2026-12-07 00:05):** `/SD/cores/c128.cor` = integration run 47706624761 (`b94d26fc0`: #269 F3/F4 and #270 D12), sha256 `28d753ec3fa59b9c...`, copied by FTP and read back equal. `/SD/cores/c128/roms/` holds `1571.rom` but no `jiffydos_1571.bin` (Alex removed it for the 1571 stall): under ROM set JiffyDOS drive A is the 1541. Board steps of F3 (no picture question at start/reset/restart) and F4 (the row keeps its file over a restart) open.
- **F1/F2 (2026-12-06, on `t170-drv-speed`; agent; no Vivado, no board; the cause is NOT found yet).**
  - Bench built (local only, the 1571 ROM, the C128 ROMs and the images stay outside the repository; images from the board's SD: `u4gold.d71`, `rogue_c128.d64`, `rfovdc2.d64`; ROM `c128_1205/roms/1571.rom`, md5 dae964d6...):
    - `cores/c128/sim/mk_drvdisk.{sh,cc}`: the application's own drive library (`app/lib/cbm1541`, as the C128 app links it) puts the ROM in and mounts the image against a model of the window; its DDR2 bytes and register writes are dumped (`DRV_HOT=1`: drive powered first, disk goes in later as on the board).
    - `cores/c128/sim/build_drive_v.sh`, `c128_drive_sim.vhd` (bench copy of `c128_drive_l2` with the CPU debug port): the real drive gateware as Verilog by `ghdl synth`. `tb_drive71.vh` (clock, ticks, DDR2 handshake model, register replay, `+DRVCYC`/`+DRVTRACE`).
    - `run_drive71.sh` + `tb_c128.v -DSIM_DRV71`: the whole C128 with the real KERNAL, the real drive on the bus, a typed BASIC line (`mk_drvscript.py`), `mon|` lines of the load pointer and the bus edges. About 400 s of wall time per simulated second on the builder.
    - `run_drvhost.sh` + `tb_drvhost.v`: the drive behind a model of the KERNAL's serial bus actions (standard serial, the `$FF` fast byte before ATN, a fast-serial reply over SRQ), about 70 s per simulated second.
  - Results (builder, trx64-sim-env:5, once each):
    - **S8 not reproduced.** Machine, `LOAD"$",8` then `LIST` on the 1571 with `u4gold.d71` (drive reset with the disk in, read only): the directory lists (`0 "ULTIMA IV GOLD" MV 2A` ... `441 BLOCKS FREE.`). Host model, same image: 384 bytes at 1591 B/s, also with the disk inserted into a running drive (`DRV_HOT`, read-write). So a drive that boots with a .d71 does read its directory; what is different on the board is not in these runs (the board's mount order and timing, the .cor's real DDR2 latency, a real device-number write, something of the bitstream the bench replaces).
    - **S9: the 1571 stalls, it is not slow.** Machine, `rogue_c128.d64`, 1571: the boot load runs in burst (SRQ 2700 to 4100 edges per 250 ms, the pointer moves 0x1CFC -> 0x1EEA in about 0.75 s, about 1 KB/s), then the bus goes silent from 6.0 s to the end of the run (13 s) at pointer 0x1EEA, screen stays at `BOOTING ROGUE C128...`. The same load with the 1541 (same machine, same image, the 1541 ROM) goes on: `LOADING ROGUE C128...`, about 380 B/s. A hang of this kind on the board would read as "loads for more than 5 minutes". Host model: the 1571 directory of the d64 reads at 2984 B/s over the fast serial (burst works), the 1541 baseline at 492 B/s.
    - The cause of the stall is open: nothing was found in the drive's reads of side 0 (no 2 MHz measurement was made: the cycle counter run did not finish before the builder's quiet window). Next step: `+DRVCYC` on the machine run (is the drive CPU at 2000 cycles/ms, or held back by the DDR2 latency of the model, +DDRLAT), then the burst `U0` file read (`fstload`, KERNAL `$F3A1`) in the host model, which does not exist yet.
  - **Second session (2026-12-06, same branch; builder, `~/scratch/t170`, container trx64-sim-env:5; Rogue image from a local copy, ROM = the ue2emu kit's `1571.bin`, md5 dae964d6...).** Bench additions (tb_drive71.vh, tb_c128.v): per `mon|` window the busiest drive and C128 pages and the drive's top 10 addresses (`dtop|`, `drive pages`), `+TRC_FROM/+TRC_TO=<ms>` a trace of the drive's VIA/CIA accesses (`dtr|`), the four bus lines (`bus|`) and the C128's CIA 1 accesses (`ctr|`, also ROM reads from `$DC0x`), `+CYC_FROM/+CYC_TO=<us>` every drive CPU cycle (`cyc|`), `+DUMPDRV=<ms>` the drive RAM (`drvram|`), `+IRQV` IRQ vector fetches per ms.
    - Machine, `RUN"*"` typed at 2.8 s (the C128 boot attempt of the cold start does not load Rogue; the dir's first file is LOADER, a BASIC program with `SYS 7181`): the 1571 is at 2 MHz (`dcy` 2000 per ms) from the first ATN on and the load goes on. The bus is silent for about 1.7 s after the command before the first SRQ edges; that is not a stall: the drive's job loop (ISR `$9DDE` -> `$92BA`) first waits out the motor spin-up counter (`$48`, 49 IRQs of 8.2 ms = 0.4 s), then steps the head one half-track per IRQ (T1 latch `$40`, 16384 cycles = 8.2 ms at 2 MHz; 34 half-tracks track 1 -> 18 = 0.28 s), then the header search; `$0004 = $B0` (job 4, track 18 sector 0) is pending all that time, `$0022` (current track) is written first, the steps follow (run F/G cycle traces, `cyc|` at 3252-3286 ms).
    - LOADER (`$1C01`-`$2140`, 1.1 KB) loads in burst at 4.4-4.6 s (SRQ 7200-7950 edges per 100 ms, the end address moves 0x1C45 -> 0x1E06 -> 0x1FF7 -> 0x2140, status `$40` at the end); the second load (`$1000`, the game) runs from 5.8 s at 4.0 KB/s over the first 2.6 s (0x12F8 at 6.0 s, 0x3C35 at 8.5 s; sectors of about 90 ms each: 33.6 ms bus gap + the burst), also across 0x1EEA (0x1EE0 at 6.7 s -> 0x1FDE at 6.8 s). Report lines: `mon|6700 ms|C4/C3 1000|AF/AE 1ee0|ST 00|atn 0|srq 5384|clk 337`, `mon|8500 ms|C4/C3 1000|AF/AE 3c35|ST 00|atn 0|srq 6396|clk 399`; screen at the end `LOADING ROGUE C128...`. **So this typed `RUN"*"` at 2.8 s is not the first session's stall.** The first session's screen said `BOOTING ROGUE C128...`, here the loader printed `LOADING ...`; the cause of the stall is therefore still open and depends on something that differs between the two runs (typing time, command).
  - **Hand-over (2026-12-06 evening, second session, context limit).**
    - Done: bench instrumentation (commit 6e23607df); the typed `RUN"*"` at 2.8 s loads in burst at about 4 KB/s (S9 passes for that case, see above); the first 1.7 s after a command are spin-up (0.4 s) and head stepping (one half-track per IRQ, 8.2 ms), not a stall. No gateware change made; no cause of the first session's stall found.
    - F1, newest board symptom (Alex, 2026-12-06 evening, integration `c128.cor` run 47672158137, ROM set JiffyDOS, `/SD/cores/c128/roms/` has `1571.rom` + `jiffydos_1571.bin`, so drive A should be the 1571 with the JiffyDOS 1571 ROM; Home chip value not confirmed): Ultima IV Gold `.d71`, JiffyDOS `@$` in C128 mode lists the header `ULTIMA IV GOLD` and 3 entries (122 `ULTIMA IV` PRG, 35 `SAVE GAME EDITOR` PRG, 1 `S1A` PRG), then hangs: no `BLOCKS FREE`, no READY, the machine never returns. So 18/0 and the first directory sector arrive; the read that never completes is one of: the next directory sector (link past the last entry), or the free-blocks count, which on a 1571 in double-sided mode reads the side-2 BAM (track 53). Open question: which of those. Next: run `LOAD"$",8` / JiffyDOS-less first (the bench ROM is the stock 1571; the JiffyDOS 1571 ROM is not on the builder), with `+TRC_FROM/+TRC_TO` and `+CYC_*` at the end of the directory; check in `mk_drvdisk` that a .d71 puts the second side's tracks (36-70, BAM at 53/0) at the DDR2 addresses the floppy model reads for side 1 (`c128_drive_l2`/`floppy` side input), and that the free-blocks loop reaches `$1C00` sync on side 1.
    - S9 sims still running at hand-over (builder, `~/scratch/t170/repo2/cores/c128/sim/build.drv71/run_K` and `run_L`, containers `t170_c` / `t170_d`): K = `RUN"*"` typed at 5.2 s, ends 8 s; L = typed at 6.0 s, ends 9.5 s; both with traces. Their logs are buffered in 4 KB chunks; look for `mon|` lines whose `AF/AE` stops moving with `srq 0` (a stall) and read `dtop|` and the `dtr|`/`bus|` lines of that window. Commands: `ssh builder`, `sh ~/scratch/t170/run71b.sh <tag> <ms> <type at us> 'k:RUN"*"\r' -- +MONMS=100 +TRC_FROM=.. +TRC_TO=..` inside `docker run -v ~/scratch/t170:/w -v ~/scratch/c128rom:/rom:ro -w /w/repo2 trx64-sim-env:5` (files from the container are root-owned: delete them through the container).
    - Paths: `cores/c128/sim/tb_drive71.vh`, `cores/c128/sim/tb_c128.v`; builder `~/scratch/t170/{repo,repo2,rogue,run71.sh,run71b.sh}`; local scratch (ROM copy, disassemblies) is outside the repository. Drive ROM reading aids: IRQ `$9DDE` (2 MHz handler, SDR bit skips the job loop), job loop `$92BA`, job wait `$D599`, burst send `$AB10`, burst entry `$81CE`/`$81B2`.
    - Open: (1) the first session's stall (`BOOTING ROGUE C128...`, 1EEA) is not reproduced; it differs from H in the screen text, so the typed command or the typing time differs; K/L test the time. (2) F1 as above. (3) Board-only differences (real DDR2 latency) are not in the bench.
  - Findings on the way: the C128 KERNAL sends `$FF` over the fast serial before every ATN (`$E343`); a 1571 that hears it goes to 2 MHz (`IRQ1541.SRC`) and from then replies to a plain TALK over SRQ too; a burst file load is only taken when the drive answered during ATN ($0A1C), and `LOAD"$"` never uses `U0`.
  - Changed outside the bench: nothing in `app/` or `cores/*/drive`. No change near the ROM-set / drive-type logic of `d1541_drive.cc`.
  - **Third session (2026-12-07, same branch; builder `~/scratch/t170/repo3`, container trx64-sim-env:5): F2 cause found, fix in the C128 top.**
    - Board evidence (Alex, 12-06 evening, integration `c128.cor` run 47672158137): Risen From Oblivion (`rfovdc2.d64`) does not load on the 1571 with ROM set Standard (stock 1571.rom) and with JiffyDOS: `BOOTING RFO VDC V2...`, `READY.`, typed `RUN"RISEN*"` -> `SEARCHING FOR 0:RISEN*` / `LOADING`, never returns. Baseline (Alex): with both 1571 ROM files removed (JiffyDOS set, Home chip 1541) RFO boots; so the stall is the emulated 1571's, not the C128 side's.
    - Reproduced in the bench (run R1: C128 held in reset to 2.1 s so the drive is up first, `+RESET_AT=100 +RESET_US=2000000`, RFO image, stock 1571 ROM): screen `BOOTING RFO VDC V2...` / `READY.` / `RUN"RISEN*"` / `SEARCHING FOR 0:RISEN*` / `LOADING` (the boot sector types the RUN itself; the typed line at 8 s is lost in the hung load). Report lines: `mon|6700 ms|C4/C3 1c01|AF/AE 1d07|ST 00|atn 0|srq 4016|clk 251`, then to 10.9 s `atn 0|srq 0|clk 0` with `bus atn1 clk0 data0 srq1`, the drive 86 % in its page $92 (`dtop|10900 ms|1800:18182 0037:9091 9228:9091 ...` = `$9228 LDA $1800 / CMP / BNE / EOR $37 / AND #$04 / BEQ`: waits for the C128's CLK edge) and the C128 in `f4`/`dc` (`cpu pages f4:84544 dc:14098`). Without the reset hold (C128 and drive from t = 0, run T1/T2, no typing) the same image stalls earlier, `mon|2900 ms|C4/C3 1c01|AF/AE 0000|ST 00|atn 1|srq 128|clk 49`. The stall point differs with timing (262 bytes in R1, 1,063 in S1, first bytes in T2), so it is a race, not a slow disk.
    - Where the bus stops (run T3, `+CCYC_FROM=2844500 +CCYC_TO=2845700` = every 8502 bus cycle, `+CYC_*` the drive's, `+TRC_*` bus/VIA/CIA; new `+CCYC_*`, `ctop|` in tb_c128.v): the boot's `RUN"RISEN*"` sends the file name to the drive over the fast serial (`ccy|` `dc0c W 3a`, `dc0c W 52` = ':' and 'R'; the drive reads them from its `$400C`). After the second byte (`W $DC0C <- 52` at +511.9 us) the KERNAL loop `$E5BC LDA $DC0D / AND #$08 / BEQ $E5BC` polls the SDR flag: `dc0d R 11` x7, then at +595.0 us `dc0d R 19` (SDR set), `R 19`, `R 00` in the next two cycles, then the 8502 sits 44 cycles on the same address (the VIC's badline: BA low three cycles with AEC still high, then AEC low), and when RDY is back the read completes with `dc0d R 01`: the flag the first read cleared is gone, `AND #$08` = 0, and from +638.6 us the loop `e5bc..e5c3` runs forever (`ccy|` shows it every 9 cycles to the end of the window); the drive waits in `$82CE..$82D3` / `$EA59..$EA63` for the C128's next byte. The two ends wait for each other. Cause: the CPU's repeated read cycle of a stalled read reaches CIA 1 (and 2), whose ICR read clears the flags; the read that finally completes sees none.
    - Fix: `cores/c128/c64_top_c128.v`: `cpu_rep` / `cpu_rep2` hold `cia1_cen` / `cia2_cen` off for a read while `cpu_rdy` is low and the Z80 does not own the bus (a write is not affected; `pk_g`, the turbo stage's posted access, is not affected). A DMA read (`ext_dma_cyc`, `reu_dma_active`) is not held off (review: the app's window reads the CIAs while the CPU is paused). Unlike `ext_io_sel`, which keeps pause and cartridge-wait reads off the extension I/O but lets a BA-held read through, this gate holds off every held read.
    - Fidelity (review, 2026-12-07): before the fix the CIA saw the held read in the three cycles of AEC high (`R 19`, `R 19`, `R 00`) and nothing in the 44 cycles of AEC low (the arbiter maps no I/O then). On the real bus those AEC-high repeats are on the bus too, so this is a masking fix that deliberately differs from the real machine; a gate on an AEC equivalent would not fix the hang. Why the real C128 does not lose the flag is not measured (not checked: the real 6526's ICR clear timing; the model clears one cycle late, `R 19` twice). Other reads with side effects stay open to held repeats as before: VIC `$D01E`/`$D01F`, the VDC data register (R31), SID, cartridge I/O, and the Z80's own CIA reads.
    - After the fix (run T4: C128 and drive from t = 0, RFO, stock 1571 ROM, no typing, 8 s): the autoboot's `RUN"RISEN*"` load passes the old stall and goes on at about 4 KB/s: `mon|6100 ms|... AF/AE 33cf|ST 00|atn 0|srq 7568`, `mon|7100 ms|... AF/AE 44fe|... srq 6473`, `mon|7900 ms|... AF/AE 5144|... srq 7427`, no stall to the end of the run (8 s).
    - Not yet done (hand-over, 2026-12-07): (1) no Vivado run and no board test of the fix; the pipeline's bitstream and Alex's board pass (RFO autoboot + `RUN"RISEN*"`, Rogue, `.d71` directory) are open. (2) F1 `.d71` directory hang is NOT reproduced and NOT explained. Swap bench built (`mk_drvdisk.cc` with `DRV_SWAP=<second image>`: first image mounted as on the board, then the app's own swap, with its waits `fffe`, in `drv_regs.txt` and the new tracks `drv_mem2.hex`, replayed by `tb_drive71.vh` at `+DRV71_INS_AT`). Run S3 (ENFORCER.D64 -> u4gold.d71 in the running 1571, stock ROM, swap at 5.5 s, `LOAD"$",8` typed at 3.2 s and 6.0 s, with the fix): both loads end `READY.` (first `AF/AE 1d7f ST 40` at 4.7 s, second `AF/AE 1d7f ST 40` at 7.5 s), no `?FILE NOT FOUND`; the two directories have the same length (10 entries each), so whether the second one is u4gold's is not shown: next run types `LIST` after the second load (the screen dump `scr|` then shows the lines) and compares with the image. The board's failing cases are RFO.d64 (listed, 409 BLOCKS FREE) -> u4gold.d71 swap, and JiffyDOS `@$` of a mounted .d71 stopping after entry 3 of 10 (inside the first directory sector); neither was run (JiffyDOS 1571 ROM not on the builder; the swap from a listed .d64 not done). (3) The bench commands: `sh ~/scratch/t170/run71e.sh <memdir> <tag> <ms> <type at us> <steps> -- +MONMS=100 ...` (repo3, `buildT.drv71`; an edit of a `.vh`/`.v` needs the `obj` directory removed through docker before the next run, `run_drive71.sh` builds only when it is missing). Rogue (a local copy of the image) shows no boot sector in the bench and was not re-run with the fix.
- **F2 fix built (2026-12-07):** review of the branch (one agent): the two drive benches registered as excluded (`ci/sims_excluded.txt`), DMA reads
  (`ext_dma_cyc`, `reu_dma_active`) not held off, the fidelity note above; fixed in `5f1d44170`. Pipeline run 47725711834 green: Vivado C128
  WNS +0.203 ns, 26,511 LUT (81.32 %).
- **Board file (2026-12-07):** `/SD/cores/c128.cor` from run 47725711834 (`5f1d4417`, artifact `deliver-c128`), sha256 `b10b40705d4cbf51...`,
  copied by FTP and read back equal. `/SD/cores/c128/roms/` holds `1571.rom` and no `jiffydos_1571.bin`: ROM set Standard runs the 1571 with the
  stock ROM, ROM set JiffyDOS the 1541. Board steps open: RFO autoboot and typed `RUN"RISEN*"` on the 1571 (F2), Rogue, a `.d71` directory after
  a `.d64` (F1), JiffyDOS `@$` of a `.d71` (needs `jiffydos_1571.bin` back in the folder or picked in the F5 row).
- **Board (Alex, 2026-12-07, `c128.cor` of run 47725711834, ROM set Standard, Home chips `C128` `1571`):** `u4gold.d71` in drive A,
  `LOAD"$",8` -> `SEARCHING FOR $` / `LOADING` / `READY.`, `LIST` shows the whole directory (`0 "ULTIMA IV GOLD" MV 2A`, ten files, `441 BLOCKS
  FREE.`), as the image holds. The `.d71` directory on the 1571 with the stock ROM passes (the board's `?FILE NOT FOUND` of 12-06 does not
  come); whether a `.d64` was in the drive before is not known from the photo. Open: RFO autoboot / `RUN"RISEN*"` (F2), Rogue, JiffyDOS `@$`
  of a `.d71` (`jiffydos_1571.bin` back in `/SD/cores/c128/roms/` since 2026-12-07, md5 `41c6cc52...`).
- **Board (Alex, 2026-12-07, same `c128.cor`, `u4gold.d71` in the 1571):**
  - ROM set JiffyDOS (`jiffydos_1571.bin` in the folder, drive A the 1571 with the JiffyDOS ROM): `LOAD"ULTIMA IV",8,1` loads. S7 (a JiffyDOS load in
    C128 mode with the real ROM) passes.
  - ROM set Standard (stock `1571.rom`): the directory loads and lists, then `LOAD "ULTIMA IV",8,1` (122 blocks) shows `SEARCHING FOR ULTIMA IV` /
    `LOADING` and never returns; RUN/STOP does not break it (the KERNAL's fast-serial wait loop checks no STOP key), the drive LED stays on. So
    F2 is not closed by the CIA fix: a long burst load on the stock ROM still stops. The core report taken afterwards was the host app's (the board
    had left the core), so no bus ring of the hang yet.
- **Board (Alex, 2026-12-07 evening, integration `744b9e1d`, run 47792228635, `c128.cor` sha256 `3db3f30d...`; Board Test page):**
  - D9: F1 Home shows the chip `1571`: pass. F4: ROM set JiffyDOS, the row "JiffyDOS 1571 ROM" keeps `jiffydos_1571.bin` over a restart of the
    core, Home `1571`, Ultima IV loads: pass.
  - F2 / S9: rfovdc2 loads from the 1571 with ROM set Standard (stock ROM), by autoboot and by `RUN"RISEN*"`; Rogue-C128 loads from the 1571:
    pass. The burst loads that stalled on 12-06 complete, so F2 is closed by the CIA fix (#271).
  - The Ultima IV hang of the morning (ROM set Standard, C128 mode) is not a drive fault. Alex (translated): "in C64 mode it loads!!! so it was
    the C128 mode". `ULTIMA IV` is a C64 program: its load address in `u4gold.d71` is `$0801` (read from the image, 122 blocks, so it ends
    near `$8000`). `LOAD"ULTIMA IV",8,1` in C128 mode writes it over the C128 KERNAL's work area at `$0A00-$0AFF` (the fast-serial state among
    it) while the KERNAL is still loading. Reading, not tried on a real C128. Why the JiffyDOS load of the morning got through the same
    overwrite is not read.
  - **F1, not passed:** Alex (translated): "After the 1541, loading `$` from the 1571 does not work ... it then needs a reset + reload ROMs ...
    that smells of drive motor and setup. That should happen by itself through the media change." Which ROM set and which steps, open.
- **F1 (#278), 2026-12-10, branch `t170-f1-d71` (agent; board by script, no Vivado, no RISC-V build).**
  - Board: `c128.cor` of 2026-12-08 (core application `0.3.0-dev+40707218`), `/SD/cores/c128/roms/` with `1571.rom` and `jiffydos_1571.bin`. Test disks made
    with VICE `c1541` in `/SD/C128/t170f1/`: `t170a.d64` (`"T170 D64",AA`, one PRG `HELLO64`) and `t170b.d71` (`"T170 D71",BB`, one PRG `HELLO71`). Driven over
    REST: the core started from the host's file browser (S on `/SD/cores/c128.cor`), `PUT /v1/drives/a:mount`, keys by `POST /v1/machine:input`. The 80-column
    screen cannot be read over REST; the evidence is the bug report's serial trace (SRQ edges: 16 per fast serial byte; `Now: bus ...`) and the directory the
    machine loaded, saved back with `SAVE"DIRCOPY",8`, read by FTP and listed with `petcat`.
  - Step 1, ROM set Standard (the 1571, stock ROM): `.d64` in, `LOAD"$",8`: 1648 SRQ edges. `.d71` in, `LOAD"$",8`: 1648 edges, then `SAVE"DIRCOPY",8`; the
    saved listing: `0 "T170 D71        " BB 2A` / `1  "HELLO71"  PRG` / `1327 BLOCKS FREE.` (both sides). The plain change from a `.d64` to a `.d71` passes.
  - Step 2, ROM set JiffyDOS (the 1571 with the JiffyDOS ROM): the same, saved listing `0 "T170 D71" BB 2A` / `HELLO71` / `DIRCOPY` / `1326 BLOCKS FREE.`: passes.
    The ROM set was put back to Standard; `c128.cfg` is byte for byte the file before the session.
  - Step 3, drive A in a program's own code (as a game's loader leaves it): `OPEN15,8,15,"M-W"+CHR$(0)+CHR$(5)+CHR$(4)+CHR$(120)+CHR$(76)+CHR$(1)+CHR$(5)`,
    `PRINT#15,"M-E"+CHR$(0)+CHR$(5)` (SEI, JMP $0501 at $0500). `LOAD"$",8` hangs at `SEARCHING FOR $`: `Now: bus .C.S` (ATN and DATA low), no more edges.
    - Reset from the menu (`machine.cold_reset` over REST asks; the question opens the menu, answered yes, menu closed): the C128 restarts and its boot attempt
      hangs the same way (`Now: bus .C.S`); the typed `LOAD"$",8` makes no edge. Drive A was not reset.
    - `machine.reload_roms`: drive A gets its ROM again and is reset (`CbmDrive::put_rom` -> `set_power` -> `drive_reset_regs(1)`), READY, `LOAD"$",8`: 2672 edges.
    - Reset with the menu closed (`c128.type_script`, the reset of Run Disk, with `LOAD"$",8` typed at READY) after the same hang: the directory loads. Drive A was reset.
    - So #278 is a drive left in a program's own code (12-07 evening: RFO, Rogue, and Ultima IV in C64 mode, whose loader talks to the drive as a 1541, ran before
      the `.d71`) and a reset from the menu that does not reach drive A; the media change is not the cause. "Reset + reload ROMs" works because the reload resets it.
  - Cause (read): the drive takes the machine's reset only on its own CPU clock: `cores/c64u/gideon/c1541_timing.vhd:74-78` shifts `use_c64_reset and not
    c64_reset_n` into `c64_reset_sh` only `if cpu_clock_en_i = '1'`, and `:90` resets the drive after three such clocks. That clock stands still while the menu
    holds the machine: `coreapp/src/freeze.cc:17` (`Freeze::enter` -> `stop(true)`, `coreapp/src/hw.cc:221` C64_STOP) -> `c64_stop_o` -> `drv_c64_stop`
    (`cores/c128/mono/top.v:728`) -> `cores/c128/drive/mm_drive.vhd:182-183` (`drive_stop_i <= drive_stop and stop_on_freeze`, the 16 MHz tick gated), with
    `stop_on_freeze` = bit 2 of the drive's reset register (`cores/c128/drive/drive_registers.vhd:75`), which the app sets ("Freeze drive in menu", default on,
    `app/lib/cbm1541/d1541_drive.h:135` `reset_byte`). The menu's Reset task runs its operation before the menu closes (`coreapp/src/menuctl.cc:2052`, R_CLOSE after
    the call), so `boot_cold_reset` holds and releases the machine (`coreapp/src/boot.cc:273`, the C128's hold `c128_init` -> `mode_reset`) entirely while the drive
    stands still. The hotkey reset and Run Disk run with the menu closed and reset the drive through the gateware.
  - Fix (application): `CbmDrive::machine_reset()` (`app/lib/cbm1541/d1541_drive.cc`): when the drive is attached, on and resets with the machine
    (`set_reset_with_c64`, default on), a pulse of its own reset (`drive_reset_regs(1)`: bit 0 of the reset register, synchronous to the system clock, so it works
    while the drive stands still), then the register back to `reset_byte()`. The C128's hold calls it (`cores/c128/app/lib/c128.cc` `c128_init`, after
    `mode_reset(true)`), so every reset, reload and restart of the machine resets drive A as the C128's reset line does. With the menu closed the drive now gets
    the pulse and the gateware's reset, both while the machine is held: no difference to the machine.
  - Test: `test_c128.cc`, block "T170 F1": the 1571 with a `.d64`, the menu's stop (C64_STOP), `boot_cold_reset`: a write of the drive's reset register with
    bit 0 set while the machine is held and stopped, the register back at 6, no ROM written again (a reload would reset the drive too); then the `.d71` mounts
    (`hw.drive_a` 1571, image `t.d71`); with `set_reset_with_c64(false)` no pulse. The rig records each reset register write with `in_reset` and `stopped`.
    `CA_GROUP=c128 CA_UNITS=c128` (Mac, once): `test_c128: 7663 checks, 0 failed`. `tools/check_d24.py` green, `tools/check_todo.py` ok.
  - Board script: `tests/c128_f1_board.py` (S10): makes the two disks, starts the C128 from the host (or `--running`), steps 1 and 3 with a reset from the menu,
    saves the loaded directory and lists it, returns to the host menu. Run on the unfixed core (`--running --stay`): `PASS d64 directory (1648 SRQ edges)`,
    `PASS setup: drive A runs a program's code, LOAD"$",8 hangs (16 SRQ edges, bus .C.S)`, `FAIL .d71 directory after a reset from the menu (0 SRQ edges, bus .C.S)`.
  - Open: the RISC-V build of the C128 app and the board run of `tests/c128_f1_board.py` with it (expected: every line PASS). The VIC-20, C264 and C64 SuperCPU
    holds (`vc20_init`, `c264_init`, `c64scpu_init`) are the same `mode_reset(true)` and their drives stand still in the menu the same way (read, not run:
    `drive_stop` = `drv_c64_stop` in `layer2_vc20.v:294` and `layer2_c264.v:281`; the C64 SuperCPU builds `cores/c64u/gideon/mm_drive.vhd`, whose line 182 is
    the same gate); not changed here (#278 is the C128's). Either one line each in their holds,
    or one generic call in `boot.cc` after the hold through a new `drive.*` operation, which grows `coreapp/cores/cbm1541.cc` beyond its D24 ledger value and needs
    an exception line: a decision for Alex.
- **F1 (#278), 2026-12-10, D13 "A": the call in the other three Commodore cores (agent, branch `t170-f1-d71`; no Vivado, no RISC-V build, no board).**
  Each core's hold was read first: `*_init` is `cbm_run_clear` + `c->io->mode_reset(true)`, exactly the C128's `c128_init` shape (no drive pulse of its own, no
  other hold); each wires `.drive_stop(drv_c64_stop)` into its drive (`layer2_vc20.v:294`, `layer2_c264.v:281`, `layer2_c64scpu.v:495`); the gate is `drive_stop and stop_on_freeze`
  in `vendor/gideon/fpga/1541/vhdl_source/c1541_drive.vhd:168` (VC-20, C264: `drive_l2` -> `drive_unit`) and `cores/c64u/gideon/mm_drive.vhd:182` (SuperCPU), and `stop_on_freeze` is bit 2 of the reset register the same `CbmDrive::reset_byte()` writes. So the
  freeze is the C128's; nothing differed. The call is the C128's, `if (c->drive) ((CbmDrive *)c->drive)->machine_reset();` right after `mode_reset(true)`
  (it also needed `#include "d1541_drive.h"` in each file); no change in `coreapp/` or `uicore/`.
  - VC-20: `cores/vc20/app/lib/vc20.cc:180` (`vc20_init`); test: block "T170 F1" at the end of `cores/vc20/app/tests/test_cbm1541.cc` (the VC-20's drive unit;
    `DrvIo` records each write of the drive's reset register with `in_reset` and `stopped`). `CA_GROUP=vc20 CA_UNITS=cbm1541` (Mac, once): `cbm1541: 1550 checks, 0 failed`.
  - C264: `cores/c264/app/lib/c264.cc:113` (`c264_init`); test: block "T170 F1" at the end of `cores/c264/app/tests/test_c264.cc` (`C264Io` gets a drive model;
    the rig's file system is a `DiskFs` for the block). `CA_GROUP=c264 CA_UNITS=c264`: `test_c264: 194 checks, 0 failed`.
  - C64 SuperCPU: `cores/c64scpu/app/lib/c64scpu.cc:302` (`c64scpu_init`); test: block "T170 F1" at the end of `cores/c64scpu/app/tests/test_c64scpu.cc`.
    `CA_GROUP=c64scpu CA_UNITS=c64scpu`: `test_c64scpu: 393 checks, 0 failed`.
  - Each block: a mounted `.d64`, the menu's stop (`stop(true)`), `boot_cold_reset`: a reset-register write with bit 0 set while the machine is held and stopped,
    the register back at 6, no ROM written to the drive again; with `set_reset_with_c64(false)` no pulse. Not run: the RISC-V builds, the board.
- **F1 (#278), 2026-12-10, board run of S10 (coordinator, by script).** `c128.cor` of pipeline run 48552294948 (branch `t170-f1-d71`, artifact
  `deliver-c128`) put on the board as `/SD/test/c128_f1.cor`, beside the person's `/SD/cores/c128.cor`, which stays untouched. Its core folder
  `/SD/test/c128_f1/` had no `1571.rom` at first: drive A came up as a 1541, the C128 fell back to slow serial and the script's edge count
  failed (`FAIL d64 directory (80 SRQ edges ...)`) - a setup error, not the fix. With `1571.rom` copied there from `/SD/cores/c128/roms/`:
  `tests/c128_f1_board.py --cor /SD/test/c128_f1.cor` (started from the host):
  `PASS drive A is the 1571`, `PASS d64 directory (1648 SRQ edges, bus ACDS,)`,
  `PASS setup: drive A runs a program's code, LOAD"$",8 hangs (16 SRQ edges, bus .C.S,)`,
  `PASS .d71 directory after a reset from the menu (1648 SRQ edges, bus ACDS,)`, `PASS the loaded directory is the .d71's`
  (`0 "t170 d71" bb 2a` / `1 "hello71" prg` / `1327 blocks free.`), `host menu: back`, `PASS`. The unfixed core gave 0 SRQ edges at that step.
  The script got `--cor` (a test build elsewhere, its token beside it), a check that drive A is the 1571, and takes the core app's leave during
  the return to the host as the way back, not as an error. S10 proven; S11 (VC-20, C264, SuperCPU) rests on the unit tests, as decided.

