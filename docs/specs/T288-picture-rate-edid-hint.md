# T288 — The Picture page shows the rate the gateware really runs, and the picture question says when the screen's EDID does not report it

**Status:** BUILT, units PASS (2026-12-07, review fixes in); board 2026-12-07 S1, S4, S6, S8, S9 pass; open: S7 (trx64uk with the SDK release).
**Repo:** TRX64U-MultiCore — the generic core app's Picture page and picture question (`coreapp/src/picture.cc`, `coreapp/src/picmodes.cc`,
`coreapp/src/ui.cc`, `coreapp/src/uiapp.cc`), shipped to the SDK apps (trx64u, trx64uk) with the next SDK release. No gateware.
**Number:** T288 (registry: the table in `TODO.md`).
**Origin:** discussion #248 (zdooder, 2026-12-06, rc3): black screen at core start on a 60-Hz-only TV; the TV says "1080p HD". Alex, 2026-12-07
(translated): "That is a problem ... our own Samsung's EDID shows 1920x1080x60 too - ALTHOUGH the monitor can do 1080x50!" Then: "What makes sense
for now (0.3.0): we show 50 Hz, not 59 or 60 Hz. A hint 'your EDID does not report 50 Hz, do you see the picture?' in the question whether one
sees something is enough then ... For 0.4.0 an onboarding wizard is planned, there the user should set the behaviour."
**Depends on:** T222 (VIC-locked rows), T259 D12 (Default from EDID), T164 Q7 (the picture question), T170 F3 (no question at reset).
**Milestone:** M2 (0.3.0).

---

## §1 The problem

- **Who.** A person with a PAL machine (System Mode PAL) on a screen whose EDID names no 50 Hz mode; the same with a 60 Hz machine on a
  50-Hz-only screen.
- **What happens.**
  - On the VIC path (`mode_req.v`, T222) the gateware runs the System Mode's 50/60 Hz family on every request: in PAL every resolution is
    a 50 Hz row (1080p = 50.1 Hz), whatever the EDID says (Kawari session, 2026-12-07, read in `designs/c64_kawari/mode_req.v`).
  - The Picture page does not say so. Only the running resolution gets the real rate (`picture_modes`, the `grow` overwrite); the other rows
    show the 60 Hz row `video_modes_resolve(g_mask)` falls back to ("576p 59.8", "720p 59.8"). `native` comes from that 60 Hz row while the
    rate is the 50 Hz row's: "1920 x 1080 native 50.1 Hz" mixes two rows (zdooder's trx64uk page).
  - The EDID does not tell whether a screen takes 50 Hz: zdooder's Dynex names only 60 Hz and shows black at 50 Hz; Alex's Samsung names only
    1080p60 and shows 1080p50 well. So nothing can be decided from the EDID alone.
- **Parts.**
  - **P1** The page lists each row with the rate the gateware runs for it, and `native` from that same row.
  - **P2** The picture question (T164 Q7) adds a hint when the running rate's family is one the EDID does not report.
  - **P3** Every core app and the SDK apps get both (shared code, next SDK release).

## §2 Scenarios

| # | Solves | Scenario | Test (bench / board step) | Where it runs |
|---|---|---|---|---|
| S1 | P1 | VIC path, System Mode PAL, EDID with 60 Hz rows only (zdooder's EDID, #248 report): every resolution row shows ~50 Hz, the defaults too; no row shows 59.8 | unit test of `picture_modes` with that EDID; emulator picture (ux-review) | `tests/coreapp`, ue2emu |
| S2 | P1 | Same, `native`: the 1080p row is marked native only when the row the gateware runs is the native one | unit test | `tests/coreapp` |
| S3 | P1 | A core off the VIC path (it takes the 60 Hz row on a 60-only screen): the page is as before | unit test | `tests/coreapp` |
| S4 | P2 | A change to a 50 Hz mode, EDID without a 50 Hz row: the question says the EDID does not report 50 Hz and asks whether the picture is there; with a 50 Hz row in the EDID the old text | unit test of the question text; emulator picture | `tests/coreapp`, ue2emu |
| S5 | P2 | The same for 60 Hz on an EDID with 50 Hz rows only | unit test | `tests/coreapp` |
| S6 | P2 | Core start from the host (59.8 Hz) into a PAL core on a 60-only EDID: the question comes with the hint | emulator (`--handover`, the EDID of #248); board step on Alex's Samsung (60 Hz only in its EDID) | ue2emu, board |
| S7 | P3 | trx64uk built with the SDK release shows S1 and S4 | board step after the FW/Kawari build | board |
| S8 | P2 | Core start in a mode of the other family than the host's, EDID without that family: the question comes once per screen with the hint; after a key keeps it, the next start on the same screen does not ask; an EDID that names the family: no question at start | unit test of the start path; board step (Alex, C128, Samsung) | `tests/coreapp`, board |
| S9 | P2 | A change the person makes (menu, REST, web) asks as before (Q7), with the hint when it applies | unit test | `tests/coreapp` |

## §3 Decision

- **D1 (Alex, 2026-12-07).** For 0.3.0 the page shows the rate that runs (50 Hz), not 59 or 60 Hz.
- **D2 (Alex, 2026-12-07).** The hint goes into the existing question whether the picture is seen: "Your screen's EDID does not report 50 Hz -
  do you see the picture?" (wording replaced by D6). No automatic switch to PAL-60, no warning elsewhere.
- **D3 (Alex, 2026-12-07).** 0.4.0: the onboarding wizard lets the user set the behaviour.

- **D4 (coordinator, 2026-12-07, from Alex's "a hint ... is enough then").** On the VIC path the question's timeout ("the previous mode comes back")
  cannot leave 50 Hz: the gateware runs the System Mode's family on every request, so a screen that shows black stays black. For 0.3.0 the
  timeout stays as it is; a screen that shows nothing at 50 Hz needs System Mode PAL-60 or NTSC, said in the release notes' known issues and in
  #248. The 0.4.0 wizard (D3) covers the rest.

- **D5 (coordinator, 2026-12-07, from Alex's board report the same morning).** "Keep this picture?" still came on the C128 with the T170 F3 fix in
  (app `0.3.0-dev+5f1d4417`). Cause: Alex's Samsung Smart M90SF names only 60 Hz rows in its EDID (bug report of the core app, 07:34), so the host
  menu runs at the 59.8 Hz fallback row; the PAL core then moves to 50 Hz at every start (`picture_apply`, `changed`) and Q7 asks. F3 only fixed the
  start where the family already matched. Decision, from Alex's "comes at every reset and restart ... wrong too" (2026-12-06) and D2: at a core
  start the question comes only when the EDID names no row of the family that now runs and this screen (EDID checksum) has not confirmed that
  family before; a kept picture stores the confirmation in the core's settings. A change the person makes keeps asking (Q7). Scenarios S8, S9.

- **D6 (Alex, 2026-12-07: "Jo dann B").** The hint reads "Your screen does not list 50 Hz - it may still work. Do you see the picture?" (60 Hz
  likewise), the UX review's wording (it found "EDID" a term a person does not know). Coordinator, from the UX review's truthfulness finding: on the
  VIC path the timeout line says "In N s the previous resolution comes back." instead of naming the previous mode with its rate, which cannot come
  back there (D4); the REST/uic question says the same (`picture_confirm_keeps_family`).

## §4 Out

- An automatic PAL-60 switch or a decision from the EDID alone (D2: the EDID is not reliable, Alex's Samsung).
- The onboarding wizard (D3, 0.4.0).

## §5 Built

Branch `t288-picture-rate`. Unit `picture` (`tests/coreapp/test_picture.cc`): `test_picture: 389 checks, 0 failed`, `test picture: PASS` (after the review fixes of 12-07; also run and PASS: scale, ops, corefolder, media_mounts_engines, start, startfile, baseset, contrib, rest, c128, c128pic, uicore 159 checks, webnet 132 checks).

- **P1 (S1-S3).** `PictureModes::vic` (`coreapp/src/picmodes.h`), set from `g_vic_scale` in `picture_modes` (`picture.cc`, `out->vic`). `picmodes_set_row` (`picmodes.cc`) takes the row
  `picmodes_vic_row(hdmi, msys)` (the machine's family; a PC mode has only a 60 Hz row) for rate and `native`, and never sets `fallback` on the VIC path, so the fallback line
  is not shown there. Off the VIC path the code is unchanged. Tests: `vic_page_50_on_60only` (S1: every row incl. both defaults 49.0-51.0 Hz, none 59.8; S2: no native flag
  on a 60-only screen, native only on the flagged 50 Hz row of a 50 Hz screen, 60 Hz side flags 1080p60), `off_vic_page_unchanged` (S3: 59.8, native 1080p, fallback line).
  Note: with this EDID all three 50 Hz rows show 50.1 Hz (`picmodes_row_dhz` of rows 0-2 is the same raster, as in the spec's "1080p = 50.1 Hz").
- **P2 (S4, S5).** `hint_hz_for` / `g_cf.hint_hz` in `picture.cc`: 50 or 60 when `g_mask` has no row of the family the new mode runs (`new_sys`), 0 with no EDID. Text:
  `picmodes_hint_text` / `picmodes_confirm_hint` (`picmodes.cc`), line under the mode that came up. Shown by `ui_picture_question(..., hint_hz)` (`ui.cc`, `run.cc:1159`)
  and by `question()` in `uiapp.cc:994` (fixed when the question opens, so constant while it is up). `UicQuestion::text` grew 120 to 200 (`uicore/uic.h`); the longest question text with the hint is 190 characters (two 20-character mode names, the 60 Hz hint, 8 s), measured by composing `picmodes_confirm_hint`'s format with the longest names.
  Tests: `question_hint` (S4 Dynex PAL: hint; 50 Hz EDID: none; no EDID: none; S5 NTSC on a 50-only EDID: hint 60; NTSC on Dynex: none).
- **D5 (S8, S9).** Start and a person's change are told apart by the call path: the stored settings of a start go through `boot_apply_settings` (`boot.cc:115`, from
  `boot_finish`, restart, reset, media set), which now brackets `regset_apply` with `picture_auto(true/false)`; the menu, REST and the web call `regset_apply_setting`
  (`settings_ops.cc`) directly and never set the flag. `picture_start` itself clears `g_cf` (no question), so the start's question came from `boot_apply_settings` -> `op_picture`
  -> `picture_apply`. In `picture_apply` a `changed` under `g_auto` asks only when `hint_hz_for` is non-zero and `picture_screen_confirmed` is false; the mode is applied either way.
  A key that keeps a question with a hint stores the screen (`picture_confirm_key` -> `seen_store`). New settings key `Seen EDID` (an "extra" like the pad maps, no menu row,
  `Settings::extra_key`, `EXTRA_MAX` 4 to 6): value `"xxxxxxxx/50 xxxxxxxx/60 ..."`, FNV-1a of the EDID bytes (`picture_edid_id`, `PictureEnv::edid_id`, also refreshed
  at hot-plug) plus the family, oldest dropped when full. Tests: `start_and_person` (S8 first start asks with hint 50, key stores, second start silent and the mode applied,
  another core's settings ask again, a 50 Hz-naming EDID: no question; S9 person's change still asks with the hint).
- **S6 finding.** There is no question at a core start from `picture_start` (it clears `g_cf`); the question at start came through `boot_apply_settings` (D5), now gated as above.
  On Dynex-like EDIDs the first start per core and screen still asks (with the hint), then never again.
- **Open.** S4 emulator picture (ux-review), S6/S7/S8 on the board (Alex's Samsung M90SF, trx64uk and C128 with the SDK build). Review fixes 12-07: `PictureEnv::edid_id` moved to the end of the struct; with no EDID (`g_no_edid` or `g_edid_id == 0`) a start that changes the picture asks as before (D5: "No EDID: as today"), no hint, nothing stored;
  `seen_store` skips a core with no settings path (no notice). Known and harmless: a full extra list (`EXTRA_MAX`) or Auto Save Config Off/Ask can drop the stored confirmation silently, the start then asks again.
  Not run: the render bench (calls `ui_picture_question` with the old 3 arguments, default 0). The other units: see the status line.
- Review of the fix commits (2026-12-07, one agent): the VIC path's timeout line is now "the previous resolution comes back" with and without the
  hint (it named the previous mode with its rate when no hint was shown), unit case added; the longest question text is about 190 characters
  (fits `UicQuestion::text[200]`). Known: a valid EDID that names no row of the list makes `fill_values()` treat the screen as one without an EDID,
  so such a screen gets the question at every start as before D5 (no hint, nothing stored); nobody is left with a black screen.
- **UX review (ux-specialist, ue2emu with the C64U_emu session's new `c64_type` profile key and `--edid`, the #248 EDID, images of run
  47772777002; pictures in the coordinator's session scratchpad `t288ux/`).** The VIC path is c64scpu (the C128 is a frame-buffer core,
  `[video] w=640`). Seen: the core-start question at 1080p with the D6 hint and "In 5 s the previous resolution comes back.", inside the panel, no
  overlap with the foot (S4, S6 in the emulator); after RETURN `Seen EDID=FFE2142F/50` in `c64scpu.cfg` and the next start asks nothing (S8, from
  the log); the Picture list at 480p/720p/1080p frames: every row 50.1 Hz, no 59.8, no native on a 60-only EDID, now on the running row (S1, S2);
  NTSC: 59.8 Hz with native on 1080p; the C128 off the VIC path: 59.8 Hz and the fallback line as before (S3).
  - Not a T288 fault: picking 576p or 720p on c64scpu was refused in the emulator, and at 480p/720p the start's request "did not come up". ue2emu
    models `host/hdmi_modes.vh`, where only the 1080p rows are locked; c64scpu's own `cores/c64scpu/mono/host/scpu_hdmi_modes.vh` locks all seven
    rows (T222, board pass 2026-11-15). So S9 (a person's change with the hint) has its unit test only; its picture is a board step.
  - 576p/720p/1080p all show 50.1 Hz: true, every row is locked to the VIC frame (50.12 Hz).
  - Kept as is (coordinator): the foot's "LEFT/ESC BACK NOW" on the VIC path; ESC brings back the previous resolution, as the countdown line says.
  - Pre-existing, not T288: the list's foot note wraps "Hz." to a line of its own at 720p/1080p, and "Your screen offers 3 modes" counts the
    EDID's rows, not the list's. Left for a later polish.
- **Board (Alex, 2026-12-07 evening, integration `744b9e1d`, run 47792228635; his Samsung M90SF, 60 Hz rows only in its EDID):**
  - S6, S8 (C128): the first start asks once with the hint, the second start and a reset ask nothing: pass.
  - S1 (c64scpu, System Mode PAL): every resolution row shows about 50 Hz, none 59.8 or 60: pass.
  - S9, and with it S4's picture (c64scpu): a resolution change asks with the hint and "In N s the previous resolution comes back."; RETURN
    keeps it, the countdown brings the previous one back: pass. Alex (translated): "Works great - the Samsung monitor shows 1920x1080 / 50p".
  - Open: S7 (trx64uk shows S1 and S4 once the SDK release is in its build).
