# T297 — A large core starts from the flash after a power cycle; a core already in the flash is not read or written again

**Status:** BUILT, merged into integration 2026-12-12 (#326, run 48915903526 green); board 2026-12-13: S2 failed with a `.txp` patch, the SD read is slow (D13, fix for 0.3.2); open: the other board steps of §5.4.
**Repo:** TRX64U-MultiCore — the host application (`host/app/lib/legacy.cc`, `host_core.cc`, `hostui.cc`), the boot ROM
(`host/bootrom/bootrom.c`) where a record of our own large cores needs it.
**Number:** T297 (registry: `TODO.md`).
**Origin:** issue #315 (Elrondo46, 0.3.1: "Slow and Strange cold start of the original FW", expected "A start like 0.3.0").
Alex, 2026-12-11, two videos of the board (translated): starting Commodore 1.2.1 after another core "totally unacceptable",
after 1.2.1 itself still slow; "Before, this was much faster ... in the direct boot it takes 8 seconds at most".
**Depends on:** T290 (the one-shot record and the ESP32 power cycle), T115 (the flash copy of a full bitstream).
**Release:** 0.3.2 (Alex, 2026-12-11, Q2).

---

## §1 The problem

Alex starts Commodore 1.2.1 from the boot menu (F1, RETURN). Measured from his videos (one frame a second, the step and the
percentage read off the start panel) and matched to the code of `legacy_stage` and `legacy_fast_arm`:

After another core (video IMG_0622, 75 s from RETURN to BASIC):

| s | what the host does | code |
|---|---|---|
| 13 | bitstream and application read from the SD card | `legacy_stage`, `sv_read` |
| 3 | flash copy compared: it holds the other core | `check_scratch` |
| 12 | bitstream read from the SD card a second time | `reread`: the copy in RAM is patched (T290 D3), so it is proven by a second read |
| 19 + 3 | bitstream written to `/Flash/legacy/fullcore.bit`, checked | `write_scratch`, `check_scratch` |
| 11 + 2 | application written to `/Flash/legacy/fullcore.app`, checked; the panel shows "Bitstream into the flash drive" again | `legacy_fast_arm`, `write_file` reports `STEP_DECOUPLE` |
| ~7 | one-shot record, ESP32 power cycle, the boot ROM starts the firmware from the flash | `legacy_fast_oneshot` |

After 1.2.1 itself (video IMG_0623, 22 s): 13 s reading and checking, 2 s, ~7 s power cycle. Both files are already in the flash
and their stamp matches; the 13 s are spent anyway.

The direct boot runs the same sequence (`direct_run` → `hc_start_sequence`, `HC_START_DIRECT`) and takes about 8 s by Alex's
measure. Its progress hook (`dr_progress`) only looks at the keys; the menu's (`progress` → `start_screen_update` →
`trx_lv_handler`) redraws the start panel up to ten times a second in the same task, and an LVGL pass on this board takes up to
2-9 s (startlog.txt: "longest pass 2030 ms", "9150 ms"). Not measured yet: the menu's and the direct boot's staging time side by
side.

Parts:
- **P1 The core is in the flash already.** The host still reads the SD card and checks under a redrawing panel (13 s of 22 s).
- **P2 The core is not in the flash.** The bitstream is read twice; the application write is shown under the bitstream's label.
- **P3 Our own large cores.** They start by IPROG from the flash copy without a power cycle; the record is armed for a vendor
  firmware only (`legacy_fast_arm`: `!cfw_vendor` refuses). Alex wants every large core started the same way.
- **P4 The start panel** redraws while the host copies, in the same task.
- **P5 One place in the flash drive.** `/Flash/legacy` holds one core (on the board now: `fullcore.bit` 1,735,605 bytes,
  `fullcore.app` 1,298,176 bytes), so nearly every change of core writes about 3 MB.

## §2 Scenarios

Names in backticks are host unit tests to be added (host app, Mac, `tests/hostapp/`); "board" is a step on Alex's board with a timed video and the
start-log line of the step. Flash operations (S1, S2, S5) get the one negative control Alex allows for flash and persistence (S5).

```gherkin
Scenario: S1 (D14, P2) the core is not in the flash: one SD read, written, no compare, no read-back
  Given a large core (a .cor) or a firmware whose stamp in the flash drive names another core (or there is none)
  When  it is started from the menu or by the direct boot
  Then  each part is read from the SD card once; it is checked against its SHA-256 only when the file was never hashed (D14: started from the browser, an entry
        changed since it was added, an entry an installer wrote without a check) and, for a patch, its application (a .txp is offered from its folder unregistered)
  And   both files are written to the flash drive with nothing compared before and nothing read back after; each one's address is taken from its cluster chain
  And   the panel shows one bar and the line "Copying core to flash..." while the files are written (D12)
  And   the stamp (identity and application length) is the last write; then S3
```
Proof: host unit `test_legacystamp` (the order read from `legacy.cc`: the decision before any read, no `check_file`, the stamp after both writes) and `test_hostcore`;
board: timed video of a core change, start-log line "staging: core copied to flash (...)".

```gherkin
Scenario: S2 (D14, P1) the core is in the flash already: no SD read of the core, no flash read, no flash write
  Given the stamp in the flash names this core and both files have the stamp's lengths, each in one run of clusters (D14: nothing is read back)
  When  the core is started (menu RETURN or direct boot)
  Then  neither the bitstream nor the application is read from the SD card (only the file's header and manifest, as cfw_probe does), no flash file is written,
        the record is armed at once and the power cycle follows
  And   the panel never says "Copying core to flash"; its line reads "Checking the flash..." (D12)
```
Proof: `test_legacyhave` (decision from a fake flash image: stamp + lengths + one run each -> "in flash"; a changed file byte does not change it, D14),
`test_hostcore` (one-shot armed with no write call); board: timed video, start-log line "core in flash: checked in N ms (bit N, app N), staged in N ms".

```gherkin
Scenario: S3 (D1 2, P3) our own large core starts by the one-shot record and the power cycle
  Given a large core of ours (cfw_vendor false) after S1 or S2
  When  the start reaches the end of the staging
  Then  the one-shot record is armed (its hand-over page: path, name, id; the start file is written before as today) and the ESP32 power cycles the board;
        the boot ROM starts the bitstream copy and the application from the flash drive with no host application in between
  And   a record or file that is not usable ends in the host menu with a note (S5), never a dead board
```
Proof: `test_hostcore` (the arm branch is taken for an own large core, the DFX path is not); board: timed video of trx64u (or the first large core in the list) from RETURN to
BASIC, the core's picture and keyboard lighting right, the LED page of the core application.

```gherkin
Scenario: S4 (D1 2) a vendor firmware (Commodore 1.2.1, a .cfw) keeps working, in both branches
  Given Commodore 1.2.1 as a .cor and as a .cfw, in the flash (1b) and not in it (1a)
  Then  both reach the keyboard-detected start of T290 and the time is that of S2 / S1; the header patch is on the copy as before
```
Proof: board, the two videos of Alex's today (IMG_0622: after another core; IMG_0623: after itself) repeated: the first 1a, the second 1b. Target stated by Alex: the
direct boot "8 seconds at most" before the power cycle; the measured values go in §5.

```gherkin
Scenario: S5 (changed by D14) a stamp that does not fit is never trusted (negative control)
  Given the stamp names another core, or is in an older format (the CRC lines of 0.3.1/0.3.2), or a flash file is missing, shorter, longer or not one run
  When  the core is started
  Then  the decision is "not in flash": the files are copied under S1, the stamp is replaced, the core starts
  And   a flash file whose bytes changed after the copy is NOT found (D14, Alex: "once hashed, it is not needed again"); a record whose files do not pass the boot
        ROM's own checks starts the host normally (T290 S5, unchanged)
```
Proof: `test_legacyhave` with a fake flash image: another identity, the old stamp format, a missing or shorter file, a file in two runs; a flipped byte gives "in flash"
(D14). Board: not required (negative control by unit only, Alex's flash rule).

```gherkin
Scenario: S6 (P4) the start panel is drawn at most twice a second
  Given any start that stages (menu, full firmware or core) 
  Then  the panel's draws, forced ones included, are at least 500 ms apart, except the first picture and the failure text
  And   a step change inside the 500 ms shows at the next draw (no step is lost: the last one is always drawn before the jump)
```
Proof: `test_hostui_start` (a fake clock and a draw counter in the bench around `start_screen_update`: 100 progress calls in 1 s give at most 3 draws);
board: start-log line "panel draws N in M ms".

```gherkin
Scenario: S7 the start log names the staging time and what was done
  Given S1 or S2
  Then  the start log has one line per start: "staging: core in flash | copied (bit N ms, app N ms) | N ms in all", also for the direct boot
```
Proof: `test_hostcore` (the line is logged through g_plat.log and recorded in startlog.txt with the outcome of the stage); board: the line in the start log of every S1-S4 video.

```gherkin
Scenario: S8 the DFX cores are untouched
  Given a core that loads through the ICAP (the six of D2)
  Then  its start has no record, no power cycle and no copy to the flash drive
```
Proof: `test_hostcore` (e.full false -> core_stage path, no arm call); board: one DFX core starts as in 0.3.1.

## §3 Decision

- **D1 (Alex, 2026-12-11, the flow, translated).** "1a) the core was not in the flash: progress bar with 'copying core to
  flash...'; 1b) the core was in the flash already: straight to 2); 2) power cycle with direct boot." Before that: "set the boot
  record in the flash from the host menu and then power cycle is great. We should do that every time, for all cores."
  Read with the code: "in the flash already" is proven by the stamp and the CRC of both files (T115 D10 guard), read from the
  flash, not the SD card; 1a reads the SD card once (the SHA-256 checked before the patch) and draws the panel at most twice a
  second.
- **D2 (Alex, 2026-12-11, the DFX cores).** "They stay ICAP but have to move; open issues for 0.3.5, one per core." The six DFX
  cores keep loading through the ICAP until each is a large core (T284 P2): #317 atari800, #318 apple2, #319 ddt_novic,
  #320 coleco, #321 ti99, #322 defender.

Design (step 1 of 2, 2026-12-11; read from the code as it stands, no product code yet):

- **D3 Where "in the flash already" is decided.** A new function in `legacy.cc` (`legacy_flash_have`) runs first in `legacy_stage`, before any read of the
  core's data from the SD card. Inputs: `CfwInfo` from `cfw_probe` (header and manifest only), the stamp file `fullcore.stm` in the flash drive, the two files
  `fullcore.bit` and `fullcore.app` in the flash drive. It answers "in flash" only when (a) the stamp's identity text equals what `legacy_stamp_text` builds from the
  manifest (`.cor`: id, bitstream length, bitstream SHA-256 and application SHA-256 (a new application with the same bitstream, as every promote makes, is another core); `.cfw`: size, mtime, offsets; a patch adds its application SHA-256), (b) each file has the recorded length and lies
  in one run of clusters (`fat_contiguous`), (c) each file, read back from the flash, has the CRC-32 the stamp records. The stamp grows by one line: the staged
  application's length and CRC-32 (`app crc XXXXXXXX len N`); the version prefix changes (`cor4`/`cfw4`), so every stamp written so far reads as "not in flash" once
  and the next start copies (as T115 D11 did). Today the application has no stamp and no CRC: it is compared against the staged image in RAM
  (`check_file` in `legacy_fast_arm`), which is why the SD read of 1.3 MB happens on every start. `direct` (trusted entry, `!e.verify`) stays the condition to trust
  a stamp: a file started once from the browser (`verify`) is read and hashed as today.
- **D4 One SD read, SHA-256 before the patch.** In 1a every part is read once from the SD card with its manifest SHA-256 as the check (`SvJob.expect_sha`), the patch
  (`bitpatch_fast`, vendor firmware only) comes after, the CRC for the stamp is taken from the patched RAM copy. The second read (`reread`, taken today whenever
  `bit_patched`, and whenever a trusted entry had no hash) goes: a trusted entry that needs a copy reads its `.cor` with the hash, because the copy is decided
  before the read (D3), not after it. A `.cfw` has no hash; its read stays the two reads inside one `sv_read` (`twice`), which is the only check it can have.
- **D5 The application is not read in 1b.** `legacy_stage` today always stages the application into DDR2 (`STAGE_APP_ADDR`) for `legacy_jump`; the fast start
  copies it from the flash file anyway. 1b stages nothing and builds the hand-over page from `CfwInfo` alone; `LegacyPlan` gets `app_in_ram` (false) and the flash
  address of the application file (from `fat_contiguous`). If the record cannot be armed or the power cycle does not go out, the fall-back (`legacy_jump`) stages
  the application then (the slow path, as today, with the note in the log). 1a reads and stages the application once, writes it, and the CRC goes in the stamp.
- **D6 Own label for the application write.** The step enum stays (five rows, the bar is STEPS equal shares, T164). `progress()` already carries a `msg`
  argument that nothing uses; `write_file` passes it ("Copying core to flash: bitstream" / "...: application") with `STEP_DECOUPLE`, and `hostui.cc` `progress`
  sets the row's label from it (`st_name[step]`), so the application write no longer reads "Bitstream into the flash drive". In 1a row 1 reads "Copying core to flash...";
  in 1b it is skipped (shows done at once). No new step number: `hostapi_flow_progress`, the REST flow and the tests keep their shape.
- **D7 Panel at most twice a second.** `UPDATE_MS` 100 becomes 500 for the start panel and applies to forced draws too (`start_screen_update(force)`: a step change
  forces a draw today, and `st_settle` forces one); the first picture, the failure text and the last draw before the hand-over stay immediate. The direct boot's
  `dr_progress` already draws nothing. An LVGL pass is measured at up to 2-9 s on this board (startlog.txt), so the draw rate is a cost, not only a look.
- **D8 Our own large cores: the host application only, no boot ROM, no host bitstream.** Read: `fast_start()` in `bootrom.c` takes everything from the record (bitstream
  address, application address and length, destination, hand-over bytes, clock bytes) and checks only ranges, the CRC of the record and the sync word; nothing in it
  knows "vendor". The one gate is in the host application: `legacy_fast_arm` refuses `!cfw_vendor(p.info)`, and `hc_start_sequence` calls `legacy_fast_oneshot` only when
  `cfw_vendor`. Both go; every `e.full` start (`.cfw`, `.ue2`, vendor `.cor`, our own large `.cor`) arms the one-shot and power cycles. Files touched by the build:
  `host/app/lib/legacy.cc`, `legacy.h`, `host_core.cc` (the branch above, the stage log line), `hostui.cc` (D6, D7), `faststart.cc` only if the record's hand-over
  limit needs it (it does not: `struct Handover` is about 500 bytes, `FSR_HAND_MAX` is 1024), tests, specs. **Not touched: `host/bootrom/bootrom.c`, `faststart_rec.h`
  (format and version stay), `host/top.v`, any bitstream.** So no host bitstream build and no boot ROM change; the record format of T290 carries it. If the board
  step shows a need in the boot ROM (e.g. the flash protection, below), that is a host bitstream build and is said before it is made.
- **D9 What an own core loses on the way, found by reading.** (1) *Wall clock:* the host's clock is software (`rtc_dummy.cc`, set by SNTP; the large core's application
  "has no SNTP"), the hand-over page carries it (`handover_set_time`, T191). After the power cycle no host application and no SNTP has run, so the page can only carry the
  time of the arming (a few seconds to ten old) or none; with the time in it the record differs at every start (one sector erase, `fw_write_faststart` writes
  equal records not at all). The stock firmware's page carries none today (T290 N2). (2) *Flash protection:* `hc_lock_flash` runs before `legacy_jump`; the boot ROM does
  not write the status registers (T290 5.8), so "Protect Flash from updates" does not reach a core started this way. (3) `hv_av_core()` and `before_jump` run in the
  host before the jump; what of them lives outside the FPGA is to be seen on the board in S3. All three are open questions, not decided here (Q3, Q4).
- **D12 (Alex, 2026-12-11, the start panel, translated: "Change the start panel generally to one progress bar and changing text in 1 line?").** The start panel of the host (every start that
  uses it, large cores and vendor firmware alike) shows ONE progress bar over the whole start (STEPS equal shares, T164) with its percent, and ONE line of text that changes with the phase
  ("Checking the flash...", "Reading the core from the SD card...", "Copying core to flash...", "Copying core to flash: application", "Handing over...", "Restarting..."), plus the hint
  "RUN/STOP or ESC stops the start" while the host can still stop it (until the hand-over step). The list of step rows with their marks and percents is gone, so there is no row to label (D6's
  row label is now the line of text) and no step 3 "check the flash file" row. The step numbers stay (`hostapi_flow_progress`, the REST flow, the tests). The fall-back read of the application after a
  failed power cycle reports under the last step (never back) with its own text "Reading the application for the start from here...". The 500 ms draw gate (D7) stays.
- **D10 The record and the start file.** The start file (`write_start_file`, config and safe choice of a converted/own `.cor`) is written before the arming as for a
  vendor `.cor` today (T290 review S6); the hand-over page in the record is `cfw_handover_page` as `legacy_stage` leaves it.

Open, one at a time:
- **Q1** How many cores the flash drive keeps (P5): measured in §5.2. Answered (Alex, 2026-12-11, translated): "One core is enough. At most two... the last one and the new one."
  **D11** The flash keeps one core, one place in `/Flash/legacy` (the design as built). Two places (the last and the new one) are the upper bound and are not built.
- **Q2** In which release. Answered (Alex, 2026-12-11, translated, asked whether T297 goes into 0.3.2): "I did say YES, please, ICAP for
  now": 0.3.2.
- **Q3** The time in the own core's record (D9 (1)): armed time (a few seconds stale, one sector erase per start) or none (the core has no clock after a power cycle).
  Decided (coordinator, technical, 2026-12-11, Alex may change it): the record carries the arming time. It needs no change of the record: the time is in the hand-over
  page (`cfw_handover_page`), which the record already carries; `legacy_stage` puts the time into the page of an own core (an own core's application has no SNTP, T191 S9) and
  leaves it out for a vendor firmware (T290 N2). The started core takes it as its clock; it is seconds stale, and the record of an own core differs at every start (one sector erase, see 5.5).
- **Q4** The flash protection for a core started by the boot ROM (D9 (2)): accept the gap as for stock firmware, or a boot ROM change (a host bitstream build).
  Decided (coordinator, technical, 2026-12-11, Alex may change it): accepted as inherited. The boot ROM does not apply "Protect Flash from updates" (T290 §5.8); not changed
  here (no boot ROM change, no host bitstream build in T297).
- **D13 (Alex, 2026-12-13, board test of `7c8be8be`): for 0.3.2 the restart with a patch and the SD read; more flash places later.** Board start log
  (`/SD/report/startlog.txt`), Commodore 1.2.1 with `Prkl_1.2.1s2p20.txp`: start #616 after another core "staging: core copied to flash (SD read 14795 ms,
  bitstream 20938 ms, application 11662 ms), 49705 ms in all"; start #617, the same core again, "core copied to flash (SD read 14674 ms, bitstream 1680 ms,
  application 12296 ms), 31013 ms in all" - S2 (in flash, no SD read) did not hold. Alex (translated): "T297 was for nothing ... starting a core feels longer
  than before 0.3.0"; "We have had this 3 times now ... core -> flash -> boot." Asked: the restart bug only, the bug and the SD read, or also more flash
  places for 0.3.2? Alex: the bug and the SD read (the read of about 3.5 MB at about 240 KB/s is to be found and made fast); more flash places (P5, Q1) later.
  The target is 0.3.0's: core from the SD card into the flash, then boot, in one pass (the direct boot took 8 s at most, §Origin).

- **Superseded by D14 (2026-12-13):** D1's reading that a copy is checked against the manifest SHA-256, D3 (c) (the CRC read-back of both files in 1b) and D4 ("a core that
  has to be read is always checked"). D14 keeps a SHA-256 check only for a file that was never hashed and for a patch's application on a copy. Note for the board:
  every miss writes both files, so switching between a patch and the plain firmware of the same entry rewrites the bitstream too (D13 measured 20.9 s for it).
- **D14 (Alex, 2026-12-13, translated): the simple path.** "core -> flash -> boot"; "once a bitstream or the app code is hashed, it is not needed again"; "testing and security
  scanning have killed MultiCore". 0.3.0's direct boot started Commodore 1.2.1 in about 2 s. Decided: the stamp alone decides, for every start (menu, direct boot, browser).
  A core whose stamp names it, with both files of the stamp's lengths and each in one run of clusters, is in the flash: no SD read, no read of the flash files, no write. A
  miss copies once: one SD read of each part, then the write; once hashed, never hashed again (a SHA-256 is computed only for a file never hashed, `verify`); no compare
  before writing and no read-back after writing. The stamp is the last write.

## §4 Deliberately out

- The DFX cores (D2): no flash copy, no power cycle; they move to large cores under their issues.
- A `.cfw` is read once and not checked (no hash exists; D14); a core that is in the flash is not read at all (D3).
- More than one core pair in the flash drive (P5, Q1, D11): one pair is what the flash keeps; two (the last and the new one) are the upper bound Alex named, not built.

## §5 Built, measured, found

Step 2 of 2 built 2026-12-11 (branch `t297-flash-start`). Step 1's design stands (§5.1-5.3 are step 1's reading and measurement). The host unit tests below ran once each
by name; no full `run.sh`, no lane loop, no emulator, no RISC-V build (the coordinator's). No boot ROM, no host bitstream, no record format change.

### 5.0 What was built (files)
- `host/app/lib/legacyhave.cc/.h` (new, pure): `legacy_stamp_text` (moved out of `legacy.cc`; prefixes `cor4` vendor / `cor4o` own / `cfw4`, an optional `patch|<sha>` line),
  the stamp file (identity, `crc XXXXXXXX`, `app crc XXXXXXXX len N`), `lh_crc32`, and `lh_decide` (the "in flash" decision over an `LhIo`). Every stamp written before has no application
  line, so it reads "not in flash" once.
- `host/app/lib/legacy.cc/.h`: `legacy_flash_have` (the glue to the flash drive) runs first in `legacy_stage` for a trusted start (`direct`); 1b stages and writes nothing and leaves
  `LegacyPlan::in_flash`; 1a reads each part once from the SD card (a .cor with its manifest SHA-256 as the check, BEFORE `patched()`; a .cfw twice inside `sv_read`; the `reread` is gone),
  then compares and writes the bitstream file and the application file (each with its own progress message "Copying core to flash: bitstream" / "...: application"), and the stamp is the
  last write. `legacy_fast_arm` no longer writes the application (legacy_stage did) and has no `cfw_vendor` gate; `legacy_restage_app` reads the application into DDR2 only when a start
  that found the core in the flash cannot cycle the power (D5). The staging also measures the longest free run of the flash drive (`fat_largest_free`, `fatwalk.cc`).
- `host/app/lib/host_core.cc`: the `cfw_vendor` gate of the arm is gone (every `e.full` start arms and cycles; a DFX start never gets there), the restage for the fall-back, one start-log
  line per start (S7).
- `host/app/lib/hostui.cc`, `drawgate.h` (new): the start panel is drawn at most every `START_UPDATE_MS` = 500 ms by `dg_due`, a step change included; urgent draws are the open, the failure text
  and the settle. D12: the panel is one line of text (the message of `progress()`, else the step's own words) over one bar with its percent and the stop hint; the step rows are gone. `UPDATE_MS` stays 100 for the format page (a
  separate constant: the spec's "UPDATE_MS 100 -> 500" would have slowed that page too). The settle logs "start panel: N draws in M ms".
- Manual 4.5.3, the Auto/Last line of chapter 4 and 8.2.5 follow. `sdk.toml` lists the new files; `tests/hostapp/run.sh` runs `test_legacystamp` (was `test_stamp`), `test_legacyhave`, `test_hostui_start`.

### 5.4 Scenarios: evidence and the board steps
Host units, each built with the compile line of `tests/hostapp/run.sh` and run once (2026-12-11):

| S | evidence |
|---|---|
| S1 | `test_legacystamp`: 29 checks, 0 failed (stamp text with the application line, prefixes; the order read from `legacy.cc`: `legacy_flash_have` < one `sv_read` of the bitstream (with the manifest SHA) < `patched` < the CRC; no `reread`; the stamp after both files). `test_hostcore`: the copied start's log line. Board step: timed video of a core change, the log lines "staging: core copied to flash (SD read N ms, bitstream N ms, application N ms)". |
| S2 | `test_legacyhave`: 74 checks, 0 failed ("in flash" only with stamp, lengths, one run, both CRCs; `lh_decide` has no source to read from the SD card). `test_hostcore`: in flash -> arm, no restage. Board step: timed video of starting a core that is in the flash; the log line "staging: core in flash (checked N ms)". |
| S3 | `test_hostcore`: 912 passed, 0 failed (an own large `.cor` arms and cycles, menu and direct; the fall-back reads the application only then). Board step: timed video of trx64u from RETURN to BASIC, picture and keyboard lighting, the LED page; Alex films, and looks at the clock of the core (Q3). |
| S4 | Board step: Commodore 1.2.1 as .cor and as .cfw, after another core (1a) and after itself (1b), the two videos of today repeated. |
| S5 | `test_legacyhave` (the negative control): a flipped first/last byte of each file, a missing, shorter or longer file, an old stamp (no application line, an old prefix), another core, a patch, a file not in one run: never "in flash"; the next stage copies (`stamp_remove`, then the write path; the removal is also read from the source in `run.sh`). Unit only (Alex's flash rule). |
| S6 | `test_hostui_start`: 16 checks, 0 failed (100 progress calls in 1 s: at most 3 draws; a held-back step is shown at the next due draw; urgent draws are not held back; the wiring read from `hostui.cc`). Board step: the log line "start panel: N draws in M ms". |
| S7 | `test_hostcore`: the exact lines for in flash and copied, for the direct boot too. |
| S8 | `test_hostcore`: a DFX start has no arm, no restage, no `legacy_*` call, no staging line. Board step: one DFX core starts as in 0.3.1. |

`check_host_cut.py`: green. Not run (the coordinator's, per the test rule): the full `run.sh`, the RISC-V build (`legacy.cc` is board code: it was reviewed by reading, not compiled here), emulator, keywalk.

### 5.5 Known limits and open points
- **No clock after the power cycle until SNTP, for a vendor firmware** (T290 N2, inherited); an own core's page carries the arming time (Q3).
- **Flash protection** is not applied to a core the boot ROM starts (Q4, inherited, T290 §5.8).
- The one-shot arming of an own core writes a record whose hand-over page holds the time, so it erases a sector at every start (a vendor firmware's equal record is not written again).
- A `.cfw` is read once, unchecked (D14). The "SD read" time of 1a is one read of each part now; the second read of 12 s in §1 is gone.
- 1b trusts the stamp and the lengths (D14); a file started once from the browser (`verify`) is read once and its SHA-256 checked, then copied.
- The board has to show: the time of 1b (§5.3 expects about 5 s + the power cycle), that the hand-over page time reaches an own core, that a power cycle with the record starts every own large core (S3); a core whose hand-over from here is needed (the fall-back) takes the slow way once.

### 5.6 Review round 1 (2026-12-11): what was fixed
- **B1** the `.cor` identity of the stamp carries the application's SHA-256 (`cor4|id|bit_len|bit_sha|app_sha`): a promote or any core-app-only change keeps the bitstream but is another core; unit case in `test_legacystamp` and `test_legacyhave` (`LH_STAMP_OTHER`).
- **M1** `stage_app` reads twice when it has no SHA-256 (a `.cfw`'s application): the stamp no longer makes one bad read permanent.
- **M2** the S6/S7 lines and "fast start not possible" go to `startlog.txt` through the platform's `record` hook (`startrec_event`), and `record_flush` writes the log before the record is armed (the power cycle wipes the RAM copy). `startrec_event`'s line buffer grew from 128 to 200 (the staging line is about 170 characters; it was cut).
- **M3** manual 4.5.6, 8.5.2, 13.2 say what the code does: the host locks the flash only when the power cycle cannot go out; the boot ROM does not apply "Protect Flash from updates" to a core started by the record (Q4).
- **L1** stale comments corrected in `legacy.h`, `legacy.cc`, `host_core.cc`, spec Q3, and `faststart_rec.h` (comment-only: `ci/code_hash.py` cuts every comment before it hashes, so no host key moves; `code_hash.py check` could not run here, tree-sitter is not installed, so this rests on its documented rule, not on a run).
- **L2/L3/L6** replaced by D12 (no step rows). The menu simulator cannot show the start panel: `tools/menusim/run.sh --host` with RETURN ends at once in `start failed: bench: no hardware` and the panel is closed, so no 480p/720p picture of the new panel exists yet; its layout (title, line, percent, bar, hint, error; panel 600x190) is to be looked at in ue2emu / on the board.
- **L5 known limit:** every start of an own core erases the guard's sector (0x21F000) once, because the hand-over page carries the arming time (Q3), so the record differs; `fw_write_faststart` erases the sector and writes the guard record back. A power loss between the erase and that write leaves "Guard: no record" in the host menu (the board still boots: the boot ROM does not need the guard record). The record could be left unwritten when only the time differs, but then the core's clock would be that of an earlier arming (minutes to days stale) and Q3 breaks, so it is kept.
- **Units, what they do not prove:** `test_legacystamp` reads the order of the staging from `legacy.cc` (text positions), `test_legacyhave` proves the decision over a fake flash and that `lh_decide` has no SD source at all. Nothing runs `legacy_stage` against a fake SD source that counts reads (it needs the board's file system, DDR2 and flash classes; a fake of them is a contortion), so "1b reads no core data from the SD card, 1a reads each part once" is proven by the code structure and the board's start-log lines (S1/S2 board steps), not by a counting unit.

- **Pipeline run 48909608414 (2026-12-12), red:** `tests/hostapp/pages_lint.sh` failed with `FAIL pages_lint: start_screen_update does not open a TrxPage` (T167 5.9): the D12
  rewrite had dropped the `TrxPage` scope of a step change. A step change (line and hint together) opens `TrxPage page(st_root, st_bar)` again; a new message within a step
  changes the one label, and a percent tick only the bar and its number, without a page change (the `TrxPage` rule in `trxview.h`). After the fix: `pages_lint: 8 overlay panels,
  all page changes through TrxPage`, `test_hostui_start` 17 checks, 0 failed. Every other apptests group of that run passed (coreapp, loader, uicore, view).

- **Pipeline run 48912635130 (2026-12-12), red:** the render bench (`tests/hostapp/render/render.cc:125`, `:148`): `page areas: start step change 0` and the start bar
  grew on 6 of 19 reports. The rig's staging (`tests/hostapp/host_rig.h`, `core_stage`) reported every 200 ms, so under D7 (at most one draw per `START_UPDATE_MS`) two of three
  reports, the step change of step 1 among them, were not drawn when the bench measured them. The rig now reports `START_UPDATE_MS` apart (one report per due draw); the gate itself
  is proven by `test_hostui_start` (S6). Local run of `tests/hostapp/render/run.sh` after the change: `page areas: start step change 3`, `overlay start: 23 reports, ... 0 foreign pixels`,
  bar fill 0 to 560 of 560 px, `render bench: 2682 checks, 0 failed`, rc 0.

- **Pipeline run 48915903526 (2026-12-12, `56e330788`): green.**

### 5.1 Read from the code (2026-12-11, no comment quoted as evidence)
- The decision to trust the stamp is `direct && stamp_matches` (`legacy_stage`); `hc_start_sequence` passes `!e.verify` as `direct`, so a menu entry (hashed when added) is trusted;
  the video's 13 s after "1.2.1 itself" are therefore not a stamp miss but what runs behind it: the bitstream file read back against the stamp CRC, then the application
  read from the SD card in full and SHA-256 checked (`ci.from_cor`, "checked on every start") and staged, then `legacy_fast_arm` compares the application file in the flash
  with that staged image (`check_file`). The application has no stamp and no CRC; that is the gap D3 closes.
- P2's second SD read: `bit_patched` forces `reread = true` (the copy in RAM is patched, the manifest SHA cannot match it), taken only after `check_scratch` found a difference.
- P2's label: `write_file` reports `STEP_DECOUPLE` for both files; `step_name_full[1]` is "Bitstream into the flash drive".
- `bootrom.c fast_start()` checks magic, version, kind == one-shot, unused word, the ranges, the CRC of header and hand-over bytes, the sync word of the bitstream copy;
  it copies the application to the record's destination, writes the clock bytes, jumps by IPROG. No vendor test anywhere in it.
- `legacy_fast_arm` and `hc_start_sequence` are the two places that say "vendor only" (`cfw_vendor`).
- Time: `rtc_dummy.cc` keeps the time as the last value set (SNTP, menu or hand-over) plus FreeRTOS ticks; the TRX64 bitstream has no seconds counter.

### 5.2 Q1 measured: the flash drive (read-only FTP listing of the board, 2026-12-11 22:5x; nothing written)
Geometry (code and `docs/c64u-flash-layout.md`): the flash drive is 0x400000-0xFE7FFF = 12,484,608 bytes = 3048 sectors of 4 KiB; FAT12 with 3041 data clusters of 4096
bytes (7 sectors of boot sector, FAT and root) = 12,455,936 bytes of data area. Config pages 0xFE8000-0xFFFFFF lie behind it and are spoken for (not drive).

On the drive now (`curl -s ftp://<board>/Flash/...`, sizes in bytes, clusters rounded up):

| path | bytes | clusters |
|---|---|---|
| legacy/fullcore.bit (the core in it now: gba) | 1,742,929 | 426 |
| legacy/fullcore.app | 1,298,176 | 317 |
| trx/hostrecovery.app (the host's recovery copy, T265) | 1,671,504 | 408 |
| html/ (api.html, index.html, openapi.yaml) | 223,540 | 57 |
| roms/ (9 files) | 249,856 | 61 |
| apps/trex_crt.u2a | 139,982 | 35 |
| menu.snap, menu.rows, boot.cfg(.bak), apps.json, trx/ and trx64u/ small files, fullcore.stm | 155,835 | 47 |

The listing sums (script over the listed sizes, each file rounded up to whole clusters): 1352 clusters in use of 3041, before the directories themselves (about 9 more).
**Sum not in use: about 1680 clusters = 6.9 MB. That is a sum, not a number that can be used**: the drive is FAT12 on FatFS, a core's file needs ONE run of
clusters (`f_expand`), and a listing cannot show where the free clusters lie. The largest free run is not measurable by FTP; it is not known today. The only runs known
to have been found are the two the current pair took: 426 and 317 clusters in one run each.

What fits, as an upper bound if the 1680 free clusters were two or three runs of the right size: one pair (bitstream + application) of the cores seen is 743 clusters (gba, on the
board) or 741 (Commodore 1.2.1: bitstream 1,735,605 -> 424, application 1,298,176 -> 317); a pair of ours is the same order (compressed bitstream about 1.7 MB, application 1.3 MB).
Counting the pair in the drive as replaceable, the drive holds at most 2432 clusters for pairs (3041 minus the 609 clusters of the other files) = **3 pairs by count, 2 if the
free space is split in two, 1 if the largest run is below 743 clusters**; hostrecovery.app (408 clusters) is not replaceable (T265). A start that has to copy a pair with no
run large enough for the 426-cluster bitstream today fails with "no free run" (`fat_no_run_text`). Q1 is Alex's. To get the real number the build logs the largest free run
(a read-only FAT walk) at every staging (S7's line); that makes the next board video the measurement.

### 5.3 Timeline against the plan (from §1, to be measured again)
Stock firmware after another core, today 75 s (13 SD read + 3 compare + 12 SD read again + 19 + 3 bitstream write/check + 11 + 2 application write/check + ~7 power cycle);
after itself 22 s (13 + 2 + ~7). The design removes in 1a the 12 s second read; in 1b the 13 s SD read and the staging, leaving (flash read of both files for the CRCs: the
measured compare of 1.7 MB took 3 s and of 1.3 MB about 2 s) + the power cycle: about 5 s + 7 s, not yet measured as one number. The measured values replace this paragraph
after the board step.

### 2026-12-13, simple path (D13, D14)
Built on branch `t297-simple` (`host/app/lib/legacy.cc`, `legacyhave.cc/.h`, `host_core.cc`):
- `legacy_stage` has no `direct` parameter: for every start `have_ident` alone gates the decision `lh_decide`. `lh_decide` reads the stamp, the two files' lengths and their cluster
  chains (`fat_contiguous`); it reads no file data (`LhIo` lost `flash_read` and `progress`; `LH_BIT_CRC`, `LH_APP_CRC`, `LH_ABORT` and `lh_crc32` are gone). Log line unchanged:
  `core in flash (...)`.
- The stamp is the identity plus `app len N\n` (no CRC lines; the boot ROM reads the one-shot record, never the stamp). A 0.3.1 stamp with CRC lines parses as "another format":
  one copy, then the new stamp.
- A miss: `sv_read` once per part, SHA-256 only when `verify` (a `.cor` against its manifest; a patch against its SHA-256), a `.cfw` once and unchecked, `legacy_restage_app` never hashes.
  Then `write_file` for each part and `locate_file` (directory entry plus FAT chain: the IPROG address and the one-run test, no data read) replaces `check_file` before and after;
  the stamp last. A file that is not one run after writing is deleted and the start stops, as before.
- Why #617 rewrote the application: not found in the code. The staging area (`STAGE_APP_ADDR` 0x03000000, 4 MiB), the part area (0x03400000) and the hand-over page
  (`HANDOVER_ADDR` 0x03EFF000, `coreapp/src/handover.h:11`) do not overlap, and `stage_sink`/`cfw_stage_copy` fill every byte of `p->stage_len` deterministically; the RAM image is the
  same at both starts. #616's own read-back had passed, so the flash file changed after it, or the 1b check refused it (the "core not in flash" line of that start would say which).
  The only change between the starts that the code allows is a writer of the flash drive running after the power cycle (the boot-ROM start does not lock the flash, Q4). D14 makes the
  question cost nothing: the stamp decides and the application file is not compared. Open for the board: the start log line "core not in flash: ..." of the next restart.
- Review (2026-12-13): `verify` now means "never hashed": the menu and the direct boot pass it when the entry's stored check does not stand (`hc_entry_hashed`, `host_core.cc`:
  the file changed since it was added, or an installer wrote the entry without a check), so a changed file is checked on its one copy. A patch's application is checked against
  its manifest SHA-256 on every copy (a `.txp` is offered from its folder unregistered too), never on a hit; `hc_patch_prepare` no longer hashes it at every start (T271 §5).
  `legacy_restage_app` checks the application only for a `verify` start. The hit path's panel line is "Checking the flash..." (D12, manual 4.5.3).
- Units: `test_legacystamp` (29 checks), `test_legacyhave` (57), `test_hostcore` (1505), each 0 failed.
