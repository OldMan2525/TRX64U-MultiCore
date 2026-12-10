# T270 — An interlaced Amiga screen stands still on HDMI: the frame writer weaves the two fields into one buffer (both Amiga cores)

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS. D1 (weave per field pair) was built under T259 D30 (2026-12-01), always on, without the row of D3/D4. The
motion-adaptive weave (D6-D10) was decided on 2026-12-05 and built in both cores (branch `t270-madi`, §5); D11 (2026-12-06) replaced its motion test by the sprite flag of Denise and removed the signature RAM
(branch `t270-sprite`, §5); D12 and D13 (2026-12-06: the correction per pixel with the DDR2 data mask, the register `lace_cfg` and the three-value row, which D3 and D4 had left unbuilt) are coded in both cores; Vivado (S16, S19) and the board (S15 is replaced by S18) are open.
**Repo:** TRX64U-MultiCore — the frame writer and the register block of both Amiga cores (`cores/amiga/rtl/trx/`, `cores/amiga1200/rtl/`),
their `gateware.toml`, `desc.toml` and C descriptor tables. No host change, no `coreapp/` change.
**Number:** T270 (TODO.md table; T268 is taken on another branch).
**Origin:** GitHub Discussion #172 (2026-11-28): "I'm on HDMI output and was disappointed to find that my default Workbench screen
(640x512) is flickery and unusable without reducing the resolution. [...] Might we see this in the TRX64U cores at some point to get a
stable image on Amiga interlace screens?" Alex, 2026-11-28 (translated): "Read #172 from the discussions ... I think that needs a spec."
**Depends on:** T85 (`amiga_fb`), T136 (A1200 32-bit buffer), T97 5.10 (A1200 crop window), T188 / T234 (Frame follow).
**Milestone:** M3.

Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)

---

## §1 The problem

The path today, read from the code (both cores alike; the A1200 has its own copies of `amiga_fb`, `amiga_regs`, `amiga_core`):

- **Field.** `lace` is BPLCON0 bit 2 (`agnus_beamcounter.v:157-162`). `field1 = ~long_frame` (`:371`); `long_frame` toggles at every
  frame end while `lace` is set, a VPOSW write sets it (`:341-348`). Our minimig has no scan doubler: `nanomig.v:1575-1583` (A1200
  `:1577-1585`) pass the raw 15 kHz stream with `lace_o`, `field1_o` to `amiga_fb`.
- **Write.** Three buffers of 720 x 540 rows. A500: RGB565, 1440 bytes a row, 1 MiB apart from DDR2 byte 0x01D00000
  (`amiga_core.v:250`, `desc.toml:28-41`). A1200: 32 bit, 2880 bytes a row, 2 MiB apart from 0x04000000 (`amiga_core.v:262`,
  `desc.toml:24-37`). Each field line goes to TWO rows: `row = 2 x line + (lace && field1)` (`amiga_fb.v:123`, A1200 `:141`), then
  `row + 1` (`rep`, `:151`, `:176-179`; A1200 `:171`, `:196-198`). An interlaced screen is shown one field at a time, line-doubled,
  the short field one row lower: bob with the half-line offset.
- **Buffers.** A field takes a buffer at its start (`fwb <= wb_idx`, `amiga_fb.v:85`) and reports it at its end (`frame_done_tgl`,
  `:129-133`). `amiga_regs.v:203-215` picks the next buffer (not shown, not committed, not latest); `:239-240` make the finished one
  `latest` and step `frame_seq`. The app writes it to PX_BACK at every `frame_seq` step (`coreapp/src/video.cc:315-331`); the pixel
  layer flips at its next frame start.
- **Show.** `pix_layer.v` (the two cores' `mono/host/` copies are equal) shows the 720 x 540 rows scaled to PX_OSIZE (`:205-209`):
  1440 x 1080 at 1080p, each row on two output lines (nearest). It has no field input. Vertical smoothing only for RGB565 or a source
  of at most 512 pixels (`:273`): none for the A1200's 720-pixel buffer.
- **Frame follow.** The same toggle is the core event of T188: `amiga_core.v:314` `frame_done_o` -> `layer2_amiga.v:310` ->
  `mono/host/top.v:1419` -> `hdmi_timing.v:56,127`: one event per field.
- **Options today.** The base rows of F5 Video are Picture, Analog, Scale, Smoothing, Frame follow (`coreapp/base_ui.toml:51-84`);
  the Amiga records add none (`desc.toml`). Nothing about interlace.

Example: Workbench 640 x 512 PAL interlace. A one-pixel line (a window border, a serif) is in one field only. With bob it is on the
screen in every second HDMI frame: 25 Hz flicker over the whole desktop.

- **P1** A still interlaced screen flickers on HDMI (each field shown alone).
- **P2** A moving interlaced screen: a still picture costs something on motion (combing, or half the lines); the person chooses.
- **P3** Non-interlaced screens (nearly every game) stay exactly as today.
- **P4** Frame follow counts one core event per field and must keep doing so.
- **P5** The setting: F5 Video, both cores, generic TOML (T192 D24).
- **P6** Area, timing and DDR2 traffic of both cores.
- **P7** Text smears where the playfield changes between the fields (board 2026-12-06: a dragged window; D11).

## §2 Scenarios

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | A500, Workbench in 640 x 512 interlace, HDMI 1080p50 and 576p50, setting On: the desktop stands still, text sharp, diagonals not jagged (jagged = fields swapped) | photo, Alex | board |
| S2 | P1 | The same on the A1200 (Workbench 3.1, PAL HighRes Laced) | photo, Alex | board |
| S3 | P1 | `amiga_fb` gets two synthetic fields (lace 1, field1 0 then 1, every line its own colour): even rows hold the long field, odd rows the short one, each row written once; `frame_seq` steps once per pair; field1 equal twice in a row (LOF set by VPOSW) is written as today | `cores/amiga/sim/run_lace.sh` (new, verilator, both copies, seconds) | sims tier 2 |
| S4 | P2 | A Workbench window dragged, the pointer moved, setting On: combing on moving edges, new content 25 times a second, no torn frame; Off: today's picture. Alex says which is the default | by eye, Alex | board |
| S5 | P3 | lace 0, and lace 1 with the setting Off: the new `amiga_fb` writes the same (address, data) stream as the old one on the same stimulus; `frame_seq` steps once per field | `run_lace.sh` | sims tier 2 |
| S6 | P3 | A non-interlaced game (Pinball Dreams) on both cores, setting On: as before | by eye | board |
| S7 | P4 | `frame_done_o` toggles once per field in a woven screen too (S3's bench); Workbench interlaced with Frame follow On keeps picture and sound | `run_lace.sh`; board | sims, board |
| S8 | P5 | The row is on F5 Video of both cores, stored, applied at once (no reset); desc.toml and the C table agree | `test_descgen` of both apps; ue2emu picture, ux-review | units, ue2emu |
| S9 | P6 | Both cores route, WNS >= 0 | CI `large:amiga`, `large:amiga1200` report lines | CI |
| S10 | P2 (D6) | A still woven screen (two synthetic fields, every line its own colour, one-pixel lines in one field only), the same pair three times: from the second pair on, the buffer holds exactly the weave of D1 (no row rewritten, no extra write) | `tb_fbweave` extended, both copies | `cores/amiga/sim/run_madi.sh` (`tb_madi`, both copies, both line lengths) |
| S11 | P2 (D6) | A block of 16 x 8 pixels at a new x in every field (a moving pointer): after the pair, the rows of the first field show no pixel of the block at the first field's place; the block stands at the second field's place on both row parities (rows of the first field = mean of the two second-field lines around them); the rows away from it are the weave, unchanged | `tb_fbweave` extended, both copies | `cores/amiga/sim/run_madi.sh` (`tb_madi`, both copies, both line lengths) |
| S12 | P2 (D6, D11) | The sprite stops: its blocks stay interpolated (the sprite shown at B's place), nothing else; once it is gone, the plain weave (D11 replaced "the plain weave from the pair after the stop") | `tb_madi` | `cores/amiga/sim/run_madi.sh` (`tb_madi`, both copies, both line lengths) |
| S13 | P3 (D6) | lace 0: the (address, data) stream of `amiga_fb` is the same as before the change on the same stimulus (doubled rows, no extra write) | `run_fbweave.sh`, `run_fbwin.sh`, `run_fbsel.sh`, `run_fbstall.sh`, both copies | `run_fbeq.sh` (by hand, needs the git history), `run_fbweave.sh`, `run_fbwin.sh`, `run_fbsel.sh`, `run_fbstall.sh`, both copies |
| S14 | P6 (D6) | DDR2 load: A1200 `fbload` in an interlaced stream, LOAD 3 and A/V on, every block moving (worst case: each second field writes its row and the first field's row in full): lost lines 0, HDMI underruns 0, A/V late 0 | `cores/amiga1200/sim/fbload/run.sh` with a lace option | sims, by hand (12 min) |
| S15 | P2 (D6, replaced by S18) | Board, both cores: Workbench PAL HighRes Laced, the pointer moved fast and a window dragged: one pointer, no combing; the pointer stopped and a still window: text sharp, no flicker (as with D1) | video, Alex | board |
| S16 | P3, P6 (D6) | A non-interlaced screen (Spaceballs on the A1200, a game on the A500) as before; both cores route, WNS >= 0, block RAM and LUT from the report | video, Alex; CI report lines | board, CI |
| S17 | P7 (D11) | bench, both cores: a still woven screen with one-pixel text in one field only, a playfield change between the fields (a drag outline) and a sprite moving 16 pixels a field: outside the blocks that hold a sprite pixel in A or B the buffer is the plain weave of D1 (no row interpolated, the text untouched); the A rows show no sprite pixel at A's place, the sprite stands at B's place; a sprite that stops: its blocks still interpolated, nothing else | `tb_madi` extended | bench |
| S18 | P7 (D11) | Board, both cores: Workbench PAL HighRes Laced, the pointer moved fast and a window dragged: one pointer, the text sharp while the outline moves (a 20 ms comb of the outline accepted); still: sharp | video, Alex | board |
| S19 | P7 (D11) | Vivado: both cores route, WNS >= 0, the block RAM of D6's signature RAM given back (report lines) | CI | CI |
| S20 | P7 (D13) | Bench, both cores: one-pixel text in the pointer's 16-pixel block, beside it and not under it, in both fields, the pointer moving 16 pixels a field: the text stands untouched in its own rows and in the A rows, the whole buffer equals the per-pixel model (a pixel is the mean only where a sprite is shown in A's line or in B's line k - 1 or k), the pointer whole at B's place and gone at A's | `tb_madi` (cases S17 c and S20: `text beside the pointer`) | `cores/amiga/sim/run_madi.sh` |
| S21 | P5 (D12) | The setting has three values: Off (`lace_cfg` b0 = 0: every interlaced field alone, each line to two rows of its own buffer, a frame done per field), Weave (b0 = 1, b1 = 0: the plain weave of D1, no correction word with a moving pointer), Weave + motion fix (b0 = b1 = 1, default: D13). The F5 Video row `Interlace` is in both `desc.toml` and the C tables, `bytes = [0x00, 0x01, 0x03]` | `tb_madi` (cases `S21 Weave`, `S21 Off`, `S21 Weave back on`); `test_descgen`, `test_desc` and the menu goldens of both apps | bench, units |

No mutation tests (T174 D5.4).

## §3 Proposed design

- **D1 Weave per field pair in `amiga_fb` (both copies).** With the setting On and `lace`:
  - a long field (field1 = 0) after a short one opens a pair: a new buffer (`frame_start_tgl` as today), each line to row 2k only;
  - the short field (field1 = 1) right after it writes into the same buffer (no new `wb_idx`, no `frame_start_tgl`), each line to
    row 2k + 1 only; at its end the buffer is reported (`frame_done_tgl`);
  - every other field (setting Off, lace 0, field1 equal to the field before, the first field after lace comes on, a field not
    written for VIDEO_OFF) is written as today: its own buffer, both rows, reported at its end.

  The app, the buffer pick of `amiga_regs` and the pixel layer stay as they are; they see one complete frame per pair. The parity
  stays today's `+ (lace && field1)`; S1 checks it.
- **D2 Frame follow keeps one event per field.** `amiga_fb` gets a second toggle `field_tgl` (named `field_done_tgl` before T259 D30) (every field end, as
  `frame_done_tgl` is today); `frame_done_o` (`amiga_core.v:314`, A1200 `:327`) takes it. In a woven screen FRAMES and `frame_seq`
  count pairs: the KPI line of `amiga.poll` shows half; the A1200 crop move (`fbwin.cc:158-165`, three `frame_seq` steps) takes up to
  120 ms instead of 60 ms (its 1 s limit unchanged).
- **D3 Register.** A new byte `am_video.lace_cfg` at 0x0B2 (free in both maps), b0 = weave, taken at once (no commit toggle, two
  flip-flops into `sys_clk` like `joy_cfg`, `amiga_core.v:170`). Not a bit of `am_machine.ctrl`: hold and release
  (`amiga.cc:279,289`) and the crop move (`fbwin.cc:113,152`) write that byte whole. Both `gateware.toml` name it (`tools/rtl_check.py`).
- **D4 The row.** A `[[core_setting]]` with `group = "video"` and `reg_bind = { reg = "am_video.lace_cfg", mask = 1 }` in both
  `desc.toml`, like the PET's video rows (`cores/pet/app/desc.toml:186-197`), and the same entry in the C tables (`amiga.cc:341`,
  `amiga1200.cc:350`), which `test_descgen` compares field by field. Proposed: `Flicker fixer`, Off / On, default On.
- **D5** Off is today's path, byte for byte (S5).

Built: D1 and D2 under T259 D30 (2026-12-01; benches `amiga_fbweave`, `amiga1200_fbweave`), always on, without D3 and D4: no register
byte, no row. Q1 is answered by that build, Q2-Q4 fell away with it.

**Motion-adaptive weave (Alex, 2026-12-05, after his board video of the A1200 Workbench in PAL HighRes Laced showed the moving pointer
twice, see §5; of the three ways offered (leave it, a row with bob as Off, motion-adaptive): "Also wenn wir 3 hinbekämen super !",
translated: "Well, if we managed 3, great!").** The pair buffer of D1 stays (25 new frames a second, the buffer pick, the app and the
pixel layer unchanged). Only the rows of the pair's first field (A) are corrected where the picture moves, while the second field (B)
is written; B's rows are always B's own lines. No DDR2 read path, no extra full-line stream.

- **D6 Motion per block from a signature of the field before last of the same parity (superseded by D11, 2026-12-06: the signature RAM is gone, a block moves when it holds a sprite pixel).** On the sys_clk side, while a field line is
  assembled, `amiga_fb` folds each block of 16 hires pixels into a 16-bit signature (a CRC over the pixel values as written to the
  buffer). A block RAM holds one signature per (parity, line, block): 2 x 270 x 45 x 16 bit = 388,800 bit, about 11-12 RAMB36 per core.
  At the block's end the old signature of the same parity, line and block is read and the new one written (one read and one write
  port, read-before-write at the same address, so that Vivado infers block RAM: fpga-gateware skill §3). Different = the block
  changed since the field before last of this parity (`chg`). Written only in an interlaced field (`lace`).
- **D7 The first field's changes are kept for the second.** While A is written, its `chg` bits go into a second small RAM
  (270 x 45 bit), read back while B is written.
- **D8 The correction while B is written.** Let B's line k lie on row 2k + pB. The A row between B's lines k - 1 and k is
  2k + pB - 1 (none for k = 0 when pB = 0). Its block j moves when `chgA(that A line, j)`, `chgB(k - 1, j)` or `chgB(k, j)` is set,
  widened by one block to each side (D11: no widening, see §5). With line k of B handed to the ui side goes a 45-bit mask of the moving blocks. The ui side
  writes, before B's own row, the words of the A row inside the moving blocks: each channel the mean of B's lines k - 1 and k (a
  line memory of the previous B line in the ui domain, 180 x 128 bit on the A1200, 90 x 128 on the A500); for k = 0 B's line k alone.
  Words outside the moving blocks are not written: they keep A's pixels (the weave). The A row below B's last line (a long A field
  has one line more) is left as A wrote it.
- **D9 Start and change (superseded by D11: there are no stored signatures, so no stale first pair).** After `lace` turns on, after a window move or a crop change, the stored signatures are stale: the first
  pair then shows moving blocks where nothing moves (one frame of bob in places), the next pair is right. No clearing pass.
  Fields that D1 writes as today (lace 0, a field1 equal to the one before, a field without a pair) write no correction; lace 0
  does not touch the signature RAM.
- **D10 Both cores** (A500 `cores/amiga/rtl/trx/amiga_fb.v`, RGB565, 90 words a row; A1200 its own copy, 32 bit, 180 words a row;
  the fork diff `amiga_fb.diff` follows, `tools/check_wrapper_fork.sh`). No register, no row, no app change (as D1 today).

  Cost (estimate, no Vivado run): block RAM 12-13 tiles per core (A1200 52.5 of 75 used today, A500 51 of 75); LUT 600-900 per
  core (the CRC, the compare, the mask, the means of 12 or 6 channels a word, the second pass); DDR2 writes in a woven screen at most
  the doubled rows of a screen without interlace (A: one row a line; B: its row plus the moving words of the A row), so S14 is the
  worst case of today's non-interlaced load, without the A/V and HDMI reads changing.
  The A/V scan-out averages rows 2k and 2k + 1 of the buffer (T259 D30): with D8 a moving block there is B's picture only, so the
  doubled pointer leaves the A/V port too.

Weighed:
- **Bob** (today): no combing, half the lines, the flicker of P1. Stays as Off.
- **Weave with a flip per field** (each field into its rows of every buffer): new content 50 times a second, but 1.5 x today's writes
  and writes into the buffer on the screen (tearing). Lost to D1.
- **Motion-adaptive:** §4.
- **Minimig / MiSTer.** Read: our minimig has no scan doubler and no Amber module (`nanomig.v:1575-1583`). Well-known, not read
  here: Minimig's Amber is a line doubler (one line buffer, each line twice at 31 kHz), so it cannot weave: weave needs the other
  field, a field memory. MiSTer's scaler (ascal) keeps the picture in DDR3 and offers bob or weave. The Amiga's hardware flicker
  fixers (A3000 Amber, Indivision) keep the last field and weave. D1 is the same: our DDR2 frame buffer is the field memory.

Cost (estimate; no Vivado run):
- **DDR2:** in a woven screen each line is written once, not twice: A500 19.4 MB/s instead of 38.9, A1200 38.9 instead of 77.8
  (720 x 270 x bytes x 50, computed). Non-interlaced unchanged. The pixel layer reads the same.
- **Block RAM, DSP:** none.
- **Logic:** about 30-50 LUT and 15-20 FF per core (pair state, a row flag through the line hand-off, the gated done toggle, the field
  toggle, the register byte, its read slot, the synchroniser). Both are large builds (no pblock).
- **Files:** `cores/amiga/rtl/trx/{amiga_fb,amiga_regs,amiga_core}.v`; `cores/amiga1200/rtl/{amiga_fb,amiga_regs,amiga_core}.v` and
  the fork diffs `amiga_fb.diff`, `amiga_core.diff` (`tools/check_wrapper_fork.sh`); both apps' `gateware.toml`, `desc.toml`,
  `lib/*.cc`; the bench `cores/amiga/sim/run_lace.sh`; the manual's Amiga video section.
- **Picture:** a woven screen changes 25 times a second (+20 ms); combing on motion.

Open questions (Alex, one at a time):
- Q1 Weave per field pair (D1) as the fix?
- Q2 Row name and values: `Flicker fixer`, Off / On?
- Q3 Default On?
- Q4 In T259 P6's full build of the large cores (one build), or a build of its own?

- **D11 (Alex, 2026-12-06, "Dann B" - "then B"): motion is the sprite, nothing else.** Board 2026-12-06 (Alex's video, A1200
  `amiga1200_madi.cor`, Workbench PAL HighRes Laced): one pointer, but while a window is dragged the text of the title bar and the icons
  smears; still, it is sharp ("Das verschmieren. Das sieht doch kacke aus so. Nach dem loslassen oder stop der Bewegung ists gut").
  Cause: D6 marks every 16-pixel block whose signature changed, D8 widens it by one block to each side and writes the mean there, so a
  drag outline smears 48-pixel strips of one-pixel text. Decision: a block moves when Denise shows a sprite pixel in it in field A or
  field B (the Intuition pointer is sprite 0); there D8's correction runs as before (widening only if the bench shows a pointer remnant
  without it); every other block is the plain weave of D1, playfield changes included (a moving outline or window combs for its 20 ms,
  as before D6, accepted). D6's signature RAM goes (about 11-12 RAMB36 a core given back); D7's per-line block bits stay, filled from
  the sprite flag. Both cores (D10).

- **D12 (Alex, 2026-12-06; translated: "I tend to make it optimal between now and after D1. By a parameter.", then "Ok" to the three values).**
  The setting "Interlace" (F5 Video, D4's row) gets three values: **Off** (each field alone, as before T270: flickers as on the tube),
  **Weave** (D1 alone: a still screen perfect, a moving one combs), **Weave + motion fix** (D1 with D13's correction; the default).
  `am_video.lace_cfg` b0 = weave (D3), b1 = motion fix; generic TOML, no new C (T192 D24).
- **D13 (coordinator, 2026-12-06, after S18 failed): the correction is per pixel, not per 16-pixel block.** Board S18 (§5): text beside the
  moving pointer turned into blocks, because a whole block was interpolated. Now an A row's pixel is replaced by the mean of B's lines k - 1 and k
  only where a sprite is shown in that pixel in A's line (the place the pointer left; its background is unknown in A anyway) or in B's line
  k - 1 or k (the place the pointer is; it must be whole). Every other pixel keeps A's value, so text beside the pointer stays sharp. Needs a
  per-pixel sprite mask of field A (one bit per pixel of the window, read back while B is written) and B's previous line's mask in the ui domain.
- **RTG** is T286 (Alex, 2026-12-06: after 0.3.0), not part of T270.

## §4 Out (to decide with Alex)

- **Motion-adaptive at 50 frames a second** (a full frame per field, the other field's rows read back from the DDR2): it needs a DDR2
  read path in `amiga_fb`, a full-line read per line on the DDR2 that also holds the chip and fast RAM, and more buffers than the
  pick of `amiga_regs` keeps. D6-D10 (2026-12-05) keep the pair buffer and its 25 frames a second instead.
- **The analogue A/V port** carries the machine's raster as it is, interlace included (T259 D8 as amended, P6). This spec is HDMI only.
- **Other cores with interlaced pictures** (SNES 512 x 448i and others): no generic row; Amiga cores only.

## §5 Decisions taken while building

### 2026-12-05: the moving pointer twice in a woven screen (board, A1200)
- Board (Alex, HDMI capture `2026-12-05 21-43-38.mp4`, 1080p50, `amiga1200_d35.cor` = integration with T259 D35, Workbench 3.1 PAL
  HighRes Laced): "schau genau auf die 1. 60 Sekunden und den Mouse Zeiger" (translated: "look closely at the first 60 seconds and the
  mouse pointer"). Measured in the capture (blue pointer pixels per frame, frames 0-2999): a still pointer is one pointer, 30 x 30
  pixels, the same count every frame (frames 1250-1290, 2100-2140); a moving one is two combed copies side by side, 100, 88, 70 and
  35 pixels apart while it slows down (frames 84-95), each copy on every second row: each field's pointer at its own place, woven into
  one frame (D1). No field lost or swapped (the distances fall steadily, still text is sharp). Not a T259 D35 effect.

### 2026-12-05: D6-D10 built (branch `t270-madi`, both copies of `amiga_fb`)
- **Built.** sys_clk side: every pixel of an interlaced window line (`sg_ok`: `lace`, window line 0..269) is folded into a CRC-16 (CCITT, over the 24 bit RGB of the
  A1200, the RGB565 of the A500) per block of 16 hires pixels (block = `grp[7:2]` / `grp[6:1]`, so the A1200 crop window counts from its first pixel); a block's signature
  goes to `sg_ram` (24300 x 16, address parity x 12150 + 45 x line + block, one write port, the old value read first in the same clock), the compare sets the block's bit
  in `chg_cur` (45 bit); a line that ends inside a block closes it with the pixels it has. A first field's `chg_cur` goes to `ca_ram` (512 x 45) at the line's hand-off.
  The hand-off of a line waits six sys_clk (`hd`) for the last signature, then: mask = (ca_ram of the A line above | `chg_prev` | `chg_cur`) widened one block each side
  goes to `q_mask`, with `q_corr` (second field, not the first line of an even second field), `q_first` (line 0), `q_crow` (the A row, own row - 1) through the line queue.
  `quiet` and the frame-done check also wait for `hd` (a handed-over line is not "done" before it is in the queue). `lace` 0 never sets `sg_ok`: no RAM access.
- ui_clk side: a line with `q_corr` runs a correction pass first: words of the A row whose block bit is set (a 45 bit shift register, one shift per 4 words in the A1200, per
  2 words in the A500) are written with the mean per channel (A1200: every byte lane of the 4 x {0,R,G,B} words; A500: R5 G6 B5 of 8 pixels) of the line's word and the word of the
  line before (`pl`, written by every own-row pass: 256 x 128 in the A1200, 128 x 128 in the A500; for line 0 the line's word alone); then the own-row pass as before, which
  also fills `pl`. The row register `crow` replaces the combinational `cur_row` (one adder less in the address path of both copies).
- The A500's pair logic (pair_open set at the done of the first field) is kept; `second` is new there: `lace & field1 != first_f1` of an open pair, so a field that D1
  weaves into the pair without being the opposite parity gets no correction.
- **Measured (iverilog, all on this branch).** S10-S12: `run_madi.sh`, `tb_madi.sv`, both copies, two runs each (pairs starting with the even, then with the odd field), the buffer after
  every pair compared with a model written from §3 D8 (rows of the A1200 window all, rows of the A500 around the block and every 13th): A1200 `PASS tb_madi errors=0` (24 s);
  A500 `PASS tb_madi errors=0` (203 s). S10: first pair 72900 words (A500; 48600 + the correction of an empty signature RAM), pairs 2 and 3 exactly 48600 words, every row once.
  S13: `run_fbeq.sh` (the file of commit 3cf10b2d7 beside the new one, one random stimulus, random DDR2 ready): A500 194400 writes and A1200 310200 writes equal (address, data, order),
  start/done/field/frames/overruns equal. `run_fbweave.sh` (A500, a priming pair added), `amiga1200_fbweave` (expected corrected rows added), `run_fbstall.sh` (a priming pair
  added), `run_fbsel.sh` 49 + 49 of 49, `run_fbwin.sh` PASS. The A1200 `fbweave` and the A500 `tb_fbweave` / `tb_fbstall` had to be changed for D8: every pair after the first with the same colours is
  still, the first pair of an empty signature RAM is corrected throughout (D9).
- **Known, left as is (review finding 5).** The A500's correction uses `f_lace` / `f_f1` taken at the field start, `q_row` / `q_dbl` use `l_lace` / `l_f1` taken at the line start: a lace switch in
  the middle of a field gives one field of extra correction writes, the transient of D9; no fix.
- **Short line (review finding 2).** `tb_madi` also runs with `-DSHORT`: the line ends 3 pixels inside the window (the Minimig case: `tail` padding, black on the A1200, the last pixel repeated
  on the A500, block 44 closed by `pc_v`, the hand-off from the tail); `run_madi.sh` runs both copies with both line lengths: 4 x `PASS tb_madi errors=0` (a1200 and a500, long and short line).
- **Block RAM and LUT (yosys `synth_xilinx -flatten`, `amiga_fb` alone; no Vivado run).** New RAMs, all inferred as block RAM: `sg_ram` 12 RAMB36 (16 bit x 2048 per tile, 24300 deep),
  `ca_ram` 1, `pl` 2: 15 RAMB36 per core, not the 12-13 of the estimate (the signature RAM cannot be 11: 2048 words a tile). `amiga_fb` before / after: A500 2 -> 17 RAMB36E1,
  LUT 163 -> 774, FF 389 -> 710, RAM32M 3 -> 13; A1200 4 -> 19 RAMB36E1, LUT 264 -> 946, FF 295 -> 643, RAM32M 32 -> 42. 
- **S14 (A1200 `fbload`, `run.sh 3 1 440 1 1`, new LACE option: interlaced stream, blue channel = field counter so every block changes, field1 toggles per frame; the first field, then 118 lines of the second).**
  `RESULT load 3 av 1 lines 440: lost 0, queue max 1 of 3, writer line avg 1298 max 3766 ui clk (64 us = 4800), wait/word 4.51 | HDMI underruns 0 | A/V late 0 of 444 | words 91080 (correction 21240) bad 0 | DRAM errors 0`,
  `PASS tb_fbload`. The check of the written words knows the mean rows. The longest writer line is 3766 of 4800 ui clocks (a second field's line: its row plus the first field's row in full).
- Vivado, branch run 47578977827 (`0f44d881`), both cores routed, timing met: A500 `amiga_mono.timing.rpt` WNS 0.155 ns, TNS 0.000 ns, WHS 0.05 ns,
  `| Slice LUTs | 26123 | ... | 80.13 |`, `| Block RAM Tile | 68.5 | ... | 91.33 |` (before: 25,170 LUT, 51 tiles); A1200 WNS 0.262 ns, TNS 0.000 ns, WHS 0.05 ns,
  `| Slice LUTs | 26856 | ... | 82.38 |`, `| Block RAM Tile | 71.5 | ... | 95.33 |` (before: 26,364 LUT, 52.5 tiles). Block RAM +17.5 and +19 tiles, more than the
  estimate of 12-13 (and yosys' 15). The `.cor` files of that run are on the board as `/SD/cores/amiga_madi.cor` and `/SD/cores/amiga1200_madi.cor`, each with
  the Kickstarts and the settings of its core's folder copied into its own folder, for S15/S16.

### 2026-12-06: D11 built (sprite = motion; branch `t270-sprite`, both cores)
- **Denise.** `cores/amiga/rtl/src/minimig-aga/denise.v` (shared by both cores; the A1200 reads the same file): new output `spr_o` = `spr_vis_del & ~t_blank`, where `spr_vis_del` is `sprsel & (brdsprt | window_ena)` registered
  on `ce28` beside `sprsel_del` (the select that `clut_data` takes: a sprite pixel that wins the sprite / playfield priority and is not cut off by the border). `sprsel_del` is the delay the HAM mux already uses against `clut_rgb`, so
  `spr_o` stands on the same tick as `red / green / blue`. Port path: `denise.v` -> `minimig.v` (`.spr_o`) -> `nanomig.v` (`spr_o`) -> `amiga_core.v` (`spr_w`) -> `amiga_fb.spr`. The A1200 copies of `minimig.v`, `nanomig.v`,
  `amiga_core.v` and `amiga_fb.v` carry the same lines; `minimig.diff`, `nanomig.diff`, `amiga_core.diff`, `amiga_fb.diff` are made again and `tools/check_wrapper_fork.sh` is green (12 of 12 `ok`). The changes are marked `TRX T270 D11` in the files
  (`cores/amiga/rtl/NOTICE`: "changes of ours are marked TRX"); no PROVENANCE file exists in these directories.
- **`amiga_fb` (both copies).** New input `spr`. A pixel of an interlaced window line (`sp_ok`: `lace`, window line 0..269) with `spr` set at the tick the pixel is stored sets its block's bit (16 hires pixels) in `chg_cur`.
  Gone: the CRC, `s1_*`, `pc_*`, `iss_*`, `sg_*`, `sg_ram` (24300 x 16), its init loop, the six-stage signature pipeline, the closing of a block at the line end. Kept: `ca_ram` (D7), `chg_prev`, the hand-off delay `hd`
  (it still waits for the read of the first field's row bits), the mask, the line queue, the ui side (D8's correction pass, `pl`, the mean). `m_wide` is `m_any`: no widening. `lace` 0 never sets `sp_ok`; the non-interlaced
  path is the file of before.
- **Widening: dropped.** The A row is rewritten block by block for exactly the blocks in which A's own line, B's line k - 1 or B's line k holds a sprite pixel, so every sprite pixel of A that stands in the row lies in a rewritten
  block. `tb_madi` S11 and S17 c (a sprite 16 pixels a field at x = 16 n + 5, so that it covers two blocks, with outline and text in the picture) check every pixel of A's sprite extent that B's extent does not cover, on every
  row of the sprite: no white pixel, and the whole buffer against the model without widening (0 errors in all four runs below). No remnant, so the widening stays out (Alex: "only if the bench shows a pointer remnant without it").
- **Benches (builder, `trx64-sim-env:4`, one container at a time; files copied to `/var/tmp/t270sprite`).** Old = the line before D11 in this section (branch `t270-madi`), new = this branch.
  - S10-S12, S17: `run_madi.sh`, `tb_madi.sv` rewritten: spr is driven on exactly the pixels of a 16 x 8 sprite; text (yellow, 4 lines, one field only) and a drag outline (cyan, 48 x 24, a new place every field) have spr low.
    The model: A row between B lines k - 1 and k = the mean of those two lines in the blocks with a sprite pixel in A's line, B's line k - 1 or B's line k (B's line 0 alone for k = 0), else A's pixel. Old: 4 x `PASS tb_madi errors=0` (24 s
    A1200, 203 s A500 per the old line above). New: 4 x `PASS tb_madi errors=0` (a1200 long, a1200 short, a500 long, a500 short), each 72 `ok` lines and no `FAIL`:
    S10 `still pair, plain weave: ... every row written once` (A1200 7200 words a pair = 2 x 60 x 60, the model equal, no correction word; the first pair is plain now, the empty signature RAM of D9 is gone);
    S11 3 pairs `moving sprite, model` + `no sprite pixel at A's place (x 32 .. 47), the sprite at B's place (x 88) on both parities` and more correction words than a plain weave;
    S12 `sprite stopped, model` (its blocks stay interpolated, nothing else), `sprite gone, plain weave: every row written once`;
    S17 a `text in the first field only, plain` and `in the second field only`, S17 b 3 pairs `moving outline, plain`, all with `no correction word` and the text / outline pixels of both fields in their own rows;
    S17 c 3 pairs `sprite + outline + text, model` + `no sprite pixel at A's place (x 37 .. 52), the sprite at B's place (x 61)`; S17 d `sprite stopped, model`, `sprite gone, plain`. Both parities of the first field (the run after one field without interlace), both line lengths.
  - S13: `run_fbeq.sh` (the base file of 3cf10b2d7 beside the new one; run on the builder with the two old files copied, the git call replaced): `PASS tb_fbeq: 194400 writes equal` (A500) and `310200 writes equal` (A1200), start 4 done 4 field 4
    frames 4 overruns 0: the same numbers as before D11. `run_fbweave.sh` (A500) `PASS tb_fbweave errors=0` (spr tied low; no correction word, each row once); `amiga1200_fbweave` `PASS` (spr tied high: every pixel is a sprite pixel, so every
    block moves and the old corrected-row expectations stand unchanged); `run_fbstall.sh` 2 x `PASS tb_fbstall errors=0` (spr tied low); `run_fbsel.sh` 49 + 49 of 49, `PASS tb_fbsel errors=0`; `run_fbwin.sh` `PASS amiga_fbwin`
    (the A1200 core through `tb_l2`, with the new port chain).
  - S14: A1200 `fbload`, `run.sh 3 1 440 1 1` with `.spr(LACE != 0)` (every pixel of the interlaced stream is a sprite pixel, every block moves, the same worst case as before): `RESULT load 3 av 1 lines 440: lost 0, queue max 1 of 3,
    writer line avg 1298 max 3766 ui clk (64 us = 4800), wait/word 4.51 | HDMI underruns 0 | A/V late 0 of 444 | ... | words 91080 (correction 21240) bad 0 | DRAM errors 0`, `PASS tb_fbload`: equal to the line of D6-D10.
  - `tools/check_wrapper_fork.sh`: 12 `ok`, no FAIL. `run_sdc.sh a500` not run: `amiga_eport.v` and the sd port are not touched.
- **Block RAM and LUT (yosys `synth_xilinx -flatten -top amiga_fb`, `amiga_fb` alone, the file of HEAD beside the new one, same command; no Vivado run).** A500 RAMB36E1 17 -> 5 (-12), LUT (LUT2..6) 792 -> 640, FF 633 -> 489;
  A1200 RAMB36E1 19 -> 7 (-12), LUT 946 -> 738, FF 643 -> 487; RAM32M unchanged (40 and 42). The first Vivado run of D6-D10 took +17.5 / +19 tiles (68.5 / 71.5 in total): about 12 of them come back, an estimate until S19 reports them.
  Denise adds one register and an AND.
- **Run 47648462461 (2026-12-06, `3d35d621b`): green.** `build_mono_amiga`: `All user specified timing constraints are met.`, WNS 0.080 ns,
  WHS 0.052 ns, `| Slice LUTs | 25673 | ... | 78.75 |` (D40's run: WNS 0.058 ns, 26,201 LUT: -528). `build_mono_amiga1200`: met, WNS 0.218 ns,
  WHS 0.052 ns, `| Slice LUTs | 26765 | ... | 82.10 |` (before: WNS 0.262 ns, 26,856 LUT: -91). The block RAM count is not in the job log (S19's
  RAM line open). Board files (2026-12-06): `/SD/cores/amiga_madi.cor` (A500, sha256 `cb6468d8dcc2ac3e...`) and `/SD/cores/amiga1200_madi.cor`
  (A1200, `fa407ca9cc182a0b...`), each over the earlier test core of that name, so they keep the Kickstarts and settings of `amiga_madi/` and
  `amiga1200_madi/`.
- **Board S18, 2026-12-06 (Alex, `/SD/cores/amiga1200_madi.cor` of run 47648462461, two photos, Workbench PAL HighRes Laced): not fixed.**
  While the pointer moves over the icon labels, the letters beside it ("Data") turn into black blocks; with the pointer still, the labels are
  sharp. Reading: the correction works on whole 16-pixel blocks; every block the pointer touches in field A or B gets its A rows from the mean
  of B's lines, so one-pixel text in the same block loses its A lines (the pointer is 16 pixels wide and touches two or three blocks). The
  smear is now confined to the pointer's blocks, but text beside the pointer is still destroyed.
- **Open.** S16 / S19 (Vivado: route, WNS >= 0, the block RAM report lines, both cores) and S18 (board, Alex: pointer fast, window dragged, text sharp, outline combs for its 20 ms). The A500 core (fx68k, `run_l2.sh` with `NOPIC=1 FRAMES=3`) compiles with the new port chain and runs: `PASS tb_l2 errors=0`.

### 2026-12-06: D12, D13 built (per-pixel correction with the DDR2 data mask, `lace_cfg`; branch `t270-sprite`, both cores)
- **Design (both copies of `amiga_fb`; the A500's is `cores/amiga/rtl/trx/amiga_fb.v`, the A1200's `cores/amiga1200/rtl/amiga_fb.v`, the same text apart from the pixel size and `amiga_fb.diff`).**
  sys_clk: the sprite bit of every pixel of an interlaced window line (`sp_ok`: `lace` woven, `lace_cfg` b1, line 0 .. 269) goes into `msh` (8 bit shift register); the eighth pixel of a byte (the 8 pixels
  of a `cols_w` unit: one A500 word, two A1200 words) completes a mask byte. A mask byte takes three clocks (`mb1`, `mb2`): it is written to `sa` (the first field's lines, 90 bytes a line x 270,
  one write and one read port), read-modify-written into `bp` (this field's line before, 128 bytes: the old byte is read in the clock the new one is written), and the union of this line's byte,
  `bp`'s byte (not for line 0) and `sa`'s byte of the first field's row above (not for line 0 of an even second field) is written to `mk` (four slots of 128 bytes beside the line buffer: the
  mask of the pixels to correct, one slot per line queue slot). The addresses are counters (`wa`, `ra`, `mi`) loaded four clocks after the line starts from `kb` = 90 x the window line (two adders, pipelined); the
  first byte is 16 ticks away at the least. The padding of a short line carries no sprite bit (A1200: black; A500: it repeats the last pixel and so its bit). `ca_ram`, `chg_cur`, `chg_prev`,
  `q_mask` and `u_mask` (D7's block bits) are gone.
  ui_clk: the correction pass reads every word of the first field's row with the mask byte of `mk` (same two-clock pipeline as the line buffer: `mk_a` -> `mk_q`); `p1_c` / `p2_c` mark the word; a word whose mask
  nibble (A1200) or byte (A500) is zero is dropped at the push into the FIFO (no DDR2 write), any other goes out with `a_mask` = 1 for every byte of a pixel that is not in the mask (A1200 4 bytes a pixel,
  A500 2). The own-row words carry mask 0.
- **Byte enable, not keep-A (the choice).** The e_ port has the data mask: `amiga_eport.v` had `e_wdf_mask = 16'h0000` hard wired, `layer2_amiga.v` / `host/top.v` / `ddr2_port.v` carry `e_wdf_mask` to
  `app_wdf_mask` (MIG: 1 = byte not written; `host/ddr2_lean.v` and `host/sim/mig_ui_model.v` read it so). Client A now passes `a_mask` (client B 0): 16 more bits through `amiga_fb`, `amiga_eport`, `amiga_core`.
  Keeping A's line instead would need A's pixels at the second field: 270 lines x 720 pixels x 2 or 4 bytes (0.4 or 0.8 MB, no block RAM for it) or a DDR2 read path (§4 keeps that out). The mask costs a RAM of
  194,400 bits (`sa`) and 4 x 128 bytes (`mk`) and no DDR2 read.
- **D12.** `am_video.lace_cfg` (A500) / `video.lace_cfg` (A1200) at 0x0B2, b0 `weave`, b1 `mfix`, reset 3 (default Weave + motion fix), written at once (no commit); `gateware.toml` of both cores,
  `amiga_regs.v` (the read mux word of `fb_overruns` carries it in byte 2), two flip-flops into sys_clk in `amiga_core.v` (`lace_s`). In `amiga_fb`: `lace_e = lace & weave` replaces `lace` wherever the pair is decided
  (Off is the non-interlaced path: a buffer and a frame done per field, every line doubled); `f_fix` (b1 at the field start) gates `sp_ok` and `q_corr`: with b1 = 0 no sprite bit is kept and no correction word
  exists. The row: `[[core_setting]] key = "Interlace"`, `group = "video"`, values Off / Weave / Weave + motion fix, default 2, `reg_bind` mask 3 with `bytes = [0x00, 0x01, 0x03]` (as `Chipset`'s `bytes`),
  the same entry in `amiga.cc` and `amiga1200.cc` (`b_lace`, `lace_bytes`; 15 of the 15 slots of `g_settings`), `AM_LACE_CFG` in both register headers. No new C logic (T192 D24: a table entry; `tools/check_d24.py` rc 0).
  UX: the core's own menu (`menu_amiga*.txt`) gets a Video tab with this one row; on the screen it joins the SDK's Video tab, which already holds Picture, Scale and Smoothing (`coreapp/base_ui.toml`):
  Interlace is its first row of four (ux-review below).
- **Before / after (bench `tb_madi`, the new per-pixel model and the new checks S20, S21 on the file of `0eaf92f93` .. `f92acae47` (block rule) and on this tree).**
  Before (block rule, `-DOLD`): A1200 long line `70 ok, 20 FAIL`, `FAIL tb_madi errors=20`; A1200 short line the same 70 / 20; every pair with a pointer fails the model (144 pixels differ) and S20 reports
  `the text beside the pointer is damaged (8 of 16 pixels)`. A500: runs of the old file stopped on request (not complete). After: A1200 long line `102 ok`, no FAIL, `PASS tb_madi errors=0`
  (73 s on the Mac). Open: the other three runs of the new file and the A500 old numbers (the Mac runs were stopped for noise).
- **Proof, 2026-12-06 (Mac, `nice -n 15`, this tree).**
  1. `run_madi.sh`, four runs, 102 `ok` each, no FAIL: `PASS tb_madi errors=0` x 4 (a1200 long / short, a500 long / short), then `PASS tb_madi errors=0 (a1200 and a500, line longer than the window and line 3 pixels short)`.
     A500 "before" (`-DOLD`) not run: the A1200 numbers above (20 FAIL, 144 pixels) show the old rule; an A500 run is about 200 s a run and gives no new fact.
  2. Regressions: `run_fbweave.sh` `PASS tb_fbweave errors=0`; A1200 `PASS amiga1200_fbweave (interlace fields woven into one buffer, a doubled frame unchanged)`;
     `run_fbstall.sh` `PASS tb_fbstall errors=0` (after a fix: `tb_fbstall.sv` carried the new ports `.weave .mfix .a_mask` twice, iverilog "port weave already bound"; a bench edit, no RTL); `run_fbsel.sh` `49 of 49 configurations pass` x 2,
     `PASS tb_fbsel errors=0`; `run_fbwin.sh` `PASS amiga_fbwin (...)`; `run_fbeq.sh` `PASS tb_fbeq: 194400 writes equal ... errors=0` (A500) and `PASS tb_fbeq: 310200 writes equal ... errors=0` (A1200);
     A1200 `fbload/run.sh 3 1 440 1 1`: `RESULT load 3 av 1 lines 440: lost 0, queue max 1 of 3, writer line avg 1292 max 3790 ui clk (64 us = 4800), wait/word 4.49 | HDMI underruns 0 | A/V late 0 of 444 | ... | words 90962 (correction 21122) bad 0 | DRAM errors 0`, `PASS tb_fbload`
     (D11: 91080 / 21240 words, max 3766: the zero-mask words are not written any more, the longest line grew by 24 clocks);
     A500 `fbload/run.sh`: `RESULT load 2 av 1 lines 313: lost 0, queue max 1 of 3, writer line avg 622 max 917 ui clk (64 us = 4800), wait/word 2.43 | HDMI underruns 0 | A/V late 0 of 279 | ... | words 48600 (correction 0) bad 0 | DRAM errors 0`, `PASS tb_fbload`;
     `run_sdc.sh all`: `PASS tb_sdc errors=0`, `PASS run_sdc (all)`; `cores/amiga1200/tools/check_wrapper_fork.sh`: 12 `ok`.
  3. `host/sim/mig_ui_model.v` is NOT changed by this branch: `git diff integration HEAD -- host cores/common cores/*/mono` is empty. The model, `host/ddr2_port.v` (`s_mask` -> `app_wdf_mask`), `host/ddr2_lean.v` and `host/top.v` already carried the mask
     (`e_wdf_mask`), only the amiga eport tied it to 0. The earlier sentence "host/sim/mig_ui_model.v read it so" is a reading of unchanged files. No other bench is affected; none was run for this.
  4. yosys `synth_xilinx -flatten -top amiga_fb` (`amiga_fb` alone), integration (= D11, PR #260) -> this tree: A500 LUT2..6 640 -> 583 (-57), FDRE 489 -> 518, RAMB36E1 5 -> 10 + 1 RAMB18E1 (+5.5 tiles), RAM32M 40 -> 35;
     A1200 LUT 738 -> 691 (-47), FDRE 487 -> 516, RAMB36E1 7 -> 12 + 1 RAMB18E1 (+5.5 tiles), RAM32M 42 -> 37. Run 47648462461 had the A1200 at 26,765 LUT (82.10 %): about -47 LUT and -5 RAM32M here, +5.5 block RAM tiles on 71.5 - 12 + ...; the real numbers come with S19.
  5. Core unit groups (`CA_GROUP=<core> TEST_TIER=fast bash tests/coreapp/run.sh`): first `amiga` run red: `test_keywalk: 2 checks, 1 failed` (`keywalk_amiga.txt`, every F5/settings screen differs: the new Video tab). The golden is generated by the walk, so it was regenerated
     (`UPDATE_GOLDEN=1`, 51 lines changed: the settings and input screens of the new tab order). Then `amiga`: `tests/coreapp: 43 test programs passed, 0 parallel controls (JOBS=8), every negative control failed as it must`, `units (coarse): ran 36`;
     `amiga1200`: `26 test programs passed`, `units (coarse): ran 19` (the hand-edited `menu_amiga*.txt` / `ids_amiga.txt` pass).
  6. `g_settings[1][15]` (`amiga.cc:300`, `amiga1200.cc:309`): the array is the only limit. The record fills `s[0..9]`, LED Load, the two mouse rows and the two pad rows by `s[ns++]` with no bound check and no `static_assert`: the 16th setting writes past the array
     into the next static (`g_labels`). Only `volume.cc:37` checks (`nsettings + 1 > SETTINGS_MAX`, 340) and `coreapp/src/settings.h` sizes its tables by 340. So the next setting needs the array size raised (15 -> 16) in the same change; nothing detects a forgotten one.
  7. `CA_GROUP` (`tests/coreapp/run.sh`, `ci/lane.sh`, `ci/apptests.sh`): the group of a core's units; `tests/coreapp/cores.txt` lists no core since T239.3 D61 (every core's own app: `cores/<id>/app/sdk.toml` `tests = {...}` names the units, the lane sets `CA_GROUP=<id>`). The change needs no entry: no new unit, the existing groups `amiga` / `amiga1200` ran above.
- **ux-review (2026-12-06, ux-specialist, ue2emu, A1200 and A500 at 480p / 720p / 1080p, pictures in the coordinator's scratchpad):** PASS. Interlace is the first of four rows of the Video tab,
  no cut or overlap, "Weave + motion fix" fits at 480p. Its proposal (one foot line per value, or plainer names) is Alex's question; the generic app has no per-value text today.
  The features `tests/ui/features_a1200/t270_interlace.feature`, `tests/ui/features_cores/t270_interlace_a500.feature`; the A500 joined `tests/ui/emu.py` CORES and the stick fixture.
- **Review before push (2026-12-06, agent):** no blocking finding (yosys `check -assert` clean on both `amiga_fb.v`, the three `.diff` files reproduce the A1200 files, mask polarity
  checked end to end into `app_wdf_mask`, dropped words keep the line/frame accounting). Fixed: the settings rows after `s[9]` go through `add()`, which traps when `g_settings` (15 rows, now full)
  would overflow; `amiga` 43 and `amiga1200` 26 test programs pass after it. To watch in the Vivado report: `sa` without `ram_style` (yosys infers block RAM), the paths from `k0` / `a_none` into `mk` and `q_corr`.
- **Vivado (branch run 47672608650, `11995c60`, 2026-12-06):** both cores route, timing met. A500 `amiga_mono.timing.rpt: WNS 0.293 ns, TNS 0.000 ns, WHS 0.052 ns`,
  `| Slice LUTs | 25635 | ... | 78.63 |`; A1200 `amiga1200_mono.timing.rpt: WNS 0.130 ns, TNS 0.000 ns, WHS 0.052 ns`, `| Slice LUTs | 26757 | ... | 82.08 |` (D11: 82.10 %).
  Board files (the run's `deliver-*` artifacts, over the D11 test cores, their folders keep the Kickstarts): `/SD/cores/amiga_madi.cor` (sha256 `a6cdb9f0bfff6c61...`),
  `/SD/cores/amiga1200_madi.cor` (sha256 `d77706a4fe9788a4...`).
- **Board S18 / S21, 2026-12-06 evening (Alex, `amiga_madi.cor` / `amiga1200_madi.cor` of run 47672608650).** Alex (translated): "Off makes no sense at all ..
  those are not half pictures, you can hardly read the text. Weave = OK. Weave + motion = almost perfect. Let's leave it like that." Decision
  (Alex, same message): the row keeps its three values and names (Off / Weave / Weave + motion fix) and the default Weave + motion fix.
- **The pass covers the A1200 only; the A500's board steps wait (Alex, 2026-12-06, translated: "A1200, let's leave the A500 for some other time,
  I have no Workbench for it").** S18 and S21 on the A500 are deferred by that decision, not proven; its benches (S17, S20, S21) and Vivado (S19) are green.
- **Board S16, A1200, 2026-12-06 evening (Alex, same `amiga1200_madi.cor`):** Spaceballs (not interlaced) clean with Interlace Off and with Weave + motion fix
  (Alex, translated: "Spaceballs with Interlace off clean, Weave + motion too"). PASS.
- **Open.** The A500's board steps (S16, S18, S21 on the A500; deferred by Alex, above).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: D12, D13 built, Vivado pass; A1200 board S16/S18/S21 pass (Alex 12-06); A500 board steps deferred (Alex). the A500 board steps were deferred (Alex).
