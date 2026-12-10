# T277 — The diag core shows, per PADDLE_CMP line, when the POT line crosses its threshold while the discharge runs in the SID's rhythm, so we know which comparator is which port pin

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: BUILDING (2026-12-01: D1-D5 decided, Alex: "bau doch mal den Diag Core mit dem Test-set"; D6: T275 is built on the same branch).
**Repo:** TRX64U-MultiCore — the diag core (`cores/diag`: gateware `mono/layer2_diag.v`, `rtl/`, its app `cores/diag/app/`).
**Number:** T277 (TODO.md table).
**Origin:** Alex, 2026-12-01 (translated): "And about the mouse, Elrondo says it does not work, so wouldn't it be good to do something dedicated with the diag core?" - then "Write such a spec, via an agent."
**Depends on:** T175 (the diag core, the probe engine), T260 (tests as TOML on the SD), T269 (POT X/Y in the C= cores), issue #146.
**Milestone:** M3.

---

## §1 The problem

Issue #146: a real 1351 in port 1 of the C128 core gives no POT X/Y. The tester (Elrondo46) reports it on 0.3.0-rc2 (2026-11-30), after T269 built the POT path.

What the code does today (read 2026-12-01):

- The SID cores take the four comparators as X1, Y1, X2, Y2: `cores/c64u/pot_port.v` uses `cmp[0]`, `cmp[1]` for port 1 and `cmp[2]`, `cmp[3]` for port 2, behind the CIA 1 select (`sel1`, `sel2`). The order is an assumption.
- The pins are driven from `POT_PINS` (T269 D2); the first value is the only board datum there was: discharge = `PADDLE_DIS` low + `PADDLE_ADJ` high (T175 board run 2026-11-15, port 2).
- The maintainer's boundary scan of the original gateware (issue #146, SAMPLE only) shows something else: `PADDLE_DIS` is driven in the SID's 512-cycle rhythm, `PADDLE_ADJ` is never driven, and with a CD32 pad in port 2 only `PADDLE_CMP[2]` (N5) moves, so CMP2 = port 2 pin 9.
- The diag core drives `PADDLE_DIS` and `PADDLE_ADJ` only as pins of its probe engine (`mono/top.v` `dg_en[IX_PADDLE_DIS]`, `dg_o[...]`, capability bit `PD_CAP_PADDLE`); `layer2_diag.v` itself ties `paddle_dis_en`, `paddle_adj_en` to 0. A test step list (`sd/tests/paddle.toml`) can set a level, wait microseconds and time a comparator flip, but it cannot hold the SID's 512-cycle rhythm, and `paddle.toml` assumes DIS high discharges and ADJ low, which contradicts the T175 datum and the scan.

Parts:

- **P1 The 1351 in port 1 gives no POT X/Y** in the C128, and the same path is in the c64scpu and VIC-20 cores.
- **P2 Nobody has measured which `PADDLE_CMP` line is which port pin** with the discharge running (port 1 X/Y, port 2 X/Y), nor which `PADDLE_DIS` / `PADDLE_ADJ` levels discharge, nor whether port 1 needs ADJ or another select.
- **P3 The diag core cannot show it:** no cycle-exact discharge rhythm, and no per-line count from the end of the discharge to the threshold crossing.

## §2 Scenarios

Proposed; not yet agreed with Alex.

The measurement the diag core makes: a generator in the diag core's own clock runs the SID's rhythm (PAL 985248 Hz or NTSC 1022727 Hz, selectable: 256 cycles discharge, 256 cycles count). In the count phase it counts, per comparator line, the cycles from the start of the count phase to the first 1 (the same quantity the SID loads into $D419/$D41A), and shows the four counts live. 255 or no crossing = never crossed.

| # | Solves | Scenario | Test (bench / board step) | Where it runs |
|---|---|---|---|---|
| S1 | P3 | The generator toggles the discharge pin 256 cycles on, 256 off, for the PAL and the NTSC count, and the per-line counter reports the exact cycle of a modelled comparator edge (edge at cycle n gives n, no edge gives the no-crossing value), for each of the four lines | bench `cores/diag/sim/pot/run.sh` (iverilog, as `sim/probe`, `sim/pins`) with a modelled 1351: a line that goes high at a time that encodes a position, only if it saw the discharge pulse | `ci/sims.txt` |
| S2 | P3 | The four counts and the phase are readable through the register window and shown live in the app (panel page), refreshed each rhythm | bench S1 (registers) and `tools/menusim/run.sh` / ue2emu picture of the page | bench, ue2emu |
| S3 | P2 | A real 1351 in port 1, moved by hand: the count of exactly the lines of port 1 changes, those of port 2 stay at no-crossing (or at the idle value) | board, tester's picture of the live page at three mouse positions | board session |
| S4 | P2 | A real 1351 in port 2: the same, for the lines of port 2 | board, picture | board session |
| S5 | P2 | Paddles in port 1 and in port 2, turned from left to right: the count of the paddle's line follows the turn | board, picture | board session |
| S6 | P2 | Nothing plugged in either port: the idle value of all four lines, written down | board, picture | board session |
| S7 | P2 | A CD32 pad (idle, blue held; pin 9 grounded) in port 2: CMP2 moves as in the #146 measurement (1 idle, 0 held), the other lines do not | board, picture; compared with the table in #146 | board session |
| S8 | P2 | The discharge levels are a knob: DIS high or low, ADJ released / low / high, six settings, each with a 1351 or a paddle in the port: the page shows which setting makes the count start late (discharge works) | board, picture per setting | board session |
| S9 | P1 | Follow-up, only if Alex puts it into this spec: the C128, c64scpu and VIC-20 POT paths take the mapping and the levels the diag core showed; a 1351 in port 1 gives POT X/Y (`PEEK(54297)`, `PEEK(54298)` change with the mouse) | T269 S1-S6 board steps | board session (see Q2) |

Rule: each board scenario names a tester and a 1351 or paddles; Alex and a tester run them, the results go into §5 with the picture.

## §3 Decision

- **D1 (Alex, 2026-12-01: "Ja, mach das so", to question 4: the measurement is a block of its own in hardware).** A POT measurement
  block drives PADDLE_DIS in the SID's rhythm (256 cycles discharge, 256 count, its own cycle counter at the System Mode's clock) and
  latches, per PADDLE_CMP line, the cycle of the first threshold crossing after the discharge ends: four counters in registers, read by
  the app. Not a step list on the probe engine (it switches pins in steps and cannot time four lines to the cycle).

- **D2 (Alex, 2026-12-01: "Ja", to question 1: PADDLE_ADJ can be switched while the block measures).** A register sets PADDLE_ADJ to
  high, low or open (high-Z) during the measurement, and a panel row shows and changes it, so a tester moving the mouse in port 1 sees at
  once whether ADJ selects the port (S8, the six DIS/ADJ settings).

- **D3 (Alex, 2026-12-01, translated: "Yes please, first measure and know how it works. But ALSO read docs/code/standard! If MiSTer or
  Mega65 support it, we already have our templates").** The fix of the C128, c64scpu and VIC-20 POT paths (S9) is the second part of
  T277, built after the board measurement. Before it, and before the measurement block is designed, the POT path of the 1351 and the
  paddles is read where it is already solved: the SID's POT timing and the 1351's proportional mode (Commodore documentation), the
  MiSTer C64 core and the MEGA65 (their POT / 1351 / paddle handling, what drives the discharge and how the port is selected). What
  they do is written into §5 with file and line, and the design follows it where it fits the C64U's pins.

- **D4 (Alex, 2026-12-01, translated: "No, I don't have one, Elrondo has to test or we find someone else who can").** The board
  scenarios S3-S8 are run by Elrondo46 (the reporter of #146, a 1351) or another tester with a 1351 and paddles; Alex has neither. The
  diag core goes to the tester as a test build with a short test plan (the pictures to send back), as Rick's A/V tests did.

- **D5 (Alex, 2026-12-01: "Ja bitte", to question 5: replace `cores/diag/sd/tests/paddle.toml`).** The old step-list test (it guesses
  that DIS high discharges, against the T175 datum) is replaced by a test on the measurement block: paddles and a 1351 in both ports,
  stepping through the six DIS/ADJ settings, so no level is guessed. The copy in `tests/coreapp/instfiles/sd/tests/` follows.

Where the code lives:

- Gateware: a POT measurement block in `cores/diag/rtl/` (a new register page in `diag_regs.v`, as the A/V knobs got 0x50-0x5F) and its wiring in `mono/layer2_diag.v` and `mono/top.v` next to the probe engine's pin bank. The cores that read `cores/common/` are not touched.
- App: `cores/diag/app/` only (panel page, `desc.toml` registers, `portdiag_regs.h`, a TOML test). No new per-core C in `coreapp/` or `uicore/` (T192 D24, `tools/check_d24.py`).
- Bench: `cores/diag/sim/pot/` with a modelled 1351 (a line that rises at a delay set from the observed discharge).

- **D6 (Alex, 2026-12-01, before PR #208 was merged; translated: "well, but then the diag core gets built twice ... 15-20 minutes of
  noise").** T275 (#189: the EDID's audio part, the live N/CTS, the test noise, the audio variants V0-V4; PROPOSED 11-30 with its own
  D1, D2) is built on this branch `t277-diag-pot` too, so the diag core is built once; PR #208 waits for it. Alex also said "rename the
  spec to t277-diag-pot+edid or so", answering a proposal for a new EDID spec before T275 was found; T275 already holds that part, so
  both specs keep their names and their own scenarios.
- **D7 (Alex, 2026-12-01, translated: "Do it for 1 core first. If it works there, then the other two. GEOS and games were rather for the C128
  and the C64, weren't they?").** Part 2 starts with the C128 (GEOS 128 and the 1351 software); the c64scpu and the VIC-20 follow when
  the C128 passes S9 on the board.

### Open questions for Alex

1. ~~Is `PADDLE_ADJ` tried as a port select (S8)?~~ Answered: D2 (switchable high / low / open while measuring).
2. ~~Is the fix of the three cores (S9) part of this spec?~~ Answered: D3 (the second part, after the measurement; templates read first).
3. ~~Who tests on the board?~~ Answered: D4 (Elrondo46 or another tester with a 1351 and paddles; Alex has neither).
4. ~~Does the measurement run in a block of its own, or as a step list on the probe engine?~~ Answered: D1 (a block of its own).
5. ~~Is `sd/tests/paddle.toml` corrected?~~ Answered: D5 (replaced by a test on the measurement block).

## §4 Out

Nothing. The second part (S9, the fix of the three cores) waits for the board measurement by D3; it is not left out.

## §5 Decisions taken while building

### Step 0 (D3): the templates, read 2026-12-01

Cloned read-only into the session scratchpad (MiSTer C64 core `88354ba`, GPL-2; MEGA65 core `289f170`, GPL-3). Nothing is copied; the block is written new.

- **(a) SID POT timing.** The SID measures once per 512 machine cycles (c64-wiki "Paddle": "once per 512 machine cycles, about 1950 times a second"; the result is $D419 / $D41A, CIA 1 PA6 / PA7 select port 1 / 2). The Commodore datasheet itself was not available to this session; the 256 + 256 split is taken from the code that is in the tree and from MEGA65 (below): `cores/c64u/pot_port.v` header and the `vic` branch (discharge while `c[8]`, count phase 256 cycles, the value is the index of the first cycle that reads charged, 0xFF at the end), and `mega65-core/src/vhdl/mouse_input.vhdl` ~l.409-440 (`pot_counter` 0 = start draining, 256 = stop, count from 258, end at 513).
- **(b) Commodore 1351 documentation.** Not obtained: c64-wiki has no 1351 page under that URL and the 1351 manual was not reachable. What the 1351 does in proportional mode is therefore taken from how the cores model it (`pot_port.v` generator: charged = counter > value after the discharge; MiSTer `rtl/c1351.v` is a value source, no timing). The bench's 1351 answers only after it saw a discharge level for 100 us (a model, not a datum); the board decides.
- **(c) MiSTer C64.** No analog path: `rtl/fpga64_sid_iec.vhd` l.655-658 hands the SID digital values (`pot_x1 = 0xFF when cia1_pao(6) = 0 else not pot1`; port 1 selected by CIA 1 PA6, port 2 by PA7; the two ports are ANDed into `pot_x_l / pot_y_l`); `rtl/c1351.v` accumulates PS/2 mouse deltas into 6 bits plus LFSR noise. No discharge, no comparator. Takes nothing for the pin side; confirms PA6 = port 1, PA7 = port 2 and X-then-Y order of the SID inputs.
- **(d) MEGA65.** Real pins: `paddle_drain` out (xdc `PACKAGE_PIN H22`), `paddle[3:0]` in, mapped `fa_potx = paddle(0)`, `fa_poty = paddle(1)`, `fb_potx = paddle(2)`, `fb_poty = paddle(3)` (`mega65r4.vhdl` l.1451-1456): the same X1, Y1, X2, Y2 order `pot_port.v` assumes. `mouse_input.vhdl` l.409-450: drain = 1 for cycle 0..255 of a 513-cycle period, then each of the four inputs is counted (saturating at 255) in every cycle where it is still 0 (a pull-down comparator: the count is the time to the crossing), the counts are latched at the end of the period; a +-2 hysteresis for 1351 jitter on top. The pot value is therefore the cycle count of the crossing, one counter per line, all four in parallel: what this block does. Difference: drain polarity there is fixed by the board; here it is a register bit (D5), since the C64U's level is the open question.
- **What the block takes:** the 512-cycle rhythm with 256 discharge and a per-line count of cycles to the first crossing, latched together at the end of each period (MEGA65 / `pot_port.v`); count from the first cycle after the discharge, 0xFF for none (`pot_port.v`, the SID); the line order X1, Y1, X2, Y2 as an assumption to be measured (MEGA65 and `pot_port.v` agree, no hardware datum); polarity of the crossing as a register bit (`pot_port.v` says CMP high = charged, MEGA65's input is low until crossed).

### What was built (part 1)

- Gateware `cores/diag/rtl/pot_meas.v`: `pot_meas` (cycle tick from a phase accumulator on cpu_clk 100 MHz, 9 bit counter, four 2-FF-synchronised comparators, four 8 bit counts, cross flags, level at the end of the discharge, period counter; outputs published together at the end of each count phase) and `pot_pin_mux` (replaces the PADDLE_DIS / PADDLE_ADJ entries of the engine's `dg_en` / `dg_o` while the enable bit is set, everything else passes). Wired in `cores/diag/mono/layer2_diag.v` (the engine's outputs go through the mux; `diag_regs` reads the muxed `dg_en` for DRVEN); `mono/top.v` is unchanged, `mono/build_mono.tcl` reads the new file. Cost estimate (yosys generic synth of `pot_meas`): about 132 FF (27 accumulator, 9 counter, 64 count / work bytes, 8 periods, 8 synchronisers, 16 flags) and roughly 100-120 LUT with the 27 bit step adder and the compare; the register page about 20 LUT; the mux about 4. No RAM, no DSP.
- Registers, page 0 of the core window, 0x090-0x097 (free before; 0x080/0x081 PIN_COUNT/GUARD, 0x0A0 PIN_IDX around it): 090 POT_CTRL RW {b6 pol, b5 dis_rel, b4 ntsc, b3:2 adj (0 open, 1 low, 2 high, 3 writes as 0), b1 dis_lvl, b0 en}, 091 POT_PERIODS R, 092 POT_FOUND R {b7:4 level at the end of the discharge, b3:0 crossing seen}, 093 POT_LIVE R {b4 phase, b3:0 comparators now}, 094-097 POT_CNT R (count of CMP0..3). DCAPS b5 = the block (0x3F). Declared in `cores/diag/app/gateware.toml` (block `pot`), constants regenerated with `tools/toml_a_gen.py gen diag`.
- Count definition: tick 0 is the first tick after the discharge ended; a line that reads crossed first at tick n counts n (0..255), none = 0xFF with the flag 0. dis_rel releases DIS in the count phase instead of driving the opposite level (the `POT_PINS` per-phase option of T269).
- App, `cores/diag/app/` and `cores/diag/sd/` only (no `coreapp/`, `uicore/` change; `check_d24.py` unchanged): `lib/portdiag_regs.h` (PD_POT_*, PD_CAP_POT), `lib/pdnames.cc` (`pot.ctrl.*` names), `lib/portdiag.cc` (live rows `POT port 1`, `POT port 2`; the `Comparators` row also shows the block's setting and the comparator levels at the end of the discharge; the block is switched off at init and release, so it never keeps driving DIS / ADJ across an app restart), `desc.toml` (two media rows; the descriptor allows 6 media rows, so the setting went into the Comparators row instead of a row of its own), `sd/panels/pot.toml` (Enable, DIS level in the discharge phase, ADJ open / low / high, PAL / NTSC cycle, DIS in the count phase, polarity, Defaults), `lib/diagtest.cc` (new `kind = "pot"` runner, `run_pottest`).
- D5: `cores/diag/sd/tests/paddle.toml` and its copy `tests/coreapp/instfiles/sd/tests/paddle.toml` are replaced by `pot.toml` (same file in both places): intro prompt, then the six settings DIS low / high x ADJ open / low / high; each shows the four counts live (X1 Y1 X2 Y2 = c0..c3 as the assumption, raw index shown) with the lowest and highest each line reached; YES records, NO skips, ESC stops; results go to `results/pot_<time>.toml` and `.txt`. Decision: the old test was a step list on the probe engine, which cannot read the block's counts (the engine reads pins, not registers), so the new test is an app-side kind like `xpad` and `avtest` (own parser and runner in `diagtest.cc`). The golden `diag_old_words.txt` lost its paddle line, `test_diagtest.cc` / `render.h` name `pot.toml` instead of `paddle.toml`.
- Units (run once, `CA_GROUP=diag CA_UNITS=...` of `tests/coreapp/run.sh`): diagtest (new `test_pot`: six settings recorded, NO / ESC paths, parse errors), portdiag (live rows against a model of the block), panel (pot.toml resolves, ADJ writes only bits 3:2), diag_avtrace, dtv2, diag_memops, diag_desc, diag_descgen, diag_hotkeys, diag_keywalk (golden regenerated: the home page has two more rows), diag_uicover: all PASS.
- Bench `cores/diag/sim/pot/run.sh` (ci/sims.txt `diag_pot`, ci/sims.deps): result line `PASS tb_pot errors=0 checks=33`; measured PAL discharge 259.8 us, period 519.7 us, NTSC 250.3 / 500.6 us; counts 40 / 100 / 0 / 0xFF for a modelled 1351, a paddle, an idle-high line and a line that never rises; the probe bench still passes with DCAPS 0x3F.
- S2 picture: `tools/menusim/run.sh diag` runs the app (home page with the two new rows) but its register model has no POT block, so the rows read "no POT block in this bitstream"; the live values and the panel are proven by the units and the bench, the page with real numbers is the board picture of the tester.
- Not done here: no Vivado, no RISC-V build, no `tools/dev.sh` (the coordinator builds); `mono/top.v` is unchanged (the mux sits in `layer2_diag.v`), so `mono/top.v.diff` is unchanged; the timing of the new 27 bit accumulator path at 100 MHz is not measured (one carry chain, no other logic; the pipeline's report is the evidence).

### Test plan for the tester (S3-S8), for the build with this block

Needs: a 1351 (or a paddle pair), the diag core, a camera.
1. Core app, F1 home page. Open the panel `POT measurement` (task "Open a panel", pick `panels/pot.toml`): set Enable = On, leave DIS in the discharge phase = Low, ADJ = Open, Cycle = PAL; ESC. The home page now shows `POT port 1`, `POT port 2` (the counts, `--` = no crossing) and, on the `Comparators` row, the setting and the levels at the end of the discharge.
2. S6: nothing plugged: photograph the home page. S3: 1351 in port 1, move it slowly left-right and up-down: photograph at three positions. S4: the same in port 2. S5: paddles in port 1, then port 2, turn from end to end: photograph at both ends. S7: a CD32 pad in port 2 (idle, then blue held): photograph both.
3. S8: run the test `tests/pot.toml` (task "Pick a test and run it"): it walks the six DIS / ADJ settings; at each, move the 1351 or turn the paddle and photograph the screen, then YES. Send the photos and `results/pot_<time>.txt` from the SD card.
4. What to look for: a setting where the count moves with the device is a setting that discharges. If every setting shows `--` or the same constant for a device, say so and which port.

### Board 2026-12-01: Elrondo46, a real 1351 (#146, merged diag build, `diag.cor` sha256 61539cf2)

- S3, S8 port 1 (`results/pot_20261201-194042.txt`, attached to #146): the counts move on X1 (c0) and Y1 (c1) in the three settings with
  DIS low; X2 / Y2 stay at no crossing. Setting 1 (DIS low, ADJ open): X1 175 `[79..186]`, Y1 71 `[71..184]`; setting 2 (ADJ low): X1 112
  `[67..178]`, Y1 30 `[30..30]`; setting 3 (ADJ high): X1 136 `[92..195]`, Y1 128 `[73..164]`. Settings 4-6 (DIS high): no crossing on any
  line; the comparator levels at the end of the discharge `c0 0 c1 1 c2 0 c3 0`. Elrondo: "I have a signal for 3 first settings, with
  values changing in port 1. 1351 real mouse".
- S4 port 2 (his statement, no file; translated from French): "it also works on port 2, the values match but this time on X2 Y2 ... The
  only thing to look at is why it does not trigger correctly in the cores."
- So: the names c0..c3 = X1 Y1 X2 Y2 hold; DIS low is the discharge (DIS high discharges nothing); the 1351's range (about 64-191) arrives
  at the FPGA in both ports with ADJ open. The fault of #146 is in the POT paths of the C128, the c64scpu and the VIC-20 (part 2, D3).
  Not run: S5 (paddles), S6 (nothing plugged, photo), S7 (CD32 pad).

### Part 2, step 1: the C128 (D7)

- The pins as the measurement drove them (`cores/diag/rtl/pot_meas.v:40-43`, the test `tests/pot.toml` leaves `dis_rel` 0): in the discharge
  phase DIS driven at the setting's level, in the count phase DIS driven at the opposite level, ADJ held as set. The three settings that read
  the 1351 all had DIS low in the discharge and DIS driven high in the count; ADJ open, low or high made no difference to whether it read.
- The C128 until now (`cores/c128/app/desc.toml` POT_PINS 0x0D, `cores/c64u/pot_port.v` pot_pins: b0 DIS driven, b1 DIS level, b2 ADJ
  driven, b3 ADJ level in the discharge, b4-b7 the same in the count): DIS low and ADJ high in the discharge, both released in the count.
  The one difference to every setting that read: DIS released, not driven high, while the SID counts. No setting with DIS released in the
  count was measured.
- Change: POT_PINS 0x31 = setting 1 exactly (DIS driven low in the discharge, driven high in the count, ADJ released in both). A re-pack of
  the .cor (the TOML reset_write); the SID's pot path (`pot_port`, `c64_redip_sid_pot`) is unchanged. The stale T175 claims in
  `pot_port.v` and the c64scpu / VIC-20 `desc.toml` comments are corrected; their value stays 0x0D until the C128 passes.
- Proof (S9, C128): a 1351 in port 1 moves the pointer in GEOS 128 (or a BASIC loop printing POT X / POT Y, `PEEK(54297)` /
  `PEEK(54298)` with port 1 selected), then the same in port 2; Elrondo46 (D4).
- Bench `c128_pot` (`cores/c128/sim/tb_pot.v`, `run_pot.sh`, Verilator; lane large:c128): the real `c64_redip_sid_pot` (sid_api + sid_pot),
  `pot_port #(.VC20(0))`, `pot_pins` with 0x31, the 2-FF comparator synchroniser of `layer2_c128.v`, strobe = `vic_phi2_n && !vic_stall`
  (32 clk per cycle). `c64_top_c128.v` is not instantiated: its two `pot_sel` assigns are copied. The board is modelled from the pins (a 1351
  line is low while DIS is driven low; after DIS leaves low it rises N machine cycles later; N = 0 an empty line). The SID registers are read
  as the CPU does ($D419/$D41A, phi high). Result: the digital path is correct, no off-by-one: POT = N exactly (the line rises after the
  SID's count of N cycles has been taken; sid_pot loads `pot_cnt[7:0]` at the first cycle where the input is seen high). PASS lines:
  case1 port 1 X1 N=100 -> 100, Y1 N=60 -> 60, port-2 lines do not leak (255); case2 port 2 X2 150, Y2 90, port 1 ignored (255); both
  selected (DDRA input) -> the earlier line (100, 60); case3 nothing selected / nothing plugged 255; case4 X 64/95/126/157/188 with Y
  191/160/129/98/67 read back exactly, a change at a discharge start is held during that discharge and read within 512 cycles; case5
  `dis_en` 1, `dis_o` = not `pot_dis` delayed by 3 clk (2 FF + register, both edges; 3 of 32 clk of a machine cycle), `adj_en` 0 over >= 2
  periods. Negative check (`NEG=1 sh cores/c128/sim/run_pot.sh`, port 1 selected by PA7): `FAIL case1 port1 POT X (X1 N=100): got 150
  expected 100`. Not covered: the two clocks of layer 2 (`sys_clk` / `cpu_clk` are one clock here), `vic_stall` (held 0), the board's
  real line shape; the SID's two-clock-domain `pot_x1` generator (POT_MODE, off).

### Part 2, step 1: to the tester (2026-12-02)

- Posted in #146 (Alex's go, 2026-12-02): the `c128.cor` of run 46726094495 (`t277-pot-c128` at `adee3d63`), artifact `deliver-c128`, SHA-256
  `69f08860...2c6fe6`, `tools/cor_pack.py check` clean (large, `0.2.0-dev+adee3d63`). The test: the 1351 in port 1, then port 2, GEOS 128 or
  `PRINT PEEK(54297), PEEK(54298)`. The C64 with SuperCPU and the VIC-20 follow when it works (D7).
- The tester's answer (#146, 2026-12-02 07:52 UTC, GEOS): "X moves Y and Y moves nothing. Only horizontal move of the mouse moves verticaly". Read against the
  code: the POT path is the same for X and Y (`pot_port.v` POTX = `cmp[0]`, POTY = `cmp[1]`; `sid_api.sv` `$D419` = `xy[0]`, `$D41A` = `xy[1]`; `pot_pins`
  with 0x31 drives what the diag core's setting 1 drove; `host/top.v` OBUFT releases ADJ). The diag log of 2026-12-01 (setting 1) has both c0 and c1 with
  1351 values and an empty port 2 never crossing, but it cannot tell which line is the horizontal axis (the names X1 Y1 are the assumption). Open: is it only
  c0/c1 swapped on the board, or is POTX also dead in the C128. Asked in #146 (Alex's go): BASIC 7.0 `POT(1..4)` with min/max, one photo per axis and port.
- 2026-12-02 (Alex, through the TRX64U-FW session): the POT path is built first in TRX64-Ultimate's `c64_basic` (trx64u: both ports' real pins and the USB
  mouse as a 1351 on port 1), then taken into the C128, the C64 with SuperCPU, the VC-20 and Kawari in one pass. TRX64-Ultimate takes `cores/c64u/pot_port.v`
  (pot_port, pot_pins) unchanged and owns the file from now on; this repository takes copies back. A fix of the axis question above goes into that file.
- The answer (#146, 2026-12-02, C128 `adee3d63`, POT_PINS 0x31, BASIC `POT(1..4)` min..max while one axis moves): port 1 up/down POT(1) 88..191,
  POT(2) 173..189; port 2 left/right POT(3) 76..177, POT(4) 161..183 (port 1 left/right and port 2 up/down reach 255 on both lines, no
  answer). So port 1's two lines are crossed (`cmp[0]` is its Y), port 2 is X2 Y2 as named (and as the JTAG reading of 11-24, CMP[2] = port 2
  pin 9). Fits GEOS (horizontal moves vertically); GEOS showing no motion for vertical moves is not explained by it. Confidence medium.
- The fix (TRX64-Ultimate U29 D8, branch `u29-pot` commit `461db43`, `cores/trx_sid/rtl/pot_port.v`, sha256 `f3eb1f50...200d08a7`, base
  this repository's `61364b83d`): port 1 takes POT X from `cmp[1]` and POT Y from `cmp[0]` in the SID path and in the VC-20 path; port 2 and
  the USB mouse's generator unchanged. Proven there by its bench with port 1 crossed. It comes into the C128, c64scpu and VC-20 after the
  trx64u board pass with a 1351 in port 1 (D above: trx64u first).
- The C128 first after all (Alex, 2026-12-02, translated: "I have no mouse and no GEOS and I don't want them either ... Can you take that into the
  C128 core and build it once please?"): `cores/c128/pot_port.v` was TRX64-Ultimate's file byte for byte (sha256 `f3eb1f50...200d08a7`; T269 D9 added the `port2` input, 2026-12-03), the
  C128's own copy (`core_sources.tcl`, `app/rtl_check_sources.tcl`, its benches read it); `cores/c64u/pot_port.v` (c64scpu) and
  `cores/vc20/pot_port.v` keep the old order until their pass. Bench `c128_pot` models the board with port 1 crossed (`setN` puts X1 on
  PADDLE_CMP[1], Y1 on [0]): `PASS tb_pot`, `PASS run_pot negative`; the old file against the same board fails `case1 port1 POT X (X1 N=100):
  got 60 expected 100` and five more. Board: Elrondo46 with the 1351 in port 1 (BASIC `POT(1)`/`POT(2)` or GEOS 128).
- Posted in #146 (Alex's go, 2026-12-02 14:42 UTC): the `c128.cor` of run 46890250951 (`t277-pot-c128` at `c9e1e6d6`), artifact
  `deliver-c128`, SHA-256 `91a60946...4a4621`, `tools/cor_pack.py check` clean (`0.2.0-dev+c9e1e6d6`). The test: GEOS 128 both
  directions; BASIC left/right moves `POT(1)`, up/down `POT(2)`.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: board 12-02: port 1 X/Y crossed; C128 takes TRX64-U's fixed pot_port.v, board open.
