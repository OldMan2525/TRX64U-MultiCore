# T214 — A real datasette works in every Commodore core that has a C2N port (C128, SuperCPU, VC-20, C16/Plus4), as it does on the PET

**Status:** PROPOSED (2026-11-12). Corrected 2026-11-13 (status check): BUILT, merged to main (fc77f0d8b, run 871 green); S4 board LOAD per core open; C16/Plus4 motor polarity not measured. 2026-11-15 sync: S1 holds only where the comments were fixed (`pet.cc`; the stale text is still in `layer2_c128.v:550`, `layer2_c64scpu.v:544`, `layer2_c64u.v:490`, `c64u_io.v:37` and `layer2_pet.v:283`, deliberately taken back, see §5); C16/Plus4 on main writes TAPE_PIN 0x11 (`c264.cc:53`, WRITE never driven); the WRITE drive, bench `c264_tape` and the tester report of 2026-11-14 are on branch t214-c264-tape (not in main); C16/Plus4 LOAD fails on the board (§5, 2026-11-14). The SuperCPU left this spec on 2026-11-21 (T249).
**Repo:** TRX64U-MultiCore — cores (`c128`, `c64scpu`, `vc20`, `c264` gateware), the core app (`coreapp/cores/*`), comments in `pet` and `c64u`.
**Number:** T214.
**Origin:** Alex, 2026-11-12, after the PET result (GitHub #26): "nobody needs to do that any more if it already works with the PET. Same device." / "Then fix the comment. Build the cores that way." (translated)
**Depends on:** nothing. Related: `docs/todo/T58.md` (tape port in the C64 core, file/tapecart side) stays as it is.
**Milestone:** M2.

---

## §1 The problem

- **P1 Direction unknown in the comments.** `coreapp/cores/pet.cc`, `cores/pet/layer2_pet.v`, `cores/c128/layer2_c128.v`, `cores/c64scpu/layer2_c64scpu.v`, `cores/c64u/layer2_c64u.v` and `cores/c64u/c64u_io.v` said the direction of the C2N pins was "not known from any source" / "measured on 2026-11-14". A real datasette LOADs on the PET on the board (GitHub #26, tester, 2026-11-12). The pins are the same board, the same pins in every core.
- **P2 C128 and SuperCPU.** The port is wired like the C64 (`PIN_CTRL` 0x078 of `c64u_io`, reset 0 = released), but no app code writes the register: a real datasette cannot be used.
- **P3 VC-20 and C16/Plus4.** All c2n outputs are tied to 0 (`cores/vc20/layer2_vc20.v`, `cores/c264/layer2_c264.v`), the machine's cassette lines are `open` / `'1'`: the port does not exist.
- **P4 trx64u.** Same gateware as c64u; its app is built in TREX/TRX64-Ultimate (handover contract), not here.

## §2 Scenarios

```gherkin
Scenario: S1 comments say what is known
  Given the six files of P1
  Then  each says MOTOR out, READ and SENSE in (proven by the PET LOAD, #26), WRITE out (not proven by a SAVE yet)   # grep, review
Scenario: S2 the setting exists in every core
  Given the core app of C128, SuperCPU, VC-20, C16/Plus4
  Then  the menu has "Datasette port": "Off (file only)" / "External datasette", and the golden menu dump shows it   # tests/coreapp/golden/menu_*.txt, tools/dev.sh test
Scenario: S3 External datasette writes the pin register
  Given "External datasette" is selected
  Then  C128/SCPU: PIN_CTRL (0x078) = 0x13; VC-20: TAPE_PIN (0x0B0) = 0x13; C16/Plus4: TAPE_PIN (0x0B2) = 0x11; "Off" writes 0   # board: register read back (trxdbg)
Scenario: S4 a real datasette LOADs
  Given a datasette on the C2N port and the setting on
  When  LOAD is typed (PRESS PLAY ON TAPE appears, PLAY is pressed)
  Then  the motor runs, the program loads   # board step per core (tester / Alex): C128 (C64 and C128 mode), SuperCPU, VC-20, C16/Plus4
Scenario: S5 off means released
  Given the setting is Off (reset default)
  Then  no C2N pin is driven; the file/streamer paths of the C64-style cores work as before   # board: existing tape tests unchanged
Scenario: S6 the gateware builds
  Then  the VC-20 sim (cores/vc20/sim/run.sh) still passes; Vivado through the pipeline closes timing   # ghdl in trx-ghdl6, pipeline run
```

## §3 Decision

**D1 (Alex, 2026-11-12):** "nobody needs to do that any more if it already works with the PET. Same device." / "Then fix the comment. Build the cores that way." The directions are settled by the PET result: MOTOR out, READ in, SENSE in; WRITE out, wired but not proven by a SAVE on real tape.

**D2 Bits.** C128/SCPU use the existing c64u `PIN_CTRL`: b0 MOTOR, b1 WRITE, b4 READ+SENSE inputs = 0x13. b2 (the streamer drives READ) and b3 (SENSE pulled) stay 0 with an external datasette. (PET and C16/Plus4 write 0x11: their WRITE bit stays 0 until a SAVE is proven - on the C16/Plus4 cassette WRITE shares P1 with the serial CLK out, so IEC traffic would reach the pin; C128, SCPU and VC-20 write 0x13.)

**D2a C16/Plus4 drives WRITE (Alex, 2026-12-05: "Ja, für den C264 core erstmal." - "yes, for the C264 core first").** The C264 writes 0x13 like
the C128: the SAVE bench (§5, 2026-12-05) shows the core's WRITE wave is the KERNAL's and LOADs back in the core's own READ path, and with 0x11 the
pin was released (`layer2_c264.v` `c2n_write_en = tp_pin[1]`), so no SAVE could reach a datasette (#86). IEC traffic on the shared P1 reaches the
pin, as on a real C16/Plus4. The PET keeps 0x11. Proof on a real tape: the #86 tester.

**D3 VC-20 and C16/Plus4 follow the PET pattern:** a `TAPE_PIN` register (VC-20 0x0B0, C264 0x0B2, same bits as PET_TAPE_PIN), inputs through two flip-flops, outputs registered in sys_clk, every pin released at 0. No file streamer in these two, so READ and SENSE are never driven. VC-20: `cass_read` -> VIA2 CA1, `cass_sw` -> VIA1 PA6, `cass_motor` = CA2 (low = on), `cass_write` = VIA2 PB3. C16/Plus4 (7501, sources: MJK 7501 page ist.uwaterloo.ca/~schepers/MJK/7501.html, zimmers 264memnio.txt): P3 MOTOR out (low = on, KERNAL convention, unmeasured), P4 READ in, cassette WRITE shares P1 with the serial CLK out (unproven), P5 not externally accessible; SENSE read at $FD10 b2 (6529 CST sense, low = pressed).

## §4 Out

- SAVE to real tape is unproven until someone saves; WRITE stays wired (D1), the scenario is not claimed.
- trx64u: its app is built in TREX/TRX64-Ultimate; it needs the same setting writing `c64u_io` 0x078 = 0x13 there. Not changed here.
- File/tapecart playback in the new cores (T58).

## §5 Built

- 2026-11-12: comments fixed (S1); C128/SCPU setting; VC-20 and C264 gateware and setting. Not measured: C16/Plus4 motor polarity (P3), the WRITE-on-P1 sharing and the $FD10 bit 2 sense come from the sources in D3, not from a measurement in this repo - S4 on the board decides.
- 2026-11-12 (Alex: "A comment should trigger NO build at all"): the comment-only fixes in gateware of cores whose gateware does not
  change otherwise (c128, c64scpu, c64u, pet layer2/io and the 13 `mono/host/top.v` copies except c264) are taken back, so the push
  builds only VC-20 and C264. Those stale "direction unknown" comments are corrected with the next real change of each file.
- 2026-11-14 board, C16/Plus4 (recorded observation, test build a050e995 from branch t214-c264-tape, not in main): SENSE ok, motor ok, READ pulses arrive, SAVE runs; LOAD: the screen goes blank and never returns. Cause open. Next: a KERNAL tape-load bench with a VICE TAP and a capture of the SAVE pulses.
- 2026-11-15, correction of the 11-14 board line (chat log of 2026-11-14 14:58-15:04 UTC, build a050e995): Alex typed `10 PRINT "HALLO"`, `SAVE "TEST"` (RECORD+PLAY), rewound and `LOAD`: the screen blanks and never returns. So the core cannot LOAD its own recording; the cassette had held VIC-20/C64 data before, which does not matter here. A short-lived entry of the same day that blamed the recording format was wrong and is replaced by this line. Read of the 264 KERNAL (kernal-318004-05, local): it calibrates on the leader (`$E939-$E98A`) and classifies each pulse by its low time against TED timer 2/3 (`$E5FD-$E68D`); the VIC-20/C64 KERNALs count only the falling edge. The READ path pin -> `$01` bit 4 is the same as the VC-20 one (`c264_core.v:119`, `:240`). The tester (GitHub #86) reports LOAD of a TAP written by the C64U TAP writer works and SAVE gives no usable data. `tb_c264_tapeload.v` proves only SEARCHING.
- 2026-11-14 tester (pre-release main-ef67ea93; recorded in this spec on branch t214-c264-tape, not in main): VC-20, C128, SCPU and PET "LOAD and SAVE"; C16/Plus4 "reads or writes nothing". S4 is therefore not closed for any core by a recorded per-core pass in main.
- 2026-11-15, C16/Plus4 parked (Alex, translated): a tester tried the READ-inverted test build (pre-release test-66f89900, branch
  t214-read-inv): it does not work either. "It goes to the back until we have a solution ... a C264 core with full debug read-along,
  and I borrow a datasette or so." Next step when resumed: a c264 debug build that records the cassette lines (READ, WRITE, MOTOR,
  SENSE, the 7501 port) into the trace ring, plus a borrowed datasette at the board. Nothing is built until then.
- **2026-11-18 - board steps closed as done (shipped and in use):** S3/S5 (Datasette port register) in the VC-20, the C264, the SCPU
  and the C128 - Alex 2026-11-15: "Under A there is nothing I would not class as DONE! That has been in the builds for days/weeks, we
  had bugs and re-tests in part"; Alex 2026-11-18, shown these steps as open: "that is old stuff that has been running for ages, we had
  this already 3-4 days ago" and "tick it off in the TODOs/specs, otherwise it shows up again with some agent" (translated).
- **2026-11-21 - the SuperCPU leaves this spec (T249):** Alex (translated): "the datasette out of the core, there is no SuperCPU
  software for the datasette." The c64scpu loses its `TAPE` define and its "Datasette port" setting; the other cores keep theirs.

### 2026-12-05: SAVE in simulation vs VICE

Bench `cores/c264/sim/tb_c264_save.v` (Verilator, whole core, real ROMs kernal-318004-05 / basic-318006-01 read from a directory at run time, nothing copied into the repository; `save_edges.py` analyses the edge file). TAPE_PIN = 0x13, SENSE low, `10 PRINT "A"` poked as the app writes a PRG, `SAVE"T"` typed into the keyboard buffer, every edge of `tp_write` and `tp_motor_on` logged in ps.

```
GHDL_IMG=a8-ghdl TB=tb_c264_save MS=1600 OUT=save PLUSARGS="+MAXMS=120000" sh cores/c264/sim/run_boot.sh $R/kernal-318004-05.bin $R/basic-318006-01.bin
python3 cores/c264/sim/save_edges.py cores/c264/sim/build/save.edges our.tap our.replay
```

- **SAVE finishes:** screen `SAVE"T"` / `SAVING T` / `READY.`; WRITE edges 85983 (24.26 s of tape), MOTOR edges at 16907.8 ms (off) and 16908.2 ms (on again, between the two blocks) and 26444.7 ms (off at the end). No WRITE edge with MOTOR off, no half period below 239.1 us (no glitch).
- **Pulses (falling to falling, TAP units of 8 cycles at 886724 Hz, as VICE's TAP chapter defines for C16):** 38054 short (54/53/55 units = 485 us), 4484 medium (107/106 = 960 us), 444+4 long (213/214 = 1920 us, the byte markers), one 555 ms gap between the blocks, header leader 16382 short pulses (7.94 s). Ratios 1 : 2 : 4 as the KERNAL's timer constants ($D0, $1A4, $34E at `$E447`-`$E45D`) say; 485 us = 2 * (208 + 7 loop cycles) at 886 kHz, so the TED timers run at the KERNAL's rate. Duty is symmetric: high 239-246 us, low 240-246 us per short half; the only unequal edge is the first one (540 us).
- **The pin level is the KERNAL's `eor #$02` on `$01` in the write routine `$E425` as is:** `tp_write = port_out[1]` (`c264_core.v:246`), one edge per timer expiry, 7501 P1 = IEC CLK out shares the line as in the real machine.
- **Loopback (item 4):** the recorded wave (leader cut to 3000 periods to save run time, tape standing while MOTOR is off) fed into the READ pin, `LOAD` typed: `SEARCHING` / `FOUND T` / `LOADING` / `READY.` at 27 s. So the core's own SAVE waveform LOADs in the core's own READ path.
- **Not reproduced:** the KERNAL's IRQ switches the motor on whenever SENSE reads low (`$CFBF`), so the bench keeps SENSE low from reset and sees MOTOR on from 120.9 ms; that is the KERNAL, not the gateware.
- **VICE (xplus4 3.10):** headless recording was not possible: the VICE tape record button exists only in the GTK menu, `-keybuf` / `-limitcycles` / the monitor cannot press it, macOS accessibility scripting is denied, and `-1 blank.tap` with the tape traps on did not attach an empty TAP. So there is NO VICE-written reference histogram. Our TAP (`save_edges.py`, version 1, machine 2, PAL, 42990 pulses) attaches in xplus4 (`TAP: .tap clock is 886724Hz`, `version: 1, system: 2`) but `-autostart our.tap` stays on a blank screen at 30M, 80M and 300M cycles, also with all pulses scaled by 2 and 0.5. With no known-good C16 TAP to run as a control this does not show that the TAP is bad; it shows that VICE's tape LOAD in this headless setup is not an established reference here.
- **Reading, no fix:** nothing in the gateware waveform differs from what the KERNAL asks for; `c264_core.v:245-247` (`tp_motor_on = ~port_out[3]`, `tp_write = port_out[1]`) and the TED timers behave as the ROM expects. One difference to the real chip stays open and is NOT the cause of the sim result: `port_out = port_data` ignores `port_dir` (`c264_cpu.v:46`; a real 7501 pin with DDR bit 0 floats high). The KERNAL sets DDR $0F before it touches the tape (measured: dir $0F from 42.78 ms), so all four tape/IEC output bits are outputs in every run here.
- **Where the board failure can still be:** the physical chain (WRITE pin level/inversion into the datasette and the recorded flux read back), the app (`TAPE_PIN` b1 gating of a050e995), or the motor/sense behaviour around `FOUND` (the KERNAL stops the motor 9.5 s there with the tape standing, `10.1 s` off, `19.6 s` on in the loopback). The next step is a board capture (the c264 debug build of the 11-15 entry) of WRITE and READ against this edge list.
- Not checked: SAVE of a longer program, the double-clock case with the screen on, a real datasette, a VICE-written TAP.
- **Cause found on reading the app (coordinator, 2026-12-05):** `cores/c264/app/desc.toml` wrote `TAPE_PIN` 0x11 with `External datasette`, so b1 was 0 and
  `layer2_c264.v` released the WRITE pin (`c2n_write_en = tp_pin[1]`): the KERNAL's wave never left the board. D2a: the C264 writes 0x13.

