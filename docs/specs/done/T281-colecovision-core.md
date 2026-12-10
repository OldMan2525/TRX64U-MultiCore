# T281 — The ColecoVision core lives in this repository with its own SDK app: a game runs with joystick, keypad and sound

**Status:** DONE (2026-12-03, merged on Alex's go after the board start).
**Repo:** TRX64U-MultiCore: `cores/coleco` (gateware from PR #209, app in `cores/coleco/app`), tools, CI lists, docs.
**Number:** T281.
**Origin:** Alex, 2026-12-03, translated: "PRs 102, 209 and 210 must come from Rick to us. Look at them, make a plan, a short review, then implement. The
code shall live FIRMLY with us, no longer at Rick's." Issue #207, PR #209 (OldMan2525, draft, gateware only; hardware-tested at host 0.2.0 from his
repository coleco-trx64u v0.2.0, build 36dfab2a).
**Depends on:** T239.3 / T239.5 (SDK app, lanes), T281 does not touch the SDK, the host or the contract.
**Milestone:** M3.

Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)

---

## §1 The problem

Rick (OldMan2525) ported the ColecoVision (and SG-1000) from MiSTer-devel ColecoVision_MiSTer (084cf4c) to a DFX layer-2 core and tested it on the board
at host 0.2.0. PR #209 brings the gateware (`cores/coleco/**`, LICENSING.md and PROVENANCE.md rows, `host/layers.txt`); it is "additions only". The
application side of 0.2.0 (a C++ descriptor in the shared core app) cannot be merged: 0.3 moved every core into its own SDK app and emptied the shared
table. The old descriptor sits unwired in `cores/coleco/app/lib/`. The code is to live here, not in Rick's repository.

- P1 The gateware must be in the tree, build and route against the current host and contract, and be a lane of the matrix.
- P2 Its simulation benches must run in the pipeline (`ci/sims.*`).
- P3 The application must be an own SDK app: `sdk.toml`, `desc.toml`, `gateware.toml`, tests from TOML; nothing per-core in `coreapp/` or `uicore/` (D24).
- P4 The BIOS (8 KB, never in the repository) must come from the user's stick through the generic ROM path, with its row in the host's ROM table.
- P5 Cartridges (.col .rom .bin up to 64 KB with MegaCart paging, .sg SG-1000) must load, eject and survive the stored mounts.
- P6 Licences and provenance: no ROM or BIOS in the tree or the package; the rows and the NOTICE files are right.
- P7 The menus must look like the other cores' (UX review on ue2emu pictures); the logo and the release notes, CORES.md and the manual have the core.
- P8 A game runs on the board with joystick, keypad and sound (Alex, by hand).

## §2 Scenarios

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | `core.toml` is read by `core_toml.py --check`; `check_layer2_pins.py` passes; Vivado builds and routes `coleco` against the cached host with WNS >= 0 | lint legs; matrix job bitstream (log line `=== core coleco: WNS`) | CI |
| S2 | P2 | the two benches of `cores/coleco/sim` (boot to a VDP picture, pad) pass in the pipeline | `ci/sims.txt` lines `coleco_boot`, `coleco_pad` | CI sims (integration) |
| S3 | P3 | the lane `coleco large|dfx` is listed by `core_toml.py lanes`; the app links from the SDK; the units named by `tests` in `sdk.toml` pass; `check_d24.py` green; `rtl_check` passes against the RTL | matrix steps 1-13, `tools/dev.sh test --branch core-coleco` | CI, local |
| S4 | P4 | the BIOS role is in `desc.toml` with the generic put operation; its row is in `romreq_table.inc` (unit `coleco_romreq`); a wrong-size file is refused | unit tests | local, CI |
| S5 | P5 | a cartridge image through the file action loads, the slot shows it, eject clears it, a stored mount comes back; SG-1000 and MegaCart header rules as in the 0.2.0 code | unit `coleco` against a model of the register block and the aperture | local, CI |
| S6 | P6 | `tools/check_no_roms.sh`, `check_public_tree.py`, `check_no_rom.py` green; PROVENANCE and LICENSING rows present; `.cor` carries no BIOS | lint | CI |
| S7 | P7 | pictures of the menus (Home, F5 Input and Settings, Library, ROM missing, cartridge mounted) from ue2emu, PASS by the `ux-specialist` | `tests/ui` with a coleco profile | local |
| S8 | P8 | a game runs with joystick, keypad and sound | by hand on the board (Alex), the .cor from the matrix | board |

## §3 Decisions (taken as engineer; the ones marked Q are Alex's, §5 and the report list them)

D1 Import: PR #209's commit is merged into branch `core-coleco` (merge commit), so Rick's authorship stays in the history; nothing of his gateware is rewritten except what the lint stage needs (D6).
D2 `order`: provisional 22 after the existing cores (the boot menu position is Alex's; Q1). `experimental = true` stays: Rick's PR gives no reason for the opposite, and nothing here has been on a board.
D3 The app is built like `cores/apple2/app` (a DFX core, ROM from the stick, no drive): `desc.toml` takes the descriptor's tables, `lib/coleco.cc` keeps the code (init, release, the BIOS and cartridge operations through the 16 KB aperture, the mount slot) and the
compiled-in twin of the tables (the record and the descriptor are compared field by field by `coleco_descgen`), `gateware.toml` is the TOML A (registers named `coleco_*`, checked against the RTL by `toml_a_list`), `sdk.toml` the TOML B with the library `coleco`
and the shared library `pad`. No file in `coreapp/` or `uicore/` is touched (D24 stays green).
D4 The register offsets in `coleco_regs.v` are the generated constants of `tools/toml_a_gen.py` (T264 S2 holds every lane core to it); the file is Rick's adaptation of `c264_regs.v`, the change is mechanical (65 literals).
D5 The BIOS goes through the generic ROM path: `[[rom]]` in `desc.toml`, `put_op = "coleco.put_bios"`, its row in `host-app/software/hostapp/romreq_table.inc`. No content check (the 0.2.0 code checks the size only); the five file names are Rick's.
D6 Lint: the issue form and CONTRIBUTING name the core; `tools/check_zxcpc_shared.py` skips `cores/coleco/rtl/src/T80/` as it skips the Neo Geo's and the C128's own T80 (the core carries the MiSTer ColecoVision's Z80, never built beside the ZX or CPC).
D7 Sims: `coleco_pad` (iverilog, tier 1) and `coleco_boot` (GHDL netlist + iverilog, tier 2) are entries of `ci/sims.txt`, `sims.lane` (`core:coleco`) and `sims.deps`; the two scripts run from any directory and write under `cores/coleco/sim/build/`.
D8 Logo: the text mark `CV` (as `NES`, `CPC`, `ZX`); the contact sheet is not regenerated (`tools/core_logos/build.py` stops on the `diag` core that has no definition, on integration too).
D9 Menu texts are Rick's, with two conformances to what other cores have: the setting `Joystick ports` has the values `Normal` / `Swapped` and sits on the Input tab with `Pad map` and the two `Map buttons` tasks (T157 D1, T273); `RAM (at next reset)` and `Title screen` stay on the core's own tab. Q2.

Decisions of 2026-12-03 (the coordinating session as architect): Q2 (Joystick ports Normal/Swapped, RAM and Title screen rows kept), Q3 (logo text mark "CV"), Q5 (`experimental = true`) and Q6 (.rom/.bin "Run cartridge", .sg from the Library) are accepted as built. Q4 is settled: the c264-derived files are this repository's own code and Alex agreed to their use (PROVENANCE records), no further licence question. Q1: `order = 22` stays provisional (TI-99/4A 23, Defender 24), Alex decides later.

## §4 Out

Nothing is left out by decision yet. What the report names as open (order, labels, the board test) is open, not dropped. Not built, and said so: a bug-report register list (`[[report_reg]]`) for the core (the 0.2.0 descriptor had none), the SG-1000 in the Home slot's file list.

## §5 Decisions taken while building / build notes

### Review of PR #209 (Rick's gateware and descriptor)

- Fixed in this branch: the provenance texts of `cores/coleco` named files that do not exist here (`register_coleco.py`, `coreapp/cores/coleco.cc`), a "copied from TRX64U-MultiCore by Alex Damhuis" self reference and two `TODO(user)` markers; `PORTING_NOTES.txt` had the VM recipe of
  his fork; `core.toml` said DRAFT.
- Fixed: the memory map had `ram_only = true`, which writes the C64 family's `C64_DMA_MEMONLY` register of the host on every memory access of a core that has no I/O under its RAM; it is `false` as the Apple IIe's.
- Fixed: `cart_load` left the old cartridge in the slot's state when a bank write failed half way (the array then holds half of each image); it empties the slot now. A file that cannot be read leaves the old cartridge as it was (nothing was touched).
- Fixed: the ROM table of the host had no row; the issue form, CONTRIBUTING, the sims lists and the T80 rule of the lint stage did not know the core; the registers were not in a TOML A.
- Not changed, noted: the settings cross from `cpu_clk` to `sys_clk` through two flip-flops per bit (BANK, CART_PAGES, RAM mode); the app writes BANK and then the data through the DMA path, which takes many clocks, and it worked on the board at 0.2.0. `init` does not write `CTRL.reset_hold`: the host's
  `mode_reset` holds the core. `layer2_coleco.v` is generated from `layer2_apple2.v` by `gen_layer2_coleco.py`; nothing checks that it still is. Vivado has not seen the core in this repository (Rick did not build it either): the VHDL is read with `-vhdl2008`.
- Licence: the headers of the vendored files are as upstream's; `check_no_roms.sh` is green; the questions in `cores/coleco/PROVENANCE.md` that were `TODO(user)` (are the c264-derived files the 0.2.0 versions, is the self-written glue free of other text) are Alex's, they are in the report.

### Build notes

- Units: `CA_GROUP=coleco tests/coreapp/run.sh` runs 10 units, all PASS (coleco, coleco_memops, coleco_descgen, coleco_romreq, coleco_desc, coleco_hotkeys, coleco_joyswap, coleco_mounts, coleco_keywalk, coleco_uicover). `tools/dev.sh riscv --branch core-coleco` builds `coleco.app` (1,386,372 bytes).
- Pictures: `tests/ui/features_cores/coleco_shots.feature` (5 scenarios pass) and `coleco_missing.feature` (run with `UI_COLECO_NOROM=1`); the ux-specialist review is PASS, its findings are generic (the missing-ROM text lists five names on one line, the empty slot's hint says "mount" while the action is "Run cartridge").
- Lint: ci/lint.sh core:coleco, host green; tree red only on `slots: 1 of 82 opcode fetches` (red on integration too); sdk red on the missing RISC-V toolchain / u2a_pack of the Mac.
- Bench `coleco_pad` PASS on the Mac (iverilog); `coleco_boot` needs GHDL, not run here.

### Final checks, 2026-12-03 (second agent)
- Review agent (diff origin/integration...core-coleco): no bug. Fixed: a failed bank write in `cart_load` now also puts CART_PAGES = 1 and SG1000 = 0 back (unit case "a bank that does not take the write" added to `test_coleco.cc`); stale copy comments of `coleco_audio.v` and `coleco_pixw.v` (TED, 384). Not changed, noted: the sys_clk to cpu_clk filters of `coleco_regs.v` carry no `ASYNC_REG` (gateware change, none made without a reason from Vivado); `check_no_rom.py` and `check_core_id.py` list cores by name and do not name coleco; the boot bench never starts a cartridge (cartridge path proved by the units and the aperture read-back only).
- Proofs: units `CA_GROUP=coleco` 10 PASS; render build `RENDER_CORE=coleco` 14337 checks, 0 failed (the floors of `render.h` hold); `rtl_check` of the core window 7 blocks, 23 properties agree; `toml_a_list`/`toml_a_gen` PASS; benches `coleco_boot` (GHDL + iverilog, builder, trx64-sim-env:5) and `coleco_pad` PASS; ue2emu `coleco_shots` 5 scenarios and `coleco_missing` pass; lint legs tree, host, core:coleco, rtlchk contract green; `tools/dev.sh riscv` and `test` rc 0. Red on the Mac and not from this diff: sdk leg (no RISC-V toolchain), `rtl_check test` (vc20 block).

### Hand-over (if this stops here)
Done: import, app, tests, registrations, pictures, UX review. Next: review agent findings, one push of `core-coleco` when no run is queued, read the matrix run (Vivado for coleco: WNS, LUT/BRAM), fetch the .cor and its sha256. Paths: cores/coleco, tests/ui/features_cores/coleco_*.feature, ci/sims.*.

### Board result, 2026-12-03 (Alex)
- Alex, translated: "Coleco and TI99 ok. Merge." The core starts from the boot menu; with the BIOS `coleco.rom` (8,192 bytes, SHA1 45bedc4c...) the ColecoVision title screen ("TURN GAME OFF BEFORE INSERTING CARTRIDGE OR EXPANSION MODULE. (c) 1982 COLECO") shows with the right colours (Alex's photo). Pipeline run 47065788642 green.
- NOT checked on the board: a cartridge game, joystick, keypad, sound (S8 partly). Left to the testers by Alex's merge decision (deliver fast); S8 stays open as a tester check.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: PROPOSED 12-03 (#207, #209): gateware merged on core-coleco, app migration and pictures in work; board and order open.
