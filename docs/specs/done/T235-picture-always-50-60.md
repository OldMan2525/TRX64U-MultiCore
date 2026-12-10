# T235 — The Picture list always offers every resolution at 50 Hz and at 60 Hz; the modes the screen names are marked, not the only ones

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: BUILT, MERGED into main 2026-11-17 (Alex: "merge and build"); board (S5) closed as done 2026-11-18 (shipped and in use, §5); the §5 defect (an EDID naming exactly the six TV rows read as none) is closed by the code of 2026-11-28, see D4. D4 (2026-11-27, Alex) changes the list to resolutions only: built 2026-11-28 in T259 P5 (the app half, §5). Proposed 2026-11-17.
**Repo:** TRX64U-MultiCore — the generic core application only (`coreapp/src/picture.cc` `picture_modes`, the Picture page in
`menuctl.cc`/`run.cc`, its unit `test_picture`), the manual's Picture paragraph. No gateware, no per-core C.
**Number:** T235 (TODO.md table).
**Origin:** Alex 2026-11-17, looking at the A1200's Picture list on a monitor whose EDID names no 50 Hz mode ("59.8 Hz" on every row,
foot "This screen names no 50 Hz modes; 60 Hz modes are listed."): "wouldn't it make sense to always offer PAL (50) / NTSC (60) with
the resolution? Because the monitor here at home can do 1080p50" (translated); order: "before 234".
**Depends on:** T187 D5 (the Picture list, the 8-second confirm), T107 (the mode table: 576p/480p, 720p and 1080p at 50 and 60 Hz; the PC modes at 60 Hz only, see §5).
**Milestone:** M2.

---

## §1 The problem

- **P1** The list shows only the modes the screen's EDID names (T187 D5). Many screens take 50 Hz without naming it; on them a 50 Hz
  machine (Amiga, C64 PAL, ...) can only run at 60 Hz and judders (one frame in six shown twice, T188 table).
- **P2** The person cannot tell from the list which modes the screen says it takes and which it may still take.

## §2 Scenarios

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | With an EDID that names only 60 Hz modes (the photo's screen), the list holds every resolution of the core's table at 50 Hz and at 60 Hz | `test_picture` (happy path, the function the board uses) | NAS/builder units |
| S2 | P2 | Rows the EDID names carry a mark; the others carry none and are selectable; the foot line says what the mark means | `test_picture` + ue2emu picture | units, ue2emu |
| S3 | P1 | Picking an unnamed mode applies it with the existing 8-second confirm; no confirm (black screen) reverts it, LEFT/ESC reverts it at once | `test_picture` `through_the_menu` (existing path) | units |
| S4 | P1 | With no EDID at all the list is the same full list, no row marked | `test_picture` | units |
| S5 | P1 | Board: the A1200 at 1080p50 on Alex's home monitor, picked from the list, confirmed, picture and sound | board, Alex | board |

No mutation tests (T174 D5.4).

## §3 Decision

- **D1 (Alex 2026-11-17):** the list always offers every resolution at 50 Hz and at 60 Hz; T187 D5's "only the modes the screen names" is
  replaced. The safety is T187 D5's 8-second confirm, unchanged.
- **D2 (Claude as advisor, Alex may overturn; ux-review checks it in ue2emu, Alex sees the pictures before the merge):** one row per
  resolution and rate (576p 50, 480p 60, 720p 50, 720p 60, 1080p 50, 1080p 60, the VESA rows at 50 and 60), the rate in the right
  column as today; rows the screen names carry a short mark beside the rate; the foot line explains the mark instead of "This screen
  names no 50 Hz modes"; `Auto` keeps its rule (from the screen). Only modes of the core's own table are listed.
- **D3:** generic code only (T192 D24, T213 D4: `tools/check_d24.py` rc 0); every core gets it.
- **D4 (Alex, 2026-11-27; replaces D1 and D2's rate rows; built 2026-11-28, §5):** the HDMI Picture item lists resolutions only. 50 or 60 Hz is
  the machine's (its System Mode: PAL, NTSC; T259 D8), not a choice of the HDMI output. Alex (translated): "Picture mode of the HDMI
  output suggests that I change something about the signal ... I don't change anything", "PAL/NTSC are CPU settings first". The rate
  stays on the page as information, taken from the row the gateware runs (0x4F07), not from the table, with the System Mode named
  (e.g. "1080p · 50 Hz (follows PAL)"); Alex: "Sounds more honest and easier to understand." Why: trx64u's Picture page showed
  "59.8 Hz" on every row while the monitor reported 1080p50 (the TRX64U-FW session, 2026-11-27). The likely cause is this spec's
  origin: an EDID that names no 50 Hz row makes `video_modes_resolve` (`app/video/edid.cc:308`) pick the 60 Hz row of the table while
  the gateware runs the 50 Hz one.
  Completed the same day by T259 D12 (Alex): the list is "Default from Host", "Default from EDID", then the resolutions the EDID names.

## §4 Out

- The host's F8 Picture row (T187 D5's part 2, not built there either).
- New modes or clocks; `Auto`'s choice.

## §5 Build log

**2026-11-17 - built on t235-picture-5060 (962a803fe, a0ee97294), merged into main (df06808c6) on Alex's "merge and build"; S1-S4 proven in units, S5 board open (closed 2026-11-18, below).**
- **Built (generic app only, `check_d24.py` rc 0):** the gateware-path core apps list `Auto` plus the 9 rows of the host's mode table, one per resolution and rate, the machine's rate first within a resolution; values read `<name> (<50|60> Hz)`; rows the EDID names carry `*` left of the rate, the foot line explains it (or says the screen named nothing). How a mode is applied and the 8-second confirm are unchanged. The VIC-scaler path and the firmware path of an old host keep the EDID-only list; the host's F8 page is untouched (§4).
- **Deviation from D2:** the PC modes (800x600, 1024x768, 1280x1024) exist at 60 Hz only in the mode table, so they are listed at 60 Hz only: 9 rows, not 12. A 50 Hz PC row would be a gateware row (not in this app-only spec). Alex 2026-11-17: "that is ok like this" (translated).
- **Compatibility:** the .cfg keeps the rate (only Auto's display note is cut; `settings.cc` cut every value at " (" before). `Picture=1280 x 720` still loads and takes the machine's rate; the old value `576p / 480p` no longer matches (now `576p (50 Hz)` / `480p (60 Hz)`) and falls back to Auto. A new screen that does not name the running mode still gets the best mode once; a stored unnamed choice then reads Auto for that run. REST `picture.apply` takes 0..9.
- **Evidence (builder):** `test pictfollow: PASS` (60-Hz-only EDID, unnamed pick, revert, 8-second timeout, no EDID, corrupt EDID), `test picture: PASS`, `test scale: PASS`, `test settings` rc 0, `tools/dev.sh riscv` rc 0; UI picture features A1200 and NES `2 passed, 0 failed` each; pictures (A1200, 720p): scratchpad t235/pics.
- **Render bench (fix-1117, merged e368fd485 before the push):** `tests/coreapp/render/render.cc` expects the T235 list (Auto + the 9 rows, the
  machine's rate first, `*` where the app's EDID reading names the row, the new foot lines); builder: "coreapp render: 297065 checks, 0 failed". The
  fixtures' old resolution lists (`n`, `list`), which nothing read any more, were removed after the review (the mark is the app's own EDID reading,
  tested on its own terms in `tests/coreapp/test_edid.cc`).
- **Defect (review 2026-11-17, closed 2026-11-28, see D4 below), S2 failed for one kind of screen:** an EDID that names exactly the six television rows (576p50, 720p50,
  1080p50, 480p60, 720p60, 1080p60) and no PC mode yields the mask `EDID_LIST_NONE` (`app/video/edid.h:14`, 0x01C7), which the app also uses
  for "no EDID or a corrupt one": `picture.cc:368` sets `no_edid`, so no row gets `*` and the foot says the screen named nothing. Fix: a flag for
  "no or corrupt EDID" apart from the mask. To be fixed before T235 counts as done.

**2026-11-18 - board steps closed as done (shipped and in use):** S5 (1080p50 picked from the Picture list) - the T234 board pass of 2026-11-18 ran the A1200 at 1080p50 and 720p50 (T234 §5); Alex 2026-11-18, shown these steps as open: "that is old stuff that has been running for ages, we had this already 3-4 days ago" and "tick it off in the TODOs/specs, otherwise it shows up again with some agent" (translated).

**2026-11-28 - D4 built with T259 P5 (branch `t259-p5-app`, the app half; Alex 2026-11-28: "more coding, less iterative testing").**
- **Built (generic app only; `check_d24.py` is the coordinator's run):** the Picture item of every core is `Default from Host` (value 0, the old Auto's rule: host.cfg mode, else the host's hand-over, else the best), `Default from EDID` (value 1: the resolution the
  screen flags native when the list holds it, else the best row) and the resolutions the screen names (value n + 2; `video_modes_hdmi_list`, `coreapp/src/picture.cc`). T235 D1/D2's full list of 9 rows at 50 and 60 Hz, the `*` mark, the foot line about the mark and the
  path `full_list()` / `picmodes_set_row_at` are gone; the foot line is the old one (how many modes) plus " The rate follows the System Mode: PAL 50 Hz." (`PictureModes::msys_name`). A chosen resolution runs in the machine's family (`g_msys`); the rate of a row on the page
  is the row the gateware runs (`video_gateware_row`, 0x4F07) when its resolution is the running one, else the table's row of the family.
- **Compatibility:** the first two value texts are fixed (`Default from Host` carries no note any more, so `settings.cc` writes it as it is: the cut at " (" is gone). A .cfg with `Picture=Auto` or an unknown text reads the default, value 0 = Default from Host, which is what Auto asked for. A
  .cfg with `Picture=1280 x 720 (50 Hz)` still finds `1280 x 720` (`cfgfile_label_head_equal`). REST `picture.apply` takes 0..10.
- **The page names the two defaults' modes** (`Default from Host (1920 x 1080)`): the name is for the page and the chip, never the stored text.
- **Defect of §5 (2026-11-17, an EDID that names exactly the six television rows read as none): CLOSED (2026-11-28, read in the code).** `no_edid` is its own flag, set from the EDID parse (`!ok`, `picture.cc` `picture_env_read` and the screen change), not from the mask; `fill_values` sets it only for a mask that lists no row. A valid EDID with the mask `EDID_LIST_NONE` therefore says "Your screen offers 3 modes"; the mark that made the defect visible is gone with the old list. Proof: `test_picture` `edid_six_rows`.
- **Evidence:** `test_picture: 270 checks, 0 failed` (the list, the page, the info line), render bench shared `coreapp render (shared): 11046 checks, 0 failed` (the five screens: 6, 4, 1 modes, none, corrupt; the apply and the 8-second question). The per-core copies of the picture tests were brought to the new list afterwards (T259 §5, 2026-11-28).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: D4 app built 11-28 (T259 P5), per-core tests on the new list; open: board proof.
