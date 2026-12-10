# T272 — At Scale Integer every VIC-20 pixel has the same whole number of output pixels (5 x 3 at 1080p)

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS (2026-11-29): built, in integration since 11-29 (PR #175); S1 (board) not run, S2 (bench) updated, not run (Alex, 2026-11-28, translated: "Just build the stuff in, off to the builder. Forget this whole test aria.").
Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)
**Repo:** TRX64U-MultiCore — the VC-20 core (`cores/vc20/rtl/trx/vc20_pixw.vhd`, its bench, `cores/vc20/app`), the core application (`coreapp/src`, `app/video`), `tools/descrec.py`.
**Number:** T272 (T271 is the Amiga joystick spec, written at the same time).
**Origin:** GitHub issue #127 (a tester, release 0.2.0, C64U): "VIC20 Integer Video Scale mode not working". Settings in the screenshot: VIC-20 → Video, Picture
`Auto (1920 x 1080 from screen)`, Scale `Integer`, Smoothing `Off`; the photo shows rows of `I` and `A` whose columns are unevenly wide. Expected: "Each src (VIC-20)
pixel mapped to the same amount of dst (HD) pixels", for 1080p PAL 5 x 3. Plan item C2 of 2026-11-28.
**Depends on:** T119 (the VC-20 frame writer), T107 (the layer's output size, PX_OSIZE).
**Milestone:** M3.

---

## §1 The problem

- **Who:** a person who runs the VIC-20 core with Scale Integer.
- **What happens:** the columns of a character are 6, 3, 6, 6, 3, 6 ... output pixels wide.
- **P1, the writer.** `vc20_pixw.vhd` (T119) made the 5 : 3 wide VIC-20 pixel square before the layer: every three VIC-20 pixels became five buffer pixels of
  widths 2, 1, 2 (the `ce_pix` process, `tri`/`np`), 376 x 283. The app's Integer then shows the buffer 3 x 3 (`video_layout_scaled`: 1920 / 376 = 5, 1080 / 283 = 3,
  the smaller), so a VIC-20 pixel is 6, 3 or 6 output pixels wide. T119 §5.1 named it then: "the 5 : 3 stretch gives unevenly wide columns (6, 3, 6 output pixels)".
- **P2, the layout.** The app's Integer has one factor for both axes (`app/video/videomode.cc`, `video_layout_scaled`), so a buffer of the VIC-20's own pixels could
  only be shown square (too narrow). The host's layer itself scales each axis on its own (`host/pix_layer.v`, PX_OSIZE: source pixel `floor(x * W / OW)`), so with
  OW = 5 W every source pixel is exactly 5 output pixels: the host needs no change.

## §2 Scenarios

```gherkin
Scenario: S1 every VIC-20 pixel is 5 x 3 at 1080p Integer
  Given the VIC-20 core on a 1080p screen, F5 Video: Picture Auto, Scale Integer, Smoothing Off
  When  a line of I characters is on the screen (as in the photo of #127)
  Then  every column of every character is 5 output pixels wide and every line 3 high; the picture is 1120 x 849 at 400, 115
  And   Fit and Fill keep working (Fit: 1424 x 1080, the 5 : 3 shape)
```

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1, P2 | 5 x 3 at 1080p Integer | board step: the settings above, a photo or HDMI capture of a line of `I` | board session, by hand (not run, see Status) |
| S2 | P1 | the writer stores the 6561's pixels 1:1 (224 x 283, two dropped at each side) | `cores/vc20/sim/run_pixw.sh` (`tb_vc20_pixw`, its model now 1:1) | `ci/sims.txt` `vc20_pixw` (not run, see Status) |

## §3 Decision

- **D1 (P1).** `vc20_pixw.vhd` writes one buffer pixel per VIC-20 pixel: one strobe after each `ce_pix`, COLS = 224 (the 228 visible pixels less two at each side),
  283 lines; the row address is 224 = 128 + 64 + 32 units. The bench's reference picture follows (`p = c + 2`, NCOL 224).
- **D2 (P2).** A pixel aspect in the descriptor: `VideoDesc::aspect_x`, `aspect_y` (width : height, 0 : 0 square; the two bytes sit in the struct's tail padding, so the
  size of `VideoDesc` and `CoreDesc` stays), `[video] aspect_x = 5`, `aspect_y = 3` in `cores/vc20/app/desc.toml`. Record section 2 is 21 words with it (19 without:
  every other core's record is the same bytes). `video_layout_aspect` (`app/video/videomode.cc`) lays out by it: Fit and Fill keep the shape `w * ax : h * ay`;
  Integer is a whole factor per axis: the largest height factor that fits, the width factor the nearest whole number to it times `ax / ay`, both lowered together until
  the width fits. `video_layout_scaled` is `video_layout_aspect` with 1 : 1, the same rule as before for a square pixel. `Video::set_mode` (gateware path) uses it.
  Generic, no core name in the code (T192 D24): the number is the core's TOML.
- At 720p and 576p the rule gives 3 x 2 (672 x 566, 10 % narrower than 5 : 3); at 1080p 5 x 3 exactly. Lost: a table of factor pairs per mode (more data, one core).

## §4 Out

- NTSC (the 6560, 3 : 2): the core is PAL only (`vc20_core.vhd`, `i_pal => '1'`).
- The legacy path without the gateware status (an old host, `Video::gw_` false) shows the buffer at the descriptor's one scale, square: no host of this repository has it.
- The tester's larger 8 x 5 rows: Integer takes the largest exact fit; Fit is the larger picture.

## §5 Built (2026-11-29, branch `i127`)

- Files: `cores/vc20/rtl/trx/vc20_pixw.vhd`, `cores/vc20/sim/tb_vc20_pixw.vhd`, `cores/vc20/app/desc.toml`, `cores/vc20/app/lib/vc20.cc` (the C++ descriptor the
  same: 224, 283, 3, 400, 115, aspect 5, 3), `vc20_regs.h`, `cores/vc20/app/tests/test_vc20.cc` (224 wide, stride 448, position 400, 115, aspect),
  `test_descgen.cc` (compares the aspect), `coreapp/src/desc.h`, `descrec.cc`, `descrec.h`, `video.cc`, `app/video/videomode.{h,cc}`, `tools/descrec.py`,
  `docs/dev/core-app-guide.md`.
- Checks (seconds each, no units, no benches): GHDL 6 in `trx64-sim-env:5` on the builder: the bench's file set analysed and `tb_vc20_pixw` elaborated (rc 0),
  `vc20_pixw.vhd` analysed as VHDL-93 (Vivado reads it so); `c++ -fsyntax-only` with the units' include flags on `video.cc`, `descrec.cc`, `videomode.cc`,
  `vc20.cc`, `test_vc20.cc`, `test_descgen.cc`: 0 errors, 0 warnings; `tools/descrec.py compile` + `dump` of the VC-20 record: `aspect_x 5`, `aspect_y 3`; the records
  of c264, apple2, atari800 and zx byte-identical to the old tool's; `check_d24.py` rc 0; `toml_a_list.py check vc20` PASS; `host_pin.sh --check`: the host is unchanged.
- Layout, a scratch program on `video_layout_aspect` (224 x 283, 5 : 3, PAL): 1080p Integer 1120 x 849 at 400, 115 (x 5.00, y 3.00), Fit 1424 x 1080, Fill
  1920 x 1080; 720p Integer 672 x 566; 576p Integer 672 x 566 at 24, 5. Square pixels against the old rule, w 100..999, h 100..699, three modes, three scales: 0 differ.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: Built 11-29, in integration (#175): writer 1:1, pixel aspect 5:3 in the app; S1 board step and S2 bench not run.
