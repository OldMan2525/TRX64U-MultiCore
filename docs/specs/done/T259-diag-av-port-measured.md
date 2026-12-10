# T259 — The diag core measures the A/V port: which group carries what, the bit order, RGB, SYNCn and FB; the tester's working values become presets

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: BUILT (P1-P4, P6) and on `integration`; P7 (D21, the menu on the analogue picture) in progress on `t259-p7` (2026-11-29); board 2026-11-26 (RGB, Sony) and 2026-11-27 (luma, Sony; luma, chroma, composite at NTSC 60 and 50 on Rick's 1702, #73). D6-D15 (2026-11-27):
the output for the host, the C128 and the C64SCPU is built from the standards (P5, its own change); chroma and composite are seen
when it is built. D17 (2026-11-27): the 576p canvas is 720 x 540 (PAL overscan). P5 built 2026-11-28 on `t259-p5` (§5): the gateware half (`av_port`, `av_guard`; host, C128, C64SCPU; benches pass) and the app half (the settings of every core, D8, D12, D13, with T235 D4; host S-Video); open: the D11 trigger (question 5), the full build, the board. Built 2026-11-24 on branch `t259-diag-av`. Written PROPOSED (2026-11-23) in the TRX64-Ultimate session at
Alex's request, for MultiCore to register and build; T259 was kept for it (Alex, 2026-11-23). Registered 2026-11-24, Alex
(translated): "ok, let an agent build this on an extra branch (T259) into the diag core please. I get the cable today/tomorrow
and can test it."
**Repo:** TRX64U-MultiCore — the diag large core (`cores/diag/`: `rtl/diag_avout.v`, `rtl/diag_yc.v`, `diag_regs.v`, `mono/top.v`), the
diag core app (`coreapp/cores/diag.cc`, the A/V page, the TOML test runner), `cores/diag/sd/tests/`, `tests/`.
**Number:** T259.
**Origin:** Alex, 2026-11-23 (translated): "It would be good to give OldMan (Rick, from the ticket) an extended diag core through
MultiCore." TRX64-Ultimate wants a working analogue output in its own `c64_basic` bitstream ("I would like us to get a working
analogue video out *here* and then give it to the MultiCore project", translated), and both need the same facts about the port first.
GitHub issue #73 (open).
**Depends on:** T201 (the diag A/V test, its knobs, walk and result files), T140 (the C128 encoder, the group map of D24 item 1).
**Milestone:** M3 (the multi-core work, ADR-0003); Alex may set another.

---

## §1 The problem

The analogue output works by observation, not by measurement. T140 S1 (which DAC group carries luma, chroma and composite, the bit
order inside each group, what `AVID_SYNCn` and `AVID_FB` do on the THS8136, the full scale) was never done. Today's map rests on a
boundary scan of Gideon's firmware and on what two TV sets showed, and the two sets disagree:

- **The three groups** (`cores/c64scpu/mono/c64scpu_avpins.v`, the same in the C128 and diag cores), MSB first:
  - A: G9 R9 G7 G6 G4 G3 B9 B6 (balls C20 B22 D21 E22 F21 G22 C19 E19)
  - B: R4 R3 B8 B7 B5 B4 B3 B2 (balls A19 B18 D20 D19 C18 F19 C17 F20)
  - C: R8 R7 R6 R5 R2 G8 G5 G2 (balls B21 A21 B20 A20 A18 D22 E21 G21)
- **Alex's Sony, 2026-10-31** (S-Video SCART cable, Y to the SCART video pin; the Sony takes no Y/C on SCART, so only the luma pin is
  seen): with Y on group A the luma pin showed the composite word, so the C128 moved Y to group C and CVBS to group A (`SWAP_YCV = 1`,
  diag `perm` 5 = CV C Y). Colour on this set is judged through composite only.
- **Rick's NTSC Commodore 1702 on its luma/chroma inputs** (#73, T201 D3/D4): colour only with the bits of group C reversed; his
  working preset `NTSC-50.rix01` is `perm` 0 (Y=A, C=B, CVBS=C), bits C reversed, V normal, trim +60 Hz, burst 16-90 at 100 %, chroma
  gain 50 %, sync 8, blank 88, white 9/16. His later preset `rix02` (#73 comment): vsync length 6 lines (2.5 and 3 roll at 60 Hz),
  263 lines at 60 Hz, trim +120, white 16/16; the burst window has little effect.
- These two cannot both be the port's map: Y on A (Rick) against Y on C (Sony). One of the readings is wrong, or the bit order hides it.
- **The Ultimate 64's A/V pinout** (nightfallcrew.com, "Ultimate 64 by Gideon", 2018-04-24, image `u64-rgb-pinout-ok.jpg`, for the U64's
  newer mainboards), 8-pin DIN (262 degrees):

  | DIN pin | Y/C and composite | RGB |
  |---|---|---|
  | 1 | luma (S-Video Y) | G |
  | 2 | ground | ground |
  | 3 | audio out | left audio |
  | 4 | composite video | R |
  | 5 | audio in (max 3 V) | right audio |
  | 6 | chroma (S-Video C) | B |
  | 7 | not connected | composite sync |
  | 8 | +5 V (not connected on the first two revisions) | fast switching |

  The SCART side (same page, `scart-pinout.png`): 15 R, 11 G, 7 B, 20 composite video / sync input, 16 fast switching (RGB on),
  8 function switching. The C64U's port is wired the same (Alex, 2026-11-23). It fits the balls `AVID_SYNCn` and `AVID_FB` the C64U
  has. Not yet measured on a board of ours.
- **DDT's mandelbrUlt runs on a C64U with the names' map** (github.com/0x444454/mandelbrUlt 93aee1c, `sources/src/top.v`; its
  `C64U.xdc` gives the 27 AVID balls the same names as `host/c64u.xdc`, compared line by line): `AVID_R` = composite, `AVID_G` = luma,
  `AVID_B` = chroma, each word on bits [9:2] MSB first; `AVID_SYNCn` = the composite sync; `AVID_FB` = high in the picture window. His
  photo (`media/mandelbrUlt-demo-small.jpg`) shows a colour picture from a C64U. That is the U64 pinout's order: luma = G, composite = R,
  chroma = B. And FB does not blank the DAC: his burst lies outside his FB window, yet the picture has colour. (His older look_ma_no_vic,
  `cores/ddt_novic/rtl/video_pattern.v:221`, still says FB is the THS8136's blanking input; his later design contradicts that.)
- **Consequence, hypothesis H1: the port's map is the names' map** - `AVID_G[9:2]` luma (DIN 1, G), `AVID_R[9:2]` composite (DIN 4,
  R), `AVID_B[9:2]` chroma (DIN 6, B), MSB first. The scan's three groups cut across these channels (group A holds balls of R, G and B),
  so they are most likely wrong, and no setting of the diag core's `perm` and `rev` can produce H1 (those knobs move whole groups and
  reverse bits inside a group). H1 fits every observation so far: the lattice on the Sony's luma pin, Rick's colour only with odd
  settings, his chroma 180 degrees off. **H2: `AVID_SYNCn` is the composite sync on DIN 7 and `AVID_FB` the fast switching on DIN 8.**
  Both are hypotheses until S1 and S3 have run.
- **SYNCn and FB** are tied off in every core (`cores/diag/mono/top.v:1898-1899` before T259, `cores/c64scpu/mono/top.v:1438-1439`: SYNCn = 1,
  FB = 0; the sync rides in the words). What they do is not measured; H2 below.
- **RGB.** Gideon's app offers "Analog Video Mode: CVBS + SVideo / RGB" (`u64_config.cc`: `CFG_ANALOG_OUT_SELECT`,
  `VIDEO_FMT_RGB_OUTPUT` in `C64_VIDEOFORMAT`). So the C64U puts out RGB on the same DAC channels in that mode; no core of ours can. C64U
  to SCART RGB cables exist; Alex gets one (2026-11-24 or later).
- T201 P5 (carry the tester's values into the C128 and C64SCPU encoders) is not done: neither core has the sync knobs
  (`git grep vlen` in `cores/c64scpu`, `cores/c128`: none).

Parts:
- **P1 Channel probe**: a new knob `map` chooses how the words reach the balls: "names" (H1: a word per `AVID_R`, `AVID_G`,
  `AVID_B`, bits [9:2], with `perm` and `rev` acting on these three channels) or "scan groups" (today's map). A test picture names the
  channel the TV is looking at and its bit order, by one photo.
- **P2 RGB mode**: R, G and B on the three channels, channel and bit order per knob, for SCART RGB cables (under H1: R on `AVID_R` =
  DIN 4, G on `AVID_G` = DIN 1, B on `AVID_B` = DIN 6).
- **P3 SYNCn and FB**: knobs for both pins, so their effect is seen and recorded (under H2: SYNCn the composite sync for SCART pin 20,
  FB high to switch a SCART TV to RGB).
- **P4 Presets**: the tester's and Alex's working values as named presets on the A/V page and in the walk files.
- **P6 Playground** (D3): every knob of the A/V page (the T201 knobs and P2/P3's) is editable live as a free value over its whole
  register range, not only from a fixed list of choices; the current set is saved to the SD card as a named preset (the P4 format) and
  loaded back.
- **P5 Hand-over**: the measured map and the working values go to the C128 and C64SCPU cores (T201 P5) and to TRX64-Ultimate
  (`c64_basic` analogue output, its own spec there); then, by D2, to every core where it fits and to the host. If H1 holds, the C128
  and C64SCPU need their ball map changed (`c128_avpins.v`, `c64scpu_avpins.v`: a word per named channel) before any other value of
  Rick's or the Sony's is carried over, because those values were found on the scan groups.
- **P7 The menu on the analogue picture of every large core** (T140 D23, D21; board 2026-11-29): the eleven large cores other than the PET send their
  native raster to the port, the menu is never in it; the scan-out of the pixel layer (`av_rgb.v`, as the host and the PET) takes the
  port while the menu is shown. The scan-out's line is nominal for every pair of System Mode clock and standard (60 Hz on the PAL clock
  was 3.7 % too long: the S bend of the Apple IIe's and the PET's menu) and its window is narrower and centred (D22: the Sony cut both
  edges); the host's `av_rgb.v` is the file every core copies.

## §2 Scenarios

```gherkin
Scenario: S1 the channel probe names the pin the TV shows
  Given the A/V page set to "Channel probe", map "names" first (H1), then "scan groups"; channel N under test (R, G, B; or A, B, C)
  And   channel N carries a full luma word: sync tip, blanking, and in the picture eight bars, bar k with only bit k set, then a bar of all bits
  And   the other two channels carry the blanking level, no sync
  When  the TV's input (luma, composite, or the SCART video pin) is looked at for each N in turn
  Then  the TV locks only for the channel wired to that input (under H1: G for luma, R for composite)
  And   the bars of that group get brighter from bar 0 to bar 7 if the bit order is the listed one; any other order shows in the photo
  And   the answers ("Picture stands?", "Bars get brighter left to right?") and the step's settings go into the result file

Scenario: S2 RGB on a SCART RGB cable
  Given the A/V page set to "RGB", map "names" (H1), the C64's palette as R, G, B words on the channels chosen by the permutation knob,
        bit order per channel, SYNCn and FB as H2 says
  And   a step with only one channel lit (a ramp), the others at 0
  When  shown on a TV through a C64U to SCART RGB cable
  Then  each lit group shows as one primary colour, named by the tester, and the ramp runs dark to bright
  And   the colour bars show the C64's colours with the right map

Scenario: S3 SYNCn and FB
  Given knobs for AVID_SYNCn (1, 0, csync, inverted csync) and AVID_FB (0, 1, picture window, inverted window)
  When  each combination is shown in Y/C, composite and RGB
  Then  the effect is recorded per combination (no change / sync lost / blanked / TV switches to RGB)

Scenario: S4 presets
  Given the presets "Sony-PAL" (the C128's values), "NTSC-50.rix01" and "NTSC-60.rix02" (§1)
  When  one is chosen on the A/V page or named in a walk file's [base]
  Then  every knob takes the preset's value, and the result file names the preset

Scenario: S5 the walk
  Given avout.toml v3: the channel probe with map "names" (R, G, B), then "scan groups" (A, B, C) (S1), then RGB if the tester has
        the cable (S2), then SYNCn/FB (S3)
  When  a tester runs it
  Then  the result files hold every step and answer (T201 D3a/b), and the summary names the group of each input and its bit order

Scenario: S7 the playground
  Given the A/V page in playground mode
  When  a knob is set to any value of its register range
  Then  the A/V words change live as that value specifies
  And   "Save preset" writes every knob to a named file on the SD card, and "Load preset" sets every knob from it

Scenario: S6 fits
  Then  the diag core routes with WNS >= 0
```

| # | Solves | Test | Where |
|---|---|---|---|
| S1 | P1 | bench: the probe's words per group and bar (one-hot per bar, sync and blank levels); board: Alex's Sony through the SCART video pin, Rick's 1702 | `ci/sims.txt`, board, tester |
| S2 | P2 | bench: R, G, B words per permutation and bit order; board: Alex's Sony through the SCART RGB cable | `ci/sims.txt`, board |
| S3 | P3 | bench: the pins' levels per knob; board: Sony, tester | `ci/sims.txt`, board, tester |
| S4 | P4 | app test: each preset sets every knob (`tests/coreapp/test_diagtest.cc`) | `tests/` |
| S5 | P1-P4 | app test: the walk writes every step; board: a full walk | `tests/`, board |
| S7 | P6 | app test: a free value per knob reaches av_cfg; save and load give the same knobs; board: Alex tunes PAL RGB | `tests/`, board |
| S8 | P7 | pilot NES and C64SCPU: board, the menu on the TV (RGB and S-Video) with the game running and frozen, the game picture native again when the menu closes, the Sony and the 1702 keep the lock at both switches | board |
| S9 | P7 | every other large core (amiga, amiga1200, c128, c264, cpc, snes, neogeo, zx, zxnext): the same board steps | board |
| S10 | P7 | the scan-out's line length per System Mode clock and standard (2004 / 2080 / 2016 / 2094 ... sys_clk) and the centred window (D22), in the host and every copy (the table in the code, yosys parse); board: the Apple IIe's and the PET's menu straight | code, board |
| S11 | P7 | app test: the menu bit (0x4F0A b4) is set while the menu is shown and cleared when the layer goes back to the core, with the mode kept | `tests/` |
| S12 | D24 | bench: a machine that stalls (NES-like without catch-up: light, heavy, a two-field pause; Amiga-like with catch-up and lost ticks; the small distributed ring of the SNES and Neo Geo): every output line has the replay's length, the samples come out complete and in order, blank lines only before the stream's vsync, the replay starts again after a pause | `ci/sims.txt` (`cores/nes/sim/run_retime.sh`) |
| S13 | D24 | board: the NES, SNES, Neo Geo and ZX Next scrolling without sideways lines, the A500 and A1200 game picture steady (no black, no flashing), RGB and composite, the Sony and the 1702 | board |
| S15 | D30 | bench per core: the core's `av_rgb.v` copy with the core's real buffer values (address, size, stride, format, as its app writes them) and its frame rate: every request inside the shown buffer, every output line nominal, 3 / 6 broad lines, the standard by the rate; the old retimer path gone or unused |
| S16 | D30 | build: every changed core routes (the pipeline's bitstream job), LUT/FF/BRAM per core against its last green run; the Neo Geo fits or D26 stands, with the report line |
| S17 | D30 | board (Rick, the 1702; Alex, the Sony): SNES, NES, A500, A1200, CPC, C264, ZX, ZX Next, PET, Neo Geo (if built) show the game picture steady in S-Video and composite; the menu over it and back |
| S18 | D32 | bench: `av_rgb.v` with the setting Auto / NTSC / PAL at 50 Hz and 60 Hz: av_port's colour system as set (Auto = the old rule), nothing else of the signal changes; app unit: the row writes the bits, per core, Auto by default; board (Rick, the 1702): CPC, C264, A1200 in colour with NTSC |
| S19 | D36 | bench (ZX Next): the F3 bit of the key register set for 60 ms while the machine is held (Freeze), then the hold released: `hotkey_5060` fires once and the rate bit toggles; the same press without the hold toggles once too; board: the menu's "F3: 50 / 60 Hz" switches 50 to 60 Hz and back (Rick: Auto colour on the 1702; Alex: the Picture page rate) |
| S20 | D37 | app unit (ZX Next): the machine's rate bit changes, the System Mode follows (60 Hz family / 50 Hz family) and the Picture page names it; board: `REG 5,95` gives the 60 Hz family on HDMI and about 60 Hz on the Picture page, `REG 5,91` the 50 Hz family |
| S21 | D38 | bench or app unit (where the cause is): the Atari at Video standard NTSC reports 60 Hz to the A/V standard, at PAL 50 Hz; board (Rick, the 1702): Starlance at NTSC, A/V colour Auto gives colour |
| S22 | D39 | bench (Atari): the NTSC frame in the frame buffer, its first and last picture line inside the lines the 60 Hz A/V window takes, and centred for HDMI; board: the STARLANCE logo line whole on the 1702, the picture centred on HDMI with integer scale |
| S23 | D40 | bench: the A500 frame writer under the same load as the A1200's `fbload` bench (the e_ port granted at the rate the arbiter gives it with the A/V scan-out reading): no line lost; board: an A500 demo with fast full-screen motion on HDMI with Analog RGB on, no stripes |
| S14 | D25 | the C128 in 80 columns: the Sony shows the VDC (the pixel layer scanned out), in 40 columns the VIC's raster; the menu over either and back; app test: the layer bit (0x4F0A b4) with the menu bit | board, app test |
| S6 | All | Vivado report | CI |

No negative controls in the benches (T174 D5.4, T239.3 D30: negative tests only for persistence).

## §3 Decisions

- **D1 (Alex, 2026-11-23):** the extended diag core goes to Rick through MultiCore; TRX64-Ultimate takes the results for its own
  `c64_basic` analogue output and builds and proves that first, then gives it to MultiCore.
- **D2 (Alex, 2026-11-23, on open question 1):** once the port is decoded, the analogue output (Y/C, composite and RGB) goes into
  every core where it fits, the host included. Alex (translated): "Into the cores as soon as we have decoded it, all where it fits,
  the host too. Missing analogue video out is a big point of criticism from the retro nerds." Each core's room is measured, not
  assumed; a core where it does not fit is named, with its numbers, for Alex to decide. The host change is a host change (T140
  Repo line: Alex approves it, `host_pin` in the same commit).

- **D3 (Alex, 2026-11-23, on open question 2):** Alex tunes first, on his Sony through the SCART RGB cable, with a range editor and
  playground (P6): PAL RGB until it is right, NTSC too if the Sony takes it. Then Rick tunes NTSC S-Video. Alex (translated): "then
  hopefully we need nothing more for PAL S-Video." What carries PAL S-Video then: the group map and bit order from RGB (S1, S2), and
  PAL chroma (burst, V switch, levels) seen in composite on the Sony (SCART pin 20 carries Y + C). Y/C as two pins on a PAL set:
  Alex plans to bring up his Commodore 1084 (PAL, luma/chroma inputs); that needs a C64 8-pin DIN to cinch cable (luma, chroma,
  composite). Until that runs, PAL Y/C is untested; that is named here, not hidden.
- **D4 (Alex, 2026-11-24, on the D24 ledger):** the diag app's growth for P4 and P6 is an exception of the ledger
  (`tools/d24_ledger.txt`: `portdiag.cc` +59, `portdiag_regs.h` +1, `diagtest.cc` +113, `diagtest.h` +6). Alex (translated): "yes of
  course, I want T259 so that we can measure." Why no generic path fits: a contributed range setting has at most 16 values, the
  playground (D3) needs free values up to the register's range (0..1023), and a suite could not hold A/V walks.
- **D5 (Alex, 2026-11-26): DSP use of the analogue output is decided per core later; maybe two variants.** DDT wrote to Alex (forum PM,
  2026-11-26) that his Mandelbrot core's PAL encoder uses no DSP and asked that video output (the scaler too) leave the DSPs to the
  emulator cores; he also asked for a setting that switches the three A/V pins to analogue R, G, B and to component (Y/Pb/Pr). Alex
  (translated): "Leave the DSP thing, we will look at what suits the cores best ... maybe we also make 2 variants of video out, with DSP
  and without, because depending on the core it needs different approaches." Today `cores/diag/rtl/diag_yc.v:164` multiplies
  (`dsel * gain`). Component is not in D2's list (Y/C, composite, RGB).
- **D6 (Alex, 2026-11-27): the analogue output is built from the standards, not tuned.** Alex (translated): "These are all standards.
  You know the pins (xdc), you have one example for PAL from DDT, you have running RGB. So what keeps you from anticipating the rest from
  the standard definitions and building it? Where is information missing that is NOT defined in the standards?" None is missing. Of
  the board only these are not in a standard, and all are known:
  - the ball map and bit order (H1; RGB 2026-11-26, luma 2026-11-27);
  - the two pins (2026-11-26: `AVID_SYNCn` the composite sync the SCART TV takes, `AVID_FB` high switches it to RGB);
  - the DAC's code scale: white = 175 codes (the `Sony-RGB` white level 11/16) is right on the Sony, so 175 codes are 0.7 V; sync 0 and
    blanking 77, the C128's codes, are 0 V and 0.3 V on that scale.

  Timing, sync widths, burst position and amplitude, the subcarrier (4.43361875 / 3.579545 MHz from the System Mode's clock), the PAL
  phase alternation and the U/V weights come from the standards. DDT's mandelbrUlt (§1) is the working PAL encoder on a C64U. The person
  gets no encoder knobs; the diag core keeps them as the measuring tool.
- **D7 (Alex, 2026-11-27): who gets it.** Alex (translated): "The host gets it in any case AND the cores that could do it back then."
  That is the host (RGB only today, `host/av_rgb.v`) and the C128 and the C64SCPU (Y/C and composite on the scan groups today,
  `c128_avpins.v`, `c64scpu_avpins.v`; they move to the names map). trx64u is TRX64-Ultimate's (D1).
- **D8 (Alex, 2026-11-27): the analogue standard is the machine's.** Alex (translated): "PAL on the analogue output is ALWAYS 50 Hz,
  NTSC always 60. Full stop." and "PAL/NTSC are CPU settings first." The analogue output follows the System Mode (the machine's clock
  and raster) and has no standard setting of its own. HDMI keeps following the machine on the VIC path (`host/mode_req.v`: a C64-type
  core is held to the System Mode's family; Alex: "That can stay"). How the HDMI Picture item shows it: T235 D4.
  Amended the same day (Alex, translated): "interpret T259 D8 for these platforms [Amiga OCS/ECS/AGA, SNES] so that the native video
  timing of the core is what counts, not necessarily a C64-like PAL/NTSC raster." The analogue output carries the core's own raster
  (lines, line rate, interlace, hires) as the machine makes it; PAL/NTSC is the machine's setting that makes that raster. Alex's
  impulses of 2026-11-27 for the Amiga and the SNES (RGB first, native timings, a common layer, the tap before the HDMI scaler, a guard
  against 31 kHz modes, the cost per core) are open question 4, under review, not decided.
- **D9 (Alex, 2026-11-27, on open question 4, the 31 kHz guard): the common layer is two blocks, the foundation and the 31 kHz guard;
  only the Amiga takes the guard.** Alex (translated): "only the Amiga - nobody else has that, right? I think the common layer should
  consist of 2 building blocks, the foundation and then the 31 kHz guard. Rick may extend his Atari ST, it could be similar there (but I
  don't know)." The foundation (RGB pixel, sync, blank, timing in; DAC map, levels, optional PAL/NTSC encoding out) is in every core
  that has an analogue output; the guard (line rate outside the 15 kHz band: the port goes black) is a separate module that a core
  with 31 kHz modes adds.
  Amended (Alex, 2026-11-27, translated): "The 31 kHz guard should really be a timing guard. Not only the Amiga and possibly the Atari
  ST can deliver problematic timings; unusual raster frequencies or faulty core configurations could occur too. The modular decision D9
  is good. I would only make the interface such that other frequency ranges can be checked later." So the block is the **timing
  guard**: it measures the source's line rate (and field rate) and passes the picture only inside the band its parameters name (the
  15 kHz television band first); outside it the port goes black. The band is a parameter of the module, not a constant in it.
- **D10 (Alex, 2026-11-27): the Y/C and composite encoder goes into the host too.** Alex (translated): "the encoder has to go into the
  host, because the host menu should have the picture too, right?" A person with only an S-Video or composite set needs the host menu
  there. The host's encoder also serves the DFX cores (apple2, atari800, vc20: the host scans their frame buffer out, `host/av_rgb.v`).
  Its room in `pb_l1` (13,735 of 17,400 LUT, T265) is measured before it is built. Alex asked whether the VC-20 and the C16 should become
  large cores instead of DFX; the C16 (`cores/c264`) is one already, the VC-20 is DFX (open).
- **D11 (Alex, 2026-11-27): with the analogue port as the main output the host menu is drawn on the 576p canvas (PAL) or the 480p
  canvas (NTSC), not on 960 x 540.** Alex (translated): "576p or 480p, because it looks awful, I think." The canvas choice is the one
  `coreapp/src/video.cc` already makes for those HDMI rows (the row's size below 960 wide; 576p 720 x 540 since D17); the setting that picks the main output is
  Alex's plan "Primary out: HDMI / Analog" (TRX64U-FW session, 2026-11-27).
  Clarified (Alex, 2026-11-27, translated): "576p/480p as the host canvas is not automatically an analogue 15 kHz signal ... for the
  actual analogue output you still need a fitting mapping onto the 15 kHz raster, including the correct synchronisation. A 576p canvas
  must not simply land at the SCART output with progressive 31 kHz timing." The canvas is the menu's logical resolution only. The
  analogue port always runs a 15 kHz raster with its own sync (`host/av_rgb.v`: 312 / 263 lines, csync); the canvas reaches it two
  lines into one or interlaced (the spike of the TRX64U-FW session, 576i / 480i), never as 576p / 480p.
- **D12 (Alex, 2026-11-27, on open question 3): every core has the same two picture settings, and PAL/NTSC comes from the CPU's
  mode.** Alex (translated): "Every core shall have - HDMI: Default from Host, Default from EDID, the values from EDID. Analog: from
  Host / off / RGB / S-VIDEO. Whether PAL/NTSC comes from the CPU mode." So:
  - **HDMI:** "Default from Host" (the host's mode), "Default from EDID" (the screen's preferred mode), then the resolutions the EDID
    names. No rate in the choice (T235 D4); the rate follows the System Mode (D8).
  - **Analog:** "from Host", "Off", "RGB" (R, G, B with SYNCn and FB), "S-Video" (luma on G, chroma on B; composite on R at the same time).
  - **PAL/NTSC:** the core's System Mode (the CPU setting), nowhere else.

  Generic, in the SDK, for every core (T192 D24). Open question 3 is answered by D9 and this.
- **D13 (Alex, 2026-11-27): every core's Analog setting starts at "from Host".** Alex (translated): "All start with from host for now
  ... then one can change it." The per-core table of his impulses (Amiga and SNES RGB first, the Commodore 8-bit cores S-Video) is not
  a default; the person sets a core away from the host's value.
- **D14 (Alex, 2026-11-27, on D5): one standard solution, the host's building block; a DSP variant only where a core needs it.**
  Alex (translated): "That is indeed to be seen per core when building; I think we lay down a standard solution with the host's
  building block, and if a core then needs DSP, that is the alternative in the toolkit." Each core's room is read from its build.
- **D15 (Alex, 2026-11-27): the VC-20 stays a DFX core** ("try it as DFX"); its analogue picture comes from the host's encoder.
- **Chroma and composite (2026-11-27):** not an open measurement. By D6 they are built from the standards on the known pins; seeing
  them on a set with S-Video or composite inputs is the normal test of the built output, not a precondition.
- **Coordinator, 2026-11-24 (the diag core's UI is not judged for UX):** the Groups and Bits A/B/C labels keep their names under Map =
  Names (the walk texts say A = R, B = G, C = B); a playground value leaves the row's label as it was; the GOOD answer of the avrgb and
  avsync choice questions is form only (said in the files); `NTSC-50.rix01` is NTSC at 50 Hz, `NTSC-60.rix02` NTSC at 60 Hz, as §1 reads.

- **D18 (Alex, 2026-11-28): P5 (the analogue output, with T235 D4) is built in parallel with the board fixes of main-3624ec20.** Shown
  that P5 is foundation work (a full build of every core) and that the rule of 2026-11-16 holds everything else while such a bundle is
  open, Alex (translated): "A and B can run in parallel, can't they?" - "Yes, do it." So the board fixes (Neo Geo, the Atari's BASIC
  setting and menu key, the C128 port of `c128-integ`) merge into `integration` while P5 is open; P5 is rebased onto `integration` before
  its one full build. With it (translated): "more coding, less iterative testing. That is annoying."
- **D19 (Alex, 2026-11-28): every core gets the analogue output, not only the three of D7.** Told that P5 builds it into the host (and
  through it the DFX cores, D10), the C128 and the C64SCPU only, Alex (translated): "But the analogue video should go into every core.
  All of it. That is the purpose of 259 ???" and "all cores. I said that clearly, in my view." D7 named who comes first, not who is
  left out; D2 stands. So P6: the ten large cores without it (amiga, amiga1200, c264, cpc, nes, snes, neogeo, pet, zx, zxnext) get
  `av_port` and `av_guard` with their own picture path, the A/V capability bit and the Analog row, in one full build together with the
  gateware of #146, so that 0.3.0 waits for one build, not two. P5 (PR #173) merges as it is: P6 builds on it.
- **D20 (Alex, 2026-11-28, on D11's trigger, open question 5 of P5): no "Primary out" setting.** Alex (translated): "I don't get it.
  If I want analogue, I set it to 'analog' or 540p." The person who watches the analogue port picks the 576p (PAL, canvas 720 x 540,
  D17) or 480p (NTSC) Picture row; the canvas follows that row as `coreapp/src/video.cc` already does, and Analog (D12) switches the
  port itself. D11 needs no trigger of its own.

- **D21 (Alex, 2026-11-29, translated: "Oh Claude. Every time such rubbish. Repair it, please."): the menu on the analogue picture is
  built (T140 D23), P7.** §4 had left it out although D23 (2026-10-31) says every core with an analogue output shows a menu. The way,
  chosen in the reading of 2026-11-29 for the shortest path: the native raster stays the game's picture (D8, the Amiga and SNES timings
  of 11-27 untouched); while the menu is shown, the port takes the pixel layer's scan-out, `av_rgb.v` as in the host and the PET, at
  the standard of the native raster (no standard switch for the TV); the core app says when (0x4F0A b4, written with the mode by
  `ui_show` / `ui_hide`; the host's mode_req keeps b7:4 at 0). One `av_port` per core: the scan-out exports its sync, window and
  pixel (a parameter of `av_rgb.v`, the host keeps its own port), the core's top switches the port's input, so the DAC words stay in
  the I/O flops. Each large core gets the host's `pix_layer.v` (the A/V requester, the only difference to the copies, 77 lines) and
  `av_rgb.v` in its `mono/host/`. Alex's order of 11-29 (translated: "a fix for 2 of the cores here and then apply it to all"): NES and
  C64SCPU first (S8), then the other nine (S9) in one build; the host's own `av_rgb.v` (S10) goes with the next host build.

- **D22 (Alex, 2026-11-29, board: the pilot's menu on the Sony, translated: "As with the host menu, something is missing at the right of
  the border, and left and right in the menu ... has nothing to do with the ratio or scaling, whatever is set"; then "The menu concerns
  the host menu too! and I think all the others"): the window of the scan-out is narrower and centred, in the host too.** The Sony
  showed the C64SCPU's menu cut left and right (D21's 1600 sys_clk window, 50.8 us, from 10.5 us after the sync's edge) and the VIC
  picture's right border cut. Read from the photos: the Sony shows about 11.5-60.5 us of the line. So the window is 1440 sys_clk
  (45.7 us at the PAL clock, 44.0 us at the NTSC clock), centred 36.1 us after the sync's edge (HA0 by vmode: 418 / 461 / 463 / 420),
  and the VIC raster of the C64SCPU and the C128 sends its sync 6 dots later at 50 Hz (XS 11, was 5: the 400-dot window centred 36.2 us
  after the edge; 60 Hz unchanged, not measured). `host/av_rgb.v` takes the change (Alex's second sentence is the approval of the host
  change, T94 D13; the host pin is renewed in the same commit) and becomes the file every large core copies unchanged (PORT 0), the
  PET's copy with its distributed line buffers; the host's frame-buffer cores (apple2, atari800, vc20) get it with the host build.

- **D23 (2026-11-29 evening, board: the pilot's NES menu on the Sony at 60 Hz, Alex, translated: "the menu is there, but 'overscan' or
  whatever the problem is").** The NES's menu lost its top bar and its foot: a 540-line canvas goes out as 270 averaged lines, which the
  60 Hz window (240 lines) cropped, 15 a side, and the TV hides some more. So a source of more than 1.25 x the window (the menu) is
  fitted, not cropped: into 272 rows at 50 Hz and 224 at 60 Hz (what a TV shows of 288 / 240, D17), 2 or 3 source lines a row by a line
  accumulator, the first two averaged; the 50 Hz menu (540 into 270) steps 2 every row as before. Any other height stays 1:1 (the
  frame-buffer cores' pictures). In `host/av_rgb.v`, so in every copy.

- **D24 (Alex, 2026-11-29, on the NES's distortion, the cache miss that stops the machine mid-line, §5; translated: "ok, we did say it is
  fine to have 2-3 different implementations, because some cores a) have too little room or b) need their own solutions").** The four
  cores whose machine stops on a miss (NES, SNES, Neo Geo, ZX Next) get a retimer between the machine and `av_port`, in place of the
  plain crossing `av_xclk.v`: the machine writes its lines into a buffer of a few lines; the port's raster runs in sys_clk with a fixed
  line length that never stops and reads two or three lines behind; when the machine has fallen behind at a frame's end, the port puts
  one more blank line into the vertical blank. The buffer is block RAM where there is room (NES, ZX Next), distributed where there is
  none (SNES, Neo Geo: 75 of 75 tiles after P7). Board: the scrolling NES, SNES and Neo Geo without the sideways lines.
  **Amended the same evening: the Amigas too** (Alex, after the A500 and A1200 showed the menu but a black or flashing game picture;
  translated: "but why didn't you fix the picture at the same time?! that only takes longer again ... what is the cause of it on the
  Amiga?" and, with the A500 video, "Yes. A500 does a bit but only flaky"). Same cause: `amiga_ce.v` stops the whole machine on a chip RAM
  miss and pays the ticks back later at up to 10/9 of the rate, so a line gets longer and later shorter; `av_guard` drops the port for
  every line outside 15.0-16.5 kHz and needs two good fields back (the black and blue alternation of the video). The retimer stores
  samples, not pictures, so interlace and the vsync lines' serrations go out as the machine made them (the "240p" of the first text
  is gone). The line length (§5 "D24 retimer"): the Amigas the nominal one (their ticks are caught up), the four others the machine's
  mean line of the last two fields (their stalls are never caught up, the field gets longer).
- **D25 (Alex, 2026-11-29, board S9, the C128 showing the VDC on HDMI and the VIC on the Sony; translated: "There is only one output for
  analogue. It must be in step with HDMI."): the A/V port shows the picture HDMI shows.** For the C128: while HDMI shows the VDC (MON_SEL
  b0 = 1), the port takes the pixel layer's scan-out (`x_*`, the path of D21's menu) instead of the VIC's raster; while HDMI shows the
  VIC, the VIC's raster as before. Every other large core has one picture, so D21 already gives it the rule. Built in P7, before the merge of
  #186 (Alex, 2026-11-29: "gerne mit rein", to: in P7 before the merge, or a step of its own after it).
- **D26 (Alex, 2026-11-30, after the 4096 ring did not fit, translated: "Ok, then the NeoGeo core gets a note that NO A/V is
  possible, and that's it").** The Neo Geo has no A/V output: a note in the manual (11.16.5) and on the wiki's Cores page; S13 for
  the Neo Geo is closed by this decision, not by a board pass. The gateware stays as built (the 2048 ring).
- **D27 (Alex, 2026-12-01, to PR #205, translated: "Yes, of course. Rick is in California, he knows and sees what works and is right" -
  "If it does not work 100 % in the C128, then all cores and the host have it too" - "But first the focus on the two and the C128").**
  D8 is amended: the System Mode NTSC-50 goes out on the A/V port with the NTSC colour subcarrier (an NTSC-only set such as the 1702
  shows PAL colour in black and white); PAL stays PAL. First the C128 (#205, and #204: 6 serrated vsync lines at 60 Hz), both from
  Rick's board results; the other cores and the host follow once the C128 is confirmed.
- **D28 (Alex, 2026-12-01: "Ja gerne", to: the host's three open points go into 0.3.1 together with the `.txp` of T271).** The host part
  of T259 is built for 0.3.1, right after 0.3.0: (1) the host menu's right edge on the TV (`host/av_rgb.v`, window dots 91-491 of 504,
  board 11-29), (2) the Apple IIe's distorted picture with the host File Browser's foot showing through (the host scan-out), (3) D27 in
  the host (NTSC-50 with NTSC colour, 6 serrated vsync lines at 60 Hz) once Rick confirms the C128. Host changes: the host pin with
  Alex's OK, a new host bitstream; every core's copy of `av_rgb.v` follows.
- **D29 (Alex, 2026-12-01, translated: "A/V out is 0.3.0 ... so we fix 0.3.0 first"; supersedes D28's release).** The A/V fixes go
  into 0.3.0 final, not 0.3.1: D27 in every place that makes its own sync (the C64SCPU's `c64scpu_avout.v`, the host's `av_rgb.v` and
  every core's copy of it, the NTSC-50 colour where a core offers that System Mode), the host menu's right edge and the Apple IIe's
  picture (D28 points 1 and 2), and `cores/common/av_port.v`'s comments on D8. The `.txp` of T271 stays in 0.3.1 (T271 D6).
- **D30 (Alex, 2026-12-01, after Rick's first look at all 18 cores on a 1702 - CPC, C264, A1200 black and white, the SNES moving
  sideways, the A1200 "aberrations" - translated: "Good, then I decide that we do it that way. Rebuild!").** The game picture of every
  large core other than the C128 and the C64SCPU goes to the A/V port through the frame buffer, not through the machine's raster: the
  core's copy of `av_rgb.v` scans out the buffer the HDMI path shows (the core's pixel writer `*_pixw.v` / `amiga_fb.v`), at all times,
  game and menu, with its own raster (the host's: 312 / 263 lines, the nominal line per System Mode clock, 3 / 6 broad lines, the window
  of D22, the colour system of D8 and D27). The cores: amiga, amiga1200, c264, cpc, nes, snes, neogeo, pet (already so), zx, zxnext.
  Supersedes for them the D8 amendment of 2026-11-27 (the analogue output carries the machine's own raster), D21's "the native raster
  stays the game's picture" and D24's retimer (it goes where the scan-out replaces it). Accepted with the decision: one frame of delay;
  where the machine's rate is not exactly 50 / 60 Hz a frame is shown twice or dropped now and then (SNES 60.1 Hz about every 10 s, PAL
  Amiga 49.92 Hz about every 13 s); the Amiga's interlace goes out as one field (two lines averaged, as the host menu's tall source);
  31 kHz modes reach the TV as 15 kHz. The output standard is 50 Hz or 60 Hz by the machine's rate (std 0, as the host does for a
  frame-buffer core). The Neo Geo: D26 stands unless the scan-out fits where the 4096 ring did not (the retimer's room comes free); the
  build says which. The C128 and the C64SCPU keep their VIC raster (D27, board-proven on the 1702).
  Amended the same day (Alex, translated: "agents per core, including your review" and "when one is at the Amiga:
  https://github.com/Jondalar/TRX64U-MultiCore/discussions/172"): one agent per core, each result reviewed before it is merged; the Amiga
  agents take discussion #172 with them (Workbench 640x512 and 320x512 interlace flicker on HDMI, Stocko1): the frame buffer holds both
  fields woven into one frame, so HDMI shows the 512 lines steady and the A/V scan-out averages two of those lines into one.
- **D31 (Alex, 2026-12-01, after the D29 run went red on timing in the Amiga and the host - the same HDMI paths the PET missed in P7 -
  translated: "Yes, before we iterate around for hours - do it cleanly once?!").** The 150 MHz HDMI paths that start at the mode's static
  values are fixed once for every build, not per core when one goes red: (1) one procedure in `tools/vivado_lib.tcl` gives the static
  mode registers of `hout/mtim` two clocks (they change only while `rst` is high; the generator starts 9 clocks after it falls), with a
  guard that stops the build if fewer than 20 registers match; `host/build.tcl` and every large core's `build_mono.tcl` call it (the
  PET's own copy of P7 and the Amigas' of D29 go); (2) a path that does not start at those registers (the host run of 4c1e03ba: the
  overlay's `y0` / `vy` compare into `line_on` / `started`) gets a register stage in the file and every copy, proven unchanged by its bench.
- **D32 (Alex, 2026-12-01, translated: "God, yes! Please. At least try to output a proper picture in every core." - after the
  coordinator had promised with D30 that the frame buffer frees the colour system from the rate, and then built D30 with D8's colour
  rule unchanged, so the CPC, C264 and A1200 stayed black and white on an NTSC set).** The A/V colour system is a setting of its own,
  independent of the rate, for every picture that comes out of `av_rgb.v`: the host (its menu and the DFX cores apple2, atari800,
  vc20), the PET and the D30 large cores. Values: Auto (D8 and D27 as before: PAL at 50 Hz, NTSC at 60 Hz and for the System Mode
  NTSC-50), NTSC (every raster in NTSC colour: a 50 Hz raster goes out as NTSC-50, the signal Rick's 1702 showed in colour and steady,
  D27 board), PAL (every raster in PAL colour). The rate stays the machine's (D8); only the colour system is chosen. Default Auto. A row
  of the core app's A/V settings (generic, the core's TOML; no per-core C, T192 D24) and of the host's, stored per core. The C128 and the
  C64SCPU keep their own A/V path and their System Mode (NTSC-50 already gives NTSC colour there). Built on `t259-d30` before its
  first push, so the pipeline builds once.
- **D33 (coordinator, 2026-12-05; Alex may reverse; after Rick's pass of the host menu on a 1702, package `43c44afd`): the host menu's A/V raster follows the host's System Mode; a started core gets std 0 again.** The host app writes 0x4F0A b3:2 = 1 (50 Hz) for the System Modes PAL-50 and NTSC-50 and 2 (60 Hz) for NTSC-60 and PAL-60 as soon as a host picture is up (`hostvideo.cc av_std`, rewritten after every applied mode); before the first picture and from `hv_av_core()` (called in `host_core.cc` before `before_jump` of every core start, gateware and legacy path) it writes 0, as before. App only, no gateware. Cause and proof: §5 "2026-12-05".
- **D35 (coordinator, 2026-12-05; Alex: "Der Amiga ist quasi das Aushängeschild neben dem C64. Also das sollte so perfekt wie es geht
  sein alles. Bau alleine." - "the Amiga is the flagship beside the C64, so it should be as perfect as it can be; build it alone"): the
  A1200 frame writer streams its words.** Board 2026-12-05 (Spaceballs, HDMI 1080p50, package 43c44afd): 4-line stripes of a frame
  three frames older (§5 "2026-12-05: A1200 lines lost under load"). Cause: the ui side of `amiga_fb.v` hands one 128-bit word at a time
  to `amiga_eport.v` and waits for it (U_RD..U_NEXT, P_IDLE/P_ISSUE/P_GAP: at least 7 ui_clk a word), 360 words a line (two rows) = at
  least 2,520 of the 4,800 ui_clk of a 64 us line; since D30 the A/V fetch reads two 180-word source lines a line (RGB on at power-on,
  T265 D9) and `v_urgent` goes ahead of the e_ port; under heavy chip-RAM load the writer's mean passes 4,800 clk a line, the four-slot
  queue (§5 "Board 2026-12-03", fix B) fills and `amiga_fb.v` drops the line (`overruns`). Decision: (1) the ui side of the A1200's
  `amiga_fb.v` reads its line buffer in a pipeline into a FIFO of 4 words, a word leaves on every clock the arbiter grants e_, the line
  is acknowledged when its last word is taken; (2) the A1200 gets its own copy of `amiga_eport.v` (`cores/amiga1200/rtl/`, with its
  .diff): client A (the frame writer) passes straight through (`e_en = a_valid`, `a_ready = a_valid & e_rdy`), client B (the sector
  service) keeps its handshake and runs when A has nothing to send. Only the A1200 rebuilds; `cores/common/`, `host/` and the A500 stay
  (the A500 has the same writer with half the words: not measured; ported by D40, 2026-12-06). Proof: bench `cores/amiga1200/sim/fbload` `run.sh 3 1 285 1`
  (LOAD 3, A/V on, one frame): today 7 lines lost (FAIL), with the fix 0 lost and 0 bad words (PASS); Vivado A1200 routed with timing
  met; board: Spaceballs 2:36-2:42 with A/V at its default shows no stripe, `overruns` 0.


### Open questions for Alex

1. ~~Does the RGB mode (P2) become a setting of the cores?~~ Answered: D2.
2. ~~Does Alex run S1 and S2 on his Sony first?~~ Answered: D3.
3. ~~One encoder module in `cores/common/` with the output kind as the only setting?~~ Answered: D9 (foundation plus 31 kHz guard)
   and D12 (the settings of every core).
4. The Amiga (OCS/ECS/AGA) and the SNES (Alex's impulses, 2026-11-27, see D8): RGB as their first analogue mode, composite and Y/C
   optional; native timings kept (Amiga 15 kHz PAL/NTSC with interlace and hires, SNES 240p/288p and interlace); one common layer in
   `cores/common/` (in: RGB pixel, sync, blank, timing; out: the C64U DAC map, levels, optional PAL/NTSC encoding); the tap before the
   HDMI scaler; 31 kHz Amiga modes never reach a 15 kHz TV unchecked; DSP and LUT cost measured per core. Under review (2026-11-27).
5. ~~D11's trigger.~~ Answered: D20 (the 576p / 480p Picture row; no "Primary out" setting).
- **D16 (Alex, 2026-11-27, on Rick's two requests of #73): both go into the diag core now.** Alex (translated): "Well, the one is a
  'mini' thing in the test in the diag core, isn't it? The other should be doable in the .toml or the diag app too." So: the
  Subcarrier trim gets a step of about 4 Hz (`diag_avout.v`: the trim adds trim x 8 to the increment instead of trim x 64; the panel
  row lists -500 Hz to +500 Hz in 10 Hz steps), built with the next full build (T264 D4); and an A/V walk asks for the standard once
  before its first step (the choice list of the panel's Standard names) when its file does not set one, so no walk runs at a standard
  the TV cannot take.
- **D17 (Alex, 2026-11-27): the 576p canvas is 720 x 540, so a PAL TV cuts nothing.** Board 2026-11-27, TRX64-Ultimate's
  `trx64u.cor` `8482650d` (c64_basic: the menu on the A/V port interlaced while the machine is halted, the TRX64U-FW session's spike
  of D11): the Sony shows every canvas line, one field the even lines, the other the odd ones. At HDMI 1080p (canvas 960 x 540) all
  270 lines of a field are on the screen. At 576p (720 x 576) Alex reads the menu better (720 pixels over the same line: wider
  letters), but a field has 288 lines and the Sony shows about 275 (PAL overscan): the top bar and the bottom hint bar are cut.
  Alex (translated): "it reads better in any case because the letters are bigger, but nothing should be cut." So `trx_canvas_for`
  (`app/video/trxcanvas.h`) gives 576p a 720 x 540 canvas, centred: 270 lines a field on the TV, and an 18-line black band above and
  below on HDMI, for the host menu and every core's. Alex (translated): "That is OK [the band, host and every core]. Do it. The UX
  check we do directly in the trx64 core; that saves the emulator runs." So the change goes to Alex on the board, not through ue2emu.
  480p (640 x 480, 240 lines a field) is unchanged: not seen on a TV, the NTSC overscan not measured. Seen as well, not decided: Alex's
  HDMI monitor overscans 576p (left, right and bottom cut); both hosts send the AVI InfoFrame with SCAN_INFO 00 (no data).
- **D40 (Alex, 2026-12-06, translated: "Yes, the fix has to go into the A500 too"): the A500 frame writer streams its words, as D35 did
  for the A1200.** Report (discussion #248, JM-Internet, 2026-12-05, rc3): on the A1200 core with HDMI, "weird lines"; with Analog Off all
  normal. Reading: with Analog on (RGB or S-Video) the A/V scan-out fetches its window from the frame buffer in the DDR2 every line
  (`mono/host/av_rgb.v`: `on` = mode 1 or 2 gates `f_en` and the line requests), a second reader beside HDMI; rc3's A1200 writer lost
  lines under that load (D35). D35 (#250) is on `integration`, not in rc3 (main a7c61fc07). The A500's writer
  (`cores/amiga/rtl/trx/amiga_fb.v`, the file the A1200's `amiga_fb.v` is forked from, `amiga_fb.diff`) has the same ui side and was never
  measured under load.
- **D41 (Alex, 2026-12-06, translated: "analog is on by default for now" - "or rather, the host default counts"):** every core's Analog
  row stays "from Host" by default (value 0, `coreapp/src/base_rows.inc` `g_base_values_1`; `picture.cc` `analog_apply` reads the host's
  value then), and the host's own default decides: RGB on (T265 D9). A person with only an analogue set could not reach a menu to switch it on. Off is the workaround for an HDMI user
  until a build has D35 / D40.
- **D36 (coordinator, 2026-12-06; Alex: "Machen" - "do it"): a press of the ZX Next's special keys reaches the machine although the
  menu holds it.** Board 2026-12-06 (Rick, v0.3.0-rc3, the 1702): from `REG 5,91` the menu action "F3: 50 / 60 Hz" says "done" and the
  rate stays 50 Hz, with `REG 6` = 172 (bit 5, the F3 hotkey enable, set) and Frame lock Off; only `REG 5,95` gives 60 Hz. Cause in the
  code: `hotkeys_0` / `hotkeys_1` take `i_SPKEY_FUNCTION` only on `i_CLK_28_cep` (`cores/zxnext/gen/zxnext.v`, from `zxnext.vhd:6331`);
  `r28` stops while the machine is held (`zxn_core.v`, the clock generator's `.hold(hold_q | stall | sd_hold)`); the op holds the key
  bit for 60 ms (`zxnext.cc` `op_fkey`) while the open menu's Freeze holds the machine, so the edge is never seen. The same path carries
  F8 (CPU speed). Decision: the core keeps a press until the machine has sampled it (a held bit per key, released once the machine has
  run enough 28 MHz enables with the register bit low). The menu's Multiface action ("NMI: Multiface (M1 button)") wrote only the button
  bits, which the Next returns in NextReg 0x10 and never edge-samples; its NMI comes from the F9 line (`hotkey_m1`, `zxnext.vhd:6348`,
  `nmi_assert_mf` at 2090): the action presses the F9 line too, through the same hold. The C64
  keyboard's F3 is an ordinary key of the Next's keymap (the Next's F-keys come only from the app's register, `zxn_regs.v` `fk_r`):
  unchanged.
- **D37 (coordinator, 2026-12-06; Alex may reverse): the ZX Next's System Mode follows the rate the machine runs.** Board 2026-12-06:
  with `REG 5,95` the A/V port runs at 60 Hz (it follows the machine, `hdmi_out.v` `av_v60`) while Settings > Video lists every mode at
  50.1 Hz, "The rate follows the System Mode: PAL 50 Hz". The Next is a frame-buffer core: HDMI runs the System Mode's family. As D34 (1)
  for a setting, the core app sets the System Mode (`picture_set_system`) from the machine's own rate when the Next changes it (a
  NextReg 0x05 write, F3), so HDMI, the Picture page and the A/V port name the same rate. Where "Frame lock to 50 Hz" cannot hold a
  60 Hz machine, the build says so in §5.
- **D38 (coordinator, 2026-12-06): the Atari 800 XL's A/V colour Auto follows its Video standard.** Board 2026-12-06 (Rick, Starlance,
  Video standard NTSC): Auto stays black and white, NTSC gives the right colour; the Apple IIe gets NTSC on Auto. The Atari's 60 Hz does
  not reach the A/V standard. The fix sits in `cores/atari800` (gateware or its app). If it needs a change on the host side, the host is
  not changed: the Atari becomes a large core (Alex, 2026-12-06, translated: "if a host change is needed there -> convert it into a large
  core"; T284, large cores only from 0.4.x). The same holds for D39, and for the ColecoVision, Defender and TI-99/4A, which show the same
  fault (Alex, 2026-12-06, translated: "Yes. The host already does not build well as it is."). The cause turned out to be in the cores (§5 "D38/D39 build"):
  their raster counts 312 lines at every standard (the host's `av_rgb.v` takes 60 Hz for a raster under 288 lines); no host change and no
  large core is needed, each core's raster is fixed in the core.
- **D39 (coordinator, 2026-12-06): the Atari's NTSC picture lies inside the 60 Hz window.** Board 2026-12-06: the top of the picture
  (the STARLANCE logo line) is cut on the 1702; on HDMI with integer scale the picture starts at the top edge. A bench of the Atari at
  NTSC shows where the picture lies in its frame buffer and which lines the 60 Hz window takes; the picture is placed so the window shows
  it whole and HDMI centres it. D38 and D39 may share a cause (the height of the NTSC frame in the buffer; the host's `av_rgb.v` takes
  60 Hz for a raster under 288 lines).

## §4 Out

- A scope measurement of levels and full scale at the port (no scope at hand); the TV's view is what is measured.
- ~~The menu on the analogue picture (T140 D23).~~ Wrongly left out; built as P7 (D21, 2026-11-29).
- The encoder changes in the C128, the C64SCPU, the other cores and the host: P5 and D2 are separate changes after the results
  (as T201 P5), one per core, each with its room measured.

## §5 Build notes

Built 2026-11-24 on `t259-diag-av` (P1-P4, P6; P5 is not part of this build, §4). Not yet pushed: the pipeline builds the diag bitstream after the coordinator's review.

**What is where**
- Gateware: `cores/diag/rtl/diag_avout.v` (the names map, the probe, RGB, the two pins), `diag_regs.v` 060-065 (one byte each, reset 0 = the T201 behaviour), `mono/layer2_diag.v` and `mono/top.v` (`AVID_SYNCn` / `AVID_FB` come from the core; `top.v.diff` regenerated). The ball wiring of the three scan groups in `top.v` is unchanged: the names map is made inside `diag_avout.v` by arranging the words of `ga`, `gb`, `gc` so that the same wiring puts bit n of a named word on `AVID_x[n + 2]` (H1: R = composite, G = luma, B = chroma, MSB first). `perm` and `rev` act on slot 0, 1, 2 = A, B, C (scan groups) or R, G, B (names); `perm` 4 ("Y=B, C=C, CVBS=A" on the page) is H1 exactly.
- Probe picture (S1): the channel under test carries sync tip, blanking (77), eight bars of 32 dots (bar k = the code 1 << k, so the first six are darker than blanking and look black; the last two are grey and white), then all bits to the window's end; the other two channels sit at blanking. Bars are raw DAC codes, as §2 says.
- RGB (S2): the palette as R, G, B words (full scale = the white knob / 16, at most 1), black outside the picture window, no sync in the words; the RGB picture knob lights one word as a ramp across the window, the others 0. `perm` picks the channel of each word (word 0 = R, 1 = G, 2 = B; the page's labels still say Y, C, CVBS).
- Pins (S3): SYNCn: High, Low, Csync (low in the sync pulses), Inverted csync; FB: Low, High, Window (high in the picture window), Inverted window. They are aligned with the words of the active mode (9 clocks behind the sync of the encoder modes, 4 behind it in probe and RGB).
- Application: six rows on the A/V page (Map, Mode, Probe channel, RGB picture, SYNCn, FB; keys `map`, `mode`, `probe_channel`, `rgb_picture`, `syncn`, `fb` in a walk file). Presets are files `<core folder>/presets/<name>.toml` in the T201 format; a value `"#n"` is a free register value. Shipped and installed with the core: `Sony-PAL` (the C128's values on the scan groups), `NTSC-50.rix01` (NTSC 50 Hz), `NTSC-60.rix02` (NTSC 60 Hz), both of Rick's on the scan groups. Tasks: "Load A/V preset by name", "Save A/V preset", "Set an A/V knob (playground)" (`knob=value`: any number of the knob's register range, or one of its labels). A walk names a preset with `[base] preset = "name"` (the preset's knobs, then the file's own [base] knobs win); the result files carry `preset = ` / `Preset <name>`. A preset with a free value cannot be a walk's base (it refuses, naming the knob).
- Walks (S5): `avout.toml` v3 is a suite of `avprobe.toml` (6 steps: map Names / Scan groups x channel A or R, B or G, C or B; the .txt ends with "The TV locks on" naming map, channel and whether the bars rose), `avrgb.toml` (24 steps: 6 permutations x R, G, B ramp and the palette picture) and `avsync.toml` (32 steps: Test picture / RGB x SYNCn x FB). The T201 vsync walk is `avvsync.toml` (id avvsync; the old avout.toml v2 is in `superseded/`, so an unedited copy is replaced).

**Proofs** (iverilog and the application tests run once on the Mac, `nice -n 15`)

| # | Result |
|---|---|
| S1 | `ci/sims.txt` `diag_avmap` (tb_avmap, 40 units): `PASS tb_avmap errors=0 checks=4259387 units=40`. Per map (names / scan groups) and channel: the run list sync tip (148 clocks), blanking, the eight bars (128 clocks each, values 1, 2, 4 ... 128), all bits (576), blanking; the other two channels are 77 at every clock. Board: Alex's Sony, Rick's 1702 (open) |
| S2 | the same bench: the palette bars (white, yellow, cyan, green, magenta, red, blue, 200 clocks each) in R, G, B words for all six permutations, three bit orders and the scan groups; the one-word ramp for R, G, B, never falling, 255 at the end, the other words 0. Board: Sony through the SCART RGB cable (open) |
| S3 | the same bench: SYNCn and FB follow each knob value (a constant, or the encoder's csync / window delayed to the words: 9 clocks in test picture mode, 4 in probe and RGB), in the three modes; in the probe the sync pin is low exactly where the word is the sync code. Board: Sony, tester (open) |
| S4 | `tests/coreapp/test_diagtest.cc` `test_avpresets`: each preset sets all 24 knobs to the values of section 1 through the walk's hooks; the result files name the preset; a [base] knob wins; a missing preset and a free value refuse. `test_diagtest: 617 checks, 0 failed` |
| S5 | `test_avwalk`: the suite runs avprobe (6 steps), avrgb (24), avsync (32) in this order, each with its result pair, and the probe's .txt names the channel and bit order. Same run. Board: a full walk (open) |
| S7 | `tests/coreapp/test_portdiag.cc` (where the register model lives): every knob takes lo, hi, mid and their neighbours through `pd.av_free` and the register holds exactly it, out of range and unknown refuse; every knob set free, saved, loaded by name into a fresh gateware gives the same registers. `test_portdiag: 711 checks, 0 failed`. Board: Alex tunes PAL RGB (open) |
| S6 | Vivado, the builder's build of db29691a (pipeline run 45408377169, `build_mono_diag`; the later commits change no gateware input, so the key and the bitstream in the board's `diag.cor` of 0612dccf1 are the same): `All user specified timing constraints are met.`, WNS 0.017 ns, TNS 0.000, WHS 0.053 ns; Slice LUTs 13112 of 32600 (40.22 %), Slice Registers 16345 (25.07 %), Block RAM Tile 22.5 of 75 (30.00 %), DSPs 36 of 120 (30.00 %); `diag_avout` 781 LUT (778 logic, 3 SRL), 449 FF, 12 DSP. Before the build, the Yosys estimate of `diag_avout` against the T201 module: LUT 725 -> 869 (+144), FF 451 -> 524 (+73), DSP48 10 -> 14 (+4: the three RGB scalers and the ramp), SRL16 2 -> 7; `diag_regs` +6 byte registers (about 11 FF, 20 LUT); `top.v` nothing |

The T201 benches still pass with the wider `av_cfg` (zero = the old behaviour): `diag_avenc` (`PASS tb_avenc errors=0`), `diag_avregs` (`PASS avregs`, with `PASS tb_avsync errors=0 checks=146`).

**Board, 2026-11-26 (Alex's Sony, a C64U to SCART RGB cable; `diag_new.cor` of run 45805580029 on t239.3, sha256 304b5890..., driven over the
core app's REST by the coordinator, Alex at the TV; photos in the session)**
- Gideon's firmware 3.15a ("Analog Video Mode RGB") shows a colour picture through the same cable: cable and TV work.
- `avprobe` (6 steps, SYNCn High, FB Low): no picture in any step. `avrgb` and `avsync` started from the same pins: no picture either.
- Playground, mode RGB: SYNCn Csync with FB Low gives a white screen; SYNCn Csync with FB High gives the palette picture. So on this cable
  `AVID_SYNCn` is the sync the TV takes (SCART pin 20: with FB Low the TV shows the csync itself as video, white between the pulses) and
  `AVID_FB` switches the TV to its RGB input (SCART pin 16, fast blanking). With SYNCn High the TV has no sync at all, whatever the words hold.
- Map Names with Groups "Y=C, C=B, CVBS=A" (perm 5) showed the bars white, cyan, yellow, green, magenta, blue, red: R and B swapped by the
  permutation, which acts on RGB too (`diag_avout.v:211` on t239.3, `who_f(perm)`). With Groups "Y=A, C=B, CVBS=C" (perm 0) the bars are white, yellow, cyan, green,
  purple, red, blue, black as `diag_avout.v:123-124` (t239.3) draws them, and the grey steps run black to white: H1 holds for RGB (A = R, B = G, C = B).
- R, G and B ramps (RGB picture R / G / B ramp): each a pure primary, dark to bright across the picture, no steps: MSB first on all three.
- Saved as the preset `Sony-RGB` (PAL 50 Hz, Map Names, Groups "Y=A, C=B, CVBS=C", MSB first, mode RGB, SYNCn Csync, FB High; the other
  knobs as `Sony-PAL`) through Save preset; the file read back over FTP holds these values.

**Board, 2026-11-27 (Alex's Sony, a C64U to SCART cable for S-Video: luma to SCART pin 20, chroma to pin 15; the Sony takes only
composite or RGB on SCART, so it shows pin 20 as composite. `diag.cor` 0.1.0-fixdlg of `fix-dlg-edit` a49cdc75, bitstream
mono-diag-5d605995445e3585; driven over REST by the coordinator, Alex at the TV, videos in the session)**
- `avprobe` (SYNCn High, FB Low; `timeout_s` 600 on the card): map Names channel B (G) locks with the bars rising (GOOD); Scan groups
  A and C lock with the bars not rising (both groups hold G balls in another order); Names A, Names C and Scan groups B show nothing.
  Result `results/avprobe_20261127-110124.txt`. S1 for luma: `AVID_G`, MSB first, as H1.
- Test picture, Map Names, Groups "Y=B, C=C, CVBS=A" (perm 4 = H1), SYNCn Csync, FB Low, the other knobs as `Sony-PAL`: a clean black and
  white test picture. After knob changes the Sony stayed black until it locked again (Alex: "it probably has to re-sync"), which made
  several settings look dead that were not. FB Low does not blank the DAC (the probe's step above has FB Low too).
- `Sony-RGB` on this cable: the G word as a grey picture (white, yellow, cyan, green light; magenta, red, blue dark), locked. The G word
  carries no sync in mode RGB, so the sync came over the SYNCn line; which pin of this cable carries it is not known.
- Not measurable on this set: chroma on `AVID_B` and composite on `AVID_R`.
- S2 is proven on the board. S7 (knobs live, Save preset) is proven on the board. S3 is proven for SYNCn Csync with FB Low / High only.
- Open from this session: the walks' [base] for the SCART cable (avrgb, avsync start with SYNCn High / FB Low and show nothing on it);
  avprobe cannot find a channel through SCART, because pin 20 carries SYNCn, not a DAC channel; S1 on the luma / composite inputs needs an
  S-Video or composite cable; NTSC is Rick's (D3).
- S1 through Alex's SCART cable with S-Video (luma on pin 20; the Sony takes no S-Video, so only the luma channel would show): not run.
  Alex (2026-11-26, translated): "No, let Rick do that first, his part."
- A side effect while driving the panel over REST: a script stepped the Standard row through to NTSC 50 Hz by mistake; the HDMI picture
  flickered until it was set back to PAL 50 Hz. The A/V Standard row also changes the raster the HDMI picture comes from.


**Board, 2026-11-27 (Rick, #73: Commodore 1702 (NTSC) on its luma/chroma inputs and its composite input, through the C64 A/V cable;
diag core `diag-fix-dlg-a49cdc75`, panel `avout.toml`, Mode "Test picture"; his report zip with photos, videos, presets and the
REST key log is on #73, not in this repository)**
- Both inputs and both standards give a stable, correctly coloured picture: chroma and composite are seen (they were open after the
  Sony). Presets `1702-NTSC60-01`, `1702-NTSC50-01`.
- Map **Names**, Groups **Y=B, C=C, CVBS=A**, Bits A/B/C MSB first: luma on AVID_G (DIN 1), chroma on AVID_B (DIN 6), composite on
  AVID_R (DIN 4) - the H1 map Alex found for RGB on 2026-11-26. The Scan groups presets (`NTSC-60.rix02`, `NTSC-50.rix01`) gave the
  right hues with scrambled luma; their chroma 50 %, sync 8, blank 88 had compensated for the wrong map.
- Levels: White 11/16 for both inputs (from 13/16 the bright parts clip; on composite 15/16 turns the yellow bar white: luma plus
  chroma over the DAC's top), Chroma gain 100 %, Sync 0, Blank 77, V sign Normal; Burst start / end / level 16 / 90 / 100 % (the
  burst swept through its range with no visible change at NTSC 60); Equalizing off, Vsync 6 lines at 0, 263 lines at 60 Hz;
  SYNCn High, FB Low.
- Subcarrier trim (the diag core's measuring knob, D6): best at NTSC 60 **+150 Hz** (+120 and +180 swim, a slight red/blue swim
  remains), NTSC 50 **+90 Hz**; the trim's step is 31 Hz (`cores/diag/rtl/diag_avout.v:11`). An observation of the measuring tool,
  not an open point of the spec: the output of D6 takes the subcarrier from the standard and the System Mode's clock and has no
  trim; its board test shows the picture.
- The rest confirms D6's board facts: the names map (H1), white 175 codes (11/16), sync 0, blank 77.
- Requests for the diag core (T260): a finer Subcarrier trim step (10 Hz or less; the unit is 64 x f_clk / 2^26 = 31 Hz today,
  `diag_avout.v:11`); the walks (avprobe, avrgb, avsync) run at the current Standard, so on Rick's board they all ran at PAL 50 and
  the NTSC-only 1702 locked on no step - the walk should set or ask for the standard.
**Notes and open points**
- The page's rows keep the label they had when a free value is set (the playground writes the register, not the row); the end of a walk puts the rows' values back, which also ends a playground value.
- "Groups" and "Bits A, B, C" keep their names; with the Names map A, B, C read R, G, B.
- D24: the application part grew four per-core files (`diagtest.cc` +113 code lines, `diagtest.h` +6, `portdiag.cc` +59, `portdiag_regs.h` +1); the ledger exceptions are D4 (2026-11-24).
- Board steps (Alex and the tester): flash the diag core; run avprobe on the Sony's luma pin and Rick's 1702 inputs; avrgb with the SCART cable; avsync; tune PAL RGB in the playground and save the preset.
- First pipeline run of the branch (2026-11-24, run 45408377169) was red twice: `ci/layers_check.sh` splits its table at
  spaces, so `Sony PAL.toml` was "in no section" (the only tracked file under host/, cores/, vendor/ with a space); the preset
  is `Sony-PAL` now, like the two NTSC ones. `tests/coreapp/golden/menu_portdiag.txt` lacked the six new rows and the two
  tasks; it is the dump that run printed (`test_desc.cc:47`), nothing else in it changed.
- Second run (2026-11-24, run 45412495356): `tests/coreapp/test_bundle.cc:421` still counted the diag core's install as before T259 (8 writes of
  10 files); the record holds 17 files now (14 tests, 3 presets), so the case writes 15. The count is corrected.
- The coordinator's test run (`tools/dev.sh test`, 2026-11-24) found the next one behind it: `test_keywalk` (golden `keywalk.txt`, `ids.txt`) lacked
  the eight new rows. Both are rewritten (only the Port Diagnostics lines change; the hashes of F1/home match the builder's run), and `test_cut`,
  the last unit that compiles `portdiag.cc` and `diagtest.cc`, passes (638 checks).

**D16 built (2026-11-27, branch `diag-1702`; no gateware build yet, T264 D4 takes it with the next full build)**
- Trim: `diag_avout.v:154` `trim_inc = {{15{trim[7]}}, trim, 3'd0}` (trim x 8; 3.90 Hz at NTSC's 32.725694 MHz, 3.76 Hz at PAL's 31.527778 MHz, range about
  +-500 Hz); the unit comment at `diag_avout.v:11` and `portdiag_regs.h:65` follow. Panel row `Subcarrier trim` (`avout.toml`): 101 names "-500 Hz" .. "+500 Hz" in 10 Hz
  steps, values round(Hz / 3.90) clamped to -128..127, default "0 Hz"; the labels are NTSC's, PAL's real steps are 4 percent smaller (comment in the row). The presets keep
  their labels (`+60 Hz` is now value 15, `+120 Hz` value 31).
- Walk: `diagtest.cc` `run_avtest`, before the result header: when `[base]`, `[sweep]` and the preset name no standard, `ui->choice` lists the panel's Standard names
  ("Which standard is the TV set to?"), the pick becomes the base value (and the standard's burst defaults apply as for any fixed standard), the result files record it in `[knobs]`;
  ESC or a timeout stops the walk with a message. A file that names a standard does not ask (`avvsync.toml`).
- Proofs: `CA_GROUP=diag tests/coreapp/run.sh`: `test_diagtest: 634 checks, 0 failed` (new `test_avstd_ask`: without a standard one question, its answer is the standard in the log
  and in the .toml; with one, none; `test_avpresets` wants trim 15 / 31), `test_portdiag: 60 checks, 0 failed`, `test_diag_avtrace: 83 checks, 0 failed` (golden `diag_av_trace.txt`
  regenerated: only the trim register writes change). `cores/diag/sim/avregs/run.sh`: `PASS tb_avregs errors=0 checks=63`, `PASS tb_avsync errors=0 checks=146`
  (`tb_avregs.v` now expects trim x 8: +5 adds 40, -3 subtracts 24). `diag_avmap` does not use the trim and was not run; yosys parses `diag_avout.v` clean.

**P5 built (2026-11-28, branch `t259-p5-gw` from `integration` 7e957e0e; the gateware half, the settings rows are the app agent's; no Vivado run yet, the pipeline's full build is the timing and room proof)**

What is where:
- `cores/common/av_port.v`, the foundation block (D9, D14). In: an RGB stream (8 bits a colour), the line's sync `hs`, the composite sync `cs`, the window
  `de`, all in sys_clk; the System Mode `vmode` (the clock) and the raster's rate `v60`. Out: the three words in the names map and the two pins, as I/O flops.
  - mode 1 RGB: T265 P4's (x 11/16, 0 outside the window, SYNCn = csync, FB high).
  - mode 2 S-Video (D12): luma on G, chroma on B, composite on R at once; FB low; SYNCn = csync.
  - mode 0 and 3: every word 0, SYNCn high, FB low.
  - Parameter `DSP` (D5, D14): 0, the default, the seven multiplications in LUTs (the standard block); 1 = in DSP48s, for a core whose room needs
    it. The same numbers either way (the bench runs both).
- `cores/common/av_guard.v`, the timing guard (D9 amended). Parameters: `F_CLK` (32 MHz), `LINE_MIN` / `LINE_MAX` (15,000 / 16,500 Hz), `FIELD_MIN` /
  `FIELD_MAX` (45 / 65 Hz), `SETTLE` (2 good fields). `ok` falls in the clock a line or field period leaves the band or no edge comes within the longest
  period; it rises after `SETTLE` good fields in a row. The caller gives the port mode 0 while `ok` is low.
- Host: `host/av_rgb.v` feeds av_port (DSP 1) from its raster; mode 2 fetches the window as mode 1 does. `host/hdmi_out.v` takes `vmode_sys` (top.v had it)
  for the subcarrier. `host/mode_req.v`: comment only, the register held all four bits already. `host/build.tcl` reads `$common/av_port.v`. Host pin updated
  (D10 is Alex's go for the host's encoder).
- C128 and C64SCPU: `c128_avout.v` / `c64scpu_avout.v` keep the raster from the VIC and the palette, cross the mode into sys_clk and drive av_port (DSP 1)
  behind av_guard. top.v wires AVID_R/G/B, SYNCn and FB straight from it (SYNCn and FB were tied to 1 / 0). Deleted: `c128_yc.v`, `c128_avpins.v`,
  `c64scpu_yc.v`, `c64scpu_avpins.v` and the bench `c128_avpins`. Their `mono/host` copies: `mode_req.v`, `hdmi_out.v` (FROM says what).
  `core.toml` sources drop `vendor/mister` (no build reads it now).
- The diag core is not touched (D6: the measuring tool).

The register as each bitstream sees it (0x4F0A of the overlay window, `overlay_mode_status.av_mode` in `coreapp/gateware/host.toml`):
- **Host** (also the picture of the DFX cores apple2, atari800, vc20: the host scans their frame buffer out, D10, D15): read and write, b1:0 mode,
  b3:2 standard (0 follows the core's measured raster, 1 = 50 Hz, 2 = 60 Hz, 3 = as 0), status bit 6 of 0x4F06 set, power-up 0x01. It keeps its value across a core swap.
- **Large cores** are one flat bitstream with their own copy of the host files. The core app writes the same address; it lands in the copy's `mode_req`.
  The register starts at 0x01 with the core's bitstream; the host's value is not carried over, so the app writes the value it resolved (D13, "from Host")
  after the start. The standard bits are held but not used: the VIC's raster and the System Mode decide (D8).
  - C128: the copy is the host's `mode_req.v` (version 2, bit 6 set): 0x4F0A reads back.
  - C64SCPU: write only. A read of 0x4F0A stays the scale (T222), and the version stays 3 (4 would claim the Frame follow register,
    `app/video/videomode.cc`). The app must not poll 0x4F0A back on a gateware with the C64-type flag.
  - The other large cores have no analogue output. Their copies ignore a write of 0x4F0A (version 1, or the Amiga's version 4); a read there is
    not the A/V register.

Taken from the standards while building (no knob for the person):
- PAL or NTSC is the raster's rate (D8): 50 Hz goes out as PAL, 60 Hz as NTSC, so the System Modes PAL-60 and NTSC-50 give NTSC and PAL. The
  subcarrier's increment is one of eight constants (two standards x the four System Mode clocks of `mode_ctl.v`), each within 0.25 Hz (review 2026-11-28: against the MMCM's exact clocks, `tools/mmcm_drp_gen.v`, PAL on PAL-60's clock is 0x8a9009, 0.20 Hz; 0x8a9008 was 0.29 Hz off; the other seven are the rounded values, at most 0.22 Hz).
- Levels (D6): sync 0, blanking 77, white 252 in luma; chroma about 128. NTSC has no 7.5 IRE set-up (black = blanking), as Rick's 1702 ran (11-27);
  the T140 encoder had used blanking 73 for NTSC.
- Burst: 38 codes amplitude (half the blanking level: 0.3 V peak to peak PAL, 40 IRE NTSC). PAL at 135 / 225 degrees with the V switch, from 5.6 us
  after 0H for 10 cycles; NTSC at 180 degrees from 5.3 us for 9 cycles. None while the composite sync is low.
- V sign: the standard's (the burst's V side is the line's V sign). T140's `VINV = 1` (the Sony, 2026-10-31) is not carried over: it was found on the
  scan-group map, where the words were scrambled. The bench decodes the hue against the burst as a TV does.
- Composite clamps at 255: the DAC's top is 1.02 V, the standard's 100 % yellow and cyan reach 1.23 V.

Cost (Yosys 0.70 `synth_xilinx -family xc7 -flatten`, `nice -n 15` on the Mac; LUT = LUT1-6 + INV + SRL16E):

| block | LUT | FF | DSP48E1 | CARRY4 |
|---|---|---|---|---|
| `av_port` DSP = 1 | 255 | 182 | 7 | 43 |
| `av_port` DSP = 0 | 774 | 325 | 0 | 82 |
| `av_guard` | 42 | 40 | 0 | 11 |
| host `av_rgb`, before -> after (4 RAMB36 both) | 494 -> 694 (+200) | 395 -> 544 | 0 -> 7 | 79 -> 113 |
| `c128_avout` with encoder and palette, before -> after (with the guard) | 463 -> 421 (-42) | 250 -> 261 | 8 -> 7 | |

DSP = 1 for all three users (D14: the alternative where a core needs it; all three do). The LUT variant costs 520 LUT more. Shift-add would
replace only the five constant multiplications (the matrix, U, V); the two of the carrier (U x sine, V x cosine) are variable x variable.
- Host: `pb_l1` 13,735 of 17,400 LUT (T265) goes to about 13,935 (80.1 %) with DSP = 1 and to about 14,455 (83.1 %) with DSP = 0. Placement failed at
  83.1 % before (`host/build.tcl:207`). `pb_l1` uses 24 of its 80 DSP48 sites (T265 P4 report); no core can use them.
- C128 and C64SCPU: their limit is slices (C128 99.7 %, T194; C64SCPU 96 %, T227); they use 12 and 30 of 120 DSP48s. The T140 encoder used 8 DSP48s,
  the new one 7.
- The C64SCPU's numbers are the C128's: the same two modules, the same wrapper.

Benches (run once each on the Mac, `nice -n 15`, Icarus Verilog; registered in `ci/sims.txt`, lane host):
- `avport` (`ci/sim_iv.sh avport/tb_av_port.v -y cores/common`, 2 min 42 s): four checkers, one per System Mode clock, DSP = 1 in modes 1 and 3,
  DSP = 0 in 0 and 2. Every clock of one S-Video frame: luma bit-exact (77 + 11/16 of BT.601 Y), composite = clamp(luma + chroma - 128), sync
  (luma 0, chroma 128, SYNCn low exactly in the sync), FB low; burst position, length, level on every line, its phase line to line, the hue of
  six bars decoded against the burst as a TV does; the subcarrier by a least-squares fit over the zero crossings of a frame. One RGB frame
  (x 11/16, black outside, SYNCn, FB high). 5,000 clocks off (all 0, SYNCn high, FB low). Report lines:
  `M1 NTSC on 32.725694 MHz: fsc 3579545.460136 Hz (standard 3579545.454500, 0.005636 Hz off) from 31422 crossings over 40898.000000 cycles; burst from clock 173..173 to 254..254 after 0H (window 170..176, 8.969183 cycles), peak to peak 76..76, on 260 lines, 0 bad; burst phase line to line 259 measured, 0 bad; hue on 360 bars, worst 1.636145 deg, worst vector error 2.879268 %, 0 bad`
  `M2 NTSC on 32.765152 MHz: fsc 3579545.252915 Hz (standard 3579545.454500, -0.201585 Hz off) from 31386 crossings over 40849.000000 cycles; burst from clock 173..173 to 254..254 after 0H (window 170..176, 8.958382 cycles), peak to peak 76..76, on 260 lines, 0 bad; burst phase line to line 259 measured, 0 bad; hue on 360 bars, worst 1.360512 deg, worst vector error 2.407126 %, 0 bad`
  `M0 PAL  on 31.527778 MHz: fsc 4433618.651755 Hz (standard 4433618.750000, -0.098245 Hz off) from 51167 crossings over 64579.000000 cycles; burst from clock 177..178 to 246..247 after 0H (window 173..179, 9.984431 cycles), peak to peak 76..76, on 309 lines, 0 bad; burst phase line to line 308 measured, 0 bad; hue on 360 bars, worst 1.406957 deg, worst vector error 2.471748 %, 0 bad`
  `M3 PAL  on 31.584821 MHz: fsc 4433618.690755 Hz (standard 4433618.750000, -0.059245 Hz off) from 51081 crossings over 64461.000000 cycles; burst from clock 177..178 to 246..247 after 0H (window 173..180, 9.966399 cycles), peak to peak 76..76, on 309 lines, 0 bad; burst phase line to line 308 measured, 0 bad; hue on 360 bars, worst 0.871631 deg, worst vector error 1.688249 %, 0 bad`
  `M1: 240 S-Video window lines, 240 RGB window lines, 5000 off samples; 3924997 checks ok, 0 failed` (M2 the same; M0 and M3: 288 lines,
  4486831 checks ok, 0 failed), `PASS tb_av_port`.
- `avguard` (`ci/sim_iv.sh avport/tb_av_guard.v -y cores/common`, 3 min 12 s): the default guard in front of av_port, a 31 kHz guard beside it:
  `phase 1 PAL 2016 x 312: lit from clock 1886979 (dark until 1886978), 1257981 clocks lit / 1886978 black since`
  `phase 2 31 kHz 1008 x 525: 0 lit / 3173169 black from the second line on; the 31 kHz guard: lit from 1587602, 1587599 lit / 1585570 black`
  `phase 3 PAL again: lit from clock 1886979 (dark until 1886978)`
  `phase 4 2016 x 156 (100 Hz): 0 lit / 943473 black after the first short field`
  `phase 5 NTSC 2080 x 263: lit from clock 1641123 (dark until 1641122)`
  `phase 6 stopped: 0 lit / 97852 black after 2149 clocks`
  `PASS tb_av_guard`
- `c128_avout` (`sh cores/c128/sim/run_avout.sh`, Verilator 5.052, the C128's wrapper with the guard and av_port, mode 2): luma on AVID_G,
  chroma on AVID_B, composite on AVID_R; levels, burst, bars, PAL alternation and hue in the four System Modes, after the guard opened:
  `M3 PAL : 1277 lines, 15 serrated, 5 frames, D=10 clocks, 12164 checks ok, 0 failed`
  `M2 NTSC: 1459 lines, 18 serrated, 6 frames, D=10 clocks, 14602 checks ok, 0 failed`
  `M1 NTSC: 1456 lines, 18 serrated, 6 frames, D=10 clocks, 14578 checks ok, 0 failed`
  `M0 PAL : 1273 lines, 15 serrated, 5 frames, D=10 clocks, 12132 checks ok, 0 failed`
  `PASS run_avout`. The C64SCPU's wrapper is the same file but for the module name; no bench of its own.
- Yosys lint (`read_verilog -noautowire`, `hierarchy -check`, `check -assert`) of `av_port.v` and `av_guard.v`; `-noautowire` parse of every
  touched module and the three `top.v` (host, C128, C64SCPU): no error.

Not checked (nothing ran but the benches above and Yosys):
- Vivado: timing and room of the host (pb_l1), the C128 and the C64SCPU. The pipeline's full build is the proof (`cores/common` is in every host and
  large-core key).
- The benches `avrgb` and `hdmi_out` (tier 2; their run scripts and instances follow the new port): both compile with Icarus, neither ran.
- A picture on a set: the Sony over SCART RGB (mode 1) and the 1702 on luma/chroma and composite (mode 2), PAL on a Y/C set.

Board steps for Alex (one session, the package of this branch; the app half sets the register):
1. Host menu, A/V Out = RGB, the Sony on SCART: the picture as before (T265 P4), the TV switches to RGB by itself (FB).
2. Host menu, A/V Out = S-Video: the 1702 on the Y/C cable shows the host menu in colour, then on the composite cable (the same output, the R
   word) in colour too. At System Mode PAL the analogue picture is PAL 50 Hz, at NTSC it is NTSC 60.
3. Start the C128 (it powers up in RGB, see the known consequence in §5: set Analog, or the host's F8 Analogue out, to S-Video for a Y/C or composite set) with S-Video: the 1702 shows the C128's 40-column screen in colour on Y/C and on composite; switch the System Mode to NTSC (and
   PAL-60, NTSC-50 if at hand): the set keeps the picture (NTSC for 60 Hz, PAL for 50 Hz). Then RGB on the Sony: the C128's picture over SCART RGB.
4. The C64SCPU: the same as step 3, one standard is enough.
5. Off: no picture on either set.

**P5, the app half (2026-11-28, branch `t259-p5-app`; D8, D11-D13, D17, D18; T235 D4 with it).** The gateware half (the S-Video / composite encoder) is another branch; the register contract is host 0x4F0A, `[1:0]` 0 off, 1 RGB, 2 S-Video (luma on G, chroma on B, composite on R), 3 reserved, `[3:2]` the standard as before.
- **Every core, generic (D24):** the item `Analog` (`coreapp/base_ui.toml`, op `analog.apply`, `picture.cc`): `from Host` (default, D13), `Off`, `RGB`, `S-Video`, in the F5 Video page under Picture. It exists when the gateware sets status bit 6 of 0x4F06 (`GW_F_AV`, `video_gw_has_av`, `PictureEnv::av`; the version does not say, review finding 1); `from Host` reads the host's value
  from the `video=` line of `/Flash/boot.cfg` (`bootcfg_text_av`, RGB when there is no file or line) every time it is applied, so a change of the host's row counts; Off, RGB, S-Video write 0, 1, 2 (`video_set_av_gateware`, standard bits 0, no read-back: 0x4F0A reads the scale in use on a VIC-scaler gateware). The Picture item is T235 D4's list (D12: `Default from Host`, `Default from EDID`, the resolutions the screen names). PAL / NTSC is the System Mode only: the list has no rate choice.
- **The host (F8 `Analogue out`, `host-app/software/hostapp/`):** the row is `Off`, `RGB`, `S-Video` (LEFT / RIGHT / RETURN step through them, a choice item `settings.av` with `set.av` / `set.av_prev`); `boot.cfg` `video=<sys>,<hdmi>,<av>` takes `2` for S-Video (RGB is still not written, `0` is off); an older host reads `2` as RGB; `hv_av_apply(mode)` writes 0x4F0A with mode 0..2.
- **Not built, a question for Alex (D11):** the 576p / 480p canvas when the analogue port is the main output. The trigger the spec names, "Primary out: HDMI / Analog" of the TRX64U-FW session, is not a setting in this repository (no row, no register, no `boot.cfg` field); `trx_canvas_for` and `video_place_menu` choose the canvas from the HDMI mode only. Nothing was invented for it.
- **Evidence:** `test_gwstatus: 88 checks, 0 failed` (the register), `test_picture: 270 checks, 0 failed`, render bench shared `11046 checks, 0 failed` (the `Analog` row: starts at from Host and writes the host's S-Video, steps Off / RGB / S-Video write 0 / 1 / 2, from Host again reads the changed `boot.cfg`), `test_bootcfg: all ok`, `test_hostcore: 897 passed, 0 failed`, `run_hostvideo: ok`. Pictures from the menu simulator, which has no gateware and so shows the Analog row only with `--av` (`tools/menusim/run.sh nes --av --keys F5,2,FIND:Analog`: a picture of the row, not of a core that has the register; `--host --keys F8,DOWN,DOWN,RIGHT`). `hostsim.cc` got the stub of `guard_info()` its link was missing.
- **Not checked:** the RISC-V build, the UX review in ue2emu, the other tests of the host group, the units of the cores not named in the per-core line below, any board.
- **The gate of `Analog` (2026-11-28, corrected after review):** the first reading, "version >= 2", was wrong: the Amiga 500/1200 `mode_req` report version 4 and do not decode 0x4F0A, so the row showed there and did nothing. The gate is now a capability: status bit 6 of 0x4F06 (`GW_F_AV` 0x40, bits 6:5 were 0), set in exactly the three gateware copies that decode 0x4F0A (`host/mode_req.v`, `cores/c128/mono/host/mode_req.v`, `cores/c64scpu/mono/host/mode_req.v`); `video_gw_has_av` is `st.present && (st.flags & GW_F_AV)`, and the host app's own F8 write (`hostvideo_board.cc`) tests the same bit. `test_gwstatus`: versions 1, 2 and 4 without the bit give no row, with the bit a row. A gateware older than this bit has no Analog row until it is rebuilt. The host bench `host_modepath` (`host/sim/modepath/tb_modepath.v`) still wanted bits 6:5 = 0 and was red on integration from this change (run 46210936582,
  `FAIL status flags 01001111`); it now wants bit 6 = 1 and bit 5 = 0 (2026-11-29, local run: `PASS modepath`). The same check in the C64SCPU copy's bench
  `c64scpu_mode_req` (`cores/c64scpu/sim/hdmi/tb_mode_req.v`) likewise (`PASS mode_req: path`, `: i2c`, `: scale`).
- **Known consequence of D13 (2026-11-28, review):** the C128 and the C64SCPU power up in RGB and "from Host" takes the host's default, RGB (T265 D9), so a Y/C or composite set shows no picture from these two cores until the user sets **Analog** (F5 Video) or the host's F8 **Analogue out** to **S-Video**. Decided by D13, not changed; the line is in the release notes of both cores (`tools/release_notes_mc.py`, PARAS) and in the board steps.
- **Contract facts from the gateware half (t259-p5-gw, 0c96e7199), checked in the app (2026-11-28):** (1) C128 and C64SCPU power up with 0x4F0A = 1 (RGB) in their own bitstream, so the resolved `Analog` value is written at every start: `picture_start` calls `analog_apply` for every core that has the item (generic, no per-core code), `from Host` resolved from the third `video=` field of `boot.cfg`; the render bench `analog_menu` resets the recorder to -1 and checks the write at start (from Host = 2 with S-Video in `boot.cfg`; a stored Off writes 0), not only after a row change. (2) 0x4F0A is write-only on the C64SCPU (a read returns the scale, T222; its status version stays 3): no code path reads 0x4F0A as the A/V value (`video_gw_set_av_io` only writes; the host writes it in `hostvideo_board.cc`). The one read of 0x4F0A is the T222 scale poll (`GW_SCALE_AT`, `video_gw_set_scale_io`), which wants exactly the scale. The gate is status bit 6 of 0x4F06 (see the gate paragraph above).
- **Picture page wording (2026-11-28):** the one row "576p / 480p" is named for the machine's rate on the page and in the chip (`page_name`, `picture.cc`): "576p" in the 50 Hz family, "480p" in the 60 Hz one; the stored value text stays "576p / 480p" (a .cfg label). The foot line says only what is true: `The rate follows the System Mode: PAL 50 Hz.` plus, when rows keep their own rate (a PC mode has a 60 Hz row only), `800 x 600, 1024 x 768 and 1280 x 1024 run at 60 Hz.`, the names taken from the page's rows; the count of modes appears only when no row differs (`Your screen offers 3 modes. Nothing changes until you pick one. The rate follows ...`).
- **A chosen resolution takes the row `resolve_pick` gives (2026-11-28, found while rewriting the per-core copies):** before, an explicit resolution asked the gateware for `video_mode_index(hdmi, g_msys)`; for 800 x 600 / 1024 x 768 / 1280 x 1024 on a PAL machine that is row 3 / 4 / 5, which the 50 Hz half of the table does not have (the PC rows are 9 / 10 / 11). `target()` now uses `resolve_pick` for it (the table row of the machine's family, a PC mode its 60 Hz row, the other family when the screen names nothing in the machine's, Q6), the same function Default from Host and Default from EDID use. One hunk in `coreapp/src/picture.cc`; the per-core and shared tests expect it.
- **Per-core copies (2026-11-28):** `cores/{nes,atari800,c64scpu}/app/tests/test_picture.cc`, `cores/{nes,atari800}/app/tests/test_pictfollow.cc`, `cores/nes/app/tests/test_hotkeys.cc` (the fixture's value list), `cores/nes/app/tests/render.h` (the closed row reads `Default from Host`), `cores/{amiga,amiga1200}/app/tests/test_scale.cc` (`pv()` and the loop over every value), the `golden/keywalk_nes.txt` hashes (the Picture labels) are on the new list; `cores/amiga1200/app/tests/render.h` needed no change. Their runs are in the report of the commit.

### P6 (D19), built 2026-11-28 on `t259-p6`: the ten other large cores

Built without benches (Alex, 2026-11-28, translated: "Just build the stuff in, off to the builder. Forget this whole test aria."): each
core's changed Verilog parsed with yosys (`-noautowire`, `hierarchy`, `proc`: no implicit net), `contract_ports --check` (247 ports plus
the core's extras), `core_toml --check`, `check_large_copies`, `layers_check`, `host_pin --check` (the host unchanged). Every core: its
`mono/host/` copy's `mode_req` answers 0x4F0A (reset 0x01 = RGB) and sets status 0x4F06 bit 6, so the Analog row shows; `avid_pins.xdc`
(the C128's) read in `build_mono.tcl`; AVID_CLK through an ODDR; `av_guard` with its default band (lines 15.0-16.5 kHz, fields 45-65 Hz);
`av_port #(.DSP(1))` in sys_clk; NTSC when a field has fewer than 288 lines (D8). The FROM file of each copy names the edit.

| Core | Picture path (native raster before the HDMI scaler) | What av_port gets |
|---|---|---|
| amiga, amiga1200 | minimig `_hsync`/`_vsync`/`_csync` (with serration, `agnus_beamcounter.v:421`), Denise RGB and blanking, in sys_clk (`amiga_core.v:327`, A1200 `:340`) | 15.6 / 15.7 kHz, 312/313 or 262/263 lines, interlace native; lores, hires, superhires dots as they are; 31 kHz modes black by the guard |
| snes | the PPU samples the frame writer takes, HSYNC/VSYNC/HDE/VDE (`snes_core.v:304`), through `trx/av_xclk.v` from cpu_clk | 262/263 at 60 Hz, 312/313 at 50 Hz, PPU interlace kept |
| nes | every PPU dot with its `nes_pal` colour and the PPU's syncs and blanking (`nes_core.v:279`), through `trx/av_xclk.v` | 341 dots x 262 (NTSC) or 312 (PAL/Dendy) |
| neogeo | `ce_pix` (6 MHz), LSPC HSYNC (taken active low, a NAND: `videosync.v:215`, not simulated), the rebuilt VSYNC (`neo_top.v:224`), through `trx/av_xclk.v` from clk48 | 15.625 kHz, 59.19 Hz or 50 Hz |
| c264 | the TED's `csync`/`hsync`/`vsync` and blankings (`ted.v:1290-1343`), `colors_to_rgb` (`c264_core.v:201,320-325`) | 15.56 kHz, 312 (PAL TED) or 262 lines |
| cpc | `color_mix`'s registered outputs with the Gate Array's HSYNC/VSYNC, csync = hs xor vs (`cpc_core.v:309,316`) | 15.64 kHz, the lines the CRTC programs (312 standard) |
| zx | the ULA's HSync/VSync/HBlank/VBlank and I,R,G,B (`zx_core.v:217-225,385-392`) | 15.6 kHz, 312 (48K) or 311 (128K) lines, 50 Hz |
| zxnext | `o_RGB`, `o_RGB_HS_n`/`VS_n`/`BK_n` at the dot strobe (`zxn_core.v:212,268-273`), `mono/zxnext_avout.v` through `trx/av_xclk.v` from cpu_clk | 15.6 kHz, 50 / 60 Hz (the scan doubler is not in this port) |
| pet | no 15 kHz raster (`pet_vid.v:39`: 800 dots a line at 39.4 kHz): the host's scan-out `av_rgb.v` in its copy (with host/'s `hdmi_out.v`, `pix_layer.v`, `mode_req.v`), the standard from the PET's 50/60 Hz setting (`av_v60`) | 312 / 263 lines from the frame buffer, 400 source lines averaged to 200 |

`av_xclk.v` (an 8-entry async FIFO, one write per dot, one sys_clk of edge jitter; replaced by `av_retime.v` in D24, §5 "D24 retimer") is a copy in the `trx/` of each core that needs it, not
in `cores/common`: a new file there changes the host pin (T94 D13) and would route the host again. Known behaviour for the board: a
stopped machine (Freeze, a System Mode switch, a pause) stops its raster, the guard turns the port black; memory stalls (SNES, NES,
Neo Geo, Next, the Amiga's elastic ce28) stretch native lines and may show as line jitter. Not proven: Vivado room and timing per core,
every picture on a television (Alex's board steps).

### Board 2026-11-29, main-d15ba01a (Alex, the Sony and the 1702; translated)

| Picture | Seen | Path (code) |
|---|---|---|
| Host menu | right edge a few pixels cut | `host/av_rgb.v`: window dots 91-491 of 504, ends at the line's front porch |
| VC-20, Atari 800 XL (DFX) | all good, the menu too | host scan-out `host/av_rgb.v` |
| Apple IIe (DFX) | picture wrong ("distorted", Wasteland photo); the host menu shows through at the bottom "as if a buffer were not empty" | host scan-out `host/av_rgb.v` |
| PET | picture "distorted", the menu too; HDMI comes as 1080p60 although 50 Hz is set | its copy of `av_rgb.v` |
| C64SCPU, C264 | the C64 / TED picture good; no menu | native raster in sys_clk |
| C128 | the VIC picture on the TV while HDMI shows the VDC (CP/M); C64 mode: the C64 picture; no menu | native raster in sys_clk (VIC) |
| Amiga 1200 | no picture, sound yes; the TV flashes white now and then, else black; no menu | native raster on the elastic ce28, `av_guard` |
| NES | game picture, distorted; no menu | native raster through `trx/av_xclk.v` |
| SNES | as the NES, more distortion when something moves | native raster through `trx/av_xclk.v` |
| Neo Geo | no menu; the game picture with slight to medium distortion | native raster through `trx/av_xclk.v` |

Reading of the code (2026-11-29): (1) no large core can show the menu on the TV: their av_port takes the native raster, the menu is
never in it (T140 D23 not built, §4); only the PET, which scans its frame buffer out, has it. (2) `av_xclk.v` passes each sample on with
its arrival time (no retiming), so a machine whose dots come unevenly (memory stalls of the NES, SNES, Neo Geo; the Amiga's elastic ce28)
gives uneven lines; the cores whose raster is a steady enable in sys_clk (C128, C64SCPU, C264) are clean. (3) The Apple IIe, the PET and
the host menu's right edge are in the scan-out `av_rgb.v` (geometry), the photos are to come.
Separate regression: C128, "Risen From Oblivion" stays at "Depacking" (#122, T257).

Photos and videos of 11-29 (Alex): the Apple IIe's and the PET's core menu bend in the upper third of the field (an S to the right and
back over about 50 lines, the text in it squeezed), the rest straight: the television's line timebase catching up after the vertical sync.
The SCPU's raster has the same vertical sync (`c64scpu_avout.v`: three lines low but the last W dots) and is clean, so the sync's form
alone does not explain it: open. Below the Apple IIe's picture the host's old File Browser foot ("hash ok", "UP/DOWN select") is on the TV:
the scan-out shows lines the core never draws (the size `av_rgb` latches against what the core uses: to be read). The PET's menu is cut
top and bottom: it runs at 60 Hz (240 window lines for a 270-line canvas) although 50 Hz is set, the same on HDMI (1080p60). The NES
(Zelda) is clean in the video; the SNES' left and right edges are ragged at the top of the picture; the Neo Geo's left edge slightly.
C128: "Risen From Oblivion" starts after a clean reset (no regression; the hang came after an earlier session).

Cause of the menu bend (reading, 2026-11-29; Alex: the SCPU is clean when still, so the vertical sync's form is not it): `av_rgb.v` makes
its line from a fixed count of sys_clk, `HT4` = 2016 (50 Hz) or 2080 (60 Hz), but sys_clk is the System Mode's clock. The count is right
only when the standard and the System Mode agree: 60 Hz on the PAL clock (31.5278 MHz) gives 2080 / 31.5278 = 65.97 us a line, 15.16 kHz
instead of 15.734 kHz (-3.7 %); 50 Hz on the NTSC clock 61.6 us (+3.9 %). The Apple IIe (a 262-line raster: `py_max` < 288, so 60 Hz) and
the PET (60 Hz) run such a raster on the PAL board, the television's line oscillator holds it only at the edge of its range and
overshoots after every vertical sync: the S in the upper third. The host menu (50 Hz on PAL) and the VC-20 have the nominal line and are
straight. `c64scpu_avout.v` takes its standard from the System Mode itself, so its line is always nominal. Fix: `av_rgb.v` (and the PET's
copy) takes HT4, HS4 and the window from the pair (System Mode clock, standard): 60 Hz on the PAL clock 2004 sys_clk a line (63.56 us),
50 Hz on the NTSC clock 2094 (64.0 us).

### P7 pilot (D21), built 2026-11-29 on t259-p7

NES and C64SCPU, built without benches, no Vivado run, no board. The other nine large cores (S9) and the host's own `av_rgb.v` are not part of the pilot.

What changed:

| File | Change |
|---|---|
| `cores/{nes,c64scpu}/mono/host/pix_layer.v` | replaced by `host/pix_layer.v`; the diff to the old copy was only the A/V requester (the `av_*` exports, the `a_*` request port, the requester in the fetcher), checked with `diff` first |
| `cores/{nes,c64scpu}/mono/host/av_rgb.v` (new) | copy of `host/av_rgb.v`, three edits: parameter `PORT` (1 = `av_port` inside; 0 = none, its inputs leave on `x_hs`, `x_cs`, `x_de`, `x_v60`, `x_rgb`, sys_clk, as they enter `av_port` in the host; for PORT 1 the `x_*` are 0, for PORT 0 `r_o`/`g_o`/`b_o` are 0, `syn_n` 1, `fb` 0); HT4 from (s60, vmode), table below; `HA0` 332 (was 364), `NW` 1600. The header and `FROM` say so |
| `cores/{nes,c64scpu}/mono/host/hdmi_out.v` | `av_rgb #(.PORT(0))` on `pix_layer`'s requester wired as `host/hdmi_out.v` does; new ports: `av_menu` out, `av_rmode`, `av_rstd`, `vmode_sys` in, `avx_*` out; `pix_y` is the core's raster line (unused for `r_std` != 0) |
| `cores/{nes,c64scpu}/mono/host/mode_req.v` | 0x4F0A b4 = `av_menu` (reset 0, written by the app; the NES copy reads it back as b4, the C64SCPU's 0x4F0A still reads the scale, T222); header updated |
| `cores/nes/mono/host/top.v` | `av_menu` two flops into sys_clk (`av_sel`); `av_port`'s hs, cs, de, rgb, v60 come from the scan-out while `av_sel`, its mode is the plain mode (no `av_guard`); scan-out `r_mode` = `av_mode` while the menu is on, 0 otherwise (nothing fetched while the game runs); `r_std` = 2 when `av_v60`, else 1 |
| `cores/c64scpu/mono/top.v`, `mono/c64scpu_avout.v` | `c64scpu_avout` takes `av_menu` and the scan-out's `x_*` as inputs (`av_menu` two flops inside, as `av_mode`), the one `av_port` is fed from them while the menu is on, no guard; `r_std` = 2 for vmode 1 and 2. `mono/top.v.diff` is not renewed (it was already behind `host/top.v`) |
| `cores/{nes,c64scpu}/mono/build_mono.tcl`, `host/FROM` | `$hd/av_rgb.v` read; FROM names the P7 edits and lists the file |
| `app/video/videomode.{h,cc}` | `GW_AV_MENU` 0x10; `video_gw_set_av_io` keeps the last mode and writes `mode | menu`; `video_gw_set_av_menu_io(io, menu)`; `video_set_av_menu(bool)` (board side, only when the gateware has `GW_F_AV`) |
| `coreapp/src/ui.cc` | `ui_show()` calls `video_set_av_menu(true)`, `ui_hide()` `video_set_av_menu(false)`, after the `ov_on()` / `trx_lv_*` branches (both paths); generic, no core name |
| `tests/coreapp/video_stub.cc`, `test_gwstatus.cc` | weak `video_set_av_menu` stub; the S11 block |

`host/mode_req.v` (read only): `av_reg <= wdata[3:0]` and a read returns `{4'd0, av_reg}`, so a write with b4 set changes nothing there and b7:4 read 0.

HT4 (sys_clk per line; the window `HA0 + NW` = 1932 stays 1.5 us or more below every HT4):

| standard | vmode 0 PAL 31.5278 | 1 NTSC 32.7257 | 2 PAL-60 32.7652 | 3 NTSC-50 31.5848 MHz |
|---|---|---|---|---|
| 50 Hz (s60 = 0) | 2016 (63.94 us) | 2094 (63.98 us) | 2097 (64.00 us) | 2016 (63.83 us) |
| 60 Hz (s60 = 1) | 2004 (63.56 us) | 2080 (63.56 us) | 2080 (63.48 us) | 2007 (63.54 us) |

Evidence (each report line):
- yosys `read_verilog -sv -noautowire` + `hierarchy` + `proc` + `check -assert` of `av_rgb.v` (PORT 1 and, with `chparam`, PORT 0) with `av_port.v`, of `pix_layer.v`, `mode_req.v`, `hdmi_out.v`, `top.v` of both cores and `c64scpu_avout.v` (with `av_port`, `av_guard`, `pal_ram`): no error, no implicit net (only the usual floating-point-parameter and memory warnings). `hdmi_out.v` with its host modules and `hierarchy -top hdmi_out`: no port or module error (the Xilinx primitives left out).
- `tools/contract_ports.py --check`: `contract: c64scpu matches (247 ports)`, `contract: nes matches (247 ports, 5 extra)` (last line of the run: `contract: zxnext matches (247 ports, 6 extra)`).
- `tools/core_toml.py --check`: `core.toml: ok (6 cores, 14 large-core descriptors)`.
- `tools/check_large_copies.py`: `large-core copies: ok (14 cores)`.
- `ci/layers_check.sh`: `layers.txt: every file in exactly one section`.
- `tools/host_pin.sh --check`: `host pin: the host is unchanged (334 files)`.
- `tools/check_d24.py`: exit 0 (only ledger exceptions printed).
- `CA_GROUP=shared CA_UNITS=gwstatus TEST_TIER=fast tests/coreapp/run.sh`: `gwstatus: 101 checks, 0 failed`; `test gwstatus: PASS`. No golden moved (none run: the change touches no render path).
- `tools/check_todo.py`: `check_todo: ok`.

| Scenario | State |
|---|---|
| S8 | board (Alex): the menu on the TV in RGB and S-Video with the game running and frozen, native picture back at close, the Sony and the 1702 keep the lock at both switches |
| S10 | code: the table above and `HA0` in `av_rgb.v` of both copies, yosys parse clean; board (Alex): the menu of the NES and C64SCPU straight at 60 Hz on the PAL clock. The host's own `av_rgb.v` and the PET's copy are not changed here (next host build, S9 build) |
| S11 | done for the register write: `test_gwstatus` (mode, then menu: b4 and the mode; a mode write while shown keeps b4; menu off: b4 clear, mode kept). `ui_show` / `ui_hide` themselves are not driven by a unit (no test links `ui.cc` with a gateware model); they are the two one-line calls in `coreapp/src/ui.cc` |

Not proven: Vivado room (two more line RAMs of 256 x 128 bit each, the requester in `pix_layer`) and timing in either core, the mux in front of `av_port` against the 31-33 MHz sys_clk, a picture on a television. The scan-out's standard reaches it through its own two-flop crossing as 01 / 10, so a standard change can show one clock of 00 or 11 (follow the core's raster) before it settles.

Board 2026-11-29 evening (Alex, the pilot's cores from run 46273333829, the Sony, RGB): the C64SCPU's menu is on the TV while the menu
is open and the native picture comes back when it closes (S8 for the C64SCPU, RGB); the menu loses a few pixels left and right, the
native picture a part of its right border, whatever the Picture rows say (D22). The NES not yet reported.

### P7 D22 (2026-11-29 evening, on t259-p7)

| File | Change |
|---|---|
| `host/av_rgb.v` | the pilot copy's three edits (PORT, the HT4 table, the window) taken into the host; window 1440 sys_clk, HA0 418 / 461 / 463 / 420 by vmode (36.1 us x clock - 720); end 1858-1903 < every HT4 - 1.5 us; host pin renewed (`tools/host_pin.sh --update`) |
| `cores/{nes,c64scpu}/mono/host/av_rgb.v`, `FROM` | copies of `host/av_rgb.v`, unchanged |
| `cores/pet/mono/host/av_rgb.v`, `FROM` | renewed from `host/av_rgb.v`, its one edit kept (the line buffers distributed) |
| `cores/c64scpu/mono/c64scpu_avout.v`, `cores/c128/mono/c128_avout.v` | XS 11 at 63 cycles (was 5); 65 cycles unchanged |
| `host/av_rgb.v` and every copy (D23) | `FIT` 272 / 224, `fit_n`, `f_h`, the line accumulator `vacc` / `vt` / `k3` in the requester; the two-line crop gone |

Evidence: yosys (`-noautowire`, `hierarchy`, `proc`, `check -assert`) clean for `host/av_rgb.v`, the copies with PORT 0 and 1, the PET's,
`c64scpu_avout.v` and `c128_avout.v` with `av_port`, `av_guard`, `pal_ram`; `tools/host_pin.sh --check`: `host pin: the host is unchanged
(334 files)` after the update; `tools/check_large_copies.py`: `large-core copies: ok (14 cores)`. Board: open.

The NES's distortion (board 11-29 evening, video: the moving key and map sprites and a scrolled text smeared sideways, the still text
sharp), read in the code: a miss of the cartridge cache stops the whole machine (`cores/nes/trx/nes_mem.v:14`, "A miss HOLDS THE WHOLE
MACHINE"; `nes_core.v:148` `ce_r <= cap_r & ~stall`), so the native raster stops in the middle of a line and that line is longer; the TV's
line lock jumps and the following lines sit sideways until it has caught up. Misses come with new tiles and sprites, so mostly while the
picture scrolls. The SNES (`snes_mem.v:7`), the Neo Geo and the ZX Next stop on a miss too, and all four pass the raster through
`av_xclk.v`; the cores whose machine never stops (C64SCPU, C128, Amigas, ZX, CPC, C264) showed no such fault. The one-clock jitter of
`av_xclk.v` named earlier (31 ns, a sixth of a NES dot) does not make it. Not fixed by P7.

Run 46284892744 (4ba9cf1f1): every large core built but the PET; the builder rejected `mono-pet-5a704db30736d8a5` on timing:
`=== impl pass 1 (ExtraTimingOpt): WNS -0.096 ns`, `=== impl pass (AltSpreadLogic_high): WNS -0.102 ns`, the path
`hout/mtim/row_reg[12]` -> `hout/mtim/vtot_m1_reg[10]` (pix_mmcm 150 MHz, 9 levels, 4 CARRY4) in `hdmi_timing.v`, a copy of the host's that
P7 did not change; P7 changed only the PET's `av_rgb.v` (its LUT line buffers), so the placement moved. Fix: the PET takes the A1200's list,
two more placements (ExtraNetDelay_high, ExtraPostPlacementOpt) after AltSpreadLogic_high (`build_mono.tcl`). Run 46298888041 (5d9242201):
still red, `=== impl pass (ExtraNetDelay_high): WNS -0.022 ns` (kept), `ExtraPostPlacementOpt: WNS -0.028 ns`, the worst path now
`hout/mtim/yact0_reg[1]` -> the audio packet's CE (10 levels). Both paths start at the mode's derived values, which change only while
`rst` is high, and the generator starts 9 clocks after it falls (`wait_n == 8`): the PET's `build_mono.tcl` gives the paths from them
two clocks (`set_multicycle_path -setup 2 / -hold 1`, after `opt_design`, a guard if fewer than 20 registers match). BRAM tiles of the run (of 75): SNES 75, Neo Geo 75, C128 73, CPC 72, C64SCPU 70, C264 68.5,
A500 51, A1200 51, NES 33.5.


**S9 on the board (Alex, 2026-11-29 night; the .cor files of run 46303277304, commit 8cc32e4d, the Sony over SCART, Analog on).** Alex
(translated): "C264 ok, CPC ok, SNES menu ok, NeoGeo menu ok, ZX Spectrum ok, ZX Spectrum Next menu ok, PET ok; C128: the menu comes
now, that is all correct." The game picture of the SNES and the NeoGeo bends sideways as it did before (D24, the retimer is not in this
build); the ZX Next bends briefly while it loads (translated: "I think it also makes such 'distortions' when data is loaded ... but only
very briefly"): the same stall, its retimer is in D24's build. Not covered by S9: the Amiga 500 and 1200 (their picture comes with D24,
S13) and D25 (the C128's VDC on the A/V port, not built).

### P7 D25 (2026-11-29 night, on t259-p7)

No gateware change: the C128's top already switches its av_port to the pixel layer's scan-out on 0x4F0A b4 (D21), and the VDC's picture is in
the layer as RGB565 (format 1, the only one `av_rgb.v` shows; the VIC-IIe's capture is format 3). `app/video/videomode.{h,cc}`: a second
flag beside the menu's, `video_gw_set_av_layer_io` / `video_set_av_layer`; b4 = menu OR layer, so the menu closing over the VDC keeps the
scan-out and a mode write keeps both. `coreapp/src/picture.{h,cc}` `analog_layer(shown)`, generic; the C128's `follow_picture`
(`cores/c128/app/lib/c128.cc`), the one place every picture change goes through (start, Auto switch, hotkey, monitor key, Picture shown),
calls it with `mon80`. The comments of `c128_avout.v` and `top.v` say so (comment-only, no new key, T215). S14: `test_gwstatus` (the
layer bit set, kept over a menu close and a mode write, cleared for the VIC) 109 checks, 0 failed; `test_c128` (review: that every
picture change of the C128 asks for the bit: Picture shown both ways, the monitor-switch key both ways) 7228 checks, 0 failed;
`test_c128pic` passes; the board part open.

### D24 retimer (2026-11-29 evening, on t259-retime, branched from t259-p7)

`av_retime.v` (one file, six byte-identical copies: `cores/{nes,snes,neogeo,zxnext}/trx/`, `cores/amiga/rtl/trx/`, `cores/amiga1200/rtl/`, the
last one the A1200's own: `core_sources.tcl` takes it out of the A500 list) replaces `av_xclk.v` with the same ports.

- Write side: one sample per strobe, `{hs, vs, cs, de, R, G, B}` with CW bits a colour, into a ring of 2^AW; the write pointer crosses as Gray code.
- Read side (sys_clk): SPL samples a line (counted between two rising hs on the write side) spread over LP clocks by a Bresenham accumulator
  that starts again at every line start, so every line out has LP clocks. LP: MODE 2 = the machine's mean line over two fields
  (clocks between three vsyncs / its lines, a 21-step divider) less 1; MODE 1 = SPL + SPL x 7282 / 65536 (= x 10/9, the Amigas' nominal);
  The shortest line of a field (the pace without stalls) was the first choice for the four: it piles up the whole stall of a field in the
  ring every field, and the bench's heavy NES load (3.4 %) ran an 8192 ring dry (`FAIL underrun/overrun at line 391 (fill 1)`); taken out.
- The replay lags by TARGET samples. Before the stream line three lines ahead of its vsync it puts in blank lines (the machine's measured hs
  width, no picture) while fewer than TARGET samples wait, at most 16 a field.
- An underrun (a pause, a reset) or an overrun: the line in progress goes on blank to its own end, blank lines follow, the replay starts
  again at a line start once TARGET samples wait (priming drops what is above TARGET, and after a jump waits for a sample without hs).
- SPL is the larger count of the last two lines. A line with another count than SPL (the NES's short line at NTSC, the NTSC Amiga's
  long and short lines) comes out longer or shorter by its samples, as the machine makes it (about 0.3 %); accepted, not in the bench.

| Core | Strobe | AW / CW / TARGET / RAM / MODE | Estimate |
|---|---|---|---|
| NES | `ax_we` (dot, 5.37 MHz) | 13 / 6 / 4096 / block / 2 | 6 tiles (33.5 -> 39.5) |
| SNES | `ev_p` | 11 / 5 / 1024 / distributed / 2 | about 1000 LUT (75 tiles used) |
| Neo Geo | `ce_pix` (6 MHz, clk48) | 11 / 5 / 1024 / distributed / 2 (12 / 2048 tried 2026-11-30: did not fit) | measured 1351 LUT at 11 (832 as RAM; the core 27019 of 32600, 75 of 75 tiles); `av_guard` LINE_MIN 14000 as the NES and SNES |
| ZX Next | `dot` (14 MHz) | 14 / 3 / 8192 / block / 2 | 7 tiles (55.5 -> 62.5) |
| A500 | `ce28` | 14 / 4 / 8192 / block / 1 | 8 tiles (51 -> 59) |
| A1200 | `ce28` | 14 / 6 / 8192 / block / 1 | 11 tiles (51 -> 62) |

The Amigas sample in sys_clk on ce28 (their av_* were registered in sys_clk every clock before). Their 31 kHz modes give LP under 1600
clocks, so no output, and the guard keeps the port off as before.

Bench S12 (`sh cores/nes/sim/run_retime.sh`, iverilog, 10 variants, 14 min on the Mac): `PASS run_retime`, e.g.
`[HEAVY] lines 2803, line period 2072 rclk, inserts 1, LP 2060, SPL 341, started 1, runs dry 0, running at the end 1 PASS tb_av_retime`,
`[SMALL HEAVY] ... LP 2060 ... runs dry 0 ... PASS`, `[AMIGA HEAVY] lines 3746, line period 2017 rclk, inserts 2, LP 2017, SPL 1816 ... PASS`,
`[AMIGA PAUSE] ... runs dry 1, running at the end 1 PASS`.

Review (sonnet, before the push), fixed: an underrun on a line's last tick made that line one tick long; one odd line moved SPL for the
next; after an overrun jump the replay could start inside an hs pulse. Answered: the bound is TARGET + SPL < 2^AW - 16 (SNES hires, SPL
680: 1704 < 2032).

Not proven: the real stall statistics of the four cores (the bench uses random stalls: 0.85 % and 3.4 % of the time for the NES-like
machine, about 1.6 % and 10.8 % with catch-up for the Amiga-like one); a 1024 ring (the first SNES / Neo Geo size) overran at the
bench's stall spread, 2048 did not. Board: S13.

Runs: 46306902411 cancelled twice by Lint (tree) (the bench `av_retime` had no owner in `ci/sims.lane`, fixed in 7b29e7ce). Run
46310015947: A500, A1200, NES, Neo Geo and ZX Next routed; the SNES missed timing, WNS -0.088 ns after both placements, cpu_mmcm
(10 ns), `l2/snes/audio/cr/a_w1` -> the input register of the cubic's first multiplier, 14 levels (9 CARRY4): `a = 3 (p1 - p2) + p3 - p0`,
four adders in one clock, a path the retimer did not touch (its distributed RAM moved the placement). Fix: `snes_cubic` sums a's two
parts over two clocks as it already did b's (run 1093); the result comes one clock later (10 instead of 9; the pair is taken only after
12 quiet clocks). Proof: an iverilog bench of the old module against the new, 19,979 random inputs, the new output equals the old one a
clock later, 0 differ (scratch bench, not in the tree).

**S13 and S14 on the board (Alex, 2026-11-30; the .cor files of run 46316918312: NES, SNES, Neo Geo, ZX Next, A500, A1200, C128).**
Alex (translated): "Everything is ok now with the A/V out, except Metal Slug. The picture comes." S14 (the C128's VDC on the A/V port)
and S13 pass for the NES, SNES, ZX Next, A500 and A1200; the Neo Geo's Metal Slug is open (what it does is still to be described).

**Neo Geo, Metal Slug (board 2026-11-30, the .cor of run 46316918312).** Alex (translated): "Sits too high overall, and at the bottom
something flickers through, or after menu on/off it is black." The day before, without the retimer, Metal Slug filled the screen. Read
as: the ring of 2048 (2.6 lines either side of the lag of 1024 at 384 pixels a line) is smaller than Metal Slug's stalls; it overruns
(`ovr`: the replay jumps to TARGET behind the writer, lines are lost) and the picture moves up by the lost lines, by another number each
field. Not measured (no counter of the ring on the board). Alex asked whether the ring is in the DDR2 (translated: "8192 bytes of buffer?
Is it in the DDR2? There should be room there"): no, it is in the FPGA's LUTs; the Neo Geo's stalls are its own waits on the DDR2 (the
ROM cache), so a ring there adds traffic to the cause and needs a port of its own; 8192 in LUTs is about 4000 LUT more (95 %). Decided
(Alex: "Versuchen wir es", to: 4096 with a lag of 2048, about 1350 LUT more): `AW 12`, `TARGET 2048` (5.3 lines either side).
Alex (2026-11-30, translated: "ok, but the rest can go to main"): P7, D24 and D25 go to integration and on to main with the Neo Geo's
Metal Slug open (S13 for the Neo Geo); the 4096 ring rides along in the same branch once its run is green (superseded: it did not fit, see below).

**The Neo Geo's 4096 ring does not fit (2026-11-30).** Run 46369783129 (builder run 5565): 28832 of 32600 LUT after opt_design (88.4 %;
27019 with the 2048 ring), the router at WNS -1.838 ns, TNS -619 ns, stopped by the builder's two-hour limit; the second build
(run 46370833024, the integration run of #187) placed at WNS -2.37 ns. Back to a ring of 2048 entries (`AW 11`, `TARGET 1024`;
the instance line is the one of the bitstream built by builder run 5436 and delivered by run 46316918312, the .cor of the S13 board
test), so integration and #188 can go on. Metal Slug: the Neo Geo has no A/V output (D26).

**The ZX Next's benches and the 0.3.0 RC (2026-11-30).** D24 changed the ZX Next's top (av_retime), so all 13 benches of the lane `large:zxnext`
run again on integration: about 3.5 h on the GitHub runner (zxnext_mem_a 4155 s, zxnext_mem_b 3626 s, zxnext_clk 2816 s; run 46370833024,
cancelled at 09:56 with 5 of 13 PASS, nothing cached). Alex, asked whether #191 and #188 wait for them (translated): "proceed that way" - merge
without waiting; the benches finish on integration (run 46401299922) and their result is recorded here afterwards. Not checked before the
package: 8 of the 13 ZX Next benches on this tree; the ZX Next itself ran on the board in S13.

### D27 board, 2026-12-01 (Rick, a Commodore 1702, PR #205 + #204, `c128.cor` `0b888569`, built from `24baaff3`)
Rick (#205, 11:24 UTC): "Tested and NTSC-60, NTSC50, PAL60 look great! PAL-50 in black and white, as expected on my NTSC 1702." Eleven
photos in the PR; the last two compare Commodore's 1.2.1 firmware with the C128 core in GO64 mode. So on an NTSC-only set: NTSC-50 now in
colour (was black and white), NTSC and PAL-60 stand still with 6 serrated vsync lines (#204), PAL unchanged (an NTSC set cannot decode it).
This confirms D27 for the C128; the host and the other cores follow (D28 for the host, 0.3.1).

### D29 build (2026-12-01, on t259-d27, from integration `533aec72f`)

| Item | Change | Evidence |
|---|---|---|
| C64SCPU | `cores/c64scpu/mono/c64scpu_avout.v`: `VL` (3 / 6 serrated vsync lines) and `ntsc` (NTSC subcarrier for NTSC, PAL-60 and NTSC-50; the scan-out path `x_v60 \|\| vmode == 3`), the C128's two changes (#204, #205) with this core's header | `sh cores/c64scpu/sim/run_avout.sh` (new, the C128's `tb_c128_avout.sv` with this core's module name; `ci/sims.txt` `c64scpu_avout`): against the unchanged file `FAIL tb_c64scpu_avout: 3040 checks failed` (`M1`, `M2`: `6 serrated lines per frame (got 3)`; `M3`: burst frequency and `NTSC burst does not move`); with the change `M0 PAL ... 0 failed`, `M1 NTSC ... 0 failed`, `M2 NTSC ... 0 failed`, `M3 NTSC ... 0 failed`, `PASS run_avout` |
| Host scan-out | `host/av_rgb.v`: `VL` and `vs_l = ly < VL` (3 broad lines at 50 Hz, 6 at 60 Hz); av_port's `.v60` is `s60 \|\| vmode == 3` (PORT 1: the host, the PET, so the DFX cores' picture too); PORT 0 keeps `x_v60` = the raster's rate (a core that offers NTSC-50 adds it in its own top, as the C128 and the C64SCPU do) | `host/sim/avrgb`: new checks (the run of broad lines per frame, `av_port`'s `pal` per phase, the window's place in microseconds per System Mode clock); see the run lines below |
| Copies | `cores/{amiga,amiga1200,c128,c264,c64scpu,cpc,nes,snes,zx,zxnext}/mono/host/av_rgb.v` = `host/av_rgb.v` unchanged; the PET's and the Neo Geo's merged (their `ram_style = "distributed"` lines kept); every `FROM` says so | `tools/check_large_copies.py`: `large-core copies: ok (14 cores)`; yosys `read_verilog -sv`, `hierarchy`, `proc`, `check -assert` clean for the host file (PORT 1 and 0), the PET's and the Neo Geo's |
| `av_port.v` | the header and the `v60` port comment say D27: the input is the colour system | comments only; the host pin moves (it lists the file) |
| Host pin | `tools/host_pin.sh --update`: `host/av_rgb.v` and `cores/common/av_port.v` moved (2 of 334 files) | `tools/host_pin.sh --check`: `host pin: the host is unchanged (334 files)` |

Item 3 (the host menu's right edge): the board of 11-29 (`main-d15ba01a`, window dots 91-491 of 504) is the build before D22; D22 (`54b4106f0`) already made the window 1440 sys_clk centred 36.1 us after the sync's edge, and `host/av_rgb.v` has had it since. The bench now checks the window's place in time for the four System Mode clocks and both standards: 13.2 - 58.9 us (PAL clock), the end at least 1.5 us before the line's end and below the 60.5 us the Sony shows; no further change of the window. Board: a build with D22 (the host bitstream) on the Sony is still to be looked at.

Item 5 (every other core's A/V path; no change in their code): only the C128 and the C64SCPU offer the System Mode setting (`cores/{c128,c64scpu}/app/desc.toml`, the callers of `video_format` are their `set_sysmode` and the diag core's A/V panel), so only they can run NTSC-50 (vmode 3); for every other large core `vmode` stays 0 and the colour system is the raster's rate.

| Core | Offers NTSC-50 | `v60` of its `av_port` (raster) | Change |
|---|---|---|---|
| C128, C64SCPU | yes | `ntsc` (vmode 1, 2, 3); scan-out path `x_v60 \|\| vmode == 3` | done (C128 #205, C64SCPU above) |
| C264 (`c264_avout.v:39`) | no | `v60 <= ln < 288` (lines of a field) | none |
| CPC (`cpc_avout.v`), ZX (`zx_avout.v`), ZX Next (`zxnext_avout.v`) | no | `v60 <= ln < 288` | none |
| Amiga, Amiga 1200, NES, SNES, Neo Geo (`mono/host/top.v`, `av_v60 <= av_lines < 10'd288`) | no | the raster's line count | none |
| PET (`av_rgb` PORT 1 inside) | no | `s60` of the scan-out | none (the copy takes D29 with the file) |
| Host, DFX cores | not offered by the host app; the rule is in the file | `s60 \|\| vmode == 3` | done |

LUT / FF effect, from the code (not from a build): the host and every copy gain a 9-bit constant select (`VL`) and a 2-input OR into `av_port`'s `v60` (`pal` is a register that already existed): a few LUT, no FF, no BRAM, no DSP. The C64SCPU copies the C128's three-line change (`VL`, `ntsc`, the OR): the same. `av_port.v` is comments only.

Bench `sh host/sim/avrgb/run.sh` (iverilog, about 55 min on the Mac, niced) on the changed file: `PASS avrgb: 12 frames, 3448 hsyncs, 136 broad pulses, every sample of 12 phases (50/60 Hz in all four System Modes, 3 / 6 broad lines, the colour system, ...)`, `window geometry: centred 36.1 us after the sync, in 11.5 - 60.5 us, 1.5 us before the line's end, in all four System Modes and both standards`, every phase `0 errors`. The same bench against the unchanged `host/av_rgb.v` (`+only=9`, `+only=12`): `FAIL 3 broad vsync lines, want 6` (60 Hz, vmode 3) and `FAIL phase 12: av_port pal = 1, want 0 (60 Hz 0, vmode 3)` (NTSC-50 at 50 Hz went out as PAL).

Item 4 (the Apple IIe through the host scan-out, D28 point 2): the S bend is the line length of 11-29 (a 60 Hz raster on the PAL clock, 3.7 % long: the Apple's own raster, `a2_core.vhd:550-572`, is 65 x 8 dots x 4 clocks x 263 lines, so `py_max` = 262 and `s60` = 1); D22's `HT4` table (`host/av_rgb.v:95-96`, 2004 sys_clk at 60 Hz on the PAL clock) is the fix and is in the tree; no board look since. The File Browser's foot below the picture is NOT explained by reading, no fix made. What was read and ruled out: a 560 x 384 source goes out as 192 rows (`two_n`, `f_rows`, `f_top`, `host/av_rgb.v:127-139`) and every window line outside them is black (`row_on`, `de` low), the buffer is fetched with the layer's own `c_h`, `c_stride`, `c_show` latched together at line 3 (`:144`), and `Video::write_set` (`coreapp/src/video.cc:10-35`) gives the layer 560 x 384 stride 1120. Candidates, none proven:
1. `c_show` follows PX_FRONT and PX_BACK at once (`host/av_rgb.v:78-79`), the HDMI path flips at its next frame start (`host/pix_layer.v:390-400`); a layer set the scan-out does not take as the HDMI does, in the frames after a core start or a menu close, would show the buffer the app has named but the HDMI has not yet taken.
2. Buffer 3 of the ring is not blanked: `Video::init` skips a buffer that ends beyond the app's window (`coreapp/src/video.cc:284`; the Apple's buffer 3 starts at 0x02000000), so it holds what the DDR2 held before (the host menu's pictures are in the same DDR2) until the core has written four frames; a stale 960 x 540 menu picture read with stride 1120 would not look like an intact foot, so this is the weaker one.
3. `s60`, `ACT`, `VA0`, `FIT` and the line lengths follow `py_max` live, not per frame (`host/av_rgb.v:90`, `:90`, `:103`), so a standard change mid-frame (the host app's `r_std`, a core start) gives one odd frame; not a persistent foot.
What would decide it: a board photo with the Apple IIe running for some minutes (is the foot there in the steady state?) and a `c_show` / `c_h` / `c_stride` readout; or a bench with the app's real sequence (`PX_CTRL` off, `PX_FRONT`, `PX_SIZE`, `PX_STRIDE`, `PX_CTRL` on, then `PX_BACK` per frame) in `host/sim/avrgb` against `pix_layer.v`'s flip.

Item 4, request bench (2026-12-01): `sh host/sim/avrgb/run_rq.sh` (`tb_avrgb_rq.v`, the real `host/av_rgb.v` and `av_port.v`, a fake fetcher that answers every request; about 2.5 min a case, `ci/sims.txt` `avrgb_rq`). Sequence as `Video::write_set` (`coreapp/src/video.cc:10-35`) and `Video::poll` (`:340`) make it, `desc.toml` values: the host menu (960 x 540, stride 1920) first, then `PX_CTRL` off, `PX_KEY`, `PX_FRONT` = buffer 0, `PX_SIZE` 560 x 384, `PX_STRIDE` 1120, three more commits, `PX_CTRL` on, then `PX_BACK` through the ring `0x01D00000 + n x 0x100000` (n = 1, 2, 3, 0 ...) at a phase drifting across the frame. Every request must lie in [shown buffer, + 384 x 1120), its row width within the stride, the shown buffer one of the four, 192 requests a frame. Result: `PASS std 1 vmode 0: 1920 requests, 10 frames, 0 errors`, `std 2 vmode 0` (2304 requests, 12 frames), `std 0 vmode 0`, `std 2 vmode 1`, `std 0 vmode 3` (std 0 = the Apple's 263 x 2080 raster after the menu's 312 x 2016): 0 errors. So `av_rgb.v`'s vertical path does not read past the source's last row for the Apple (560 x 384 is `two_n` with 192 rows, not the fit case: `hs_n` 192 <= `FIT`; the last request reads lines 382 / 383) and the first candidate of the list above, a read beyond `c_h`, is NOT the cause; no change to `host/av_rgb.v`. Not run: the fit path's own range (the menu at 60 Hz, 540 -> 224 rows, steps 2 / 3) is not checked by this bench (it checks the Apple config only). Candidate 1 (`c_show` at once) by reading: `a2_pix.vhd:281-286` names a buffer in `latest` only after its last line is acknowledged, and `Video::poll` writes `PX_BACK` from `latest`, so the A/V path shows a finished buffer; the foot is still unexplained. What is left: candidate 2 (buffer 3 at `0x02000000` not blanked by `Video::init`, `video.cc:284`) and the board readout of `c_show` / `c_h` / `c_stride`.

### D29 build: the Amiga's timing (2026-12-01)
Pipeline run 46668041090 (4c1e03ba, builder run 3387): `large:amiga` red on timing, `Post Routing Timing Summary | WNS=-0.289 | TNS=-13.561`,
every pass -0.289 ns; the worst path `hout/mtim/yact0_reg[4]` -> `hout/hdmi_enc/true_hdmi_output.packet_picker_inst/audio_sample_word_packet_reg[2][0][1]/CE`
(pix_mmcm 6.667 ns, 8 levels, 4 CARRY4, route 60 %) - the HDMI encoder, untouched by D29 (the scan-out's copy moved the placement), the same
path the PET missed in P7. The fix is the PET's: the static mode registers of `hout/mtim` get two clocks (`set_multicycle_path -setup 2 /
-hold 1`, a guard if fewer than 20 match) in `cores/amiga/mono/build_mono.tcl` and `cores/amiga1200/mono/build_mono.tcl`. The Amiga copy of
`hdmi_timing.v` (FOLLOW = 1, T188 D3) assigns these registers only from `m`, which changes only while `rst` is high, as the host's.

### D31 build (2026-12-01)

**1. `trx_mtim_static` (`tools/vivado_lib.tcl`).** One procedure replaces the PET's and the Amigas' inline blocks. It takes every sequential
cell `<prefix>/(m|row|vic|gear|hact|vact|hpol|vpol|rate|hfp|hs0|hs1|xact0|htot_m1|vfp_r|vs0|vs1|yact0|vtot_m1|sy_e|ey_e|sx_e|fw_m1)_reg*`
(`prefix` = `hout/mtim`), prints the count, stops the build if fewer than 20 match, and sets `-setup 2` / `-hold 1` from them. Count to
expect: one cell per bit, about 330 before Vivado trims (m 4, row 105, rate 32, the porches, origins and totals 11-13 each, sx_e / fw_m1 13);
not measured, no Vivado run here: the first run prints it (`=== T259 D31: N static mode registers of hout/mtim get two clocks`).

Proof that the names are static, read in every copy of `hdmi_timing.v` (host and the copies of c264, cpc, diag, nes, pet, snes, zx, zxnext,
ddt_mandel are byte-identical to `host/hdmi_timing.v` in the lines that assign them; amiga and amiga1200 add `vs0m1` / `vs1m1` and the follow
logic; c128 and neogeo take `vtot_m1` (neogeo also `htot_m1`, `ey_e`) from `yact0` / `xact0`; c64scpu declares `htot_m1` / `vtot_m1` as
outputs): `m` is assigned only in `if (rst) m <= mode;`; `row <= hm_row(m)`; `vic gear hact vact hpol vpol` and the porch / origin / total
registers from `row` (or, in c128 and neogeo, from `yact0` / `xact0`, which come from `row`); `rate` from `m`; `sx_e`, `fw_m1` from
`xact0`, `gear`, `htot_m1`. The longest chain is m -> row -> xact0 -> htot_m1 / sx_e (neogeo): four registers, so they settle at most
4 clocks after `m` changed, i.e. after rst fell, and `running` is set in the ninth clock (`wait_n == 8`). No name had to be taken out.
`vfp_r` is declared and never assigned in the host copy (no cell, no match). Not in the list because they move while the generator runs:
`ce`, `cx`, `cy`, `hc`, `vc`, `ph`, `de`, `hs`, `vs`, `running`, `aligned`, the Amigas' follow registers (`fe`, `age`, `pad`, `skip`, `cs`, ...); the
Amigas' `vs0m1`, `vs1m1`, `s_a`, `s_set` are derived from the same row and would qualify but are not matched (no failing path known).

Callers (right after `opt_design -control_set_merge`, `vivado_lib.tcl` is sourced at the top of each): `host/build.tcl`, and the
`mono/build_mono.tcl` of amiga, amiga1200, c128, c264, c64scpu, cpc, diag, neogeo, nes, pet, snes, zx, zxnext (13). The PET's and the Amigas'
inline blocks are gone. Not called: `cores/ddt_mandel` - its generator is `hd/mtim` (not `hout/mtim`), `MODE` is the constant 2 which equals
the register's initial value, so Vivado may fold the registers away and the guard of 20 could stop a build that has no such path; no run of
it went red on this.

**2. The host's own path (run 46668041090, host stage, -0.189 / -0.201 ns).** `host/overlay.v`: `started` / `line_on` at `cx_in == 32`
compared `cy_in >= yact0 && cy_in - yact0 == y0` in one clock. Now three registers (`vy_r`, `ge_r`, `hit_r`, `host/overlay.v:163-172`, all
under `ce`) compute it from `cy_in`, `yact0` and `y0`, which are stable for the whole line (`cy_in` changes at `cx_in == 0`; `y0` settles a few
pixels after the frame start, `yact0` is static), and `started` / `line_on` read `hit_r` (`:190-192`). The same pixel: the value `hit_r` holds
at `cx_in == 32` is the combinational value of the old compare. `c64_text.v`'s `line_on` (`act && line_ok && want`) is a three-register AND: no
change. The 13 copies carry the same lines (only the font paths differ); `tools/check_large_copies.py`: `large-core copies: ok (14 cores)`;
`tools/host_pin.sh --update` / `--check`: `host pin: the host is unchanged (334 files)`.

Bench: `sh host/sim/ovl_geom/run.sh 0 2 7` (`ci/sims.txt` `ovl_geom`; its `tb_ovl_geom.v` takes the overlay's first and last line and the text's from
the mode row, `chk(miny[0] == e_y0 ...)`, so `line_on` / `started` decide it). Before: `OVL_GEOM mode 0 PASS` (overlay y 18..557), `mode 2 PASS` (y 0..1079), `mode 7 PASS` (y 90..629). After: the same three PASS lines with the same pixel counts and edges (388800 / 2073600 / 518400 overlay pixels), `OVL_GEOM ALL PASS`. A shifted box fails it: `hit_r`
compared with `y0 + 1` (mutant, mode 2): `FAIL overlay top edge: 1, expected 0`, `FAIL overlay pixels: 2071680, expected 2073600`, `OVL_GEOM mode 2 FAIL`. Modes 1, 6, 8-11 not run.

### Board 2026-12-01, all 18 cores on a Commodore 1702 (Rick, first look; quoted)
Rick: "Quick observations, CPC is B&W, stable. 264 is B&W, stable. SNES is beautiful color, but the picture shifts left and right in a bizarre
way. Amiga1200 is B&W and has some aberrations that are hard to describe. But they all need more observation and the others will have to get
in line." Testing all 18 cores took about 45-60 minutes; the rest follows "today or tomorrow".

- **CPC, C264, A1200 in black and white: expected, not a fault.** The three run a 50 Hz raster only and offer no System Mode (their
  `desc.toml` has no NTSC choice); their colour system is the raster's rate (`v60 <= ln < 288` in `cpc_avout.v` / `c264_avout.v`,
  `av_v60 <= av_lines < 288` in `cores/amiga1200/mono/host/top.v`), so they send PAL, and a 1702 decodes NTSC only (the C128's PAL-50 shows
  the same, D27 board). Colour on such a set would need an NTSC subcarrier on the 50 Hz raster per core (as the C128's NTSC-50): a new option,
  not a 0.3.0 fix; not decided.
- **SNES: colour right (60 Hz = NTSC), the picture moves left and right: a fault, cause open.** The core passes the machine's own sync
  (`cores/snes/mono/host/top.v:1443-1463`: `l2_av_hs/vs/cs` into `av_port`, `av_guard` LINE_MIN 14000). Needed: a short video (a photo
  does not show movement) and S-Video or composite.
- **A1200 "aberrations": a fault, not described yet.** Needed: a video or photos.
- The other cores: open, Rick's next round.

Peer state of 2026-12-01 (D27 on the other two C64 lines): Kawari (`designs/c64_kawari/av_out.v`) already sends NTSC colour for NTSC-50 and
makes the full RS-170 vertical block (3 lines equalising, 3 broad, 3 equalising); it changes nothing without a board result. TRX64-Ultimate
(`designs/c64_basic/av_out.v`, the same block) already sends NTSC colour for NTSC-50 and has made the broad part 6 lines at 60 Hz
(3 + 6 + 3, commit `f286b9e` on `u24-c64re`, PR #12 there, bench green, no board). Rick was asked (PR #205) to try `trx64u.cor` of
v0.3.0-rc2 (still 3 + 3 + 3) and `trx64uk.cor` v0.1.0 at NTSC, PAL-60 and NTSC-50: if 3 + 3 + 3 stands on the 1702, the 6 broad lines are not
needed where the equalising pulses are there.

### D30 build (plan) (2026-12-01, on t259-d30; the common part is built, the per-core work is planned)

**Common part, built on t259-d30 (the coordinator's, not the per-core agents')**

| Item | Change | Why (the code that needs it) |
|---|---|---|
| `host/av_rgb.v` | format 2 (32 bit `{x, R, G, B}`, 4 pixels a word) next to format 1: `f_fmt2` (frame latch), `f_n` = ceil(w / 4) or ceil(w / 8), word `pidx[9:2]` or `pidx[9:3]`, lane `pidx[1:0]` or `pidx[2:0]`, the pixel `da[23:0]` as `pix_layer.v`'s `to888` takes it | the A1200's buffer is `bpp = 4` (`cores/amiga1200/app/desc.toml:37`, `Video::fmt()` = 2); before, `f_en` needed format 1 and the port stayed black |
| `host/av_rgb.v` | parameter `AW` (default 8 here; 7 since the evening's fix below, with `FMT2`): the line RAM pair holds 2^AW words a line (RAM `[0:(2 << AW) - 1]`, index `{a_wa[8], word[AW-1:0]}`); `n_fits` keeps a line of more than 2^AW words off the screen; a word past the pair is dropped | a 720 pixel line in format 2 is 180 words; `pix_layer.v` wrote 128 words a line at most. Block RAM is width bound (128 bit = 2 RAMB36 a RAM), so depth 512 costs no tile; the PET (`AW 7`, 80 words) and the Neo Geo (`AW 6`, 40 words) keep distributed RAM and shrink it instead (instances in their `hdmi_out.v`) |
| `host/pix_layer.v`, `host/hdmi_out.v` | `a_wa` is 9 bit `{q_pair, wa[7:0]}`, the `!wa[7]` gate of `a_we_a` / `a_we_b` is gone (`wa` is the 8 bit word counter of the line in flight, `a_rq_n` 8 bit) | the fetcher dropped every word from 128 on |
| Copies | `cores/*/mono/host/{av_rgb,pix_layer,hdmi_out}.v` of the 12 large cores (amiga, amiga1200, c128, c264, c64scpu, cpc, neogeo, nes, pet, snes, zx, zxnext); `av_rgb.v` = `host/av_rgb.v` but the PET's and the Neo Geo's `ram_style = "distributed"` lines; `FROM` of each says so | `python3 tools/check_large_copies.py`: `large-core copies: ok (14 cores)`; `tools/host_pin.sh --update` then `--check` |
| Bench | `host/sim/avrgb/tb_avrgb_rq.v` + `run_rq.sh` take a core's copy and values (`AVRGB=`, `PORT=`, `AW=`, `ARGS="+w +h +stride +fmt +front +bstride +nbuf +mhz"`, `CASES="std:vmode ..."`, `OUT=`, `CORE=`), check every request (inside the shown buffer, `n` words = the row, one request per row shown), `f_rows`, the line length by standard and System Mode, the lines of a frame (312 / 263), the broad vsync lines (3 / 6), the window (1440 sys_clk), and with `CORE=` that the core names no `av_retime` / `av_xclk` / `av_guard` / `*_avout` | S15 |
| Core app | no change: the gateware ignores b4 of 0x4F0A after the per-core change (`mode_req.v` keeps `av_reg[3:0]` as the PET's does), `video_set_av_menu` (`app/video/videomode.cc:281`) stays for the C128 and the C64SCPU, which still use it; the standard bits b3:2 stay 0 (`video_gw_set_av_io`); the layer's registers are the app's own, written for HDMI (`Video::write_set`), which is what the scan-out follows | D24 (T192 / T213): nothing per core in `coreapp/` |



**The recipe, from the PET (the model)**: `cores/pet/mono/host/hdmi_out.v` (`av_rgb #(.AW(7)) avr` PORT 1: `.r_mode(av_mode)`, `.r_std(av_v60 ? 2'd2 : 2'd1)`, outputs `av_r/g/b/syn_n/fb` to ports of `hdmi_out`), `top.v` (`av_v60` from layer 2, `.av_v60(av_v60)` into `hdmi_out`, the `AVID_*` ports driven by `hout`, `AVID_CLK` ODDR), `mode_req.v` (`av_reg [3:0]`, no `av_menu`), `mono/core.toml` `layer2_extra`. A large core takes the same steps in its own copies:

1. `mono/host/hdmi_out.v`: ports `av_menu`, `av_rmode`, `av_rstd`, `avx_*` out; `av_v60` in and `av_r, av_g, av_b, av_syn_n, av_fb` out; `av_rgb` with PORT 1 (default) and `.r_mode(av_mode)`, `.r_std(av_v60 ? 2'd2 : 2'd1)` (a fixed standard by the machine's rate: the scan-out's own `py_max` measure is not used, `pix_y` of a large core is not a 15 kHz line count). Copy the PET's lines 233-242 and its port list; keep the core's own other lines (the SNES-style copies have the two registered sums at `e_fwm1` / `e_ey`).
2. `mono/host/mode_req.v`: `av_reg [3:0]`, `av_menu` out, the b4 text out (the PET's copy is the pattern); the register comment says what this copy does.
3. `mono/host/top.v`: delete `av_menu_c`, `avx_*`, `av_md1/av_md2`, `av_mn1/av_sel`, `av_ok`, `av_guard`, `av_port`, the `l2_av_*` mux and the `AVID_*` words from `av_port`; connect `hout`'s `av_r/g/b/syn_n/fb` to `AVID_R/G/B/SYNCn/FB`; `av_v60` stays a `reg` or `wire` that feeds `hout`; the `AVID_CLK` ODDR stays. Fix the comment of the block (D8 amendment / D21 / D24 words).
4. Layer 2 (`layer2_<core>.v`, the core's `trx/*_core.v`): the machine-raster outputs go; what stays is the rate: `av_v60` (the machine's raster has fewer than 288 lines from one vertical sync to the next, as `top.v` / `*_avout.v` measure it today). The five cores with the measure in `top.v` (SNES, NES, Neo Geo, A500, A1200) keep `av_hs` / `av_vs` as the machine's raw line and frame syncs (the retimer's input, not its output) and their counter in `top.v`; the four with the measure in `*_avout.v` (ZX, ZX Next, CPC, C264) move its ten lines into `layer2_<core>.v` and keep the port `av_v60`.
5. `mono/core.toml` `layer2_extra` = what layer 2 now has beyond the contract (`["av_v60"]` as the PET's, or `["av_hs", "av_vs"]`), `mono/build_mono.tcl` reads `$common/av_port.v` and no `av_guard.v`, no `av_retime.v`, no `*_avout.v`; the core's `core_sources.tcl` / `app/rtl_check_sources.tcl` the same; delete the files (`trx/av_retime.v`, `mono/*_avout.v`).
6. `mono/host/FROM`: one paragraph, what was edited. Comments of every file touched: no D8-amendment / D21 / D24 wording left (the code is the evidence).
7. Bench: `AVRGB=cores/<core>/mono/host/av_rgb.v CORE=<core> ... sh host/sim/avrgb/run_rq.sh` with the core's values below, through `heavy.sh`; the core's own unit benches that touch the files it changed. No `tools/dev.sh`, no Vivado, no `tools/benches.sh`; `tools/check_large_copies.py`, `tools/check_d24.py`, `python3 tools/check_todo.py`; commit on `t259-d30-<core>` branched from `t259-d30`, own paths only.

**Vertical rule** (the same for all, `host/av_rgb.v`): a source taller than 1.25 x the window (360 rows at 50 Hz, 300 at 60 Hz) goes out as two lines averaged; then, above 272 / 224 rows, fitted by 2 or 3 lines a row; a source up to the window is 1:1 and centred; above it, cropped. Rows shown (`f_rows`, the bench prints it): SNES 224 / 224; NES 224 / 224; Neo Geo 224 / 224; A500, A1200, CPC 270 / 224; ZX 280 / 240 (60 Hz: 20 rows cropped top and bottom); ZX Next 256 / 224; C264 288 / 240 (60 Hz: 24 cropped each side). Frame rates of the machines (mHz, for `+mhz`; from the standard timings, to be confirmed by each agent against the core's `frame_seq` period in its own sim where it has one): SNES / NES 60099 and 50007; Neo Geo 59185; ZX 50080 (48K); ZX Next 50000 (60000 locked to 60); CPC 50080; C264 50125 PAL, 59923 NTSC; A500 / A1200 49920 PAL, 59940 NTSC.

| Core | Game buffer: writer (file:line), registers, format | What changes | Files that go | LUT / RAM estimate | Blocker |
|---|---|---|---|---|---|
| SNES | `cores/snes/trx/snes_pixw.v` (writes both fields into one buffer: interlace is already woven there); `cores/snes/app/desc.toml:24-31`: 512 x 448, stride 1024 B, 4 buffers from `0x01900000`, 0x80000 apart; RGB565 (format 1) | steps 1-7. `av_v60` stays `top.v:1445-1456`'s counter on `l2_av_hs/vs`; those two become the PPU's raw syncs (`ax_hs` / `ax_vs`, `snes_core.v:299-309`) | `trx/av_retime.v`, the retimer instance and `av_cs/av_de/av_rgb` ports (`snes_core.v:86-90,299-309`, `layer2_snes.v:259-277`), top.v:1434-1467 block | the ring (about 1000 LUT, distributed, 75 tiles used) and the guard go; the scan-out is already in the build (D21), unchanged in size | none; the copy's line RAMs stay block as built in D21 (the 75 tiles include them); the ring was LUT RAM, so the freed LUT is the number the build shows |
| NES | `cores/nes/trx/nes_pixw.v`; desc `:25-37`: 256 x 224, stride 512 B, 4 buffers from `0x01D00000` (`nes_regs.v:108`), 0x100000 apart; format 1 | steps 1-7; `av_v60` as SNES (`nes_core.v:272-284`) | `trx/av_retime.v`, `sim/tb_av_retime.v` and `sim/run_retime.sh` stay until the coordinator's last step | ring 8192 x 6 bit in block RAM: 6 tiles free | none |
| A500 | `cores/amiga/rtl/trx/amiga_fb.v` (T85): 720 x 540, stride 1440 B, 3 buffers from `0x01D00000`, 0x100000 apart, format 1 (`desc.toml:28-41`); today every line goes to two rows, in an interlaced screen each field alone, the odd field one row lower ("bob", `amiga_fb.v` header) = the flicker of #172 | steps 1-7 plus the weave (below) | `rtl/trx/av_retime.v`, `amiga_core.v:89-93,326-332` ports and instance | ring 16384 x 4 bit: 8 tiles free | none |
| A1200 | `cores/amiga1200/rtl/amiga_fb.v` (its own copy, T136): 720 x 540, stride 2880 B, 3 buffers from `0x04000000`, 0x200000 apart, format 2 (`desc.toml:24-37`, `bpp = 4`); 180 words a row | steps 1-7 plus the weave; needs the common part (format 2, `AW 8`) - done | `rtl/av_retime.v` (and its names in `core_sources.tcl:28,30`), `rtl/amiga_core.v:89-93,339-345` | ring 16384 x 6 bit: 11 tiles free | none |
| Neo Geo | `cores/neogeo/trx/neo_pixw.v`; desc `:27-39`: 320 x 224, stride 640 B, 4 buffers from `0x01200000`, 0x40000 apart; format 1 | steps 1-7 (`neo_top.v:223-228`: `ax_hs = ~hsync`, retimer on `clk48`); instance `.AW(6)` already set | `trx/av_retime.v`, retimer instance | the ring 2048 x 5 bit (1351 LUT, 832 as RAM, measured 2026-11-30) and the guard go; the line RAMs shrink from 2 x 256 to 2 x 128 entries (AW 6 in this copy, 40 words are used: about 512 LUT as RAM less). Estimate: about 1800 LUT fewer than the last green build (27019 of 32600), so the scan-out fits where the 4096 ring did not | D26 lifts if the build is green and the 75 of 75 tiles hold; the pipeline's build decides, the estimate is from the code and the 2026-11-30 numbers, not a build |
| ZX Next | `cores/zxnext/trx/zxn_pixw.v`; desc `:24-36`: 640 x 512 (every line twice), stride 1280 B, 4 buffers from `0x01D00000` (`zxn_regs.v:136`); format 1 | steps 1-7; layer 2 keeps `av_v60`, takes the rate measure out of `mono/zxnext_avout.v` | `mono/zxnext_avout.v`, `trx/av_retime.v`, `layer2_zxnext.v:262-268,284,304-309` | ring 8192 x 3 bit: 7 tiles free; the avout's own flops | none |
| ZX | `cores/zx/trx/zx_pixw.v`; desc `:22-34`: 344 x 280, stride 688 B, 4 buffers from `0x01D00000` (`zx_regs.v:136`); format 1 | steps 1-7; the machine has no retimer: `zx_avout.v` goes | `mono/zx_avout.v`, `layer2_zx.v:260-267,283-306` | the avout's flops, mux and guard | none |
| CPC | `cores/cpc/trx/cpc_pixw.v`; desc `:23-35`: 720 x 540 (every line twice), stride 1440 B, 3 buffers from `0x01D00000` (`cpc_regs.v:137`); format 1 | steps 1-7 | `mono/cpc_avout.v`, `layer2_cpc.v:262-268,281-305` | as ZX | none |
| C264 | `cores/c264/rtl/trx/c264_pixw.v`; desc `:29-41`: 384 x 288, stride 768 B, 4 buffers from `0x01D00000` (`c264_regs.v:94`); format 1 | steps 1-7 | `mono/c264_avout.v`, `layer2_c264.v:261-267,315-345`, the read in `core_sources.tcl:17` | as ZX | none |
| PET | `cores/pet/rtl/trx/pet_pixw.v`; 640 x 400, 1280 B, 4 buffers; format 1 | the model; only its `hdmi_out.v` instance takes `.AW(7)` (done in the common part) | - | line RAMs unchanged: 2 x 256 entries (distributed, `AW 7` = the old size) | none |

Per-core bench lines (all `CASES="2:1 1:0 0:0"` or the core's own two rates, `CORE=<id>`; the host menu phase runs first at 960 x 540, then the game's set):
- SNES `AVRGB=cores/snes/mono/host/av_rgb.v ARGS="+w=512 +h=448 +stride=1024 +fmt=1 +front=01900000 +bstride=80000 +nbuf=4 +mhz=60099"` (and `+mhz=50007` with `CASES="1:0"`).
- NES `+w=256 +h=224 +stride=512 +fmt=1 +front=01D00000 +bstride=100000 +nbuf=4 +mhz=60099 / 50007`.
- A500 `+w=720 +h=540 +stride=1440 +fmt=1 +front=01D00000 +bstride=100000 +nbuf=3 +mhz=49920 / 59940`.
- A1200 `+w=720 +h=540 +stride=2880 +fmt=2 +front=04000000 +bstride=200000 +nbuf=3 +mhz=49920 / 59940` (expected `n` = 180 words).
- Neo Geo `AW=6 +w=320 +h=224 +stride=640 +fmt=1 +front=01200000 +bstride=40000 +nbuf=4 +mhz=59185`.
- ZX Next `+w=640 +h=512 +stride=1280 +fmt=1 +front=01D00000 +bstride=100000 +nbuf=4 +mhz=50000 / 60000`; ZX `+w=344 +h=280 +stride=688 ... +mhz=50080`; CPC `+w=720 +h=540 +stride=1440 ... +nbuf=3 +mhz=50080`; C264 `+w=384 +h=288 +stride=768 ... +nbuf=4 +mhz=50125 / 59923`.
- A core whose `PX_SIZE` the app narrows with `set_view` / `set_rows` (`Video::set_view`) shows that part: the bench value is the descriptor's.

**The Amiga weave (discussion #172; A500 `cores/amiga/rtl/trx/amiga_fb.v`, A1200 `cores/amiga1200/rtl/amiga_fb.v`, plus the regs)**: today `ln_row = {cap_ly - SKIP_Y, 1'b0} + ((lace && field1) ? 1 : 0)` and the ui side writes the row and, with `rep`, the row below it (`U_NEXT`: `ug == 89` / `179`, `rep`), so one field alone fills all 540 rows, the odd field one row lower: HDMI shows the two fields in turn, the bob that flickers on a 640 x 512 Workbench. Change, in both copies (the A1200's copy has `cols_w` and the window registers; the weave is the same): (1) in an interlaced screen (`lace`), a line writes only its own row `2 y + field1` (no `rep` pass); a screen without interlace keeps the doubled line; (2) the buffer is chosen once for the pair of fields: `fwb <= wb_idx` at the first field's start only, the second field keeps `fwb`; `frame_start_tgl` toggles at the first field only and `frame_done_tgl` after the line writes of the field that completes the pair (`amiga_regs.v:170-177,240`: `fs_ev` sets `writing`, `fd_ev` makes it `latest` and raises `seq`; one toggle pair per woven frame keeps `wb_idx`'s pick (`pick(shown, committed, latest)`, `:214`) and the app's flip (`Video::poll`) as they are); (3) the pair starts at whichever field comes first after `lace` turns on or the buffer was handed over, so a second field never opens a buffer by itself with the first field's rows missing for more than one frame; when `lace` turns off the next frame is a doubled one; (4) the rows of the field not yet written hold the previous woven frame's rows or black (the app clears the buffers when it moves the window, A1200 `amiga_fb.v` header T97): one frame, as the decision accepts. HDMI then shows the 512 rows woven and steady (the pixel layer does not change); the A/V scan-out averages row 2k and 2k + 1 (`f_two`, `two_n` since 540 > 1.25 x 288), which for a screen without interlace is the same line twice and for interlace the two fields' blend. Benches: the existing `cores/amiga/sim/run_fbwin.sh` / `tb_l2.sv` (A500) and the A1200's equivalents extended by an interlaced stream with `lace` and `field1` toggling: both fields land in one buffer (rows 2y and 2y + 1 of the same `wb_idx`), one start and one done toggle per pair, the doubled path unchanged without `lace`; then `run_rq.sh` as above.

**Not in the per-core steps (the coordinator, after the last core is merged into t259-d30)**: the retimer's bench `cores/nes/sim/{run_retime.sh,tb_av_retime.v}` and its lines `ci/sims.txt:150-151`, `ci/sims.lane:112`, `ci/sims.deps:159` (the bench compares six copies of `av_retime.v`; it fails as soon as one agent deletes its copy, so it goes at the end); `docs/manual` 11.16.5 and the wiki's Cores page (the Neo Geo note, if the build is green); S16 (the pipeline's bitstreams, LUT / FF / BRAM per core against the last green run) and S17 (the board).

**Blockers**: none found for any core; every large core's game picture is in a frame buffer `av_rgb` can read (format 1; the A1200 format 2, made readable by the common part). Open, by the build and the board and not by reading: the Neo Geo's fit (above), the menu being on the pixel layer for every core while it is shown (`ui_show` writes the menu canvas to the layer for the cores that have no `ov_on()`; the NES showed it on the Sony on 2026-11-29, the others by S17), the frame the Amiga's pair of fields needs before the picture is whole (accepted in D30).

**Results of the common part (2026-12-01, iverilog through `heavy.sh`, `run_rq.sh`)**: host copy, the Apple IIe's set, cases 1:0, 2:1, 0:0: `PASS` x3 (1920 / 2206 / 2304 requests, 0 errors; the line length, 312 / 263 lines, 3 / 6 broad lines and the 1440 sys_clk window checked in the same runs). A1200 copy, format 2 (`+w=720 +h=540 +stride=2880 +fmt=2 +front=04000000 +bstride=200000 +nbuf=3 +mhz=49920`), cases 1:0 and 2:0: `PASS` (2182 / 2237 requests, `f_rows` 270 at 50 Hz and 224 at 60 Hz, 0 errors; `n` = 180 words checked on every request). Neo Geo copy with `AW=6` (320 x 224, `+mhz=59185`), case 1:0: `PASS` (1568 requests, `f_rows` 224). yosys `read_verilog -sv`, `proc`, `check -assert` on `host/av_rgb.v`: clean for PORT 1 / AW 8, PORT 0 / AW 8, PORT 1 / AW 6, PORT 0 / AW 7. Not run here: the other cores' own values (their agents), `tools/dev.sh`, Vivado. The full bench `sh host/sim/avrgb/run.sh` (real `pix_layer.v` and the MIG model, about 55 min) runs on the changed fetcher in the background; its line is added when it ends.


### D30 build (2026-12-01, integrated on t259-d30)

One agent per core built on `t259-d30-<core>` from the common part above, a second agent reviewed each result; the Neo Geo was built by the
integrator (the workflow skipped it). Merged one at a time into `t259-d30` with `--no-ff`, then `t259-d27` (D29 timing, D31). The recipe is the PET's
(steps 1-7 above); the per-core differences from the plan are in the paragraphs. Nothing was built in Vivado and nothing ran on a board: every LUT / FF /
RAMB number below is an estimate from the code (S16 is the pipeline's bitstream job, S17 the board).

- **SNES** (`cf3ad6f0b`). `hdmi_out.v` `av_rgb avr` PORT 1, `.r_mode(av_mode)`, `.r_std(av_v60 ? 2 : 1)`; `mode_req.v` is the PET's (0x4F0A 4 bit, the app's b4 write is
  ignored); `top.v`: `av_menu_c`, `avx_*`, `av_md*`, `av_mn1` / `av_sel`, `av_guard`, `av_port` and the mux are gone, the words go to `AVID_*`. Different from the plan:
  `av_v60` is counted inside `trx/snes_core.v` (cpu_clk, lines of the PPU's HSYNC between two VSYNCs, < 288 = 60 Hz) and leaves layer 2 as the one extra port
  (`layer2_extra = ["av_v60"]`), so no raw sync crosses into sys_clk; `trx/av_retime.v` deleted. Buffer 512 x 448, stride 1024, 4 from `0x01900000`, f_rows 224 / 224.
  Estimate: about -1000 LUT (the distributed 2048 x 15 bit ring and its FSM, guard, mux), BRAM unchanged (75 of 75).
- **NES** (`46f5d6c6a`). As the SNES, but `av_v60` is still counted in `top.v` from layer 2's raw `av_hs` / `av_vs` (`trx/nes_core.v` exports only these, sampled on `px_q`), now
  behind a 2-flop sync per signal (the raw syncs are cpu_clk signals; the retimer used to carry them into sys_clk). `trx/av_retime.v` deleted. Buffer 256 x 224, stride 512,
  4 from `0x01D00000`. Estimate: 6 RAMB tiles (the 8192 x 6 bit ring) and 150-300 LUT / FF fewer.
- **A500** (`a05449524`, `536bbf19d`, `7b1765a9a`). As the recipe; `av_v60` counted in `top.v` from the raw `av_hs` / `av_vs` (`layer2_amiga.v` and `amiga_core.v` keep only these two,
  `av_cs` / `av_de` / `av_rgb` and the retimer instance are gone), then two `ASYNC_REG` flops into cpu_clk where `av_rgb` reads the standard (review finding). `rtl/trx/av_retime.v`
  deleted. Weave of discussion #172 in `rtl/trx/amiga_fb.v`: in `lace` a line writes only its own row 2y + field1, the first field of a pair takes `wb_idx` and toggles
  `frame_start_tgl`, `frame_done_tgl` toggles after the second field (one toggle pair per woven frame, `amiga_regs.v` unchanged); a screen without interlace keeps the doubled line;
  `lace` turning off inside a pair completes it as a doubled frame. New output `field_tgl` (every field, 50 / 60 Hz also in lace) drives `frame_done_o`, so the HDMI timing's frame
  follow keeps the field rate (review finding: `frame_done_tgl` is half of it in lace). Buffer 720 x 540, stride 1440, 3 from `0x01D00000`, f_rows 270 / 224.
  Estimate: the 16384 x 4 bit ring (8 tiles) and 400-600 LUT / 300-400 FF fewer; the weave adds about 6 FF.
- **A1200** (`75474bd55`, `e515f2a67`, `ca22d39ff`, then the integration commit). Own `rtl/amiga_fb.v` copy (format 2, 180 words a row, crop window registers) with the same weave and
  the same `field_tgl`; `rtl/av_retime.v` deleted; `top.v` counts `av_v60` from `av_hs` / `av_vs` and takes it two flops into cpu_clk as the A500. **Shared file:** both Amigas build from the one
  `cores/amiga/layer2_amiga.v`; the A500's change removed its `av_cs` / `av_de` / `av_rgb` outputs, the A1200's agent had meanwhile kept three constant-0 ports in its own `amiga_core.v` for the
  old shared file (review finding, high). At the merge those three ports and their `assign`s went, `layer2_extra` of the A1200 is `["av_hs", "av_vs"]` as the A500's, the A1200's weave output
  `field_done_tgl` was renamed `field_tgl` (its testbench too). The A1200's fork diffs `rtl/amiga_core.diff` and `rtl/amiga_fb.diff` are regenerated against the merged shared files
  (`amiga_regs.diff` was recorded by the A1200 agent: it was red before this work); `sh cores/amiga1200/tools/check_wrapper_fork.sh`: all 11 forks ok. Buffer 720 x 540 format 2, stride 2880,
  3 from `0x04000000` (0x200000 apart), request `n` = 180 words. Estimate: about -500 LUT, -350 FF, 11 RAMB tiles (the 16384 x 6 bit ring).
- **ZX Next** (`73a8bd261`). The rate measure moved from `mono/zxnext_avout.v` into `layer2_zxnext.v` (hs / vs falling edges at the dot strobe, cpu_clk, 2-FF sync out as the one extra port `av_v60`);
  `mono/zxnext_avout.v` and `trx/av_retime.v` deleted, `zxn_core`'s unused `av_rgb9` / `av_bk_n` ports dropped (the plan's table said the measure stays in the avout: it moved). Buffer 640 x 512,
  stride 1280, 4 from `0x01D00000`, f_rows 256 / 224. Estimate: 7 RAMB tiles, about -300 LUT / -250 FF, +30 LUT for the measure.
- **ZX** (`b3d2be38e`). Same: the measure moved from `mono/zx_avout.v` (deleted) into `layer2_zx.v` (`av_v60`; 288-line threshold); `zx_core` keeps `av_hs` / `av_vs` for it. Buffer 344 x 280, stride 688,
  4 from `0x01D00000`, f_rows 280 / 240. Estimate: about -100 LUT / -80 FF.
- **CPC** (`770e735b3`). Same: `layer2_cpc.v` measures the Gate Array's lines between two vertical sync edges; `mono/cpc_avout.v` deleted. Buffer 720 x 540, stride 1440, 3 from `0x01D00000`, f_rows 270 / 224.
  50 Hz goes out as PAL, so the 1702 shows black and white (D8, expected). Estimate: about -70 LUT / -80 FF.
- **C264** (`4e7ee2a7a`). Same: `layer2_c264.v` measures the TED's rate; `mono/c264_avout.v` deleted. Buffer 384 x 288, stride 768, 4 from `0x01D00000`, f_rows 288 / 240 (60 Hz: 24 rows cropped top and bottom, as the PET).
  Estimate: about -100 LUT / -90 FF.
- **Neo Geo** (built at the integration; the workflow had skipped it). The SNES's `hdmi_out.v` and `mode_req.v` taken over (a three-way merge of the SNES's change onto the Neo Geo's files; `av_rgb #(.AW(6)) avr`, PORT 1, the copy's line RAMs
  stay distributed). `trx/neo_top.v`: the retimer instance and the `av_cs` / `av_de` / `av_rgb` / `av_hs` / `av_vs` outputs are gone; `av_v60` is counted in clk48 (lines of the LSPC's HSYNC between two vertical syncs, < 288 = 60 Hz;
  the PAL setting's 312 lines is 50 Hz) and leaves layer 2 as the one extra port; `top.v` takes it two flops into cpu_clk, `av_guard`, `av_port`, the menu flops and the mux are gone; `trx/av_retime.v` deleted;
  `core.toml` `layer2_extra = ["av_v60"]`, `build_mono.tcl` reads `$common/av_port.v` only. The overlay stays stubbed (`TRX_STUB=overlay`). Buffer 320 x 224, stride 640, 4 from `0x01200000` (0x40000 apart), f_rows 224 / 224.
  **Fit, by the estimate and not by a build:** the retimer ring (2048 x 5 bit, 1351 LUT of which 832 as RAM, measured 2026-11-30), the guard and the source mux go, the two line RAMs shrink from 2 x 256 to 2 x 128 entries
  (AW 6, 40 words used): about 1800 LUT fewer than the last green build (27019 of 32600, 83 %), so about 25200 (77 %); RAMB36 unchanged at 75 of 75 (the line RAMs are distributed, the ring was distributed). The 4096 ring that
  did not fit (88 % LUT, WNS -1.8 ns in the router) is gone and nothing block-sized is added. **D26 stands until the pipeline's bitstream job for `large:neogeo` is green; it lifts then (S16).**

**Integration (2026-12-01).** Merge order snes, nes, zx, zxnext, cpc, c264, amiga, amiga1200 (all without git conflicts), then `t259-d27` (conflicts in `TODO.md` and this spec only, both resolved: the D29 timing and D31 sections kept in front of the Board 2026-12-01 section and the D30 plan),
then the A1200 reconciliation and the Neo Geo. Shared edits: `ci/sims.txt`, `ci/sims.deps`, `ci/sims.lane`: the retimer bench `av_retime` (`cores/nes/sim/run_retime.sh`, `tb_av_retime.v`) is removed (no `av_retime.v` is left in any core);
registered per core `<core>_avscan` (`cores/<core>/sim/run_avscan.sh` = `host/sim/avrgb/run_rq.sh` with the core's copy and desc.toml values; seven written at the integration, the NES's and the C264's by their agents) and the weave benches
`amiga_fbweave` (A500, `tb_fbweave.sv`) and `amiga1200_fbweave` (`sim/fbweave`). `cores/common/av_guard.v` stays: the C128 and the C64SCPU (`c128_avout`, `c64scpu_avout`, `avguard`) read it; `cores/common/av_port.v` is read by every `av_rgb`.
Host files: none changed by this integration beyond what D30's common part and D31 already pinned (`bash tools/host_pin.sh --check`: the host is unchanged, 334 files).

Review findings and what became of them: A1200 (high: the shared `layer2_amiga.v`) and A500 (medium: fork diffs, A1200 coupling) - resolved by the integration above; A500 low (interlace frame-follow rate, `av_v60` synchroniser) - fixed by the agent;
SNES / ZX Next / NES / CPC / C264 / ZX lows (`vmode_sys` unused in layer 2, stale P6 / P7 paragraphs in the `FROM` files, the standard starting as PAL until the first vsync, 60 Hz crop of 24 / 20 rows) - none needs a change; the older P6 / P7 paragraphs of the `FROM` files stay as history, the D30 paragraph is the last in each.
Known and accepted by D30: an NTSC machine in a 31 kHz mode goes out as PAL (the count is lines per vertical sync); the first frame of an Amiga interlace pair holds the previous rows of the field not yet written.
Not run: the full-core benches that boot the machines (`amiga_l2`, `amiga1200_l2`, `tb_cpc`, the ZX Next Verilator sets: none touches the removed ports by grep, the lane runs them), `host/sim/avrgb/run.sh` (the real fetcher, about 55 min; its line is still missing), Vivado, the board.

**Bench lines after the merge** (iverilog through `heavy.sh`, on `t259-d30`, `run_rq.sh` through each core's `run_avscan.sh`):

- **snes** (`sh cores/snes/sim/run_avscan.sh`):
  `PASS std 2 vmode 1: 1811 requests, 9 frames, 0 errors (w 512 h 448 fmt 1, f_rows 224, s60 1)`
  `PASS std 0 vmode 0: 1892 requests, 9 frames, 0 errors (w 512 h 448 fmt 1, f_rows 224, s60 1)`
  `PASS std 1 vmode 0: 1792 requests, 9 frames, 0 errors (w 512 h 448 fmt 1, f_rows 224, s60 0)` `PASS snes_avscan`
- **nes** (`sh cores/nes/sim/run_avscan.sh`):
  `PASS std 2 vmode 1: 1811 requests, 9 frames, 0 errors (w 256 h 224 fmt 1, f_rows 224, s60 1)`
  `PASS std 0 vmode 0: 1892 requests, 9 frames, 0 errors (w 256 h 224 fmt 1, f_rows 224, s60 1)`
  `PASS std 1 vmode 0: 1792 requests, 9 frames, 0 errors (w 256 h 224 fmt 1, f_rows 224, s60 0)` `PASS nes_avscan`
- **zx** (`sh cores/zx/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2260 requests, 9 frames, 0 errors (w 344 h 280 fmt 1, f_rows 280, s60 0)`
  `PASS std 2 vmode 1: 2279 requests, 10 frames, 0 errors (w 344 h 280 fmt 1, f_rows 240, s60 1)` `PASS zx_avscan`
- **zxnext** (`sh cores/zxnext/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2059 requests, 9 frames, 0 errors (w 640 h 512 fmt 1, f_rows 256, s60 0)`
  `PASS std 2 vmode 1: 1814 requests, 9 frames, 0 errors (w 640 h 512 fmt 1, f_rows 224, s60 1)`
  `PASS std 2 vmode 0: 1904 requests, 9 frames, 0 errors (w 640 h 512 fmt 1, f_rows 224, s60 1)` `PASS zxnext_avscan`
- **cpc** (`sh cores/cpc/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2175 requests, 9 frames, 0 errors (w 720 h 540 fmt 1, f_rows 270, s60 0)`
  `PASS std 2 vmode 1: 2127 requests, 10 frames, 0 errors (w 720 h 540 fmt 1, f_rows 224, s60 1)` `PASS cpc_avscan`
- **c264** (`sh cores/c264/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2326 requests, 9 frames, 0 errors (w 384 h 288 fmt 1, f_rows 288, s60 0)`
  `PASS std 2 vmode 1: 1952 requests, 9 frames, 0 errors (w 384 h 288 fmt 1, f_rows 240, s60 1)` `PASS c264_avscan`
- **amiga** (`sh cores/amiga/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2182 requests, 9 frames, 0 errors (w 720 h 540 fmt 1, f_rows 270, s60 0)`
  `PASS std 2 vmode 1: 1816 requests, 9 frames, 0 errors (w 720 h 540 fmt 1, f_rows 224, s60 1)` `PASS amiga_avscan`
- **amiga1200** (`sh cores/amiga1200/sim/run_avscan.sh`):
  `PASS std 1 vmode 0: 2182 requests, 9 frames, 0 errors (w 720 h 540 fmt 2, f_rows 270, s60 0)`
  `PASS std 2 vmode 0: 1906 requests, 9 frames, 0 errors (w 720 h 540 fmt 2, f_rows 224, s60 1)`
  `PASS std 2 vmode 1: 1816 requests, 9 frames, 0 errors (w 720 h 540 fmt 2, f_rows 224, s60 1)` `PASS amiga1200_avscan`
- **neogeo** (`sh cores/neogeo/sim/run_avscan.sh`, `AW=6`, +mhz 59185 / 50000):
  `PASS std 2 vmode 1: 1839 requests, 9 frames, 0 errors (w 320 h 224 fmt 1, f_rows 224, s60 1)`
  `PASS std 0 vmode 0: 1920 requests, 9 frames, 0 errors (w 320 h 224 fmt 1, f_rows 224, s60 1)`
  `PASS std 1 vmode 0: 1792 requests, 9 frames, 0 errors (w 320 h 224 fmt 1, f_rows 224, s60 0)` `PASS neogeo_avscan`
- Weave: `sh cores/amiga/sim/run_fbweave.sh`: `PASS tb_fbweave errors=0`; `sh cores/amiga1200/sim/fbweave/run.sh`: `PASS tb_fbweave: 10 frames (5 doubled / woven complete, 3 first fields without done), field toggles 10, errors=0`, `PASS amiga1200_fbweave`; the merged A1200 full core (real `layer2_amiga.v` + the A1200 `amiga_core.v`): `sh cores/amiga/sim/run_fbwin.sh`: `PASS amiga_fbwin` (two `PASS tb_l2 errors=0`).
- Each `run_rq` also ran its `CORE=` check (no `av_retime` / `av_xclk` / `av_guard` / `*_avout` in `mono/host/top.v`, `build_mono.tcl`, `core.toml`, no `mono/*_avout.v`). The PET (`AW 7`) had no bench of its own although its `mono/host` files changed (final review): `cores/pet/sim/run_avscan.sh` (640 x 400 RGB565,
  1280 bytes a row, 4 buffers from 0x01D00000 step 0x100000) is registered as `pet_avscan`: `PASS std 1 vmode 0 col 0: 1600 requests, 9 frames, 0 errors (w 640 h 400 fmt 1, f_rows 200, s60 0, pal 1 on 2540 lines)`,
  `PASS std 0 vmode 0 col 0: 1691 requests, 9 frames, 0 errors (... s60 1, pal 0 on 2228 lines)`, `PASS pet_avscan`.
- Limit left as it is (final review): `av_rgb.v` counts the words of a line in 8 bits (`n_new`); a format-2 source wider than 1020 pixels would wrap
  and read as fitting. The widest format-2 source is the A1200's 720 pixels.
- `python3 tools/check_large_copies.py`: `large-core copies: ok (14 cores)`; `bash tools/host_pin.sh --check`: `host pin: the host is unchanged (334 files)`; `sh cores/amiga1200/tools/check_wrapper_fork.sh`: 11 x ok; `python3 ci/test_orchestrate.py`: ok; `python3 tools/check_sims_reads.py`: rc 0; `python3 tools/contract_ports.py --check`: every core matches (247 ports; the D30 cores 1 extra, the A500 and the NES 2; the A1200 is not in the checker); `tools/check_d24.py`: only its ledger exceptions; `python3 tools/check_todo.py`: ok.

### D32 build (2026-12-01, on t259-d30)

The A/V colour system is a setting of its own, independent of the rate (D32). Register `0x4F0A` b6:5 (0 Auto, 1 NTSC, 2 PAL, 3 as 0); b4 stays the C128's / C64SCPU's menu bit and is dropped by every other copy. Status `0x4F06` bit 5 = "the colour setting is present" (set by `host/mode_req.v` and the ten copies below; the C128's and the C64SCPU's `mode_req.v` keep it 0 and ignore b6:5): the apps decide by that flag, no core name.

- **Gateware.** `host/av_rgb.v`: input `r_col` (:38), crosses with `r_std` / `r_mode` as `mo1 <= {r_col, r_std, r_mode}` (:71), `col = mo2[5:4]` (:95), `av_port .v60(col == 1 || (col != 2 && (s60 || vmode == 3)))` (:243): Auto is the old expression, NTSC 1, PAL 0; sync, raster and window do not read it. PORT 0 (`x_v60`) does not apply it: only the C128 and the C64SCPU use PORT 0, their `hdmi_out.v` ties `r_col` to 0. `host/mode_req.v`: `av_reg` 7 bit (`{wdata[6:5], 0, wdata[3:0]}`), output `av_col` (:39, :53), status bit 5, read of 0x4F0A `{0, av_reg}`; `host/hdmi_out.v`: `av_col` to `mreq` and `avr` (:126, :131, :233). Renewed in the same way: `cores/{amiga,amiga1200,c264,cpc,neogeo,nes,pet,snes,zx,zxnext}/mono/host/{av_rgb,mode_req,hdmi_out}.v`; `cores/{c128,c64scpu}/mono/host/{av_rgb,hdmi_out}.v` (r_col 0); each `FROM` has a paragraph. `cores/common/av_port.v`: only the two comments on `v60` (they said the System Mode names the colour system). The DFX cores apple2 / atari800 / vc20 take it from the host's files. `python3 tools/check_large_copies.py`: `large-core copies: ok (14 cores)`; `bash tools/host_pin.sh --update`, then `--check`: `host pin: the host is unchanged (334 files)` (host change approved by Alex, D28-D32).
- **Bench S18.** `host/sim/avrgb/tb_avrgb_rq.v`: plusarg `+col=0|1|2` drives `r_col`; at every line start (after the game's set is on) `g_port.port.pal` must be NTSC for col 1, PAL for col 2 and for col 0 the old rule (`s60 || vmode == 3`); fewer than 100 checked lines is a fail. `run_rq.sh` takes `CASES="std:vmode[:col]"`, the default list has the five old cases and five colour cases. `tb_avrgb.v` and `tb_modepath.v` follow the ports (modepath: bit 5 of the status, the 7 bit register, a write of 0x46 / 0x36 reads back as written, b4 dropped). Lines, iverilog through `heavy.sh`, Apple IIe set (560 x 384):
  - **Against the unchanged file** (`git show HEAD:host/av_rgb.v` with an unused `r_col` port added, so the bench compiles): `PASS std 1 vmode 0 col 0 ... pal 1`, `PASS std 2 vmode 1 col 0`, `FAIL colour system: av_port pal 1, expected 0 (col 1, s60 0, vm 0)` ... `FAIL std 1 vmode 0 col 1: ... 3078 errors`, `PASS std 1 vmode 0 col 2`, `PASS std 2 vmode 1 col 1`, `FAIL colour system: av_port pal 0, expected 1 (col 2, s60 1, vm 1)` ... `FAIL std 2 vmode 1 col 2: ... 3024 errors`, `FAIL run_rq`.
  - **After:** `PASS std 1 vmode 0 col 0: 1920 requests, 10 frames, 0 errors (... s60 0, pal 1 on 3078 lines)`, `col 1 ... pal 0`, `col 2 ... pal 1`; `PASS std 2 vmode 1 col 0: 2206 requests, 12 frames ... s60 1, pal 0 on 3024 lines`, `col 1 ... pal 0`, `col 2 ... pal 1`; `PASS std 0 vmode 3 col 0 ... pal 0` (NTSC-50, Auto = NTSC), `col 2 ... pal 1`; `PASS run_rq`. (`pal` is av_port's flag: 1 = PAL.) The host bench `host/sim/modepath/run.sh`: `PASS modepath (fb and C64-type paths, i2c bytes of 9 + 2 rows, status register)`.
  - **Nothing else moved:** `sh cores/snes/sim/run_avscan.sh`: `PASS std 2 vmode 1 col 0: 1811 requests, 9 frames, 0 errors`, `std 0 vmode 0: 1892`, `std 1 vmode 0: 1792`, `PASS snes_avscan` (the D30 numbers); `sh cores/amiga1200/sim/run_avscan.sh`: `2182`, `1906`, `1816` requests, `PASS amiga1200_avscan` (the D30 numbers).
- **Core app** (generic, no per-core C, `check_d24.py` clean). `app/video/videomode.{h,cc}`: `GW_F_AVCOL` (0x20), `video_gw_has_av_colour`, `video_gw_set_av_colour_io` (keeps mode, menu bit and layer bit; 3 and -1 refused), `video_gateware_av_colour`, `video_set_av_colour_gateware`; `av_byte()` carries `col << 5`. `coreapp/src/picture.{h,cc}`: `PictureEnv::av_col` (from the status flag), the row after Analog (`AVCOL_KEY` "A/V colour" in `desc.h`, op `avcolour.apply`, values Auto / NTSC / PAL, default Auto, from `coreapp/base_ui.toml`; `base_ui.inc`, `base_rows.inc` regenerated), `avcol_apply`, written in `picture_start` with Analog; key and op refused for a core (`desc_check.cc`, `tools/descrec.py`); golden `cores/amiga1200/app/tests/golden/ops_amiga1200.txt` and `app/sdkpkg/api.md` follow. Stored per core like Analog (the settings store). No row where the flag is 0 (C128, C64SCPU).
- **Host app.** `bootcfg`: `vid_avcol`, the fourth field of `video=` (written only when not Auto, then the A/V field too); `hostvideo`: `gw_av_write(mode, std, col)`, `hv_av_apply(mode, col)`, the board writes b6:5 only when status bit 5 is set; `host_core*`: `hc_avcol_set`, kind `SK_AVCOL` (row "A/V colour" after "Analogue out", key RIGHT / LEFT, web `field_set` auto / ntsc / pal), `hostdecl.cc` fields and item; `tests/hostapp/render/golden/hostrows.txt` and the manual (8.1.8, 11.1.8) follow. The row is always shown (the host's gateware is the pinned host).
- **Units** (once, unit and happy path): `CA_GROUP=shared CA_UNITS="gwstatus picture descrec descsec desctoml" tests/coreapp/run.sh`: `test_picture: 306 checks, 0 failed` and `gwstatus: 127 checks, 0 failed` were the counts of the first run, which already held the new cases `av_colour` / D32 block (rc 0). Host app: `test_bootcfg: all ok`, `test_hostcore: 901 passed, 0 failed`, `hostvideo: 88 checks, 0 failed`. Render benches run once: `coreapp render (shared): 11063 checks, 0 failed` (new case `avcol_menu`: row after Analog, Auto / NTSC / PAL, writes 0 / 1 / 2, written at the start); host `tests/hostapp/render/run.sh` rc 0 after the expected settings strings, the key counts and `sel=8` of its Cores and ROMs cases followed the new row (`golden/hostrows.txt` has the line).
- **Not done / open.** Vivado and the pipeline (S16), the board proof on the 1702 (S18 board step: CPC, C264, A1200 in colour with NTSC), the ux-review pictures of the two new rows. Nothing was built for RISC-V.

### D30 build: the host did not route, and why (2026-12-01, evening)

- Runs of t259-d30: 46733746883 (`33ba2868`) and 46740988270 (`37e7c8ad`) were both ended by a red `Lint (tree)` (T239.5 D25): first the T234
  check (the A1200's `mode_req.v` had drifted from the A500's in its header comment; the two must be byte-identical), then D9-7 of
  `ci/test_plan.sh` (the `*_avscan` benches of the large cores declared `host/sim/avrgb`, a live `host/` path). The builder did not stop the
  host job of the first run when GitHub cancelled it; it was stopped by hand after an hour (Alex: "der Host muss IMMER bauen").
- The host of `33ba2868` did not route: post-place WNS -0.087 (the green D29 + D31 host of `0f727ae4`, run 46693529071: +0.121), then in
  rip-up the overlaps climbed back from 952 to 18909 at WNS -1.785. pb_l1 Slice LUTs 14247 (81.88 %) against 14169 (81.43 %) green
  (`utilization_pb_l1_opt.rpt`), the host top +78 LUT; per module (`utilization_hier_synth.rpt`): `hout/avr` 705 -> 759, of it `av_port`
  318 -> 383, `mreq` and `ovl` unchanged.
- Cause: D30's common part made `host/av_rgb.v` carry the A1200's format-2 path (the 32-bit lane muxes `da` / `db` and `wa8` / `wb8` in
  front of `av_port`) and made the line RAMs `2 << AW` deep with AW 8 by default (twice the old depth). Only the A1200 needs either: every
  game's format-1 line is at most 720 pixels = 90 words, the host menu's 960 pixels = 120 words (A500, CPC 720; ZX Next, PET 640; SNES 512; ZX 344 = 43 words; C264 384; NES 256; Neo Geo
  320; the host's Apple IIe 560 = 70 words), so the old 128 words (AW 7) hold them all; the A1200 is format 2, 720 pixels = 180 words.
- Fix: `av_rgb.v` parameter `FMT2` (default 0: `fmt2_c` is constant 0 and the format-2 muxes fold away) and `AW` default 7 (the line RAMs of
  before D30, `a_wok` = the old `!wa[7]` gate); only `cores/amiga1200/mono/host/hdmi_out.v` instantiates `#(.AW(8), .FMT2(1))`; the A500 drops
  its `.AW(8)`. The bench (`tb_avrgb_rq.v`, `run_rq.sh`) takes `FMT2` and the same default AW 7; the A1200 bench runs `AW=8 FMT2=1`.
  `cores/zx/mono/host/FROM` said 344 px = 172 words; it is 43.
- Evidence before the push (yosys `synth_xilinx -flatten`, av_rgb with av_port): green `0f727ae4` LUT 1074 FF 847; failing `33ba2868` LUT 1326
  FF 856; fixed with the host's defaults LUT 1065 FF 853 (the 6 FF are D32's two colour bits through `mo1` / `mo2`); the A1200's
  configuration LUT 1347. `pix_layer.v` LUT 2542 -> 2523 (the 9-bit `a_wa` costs nothing), `mode_req` 45 -> 45 LUT in Vivado.
- The D9-7 rule allows `host/sim/avrgb/run_rq.sh` beside `host/sim/hdmi_timing` and `host/sim/modepath` (a host bench script run on a core's
  own copy); the avscan benches declare only `run_rq.sh` and `tb_avrgb_rq.v` of that directory.
- Review of the fix (core by core from the code: desc.toml [video] w, `coreapp/src/video.cc:43`, `video.h:135` bpp 4 = format 2 only on the
  A1200): every core fits AW 7 except the Neo Geo's AW 6 (64 words): the host menu, 960 x 540 = 120 words, was refused by `n_fits` and the A/V
  port black while the menu was up (since D30 `0d0233853`). The Neo Geo takes AW 7 (its line RAMs are distributed, about 600 LUT more than AW 6,
  still under its last green build); `tb_avrgb_rq.v` now fails when the menu phase gets no request, so a core whose AW cannot hold the menu
  is red in its own avscan bench.
- Before the push, on the final tree (2026-12-01 night): every lint leg of the run locally (`bash ci/lint.sh tree`, `host`, `core:<id>` for the
  20 lanes: rc 0 each), `bash ci/test_plan.sh` (`plan test ok`), `tools/dev.sh test` (`apptests ok (tier fast)`) and `tools/dev.sh riscv` (ok);
  the benches through `heavy.sh`: `run_rq.sh` (host, 10 cases) `PASS run_rq`; `amiga`, `amiga1200` (AW 8, FMT2 1), `c264`, `cpc`, `neogeo`
  (AW 7), `nes`, `pet`, `snes`, `zx`, `zxnext` `_avscan` all `PASS`, each with the menu phase requested; `PASS tb_fbweave errors=0`;
  `PASS modepath`. The control: the Neo Geo copy at AW 6 gives `FAIL the host menu (960 x 540) is not shown: no request (f_en 0, AW 6)`.
- Alex the same evening: "KEINE nightlies bis auf weiteres" (`nightly.yml` disabled on GitHub, re-enabled only on his word).

### Run 46762584127 (`ff59198d`, 2026-12-01 night): green, S16

- The whole run is green (22:43 to 00:55 UTC): 21 lint legs, apptests, the SDK and host-menu lanes, the 18 core lanes, the cor of
  `ddt_mandel`, 19 bitstream jobs. A watcher line "RED 00:48" was a 502 of GitHub's API, not a job.
- Host: routed, `Post Routing Timing Summary | WNS=0.065 | TNS=0.000 | WHS=0.050`; `=== T79 pb_l1 | Slice LUTs ... 14174 ... 17400 | 81.46`
  (green `0f727ae4`: 14169, 81.43 %; failing `33ba2868`: 14247, 81.88 %). The HDPR-72 DRC after the route is the grey-box partial's known
  error (fpga-gateware skill §5); the job is green.
- D31, printed by `trx_mtim_static`: `=== T259 D31: 164 static mode registers of hout/mtim` for the host, C128, C264, CPC, diag, Neo Geo,
  NES, PET, SNES, ZX, ZX Next; 175 for the A500 and the A1200 (`vs0m1` / `vs1m1`); 116 for the C64SCPU (it declares `htot_m1` /
  `vtot_m1` differently); `ddt_mandel` calls no `trx_mtim_static` (`cores/ddt_mandel/mono/build_mono.tcl:71`, constant MODE 2).
- S16, every large core of this run (`utilization.rpt`, Slice LUTs / Slice Registers / Block RAM Tile, post-route WNS in ns), against the newest
  earlier build in the builder's work directories that routed with WNS >= 0:

  | core | now | before (run, commit) |
  |---|---|---|
  | amiga | 25148 / 28348 / 51, +0.006 | 25196 / 28354 / 51, +0.115 (46733746883, `33ba2868`) |
  | amiga1200 | 26199 / 27520 / 51, +0.048 | 26199 / 27520 / 51, +0.048 (46740988270, `37e7c8ad`) |
  | c128 | 26101 / 26607 / 73, +0.065 | 26145 / 26630 / 73, +0.071 (46726094495, `adee3d63`) |
  | c264 | 17348 / 20227 / 68.5, +0.282 | 17644 / 20256 / 68.5, +0.222 (46693529071, `0f727ae4`) |
  | c64scpu | 24312 / 24574 / 70, +0.097 | 24320 / 24558 / 70, +0.027 (46668041090, `4c1e03ba`) |
  | cpc | 19794 / 22308 / 72, +0.133 | 19900 / 22415 / 72, +0.061 (46668041090) |
  | diag | 15937 / 18889 / 23.5, +0.119 | 15974 / 18900 / 23.5, +0.094 (46705130428, `f8314da4`) |
  | neogeo | 25679 / 25303 / 75, +0.081 | 27081 / 25754 / 75, +0.015 (46668041090) |
  | nes | 20500 / 20958 / 33.5, +0.110 | none left in the work directories |
  | pet | 26058 / 24803 / 73, +0.042 | 26051 / 24793 / 73, +0.136 (46668041090) |
  | snes | 24528 / 22931 / 75, +0.261 | 25861 / 23384 / 75, +0.134 (46668041090) |
  | zx | 16692 / 20227 / 67.5, +0.153 | none left in the work directories |
  | zxnext | 23165 / 24244 / 55.5, +0.322 | 23541 / 24690 / 62, +0.099 (46668041090) |

  The small cores (apple2, atari800, ddt_novic, vc20, null) route against the host with WNS +0.075. The A500's +0.006 is the smallest
  margin of the run; it meets timing.
- The Neo Geo routes with AW 7 (S16 met for it). D26 (no A/V on the Neo Geo) stays until S17 shows its picture on a board; lifting the note
  is Alex's decision.
- Open: S17 and the D32 board part of S18 (Rick, the 1702; Alex, the Sony), the Apple IIe A/V foot.

### Board 2026-12-03: lines of an older frame in the Amiga picture (frame-buffer hand-over; on branch fix-amiga-fb)
- Alex (translated): "Amiga regression through the buffer in my opinion ... these are lots of 'lines' ... unacceptable. You only see it on a moving picture. Buffer not big enough?"; "even moving the mouse on the Workbench makes the line losses" (PAL laced; the laced weave itself looks right); in 0.2.1 the picture was stable.
- Measured in the HDMI capture (State of the Art, 1080p50): the stale lines are 4 px thick = one doubled source line, so the picture is on the non-lace path, not the weave (a woven row is 2 px); they span the whole width and show only where the dancer differs from the older frame; the same buffer shown twice in a row differs by a few lines between the two captures (a buffer that changes while it is on screen).
- Read from the code (not the weave, not the buffer count): amiga_fb.v's non-lace path is unchanged by D30; `pick()` in amiga_regs.v (identical in v0.2.1, the diff of the file since v0.2.1 is only the generated register names) falls back to the newest complete buffer when shown, committed and latest are three different buffers (the application's commit lags the host's flip). The writer then rewrites `latest`, and the application commits `latest` one poll later: the host shows a buffer the writer has open.
- Bench `cores/amiga/sim/tb_fbsel.sv` (`run_fbsel.sh`, ci/sims.txt `amiga_fbsel`): the real amiga_regs (A500 and A1200), a writer model, the host's flip at a phase of the frame, the application's poll (seq, latest, PX_BACK) at a period; 49 configurations. Before the fix: shown buffer open for writing in 2 configurations (5097 and 16485 clocks), a commit of the open buffer in 20 of 49 (v0.2.1's file gives the identical numbers: the defect is latent there; what the 0.3.x work changed is the phase between the host's flip, the writer and the application's poll). After: 49 of 49 clean on both Amiga copies. The 'before' numbers were measured by hand on the old file; the bench carries no negative control (CLAUDE.md: mutants only for flash and persistence; the first push went red on `tools/check_controls.py`).
- Fix (amiga_regs.v of both Amigas): `wr_open` from the start event to the done event; a PX_BACK commit of `writing` while `wr_open` is refused; `latest_valid` drops while the writer works in the newest buffer, so the application's poll does not offer it.
- B, the writer (coordinator decision 2026-12-03: both are fixed in one push, no board read first). `amiga_fb.v` kept two line-buffer halves and edge-detected the hand-over toggle only while the ui side was idle: a line handed over while it was still writing the previous one was missed AND acknowledged, the row kept the older buffer's content, `overruns` counted a fraction of the losses. Since D30 the A/V scan-out is a permanent DDR2 requester in the pix_layer fetcher, next to the Amiga's c_ port, the drive and `v_urgent` in front of the writer (mig_arb, host/ddr2_port.v), so a stall of the writer is what the 0.3.x change made more likely.
- Bench `cores/amiga/sim/tb_fbstall.sv` (`run_fbstall.sh`, `amiga_fbstall`): the real amiga_fb of the A500 and of the A1200 (-DA1200), real window geometry, ui_clk 3 ns against sys_clk 10 ns, a_ready held low in bursts. Before (the A500 writer of the commit before the fix, measured by hand, not kept as a control): a stall of two line times loses lines, 2 to 4 rows missing in the non-lace and the laced case, `overruns` counts 1 or 2 and in the six-line stall 3 where 6 lines (12 rows) are missing: the loss is partly silent. After: a stall of two line times (two phases, non-lace) and of two line times in each laced field loses nothing (rows missing 0, written twice 0, wrong 0, overruns 0, one done per frame); a stall of six lines loses 4 lines = 8 rows and `overruns` is 4: every loss counted, no row written twice, no wrong row. Both Amiga copies. Both benches are owned by the amiga lane (ci/sims.lane).
- Fix B (amiga_fb.v of both Amigas): a queue of four line slots (A500 2 RAMB36 instead of 1; A1200 twice its line buffer); the ui side counts every toggle of the hand-over in any state (`pend`) and writes the slots in order; the acknowledgement is one toggle per written line and the writer counts them (`sent`, `done_c`); three lines may wait, a fourth is lost and counted. `quiet` and the frame done event wait for `sent == done_c`. The depth rides out a stall of about two line times (about 128 us); a longer one is a real loss and is counted.
- NOT proven which of A and B is the board's cause (Alex's lines, mouse move on the laced Workbench); both are fixed, the board test decides. Not checked: the other D30 cores (only the Amigas share pick() and this writer), the board, Vivado timing and area of the larger line RAM.
- Board 2026-12-04 (Alex), A1200 `amiga1200.cor` 536095fe (4b8fed81), HDMI: "Bild Perfect in der Demo! Workbench ist auch ok mMn. Also done.
  Ab nach Integration" ("picture perfect in the demo; the Workbench is fine too, I think; so done, off to integration"): State of the Art and
  the laced Workbench with a moving pointer show no stale lines. Which of A and B was the cause stays open (both are in the build).

### 2026-12-05: tester pass of the host menu on the 1702 (F1, F2)
Rick (Commodore 1702, package `43c44afd`, host System = NTSC 60 Hz): F1 the host menu on S-Video / composite with A/V colour Auto is black and white and flickers like 50 Hz (colour NTSC gives colour, PAL gives B&W); F2 at HDMI 720p and 1080p the menu loses its top status line and bottom key line, at 576p / 480p it fits.
- **Cause of F1 (code).** `coreapp/src/hostvideo.cc` (before) wrote `gw_av_write(mode, 0, col)`: std 0 = "the core's raster as measured". `host/av_rgb.v:91-99` measures `py_max` from `pix_y` and takes `s60 = py_max < 288` (line 99). In the host `pix_y` is the null core's `cores/null/layer2_null.v:286-298`: 504 dots x 312 lines, fixed, whatever the System Mode (`top.v:1450` hands it to `hdmi_out`). So `py_max` = 311, `s60` = 0: 312 lines / 50 Hz, and Auto colour = PAL (`av_rgb.v:246`) on a 60 Hz host. The register keeps its value (`mode_req.v:49-53`), only `hostvideo` wrote it, always with std 0. Every core app writes the register through `video_gw_set_av_io` (`app/video/videomode.cc`: `av_byte()` has no std bits, so std 0) from `picture.cc:783/787`; a core whose descriptor has no Analog item writes nothing, so the host's std must be reset by the host itself.
- **F2 (read, not measured).** The A/V source is the pixel layer's buffer (`pix_layer.v:174`, `hdmi_out.v:240`): the canvas of `trx_canvas_for` = 960 x 540 at 720p and 1080p (factor 1 / 2 on HDMI, the buffer is 540 lines in both), 720 x 540 at 576p, 640 x 480 at 480p. With `s60` = 0 (F1) `av_rgb.v:144-154` shows 540 lines as 270 rows 1:1 in the 288-line window (9 black lines each side) at every HDMI row; 480 lines as 240 rows. With the fix at 60 Hz `s60` = 1, ACT = 240, FIT = 224: 540 lines (two into one = 270) are fitted into 224 rows (D23), 8 lines margin each side, so the whole canvas is on the picture; 480p: 240 -> 224 likewise. So at 60 Hz F2 follows from F1 (the 1702 was fed a 312-line raster at 60 Hz; D23's fit was never active in the host). At 50 Hz (host PAL-50) the raster is unchanged by the fix: 270 rows in 288, as D17 measured on the Sony (nothing cut); the code gives the same vertical geometry at 720p / 1080p / 576p (the three canvases are all 540 lines), so it does not explain why Rick sees 576p fit and 720p not at 50 Hz. NOT resolved: a 1702 at 50 Hz may overscan more than the Sony; if the board shows 270 rows cut there, the proposed gateware change is FIT = 240 instead of 272 at 50 Hz (`av_rgb.v:144`, every core's copy: rebuilds every core), not built.
- **Fix (app only).** `coreapp/src/hostvideo.cc`: `av_std()` = rate of `st.sys` once `st.hdmi >= 0`, else 0; `av_write()` after every applied mode (`apply()`), `hv_av_apply` keeps mode/colour and writes the current std; `hv_av_core()` (new, `hostvideo.h`) sets std 0 and is called in `host/app/lib/host_core.cc` right before both `before_jump` calls (gateware swap and legacy), after the last abort point. Return to the host: the host app starts again, `hv_init` clears the flag.
- **Proof.** `tests/hostapp/run_hostvideo.sh`: `hostvideo: 94 checks, 0 failed` (new: no picture -> std 0; 60 Hz screen -> NTSC-60 -> std 2, a later `hv_av_apply(2,1)` keeps std 2; `hv_av_core` -> std 0 with mode and colour kept; 50 Hz screen -> std 1 and a user change to 720p keeps 1). `test_hostcore` (the start sequence, stubbed): `917 passed, 0 failed`, with `hv_av_core` called once per core start. Bench `host/sim/avrgb/run_rq.sh` (host copy, host menu phase 960 x 540, unchanged gateware, `CASES="0:1 2:1 1:0 2:1:0"`, the bench's pix_y is the host's 312-line raster): `menu: std 0 vmode 1: f_rows 270 f_two 1, s60 0` (F1: NTSC clock, std 0 -> 50 Hz raster, 270 rows) against `menu: std 2 vmode 1: f_rows 224 f_two 1, s60 1` (the fix's std 2: 60 Hz, D23 fit, all 540 lines in 224 rows) and `menu: std 1 vmode 0: f_rows 270, s60 0, pal 1`; `PASS std 0 vmode 1`, `PASS std 2 vmode 1`, `PASS std 1 vmode 0`, `PASS run_rq`. (The bench writes r_std itself; it shows what each std does to the menu, the C++ tests show which std the app writes.)
- Not checked: the board (Rick's 1702: colour at Auto on a 60 Hz host, the menu at 720p / 1080p / 576p / 480p at 60 Hz and 50 Hz), no ue2emu picture (the A/V raster is not in the emulator), no RISC-V build.
- **F3 (Rick, same pass; part of D33's pass): the host Picture page says "The screen did not name its modes" with a working HDMI monitor, the NES core app on the same monitor lists 3 modes.** Cause: `host/app/lib/host_core_ui.cc:414` set `pm->no_edid = !hs->have_edid || hs->mask == EDID_LIST_NONE`; `EDID_LIST_NONE` (0x01C7, `app/video/edid.h:14`) is also the mask of a valid EDID that names exactly the six television rows, so it read as "no EDID". The core app decides by the parse (`coreapp/src/picture.cc:200-201`, `no_edid = !(len > 0 && edid_parse)`). Fix (app only): `read_screen()` in `hostvideo.cc` sets `have_edid` from the parse result (read, 128 bytes or more, parses), and `pm_fill` uses `!have_edid` only. The only other reader of `have_edid` is a log line; no other host-side reader of `mask == EDID_LIST_NONE`. Test: `run_hostvideo.sh` -> `hostvideo: 97 checks, 0 failed`, new checks: an EDID naming only the six TV rows (mask == EDID_LIST_NONE) -> `have_edid` true (no_edid false); no EDID -> false; corrupt EDID (no header) -> false. Not checked: the board / the Picture page text itself (pm_fill is not covered by a unit; it is one expression on `have_edid`).

### 2026-12-05: Rick's NES pass (F4, F5) and the sweep of the D30 cores
Source: Rick's pass log (1702 TV + HDMI monitor, package 43c44afd, OldMan2525/Clawde-IG11-analog-NTSC-CoCom `reports/pass-log.md`).
- **F4.** NES, Console type NTSC: the Picture page says "The rate follows the System Mode: PAL 50 Hz" and lists 50.1 Hz modes only. Cause (read in the code): `op_system` of `cores/nes/app/lib/nes.cc` only wrote `NES_SYSTEM`; the C128 (`c128.cc` `op_set_sysmode`) and the SuperCPU (`c64scpu.cc`) also call `picture_set_system`. So the HDMI kept the host's System Mode (PAL 50) while the PPU ran 60.1 Hz.
- **F5.** NES after core load, before a cartridge: the A/V menu is black and white on the NTSC set. Cause: `cores/nes/mono/host/top.v` took `av_v60` only from a measured PPU vertical sync (reset 0 = 50 Hz); with no cartridge the PPU sits in reset, no sync ever comes, so the scan-out was the 312-line raster and, with A/V colour Auto, PAL colour.
- **D34 (coordinator, 2026-12-05; Alex may reverse).** (The host std fix on `t259-host-std` may take D33; this one takes D34 so the two cannot collide.) (1) A core's system / region / rate setting calls `picture_set_system` where it writes the machine's rate; the op is run by every settings apply of a start, a reset and a loaded config, so the stored value sets the System Mode at core load too. (2) The A/V standard of a core whose machine can sit in reset is the machine's configured rate until the machine has shown one full frame since that register last changed; then the measurement stays in charge as before (`av_rate.v` (its output is one flop of its clock), in `cores/nes/mono/host` only, not in the shared common folder (a file there moves the key of every large core); NES only, the SNES gateware part is withdrawn, see below: the first sync after a change only arms, because the line counter began inside that frame; the second hands over).
- **Change.** NES: `op_system` sets NTSC 60, PAL 50, Dendy 50 (Dendy is 312 lines, `ppu.sv` `pal_or_dendy`); gateware `av_cfg60` (Console type = NTSC) leaves layer 2 as `layer2_extra`, `top.v` feeds `av_rate`. SNES: `write_system` (the region, from the cartridge header under Auto) sets the System Mode (app only). The SNES gateware part (`snes_core.v` feeding `av_rate` with the region bit, a copy of `av_rate.v` in `cores/snes/mono/host`) is WITHDRAWN: its Vivado run missed timing (WNS -0.790 ns, builder run 7151, last green snes +0.234 ns; the worst paths, `ult/i_cpu` dcache tag from the gprf RAM and `l2/snes/pad/sh2_reg` -> `p65c816`, are outside the change, placement variance in a dense design). The SNES A/V before a cartridge stays as before: measured, 50 Hz until the first vsync; `snes_core.v` and `snes/mono/build_mono.tcl` are byte-identical to integration, so the snes bitstream key is the cached one. Neo Geo: left, nothing changed (Alex, 2026-12-04, translated: "Ignore the NeoGeo ... I do not want to waste time fixing this now"; D26 stands). PET: "Picture rate" is now an op (`pet.set_hz`: register and System Mode); the gateware takes the register directly, no measure.
- **Sweep table** (a: the setting calls `picture_set_system` where the machine's rate changes; b: the A/V rate is the configured rate until the first measured vsync while the machine's video can be held in reset):

| Core | Rate setting | (a) before | (b) before | After this branch |
|---|---|---|---|---|
| nes | Console type NTSC / PAL / Dendy | no | no (0 = 50 Hz) | (a) fixed, (b) fixed |
| snes | Video standard Auto / NTSC / PAL | no | no (0 = 50 Hz, no cartridge = PPU in reset) | (a) fixed (app); (b) left: the gateware part was withdrawn (timing, see D34 Change) |
| neogeo | Video mode NTSC / PAL | no | no (0 = 50 Hz, no BIOS / cartridge) | left, per Alex 2026-12-04 (D26 stands); (a) would need an op or a descriptor field for the System Mode (the setting is a bit of the shared `neo_machine.system` byte), (b) `av_rate` in `neo_top.v` |
| pet | Picture rate 60 / 50 Hz | no | n/a (`av_v60 = ~hz50` is the register itself) | (a) fixed |
| amiga, amiga1200 | none (Chipset, Chip RAM, RTC; the NTSC bit of `chipset_config` is not set by the app) | n/a | measured, 0 = 50 Hz = the machine's PAL | not the same cause; left |
| c264, cpc, zx | none (Model only; PAL machines) | n/a | measured, 0 = 50 Hz = the machine's rate | not the same cause; left |
| zxnext | "Frame lock to 50 Hz" (the Next's own LOCK register; its software picks 50 / 60 Hz) | unclear | measured, 0 = 50 Hz | NOT fixed: whether the register is the rate or only a lock needs a decision; listed |

- **Proof** (iverilog, once, `nice -n 15`; the board is not checked): `sh cores/nes/sim/run_rate.sh` (new bench `avrgb_rate` of `av_rate`, owned by large:nes): `ok reset, Console NTSC: 60`, `ok reset, Console PAL: 50`, `ok first sync (partial frame) arms only: 60`, `ok second sync measured 312 lines: 50`, `ok register changed to PAL: configured 50 until a frame is measured`, `PASS av_rate`. The per-core A/V benches `run_avscan.sh` (`PASS nes_avscan`; std 2 / 60 Hz and std 1 / 50 Hz cases PASS) check the scan-out at the two standards and that no machine-raster path is back; they do not contain `top.v`'s counter, so the pre-vsync value is proven in `av_rate`'s bench and by reading the instances. App: `nes_pictfollow` `s13_console` (op to System Mode for NTSC, PAL, Dendy; the stored value through `regset_apply(all)`), `nes` group (25 tests + 2 controls), `pet` group (8 units), `snes` group (11 units + 13 controls).
- **Needs a Vivado run:** nes only (gateware changed; it reads its own `mono/host/av_rate.v` in `build_mono.tcl`; NES routed green). SNES: none (gateware part withdrawn), Neo Geo and every other core: none.
- **Not checked:** any board (Rick's 1702 and HDMI); SNES Video standard = Auto with no cartridge loaded does NOT call `picture_set_system` (coordinator decision: a PAL user would otherwise be re-synced to NTSC 60 and again at the PAL cartridge's load); under Auto the System Mode is set when a program loads, from the cartridge's region (a PAL cartridge switches the HDMI to 50 Hz then), and an explicit NTSC / PAL calls it at once; unit checks in `test_snes.cc` (Auto + nothing loaded: no request; Auto + PAL / NTSC cartridge: PAL 50 / NTSC 60; explicit PAL / NTSC at once). Known, pre-existing: after a machine reset with no change of the rate register the measurement of the frame before the reset still stands for one frame (one wrong frame; `av_rate` re-arms only on a register change); the first-frame handover timing in a real build.

### 2026-12-05: A1200 lines lost under load (D35)
- Board (Alex, HDMI capture `2026-12-05 15-00-12.mp4`, 1080p50, Spaceballs at 2:36-2:42): single grid lines black or half black at a
  new height each time. Measured in the capture: the defect rows (776-779 of frame 213, 840-843 of frame 181) match the same rows three
  to four frames earlier best (mean difference 8-10 against 13-50 for any other frame or row): a lost line, not an HDMI underrun
  (`pix_layer.v` would show the picture below across the whole width).
- Regression of D30 (`0d0233853`, `75474bd55`): the 2026-12-03 queue (`c09322d4c`, `cf42f73c5`) is intact; it covers stalls of about
  two line times, not a lasting deficit.
- Bench `cores/amiga1200/sim/fbload/tb_fbload.sv` (`run.sh LOAD AV LINES FAIL_ON_LOSS`; the real `cal_seq` + `ddr2_lean` + DRAM model,
  `mig_arb`, `amiga_mem`/`amiga_ce`, `amiga_eport`/`amiga_fb`, `pix_layer` 1080p50 Fit 720 x 540, `av_rgb` RGB; LOAD = synthetic chip-bus
  load per 7 MHz cycle, 2 = 25 % blitter writes plus reads, 3 = 45 % writes; one Amiga frame, about 12 min; in `ci/sims_excluded.txt`):

  | Run | Lost lines | Queue max (of 3) | Writer clk/line mean / max |
  |---|---|---|---|
  | LOAD 2, A/V on | 0 | 2 | 4,142 / 5,859 |
  | LOAD 3, A/V on | 7 | 3 | 5,448 / 7,849 |
  | LOAD 3, A/V off | 0 | 1 | 3,417 / 4,162 |
  | LOAD 3, A/V on, streaming experiment (`exp/`) | 0 | 1 | 1,962 / 3,825 |

  Every run: HDMI underruns 0, A/V late lines 0, 97,200 words a frame checked, 0 bad, DRAM model timing errors 0.
- Built (D35): `cores/amiga1200/rtl/amiga_fb.v` (ui side: line buffer read pipeline into a 4-word FIFO, a word leaves per granted clock, line acknowledged when its
  last word is taken) and the new `amiga_eport.v` (client A straight through, client B as before), both with their `.diff` (`tools/check_wrapper_fork.sh` ok);
  `core_sources.tcl` and `app/rtl_check_sources.tcl` read the A1200's own eport; `run_sdc.sh a1200` and `run_l2.sh` use it too; `exp/` deleted. Product files,
  `run.sh 3 1 285 1`: lost 0, queue max 1 of 3, writer 1,962 / 3,825 ui clk a line, HDMI underruns 0, A/V late 0 of 270, words 97,200 bad 0, DRAM errors 0, PASS;
  `run.sh 2 1 285 1`: lost 0, writer 1,592 / 2,658, underruns 0, late 0, bad 0, PASS. `run_fbstall.sh`, `run_fbsel.sh` (49 of 49 each), `run_sdc.sh all`: PASS.
  Vivado A1200 (routed, timing) and the board run are the coordinator's.
- Not checked: the real chip and CPU load of Spaceballs (LOAD 2 and 3 are synthetic), TG68K fast-RAM writes, RISC-V DDR2 traffic, interlaced
  screens, the A500; the dark sliver at x 1644-1646 of frame 213 (whole-line losses cannot make it; content or the encoder's edge, open).
- Vivado, branch run 47547451241 (`535cf93e`): `amiga1200_mono.timing.rpt: WNS 0.218 ns, TNS 0.000 ns, WHS 0.051 ns` / `All user specified
  timing constraints are met.`; `amiga1200_mono.utilization.rpt: | Slice LUTs | 26364 | 0 | 0 | 32600 | 80.87 |`. The `.cor` of that run
  (`0.4.0-dev+535cf93e`, sha256 `ca656e71...`) is on the board as `/SD/cores/amiga1200_d35.cor` for the board check; PR #250.
- Board, 2026-12-05 evening (Alex, HDMI, `/SD/cores/amiga1200_d35.cor` with the Kickstarts and settings of `amiga1200/`, Analog RGB):
  Spaceballs runs through without a lost line ("So wie ich es sehe ist es gut, ich sehe keine Fehler ... die Demo läuft super durch";
  translated: "As far as I can see it is good, I see no errors ... the demo runs through fine"). Still not checked: interlaced screens, the A500.

### 2026-12-06: Rick's S17/S18 pass on v0.3.0-rc3 (the 1702, S-Video)

- Host 0.3.0 via the rc3 `.txu`, all 22 cores replaced, checksums checked by Rick. Host menu at System = NTSC 60 Hz: Auto gives colour,
  every Picture mode 59.8 Hz, the status and key lines on the tube at 1080p, 720p and 576p/480p, "Your screen offers 3 modes" (EDID read);
  the three findings of 12-05 are gone (#243).
- S17 pass: SNES, NES, A500, A1200, CPC, C264, ZX Spectrum, PET (Auto picks NTSC at 60 Hz), C128 40/80 columns, SuperCPU, Apple IIe (Auto
  colour at 59.8 Hz; the bent picture and the File Browser foot fixed). Auto black and white at 50 Hz and NTSC in colour where expected.
- ZX Next: 50 Hz fine; 60 Hz only through `REG 5,95` (Auto colour then); F3 by menu and by keyboard no change (D36, D37).
- Atari 800 XL at NTSC: Auto black and white (D38), the top of the picture cut (D39).
- ColecoVision, Defender, TI-99/4A (System Mode NTSC 60 Hz, Settings > Video 59.8 Hz on all three): Auto black and white, NTSC in colour,
  and with NTSC the tube's raster is 50 Hz (tall picture, top and bottom cut; Defender's `CREDITS` line and TI BASIC's input line half cut).
  The same as the Atari: the partial cores under the host hand the A/V port a 50 Hz raster at 60 Hz; the Apple IIe does not (D38 covers them).
- S-Video round complete; composite next (Analog = S-Video, composite on R, D12). ZX Next test core of PR #255 posted to Rick 2026-12-06.
- SuperCPU: Metal Dust crashed once on the return from the menu under NTSC. Not a finding: the title is PAL only and timing critical
  (Alex, 2026-12-06).

### D36/D37 build (2026-12-06, on t259-zxn-1206)

- **Cause of D36 checked in the code, as found.** `hotkeys_0 <= i_SPKEY_FUNCTION` and `hotkeys_1 <= hotkeys_0` are registers on `i_CLK_28_cep` (`gen/zxnext.v` n7421/n7422); the
  toggles are `hotkeys_0[n] & ~hotkeys_1[n]` (n6125 F3 / `hotkey_5060`, n6148 F8 / `hotkey_cpu_speed`, n6152 F9 / `hotkey_m1`); `zxn_core.v` gives `r28` to that port and `r28`
  stops with `.hold(hold_q | stall | sd_hold)`. A press that begins and ends inside a Freeze is never sampled. F8 takes the same path.
- **Multiface (found by the D36 agent, built by the coordinator):** `i_SPKEY_BUTTONS` (`{c64_restore, mf_btn}`) is not edge-sampled: the machine only returns it as the raw
  low bits of NextReg 0x10. The Multiface NMI is `hotkey_m1`, the F9 bit (bit 8) of `i_SPKEY_FUNCTION`; `zxnext.nmi_m1` wrote only `ZXN_BUTTONS`, so the menu action never raised
  the NMI. Now it presses both (`ZXN_FKEY_F9` = 8), 60 ms, through `zxn_keyhold`; unit: the F9 bit down, up after >= 60 ms, the button bits back at 0. **Open:** board (the
  Multiface menu appears).
- **Board, 2026-12-06 (Alex, `/SD/cores/zxnext_1206.cor`, HDMI):** "ZXNext geht mMn ... ich würde da jetzt erstmal nix mehr machen sonst"
  (translated: "the ZX Next works in my view ... I would not do anything more there for now"). S19/S20's board part on HDMI as Alex saw
  it; the 1702 part is Rick's. The RESTORE finding below stays recorded, not built.
- **Run 47624368958 (2026-12-06, `3b7494b32`, PR #255): green.** `build_mono_zxnext`: `All user specified timing constraints are met.`, WNS 0.191 ns,
  WHS 0.051 ns; `| Slice LUTs | 23211 | 0 | 0 | 32600 | 71.20 |`, `| Block RAM Tile | 55.5 | 0 | 0 | 75 | 74.00 |`.
- **RESTORE (found in the review, not built):** the C64 RESTORE key goes only to `i_SPKEY_BUTTONS(1)`, which the Next shows in NextReg 0x10 and nothing else
  reads; the DivMMC NMI (NextZXOS' NMI menu) comes from F10 (`hotkey_drive`, `zxnext.vhd:2091`). So RESTORE has never opened that menu. To feed it into F10 it needs a
  synchroniser (`c64_restore` is on `sys_clk`, the machine on `cpu_clk`) and a debounce (each bounce would be a press); left for its own change. The comments that said
  RESTORE was the drive NMI are corrected.
- **Review (2026-12-06), answered, not changed:** a press queued under Freeze still fires after a core reset (the hold logic has no reset; NextZXOS sets NextReg 0x05 from
  its own settings at boot, so a stray F3 toggle is overwritten); a System Mode change that fails is not retried until the machine's rate changes again (`picture_set_system`
  keeps the previous mode, as for D34; a retry every poll would restart the HDMI mode every 2 ms); the mode change runs inside the poll (an SD request waits for it), only on a change.
- **D36 built:** `cores/zxnext/trx/zxn_keyhold.v`, between the key register (`fkeys`) and `i_SPKEY_FUNCTION` in `zxn_core.v`. Per key the rising edge of the register bit is one press
  (counted up to three while it waits); a press becomes a pulse of two `r28` enables high, then two low, so the machine's edge detect sees exactly one edge and the line is low again
  before the next. While the machine is held no `r28` comes, the press waits and the pulse runs after the release. The app's 60 ms are unchanged. Our wrapper only; `rtl/zxnext.vhd`
  and `gen/zxnext.v` untouched.
- **S19 bench** `cores/zxnext/sim/tb_keyhold.v` (`sh cores/zxnext/sim/run_keyhold.sh`, iverilog; in `ci/sims.txt` tier 1): the machine's hotkey sampling modelled, `r28` one in four clocks
  and gated off under hold. Builder, `trx64-sim-env:4`: `PASS keyhold: F3 toggles 5, F8 toggles 1, rate=1`. Cases: A press while running, 1 toggle; B press entirely inside the hold,
  0 toggles during it and 1 after the release, none after that; C two presses under hold, 2 toggles; D a press that spans the release, 1 toggle; E F8 toggles its own bit once and
  F3 stays. yosys `read_verilog -sv; hierarchy; proc`: no warning. The full machine under Verilator was not run with it. **Open:** board (the menu's "F3: 50 / 60 Hz" switches 50 to
  60 Hz and back).
- **D37 built:** the register MACHINE (0x0A5) already reports the machine's rate in b3 (`v5060`, the machine's `o_VIDEO_50_60`, set by NextReg 0x05 bit 2 and toggled by F3), so
  no gateware change; `gateware.toml` names the field `hz60` (`ZXN_M_60HZ`). The app's service op (`zxnext.service`, the periodic hook the core's descriptor names, the same that
  writes the clock) reads it and calls `picture_set_system` with NTSC 60 Hz or PAL 50 Hz at its first look and at every change of the bit; as D34 (1), a later choice in Settings >
  Video stays until the machine changes its rate. The first look also sets the System Mode at core load from the machine's 50 Hz start, so a stored NTSC System Mode is PAL 50 Hz
  after the start of a Next until the software sets 60 Hz (decided by D37: the machine's rate is the truth).
- **S20 unit** (`cores/zxnext/app/tests/test_zxnext.cc`, group zxnext): the register bit 50 Hz at the first look gives PAL 50 Hz, the bit set gives NTSC 60 Hz and the Picture page
  foot names "NTSC 60 Hz", the bit cleared gives PAL 50 Hz, a Settings > Video choice stays when the bit does not change. `test_zxnext: 127 checks, 0 failed`. **Open:** board
  (`REG 5,95` gives the 60 Hz family on HDMI and about 60 Hz on the Picture page, `REG 5,91` the 50 Hz family).
- **Frame lock to 50 Hz** (`zxnext.set_lock`, LOCK 0x0A2 b0 = `lock_off`, setting value On = 0): in `zxn_core.v` the 28 MHz step is `lock_off ? 1202590843 : v5060 ? 1202590843 : (timing
  steps run 0.09 % to 2.7 % fast)`. 1202590843 / 2^32 x 100 MHz is 28.000 MHz, the nominal clock. At 60 Hz the lock does nothing: the machine runs on the nominal clock whether it is On
  or Off, so its frame rate is the Next's own 60 Hz (not measured here), not trimmed to the host's. The lock trims the 50 Hz timings only. The setting's name says "to 50 Hz"; no 60 Hz
  trim exists and none was invented.

### D40 build (2026-12-06, on t259-a500-d40)

- **Same cause, checked in the code.** `cores/amiga/rtl/trx/amiga_fb.v` (before this change) took one word at a time on the ui side: states U_RD, U_W1, U_W2 (block RAM read, two clocks), U_PUT (`a_valid` high until
  `a_ready`), U_NEXT, so at least six ui_clk a word; `a_valid` / `a_addr` / `a_data` were registers. The e_ port (`cores/amiga/rtl/trx/amiga_eport.v`) took a write in P_IDLE, issued it in P_ISSUE until `e_rdy`,
  raised `a_ready` for one clock and spent P_GAP before the next: at least four clocks between two words even with `e_rdy` always high. A line of 90 words, written to two rows, is 180 words.
- **Built.** (1) `amiga_fb.v` ui side = the A1200's (D35): block RAM read pipeline (`rd_a` -> `lb_q`) into a FIFO of 4 words, `a_valid` = FIFO not empty, a word leaves on every clock `a_ready`
  is high, the line is acknowledged when its last word is taken; the correction pass of T270 D8 (`pre`, `u_mask`, `pl`) is carried over as in the A1200's file (mask shifts every two words, 90 words a row, mean of RGB565
  channels as before). (2) `amiga_eport.v`: the A1200's text (client A straight through, `a_ready = a_valid & e_rdy`, client B only while A has nothing to send). The A500 and the A1200 now have the same
  `amiga_eport.v` (`cores/amiga1200/rtl/amiga_eport.diff` is empty; the header comments of both say so). `amiga_fb.diff` holds only the real differences: 32-bit pixels (T136) and the crop window registers (T97), the A1200's
  `q_last` and `grp` / `ug` widths. The arbiter handshake was read, not assumed: the A500's `e_` port is the same `mig_arb` e_ port as the A1200's (the same `e_rdy` / `e_en` MIG-style command port), so no further change.
  `tools/check_wrapper_fork.sh`: all 12 pairs ok.
- **Files:** `cores/amiga/rtl/trx/amiga_fb.v`, `amiga_eport.v`, `cores/amiga1200/rtl/amiga_fb.diff`, `amiga_eport.v` (header only), `amiga_eport.diff`; bench `cores/amiga/sim/fbload/{run.sh,tb_fbload.sv}`;
  `ci/sims_excluded.txt` (run by hand, about 12 min a frame, as the A1200's `fbload`; coordinator 2026-12-06). The A500 rebuilds (its own .cor); nothing else (`cores/common`, `host/`, A1200 logic).
- **S23 bench** `cores/amiga/sim/fbload/run.sh LOAD AV LINES FAIL_ON_LOSS` (port of the A1200's `tb_fbload.sv`: real `cal_seq` + `ddr2_lean` + DRAM model, `mig_arb`, `amiga_mem` + `amiga_ce`, `amiga_eport` + `amiga_fb` of the A500,
  `pix_layer` format 1 (RGB565 720 x 540 -> 1440 x 1080, 1080p50, smoothing off), `av_rgb` + `av_port` RGB; the pixel colour encodes the Denise line, so every word is checked for row and line; not interlaced).
  LOAD 0..3 as the A1200's; LOAD 4 (72 % writes, 25 % bitplane reads: the chip bus full) is the A500 bench's own, for the margin. One Amiga frame, 285 lines, A/V on, FAIL_ON_LOSS 1, builder, `trx64-sim-env:4`
  (old = the writer and e_ port of da257b32d, same bench):

  | Run | Lost lines | Queue max (of 3) | Writer clk/line mean / max | HDMI underruns | A/V late | Words bad | DRAM errors |
  |---|---|---|---|---|---|---|---|
  | LOAD 2, old | 0 | 1 | 1,538 / 2,428 | 0 | 0 of 270 | 0 of 48,600 | 0 |
  | LOAD 2, new | 0 | 1 | 622 / 917 | 0 | 0 of 270 | 0 of 48,600 | 0 |
  | LOAD 3, old | 0 | 1 | 1,680 / 2,661 | 0 | 0 of 270 | 0 of 48,600 | 0 |
  | LOAD 3, new | 0 | 1 | 712 / 1,260 | 0 | 0 of 270 | 0 of 48,600 | 0 |
  | LOAD 4, old | 0 | 1 | 2,675 / 3,770 | 0 | 0 of 255 | 0 of 48,600 | 0 |
  | LOAD 4, new | 0 | 1 | 1,283 / 1,996 | 0 | 0 of 255 | 0 of 48,600 | 0 |

  All six `PASS tb_fbload`. **The old A500 writer did not lose a line in this bench, not even at LOAD 4** (worst line 3,770 of 4,800 ui_clk): with RGB565 the writer has half the words of the A1200's and the A/V fetch reads half
  as many; so the board's "weird lines" of the A1200 (D35) are not reproduced for the A500 here, and D40 is a margin (writer time per line about 0.4x of before at LOAD 3: 712 / 1,260 against 1,680 / 2,661), not a
  proven repair of a lost-line fault. Where the A500 would lose lines (a heavier load than LOAD 4, TG68K fast RAM writes, interlaced worst case, RISC-V DDR2 traffic) is not measured.
- **Other benches (builder, same files):** `run_fbweave.sh` PASS (`tb_fbweave errors=0`), `run_fbsel.sh` 49 of 49 for A500 and A1200, `run_fbstall.sh` `PASS tb_fbstall errors=0` (A500 and A1200), `run_madi.sh`
  `PASS tb_madi errors=0` (a1200 and a500, long and short line), `run_fbwin.sh` PASS, `run_sdc.sh a500` PASS (`tb_sdc errors=0`, both HDF modes: client B behind the new e_ port). `run_fbeq.sh` needs git history; not run.
  yosys `read_verilog -sv; hierarchy; proc` on both writers and both e_ ports: no "implicit". The bench is in `ci/sims_excluded.txt` beside the A1200's `fbload` (about 12 min a run; by hand).
- **Open:** Vivado A500 (routed, timing), the board part of S23 (an A500 demo with fast full-screen motion on HDMI with Analog RGB on, no stripes; the A1200 report #248 was the A1200), the interlaced worst case under load.
- Board, 2026-12-06 (Alex, `/SD/cores/amiga_d40.cor`, HDMI): Turrican 2 runs with a clean picture ("A500 ist ok, hab keine Demo aber Turrican 2,
  Bild ist super"; translated: "the A500 is OK, I have no demo but Turrican 2, the picture is great"). S23's demo with full-screen motion not run.
- Run 47634630319 (2026-12-06, `758fd42d`, PR #256): green. `build_mono_amiga`: `All user specified timing constraints are met.`, WNS 0.058 ns,
  WHS 0.052 ns, `| Slice LUTs | 26201 | ... | 80.37 |`, `| Block RAM Tile | 68.5 | ... | 91.33 |` (T270's run: WNS +0.155, 26,123 LUT); the
  A1200 rebuilt with its fork files: WNS 0.262 ns, 26,856 LUT, as before. Board file `/SD/cores/amiga_d40.cor` (`0.3.0-dev+758fd42d`) with
  the Kickstarts and settings of `amiga_madi/`.
- Review (2026-12-06, one agent): no blocking finding. It ran `sh cores/amiga/sim/run_fbeq.sh`: `PASS tb_fbeq errors=0` for both copies
  (194,400 and 310,200 writes): the new writer emits the same (address, data) stream in the same order as the pre-T270 writer for a
  non-interlaced picture. Not benched, argued by reading: client B (`amiga_sdc`, the SD service) behind a streaming client A on the
  e_ port gets the clocks where `a_valid` is 0 (the FIFO empties between bursts, 90 words a 64 us line); a B command in P_ISSUE / P_READ
  stalls A for tens of clocks at most, which the three-line queue absorbs. `cores/amiga1200/rtl/amiga_eport.v` is byte-identical to the
  A500's now (empty `amiga_eport.diff`); the fork is kept so the A1200's sources do not move.
### D38/D39 build (2026-12-06, on t259-a8-1206)

**Cause of D38 (A/V colour Auto black and white at NTSC).** `host/av_rgb.v:92-99` takes the standard of std 0 (Auto) from the highest line number
of the core's `pix_y` (`py_max`; `s60` = `py_max < 288`). `cores/atari800/trx/a8_core.vhd` (the raster process "the raster the host's scaler locks
to") counted `dy` to 311 whatever the machine's standard, so `py_max` was 311 and `s60` 0: the 60 Hz of the machine never reached the A/V
scan-out (Settings > Video shows the app's own rate, 59.8 Hz, which is why it looked right). The Apple IIe differs: `cores/apple2/rtl/trx/a2_core.vhd:558`
counts `dyy` to 262 (263 lines, 65 x 8 dots), so `py_max` is 262 and `s60` is 1. The same fixed 312 line raster is in the other partial cores of
Rick's 12-06 findings: `cores/coleco/rtl/trx/coleco_core.v:208-215`, `cores/ti99/rtl/trx/ti99_core.v:184-194`, `cores/defender/rtl/trx/def_glue.vhd:80-95`
(and `cores/vc20/rtl/trx/vc20_glue.vhd:95-109`, PAL/NTSC machine, not reported). Coleco, TI-99/4A and Defender are 60 Hz machines on a 312 line raster:
the same fix applies there (raster of 262/263 lines), made in those cores (not in this change). The host side is not touched.

**Cause of D39 (top of the picture cut, picture high on HDMI).** `cores/atari800/trx/a8_pixw.vhd` took the window from line `Y0 = 18` after the
vsync's end for both standards, 288 rows. Measured (below): ANTIC's picture is lines 42 .. 281 at PAL (rows 24 .. 263, 24 rows of border above and
below, the middle of the 288 row buffer) but lines 12 .. 251 at NTSC: with `Y0 = 18` rows -6 .. 233, so the first 6 picture lines were never written,
rows 240 .. 287 were never written, and row 287 never came, so the frame was never announced (`latest 0 seq 0`). The host's 60 Hz window
(`host/av_rgb.v:140-153`, `ACT` 240, buffer 288 rows: `crop`, `f_src0` = (288 - 240) / 2) takes rows 24 .. 263: it cut the top of the picture and
showed 24 rows of stale buffer below it. D38 and D39 have different causes (the raster line count in `a8_core.vhd`, the window start in `a8_pixw.vhd`).

**Change (inside `cores/atari800`).** `a8_core.vhd`: `dy` wraps at 311 (PAL, `pal_l = 1`) or 261 (NTSC); `a8_pixw` gets the port `ntsc` and the generics
`NY0 = -12`, `NROWS = 264`: at NTSC line NY0 is row 0 and the last row is 263 (the frame is complete with it), so the 240 picture lines are rows
24 .. 263 of the 288 row buffer = what the 60 Hz window takes, and the middle of the buffer for HDMI. PAL unchanged (`Y0 = 18`, rows 0 .. 287). New
output `tap_avblank` (ANTIC's vblank, for the bench).

**Bench** `sh cores/atari800/sim/machine/run.sh boot` (PAL) and `... boot -gNTSC=1` (NTSC, the app's Video standard NTSC = machine flags PAL off), builder
(`trx64-sim-env:4`, GHDL), `STOP=260ms`. Before the change (NTSC): `T259 machine: ANTIC's picture (vblank low) is lines 12 .. 251 after the vsync's end = 240 lines; a8_pixw Y0 18 ... rows -6 .. 233`,
`T259 buffer: rows written 240 (first 0, last 239 of 0 .. 287)`, `FAIL a complete frame is announced: latest 0 seq 0`, `T259 av_rgb: py_max 311 -> std 0 takes false`
(PAL: `py_max 311`, picture rows 24 .. 263). After:
- S21: NTSC `ok   av_rgb takes 60 Hz from pix_y (py_max 261 < 288) exactly at NTSC (S21)`; PAL `... (py_max 311 < 288) exactly at NTSC (S21)` (py_max 311, s60 0).
- S22: NTSC `ok   ANTIC's picture is rows 24 .. 263, inside the 60 Hz A/V window 24 .. 263 (S22)`, `ok   the picture is centred in the buffer: 24 rows above, 24 below (of 288; S22)`,
  `ok   a complete frame is announced: latest 131 seq 9`, `ok   the frame buffer rows written are 12 .. 263`, `ok   the frame buffer equals the bench's own capture ... (rows 12 .. 263): 0 of 96768 differ`;
  PAL the same lines with rows 0 .. 287, `0 of 110592 differ`, picture rows 24 .. 263 (unchanged).
- The window rows 24 .. 263 are taken from `av_rgb.v` by reading (`ACT`, `crop`, `f_src0`), not by running `av_rgb.v` with the Atari's values.

**Black rows (Alex 12-06: the stale rows are a defect).** At NTSC buffer rows 0 .. 11 and 264 .. 287 have no machine line. `a8_pixw.vhd` now writes them
black at every frame start at NTSC (36 rows x 48 words = 14 % more e_ port traffic than the 252 machine rows, none at PAL): `ntsc` raises `pad_tgl` at the
frame start (`fs`) with the buffer `pad_wb`; the ui_clk side writes zero rows between two machine rows (a machine row has priority at every row boundary).
That interleave exposed an edge detect that could miss a row handed over while a black row was written (first run: 287 rows written, 1 row of 252 differed);
the ui side now takes a row when `ln_s(2) /= ack_r` (a level). `quiet` (the machine's `held`) waits for the black rows too. Bench: the four buffers are
filled with all ones before the machine starts (`NTSC = 1`), so a row nobody writes shows.

**Final bench runs** (builder, `trx64-sim-env:4`, `STOP=260ms`, the final `a8_pixw.vhd`, `a8_core.vhd`, `tb_a8_machine.vhd`):
- NTSC `run.sh boot -gNTSC=1`: `ok   the NTSC frame has 262 lines: 262`; `ok   a complete frame is announced: latest 131 seq 9`;
  `ok   the frame buffer equals the bench's own capture of the machine's pixels (rows 12 .. 263): 0 of 96768 differ`;
  `ok   rows 0 .. 11 and 264 .. 287 of the announced buffer are black: 0 pixels are not (D39)`;
  `ok   every row 0 .. 287 of the buffer is written (machine lines 12 .. 263, the rest black): 0 .. 287, 288 rows`;
  `ok   ANTIC's picture is rows 24 .. 263, inside the 60 Hz A/V window 24 .. 263 (S22)`; `ok   the picture is centred in the buffer: 24 rows above, 24 below (of 288; S22)`;
  `ok   av_rgb takes 60 Hz from pix_y (py_max 261 < 288) exactly at NTSC (S21)`; `T259 machine: ANTIC's picture (vblank low) is lines 12 .. 251 ... rows 24 .. 263`.
- PAL `run.sh boot`: `ok   a PAL frame is 632,320 sys_clk: 632320`; `ok   the frame has 312 lines: 312`; `ok   a complete frame is announced: latest 131 seq 8`;
  `ok   the frame buffer equals ... (rows 0 .. 287): 0 of 110592 differ`; `ok   every row 0 .. 287 of the buffer is written ... 0 .. 287, 288 rows`; the S22 lines
  `rows 24 .. 263` / `24 rows above, 24 below`; `ok   av_rgb takes 60 Hz from pix_y (py_max 311 < 288) exactly at NTSC (S21)` (py_max 311, s60 0). PAL unchanged.
(The earlier numbers above, rows written 252 and 0 of 96768 differ, are from the build before the black rows.)

**Open.** Board (Rick, the 1702: Starlance at NTSC, A/V colour Auto in colour, the logo line whole; HDMI integer scale centred, no stale rows).
Coleco, TI-99/4A, Defender (and VC-20) kept the 312 line raster (fixed on `t259-p60-cores`, next subsection; VC-20 is a PAL machine and stays): the cause is in the cores, not in the host, so D38's large-core rule
does not apply (coordinator, 2026-12-06): each gets the Atari's fix in its own glue (the raster of its standard, the picture in rows 24 .. 263
at 60 Hz, the rows without a machine line black), on `t259-p60-cores`.
The real XL OS runs (`run.sh os`) take about an hour in GHDL and show a flat picture in 30 frames: not used.

### D38 for Coleco, TI-99, Defender, VC-20 (2026-12-06, on t259-p60-cores)

Built on the Atari's three parts, read against each core's code. Only the first part applies to the three 60 Hz machines; the buffers are the window already.
**Cause (all three).** `host/av_rgb.v:92-99` takes 60 Hz for std 0 (Auto) from `py_max < 288`; each core's idle raster for `pix_y` counted 311:
`cores/coleco/rtl/trx/coleco_core.v:208-215`, `cores/ti99/rtl/trx/ti99_core.v:184-194`, `cores/defender/rtl/trx/def_glue.vhd:80-95` (`def_video`).
**Change.** The raster wraps at 261 (262 lines; `>=` as the Atari's review fix) in those three lines. The machines are fixed 60 Hz ones: the Coleco console is built with `is_pal_g => 0`
(`coleco_machine.vhd`), the TI-99's VDP is the NTSC `tms9918_vdp.v` (342 x 262), Defender is the Williams 60 Hz board; none has a 50 Hz setting, so no standard switch is needed
and the raster is constant. The machine's own timing is untouched (the counter drives only `pix_y`).
**Parts 2 and 3 hold by construction, read in `av_rgb.v` and the pixel writers.** The buffers are 236 (Coleco, `coleco_pixw` LINES) and 240 rows (TI-99 `ti99_pixw`, Defender `def_pixw`;
`desc.toml` h). At 60 Hz the window is ACT 240 lines and crops only a buffer above 240 rows: all rows are shown (240: f_top 0; 236: f_top 2), no row is without a machine line,
so there are no stale rows and no padding rows. The Coleco picture (VDP rows 22 .. 213 of 236) is centred. A 240-row picture that fills the window whole (TI-99, Defender) is the buffer's design;
whether the tube's overscan still shows `CREDITS` / the input line whole is a board question.
**Benches** (builder, `trx64-sim-env:4`; each extended with `py_max` as `av_rgb.v` reads it, the rows the writer wrote per buffer and the frame announcement).
- Coleco `sh cores/coleco/sim/run_boot.sh 1`. Before: `FAIL av_rgb takes 60 Hz from pix_y: py_max 311 is not < 288 (S21)`. After: `ok   av_rgb takes 60 Hz from pix_y (py_max 261 < 288; S21)`,
  `ok   every row 0 .. 235 of the announced buffer is written, none above: 236 rows (S22)`, `T259 picture: rows 22 .. 213 of 236`, `ok   the picture is centred in the buffer: 22 rows above, 22 below ...`,
  `ok   a complete frame is announced: latest 130 seq 3`, `PASS: 0 errors`.
- TI-99 `sh cores/ti99/sim/run_core.sh [MODE]` (new, `tb_core.v`: the whole `ti99_core` with Mega99's mainboard and the real `ti99_pixw`, no console ROM; the VDP runs its own raster; iverilog builds from a copy of
  `rtl/src` with `automatic` dropped from the VDP's task). Before (mode 1): `T259 av_rgb: py_max 311 -> std 0 takes false`, `FAIL ... (S21)`. After, modes 1 and 0: `py_max 261`, `ok   av_rgb takes 60 Hz ...`,
  `ok   every row 0 .. 239 of the announced buffer is written, none above: 240 rows = the 60 Hz window (S22)`, `ok   a complete frame is announced: latest 130 seq 3`, `PASS ti99_core: 0 errors`; frames 16.7 ms apart.
  `ti99_core.v`: `frames` is declared before its first use (iverilog refuses the use before the declaration; same hardware).
- Defender `sh cores/defender/sim/run.sh`. Before: `FAIL av_rgb takes 60 Hz from pix_y: py_max 311 is not < 288 (S21)`. After: `T259 av_rgb: py_max 261 -> std 0 takes true`, `ok   av_rgb takes 60 Hz ... (S21)`,
  `T259 buffer: rows written in the announced buffer 240, past row 239: 0`, `ok   every row 0 .. 239 ... (S22)`, `ok   a complete frame is announced: latest 129 seq 2`, `PASS sysmode 0`, `PASS tb_def_inputs`.
- 50 Hz: none of the three has one; the System Mode only sets `sys_clk` (all three machines follow it, and the raster no longer depends on it). Coleco and Defender ran at System Mode NTSC/PAL-clock as above; TI-99 at modes 1 and 0.
**VC-20: no change.** `cores/vc20/rtl/trx/vc20_core.vhd:274` ties `i_pal => '1'`: the machine is the 50 Hz PAL one (the NTSC constants of `m6561.vhd` are never selected, there is no setting), and `vc20_nco`
makes the machine's frame exactly the 312-line raster of `vc20_video` (71/252 of `sys_clk`). `py_max` 311 is therefore the machine's real standard, Auto gives 50 Hz / PAL colour, and `mono/host/av_rgb.v` is identical to the host's
(no `av_v60` path, no own standard choice). Not changed, not benched: its buffer is 224 x 283 and at 50 Hz (ACT 288) is shown whole. An NTSC VIC-20 would need the machine's `i_pal`, its clock and a 262-line raster together (a new feature, not this fix).
**Open.** Board (Rick, the 1702): Auto in colour for ColecoVision, Defender, TI-99; `CREDITS` and the TI BASIC input line whole at 60 Hz (the 240-row picture fills the window; the tube's overscan decides).
- Review (2026-12-06, one agent): the counters feed only `pix_x` / `pix_y` in all three cores (no machine timing, no row or frame logic);
  the new `cores/ti99/sim/run_core.sh` is registered as `ti99_core` (tier 1, `core:ti99`). Measured on the builder with the final code:
  `run_core.sh` 67 s, `ok   av_rgb takes 60 Hz from pix_y (py_max 261 < 288; S21)`, `PASS ti99_core: 0 errors`; `run_boot.sh 1` (Coleco, three
  frames) 117 s, the same S21 line, `PASS: 0 errors`.

### 2026-12-07: Alex's board pass on HDMI (integration `744b9e1d`, run 47792228635)
- D35: A1200 with Analogue out = RGB, a busy demo for a minute: no stripes or "weird lines" on HDMI: pass.
- D40: the A500 the same: pass.
- D39: Atari 800 XL at Video standard NTSC: the picture is centred, the STARLANCE logo on top not cut: pass.
- Rick (2026-12-07, chat, Alex asked whether A/V out is good enough to go out): "Yes! There's no good reason to not release it, that I
  can think of." His go for 0.3.0 on the analogue side; D38 itself was not named.
- Open: D38 (Auto in colour at 60 Hz for Atari, ColecoVision, Defender, TI-99) on Rick's 1702.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: D35, D39, D40 HDMI board pass 12-07; open: D38 on Rick's 1702, S17/S18, F2, Neo Geo. D38 (Auto colour at 60 Hz) not confirmed on Rick's 1702 (Rick 12-07: "no good reason to not release it"); Neo Geo S13 not described.
