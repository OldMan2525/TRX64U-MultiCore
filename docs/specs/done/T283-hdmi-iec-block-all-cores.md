# T283 — Every HDMI encoder sends 192-frame IEC 60958 blocks, so strict screens play the sound of every core

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: BUILT (2026-12-04): branch `t283`, in the bundle `integ-1204`; S1-S3 proven, S4 (board) after the one build.
**Repo:** TRX64U-MultiCore — the host's encoder (`host/hdmi_enc`, its fork diff against `vendor/icepi/hdmi`), the vendored copy, and the
encoder copy of every mono core (`cores/<core>/mono/host/hdmi_enc/packet_picker.sv`). TRX64-Ultimate's copy is not touched from here.
**Number:** T283 (registry: `TODO.md`).
**Origin:** Alex, 2026-12-04 (translated), after T275 closed: "Yes, make the spec. My expectation: 1 orchestrator, n agents, 1 reviewer over
everything. Then test the other 4 pink branches, merge everything integrated. At the end build everything once. So that we do not burn hours."
**Depends on:** T275 (the cause and the fix, proven; NES and diag carry it, branch `t275-cs`). Nothing else.
**Milestone:** M3.

---

## §1 The problem

Issue #189 (Mikey351AU): a Sony KDL-22S5700 plays no sound from the MultiCore cores. T275 found the cause (`docs/specs/done/T275-diag-hdmi-audio.md`
§5): `packet_picker.sv` tests the old value for the wrap of the IEC 60958 frame counter (`frame_counter <= frame_counter + 4; if
(frame_counter >= 192) frame_counter <= frame_counter - 192`, non-blocking), so the counter reaches 192 and every channel-status block is 196
frames with two B (block start) flags 4 frames apart. A lenient screen ignores it; a strict one mutes. The reporter's patch wraps on the new
value (`>= 188`: `- 188`, else `+ 4`); with it the reporter built the NES and his Sony plays sound (2026-12-03). Board pass of the diag core
with the patch: 8 of 8 variants heard on two screens (2026-12-04).

Today the patch is in two copies only (NES and diag, T275 §4 exception). The same code is in:

- P1 **the host's encoder** `host/hdmi_enc/packet_picker.sv` (the host menu's sound, and every DFX core that uses the host's HDMI), its
  fork record `host/hdmi_enc/packet_picker.diff` (against the vendored file), and the host bench `host/sim/hdmi_enc/tb_hdmi_enc.v`, which
  does not check the block length;
- P2 **the vendored file** `vendor/icepi/hdmi/packet_picker.sv` (the source the host fork is recorded against);
- P3 **the encoder copies of the mono cores**: amiga, amiga1200, c128, c264, c64scpu, cpc, ddt_mandel, neogeo, pet, snes, zx, zxnext (12;
  nes and diag already carry the fix on `t275-cs`).

P4 cuts across: the cost. The host change rebuilds the host and therefore every core (hours on the builder). Alex wants it built once.

## §2 Scenarios — what proves it is solved

| # | Part | Behaviour | Proof |
|---|---|---|---|
| S1 | P1 | the host encoder's B flags are exactly 192 frames apart, at least two seen; all existing checks of the bench still pass | bench `hdmi_enc` (`host/sim/hdmi_enc/run.sh`) with the reporter's B-flag spacing check added to `tb_hdmi_enc.v`, run once |
| S2 | P1, P2 | the fork record matches the files: `packet_picker.diff` is the diff of the vendored file against the host file, as the lint checks it | lint (the fork check of `host/hdmi_enc`) |
| S3 | P3 | every mono copy has the same wrap as the proven NES copy, and no copy is left with the old one | one grep over the tree: the old wrap only in the vendored upstream file (D1 changed), 15 hits of the new one (host, 14 mono); lint of each core (copy checks) |
| S4 | P1, P3 | a core and the host menu still play sound on Alex's screen after the one build | board, Alex: the host menu sound or one DFX core, plus one mono core (e.g. NES, already proven) |

The reporter's Sony with the other cores is welcome but not a gate (Alex's screens do not show the fault, T275 §5).

## §3 Decision

- **D1 (proposed, coordinator).** The reporter's patch as it is (wrap on the new value, `>= 188`), applied to the 12 remaining mono copies,
  the host file and the vendored file; the fork diff renewed by its tool, never by hand. Credit: "Mikey351AU's patch (#189)" in the commit
  message and here. **Changed 2026-12-04 (coordinator):** the vendored file stays upstream, the fix lives in the host fork and its `.diff`.
  `vendor/icepi/hdmi` is a shared input of every large core (`host/layers.txt` `shared:`, `ci/plan.py`): a change there rebuilds all 14
  large cores, nes and diag included, which already carry the fix.
- **D2 (Alex, 2026-12-04: "1 Orchestrator, n Agents, 1 Reviewer über alles").** The coordinator orchestrates; two agents in their own worktrees
  build the parts (agent A: P1 + P2 + the bench; agent B: P3); one review agent reads the whole diff of both.
- **D3 (Alex, 2026-12-04: "Am Ende einmal alles bauen").** T283 is not pushed on its own. It is merged with the four branches Alex tests
  (`t269-mouse-fix`, `fix-amiga-fb`, `t271-txp`, `t275-cs`) into one bundle branch from `integration`; that one push builds the host and every
  core once; the pull request of the bundle goes to `integration`, whose package run then takes the bitstreams from the cache.
- **D4 (Alex, 2026-12-04, translated: "a bit more room for the host partial ... cancel the run, implement it and build ONLY the host
  once").** The bundle's host (run 47308793658, cancelled) did not route: `pb_l1` at 14,174 of 17,400 LUT (81.5 %), the same size as the
  host of 2026-12-01 (ff59198d, routed in 6 min, WNS +0.065 ns); the only change to the host's gateware since then is this spec's 10 lines.
  The router fought congestion from its first pass (12,923 overlapping nodes, then 8,818 / 5,777 / 9,048 in later passes; WNS -1.84 ns),
  the placer found no window above level 5: density everywhere, not one hot spot. Fix: the host takes a tooth X34-43 of rows 50-99 (500
  slices, +2,000 LUT: `pb_l1` 19,400, `pb_l2` 12,000; `host/build.tcl` floorplan B, in legal column edges with `SNAPPING_MODE` OFF, see
  §5); `pb_l2` keeps both block RAM columns (apple2 needs 36.5 of 40 tiles) through an arm X44-49 and DSP column 0 (X11|12). c64ref (the reference core, 8,887 LUT, more
  than the largest real DFX core, atari800 7,157) loses its drive and GCR for stubs that keep every crossing pin driven or loaded with a
  register path (the lesson of 2026-11-26: unloaded pins made every DFX core miss timing). Built first as branch `host-room` (`integration`
  plus the host part of this spec, the floorplan and the stub; a feature branch builds only the host there); when it routes, its commits
  go into `integ-1204` with the same host content, so the bundle's run takes the host from the cache.

## §4 Out

- TRX64-Ultimate's copy (`cores/icepi/hdmi/packet_picker.sv`): another repository; the TRX64U-FW session is told, it is not changed from here.
- A 60 Hz board run (T275 §4: not selectable in the diag core; the host's 60 Hz modes run with the same code).

## §5 Build notes

P1 + P2 (host, agent A, branch `t283-host`, Mikey351AU's patch (#189)):
- `host/hdmi_enc/packet_picker.sv` and `vendor/icepi/hdmi/packet_picker.sv`: the frame counter wraps on the new value (`>= 188` -> `-188`, else `+4`); the code is the same as `cores/nes/mono/host/hdmi_enc/packet_picker.sv` (only the comment above it differs).
- `host/sim/hdmi_enc/tb_hdmi_enc.v`: B-flag spacing check (frames between two B flags must be 192, channel status fs bits 24-27 must be 4'b0100 or 4'b0010) plus a per-mode line.
- `host/hdmi_enc/packet_picker.diff` regenerated with difflib (`unified_diff`, n=3, labels `vendor/icepi/hdmi/...` / `host/hdmi_enc/...`); the same call on the old files reproduces the old `.diff` byte for byte. No lint check reads this `.diff` (`ci/lint.sh` has none for `host/hdmi_enc`; `tools/check_ddt_tree.py` covers DDT only), so S2 has no lint line to quote.
- `vendor/icepi/ORIGIN.md` said `hdmi/` stays untouched; now names this one fix.
- S1: `HDMI_ENC_OUT=/tmp/hdmienc283 sh host/sim/hdmi_enc/run.sh` (a short output path is needed: macOS xargs `-I` refuses the long scratchpad path): `hdmi_enc PASS: 9 rows decoded, 4 controls failed as they must`; every row prints `IEC 60958 blocks checked 3..4, wrong length 0`.
- Not run here: the old (unpatched) fork against the new check (no negative control of the new check).

P3 (agent B, branch `t283-cores`, efa0c33d6, Mikey351AU's patch (#189)): the 12 remaining mono encoder copies (amiga, amiga1200, c128,
c264, c64scpu, cpc, ddt_mandel, neogeo, pet, snes, zx, zxnext); the changed hunk is the same in all 12 (one checksum) and its wrap the same
as `cores/nes`. No copy records to renew (each core's `mono/host/FROM` is prose; no lint compares the copies). `check_large_copies.py`: ok
(14 cores).

Merged as branch `t283` (on `t275-cs`):
- S3: `git grep -l "frame_counter - 8'd192"` 0 files, `git grep -l "frame_counter - 8'd188"` 16 files (host, vendor, 14 mono).
- S2: no lint check reads `host/hdmi_enc/packet_picker.diff`; the record is consistent by construction (see P1 + P2).
- TRX64-Ultimate (the TRX64U-FW session, 2026-12-04): fixed there as U30 on its branch `hdmi-iec-block` (706ffb9): the encoder trx64u builds
  (`designs/c64_basic/hdmi_enc/packet_picker.sv`) and its vendor copy, bench `hdmi_iec`; it reaches this package with a new trx64u pin.
- Host pin (T94 D13): the change of the static (the host file, its `.diff`, the vendor file and `vendor/icepi/ORIGIN.md`) is Alex's: he
  asked for this spec after the coordinator named the host among the copies ("Ja, mach die Spec", 2026-12-04); `contract/host_pin.txt`
  renewed with `tools/host_pin.sh --update`.
- Review (one agent over the whole diff t275-cs..t283): the wrap is correct in all 16 copies (`audio_sample_packet.sv:134-139`: frame
  index at most 191, the B flag once per 192 frames); the bench tests the host file and adds no control (`check_controls.py` ok); the `.diff`
  matches difflib byte for byte; lint host, core:amiga, core:c128, core:snes, core:zxnext rc 0; tree red only on the host pin (fixed here).
  Left as is: the bench accepts two sampling-frequency codes (`tb_hdmi_enc.v:247`), it does not pin one rate.

Bundle (D3): three of the four branches D3 names went to `integration` on their own after their board passes, merged by Alex: `t271-txp` (#229),
`fix-amiga-fb` (#231), `t275-cs` (#230). The bundle branch `integ-1204` is `integration` (c57098bca) plus `t269-mouse-fix` (board pass of the
USB mouse 2026-12-04, T269 §5) plus `t283`; its one push builds the host and every core.

First pushed as the feature branch `bundle-1204` (run 47308793658): a feature branch builds only the host and the cores it names (`ci/plan.py`
`lanes_of`, scoped), so the seven DFX cores (apple2, atari800, coleco, ddt_novic, defender, ti99, vc20) would have been built again by the
integration run after the merge. Cancelled after 33 minutes (Alex: "then we abort the run"); the same commit runs as `integ-1204`, whose scope
is full (`full_scope`: `integ-*`), so the one run builds the host and every core and the integration run takes them from the cache. The host
and c128 Vivado jobs of the cancelled run were left to finish on the builder: their keys are the same content.

Host room (D4, branch `host-room`, merged into `integ-1204` with identical host files):
- Run 47331664287 (tooth X36-45, snapping ON) was cancelled by Alex after 40 minutes: `pb_l1` 73 %, but the router fell from ~13k to
  ~20 overlapping nodes and jumped back to 2,607; `pb_l2` still reported 13,600 LUT. Checked in Vivado on that run's `opt.dcp`
  (`DERIVED_RANGES`, `report_drc` HDPR): with snapping ON, `pb_l2` stayed X36-49 of rows 0-99, so the tooth was in both pblocks (400
  slices overlapping, HDPR-141). A reconfigurable edge must start on a CLB `_L` tile and end on an `_R` tile (HDPR-26). Fix (fe4d6d6fa):
  `pb_l2` = X0-15, X30-33 rows 0-99, X36-43 rows 0-49, X44-49 rows 0-99, snapping OFF for floorplan B; tooth X34-43 rows 50-99 to
  `pb_l1`. Vivado: 0 HDPR violations, 0 overlap, `pb_l2` 3,000 slices, `pb_l1` 4,850.
- a (892877a2b): the acked io buses (drv_io, gcr_io requests; drv_io, gcr_io, cw responses) are registered on the host side of the edge
  (last green host: cpu_mmcm WNS +0.065 ns on `addr_i_reg -> l2/drva/.../io_resp_reg`, route 7.45 of 9.13 ns). Every master waits for
  ack (`bus_converter.vhd`); 2 clocks more per drive/GCR access, the decoupler now also gates the request strobes.
- b (837c30901, f0e29654e): pixel clock (WNS +0.088 ns, route-dominated): the overlay line compare one register earlier, per-consumer
  copies of `f_hsm`/`f_fmt2` (DONT_TOUCH), a local reset copy for `hdmi_timing`. Bench `pixlayer` PASS.
- Review (one agent over 3528ce1a4..f0e29654e): PASS, notes only. Lint host, core:c64ref, core:null, tree, rtlchk rc 0. Host build:
  run 47347945525 (result pending).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: BUILT 12-04: host + 14 mono copies; S1 ok; host room D4 a-c (host-room run); integ-1204 builds once; board S4 open.
