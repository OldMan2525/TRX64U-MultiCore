# T241 — SuperCPU releases show on the C64SCPU core the picture their CPU wrote (GitHub #108)

**Status:** DONE (2026-12-12, Alex: "close it"): the #108 picture fixed for 0.2.1; #135 (scpu5 d, scpu6 bigr) fixed by D6, proven in the machine sim, merged with #329; board check Metal Dust and Boom OK. The board measurement of scpu5 d and scpu6 bigr was not made (the T241.1 suite is lost, §5). PROPOSED 2026-11-19 (Alex).
**Repo:** TRX64U-MultiCore — the core `cores/c64scpu/` (`scpu_mem.v`: register file, memory map, mirror queue; `scpu_cache.v`), its
benches `cores/c64scpu/sim/`; the debugging tools `tools/dis65816` and `tools/emu816`.
**Number:** T241.
**Origin:** GitHub issue #108 (a tester; release 0.2.0, C64U, core c64scpu): "A large number of demo/repacks for SuperCPU are buggy",
"Texture bugs, thinks bad memory management"; programs CSDb 5043 (Boom +4 [scpu ramdisk], DMAgic, 1999) and CSDb 210475 (Boom +2 [1581],
SuperCPU release, linked by Master). Comment on the issue: "poke 53375,0 : poke 53364,0 : poke 53374,0 not pass in the core, but pass in vice".
Alex, 2026-11-19 (translated): "Do you have an idea why that could be?" - "It could be that Master packed them" - "copy the tools! We need them
for debugging."
**Depends on:** T182 (the core), T208 (mirror queue, BA write hold), T217 (the PRG start bench `cores/c64scpu/sim/run_prgrun.sh`).
**Milestone:** M2.

Open (one line, as in the TODO table): Done 12-12: D6 fixes merged (#329), sim proof; board Metal Dust, Boom OK; suite lost, no board scpu5/scpu6

---

## §1 The problem

- **Who:** testers who run SuperCPU releases (cracks, repacks) on the C64SCPU core.
- **What happens:** the photo on #108 shows the DMAgic intro of Boom +4. The outline of the logo and of the picture is there; the pixel
  data (character set or bitmap) is wrong. Read as: the VIC shows C64 RAM that does not hold what the 65816 wrote into its SRAM. Not measured.
- **Known from the code (2026-11-19):**
  - The registers equal VICE line by line: `$D074-$D077` act only with the hardware registers on (`scpu_mem.v:430`, VICE `scpu64mem.c:701-708`);
    the mirror table and its index (`scpu_mem.v:148-160`, VICE `scpu64mem.c:81-86` and `:1472-1475`); the speed (`scpu_mem.v:107`, VICE
    `scpu64mem.c:734`, `:742`). In the comment's order (`$D07F`, `$D074`, `$D07E`) both ignore the `$D074` write. What remains is "hardware
    registers on": 20 MHz whatever the switch, the map index bit `hw`, the vector reroute (`scpu_mem.v:140`).
  - "Hardware registers on" sends every emulation-mode IRQ through the SuperCPU ROM's handler (vector `$F8:FFFE` = `$FC94`), read with
    `tools/dis65816` on 2026-11-19. Metal Dust (T208) never ran this path (native mode, its own vectors). The handler depends on the ROM:
    - CMD 1.40 (`scpu-dos-1.4.bin`, 128 KiB, SHA-256 `6a13f11188990a5a...`; the board's `/SD/cores/c64scpu/roms/scpu64.rom`, Alex:
      "the original"): `JML $00FC14`; saves `$D0B2` and `$D0BC`, `STA $D073`, `STA $D0BF`, `STA $D07F` (registers off), KERNAL IRQ `$FF48`
      with its return at `$FCB0`: `STA $D07E`, `$D0BC` and `$D0B2` restored, `RTI`. The program's IRQ code runs with the registers off.
    - VICE's own replacement ROM V0.07 (64 KiB, SHA-256 `1ca7732d7d61d1e6...`, what VICE ships): `JML $008054`; builds code on the stack
      and switches `$D07E`, `$D0B7`, `$D0B6`, `$D07F` around the KERNAL's `JMP ($FFFE)`.
    VICE run with its own ROM and the board with CMD 1.40 do not run the same handler.
  - A deviation from VICE, read from the code: a write to `$D200-$D3FF` (the SuperCPU's I/O RAM) lands in VICE only with the hardware
    registers on (`$D27E` always) and only in the SuperCPU's SRAM (`scpu64mem.c:838-855`); here it lands always (`scpu_mem.v:193`) and,
    because its class is a RAM write inside the mirror window, also in the C64 RAM at `$D200-$D3FF` (`scpu_mem.v:220`). ROM V0.07 writes
    there in its reset and RAM test (`$F8:815D-81EE`), not in the IRQ path; CMD 1.40's IRQ path above writes none of it.
  - Boom +4's packed file holds `SEI; STA $D07A; LDX #$FF; TXS` as plain bytes (a program start; `$D07A` = software 1 MHz); the decruncher
    before it runs at 20 MHz. A byte scan found `DEC $D0B6` in Boom +2's file; S1 showed it is inside the packed stream, not code: the program never writes
    `$D0B6`.
- **Parts:**
  - **P1** What the programs do: SCPU registers in their order, speed, mirror mode, VIC bank and graphics addresses, how they are written
    (STA, long, MVN/MVP; at 1 or 20 MHz), SuperRAM use; whether the releases linked by Master share one loader.
  - **P2** Where the core parts from VICE: SRAM bank 0 against C64 RAM over the VIC's ranges while the intro shows, lost mirror writes;
    the comment's POKE line.
  - **P3** The fix, with Metal Dust (T208) unchanged.

## §2 Scenarios (proposed 2026-11-19; Alex's confirmation open)

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | Master's Boom +2 depacked and read (D1): the items of P1, each compared with the core's code and VICE | `tools/emu816` (depack), `tools/dis65816` (listing) | Mac; program data only outside the repository |
| S2 | P2 | Only to confirm what S1 leaves open (D1): Boom runs in the core's simulation with the real ROMs until the intro shows: SRAM bank 0 equals C64 RAM in the VIC's ranges | the `run_prgrun.sh` path (real ROMs) | local bench, never in CI |
| S3 | P2 | The comment's POKE line typed in BASIC: the machine returns to READY | same bench | local bench |
| S4 | P3 | Both Booms show their intro and run; Metal Dust unchanged | board step | board, Alex |

## §3 Decision

- **D1 (Alex, 2026-11-19): read first, simulate only to confirm; Master's Boom only.** Translated: "Wait - and what if you did NOT have
  the sim, but disassembled the game code, i.e. A, and then looked at what happens? That is how we found what was stuck in Metal Dust
  too." - "And it is enough to understand Master's Boom, so only one Boom for now." Master's release is CSDb 210475 (Boom +2 [1581],
  SuperCPU); the photo on #108 shows the DMAgic intro of CSDb 5043, which the tester names beside it ("or").

- **D2 (Alex, 2026-11-20): the fix does not go to `main`.** Translated: "T241 SuperCPU bug not to main please. I do not want to
  discourage [a contributor]." The branch `t241-rmw` keeps the fix and its benches (run 2535 green, §5); it is not merged and not deleted.
  The GitHub export holds T241 (Alex, 2026-11-20, translated: "Then do it with the drop list. I must write with him first."): its spec
  and todo files and its TODO rows (T241, T241.<n>) stay as GitHub `4febf035` has them, and a commit that changed only them is not
  exported (`tools/github_snapshot.py`, `HOLD_*`). The export stops on a message naming T241 or the issue #108, a new line naming
  T241 (or #108 in the docs and the release notes' text), a path naming T241, a `HOLD_CHECK` phrase, and a commit or merge that drops
  or moves a held row. 19 scenarios and 4 probes tested by an agent (2026-11-20). Alex lifts the hold.

- **D3 (Alex, 2026-11-20): T241 goes to GitHub and into `integration`; D2 is lifted.** Translated: "T241 can come along now; get it
  ready, i.e. a branch, and then into integration too, please." The branch `t241-scpu` on GitHub carries the fix of `t241-rmw` and the
  bench of `t241-bench` (S2); `integration` gets it by Alex's merge (T239.1 D15).

- **D4 (Alex, 2026-11-21): one clean branch on the T241 core, with the debug parts and the fixes.** Translated: "I would like you to work
  concentrated on a working core now ... on a branch, clean ... and since the HDMI fault only came between 241 and 248, I think I would like 241
  as the base, gladly with the debug stuff you just built in for good, and then fix the problems found." Then: "In T241 there are NO
  dropouts. That is the baseline. Build the CPU and RAM fixes in there." The branch `t241-scpu-fix` starts from `integration` (its c64scpu
  gateware and application are the T241 core's, `f5916393`; only benches differ, compared 2026-11-21) and takes: S2 (PR #120), T249 (no
  datasette), T250 (Ethernet, memory over REST), the taken-branch rule (§5, 2026-11-21) and the 20 MHz memory path (T241.1 scpu6: the CPU
  fixes and the RAM fix). T248 stays out.

- **D5 (Alex, 2026-12-11): #135 goes into 0.3.2 as an analysis.** Asked whether #135 (scpu5 d: raster interrupt one cycle early;
  scpu6 bigr: first sweep 676 PHI2 cycles slower, cache misses) goes into 0.3.2 although its issue says 0.4.0. Alex (translated): "well,
  finding out what it is would be nice." 0.3.2 carries the cause of both differences, read from the code and confirmed in a bench (D1);
  whether and when the fixes follow is decided with Alex once the causes are known.
- **D6 (Alex, 2026-12-12): both fixes are built for 0.3.2.** Asked with the two causes of the second pass (scpu5 d: `s816_cpu.vhd:502` gates IRQ and
  NMI with `RDY_IN_DELAYED`, so an interrupt is not taken after a held last cycle; bigr: the first sweep's cold misses) and the note that no known
  program notices either: build the scpu5 d fix (emulation mode: IRQ/NMI taken after a held last cycle, as the 6510 and VICE; about 15 lines in
  `tools/scpu_vendor816.py`), the bigr fix (a next-line prefetch for sequential data reads, about 25 FF), or none (0.4.0). Alex: both.

## §4 Out of scope

Open.

## §5 Building

### 2026-11-19: the 65816 tools copied (Alex: "copy the tools! We need them for debugging", translated)
- `tools/dis65816` (flow-following W65C816 disassembler with e/m/x tracking and a KickAssembler rebuild proof) and `tools/emu816` (W65C816
  instruction-set interpreter with a 6502 mode and an REU model; no SuperCPU registers, no VIC, no timing), copied from another of Alex's
  projects. Left out: that project's program configs and its run script. Changed: no absolute paths (the GitHub export refuses `/Users/...`);
  `--verify` finds KickAssembler by `--kickass`, `$KICKASS_JAR` or `/Applications/KickAssembler/KickAss.jar`.
- Unit tests in this repository: emu816 95 tests OK, dis65816 45 tests OK (Mac).
- Listings and depacked bytes of a program are its data: written outside the repository; `/analysis/` (dis65816's default output) is in
  `.gitignore`.

### 2026-11-19: Master's Boom on the board (Alex, video IMG_0501.MOV, kept outside the repository)
- Core c64scpu, CMD 1.40 ROM. This release has no intro. The game starts
  and plays (the score rises from 0003346 to 0004474 in the last 15 s), but "it stutters hard and then everything crashes".
- Read from the frames (1 and 3 per second, the last 24 s): the top HUD changes from frame to frame - the "PLAYER1" label above the score
  is missing in some frames, the HUD text is doubled sideways in others (the HUD row shown with the playfield's X scroll). At about 111.8 s
  of the video the picture freezes: the HUD boxes change colour (the raster colour splits stop), one enemy sprite stays over the HUD line,
  nothing moves. Read as: the raster IRQs come at the wrong time, then the IRQ chain dies or the CPU runs off.
- So the symptom of this program is IRQ timing and a crash, not wrong pixel data like the DMAgic intro of the photo on #108. Agent A
  (S1) got the observation and reads the game's IRQ side with the same weight.

### 2026-11-19: the comment's POKE line on the board (Alex)
- At READY, `POKE 53375,0:POKE 53364,0:POKE 53374,0` clears the screen and prints `READY.`; the cursor blinks and typing works.
  A cleared screen with `READY.` is BASIC's warm start (the path of STOP/RESTORE or a BRK through `$0316` = `$FE66`: RESTOR, IOINIT,
  CINT, `JMP ($A002)`), not the plain `READY.` under the typed line. This is what "not pass in the core" means.
- Read with it: after `$D07E` the next emulation-mode IRQ goes through the CMD 1.40 handler (`$FC94` = `JML $00FC14`), and with the
  hardware registers on `$E000-$FFFF` reads class KS (SRAM bank 1 `$6000-$7FFF`, the kernal shadow) instead of KT (bank 1
  `$E000-$FFFF`): `scpu_cfgtab.txt` rows `0x07` and `0x27`, equal to VICE (`scpu64_kernalshadow_read` = `mem_sram[0x8000 + addr]`,
  `scpu64mem.c:406-410`). Somewhere on that path the core reaches the warm start; the handler wrote `$D07F` before the KERNAL IRQ, so
  BASIC goes on with the registers off. Where exactly is open (S3).
- Alex on CSDb 5043 (translated): "the problem in the other version is, in my opinion, the intro". The two releases show two symptoms:
  the DMAgic intro's pixel data (photo on #108), Master's game timing and freeze (video above).

### 2026-11-19: the DMAgic intro (CSDb 5043) on the board (Alex, video, kept outside the repository)
- Alex (translated): "The intro is 'broken' .. in my opinion that points to a timing error with the VIC."
- Read from the frames (2 per second, 8.8 s): the outline of the "DMAgic" logo stays; its fill and the whole picture below change from
  frame to frame (bars, dots, a black block, half-drawn rows). Wrong data that stays put would look the same in every frame; this moves.
- A mechanism in the core that fits, read from the code, not measured: the 65816's memory is the DDR2 behind an 8 KiB cache; a cycle whose
  line is not in the cache withholds the CPU's enable (`ok`/`mem_ok`, `scpu_mem.v:392-404`), counted in DEV_CYC ("the deviation from the
  original", register page `0x064`, `c64scpu_regs.v`). At 1 MHz the enable is the PHI2 pulse (`tick = ce_raw`), so a withheld enable costs
  a whole PHI2 cycle; the real SuperCPU (SRAM) and VICE have no such wait. Code that races the beam drifts against the VIC. No application
  path reads DEV_CYC or the cache counters today.

### 2026-11-19: S1 - Master's Boom read statically (agent A; listings and data outside the repository)
- Stage 1 `boom scpu!` is a Pucrunch stage (depacked in `tools/emu816`, 6502 mode, from `$080D` to `JMP $510A`). Stage 2 reads `boom datas`
  through the KERNAL (OPEN/CHKIN/BASIN) and depacks it with `STA [$FD],Y` into SuperRAM banks `$02-$09`, then runs `$1087`:
  `STA $D07E; STA $D077; STA $D07F` (registers on, mirror everything, registers off; checked in the bytes),
  `$D011 = $1B`, BASIC menu "(M)IT/(O)HNE INTRO". The RAM-disk loader copied to bank `$20` moves each file into bank 0 with MVN at 20 MHz
  (`STA $D07B`, `$01 = $34`), then `STA $D07A`: the game and all its IRQs run at 1 MHz, emulation mode, hardware registers off. No access
  to `$D200-$D3FF`.
- IRQs (level engine "02", setup at `$56A4`, checked in the bytes): RAM vectors `$0314 = $5748`, `$FFFE = $5743`; per frame an IRQ at line
  `$57` (sprite pointers, `$D016` playfield scroll), 1-7 sprite multiplexer IRQs, and one at line `$D9` (`$588C`) that sets `$D016 = $18`
  for the HUD and then runs the whole game logic inside the IRQ until `RTI` at `$5B35`. It has to end before line `$57` of the next frame,
  about 182 lines (about 11,500 PHI2 cycles at 1 MHz). The CMD ROM's IRQ path is not used while the game runs.
- Fits the video: if the core's 1 MHz CPU is slower than a 6510, the logic IRQ overruns, the next frame's IRQs come late (HUD with the
  playfield's scroll, multiplexer rows late, a sprite left on the HUD) until the chain dies. Mechanism candidate, read not measured: the
  withheld enables of DEV_CYC (entry above). Open: a measurement of DEV_CYC / the cycles from `$588C` to `RTI` per frame on the core.

### 2026-11-19: 1 MHz timing on the board (Alex)
- `T=TI:FORI=1TO5000:A=I*I+A:NEXT:PRINTTI-T`, PAL, screen on: C64 core of Gideon's firmware 3.15a **1865**; this core after `POKE53370,0`
  (software 1 MHz) **1871** (+0.3 %). Plain code at 1 MHz runs at the C64's speed here: the withheld enables do not make it slow. The
  mechanism of the DMAgic entry above is not the cause for code like this; the run had the reset mirror mode (`$0200-$FFFF`) and no sprites.
- Same line after setting Master's mirror mode `$D077` (mirror everything) under `SEI` (`$C000`: `SEI; STA $D07E; STA $D077; STA $D07F;
  CLI; RTS`, then `NEW`): **1716**, 8 % less than the C64 core. A real SuperCPU and VICE run 1 MHz at the C64's speed whatever the mirror
  mode, so this is a deviation of the core, in the mode Master's Boom plays in. Open: whether the CPU really runs faster (cycles the VIC
  takes, e.g. badlines, not taken from it) or the jiffy clock loses ticks (IRQs lost); a stopwatch tells them apart (the C64 needs 31.1 s).

### 2026-11-19: a contributor's patch on #108 (`scpu-d07x-ungated.patch`), read
- It drops the hwenable gate of `$D074-$D077` (`scpu_mem.v:430`: `optim` written whatever `hw`) and changes the bench's VICE model
  (`tools/gen_c64scpu_speed.py`, class `Vice`) the same way, so the bench keeps passing without checking VICE any more.
- VICE gates these writes (`scpu64mem.c:701-708`, `if (mem_reg_hwenable)`), and T182 decided "only with hwenable" (T182 line 258).
- Effect on what T241 found: Master's Boom sets `$D077` with the registers on (`$1087`), so nothing changes for it; the comment's POKE line
  would switch to "mirror `$8000-$BFFF` only" (the BASIC screen at `$0400` is no longer written to the C64 RAM) and still end in the warm
  start. A C64 program that writes the VIC's mirrors `$D074-$D077` (for example a loop over `$D000-$D0FF`) would change the mirror mode.
- Follow-up in the same mode (Alex, board): the timing line again, **1712** jiffies (28.5 s) against a stopwatch of about **30.2 s**
  (the C64 core: 31.1 s): the jiffy clock loses about 6 % of its ticks, and the program runs about 2-3 % faster than on the C64 (the
  stopwatch's error is a few tenths). Stores are right: `A=0:FORI=1TO5000:A=A+1:NEXT:PRINTA,I` prints `5000 5001`. Read-modify-write in
  zero page is right outside IRQs: 51,200 x `INC $FB` with carry into `$FC` (`$C100`) leaves `0 200`. (A `BREAK` and a `?SYNTAX ERROR`
  on the photos came from typing errors, not from the core.)
- So the deviation sits in what mirror-everything changes at 1 MHz around interrupts and VIC cycles: lost or skipped IRQ ticks, and
  cycles the VIC should take that the CPU keeps. Next: a bench in the core's simulation that shows where (S2 under D1).

### 2026-11-19/20: S2 - the mirror-everything bench (overnight agent) and its review (read-only agent)
- The bench: branch `t241-bench` (on Gitea, commits 88afc905f, f7fef04ae, ca3d5b062; on GitHub in `t241-scpu`, D3): `tools/gen_c64scpu_irqmir.py`,
  `cores/c64scpu/sim/{tb_irqmir.vh,run_irqmir.sh,check_irqmir.py}`. Four phases at software 1 MHz with the display on: A0/A1 reset mirror
  mode `$C7`, IRQs masked/on; B0/B1 mirror everything (`SEI; STA $D07E; STA $D077; STA $D07F`), IRQs masked/on. IRQ: CIA1 timer A,
  latch `$4025`, vector `$01:FFFE`. Two synthetic programs ("simple"; "kernal", shaped like the KERNAL IRQ and BASIC arithmetic).
- Measured, PHI2 cycles: simple A0 234,946 / B0 234,855, A1 791,791 / B1 792,062; kernal A0 361,968 / B0 362,019, A1 1,217,547 /
  B1 1,217,628. In every IRQ phase underflows = IRQ edges = vector pulls = handler entries = the jiffy byte (48 simple, 74 kernal).
  VIC cycles the CPU kept: 0. The bench's checker exits 1 on +1/+2-cycle start offsets of its model, not on an A/B difference.
- The review, with evidence: B really is mirror everything (`scpu_mem.v:430`, `:148`, `:158`; zero-page and stack stores go to the C64
  bus only in B, `fwd1 wk3` in the logs); software 1 MHz holds in all phases (`scpu_mem.v:107`, `:403`, `:410`). With the registers off
  the board's IRQ runs the plain KERNAL through `$01:FFFE` = `$FF48` (the boot copies `$F8:0359-$0374` to `$01:FFE4-$FFFF`); the CMD
  wrapper of §1 runs only on the rerouted path, with the registers on. The bench uses the same bus classes as that path.
- What the bench does not cover: no DDR2 back-pressure (the model accepts every write at once; `ram_hold`, `n_wlost`, `dev_cyc` never
  loaded); 61 cache misses against real BASIC and KERNAL conflict misses; and the board's mode A was never measured: CMD 1.40 writes
  `$D077` itself on its cold path (`$F8:038A` to `$F8:04A6`) when the DDR2 signature at `$01:6100` differs, so a power cycle gives `$C0`
  and a core reset with the DDR2 kept gives `$C7`. The 1871 run may already have been in `$C0`.
- Read from the RTL: no condition here makes B lose jiffies and run faster at once. Every board-only effect withholds `core_ce` or
  lowers RDY and only adds PHI2 cycles; an IRQ is lost only when its ack comes more than 16,422 cycles late, which slows the run by the
  same time. So the board pair "TI about 6 % slow, loop 2-3 % faster" needs another cause.
- Two leads, read next (readers A-C, 2026-11-20): (1) with the registers on, an emulation IRQ is rerouted to `$F8:FFFE` = `$FC94`, but
  `$E000-$FFFF` then reads the KS shadow, which the boot fills from `$F8:8000-$9FFF` and which is zero at `$FC00-$FCE1`: the IRQ would
  fetch `BRK`. The comment's POKE line runs with IRQs on (the warm start above), and the game's `$1087` sequence has no `SEI`. (2) The
  warm start runs IOINIT, which loads the NTSC latch `$4295` when `$02A6` = 0: TI at 57.8 Hz would give 1712-1716 jiffies in 30.2 s.

### 2026-11-20: readers A-C - the IRQ path with the registers on, the warm start, the latch, the game (read-only; listings outside the repository)
- Lead (1) above is wrong. RESTOR runs at every reset (KT `$FCF8`), every warm start (`$FE66`) and through `$FF8A`. It writes `$D07E`
  at KT `$FD15` and goes on in the shadow at `$FD18`; the loop at KS `$FD24-$FD37` copies `$F8:FBE0-$FCC7` to `$01:FBE0` and to the
  shadow at `$01:7BE0`. So KS `$FC94` holds `JML $00FC14` before any IRQ (read in the board's ROM at `$F8:9D24`). With the registers on, an IRQ runs the CMD handler of §1, as VICE does with this ROM
  (`scpu64mem.c:1741-1744`); an NMI goes through `$FC8C` to the same handler and `JMP ($0318)`. No deviation of the core was found on
  this path. The core has no RAMLink flag (`$DF7E`/`$DF7F`, VICE `scpu64mem.c:1152-1162`, `:1743`); it matters only with a RAMLink.
- The comment's POKE line, why the warm start: the line ends with `$D07E` (registers on). BASIC ends a direct-mode line with
  `JMP $E386` (`$F8:A854`). With the registers on, `$E000-$FFFF` reads the shadow. CMD 1.40's shadow holds `STA $D07F; RTS` at
  `$E383-$E386`, where its KERNAL holds `LDX #$80; JMP ($0300)`. The `RTS` returns through stale stack bytes. After a cold boot they
  lead, by reading, through `$A67A` (CLR) to KS `$E39D` = `$00`, a `BRK`. The `BRK` goes through `$FC94`; `$FF48` sees B=1 and jumps
  through `$0316` to `$FE66`, the warm start. VICE with CMD 1.40 takes the same path. VICE's own ROM V0.07 has a shadow equal to its
  KERNAL except `$FDFC-$FDFE`; its `$E386` is `LDX #$80; JMP ($0300)`, so BASIC prints `READY.` there. The two runs differ by the ROM,
  not by the core.
- Lead (2) above is wrong as written. The whole ROM writes `$02A6` once: CINT at KT `$FF68`, which only the cold start calls. A warm
  start runs IOINIT, which loads the latch the cold start chose. CINT is the stock routine (KT `$FF5B`, byte for byte): it sets the raster compare to line 311, clears the screen, waits for `$D012` = 0 and reads the compare
  flag. On a C64 at 1 MHz the clear takes more than a frame, so line 311 always passes before the poll ends. CMD 1.40 runs CINT at the
  switch's speed: its reset path in the shadow writes `$D07B` (KS `$FCFD`), and nothing writes `$D07A` before CINT. At 20 MHz the clear
  takes about 2,000 PHI2 cycles (reader B's estimate from the write rules, not measured). If the poll then starts before line 256, it
  ends at line 256 with the flag clear: `$02A6` = 0, and IOINIT loads the NTSC latch `$4295` (57.80 Hz). This is the ROM's code at the
  ROM's speed, so VICE would do the same; the result depends on the raster line at which CINT starts. Not known: whether a real
  SuperCPU hits it.
- Against the board numbers: the 1871 run fits the PAL latch. The 1716 run came after the `$C000` routine, which ends with the
  registers off and calls no IOINIT. Without a reset between the two runs the latch was still PAL. So the NTSC latch explains the 1716
  run only if a cold boot came between them (then 1712 jiffies take 29.62 s; the stopwatch read about 30.2 s). The order of resets on
  the board is not recorded.
- Master's Boom (reader C): the `$1087` sequence runs once per boot, with IRQs on and only CIA1 timer A enabled. An IRQ in its window
  (2-6 PHI2 cycles out of 16,422) runs the CMD handler and returns; it changes nothing. During play the game uses raster IRQs only. It
  never reads `$02A6`; its `CMP $D012` loops (`$1392`, `$1D52`, `$1DDF`) wait for multiplexer lines. At 1 MHz a cache miss costs a PHI2
  cycle only when it queues behind another DDR2 job; by count it cannot break the tightest raster deadline (the `$57` handler: about 29
  cache lines, slack at least 157 cycles). The glitch frames above (HUD with the playfield's X scroll, "PLAYER1" missing) match the
  `$D9` handler not running in that frame: one IRQ of the `$57` -> multiplexer -> `$D9` chain was lost. An overrun of the game logic
  would look the other way round (playfield in the HUD's scroll and colours, HUD right). The freeze is not explained.
- Next: one board run that measures, over a fixed number of PHI2 cycles (CIA2 timers chained), in the reset mirror mode and in mirror
  everything: CIA1 timer A underflows (counted by CIA1 timer B), IRQ handler entries (a counter in the `$0314` chain), the TI delta,
  loop iterations, `$02A6` and the latch. It tells lost IRQs from lost TI increments from an NTSC latch, and a faster CPU from a slower
  clock, without a stopwatch.

### 2026-11-20: reader D - the DMAgic intro read statically; cause found: no read-modify-write write in emulation mode
- The release (CSDb 5043): a BASIC start, a pure 6502 decruncher at the switch's speed, then the intro at `$0840`. The intro writes
  `$D07A` (software 1 MHz) and runs in emulation mode with the registers off, pure 6502 code. It uses VIC raster IRQs only: four
  handlers in a chain (lines `$10`, `$7A`, and `$88`/`$89` as a double IRQ with a jitter fix and timed splits). Each handler
  acknowledges with `ASL $D019`.
- The cause, read from the code: the 6510 writes the unmodified byte in the modify cycle of a read-modify-write instruction, then the
  new byte. VICE's 65816 does the same in emulation mode (`65816core.c:888-890` abs, `:1032-1034` abs,X, `:500-502` dp, `:584`
  dp,X). The core's 65816 makes that cycle an internal one without a write (`s816_mcode.vhd:139`, `:1036`; write enable only for
  OUT_BUS other than 000, `s816_cpu.vhd:464-469`). So `ASL $D019` writes only the shifted byte, whose bit 0 is 0. The VIC clears the
  raster flag only from bit 0 of a `$D019` write (`registers_scaled.v:1543-1544`). The IRQ is never acknowledged; it comes again after
  every `RTI` or `CLI`, and the chain runs back to back instead of at its lines. The VIC mode writes land on wandering lines: the
  logo's colour RAM over a text mode, the picture on #108.
- Reproduced on a stock PAL C64 (c64re runtime): the intro with its two acknowledging instructions moved to an address without
  effect, same cycles. At line 100, `$D011`/`$D018`/`$D016` change 37 times in 50 frames (unchanged intro: never). The frames show
  the kind of picture of the photo.
- Master's Boom acknowledges with `INC $D019` in its level engine (five places): the same cause fits its HUD faults, the stutter and
  the freeze. Not checked further.
- Why no bench caught it: every IRQ bench of this core acknowledges with a load and a store (`tools/gen_c64scpu_irq.py`,
  `tools/gen_c64scpu_mdust.py`).
- Ruled out for the picture (reader of the write path, 2026-11-20): the DDR2 write FIFO. The C64 RAM is four pinned block-RAM slots
  (`NSLOT(4)`, `PIN(1)`, `c64_mem_c64scpu.v:71`); every write lands in its slot in its own clock, and a refused FIFO push only misses
  the DDR2 backup (`c64scpu_ramd.v:129-135`, `:192-198`). Cache waits give at most a cycle of jitter in the intro's timed parts.
- The fix (on the branch `t241-rmw`; not merged, D2): in emulation mode the modify cycle of every read-modify-write instruction writes the byte read
  before, as VICE models the W65C816S; native mode and the cycle counts stay as they are. It goes into the generator
  `tools/scpu_vendor816.py`, which writes `s816_cpu.vhd`. Built on the branch `t241-rmw`; proof on the board: a routine that waits for
  the raster flag, runs `ASL $D019` and reads bit 0 of `$D019` back prints 0 on a C64 and 1 on this core today.

### 2026-11-20: the fix on branch `t241-rmw` - in emulation mode the modify cycle writes the byte read
- What changed: `tools/scpu_vendor816.py` (function `rmw_write`, one more item in its list of changes against upstream) makes
  `cores/c64scpu/cpu/s816_cpu.vhd`. `--check` prints "ok: cores/c64scpu/cpu is what tools/scpu_vendor816.py makes". The SNES copy
  `cores/snes/rtl/65C816` and the microcode `s816_mcode.vhd` are unchanged.
- The rule: with EF = 1, the row of a read-modify-write instruction with STATE_CTRL 110 and VA 00 is a write (`RMW_DW`). D_OUT is DR,
  the byte latched at the enable of the read before it. WE is 0, VDA is 1, the address increment is 0. The row's own increment is 01:
  without the override the write would go to the read's address + 1. With EF = 0 the cycle stays internal. VICE makes no store there
  either (`LOAD_LONG_DUMMY` is a clock without an access, `scpu64cpu.c:407`).
- The opcodes, from VICE: the store `if (reg_emul) STORE_LONG(ea, var)` is in the four load macros of the read-modify-write
  instructions, `65816core.c:500-502` (dp), `:584` (dp,X), `:888-890` (abs), `:1032-1034` (abs,X). The dispatch (`:2623-3624`) uses
  them for ASL, ROL, LSR, ROR, DEC, INC in all four modes and for TSB, TRB in dp and abs. `TRBTSB` (`:2412-2427`) calls the same load
  macro, so TSB and TRB write the byte read too. These are 28 opcodes: `$06 $0E $16 $1E`, `$26 $2E $36 $3E`, `$46 $4E $56 $5E`,
  `$66 $6E $76 $7E`, `$C6 $CE $D6 $DE`, `$E6 $EE $F6 $FE`, `$04 $0C`, `$14 $1C`. They are upstream's MLB list (`rmw` in
  `s816_cpu.vhd`); the condition uses that list. The accumulator forms access no memory.
- The rows, decoded from the 53-bit words (field order of `s816_pkg.vhd`, the generator's `FIELDS`) and walked state by state with
  EF = 1: each of the 28 opcodes visits exactly one row with STATE_CTRL 110 and VA 00. It is state 5 for dp and abs
  (`s816_mcode.vhd` lines 59, 75, 123, 139, 187, 251, 331, 395, 587, 651, 843, 907, 1611, 1675, 1867, 1931) and state 6 for dp,X and
  abs,X (lines 204, 268, 460, 524, 716, 780, 972, 1036, 1740, 1804, 1996, 2060). The row before it is the 8-bit read (STATE_CTRL 110,
  VA 10, increment 0). The row after it writes the new byte (increment 0, last cycle). Neither row changes AA, DX, AB or DBR
  (ADDR_CTRL 0, IND_CTRL bit 1 = 0, LOAD_DKB 0): the write goes to the read's address. The other rows with STATE_CTRL 110 and VA 00
  are PHA, PHY, PHX state 1 (lines 599, 743, 1767); their opcodes are not in the list.
- Cycles with EF = 1, from the walk: dp 5 (6 with DL not 0), dp,X 6 (7), abs 6, abs,X 7, as on the 6510 and in VICE. No state is added.
- The write on the bus, read in the code (no run). `cpu65816_c64scpu.v`: bus_cyc is VDA (`:142`), wr_cyc is set (`:143`), address
  and data go to the C64 bus when the class forwards the cycle (`:190-192`). In a write D_IN is D_OUT (`:209`), so DR keeps the byte.
  A write is not held by RDY (`:149`), as the write cycles of a 6510; the internal cycle was held. `scpu_mem.v` decides as for a store
  to the same address (`:174-235`): I/O is WK_BUS, PHI2-synchronous (`:240`), at 20 MHz under the BA hold of I/O writes (`:369-373`).
  Bank-0 RAM is SRAM through the cache's write-through (`:247`); in the mirror range at 1 MHz also the C64 RAM in the same PHI2 cycle
  (`:220-221`), at 20 MHz through the mirror queue and the write buffer (`:248-253`, `:341`). Hardware registers are WK_INT (`:426`).
  `$00`/`$01` is the port (`cpu65816_c64scpu.v:196-202`): an RMW on `$01` writes the port twice, as on a 6510.
- So the new cycle is an ordinary write: one cycle, the read's address, the byte read. At 1 MHz it takes the one PHI2 cycle the
  internal cycle took. At 20 MHz the instruction keeps its cycles, but the write costs what a store of its class costs, as in VICE
  (`store_long`, `scpu64cpu.c:353-361`; the VIC store `scpu64io_d000_store`, `scpu64mem.c:884-904`, stretches every store): one more
  PHI2-synchronous access for I/O, one more write-buffer wait for mirrored RAM. Unmirrored SRAM: the new byte waits for the DDR2 job
  of the byte before it (`wbusy`), counted in DEV_CYC, as every back-to-back SRAM write.
- The bench case (`tools/gen_c64scpu_irq.py`, `cores/c64scpu/sim/run_irq.sh`, new `cores/c64scpu/sim/check_irq.py`). Phases 7-9:
  emulation mode, hwenable off (the vector at `$01:FFFE`, as phase 3), a VIC raster IRQ at line `$80`. The handler counts in 16 bits
  and acknowledges with `ASL $D019` at software 1 MHz (the intro's case), `INC $D019` at 1 MHz (Master's Boom's case), `ASL $D019` at
  20 MHz (the other bus path). Each phase lasts 40,000 PHI2 cycles (2.03 PAL frames). Verdict `$0327`-`$0329` = `$AA` for 2..3 handler
  runs: each IRQ once a frame. Without the write the flag stays set: the IRQ is taken again in the last cycle of every RTI
  (`s816_mcode.vhd:538`, `s816_cpu.vhd:496`, `:508-510`), so the main program runs no further instruction. It stops in phase 7,
  `$0327`-`$0329` stay `$00`, and every later expectation fails.
- Write counts: `check_irq.py` counts the tb's `mark|n|cycle|frame` lines, one per completed 65816 write to `$00:0B00-0B03`
  (`tb_c64scpu.v:183-185`). Emulation mode, 20 MHz: `LDA #$41; STA $0B02; ASL $0B02` = 3 writes to `$0B02`, `$82` in the C64 RAM
  (+EXPECT). Native mode: `SEP #$20; LDA #$7F; STA $0B03; INC $0B03` = 2 writes to `$0B03`, `$80` at `$03:0030` (+DEXPECT). The
  native case is 8-bit, so it walks the same rows as the emulation case; only EF differs. The old core never gets here (0 writes): it stops in phase 7.
- The run is 900 ms of machine time (was 800): the program ends at about 755 ms by count (740,000 PHI2 cycles of phases). The two
  controls fail where they failed before (the rerouted phases, the native phases and the S3 block); `ok` now also needs the counts.
- Light checks run on the Mac: the generator writes its program (tail 1,398 of 2,048 bytes, native image 574 of 1,536); the new code
  read back with `tools/dis65816`; `check_irq.py` on two made-up logs (3 and 2 writes: ok; 2 and 2: FAIL); `sh -n run_irq.sh`.
- Not verified: no simulation, bench or Vivado run (sims run in the pipeline; the coordinator pushes with `[sims]`); the GHDL synthesis
  of the changed VHDL; the timing of the new paths (IR, EF, microcode word to RMW_DW, then to the address and to WE, rdy_in and the
  CPU's enable) against the multicycle constraints of `build_mono.tcl`; the bench itself (its expectations come from the program, not
  from a run); the board.

### 2026-11-20: run 2535 (branch `t241-rmw`, `f59163935`, `[sims]`)
- Sims of the core (tier 2): `c64scpu_irq` PASS (840 s; phases 7-9 and the write counts), `c64scpu_speed` PASS (335 s), `c64scpu_mdust`
  PASS (1,410 s), `c64scpu_mirror`, `c64scpu_map` and `c64scpu_emu` PASS. `c64scpu_base` FAIL after 13 s: a link error of two Verilator
  builds in one `obj` folder (`run_base.sh` took no build lock beside `run_emu.sh`), not this change; fixed on `main` (T182 5.12).
- Vivado (mono c64scpu): routed, WNS +0.076 ns, WHS +0.027 ns. The earlier c64scpu runs gave WNS +0.004 to +0.066 ns (runs 2013-2475),
  so the new paths cost no slack that shows. The `.cor` was packed (child run 2539).
- Not merged (D2): the branch keeps the fix.

### 2026-11-20: the T241 core on the board (Alex)
- Core `c64scpu_t241.cor` (run 2535, branch `t241-rmw`; ROMs and config copied from the `c64scpu` folder). Alex (translated): "That fixes
  the intro, yes, but not Boom itself. When I go into the game: it stutters, and after a short time it crashes." - "Stutter like unclean
  $D016 scrolling" - "Crash: stack?"
- So the missing RMW write was the cause of the DMAgic intro's picture. Master's Boom in play has another fault, open.

### 2026-11-20: S2 - Master's Boom in play, read and run (agent B; data, listings and traces outside the repository)
- Unpacked from the BASIC menu into play. The game loads through `$7BF8` (`SEI; JSL $201150; RTS`; MVN at 20 MHz with `$01 = $34`):
  `Z3`, `Z1`, `Z2`, `DE`, `0D` (the in-play IRQ chain, dispatcher `$112C`), `03`, `02` (engine, main loop `$42D1`), `01`, then after the
  title `09`, `DE`, `E0`, `08`, `07`, `06`, `05`, `04`, `00`; play starts at `$6BD8`. Play runs at 1 MHz, emulation mode, SuperCPU
  registers off, only 6502 opcodes (79 executed). The in-play image ran in a c64re sandbox as a stock PAL C64, the loader stub replaced
  by injecting the files.
- Reference, 532 frames of level 1: three raster IRQs per frame, lines 87, 145 and 217; SP 228-236 at every entry. The dispatcher reads
  `$D012` at `$1158`, 62 cycles after the IRQ sequence starts, and takes the mid handler `$136C` only for `$92` (146,
  `CMP $628E`); the earliest read lands at line 146 cycle 0 (92 of 532 frames): no margin. `$D016` is written at line 89 (playfield)
  and line 219 (`$18`, HUD); `$D018` never.
- Cause (read, then a proxy run): the core decides on an IRQ at the end of an instruction's last cycle with the live line
  (`cpu65816_c64scpu.v:103,111`, `cpu/s816_cpu.vhd:496,508-510`); VICE polls it before the last cycle (`65816core.c:129`
  `CHECK_INTERRUPT`, placed e.g. at `:851`, `:1499`, `:2231`). An IRQ that rises in an instruction's last cycle is taken one
  instruction early on the core. Then the dispatcher reads 145, takes the multiplexer path `$1D2A`, which writes `$D012 = $91` again,
  and the chain stops for that frame: no mid and no bottom handler (no `$D016 = $18` for the HUD, no game logic, no re-arm), no top
  handler in the next frame. That is the stutter with the HUD at the playfield's scroll. Once the main loop's spin (`$42D1`) puts the
  next IRQ on an instruction's last cycle again, it repeats every frame: the freeze. Not a stack fault.
- Proxy runs on the stock C64 with the dispatcher made shorter: 1 cycle gives stutter (89 of 710 mid dispatches read 145), 2 cycles
  give the freeze from the first such frame on (1116 frames on `$1D2A`, picture frozen, HUD at the playfield's scroll). On the
  reference run 112 of 532 mid IRQs meet the core's condition.
- Also read: RTI in emulation mode takes 5 cycles on the core (`cpu/s816_mcode.vhd:535-538`, `cpu/s816_cpu.vhd:152`), 6 in VICE
  (`65816core.c:2217-2240`): one cycle per IRQ.
- Not measured on the core yet. Confirmation: the core simulation with the in-play image (per IRQ: the cycle `irq` rose, the vector
  fetch, the `$D012` value read at `$1158`, the next fetch), or a small bench that steps the main loop's phase by one cycle per frame
  on the C64 and the C64SCPU core.
- Fix direction (not built): decide on the IRQ from the level at the end of the second-to-last cycle (register it at each `core_ce`,
  keep the low-phase drop for 20 MHz), and give the emulation-mode RTI its second internal cycle.

### 2026-11-20: to GitHub (D3)
- The branch `t241-scpu` on GitHub: Gitea `main` with `t241-rmw` and `t241-bench` merged (the spec's three conflicts took `main`'s newer
  status and the fix's sections of `t241-rmw`; the TODO row is `main`'s), carried over file by file onto `integration`. Every code file
  the branches change was the same on GitHub as on Gitea `main`; the text went through the export's rules (`tools/github_snapshot.py`
  `PATTERNS`, `NAMES`), which changed nothing.
- `run_irqmir.sh` stays out of `ci/sims.txt` on purpose and is listed in `ci/sims_excluded.txt` with that reason (the lint of the first
  PR run was red without it): it is the diagnosis bench of S2, with no negative control, not a proof.
- Review before the push (agent, 2026-11-20): no blocker. The code files equal the merged Gitea tree byte for byte; every added line of
  both branches is there; `tools/scpu_vendor816.py --check` is ok (the VHDL is the generator's); native mode and the cycle counts are
  unchanged (`RMW_DW` needs `EF = '1'`); the generators embed no ROM or program bytes. Fixed: the stale "local" of the bench branch.
- Not run for this step: no sim, bench or Vivado run (the pipeline builds the c64scpu core on the push; its sims run on `integration`).

### 2026-11-20: S2 fix built (agent), reviewed and corrected
- Read first (D1), against VICE and the core's sources, before any change. Fault 1: `s816_cpu.vhd` decides on an interrupt at the clock enable that ends an instruction's last cycle
  (`LAST_CYCLE`, `GotInterrupt <= IRQ_ACTIVE or NMI_ACTIVE`) with `IRQ_N` as it is then, and the wrapper gave it the live level (`irq_latched`, `cpu65816_c64scpu.v`). VICE's `CHECK_INTERRUPT`
  (`65816core.c:129`) is placed before the last access of an instruction (`ABS_FUNC` :851, `BRANCH` :1499, `RTI` :2231, the emulation-mode read-modify-write :889-890) and before the opcode fetch at the loop's top (:2584, :2588); an
  interrupt is taken at the top only from a check made earlier (:2575). An IRQ that rises in the last cycle is seen first by the next instruction's check, so that instruction runs.
  Fault 2: the microcode of RTI (opcode $40) has the rows of states 1-4 (dummy, P, PCL, PCH) and, for native mode, 5 (internal) and 6 (PBR); in emulation mode the third pull ends it
  (`s816_cpu.vhd` state control 111, `EF = '1' and IR = x"40"` gives `NextState = 0000`): 5 cycles. VICE's `RTI` (`65816core.c:2217-2240`): `INC_PC` makes no clock; two
  `FETCH_PARAM_DUMMY` (one `scpu64_clock_inc` each), three `PULL` (four in native mode: PBR) and the opcode fetch at the loop top (`:2585`/`:2589`): 6 and 7. The W65C816S datasheet gives RTI 7 cycles with E = 0 and 6 with E = 1.
- What changed. (1) `cores/c64scpu/cpu65816_c64scpu.v`: `irq_pen`, `irq_latched` registered at each `core_ce` (a reset clears it), and `s816_cpu`'s `irq_n` is `!irq_pen`. At 1 MHz `core_ce`
  is one per PHI2 cycle (the level of the end of the previous cycle is the one the CPU reads at the end of the last), at 20 MHz one per 20 MHz cycle; a cycle held by RDY is a cycle too (the
  register keeps following the line). The low-phase drop of `irq_latched` (the 20 MHz handler tail inside the acknowledging write's PHI2 cycle) stays: the register only delays the level by
  one enable (50 ns at 20 MHz, one PHI2 cycle at 1 MHz). (2) `tools/scpu_vendor816.py` (`rti_emul`, `RTI_E_ROW`, one more item in its list of changes; `--check` ok): the emulation-mode RTI
  goes from state 4 to state 7 (`NextState <= "0111"`), and the microcode row of RTI's state 7 (all X upstream, read as zero, never visited) is STATE_CTRL 010 and nothing else: an internal cycle (no
  VDA, no VPA, no load) that ends the instruction. Walked on the generated ROM: RTI with EF = 1 visits states 0, 1, 2, 3, 4, 7 (6 cycles), with EF = 0 states 0-6 (7 cycles).
  The microcode ROM of the SNES core `cores/snes/rtl/65C816` is untouched.
- NMI, decided: no change. `s816_cpu` latches the falling edge of `NMI_N` at each enable (`NMI_SYNC`, set at the enable that sees the line low) and `NMI_ACTIVE` reads the latch at the last
  cycle: an edge in the last cycle is not seen yet, one in the cycle before is. That is the rule the IRQ now follows. The I flag stays live at the last cycle: it changes only at the end of an
  instruction's last cycle (CLI, PLP) or earlier in RTI (state 2), so the delay of CLI and the early take after SEI stay as they were.
- The bench, `tools/gen_c64scpu_irq.py` / `cores/c64scpu/sim/run_irq.sh` / `check_irq.py` (phases 0-9 and their expectations unchanged), emulation mode, hwenable off, software 1 MHz, display off:
  - Phase 10 (verdict `$032A` = `$AA`, raw `$033A` = R0 + 2 R1 + 4 runs = 5; rebuilt after the review, see "Review of the bench" below): emulation mode, hwenable off, software 1 MHz, display off, no sprite.
    The VIC's raster compare is set to line `$A0`, the CPU syncs to line `$F8` (since the second review; first `$20`, see 2026-11-21), clears the flag, switches the mask on (a guard), `CLI`, then `INC $D012; INC M0; INC M1`. The modify cycle of the INC
    writes the byte it read, line `$F8`, into the compare; the VIC matches in the high half of the INC's last cycle, so the line rises after the poll point. Expected: the handler runs once,
    M0 = 1 (the instruction after the INC ran), M1 = 0. Source: VICE `65816core.c:889-890` (CHECK_INTERRUPT before the emulation-mode dummy `STORE_LONG`, the modify cycle finds no IRQ), `viciisc/vicii-cycle.c:467-474`
    (the match is found in the next cycle, the last), `65816core.c:2588` (the check before the next opcode fetch finds it) and `:2575` (taken at the top only from a check made earlier): the next
    instruction runs, the IRQ is taken before the second.
  - Phase 11 and 12 (check_irq.py, `rti|` line): a subroutine times X returns through RTI between the tb's marks 0 and 1 (writes to `$0B00` and `$0B01`, their PHI2 cycles); called with 20
    (warm-up, ignored), 20 and 10. Emulation: `LDA #hi; PHA; LDA #lo; PHA; PHP; RTI; DEX; BNE`, native (8-bit): `PHK; PEA ret; PHP; RTI; DEX; BNE`. The difference of the long and the short
    loop is 10 x (2+3+2+3+3+RTI+2+3) = 240 with a 6-cycle RTI (230 with 5) and 10 x (3+5+3+7+2+3) = 230 with a 7-cycle RTI. Source of the instruction cycles: the W65C816S datasheet
    (PHA, PHP, PHK 3; PEA 5; LDA #, DEX 2; BNE 3 taken, +1 across a page with E = 1: the generator asserts the loop is on one page); RTI as above. The constants of the marks cancel.
  - Light checks run on the Mac (no simulation): the generator writes its program (tail 1,668 of 2,048 bytes, native image 614 of 1,536); the new code read back with `tools/dis65816` (phase 10,
    both RTI loops, the handler; `PEA $017E` is the native loop's DEX); `check_irq.py` on made-up logs (24/23-cycle loops: ok; 23/23: FAIL); `sh -n run_irq.sh`.
- The other c64scpu benches, read (grep for CLI, RTI, IRQ, NMI in the generators and checkers), not run. `c64scpu_base` (6510 in): no 65816, unchanged. `c64scpu_emu`: no IRQ, no RTI in the program (cycles
  between markers unchanged). `c64scpu_speed`, `c64scpu_map`: no IRQ source, no RTI found. `c64scpu_mirror`: a BRK handler that ends in RTI, 1,024-store loops judged within +-3 %: one cycle is far inside. `c64scpu_irq` phases 0-9:
  handler counts per 100,000 cycles come from the timers (25 +- 1, 5..6, 10 NMIs, 3 BRK, 2 COP), not from the CPU's latency or the RTI's cycles; phases 7-9 acknowledge in the modify cycle, so the line is low
  before the RTI's last cycle (the level the RTI reads is that of its cycle before). `c64scpu_mdust`: the HUD chain is judged from its first to its last write, the menu's IRQ once per frame, the stars chain
  35 times a frame; `stars` also counts handlers whose first I/O is before cycle 12 (at least 8) and compares medians: the main loop is `BRA` at 20 MHz (3 enables = 0.15 PHI2 cycles), so an IRQ
  taken one instruction later moves a handler's start by at most that. I expect no expectation to move; a change shows only in a run. `run_irqmir.sh` (diagnosis bench, not in `ci/sims.txt`): its masked
  phases have no IRQ; in its IRQ phases the IRQ-edge-to-vector latency statistic and the cycles per pass move by the RTI's extra cycle; its model of the pass cycles covers the masked phases only.
- Review of the bench (read-only review agent, 2026-11-20; every point checked against the code before it was acted on). Facts the reading rests on: a CPU cycle runs from the enable `e` (`core_ce`
  at `phi2_l`, phase 9 of the 16 dot4x clocks of the PHI2-low half: `vicii_c64scpu.v:461`) to the next one; between them lie the PHI2-high half (`clk_phi` = 1) and the PHI2 fall `phi2_n`
  (first clock of the low half: `:464`), where the wrapper samples `irq_r <= irq` (`cpu65816_c64scpu.v:103`) and where the VIC takes a register write (`registers_scaled.v:1469`: `aec` and
  `phi_phase_start[DATA_DAV]`, `DATA_DAV` 0 in `common.vh:130`; `aec` is `clk_phi` one clock late, `vicii_c64scpu.v:828`; the register itself changes one clock later). `s816_cpu.vhd`: `LAST_CYCLE` is
  `NextState = 0000` (:160), `GotInterrupt` is loaded at the enable that ends the last cycle from `IRQ_ACTIVE` (:496, :508-510). Old logic: `irq_n = !irq_latched`, `irq_latched = clk_phi ? irq : irq_r & irq`
  (`cpu65816_c64scpu.v:111`, in the low half at `e`: `irq_r & irq`). New logic: `irq_n = !irq_pen`, `irq_pen` = `irq_latched` of the previous enable.
  - Finding 1 (HIGH, true): the first phase 10 (`STA $D01A` as the source switch) did not discriminate. The write is the STA's last cycle k; the VIC takes it at `phi2_n` of k and `erst` is set one clock
    later, so `irq_r` of that edge is 0 and `irq` is 0 until after it. At the enable that ends k, old: `irq_r & irq` = 0; new: `irq_pen` = 0. Both take the IRQ only after the next instruction (its last
    enable sees `irq_r` = 1 on both). The old core passed that phase too. Only a line that rises between the enable that starts the last cycle and its `phi2_n` (the PHI2-high half) separates the logics.
  - Phase 10 as rebuilt (the proposal of the review holds): `INC $D012` in emulation mode, cycles c1 opcode, c2 low, c3 high, c4 read `$D012` (line `$F8`), c5 modify cycle (writes the byte read,
    the T241 RMW write), c6 last cycle (writes `$F9`). The compare was `$A0`, the flag clear, the mask on (the guard), I = 0 after the `CLI`. c5: `phi2_n(c5)` writes compare = `$F8`
    (`registers_scaled.v:1526`); `irq_r` <= 0. The enable e6 that starts c6 follows in the same low half: old and new `irq` = 0, so `irq_pen` <= 0. The PHI2-high half of c6, about 8 clocks after e6:
    `raster_irq_compare_d <= raster_irq_compare` (`vicii_c64scpu.v:526-527`), at `phi_phase_start[1]` the line equals the compare, `raster_irq_triggered` was 0 (the compare was another line, :540), so
    `irst <= 1` (:534-537) and `irq` rises (:554). `phi2_n(c6)`: `irq_r` <= 1, the VIC takes the write of `$F9`. The enable e7 that ends c6 (`LAST_CYCLE`): old `irq_latched = irq_r & irq` = 1 and
    `IRQ_ACTIVE` = 1 (P(2) = 0) so the IRQ is taken right after the INC: M0 = 0, R0 = 0, the verdict is `$EE`. New: `irq_pen` = `irq_latched` of e6 = 0, no IRQ; the next instruction `INC M0` ends with
    `irq_pen` = 1 (`irq_r` = 1, `irq` = 1 at its previous enable): taken after it, M0 = 1, M1 = 0, one run, the verdict `$AA`. VICE agrees (sources in the phase 10 bullet above). The compare and the line
    are the same register value on both sides: `$D012` reads `raster_line_d` (`vicii_c64scpu.v:1024`), the match compares `raster_line_d`.
  - Badline and BA at the synced line: line `$F8` = 248 is below the last badline (badlines are 48..247 and need DEN; `raster_line >= 48`, `vicii_c64scpu.v:508`), DEN is off (`$D011` = `$0B`), and the program now writes `$D015` = 0 (no sprite
    DMA): `rdy` stays high, `RDY_IN_DELAYED` = 1, the enables are one per PHI2 cycle and e6 and the match keep their places. The line changes under the INC only if more than 63 (PAL) cycles pass between
    the line change the poll sees and the INC's last cycle: at most 9 (poll period) + 18 + 6 = 33 (this is the first version's sync on `$20`; it was wrong, see 2026-11-21). Not run: the proposal is read, not simulated.
  - Finding 2 (MEDIUM, true): "a write that enables the source" was the wrong example (it is finding 1); the wrapper comment, the generator docstring, `run_irq.sh` and this section now name the raster
    compare match (`vicii_c64scpu.v:535`) and say that a register write is first seen in the next cycle on both logics. A timer underflow is not claimed (not read). VICE lines: BRANCH is `:1499`, RTI `:2231`
    (the text said :1498, :2230; fixed here, in the wrapper and in the entry of the S2 reading above); `:889-890` is the emulation-mode RMW.
  - Findings 3-9 (LOW, NIT; all true): `PROVENANCE.md` counts four changes of behaviour; `ci/sims.txt` describes phases 10-12; the date of this entry is 2026-11-20; the sizes are those of the new generator
    (tail 1,668, native 614); the tb's `+DUMP=0330` prints sixteen bytes now (`$0330-$033F`, the tb is the only user) and `expect.json` "raw" lists the ten slots the phases write (0-5, 7-10), so
    `$033A` reaches the log; phase 12 (native RTI, 7 cycles) passes on the old core as well, it is a guard: **phases 10 and 11 discriminate** (11: the old emulation-mode RTI took 5 cycles, 230 instead of
    240), 12 does not; `scpu_vendor816.py` asserts the upstream row of RTI state 7 (`MCode.vhd:605`) is all `X` before it writes the new row (`--check` ok, the generated files are unchanged).
  - Found, not fixed (pre-existing, outside this change, read in `cores/c64scpu/cpu/s816_cpu.vhd`):
    (a) NMI lost: `NMI_SYNC` is set at the enable that sees the falling edge (:483-484) and cleared at the last cycle of every instruction or interrupt sequence while it is set (:485-486; `GotInterrupt` is
    reloaded to 0 at the sequence's last cycle, :511-512, and no NMI is taken there). An NMI edge that arrives during a hardware interrupt sequence is cleared at that sequence's last cycle: the edge is
    lost, and a CIA 2 NMI source that stays asserted gives no new edge (`OLD_NMI_N` is 0), so no further NMI follows until the line has risen and fallen again. Not measured.
    (b) Interrupt deferred: `IRQ_ACTIVE` and `NMI_ACTIVE` include `RDY_IN_DELAYED` (:496-497), `RDY_IN` of the previous enable (:490-492). An instruction whose last cycle follows a cycle held by RDY (BA) at
    the previous enable reaches its last-cycle enable with `RDY_IN_DELAYED` = 0: the interrupt is not taken there, it waits one more instruction. Not measured.
- Not verified: no simulation, bench or Vivado run (the pipeline runs the sims after the coordinator pushes with `[sims]`); in particular phase 10 as rebuilt (the cycle reading above is from the RTL, the
  VIC's one-clock register delay and the enable's place in the low half are read, not seen on a waveform) and the claim that the old core fails it; the 20 MHz case of fault 1 (no phase: at 20 MHz the
  line's rise relative to the enable depends on the PHI2-synchronous I/O write, so no exact expectation can be taken from VICE); the timing of the new register and of the row's `NextState`
  against `build_mono.tcl`'s multicycle constraints (irq_pen sits on clk2x with the enable, one register in front of the CPU's IRQ input; the `NextState` change is one more constant in a mux the
  state register already takes); Master's Boom in play (board); VICE's own deviations from the real chip (its check sits one or more cycles before the last cycle for long instructions, where the
  chip samples in the cycle before the last): the bench takes only the case on which both agree, a rise in the high half of the last cycle.

### 2026-11-21: second review of the S2 fix
- Verdict FAIL (read-only review agent; the RTL and the microcode were found right and are unchanged). Three findings, each checked against the code before the change:
  - Finding 1 (HIGH, true): phase 10's raster sync could stop on a line that makes the phase read `$EE` on the old and the new logic alike. The VIC is PAL with 312 lines (`vicii_c64scpu.v:219`,
    `raster_y_max = 311`); a `$D012` read returns only `raster_line[7:0]` (`registers_scaled.v:996`), so `LDA $D012; CMP #$20; BNE` stopped on line 32 or on line 288 (`$120`). The compare is 9 bits and its
    bit 8 is `$D011` bit 7 (`:1524`), 0 here: on line 288 `INC $D012` writes `$20` then `$21`, neither is `$120`, no IRQ. Second fault: a poll that starts while the raster is already on the sync line
    exits anywhere in it, so the bound of 33 cycles from the line change did not hold. Changed (`tools/gen_c64scpu_irq.py`: `SYNC_LINE`, `vic_last`, docstring): the sync is line 248 (`$F8`), whose low byte
    occurs once in a 312-line frame (`$38`-`$FF` do), after a pre-sync on line 247 (`$F7`): poll until `$F7`, then until `$F8`. Line 248 is outside the badlines (`raster_line < 248`, `:508`) and DEN is off.
    The two poll loops each lie on one page (`$1528-$152E`, `$152F-$1535`), so the BNE takes no page-crossing cycle and the exit is at most 9 PHI2 cycles after the change to `$F8`: 9 + 18 + 6 = 33 < 63.
    Updated: the generator docstring and comments, `cores/c64scpu/sim/run_irq.sh` header, this spec's 2026-11-20 entry. The other phases write `$D012` (line `$80`) but poll it nowhere: unchanged.
    T208 met the same trap (`tools/gen_c64scpu_mdust.py:205`).
  - Finding 2 (LOW, true): the VICE RTI cycle count was worded wrong: `INC_PC` (`65816core.c:1345`) makes no clock. The clocks are two `FETCH_PARAM_DUMMY` (one `scpu64_clock_inc` each, `scpu64cpu.c:406`), three
    `PULL` (four in native mode) and the opcode fetch at the loop top (`:2585`/`:2589`): 6 and 7, as before. Reworded in `tools/scpu_vendor816.py`, `tools/gen_c64scpu_irq.py` and the entry above.
  - Finding 3 (NIT, true): the wrapper comment said `irq_pen` updates in a held cycle. That holds for an RDY hold (`core_ce` fires with `EN = 0`, `s816_cpu.vhd:82`); a cycle that `scpu_mem` withholds gets no
    enable (`core_ce = tick && ok`, `scpu_mem.v:402-404`: memory not ready, flush, write buffer busy, I/O sync at 20 MHz) and `irq_pen` keeps its value. Comment text only, in `cpu65816_c64scpu.v`.
- Phase 10 on line `$F8`, old logic and new side by side (1 MHz; PHI2 cycle P_k = low half L0..L15, then high half H0..H15; the CPU enable e_k is the end of L9 of P_k; cycle c_k runs from e_k to e_{k+1}, its bus
  access is in the high half of P_k; `irq_r <= irq` at the PHI2 fall, `cpu65816_c64scpu.v:101-103`; a VIC register write is taken there, `registers_scaled.v:1469`). `INC $D012` in emulation mode: c4 reads `$F8`;
  c5 (modify) writes `$F8` back (`RMW_DW`); c6 (last) writes `$F9`. End of L0 of P6: the compare takes `$F8` (`:1526`). End of H0 of P6: `raster_irq_compare_d` takes it (`vicii_c64scpu.v:526-527`). End of H1 of
  P6, inside c6: `raster_line_d` = compare_d = 248 and `raster_irq_triggered` = 0 (the compare was 160), so `irst` <- 1 and `irq` = 1 (`:534-537`, `:554`). At e7, the decision of the last cycle: old logic
  (`irq_n = !irq_latched`): `irq_r & irq` = 1, I = 0, `RDY_IN_DELAYED` = 1, the IRQ comes before `INC M0`: R0 = 0, verdict `$EE`, raw 4. New logic: `irq_pen` = 0, no IRQ, `irq_pen` <- 1; at e13, the last cycle
  of `INC M0`, the IRQ is taken before `INC M1`: R0 = 1, R1 = 0, one run, verdict `$AA`, raw 5. Read from the RTL, not simulated.
- Reviewer's notes, recorded (not acted on):
  - VICE checks earlier than the chip in some instructions: emulation-mode RTI before the PCL pull (`65816core.c:2230-2233`), 8-bit ABS before the operand-high fetch (`:850-852`). An IRQ that rises in the
    second-to-last cycle of such an instruction is taken one instruction later in VICE than on the core. No phase covers it.
  - The mdust bench argument (2026-11-20, "other benches") misses nested raster IRQs; `check_mdust.py:184` judges only non-nested handlers, by medians.
  - The two pre-existing findings (a) NMI lost during an IRQ sequence and (b) `RDY_IN_DELAYED` defers the decision stay as recorded above; whether to track them is Alex's decision.
- Not verified: no simulation, bench or Vivado run (the pipeline runs the sims after the coordinator pushes with `[sims]`); phase 10 on line `$F8` is read, not seen on a waveform, as before. Generator run on the
  Mac: asserts pass, the emulation tail is 1,675 of 2,048 bytes (was 1,668), the native image 614 of 1,536.

### 2026-11-21: run 44840485574 (`684efe93`, `[sims]`): benches, the c64scpu build, the bench fix and the recipe

- Benches (sim job 136648296355, per-bench lines): `c64scpu_irq` PASS (884 s, phases 10-12 included), `c64scpu_map` PASS, `c64scpu_speed`
  PASS, `c64scpu_mirror` PASS, `c64scpu_mdust` PASS. `c64scpu_base` and `c64scpu_emu` "FAIL (exit 1), 1s": the testbench did not build
  ("Can't find definition of 'wbuf_ok' in dotted variable/method: 'dut.c64.cpu_0.smem.wbuf_ok'", `tb_irqmir.vh:56`). The job stayed green
  because c64scpu is experimental ("reported, not fatal").
- Cause of the two: `tb_irqmir.vh` came with `fc4fe0a6` (D3, the mirror-everything bench) and reads `smem.wbuf_ok`, which `scpu_mem.v`
  declares only outside `SCPU_FLATMAP` (`:393-401`); the base bench builds the FLATMAP machine by default (`build_machine.sh:15`), the emu
  bench names `SCPU_FLATMAP` in its own list for all four of its builds (`run_emu.sh:23`). Since
  `fc4fe0a6` both fail to build wherever they run; nothing in this branch caused it. Fix: the line is inside `ifndef SCPU_FLATMAP`.
- The c64scpu bitstream (builder run 2711 on Gitea, key `mono-c64scpu-a6e36dd29f9e64a6`): routed at WNS -0.247 ns, TNS -2.145 ns (path group
  `sid2x_mmcm`; the post-route phys_opt worked on nets in `cpu_0/cpu/s816_mcode` (the ALU's adders, X, PCr, P, T, DR) and in `cpu_0/smem/tab`
  (`cls`, `rd_mem`: the class bits into the CPU's data mux, single-period on purpose, `build_mono.tcl` T182 step 4)) and
  had reached -0.010 ns when Vivado 2024.1 ended with "segfault in ... vivado" in "Phase 2 Critical Path Optimization" of that phys_opt
  (6,456 MB physical memory free at the start of that phys_opt). No bitstream; the builder rejected `bitstreams`, the `cor` job went red. The previous build of the same script
  (`f5916393`, Gitea run 2538) routed at WNS +0.076 ns. The worst path is not known: the crash came before `report_timing_summary`, so no timing report was written, and the job log carries the
  last 40 lines of `vivado.log` (`ci/bitstream_mono.sh`).
- The multicycle recipe of `cores/c64scpu/mono/build_mono.tcl` (T182 T2) did not cover the new `irq_pen`: its paths into the CPU were
  single-period, while `irq_r` and the CPU's own registers have two or three periods. `irq_pen` is loaded at a CPU enable and read at the next
  one, as the CPU's registers are; it is now in the sampled-input set (setup 2, hold 1). This completes the recipe; it is not a known cause
  of the miss: none of the nets above is `irq_pen`'s, and before S2 the IRQ level reached the same CPU logic single-period too (`irq_n =
  !irq_latched`). The change of the file changes the key, so the next push builds again; whether the timing closes and whether the segfault
  comes again, only that build shows.
- The review of these changes (read-only agent): the constraint is safe (enables at least 3 clk2x periods apart at 20 MHz, `settled` =
  `age[1]` in `scpu_mem.v`; 64 at 1 MHz), the bench guard is right. It also found that `nmi_r` was in the two-period set although it reaches
  `OLD_NMI_N` and `NMI_SYNC` at every enable, and at 20 MHz the enable of a cycle that is not PHI2-synchronous can come one clk2x after the
  PHI2 fall (since T182 step 4, not from S2): `nmi_r` is out of the set now and keeps one period. The block's stale comments (the enable
  `g_edge && phi2_l`, the XCE branch that ignored EN, the rule list) now say what the code does.

### 2026-11-21: run 44848905276 (`83358f17`, `[sims]`): all seven benches pass, the build crashes again

- Benches (sim job 136676547470): `c64scpu_base` PASS (112 s), `c64scpu_emu` PASS (95 s), `c64scpu_map`, `c64scpu_speed`, `c64scpu_mirror`
  PASS, `c64scpu_irq` PASS (1099 s), `c64scpu_mdust` PASS (1803 s).
- The build (key `mono-c64scpu-3eca68ce5a883edf`): "sampled-input regs 11" (`irq_pen` in, `nmi_r` out). Routed at WNS -0.185 ns, TNS
  -0.843 ns. The post-route phys_opt (AggressiveExplore) brought it to -0.012 ns on nets of the ALU's adders (`s816_alu/AddSub`, the binary
  and the BCD correction adders), X, T and `pout_i`; then Vivado 2024.1 ended with the same segfault in "Phase 2 Critical Path Optimization".
  The build's full `vivado.log` (7,477 lines, read in the builder's work directory of the run) ends there. No bitstream; `bitstreams` rejected, `cor` red.
- It is the path T208 met (done/T208 §5, 2026-11-14: `smem/tab/q_reg` -> `cpu/T_reg[14]`, 18 logic levels, -0.018 to -0.006 ns after the
  retries then). The crash came again on a second placement at the same step.
- Next build (pushed without `[sims]`: the benches ran on this RTL): `build_mono.tcl` writes the routed timing to
  `timing_route_<directive>.rpt` before the post-route phys_opt, and that phys_opt runs Explore instead of AggressiveExplore. Explore
  completed as a retry in T208 run 1873, after a phys_opt that had ended (T208 run 1863 also segfaulted, where is not recorded); whether it
  avoids the crash as the first post-route step is untested. Whether this stays is Alex's decision.

### 2026-11-21: run 44854024836 (`98abe651`): the c64scpu bitstream is built

- The build (key `mono-c64scpu-d9f3659d12445d77`, the same netlist as the build of `83358f17`): routed at WNS -0.185 ns; the post-route
  phys_opt with Explore ran to its end without a crash: "=== impl pass 1 (ExtraTimingOpt): WNS 0.015 ns", "=== bitstream:
  build_mono_c64scpu/c64scpu_mono.bit 1795345 bytes". The builder published the entry and approved `bitstreams`; `cor (large:c64scpu)` green.
- The worst path, from `timing_route_ExtraTimingOpt.rpt` (after routing) and `timing.rpt` (the end): `cpu_0/smem/tab/q_reg` (the class
  table's block RAM) -> `cpu_0/cpu/P_reg[1]/D`, 20 logic levels, data path 15.227 ns (-0.185 ns) and 15.028 ns (+0.015 ns); the next one ends
  at `X_reg[13]` (-0.135 ns after routing) and `PCr_reg[13]/CE` (+0.026 ns at the end). It is T208's path, with 15 ps to spare.
- `c64scpu.cor` (artifact `cor-large-c64scpu` of the run): 3,559,895 bytes, sha256 `9539de011be1a470805e10c5dbddb64d6a0e54c3c2bfcccc07f82f1d3d9c51e8`
  (package A's, the one on the board, is 3,532,344 bytes, `42c8b9ee…`). Board step open (S4, Alex): Master's Boom in play, the DMAgic intro,
  Metal Dust unchanged.

### 2026-11-21: the S2 core on the board (Alex)
- The core: `/SD/cores/c64scpu_t248.cor`, the `.cor` of run 44875582642 (branch `t248-scpu-depth`: this branch's S2 change plus
  T248), 3,521,191 bytes, sha256 `3c6d6a7fdb442b05197d0f177e4e113e52f141c9b25637c274be4a6bcd99970b`.
- Alex (translated): "2. The intro still works, yes. 1. The same crash, video comes. 3. Metal Dust still great."
- So the DMAgic intro runs and Metal Dust runs. Master's Boom in play crashes as on 2026-11-19. The S2 change (the IRQ decided one
  cycle before the last, RTI in emulation mode in 6 cycles) does not fix the crash. S4 stays open.
- The video (Alex, IMG_0509.MOV, 15.6 s, kept outside the repository), read from frames at 1 and 3 per second and from the sound's
  spectrogram:
  - The game plays (score 0002064 to 0005556). The "PLAYER1" label above the score is missing in some frames, and the HUD text is
    doubled sideways in others.
  - At about 9.8 s, during an explosion at the ship, the picture freezes: nothing moves, the HUD boxes change colour (the raster colour
    splits stop). The sound effects stop at about 9.4 s.
  - This is the picture of 2026-11-19 (IMG_0501.MOV above). The S2 change does not change the symptom.
- Still open from 2026-11-19: in Master's mirror mode (`$D077`, mirror everything) the BASIC line ran 1716 instead of 1865, and the
  measuring board run (CIA timers, IRQ count, TI, loop count) was never made. The dispatcher has no margin (it reads `$D012` 62
  cycles after the IRQ starts and needs line 146). A CPU that is one cycle early there reads 145, which has the effect that S2 assumed
  from a different cause.

### 2026-11-21: the T241.1 suite on the c64scpu, over REST
- The core: `c64scpu_t250.cor` (branch `t250-scpu-net`: this branch's S2 change, T248, T249 and T250's Ethernet). The
  suite ran over REST (`tests/c64scpu/rest.py`) with no person at the screen. The reference is the board's C64 core trx64g
  (T241.1 D4). The screens are in T241.1 §5.
- **Reference (Alex, 2026-11-21):** Master developed and tested Boom on a real SuperCPU, not in VICE alone. So the real
  SuperCPU runs Boom's interrupt chain. Whether a real 65C816 takes an interrupt after a taken branch as the 6510 does is
  not an open question for this task: where the c64scpu's timing makes Boom fail, the c64scpu is at fault.
- **The interrupt in a taken branch (scpu4):** a sled of taken `BNE` gives the lowest and the highest d as 11 and 13;
  trx64g gives 12 and 14. The nine other sleds give trx64g's values. Both ends move by one cycle and the span stays 3: the
  values fit a c64scpu that decides the interrupt before the last cycle of a taken branch, as S2 does for every
  instruction. The 6510 decides it before the second cycle of a taken branch that stays in its page, so an interrupt that
  rises in that branch's second cycle waits one instruction more.
- **Boom's spin (scpu5 b and c: `LDA abs`, taken `BEQ`):** the earliest interrupt start is trx64g's (`all` 62 and 82); the
  latest comes one cycle earlier (`any` 59 and 79, trx64g 58 and 78). The 7-cycle loop gives the same: the 6510 decides
  before its cycles 4 and 6 (1 to 5 cycles to the start), the c64scpu before its cycles 4 and 7 (1 to 4). So in the spin
  only the slowest phase is shorter, and the spin alone does not make the dispatcher read line 145.
- With sprites (scpu5 d) the c64scpu is one cycle later than trx64g (`all` 43 against 44), not earlier. d also measures
  the VIC (T241.1 D4). The soak at K = 44 (500 frames in each mirror mode): 0 early, 0 out of order.
- **20 MHz (scpu6):** the loads with cache misses take longer than scpu6 expects (the full factor of scpu3's load):
  `bigr` 8989 against 6461, `conf` 20381 against 10512, `code` 1780 against 1155 PHI2 cycles. The register load, the I/O
  reads, the mirrored and the fast writes, and the badline writes give the expected values.
- **`$02a6` after the reset (scpu1):** the VIC is PAL (312 lines), but `$02a6` is 0 and timer A 17048 (the NTSC values).
  scpu1 runs CINT again from nine start lines: at 1 MHz it decides PAL from every one; at 20 MHz it decides NTSC from lines
  0, 100, 180 and 200 and PAL from 210 on. scpu1's model gives the same from the time `$e518` takes at 20 MHz (3504
  cycles; 40556 at 1 MHz). So at 20 MHz a CINT that starts before about line 200 reaches its PAL test (`$d012` = 0) at
  line 256, before line 311 has come.
- Open: the code that runs when the crash's interrupt comes, and whether it is in a taken branch there; S4.

### 2026-11-21: the branch `t241-scpu-fix` (D4)
- From `integration`: `t241-s2-irq` merged (S2), T249's two commits and T250's two commits picked; none conflicted.
- The taken-branch rule: `tools/scpu_vendor816.py` `branch_int()`, the generated `s816_cpu.vhd` (`--check` ok). In emulation mode, in the last
  cycle of a taken conditional branch that stays in its page (`BR_LAST`: IR = `$x0` with bit 4 set, state 2, the next state 0), IRQ_ACTIVE
  takes the IRQ level and NMI_ACTIVE the NMI latch of one enable earlier (`IRQ_N_D`, `NMI_SYNC_D`, loaded at each CE). NMI_SYNC is cleared only
  when the NMI is taken, so an edge that came in the branch's second cycle waits for the next instruction. The new registers are under
  `cpu_0/cpu`, so the build's multicycle recipe counts them with the CPU's (`build_mono.tcl`, `cpu_r`). Expected on the board: scpu4 `bne
  taken` 12/14, scpu5 b and c `any` 58 and 78.
- The 20 MHz memory path (D4, "RAM fixes"): `scpu_cache.v` has the parameter `IW`; the build sets 11 (`scpu_mem.v` `CIW`): 2048 lines of 16
  bytes, 32 KiB direct mapped, 8 RAMB36 instead of 2. The suite's scpu6 gave every miss at about 0.3 PHI2 cycles at 20 MHz (conf: 32768 misses,
  +9869; code: 2048, +625; bigr: 8192, +2528), and with 8 KiB conf and code miss in every access. 11 is the most the continuous lookup allows:
  class C_KS adds $8000 (`scpu_mem.v`), so only the low 15 bits of p are the CPU address's in every class. Expected: scpu6 conf and code at
  the full factor; bigr keeps the misses of its first sweep (2048 of 8192 reads). `tb_scpu_cache.v` runs the module at `IW` = 9: PASS
  (iverilog on the Mac, 2026-11-21). The Metal Dust benches' collisions (hudx, smc) lie below `$2000` in their banks, so they still meet.
- The build (2026-11-21, builder, `vivado-env:2024.1`, as T250 D5: `docker run --init`, the heavy lock in the container; tree of
  `1ca8ae66`, 13 min): routed, 0 routing errors; WNS +0.028 ns (sid2x_mmcm), TNS 0, WHS +0.052 ns; cpu_mmcm +0.158 ns, pix_mmcm
  +0.071 ns. 23,683 LUT; 48 RAMB36 + 36 RAMB18 (66 of 75 tiles; `smem/cache` 8 RAMB36). Bitstream sha256 `1d4c3ab052d252a1...`.
- Board file (2026-11-21): `/SD/cores/c64scpu_t241fix.cor`, 3,562,795 bytes, sha256 `10f97775184d3e95...` (read back the same), packed at
  `b7571876` (only the spec differs from the build's tree) with the core application of `tools/dev.sh riscv`. Its folder has the ROMs and
  the settings of `c64scpu_t241` (Picture 1920 x 1080, Scale Fit).
- The board run (2026-11-21, `c64scpu_t241fix.cor` started from the file browser at 14:58 with the settings of `c64scpu_t241`:
  1920 x 1080, Fit, 20 MHz; `tests/c64scpu/rest.py`, the token by `POST /v1/ui/grant`, Alex: "ja du darfst dir gerne das token
  holen"):
  - scpu1 22/0: `$02a6` = 1 (PAL). The CINT replay is unchanged: at 20 MHz a CINT that starts at line 0-200 still finds NTSC;
    this boot started it later.
  - scpu2 402/0, scpu3 28/0, scpu7 48/0, scpu8 8/0.
  - scpu4 40/0: the taken branch decides as the 6510 does (t250: 4 failed).
  - scpu5 20/2: a, b and c equal the reference (b any 58, c any 78; t250: 59, 79). d all 43, the reference 44 (as on t250);
    the soak at k = 44 has 0 early IRQs in 500 frames.
  - scpu6 9/1: conf 10513 (10512) and code 1161 (1155) pass (t250: 20381, 1780). bigr 7137 (6461): +676 PHI2 cycles, the
    first sweep's misses (about 2048 at 0.3 PHI2 cycles each), as expected.
- Seen by Alex on this core (2026-11-21, translated): "the SuperCPU animation is 'not colourful any more' .. weird"; "the picture
  dropouts are in, unfortunately". The baseline `c64scpu_t241.cor` (gateware and application of `f59163935`, branch `t241-rmw`,
  2026-11-20) has none. Every core with dropouts (t248 `1131711e`, t250 `6c86f802`, t241fix `b7571876`) has S2 and an
  application of 2026-11-21: the two are not separated yet.
- Boom on this core (2026-11-21, after the suite): Alex started it: "Läuft" ("it runs"), "aber nicht spielbar mit den
  Aussetzern" ("but not playable with the dropouts"); asked whether it runs in play, where every build since S2
  crashed: "Ja, ich kann spielen" ("yes, I can play"), "Ohne ruckler oder absturz" ("without stutter or crash").
- The split of the dropouts (Alex, 2026-11-21, translated: "Just build the old app with the running bitstream, as 241_oldapp ..
  if that works, we know who the culprit is. It is only packing"): `/SD/cores/c64scpu_241_oldapp.cor` = the bitstream of
  t241fix (`b7571876`, sha256 `1d4c3ab052d252a1...`) and the application of `c64scpu_t241.cor` (`f59163935`, 1,761,208 bytes),
  joined with `tools/cor_pack.py` `replace_app`; `app_commit` in the manifest set to `f5916393`; `cor_pack.py check` passes;
  3,561,655 bytes, sha256 `fedcb583720b9e68...`, read back the same. Its folder has the ROMs and the settings of t241fix.
- `c64scpu_241_oldapp` on the board (Alex, 2026-11-21, translated): "no picture dropouts, and the start animation was correct too ..
  so we have a regression in the application?!" The same bitstream with the application of 2026-11-21 has both faults: the
  dropouts and the colours come from the application. Between the two applications 15 files differ (`coreapp`, `host-app/software`;
  `uicore`, `app` and `host/` are equal). Three of them are T242's (#111, the P7 keyboard): `u64ii_init.cc` hands the I2C bus to
  the keyboard scanner (`enable_scan(true, false)`) instead of setting the expander 0x42, `hw_i2c_drv.cc` has no 2 ms wait after
  the scanner is parked, `legacy.cc` switches the scanner off before the IPROG. The CDCE synthesizers are on the same buses
  (`host/app_i2c.v`, the header). Not yet proven which file it is.
- **2026-11-21, the cause of the dropouts proven and fixed in T253 (its S2 first look: 0; the ten-minute look is open):** of the 15 files, only T242's touch the hardware while the core runs. The P7
  scan ran on the HDMI bus too; the screen check's EDID read got `NACK on address A0` and applied 1080p50 again (78 times
  `[core] screen changed`, `c64scpu_t253`). With the scan on the 1.8 V bus only (T253 D1, `c64scpu_t253k`): 0.
- **2026-11-21, the colours:** Alex (translated), on `c64scpu_t253k`: "Boot colours of the CMD start? Super. All good."
- **2026-11-21, #108 for 0.2.1:** asked whether Boom's state is enough for 0.2.1 and the rest of #108 moves to 0.3.0, Alex
  answered (translated) "All good." Open for 0.3.0: scpu5 d, bigr.
- **2026-11-22, merged:** Alex merged #129 into `integration` (`d68f4b3a`): the fixes of `t241-scpu-fix` and
  `t241-s2-irq` ship in 0.2.1. Both branches are deleted.
- **2026-11-22, issue #135:** the two items open for 0.3.0 (scpu5 d, scpu6 bigr) are GitHub issue #135, asked by Alex: "we do that some other time" (translated).
- **2026-12-07, #135 moves to 0.4.0:** asked whether the two items are much work, the coordinator answered: bigr needs a full mirror of the
  C64 RAM in block RAM (the cache is at the most the continuous lookup allows, IW = 11), scpu5 d has no cause found yet; days each, and no
  known program notices them. Alex (translated): "Ok. Tag it with 0.4.0". Issue #135 carries the label 0.4.0; not in the 0.3.0 release notes.
- **2026-11-22, the S4 measurement program in the repository:** `tests/scpu_meas/` (`meas.asm`, its `meas.prg`: 64tass output, byte-identical; two
  end screens of earlier versions). It lay only in a session's scratch folder. Alex (translated): "241 was for the SuperCPU, that may go
  into the repository too". Outside `cores/c64scpu`, so the core's bitstream key does not move.

- **2026-12-11, analysis of #135 (D5), first pass (branch `t241-135-analysis`, probe `+BAPROBE` in `cores/c64scpu/sim/tb_c64scpu.v`).**
  scpu6 bigr: the +676 PHI2 are the first sweep's cold misses. The 2048 lines it reads fill the 2048-line cache exactly, every read
  of the first sweep misses (`scpu_mem.v` `f_go = need_rd && !hit`), a miss costs about 21 clk2x (0.33 PHI2: the toggle handshake to
  the DDR2 job S and back), and data reads are never prefetched (`scpu_cache.v` `pf_pend` is set only by program-stream reads).
  Confirmed in the Verilator machine sim with a bigr loop at 20 MHz, mode $80: sweep 1 takes 3156 PHI2, sweeps 2-4 take 1716, 1707
  and 1707 (no misses); the sim's DDR2 model is slower than the board's (0.71 against 0.33 PHI2 per miss). Proposed fix: a next-line
  prefetch for sequential data reads (about 25 FF; a read every 0.75 PHI2 against a fetch of 0.33), not built.
  scpu5 d: the 44 is trx64g's value, not a real SuperCPU's (T241.1 D4); VICE x64sc (PAL) prints 44 as well, c64re and the c64scpu 43.
  Cases a, b, c agree, so the IRQ path is not the cause. In the sim the c64scpu's VIC BA waveform equals VICE's cycle tables (sprite 0
  BA low from cycle 55, high from cycle 11; badline BA from cycle 12; AEC 3 cycles later), and the CPU's first stalled read comes one
  cycle earlier relative to the IRQ edge than in VICE (dirq 55 against 56; K = 43 gives 146 in all 7 loop phases, K = 42 gives 145 in
  some). Not located yet: the CPU's RDY sampling (`rdy_latched` in `cpu65816_c64scpu.v`, the same as `vendor/icepi/cpu6510.v:171`) or
  the VIC's BA position against the IRQ edge. Next: the same probe on the 6510 build (`C64SCPU_CPU6510`) of this machine.

- **2026-12-12, analysis of #135 (D5), second pass (branch `t241-135-analysis`; `+BAPROBE` extended: the `bap|` line has the IRQ line, and a
  `bce|` line at every enable of the CPU core shows what the core takes: its own address, R/W, the RDY and the IRQ level it is given, SYNC).**
  scpu5 d: the cause is in the 65816 core (`s816_cpu`), not in the VIC and not in the bus.
  What ran: two Verilator machines of this branch, built with `build_machine.sh` (GHDL in a container, Verilator 5.052 on the Mac; the
  `trx64-sim-env` image is not on the Mac): the 6510 build (`C64SCPU_CPU6510`, the 6502n) and the 65816 build with the SuperCPU map (the
  board's path, software 1 MHz). Both ran the same program of our own at `$0300` (scratch, not in the repository) with scpu5 d's condition:
  eight sprites at Y 140, `$D011` = `$1B`, the raster IRQ at line 145, the spin `LDA $C300` / `BEQ`. A delay of 0 to 7 cycles before `CLI`
  and a handler tail of 3 to 10 cycles that changes every frame put the spin into all 7 phases: 54 frames on the 6510, 96 on the 65816.
  Cycles are line.cycle, cycle = (x - 7) / 8 + 1 of the `bap|` line (the numbering of the first pass).
  - The same in both builds and in every frame: BA low from 144.55, AEC low from 144.58, the IRQ line high at the PHI2 fall of 145.01, BA
    high from 145.11. The CPU's first held read is at 144.55 and completes at 145.11. 6510, delay 1: `bap|y 144|x 439|cyc 9127|ba 0|aec
    1|rdy 0|irq 0|c300 R`, `bap|y 145|x 7|cyc 9136|ba 0|aec 0|rdy 0|irq 1|c300 R`, `bap|y 145|x 87|cyc 9146|ba 1|aec 1|rdy 1|irq 1|c300
    R`; the 65816 run with delay 1 has the same cycle numbers. So the VIC, the RDY sampling (`rdy_latched`) and the position of the first
    held read are not the cause. This replaces the first pass's reading "the first stalled read comes one cycle earlier".
  - The first cycle of the interrupt sequence (the dropped opcode fetch; the vector read is 5 cycles later) by the loop cycle that BA meets
    at 144.55, 6510 / 65816: `LDA` opcode 145.15 / 145.15; low byte 14 / 14; high byte 13 / 13; **read of `$C300` (the last cycle of `LDA`)
    12 / 15**; `BEQ` opcode 14 / 14; offset 13 / 13; third cycle (taken, the last) 16 / 16. Every frame of a phase gave the same cycle.
  - VICE x64sc gives the 6510's values, by its code: the stolen cycles count as one delay cycle (`mainc64cpu.c:184-185`), each completed
    cycle adds one (`c64cpusc.c:48`, `mainc64cpu.c:104`), 2 are enough (`interrupt.h:39`, `mainc64cpu.c:701`; 3 after a taken branch in its
    page, `:697`). The held read of `$C300` gives 1 + 1, so the IRQ is taken after the `LDA` (145.12).
  - So the 65816's earliest start is 145.13 against the 6510's 145.12: scpu5 d `all` is one less, 43 against 44. The latest start is
    145.16 in both: `any` is the same (40).
  - The held last cycle side by side (delay 1). 6510: `bce|cyc 9138|c300 R|rdy 0|irq 1|sync 0|intg 1` (decided during the hold), `bce|cyc
    9146|c300 R|rdy 1|irq 1|sync 0|intg 1`, `bce|cyc 9147|039e R|rdy 1|irq 1|sync 1|intg 1` (the dropped fetch), `bce|cyc 9152|fffe R|...`.
    65816: `bce|cyc 9145|00c300 R|rdy 0|irq 1|...`, `bce|cyc 9146|00c300 R|rdy 1|irq 1|sync 0|vda 1 vpa 0`, `bce|cyc 9147|0003ae R|rdy
    1|irq 1|sync 1|vda 1 vpa 1` (the `BEQ` is fetched and runs), `bce|cyc 9150|0003ab R|...|sync 1` (the dropped fetch), `bce|cyc
    9155|00fffe R|...`. The core is given the IRQ from 145.02 on (`irq_pen`, one enable after the 6510's `irq_latched`, as
    `cpu65816_c64scpu.v:151` makes it), nine enables before the decision.
  - The cause: `cores/c64scpu/cpu/s816_cpu.vhd:502`: `IRQ_ACTIVE` is `not IRQ_N and not P(2) and RDY_IN_DELAYED`. `RDY_IN_DELAYED` is the
    `RDY_IN` of the enable before (`:495`), and the interrupt is latched at the enable that completes the last cycle (`:514-516`,
    `GotInterrupt`). When RDY held that last cycle, the enable before is a held one (`bce|cyc 9145|... rdy 0`), so `RDY_IN_DELAYED` is 0 and
    the IRQ is not taken although `IRQ_N` is low: the next opcode is fetched. The NMI has the same gate (`:503`, the clear of `NMI_SYNC`
    `:489`). The gate is upstream's (`cores/snes/rtl/65C816/P65C816.vhd:493`, `:498-499`); `tools/scpu_vendor816.py` copies it unchanged.
    The 6510 core decides at every enable, also at a held one (`vendor/icepi/6502n/proc_control.vhd:499-501`; the RDY condition at `:507`
    holds only the state), so a held last cycle decides on the level of the held cycles.
  - Proposed fix (not built; Alex decides): one more change in `tools/scpu_vendor816.py`, in emulation mode as D4's branch rule. (a)
    `IRQ_ACTIVE`, `NMI_ACTIVE` and the clear of `NMI_SYNC` (`s816_cpu.vhd:489`, `:502-503`) do not take `RDY_IN_DELAYED`. (b) `IRQ_N_D` and
    `NMI_SYNC_D` (`:496-497`) load only at an enable that completes its cycle (`EN`), so a taken branch whose last cycle is held still
    decides on the level of its second cycle. By the code, without (b) the third-cycle phase of `BEQ` would start at 145.12 (`IRQ_N_D` is
    loaded in the held enables too) and `any` would become 41.
    Native mode keeps upstream's gate (no reference is measured for it). Cost: about 15 lines in the generator and the regenerated
    `s816_cpu.vhd` (`--check`), no new register, one c64scpu bitstream. Proof: this probe (the `$C300` phase at 145.12 on the 65816, the
    `BEQ` third cycle still at 145.16), `run_irq.sh` and `run_irqmir.sh` once (sims on demand), scpu5 d on the board (`all` 44, `any` 40).

- **2026-12-12, D6: both fixes built (branch `t241-135-analysis`).** Measured in a new Verilator machine of this tree with both fixes
  (`build_machine.sh` with the SuperCPU map, GHDL in a container, Verilator 5.052 on the Mac); the "before" runs are the second pass's machine.
  Programs, probes and logs are scratch, not in the repository.
  - The scpu5 d fix, the IRQ gate (`tools/scpu_vendor816.py`, `s816_cpu.vhd` regenerated, `--check` ok). In emulation mode IRQ_ACTIVE,
    NMI_ACTIVE and the clear of NMI_SYNC take `INT_RDY` = `RDY_IN_DELAYED or EF` (`held_int()`); native mode keeps upstream's gate.
    `IRQ_N_D` and `NMI_SYNC_D` load at `EN`, not at every `CE` (`branch_int()`). The comments this made stale are corrected (the
    generator's docstring, `cpu65816_c64scpu.v`). Cost: no new register (D4's two registers change their enable), one OR: about 2 LUT.
  - The probe of the second pass (`+BAPROBE`, the same eight programs, delay 0 to 7, 200 ms each, 80 frames). The first cycle of the
    interrupt sequence by the loop cycle that BA meets: `LDA` opcode 145.15, low byte 14, high byte 13, **read of `$C300` 12**, `BEQ`
    opcode 14, offset 13, third cycle 16. Every frame of a phase gave the same cycle. That is the 6510 build's table in all 7 phases
    (before: `$C300` 15). Lines (stalled loop cycle | BA low | IRQ high | core given IRQ | first held | held completes | BA high | sequence
    start | vector low | handler fetch): `s4 LDA $C300 | 144.55 | 145.01 | 145.02 | 144.55 | 145.11 | 145.11 | 145.12 | 145.17 | 145.19`,
    `s7 BEQ 3rd | 144.55 | 145.01 | 145.02 | 144.55 | 145.11 | 145.11 | 145.16 | 145.21 | 145.23`. The held last cycle of `LDA $C300`:
    `bce|cyc 186050|00c300 R|rdy 1|irq 1|sync 0|vda 1 vpa 0`, `bce|cyc 186051|0003ae R|rdy 1|irq 1|sync 1|vda 1 vpa 1` (the dropped
    fetch), `bce|cyc 186052|0003ae R|rdy 1|irq 1|sync 0|vda 0 vpa 0`, `bce|cyc 186056|00fffe R|...`: the IRQ is taken after the `LDA`,
    as on the 6510 (second pass: the dropped fetch at 9147, `fffe` at 9152). Earliest start 145.12, latest 145.16: by the second pass's
    reading, scpu5 d gives `all` 44 and `any` 40 on the board. The 6510 build was not run again: it has neither `s816_cpu` nor
    `scpu_cache.v` (`c64_top_c64scpu.v`, `C64SCPU_CPU6510`).
  - `run_irq.sh`, its main run on this machine (the script's commands; its two control builds are not run): `PASS irq`; `15 C64 RAM
    bytes (verdicts, exact counts) and 35 SuperRAM bytes of the S3 block equal the model`; `marks| completed 65816 writes: $0B02 3 (model
    3), $0B03 2 (model 2) ok`; `rti| loops of 20 and 10 RTI (PHI2 cycles, 1 MHz): emulation 483 and 243, difference 240 (model 240: RTI 6
    cycles); native 463 and 233, difference 230 (model 230: RTI 7 cycles) ok`.
  - The bigr fix, a next-line prefetch for data reads (`scpu_cache.v`). A data miss (`dgo` with `f_if` = 0) sets `dstream`, its prefetch
    advances it; a data read (`rd_done` without `rd_if`) in that line sets `dpf_pend`; `dpgo` fetches `dstream + 1` when the engine is
    free (`pfree`, the old condition of `pgo`) and no program prefetch waits. Same engine, same coherence guard (`pf_cur`, `kill_q`). No
    new RAM, `cm` keeps its one write port; `scpu_mem.v` is unchanged (it gave `rd_done`, `rd_if` and `rd_ln` already). Cost, yosys
    `synth_xilinx` of `scpu_cache.v` alone at IW = 11, before / after: FF 173 / 196 (+23), CARRY4 29 / 35, LUT 377 / 378, RAMB36 8 / 8.
    Vivado's count comes with the pipeline build.
  - `tb_scpu_cache.v` has a fourth race, race_d: race_a on the data stream (a data miss, a data read, the CPU write in the clock the data
    prefetch would start). iverilog 13 on the Mac: `ok   race_a: line 6 cached and equal to the DDR2`, `ok   race_b: line 141 cached and
    equal to the DDR2`, `ok   race_c line 61: line 61 not cached`, `ok   race_c: the byte write to line 90 during the invalidate kept
    (byte 5 = ab)`, `ok   race_d: line 301 cached and equal to the DDR2`, `PASS tb_scpu_cache`. **The race_d line was not evidence** (review,
    2026-12-12): line 301 is outside the bench's DDR2 model (`mem [0:4095]` = 256 lines), the fill and the model both read X and `check`
    compared them with `!==`, so race_d printed ok whatever the RTL did (also under `SCPU_MUT_NOPGOWR`). The fixed bench and its runs are in the
    entry "D6 review fixes" below.
  - The bigr loop of the first pass (20 MHz, mode $80; PHI2 cycles per sweep, `mark|1` minus `mark|0`): before 3156, 1716, 1706, 1707;
    after 2650, 1723, 1711, 1713 (`mark|0|1031|frame 0`, `mark|1|3681|frame 0`). That program starts at PHI2 cycle 1031, while
    `c64scpu_ramd` still sweeps the C64 RAM into its slots after configuration (job M, which `c64scpu_ddrx.v` serves before S). A
    probe in a scratch copy of the testbench, first sweep, after: `pfq|demand 11: req->issue 515 ns, issue->data 481 ns, data->core 40 ns
    | prefetch 2024: 619 / 506 / 39 ns | jobs R 0 M 2084 W 0 S 2035 SW 257`. So the first pass's 3156 includes that wait; the board's
    sweep ends long before a program runs.
  - The same loop after a wait of about 6 ms at 20 MHz (the M sweep is over): before 2980, then 1706, 1706, 1707; after 1744, then
    1711, 1708, 1710. The first sweep is 33 PHI2 cycles above the later ones (was 1274). The later sweeps cost 2 to 5 PHI2 cycles more
    (17 sweeps: 1705-1708 before, 1708-1714 after; 0.2 %): the chain also fetches a next line that is cached (`cm` has no second read
    port to look it up). Where those cycles go is not measured.
  - `run_irqmir.sh` (diagnosis, both fixes), compared with the same script on the machine before: the same verdicts in both programs
    (`FAIL irqmir (cycles A0, cycles B0, rule 1)` before and after: the model's start offsets, §5 2026-11-19/20); every IRQ check ok
    (`ok   irq A1: vector pulls 47 against 47 underflows`, B1 47, kernal 74 and 74). Changes: phase 1 (masked, cold cache at 1 MHz) ends 7
    and 2 PHI2 cycles earlier, its first pass is 1 and 2 cycles longer (`first deviating pass: #1, ends at lev 1608, model 1606 (+2)`, was
    +1; kernal +4, was +2; kernal `mem` holds 4, were 2). Phase 2: the maximum IRQ edge to vector pull is 45 (was 29; kernal 43, was 32):
    every 12th IRQ comes 16 cycles earlier against the program and is pulled at the same cycle (`irq|2|384272|384299|27` before,
    `irq|2|384256|384299|43` after); the others take 8 to 13 cycles in both.
  - Not run: the board (scpu5, scpu6), the Vivado build (the pipeline after the push), `run_irq.sh`'s two control builds, the other
    c64scpu benches (among them `run_mdust.sh`, whose smc and hudx collisions run the prefetch against self-modifying code), lint,
    `tools/dev.sh`.

- **2026-12-12, D6 review fixes (branch `t241-135-analysis`).** A review of the two D6 commits found five points; each is fixed here.
  - The cache bench (`tb_scpu_cache.v`): race_d ran on lines 300/301, outside the DDR2 model (`mem [0:4095]`, 256 lines), so the entry above
    proved nothing. race_d now runs on lines 200/201 (inside `mem`, used by no other race), and `check` fails when the cached line has X bytes.
    iverilog 13 on the Mac. The X check alone, race_d still on line 301: `FAIL race_d: line 301 byte holds stale or unknown data (cache
    xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx, DDR2 xx ...)`. Line 200/201: `ok   race_a: line 6 cached and equal to the DDR2`, `ok   race_b: line 141
    cached and equal to the DDR2`, `ok   race_c line 61: line 61 not cached`, `ok   race_c: the byte write to line 90 during the invalidate kept
    (byte 5 = ab)`, `ok   race_d: line 201 cached and equal to the DDR2`, `PASS tb_scpu_cache`. With `-DSCPU_MUT_NOPGOWR`: `FAIL race_a`, `FAIL
    race_b`, `FAIL race_d: line 201 byte holds stale or unknown data (cache 11111111111111111111111111111111, DDR2 ee at byte 3 of the written
    line)`, `FAIL tb_scpu_cache: 3` (before the fix race_d printed ok in this control too).
  - `scpu_cache.v`'s comment "A demand miss always goes first" said more than the code does: a prefetch starts only in a clock without `f_go`,
    but `f_go` is 0 in the two clocks after the CPU's enable (`scpu_mem.v` `need_rd` waits for `settled`), so a waiting prefetch can start there
    and a demand miss of the next cycle waits for its fill and `quiet`. The comment now says that; no RTL change.
  - The `+PFDBG` probe of `tb_c64scpu.v` matched only the program-stream prefetch; it now also prints a CPU write to `dstream + 1` in the clock
    the data prefetch would start (`pfcoin|<clk>|dstream <line>`).
  - An NMI during an interrupt sequence was lost (upstream, widened by D6): `s816_cpu.vhd` cleared `NMI_SYNC` at every last cycle with
    `NMI_ACTIVE`, also at the last cycle of an IRQ or NMI sequence, where `GotInterrupt` only goes back to 0 and nothing is taken; before D6 a
    vector-high read held by RDY kept it by chance (`RDY_IN_DELAYED` = 0). A C64's CIA2 holds /NMI low until its ICR is read, so no second edge
    comes. Fix (`tools/scpu_vendor816.py` `held_int()`, `s816_cpu.vhd` regenerated, `--check` ok): in emulation mode the clear also needs
    `GotInterrupt = '0' or EF = '0'`, so the NMI stays set and is taken after the handler's first instruction; native mode clears it as upstream.
    The comment "cleared only when taken" (`s816_cpu.vhd`, generator docstring) said more than the code did and now says what it does.
    Cost: two more terms in the clear's enable, no register.
    Probe (scratch, not in the repository): CIA1 timer A raises /IRQ, CIA2 timer A /NMI 12 - k cycles later (one-shot timers, 16 trials k = 0..15),
    the CPU in a NOP sled, display off, software 1 MHz; the NMI handler stores the PC its sequence pushed (`+DUMP=02a0`: per trial PCL - $00 of
    the IRQ handler at $0400, 2 = after its first instruction `LDA #$00`; $CD = $03CD in the sled, the NMI came first; $FF = no NMI).
    `+TRACE816 +NMIDBG` give the NMI edge against the 7 bus cycles of the IRQ sequence. Before (the D6 machine): `dump|02a0|03 03 03 02 02 ff
    ff ff ff ff ff cd cd cd cd cd`: the six trials whose edge falls after bus cycle 1, 2 or 4 of the sequence lose the NMI (`5 | 4 (of 7) | lost
    (no $FFFA pull)`, ... `10 | 1 (of 7) | lost`). After: `dump|02a0|03 03 03 02 02 02 02 02 02 02 02 cd cd cd cd cd`, `5 | 4 (of 7) | pushed PC
    $0402, $FFFA pull +7`, ... `10 | 1 (of 7) | pushed PC $0402, $FFFA pull +7`: taken after the handler's first instruction; the other ten
    trials are unchanged. The 6510 build (`C64SCPU_CPU6510`, the same program at its own addresses): `dump|02a0|04 03 03 02 02 02 02 b0 b0 b1 b1
    b2 b2 b2 b2 b2`: its NMI latch is cleared only at the pull of the NMI vector, which it picks inside the sequence
    (`vendor/icepi/6502n/proc_control.vhd:489`, `proc_interrupt.vhd:90-101`); in trials 7 to 15 the NMI vector comes first (pushed PC in the
    sled), the IRQ after its RTI. So the 65816 now loses no NMI; in trials 7 to 10 the order still differs from the 6510's (the 6510 runs the NMI
    handler first, the 65816 after the IRQ handler's first instruction): the 65816 does not take the NMI vector inside an IRQ sequence.
  - On the machine with all fixes (built from this tree, `build_machine.sh` with the SuperCPU map, GHDL in a container, Verilator 5.052 on the
    Mac): `run_irq.sh`, its main run (the script's commands; the two control builds not run): `dump|0330|19 19 05 19 19 19 00 02 02 02 05 00 00 00
    00 00` (the D6 run's line), `15 C64 RAM bytes (verdicts, exact counts) and 35 SuperRAM bytes of the S3 block equal the model`, `marks|
    completed 65816 writes: $0B02 3 (model 3), $0B03 2 (model 2) ok`, `rti| ... difference 240 (model 240: RTI 6 cycles); native ... difference
    230 (model 230: RTI 7 cycles) ok`, `PASS irq`.
    The scpu5 d probe of the D6 entry (`+BAPROBE`, the same eight programs, delay 0 to 7, 200 ms each, 80 frames), the first cycle of the
    interrupt sequence by the loop cycle that BA meets: `LDA` opcode 145.15, low byte 14, high byte 13, **read of `$C300` 12**, `BEQ` opcode
    14, offset 13, third cycle 16; every frame of a phase gave the same cycle (`s4 LDA $C300 | 144.55 | 145.01 | 145.02 | 144.55 | 145.11 |
    145.11 | 145.12 | 145.17 | 145.19` 10 frames, `s7 BEQ 3rd | ... | 145.16 | 145.21 | 145.23` 16 frames): the D6 table, unchanged.
  - `cores/c64scpu/PROVENANCE.md` said "five changes of behaviour" of the 65C816 and stopped at D4: it now lists seven (D6: IRQ and NMI after a
    held last cycle in emulation mode; the NMI kept through an interrupt sequence) and the cache's next-line prefetch of data reads.
  - `run_mdust.sh` on the same machine, its nine machine runs, each by the script with `MDUST_ONLY=<label>` (that skips its control build
    smc_nokill and the iverilog unit runs, which ran on their own above): `PASS mdust menu20`, `menu1`, `scroll`, `hud`, `hudx`, `stz`, `smc`,
    `stars`, `stars60`. smc: `mdust| smc ok   no stale code line executed: marker 1 (every result of every pass right) 2 x, marker 2 (a result
    of an older pass) 0 x`; hudx: `mdust| hudx ok   write spacing (code evicted every frame): 0 of 9 later chains slower than writes + 1; worst
    23 writes in 23 PHI2 cycles`, `mdust| hudx ok   DDR2 copy: 0 wrong in the DDR2 at the end`.
  - Not run: the board (scpu5, scpu6), the Vivado build (the pipeline after the push), `run_irqmir.sh` (it drives no NMI), the control builds
    of `run_irq.sh` and `run_mdust.sh`, `tb_scpu_cache.v -DSCPU_MUT_NOINVDEFER`, the other c64scpu benches, lint, `tools/dev.sh`.

- **2026-12-12, run 48947692799 (`5dc07b3cd`, "[sims]"), green.** Sims: `c64scpu_base`, `c64scpu_emu`, `c64scpu_irq`, `c64scpu_map`, `c64scpu_mdust`,
  `c64scpu_mirror`, `c64scpu_speed`: all `PASS`. Vivado (builder, `build_mono_c64scpu/timing.rpt`, `utilization.rpt`): WNS 0.052 ns, WHS 0.019 ns;
  Slice LUTs 24165 of 32600 (74.13 %), Slice Registers 24577 (37.69 %). Open: the board, scpu5 d (all 44, any 40) and scpu6 bigr.
- **2026-12-12, merged into integration (#329)** for 0.3.2. Open: the board, scpu5 d (all 44, any 40) and scpu6 bigr.
- **2026-12-12, the T241.1 suite is lost.** The programs that measured #135 (scpu1-scpu6 and the REST driver `tests/c64scpu/rest.py`, 2026-11-21) were never committed: not in this repository, not on Gitea (`t241-rmw`, `refs/backup/t241-bench`), not on the board (only `/SD/t241/meas.prg`, the S4 program of `tests/scpu_meas/`). The D6 fixes cannot be measured on the board as scpu5 d and scpu6 bigr; Metal Dust, Boom and the demos of #108 are the check that nothing broke. Alex (translated): "Always persist test programs!"
- **2026-12-12, board check of the D6 fixes** (`/SD/cores/c64scpu.cor`, sha256 `850a2fe1063313dc...`, the integration build of `b8640ba4e`): Alex
  (translated): "Metal Dust is all OK, the Boom intro of the cracker group too, the game too." No regression of the IRQ and cache changes seen.
- **2026-12-12, closed (Alex, translated: "close it").** Asked with the sim proof, the board check and the lost suite: DONE, #135 closed with a comment.
