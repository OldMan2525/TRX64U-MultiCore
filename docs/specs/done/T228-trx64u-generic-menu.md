# T228 — trx64u runs the generic core menu (the structure of the other cores), not its own trx64u menu

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS - integration, gate (review + ux-review PASS), gate fixes and D19 done on branch t228-int (2026-11-18, not
merged; §5 "Integration", "Gate", "Gate fixes and D19", "After the gate"); open: the row audit (S2b's first finding), then S2b again (D6) and S3 on the board. Before that: THE UI FIRST (2026-11-17, Alex); building R1-R10 since Alex's "go, I want to get it all finished" (2026-11-17, translated): the menu's place on trx64u's layer (the scale bits), R8, then the menu. Alex 2026-11-17 on the build loop (translated): "you do not build RISC-V with all tests every time, please ... really" - steps in between are checked in the menu simulator (T236) on the Mac only; the RISC-V build and the tests run once, before the merge; not on the NAS (Alex: "not on the NAS, it takes 3-5 times as long there" ... "only when I ask for it", translated): a build that is needed waits for the builder. trx64u is deactivated in the package, not deleted: `PIPELINE=false` in `release/imports/trx64u.pin` keeps it out of the release and out of the packing (ci/package.sh) until the menu is fixed. Alex (translated): "trx64u is out of the release from now on, and it is no longer built", "I do not want to load the pipeline", then "only deactivate! do not delete .. first we fix the UI, then we build the core again". Why: the S2 result in ue2emu missed the goal - the menu is drawn unscaled in the top-left part of the screen (the step pictures were cropped to 960x540 and hid it), and Home still carries the Ultimate machine commands instead of the generic core menu the other cores have. Branch t228-s2 (1debb69b3) stays unmerged, backed up as refs/backup/t228-s2. Board and docs unchanged (Claude deleted /SD/cores/trx64u.cor unasked and put back the file of package main-13c2cde9 the same hour). Earlier: IN PROGRESS (2026-11-16 night, S2 on branch t228-s2; spec 2026-11-15, Alex).
**Repo:** TRX64U-MultiCore — core app (`coreapp/cores/trx64u/menu.toml`, `coreapp/cores/trx64u*`), the import pin
`release/imports/trx64u.pin` (DESC/OPS). No gateware (the bitstream stays TRX64-Ultimate's).
**Number:** T228.
**Origin:** board 2026-11-15: trx64u.cor (bitstream u16 422f9dce, core app 60bfda79) shows the old trx64u menu layout (not the generic
logic) and every menu action takes 2-3 s. Alex (translated): "The ring is not it ... that is the old app. The ring stops in the freeze."
Asked: a) find the delay in the trx64u path, or b) move trx64u to the generic menu. Answer: "b, but the UX senior developer reworks the
menu structures ... they differ strongly from the generic approach."
**Depends on:** T212 (core menu areas, parked branch t212-core-areas), the UX concept (TRX64-Ultimate/docs/lvgl_ui_project).
**Milestone:** M2.

---

## §1 The problem

- P1: trx64u has its own menu description and code path that differs strongly from the generic structure of every other core.
- P2: actions in that path take 2-3 s (cause not measured; the ring is ruled out by Alex: it stops in the freeze).
- P3: functions only trx64u has (TRX64 features) must find a place in the generic structure.

## §2 Scenarios

- S1 UX design: the UX specialist maps every trx64u menu entry to the generic structure (keep / move / merge / drop), with ue2emu
  mock pictures; Alex decides entry by entry where it is not obvious.
- S2 build: trx64u uses the generic menu; its own entries live where S1 decided; ue2emu pictures, ux-review PASS.
- S2b Alex in ue2emu (D6): he drives the new menu himself in the emulator and approves it; only then S3.
- S3 board: menu actions on trx64u respond like the other cores (no 2-3 s); every TRX64 function reachable.

## §3 Decision

- D1 (Alex 2026-11-15): b) move trx64u to the generic menu; the UX specialist reworks the menu structure first (S1) because the
  trx64u menu differs strongly from the generic approach.

### Proposal S1 (UX specialist, 2026-11-15 - a proposal for Alex, not a decision)

**The rows below are the proposal as made; D2-D18 (§3 end) override them where they differ** (D4 no SHIFTED heading, D9/D11 no
flash save, D13 Timewarp switches on F5 tab TRX64, D16 own SID tab and "reDIP:SID" instead of "UltiSID").

**Base (read, not redone):** `TRX64-Ultimate/docs/gideon-menu-tree.md` §5-6 (Gideon's tree: objects in several places, technical grouping; target
shell Home/Library/C64/Timewarp/Tools/Settings), `docs/lvgl_ui_project/NAVIGATION.md` (area keys F1..F8, numbered tabs; trx64u today is this contract
1:1: F5 C64, F6 Settings, F7 Actions), `UI-COVERAGE.md` (settings placement table; "UI does not invent an Apply/Discard transaction"; persistence
actions stay reachable), `docs/gap-audit-gideon-app.md` (checked: no menu entry here depends on a gap row; G07 serial bus mode, G08 user port, G12
drive sound are "not supported", so their rows are settings of the app that do nothing in this core - see Q13), T212 D1-D17 (the target of the
generic cores). Inventory source: `coreapp/cores/trx64u/menu.toml` (127 nodes, 160 settings, 4 tasks, 2 media), golden `ops_trx64u.txt`.

**What the generic cores have (main, c128 pictures `t228-gen-*`):** rail Home F1, Library F3, core F5 (tabs core/Video/Audio/Input), Actions F7,
System F8; no F2/F4/F6. Home = session card + STATUS box; Audio = one Volume row; Video = Picture rows; F8 = Actions/Network/Support/Reset.
T212 (parked, decisions D1-D17) moves them on: F1 quick actions with drive rows, F5 machine only, F7 APP (settings of the app and its libraries),
F8 System with the status rows. **trx64u differs in three ways:** (1) it declares its whole area list itself (menu.toml) instead of taking the
generic skeleton, (2) it has its own copies of generic settings (Persist mounts, Enter home, Menu opens at, Home directory, Picture, Volume), (3) it has
areas no other core has (F2 Timewarp, F4 Tools, F6 Settings).

**Findings on the current trx64u menu (emulator, real app image of main 18:30, `t228-cur-*`; trx64u runs in ue2emu as a 960x540 canvas in the top-left of a 1080p frame: R7 not judged here):**
1. (R10) Settings in three places: F5 (drive, machine, I/O), F6 (TRX64, video, audio, input, network), F8 Expert (21 rows incl. machine hardware). A person looking for "bus sharing" or "REU" must know which of three.
2. (R10) Objects in several places: Eject disk / Reset drive appear on F5 side pane, F7 Quick, (F1 rows open the Library); Reset on F1 and F7; Disk state on F1, F5 side pane.
3. (R10) Information-only focusables: F8 Status (13 rows, `t228-cur-f8-status.png`), F5 side panes, F1 "Settings" jump row, F3 Online right pane "SEARCH" is empty.
4. (R3) Flat long lists: Audio 45 rows ("1-10 / 45", `t228-cur-f6-audio.png`), Network 47, F7 More 20 rows under four headings (Disk and files / Machine / Timewarp mixed: `t228-cur-f7-more.png`).
5. (R10) The foot lists R RESET, P PAUSE, E EJECT, X REMOVE on every tab, also on F8 Status, F3 Online and settings tabs (keys of the F1 context leak into others).
6. (R10) F4 Monitor owns the keyboard: pressing 2 types into the command line instead of opening Diagnostics (`t228-cur-f4-diag.png` shows the monitor with ".2" typed); the tab strip hint "1-2 TAB" is wrong on that tab.
7. (R10) Discard / Defaults / Save bar on five tabs plus Restart core / Clear config on Expert: a transaction the generic cores and the concept do not have.

**Proposed rail (text mock-up; the generic app renders this from the descriptor, no new widgets):**
```
 DIRECT                         SHIFTED
 HOME      F1   session: C64 PAL, REU 512K, Turbo 2x         TIMEWARP  F2   Timeline | Recording (ring, trace)   [core-only area]
 LIBRARY   F3   1 Browse  2 Search  3 Online                 TOOLS     F4   1 Monitor 2 Diagnostics 3 Apps 4 Streams [core-only area]
 C64       F5   1 Machine 2 Drive 3 Memory and I/O 4 Video   SYSTEM    F8   Status | Network | Device | Actions | Support | Reset
               5 Audio  6 SID   7 Input  8 Expert
 APP       F7   Hotkeys, Persist mounts, Enter home, Menu opens at, Home directory, Overlay, Splash, Auto save, Zip (T212 D6/D12)
 (F6 Settings gone)
F1 Home: [Pause / resume] [Reset] [Reload ROMs, reset] [Reboot, clear memory] / Drive A -> RETURN list (mount from Library, create blank D64/G64/D81,
         mounted: eject, swap, save as D64/G64, unlink, reset drive) / Cartridge port -> list (mount, remove, save cartridge) / Program / Save config / Load config
```
Pictures: the look is the generic app's (`t228-gen-f1-home.png` .. `t228-gen-f8.png`, c128 on main; T212's F1/F7 pictures are on the parked branch,
`b7077f8b1`). No ue2emu picture of the proposal exists: the layout comes from `menu.toml`, which is compiled into the app image (a variant needs an
app build, i.e. S2); the text mock-up above stands in. Pictures: /private/tmp/claude-501/-Users-alex-Development-TRX64U-MultiCore/0ca06245-af10-4231-a6a6-09d268feb49b/scratchpad/t228/ (not in the repository; not committed).

**Mapping table** (generated from `menu.toml` by rule, so every entry is counted once; 293 entries: keep 90, move 136, merge 56, drop 11).
"Entries" = nodes, settings, tasks and media of the descriptor; the 18 Discard/Defaults/Save bar buttons and 20 Online form rows count as entries.

| Entry group | Entries | Verdict | Target and reason |
|---|---|---|---|
| Home: Disk / Cartridge / Program rows | 3 | keep | F1 drive and slot rows (T212 D5/D9/D11: RETURN opens the slot list) |

| Home: Pause/resume, Reset | 2 | keep | top of F1 beside the machine resets (T212 D1/D17: "Reset"); Pause is TRX64-only and stays here |

| F2 Timeline: Resume here | 1 | keep | Timewarp action on its own screen |

| F4 Diagnostics: debug log, clear/save log, screen EDID, save EDID, instruction trace | 6 | keep | TRX64 developer tools (Tools area) |

| F4 Diagnostics side: Heap, Debug register | 2 | keep | developer values, only here |

| F4 Monitor: Help | 1 | keep | terminal screen help |

| F3 Online tab: form rows (Library, Name, Group, Handle, Event, Choices, Choice 1-12, Search, Clear) | 20 | keep | core-only Library tab (Assembly64/CommoServe); fix: the empty SEARCH pane on the right is an info-only box (R10) |

| F8 Status: Application (Build), ROMs, Libraries | 3 | keep | generic F8 Status (T212 D3/D7) |

| F8 Status: Board, Uptime, SD card, USB sticks, Flash, USB mouse/keyboard | 8 | keep | device status, kept in F8 Status (trx64u-only content in the generic section) |

| F8 Status: Keys and help | 1 | keep | Q6: a row that opens help; generic cores have none |

| Palette definition (hidden) | 1 | keep | stays hidden |

| Audio mixer: volumes, pans, speaker (22) | 22 | keep | F5 Audio tab, sections Volumes / Pan / Speaker (R3: grouped) |

| Input: joystick, mouse (6) | 6 | keep | F5 Input tab (hotkeys come from the generic F7 APP) |

| Machine (Fast reset, Kernal / Basic / Char ROM) | 4 | keep | F5 first tab (the machine) |

| I/O (cartridge preference, REU x5, Ultimate audio map, UCI) | 8 | keep | F5 tab Memory and I/O (core-only hardware) |

| Media slots: Program, Drive A (descriptor entries) | 2 | keep | slot rows on F1 |

| F7 More: Reboot clear memory, Save C64 memory, Save REU memory | 3 | move | F1 top, machine actions beside Reset (Q3) |

| F7 More: Power cycle, Power off | 2 | move | F8 System > Actions (device action, not a session action) |

| F7 More: Create folder | 1 | move | F3 Library (file action where the folder is shown; concept: Library -> Manage) |

| F7 More: Timewarp actions (start/stop recording, marker, clear markers, back to live, save frame, save ring) | 7 | move | F2 Timewarp > Timeline (concept: Timewarp is one visual task, not entries in the action list) |

| F4 Diagnostics: apps (Cartridge dumper, inspector, Flash cartridge, Softboot, Unzip) | 5 | move | Tools > Apps tab (concept NAVIGATION: Tools 4 Apps); they are launchers, not diagnostics |

| F6 Network: Ethernet / MAC / Wi-Fi status rows | 5 | move | F8 System > Network (device status next to the WiFi row) |

| F6 Network: start/stop VIC, audio, debug stream (6) | 6 | move | Tools > Streams (concept: Tools 5 Streams; the action sits beside its settings) |

| TRX64: Freeze mode, Turbo control, CPU speed, Save changed cartridge | 4 | move | F5 machine (tab "TRX64": machine behaviour only the TRX64 core has; T212 D8 puts CPU speed in F5) |

| Drive A settings (Drive, Bus ID, swap delay, reset with C64, freeze in menu) | 5 | move | F5 machine, section Drive (F5 Drive A tab becomes a section/tab of the machine) |

| SID: sockets (14) and UltiSID (8) | 22 | move | F5 Audio tab, sections SID sockets / UltiSID, or a tab of its own (Q10) |

| TRX64: Overlay transparency, Splash, Auto save config | 3 | move | F7 APP (settings of the menu/app, T212 D6) |

| Expert: DMA ID, bus mode and sharing (4), GAME/EXROM, burst, serial bus mode, badline, SuperCPU detect, user port power (12) | 12 | move | F5 machine, tab Expert/Hardware (machine hardware, not system; today wrongly under F8) |

| Drive: Leave menu on mount | 1 | move | F7 APP (menu behaviour, not drive hardware) |

| Drive A extras (extra RAM, GCR align, GEOS, track twist, SpeedDOS cable, 1541 ROM) | 6 | move | F5 machine, section Drive (Drive extras) |

| Expert: Power on after power loss, Wake on Wi-Fi, LED select top/bot, Colour scheme | 5 | move | F8 System, section Device (system, not machine) |

| TRX64: Timewarp ring, Instruction trace | 2 | move | F2 Timewarp (Q7: or F5 tab TRX64) |

| Network: Ethernet (5), host/services (9), time (5), FTP hosts (24) | 43 | move | F8 System > Network, sections (not machine; today F6) |

| Streams: stream targets and debug mode (4) | 4 | move | Tools > Streams (Q11) |

| Home: RAM expansion / Turbo / Video state rows | 3 | merge | the one machine-info line from the descriptor (T212 D13/D15), e.g. "C64 PAL, 512K REU, Turbo 2x" |

| F5 side pane: Eject disk, Reset drive | 2 | merge | drive slot list on F1 (T212 D5: mounted drive -> eject, reset drive) |

| F7 More: Insert blank disk, Unlink disk | 2 | merge | drive slot list (T212 D5: create blank / mounted actions) |

| F7 Quick tab (7 actions) | 7 | merge | each action goes to its object: drive slot list (swap, eject, reset drive), F1 top (Reset, Pause, Reload ROMs, reset), cartridge slot list (remove); the Quick tab goes (T212 D2/D5/D11/D17) |

| F7 More: Save cartridge | 1 | merge | cartridge slot list (T212 D9: "save battery/backup RAM now" belongs to the slot) |

| Settings bars: Discard, Defaults, Save (5 tabs) | 18 | merge | see Q4 - the generic app has no transaction (live apply, config autosaved per core); Defaults -> F8 "Reset to host defaults" |

| F8 Expert bar: Restart core | 1 | merge | generic F8 Actions "Restart core"/"Reload core" |

| F8 Expert bar: Clear config | 1 | merge | generic F8 Reset "Reset to host defaults" (D11: no flash, no own row) |

| F4 Diagnostics: Bug report | 1 | merge | generic F8 Support "Bug report" |

| F4 Diagnostics: System information | 1 | merge | F8 Status (same content) |

| F4 Diagnostics side: Board, Up for | 2 | merge | F8 Status (Board, Uptime are listed there too: redundancy, R10) |

| F8 Status: WiFi | 1 | merge | generic F8 Network "WiFi" row |

| Drive: Persist medium mounts | 1 | merge | generic F7 APP "persist mounts" (T212 D1; one row for every core) |

| Video: System mode, HDMI scan resolution, scan lines, analog/digital mode, colour clock | 6 | merge | F5 Video tab together with the generic Picture/Scale/Smooth rows (Q8: System Mode vs generic Picture) |

| Audio: Volume master | 1 | merge | generic F5 Audio "Volume" (one volume row; Q9) |

| Expert: Enter home on startup, Menu opens at, Home directory, Filename overflow squeeze | 4 | merge | generic F7 APP (T212 D1/D6; same rows in every core) |

| Tasks: Save disk as D64/G64, Create blank D64/G64 | 4 | merge | drive slot list (T212 D5: create blank, save disk as) |

| Home: "Settings" jump row | 1 | drop | a row that only jumps to F5 is an info/jump row; the rail already has F5 (R10) |

| F5 side panes: Disk, Machine, Video, Turbo, Cartridge states | 5 | drop | read-only copy of values shown on F1 / in the row itself (R10 redundancy, R5) |

| F7 More: group headings (Machine, Power, Timewarp, Disk and files) | 4 | drop | the tab goes; the headings have nothing left to head |

| F8 Status: Core | 1 | drop | top bar and Home already say it (T212 D7) |


Net effect: F7 Quick and More, F6 Settings, F5 Media sets and F5 side panes disappear as places (their entries are merged into F1 drive lists, F5, F7 APP, F8
or the two core-only areas); the settings of the machine are in one area (F5), the app's in F7, the device's in F8.

**Open questions (Alex; each with the options, my recommendation first):**
- Q1 Target: build trx64u on T212's structure (F1 drive rows, F5 machine, F7 APP; T212 is unmerged, so S2 depends on merging it) or on main's present generic (F1 session+STATUS, F5 tabs, F7 Quick)? Recommended: T212 (your D1-D17 already decided it).
- Q2 Rail: keep F2 Timewarp and F4 Tools as core-only areas, dissolve F6 Settings into F5/F7/F8? Or move Tools under F8 and Timewarp under F5?
- Q3 "Reboot, clear memory", "Save C64 memory", "Save REU memory": F1 top beside Reset (recommended), F8 Actions, or F5 machine?
- Q4 Discard/Defaults/Save: drop (live apply, config autosaved as in the other cores; "Defaults" = F8 "Reset to host defaults") or keep one "Save to flash" row for the flash-stored settings (concept: persistence actions reachable from every settings page)?
- Q5 "Clear config" (erases the flash config): its own F8 row under Reset, or the same as "Reset to host defaults"?
- Q6 "Keys and help": add to every core's F8 (recommended; one help screen of hotkeys), keep trx64u-only, or drop?
- Q7 "Timewarp ring" and "Instruction trace" switches: on F2 Timewarp (recommended, the object is there) or F5 tab TRX64?
- Q8 Video: trx64u's "System mode" (PAL/NTSC family) and the generic Picture/Scale/Smooth rows (T222 made the VIC path's Picture family the System Mode's): one merged set or both listed?
- Q9 "Volume master" and the generic "Volume": one row (recommended; master is the generic one) or both?
- Q10 SID sockets and UltiSID (22 rows): sections of the F5 Audio tab or an own F5 tab "SID" (recommended, Audio then has 3 sections: Volumes / Pan / Speaker)?
- Q11 Stream settings and start/stop: Tools > Streams (recommended, concept) or F8 Network?
- Q12 "Unzip" launcher: Tools > Apps or F7 APP (T212 D6: libraries install their own settings there)?
- Q13 Rows whose function the gap audit says this core does not serve (Serial bus mode G07, Burst mode patch G07, UserPort power G08, drive volume G12): hide them (menu is a whitelist) or keep? Needs a check on the board/in the bitstream first; not decided here.
- Q14 Network (43 rows incl. FTP hosts 1-4 x6): one F8 Network tab with sections, FTP hosts opened from one row as a page (T187 D2 page route; recommended)?

**Not checked:** F2 Timeline and F3 Search/Browse pictures were produced but not judged (their content is unchanged by the mapping); no 480p/1080p variants
(trx64u has no scaled emulator mode, `ux-review` §7); the board; whether every proposed F5 tab fits the 480p row count (S2 renders it).

### Q2 mock-ups (UX specialist, 2026-11-15 - a proposal for Alex, not a decision)

Constraint (Alex via coordinator): Timewarp and Monitor are overlays over the running C64 and keep the style of the TRX64G build
(Gideon's app on the TRX64 bitstream); the mock-ups decide only from where they are reached. Reference for the overlays: the manual
images `TRX64-Ultimate/docs/manual/img/timewarp-bar.png` and `trxmon-start.png` (manual 06-monitor.md, 07-timewarp.md), used
unchanged in `overlay-timewarp-trx64g.png` / `overlay-monitor-trx64g.png` (the monitor 1280x800 fitted into 960x540 with side bars,
same for all variants). The menu pictures are static drawings in the app's look (colours sampled from `t228-gen-*`, Verdana instead of
Montserrat), not app renders; generator `/private/tmp/claude-501/-Users-alex-Development-TRX64U-MultiCore/0ca06245-af10-4231-a6a6-09d268feb49b/scratchpad/t228/q2/mock.py`. Pictures in /private/tmp/claude-501/-Users-alex-Development-TRX64U-MultiCore/0ca06245-af10-4231-a6a6-09d268feb49b/scratchpad/t228/q2/ (not in the repository).
Facts used: trx64g reaches Timewarp via C64 Machine > Timewarp (Freeze menu) and the monitor via Developer > TRX64 Monitor or C= O;
trx64g apps add entries to context menus of their file types (trex_crt: "Write to Cartridge" on .crt; unzip on .zip; softboot on
.cfw/.ue2/.u64) and to C64 Machine (Dump Cartridge, Cart Inspector, Flash Cartridge).

| Variant | Where things land | Pictures |
|---|---|---|
| A: rail F1 Home, F2 Timewarp, F3 Library, F4 Monitor, F5 C64, F7 APP, F8 System | F2/F4 open the overlay at once (as today); cartridge tools, Softboot, Unzip = F7 APP tab "Apps"; streams in F8 Network | a1-rail-timewarp, a2-rail-monitor, a3-f7-apps, a4-f8-streams |
| B: standard rail only (F1/F3/F5/F7/F8) | Timewarp + Monitor = rows on a new F5 tab "Debug" (RETURN opens the overlay; ring/trace switches beside them); cartridge tools + Unzip in F7 APP tab "Apps"; streams in F8 Network | b1-rail, b2-f5-debug, b3-f7-apps, b4-f8-streams |
| C (recommended): standard areas + a rail group "Over the C64" (Timewarp F2, Monitor F4); apps dissolve into their objects | cartridge tools in the F1 cartridge-port list; Unzip (and Softboot, Write to Cartridge) in the Library context menu of the file; streams = F8 tab "Streams"; F7 APP stays settings only | c1-rail, c2-f1-cart, c3-f3-library-zip, c4-f8-streams |
| all | the overlays | overlay-timewarp-trx64g, overlay-monitor-trx64g |

Verdicts (skill R-rules):
- A: PASS with findings. Keeps today's keys (F2/F4 muscle memory, one key = overlay). R10: F2/F4 look like areas but have no screen to
  stay in, they are launchers beside real areas (the rail mixes two kinds without saying so); F7 "Apps" mixes launchers into the
  area that T212 D6 made the home of app settings (R4/R10: settings and actions in one area), and the cartridge tools are far from
  the cartridge slot (R10 redundancy/object rule).
- B: FAIL on structure. F5 is "machine settings only" (R4); "Open Timewarp / Open Monitor" are two focusable launcher rows in a
  settings area (R10), the overlay hotkeys are lost or hidden, a key that took one press now takes F5, 7, RETURN. The ring/trace
  switches on that tab are fine (Q7) - they can go to the F5 TRX64 tab without the launchers. Apps in F7 as in A.
- C: PASS with findings. One purpose per area holds: F7 = app settings, F1 = session and slot actions, F3 = file actions, F8 =
  device incl. Streams. The group heading names what Timewarp/Monitor are (overlays), keeps F2/F4, costs one rail group (R11:
  all-caps heading has a reason: it separates launchers from areas). Findings: the cartridge tools sit under "Cartridge port" and
  are visible with an empty slot (they work on the real cartridge in the port, not on a mounted file: label them so; trx64g
  has the same entries under C64 Machine); Softboot and Write to Cartridge on .cfw/.crt not drawn (same mechanism as Unzip); an
  app whose menu entry moves into context menus needs the descriptor to allow it (S2).
Recommendation: C. Fallback A if the group heading is not wanted (then drop the apps tab from F7 and use C's placement anyway).
Questions for Alex (one per line, ask one at a time): Q2a rail group "Over the C64" for Timewarp/Monitor, or plain rail entries as in
A? Q2b cartridge tools next to the cartridge port (F1), or in one place "Apps"? Q2c Streams as own F8 tab, or inside F8 Network?
Not checked: no app render (menu.toml compiled into the app); overlays not driven from the menu; 480p/1080p; the monitor's 80x40
overlay was fitted from a 1280x800 manual picture, so its scale on the real 960x540 canvas is not shown.

- D2 (Alex 2026-11-15, Q1): a) build trx64u on T212's structure (F1 drive rows, F5 machine, F7 APP); T212 has to be merged first.

- D3 (Alex 2026-11-15, Q2a, after the mock-ups c1 / a1): variant A for the rail - Timewarp F2 and Monitor F4 as plain rail entries,
  no group "OVER THE C64" ("the 2nd is better"). The overlays keep the TRX64G style unchanged.
- D4 (Alex 2026-11-15, translated: "can the stupid SHIFTED go away"): the rail has no "SHIFTED" heading. The rail is generic, so this
  applies to every core's menu, not only trx64u.

- D5 (Alex 2026-11-15, Q2b, after mock-ups c2 / a3): "Apps ... but not everything (!) the port belongs to F1, TRXCRT to Apps"
  (translated): the cartridge PORT actions (mount, remove, save the cartridge in the port) stay at the cartridge port on F1; the
  TRXCRT cartridge tools (dump, inspect, flash cartridge) are an app and go to the "Apps" tab of F7.

- D6 (Alex 2026-11-15, translated: "in any case I want to test it as a human in the emulator first, before it goes out"): after S2 is
  built, Alex tries the new trx64u menu himself in ue2emu (S2b) before any board test, package or release.

- D7 (Alex 2026-11-15, Q2c): Streams (start/stop and their targets) are a section inside the F8 tab "Network", not an own tab.

- D8 (Alex 2026-11-15, Q3a, after mock-ups q03a-c: "a fits, you can make tabs there too", translated): "Reboot, clear memory",
  "Save C64 memory" and "Save REU memory" go to F1 Home, top, beside Reset. F1 may get tabs of its own when it grows.
- D9 (Alex 2026-11-15, Q4a, after mock-ups q04a/b): the Discard / Defaults / Save bar goes; every change applies at once and is
  saved by itself (as in the generic cores). Defaults: F8 > Reset.
- D10 (Alex 2026-11-15, translated: "saving configs and mounted media like the other cores must go in too!"): trx64u saves its
  settings and its mounted media the same way the generic cores do (same mechanism, same "Persist mounts" behaviour); S2 must build it.
- D11 (Alex 2026-11-15, Q5, translated: "we do not save to flash! and nothing is erased in flash there either!!! Reset to host
  defaults is the right one"): F8 > Reset has "Reset to host defaults" only, no "Clear flash config" row. The menu writes and erases
  nothing in flash; settings are not stored in flash (under the MultiCore host; a standalone install may keep a flash cfg, DC13).
- D12 (Alex 2026-11-15, Q6a, after mock-ups q06a-c): "Keys and help" is a row in F8 > Support in every core (generic), beside
  Bug report and About.
- D13 (Alex 2026-11-15, Q7a, after mock-ups q07a/b): the Timewarp ring and Instruction trace switches go to F5 C64 > tab "TRX64",
  section "Recording". The Timewarp overlay stays unchanged (D3).
- D14 (Alex 2026-11-15, Q8a, translated: "A; but only show what the core really can, no longer what was in Gideon's"): the
  Video tab has two sections, "Picture" (System mode, Picture, Scale, Smooth) and "Output" (HDMI). General rule for the whole
  menu: a row is shown only when the trx64u bitstream really implements it; rows copied from Gideon's menu that do nothing are
  dropped. This also settles Q13 (option a). S2 checks every row against the bitstream/app code before keeping it.
- D15 (Alex 2026-11-15, Q9a, after mock-ups q09a/b): one "Volume" row; "Master volume" is merged into it.
- D16 (Alex 2026-11-15, Q10a: "a! But we no longer call it UltiSID please .. with us it is called reDIP:SID", translated): the SID
  sockets and the emulated SIDs get an own F5 tab "SID"; Audio keeps volume and pan only. Every label says "reDIP:SID", never
  "UltiSID".
- D17 (Alex 2026-11-15, Q12a, translated: "a .. and CURSOR RIGHT does the same as elsewhere in the file system, it goes in. So in
  folders AND zips"): Unzip is in the Library menu of the .zip (RETURN). CURSOR RIGHT enters a .zip like a folder (browse its
  contents), the same key that enters a folder.
  - Moved to T202 (Alex 2026-11-17, asked with three options: D17 to T202 / build zip reading in T228 / settle T202 first: "D17 zu T202"):
    the core Library has no zip reading at all (only the Unzip app, which unpacks a whole archive). T228 is finished and merged without
    D17; browsing a .zip is built once, generically, for the host F3 and the core Library in T202.
- D18 (Alex 2026-11-15, Q14a, after mock-ups q14a/a2/b): F8 Network is one tab with sections (WiFi/Ethernet, Services, Streams
  per D7); "FTP hosts" is one row that opens a page with the hosts (BACK returns).
- D19 (Alex 2026-11-17, translated: "a task for later: the documentation must be updated then, both its content and the pictures"): after S2,
  the manual pages that show the core menu get new text and new ue2emu pictures of the built menu (docs/manual, e.g. 11-cores.md and its
  `img/core-*.png`). Part of T228, before it counts as done.
- Q11 needs no answer: D7 decided it. Q13 is settled by D14.
- All S1 questions Q1-Q14 are answered (D1-D18). Next: T212 merges (D2), then S2 is built, then Alex tests in ue2emu (D6).

### Restart 2026-11-17: the generic app 100 %, the TRX64 extras fitted in (Alex)
Alex 2026-11-17 (translated): "I want you to apply the generic APP 100 % to the TRX64U first. And then we fit the 'remaining' functions into the categories and the layout. Not the other way round. Make a concept." Concept page (discussion, not decided as a whole): (internal page) Rules it applies: T205 D1, T212 D1-D17.
- **R1 (Alex 2026-11-17, Q1, shown three pictures):** "F1 + Hotkey": the generic layout has no F2 and no F4; Timewarp and Monitor are each opened by one F1 row under the two reset rows ("Timewarp...", "Monitor...") and by a hotkey on F7 > Hotkeys. Rail: HOME F1, LIBRARY F3, C64 F5, APP F7, SYSTEM F8.
- Alex 2026-11-17: "and now make mocks with LVGL for every category + tab and put them on the page, a click dummy" (translated).
- **R2 (Alex 2026-11-17, Q2):** "to F8 as 'restart core'" (translated): "Reboot, clear memory" is no row of its own; on F8 it is the generic "Restart core" row under Actions.
- **R3 (Alex 2026-11-17, Q3):** "Save REU memory -> OUT; Save C64 memory -> out, for that we have the .c64re with the Save" (translated): both rows leave the menu; the C64's memory is saved with the .c64re state save.
- **R2b (Alex 2026-11-17):** "Pause / resume" (`machine.pause_toggle`, from Gideon's "C64 Machine > Pause / Resume") leaves the menu: "Raus" ("out"). The Timewarp overlay (the ring UI) stays as it is today.
- **R4 (Alex 2026-11-17, Q4, shown three pictures):** "one tab C64": F5 C64 has one core tab "C64" with headings (Machine, Drive A, Drive extras, TRX64, Recording, Expansion, Hardware), then Video, Audio, Input - as every core (T205 D1).
- **R5 (Alex 2026-11-17, Q5):** "in the Audio tab, but as a group to fold open" (translated): the SID rows (SID sockets, Emulated SIDs) move into F5 > Audio as a group that opens. The generic menu has no fold-open group today (only rows that open a page, e.g. Hotkeys >); how it is built is asked next.
  - **R5b (Alex 2026-11-17, shown two pictures):** "page like Hotkeys >": two rows at the end of F5 > Audio, "SID sockets >" and "Emulated SIDs >", each opening a page with today's rows of that group (the existing page pattern, no new menu code).
- **R6 (Alex 2026-11-17, Q6, shown three pictures):** "F8 System, pages": F8 keeps one tab "System" like every core; under the heading Network stand WiFi and rows that open a page each: "Network settings >" (DHCP, IP, host name, services, time), "Streams >" (VIC, audio, debug) and "FTP hosts >" (D18).
- **R7 (Alex 2026-11-17, Q7, shown three pictures):** "out": the Device rows (Power on after power loss, Wake on Wi-Fi, LED select top/bottom, Color scheme - Ultimate firmware settings via `u64.fx_power` / `ui.fx`) leave the trx64u menu; F8 has no Device tab.
- **R8 (Alex 2026-11-17, Q8, "we have Bug report in F8 normally" ... "yes", translated):** the Diagnostics rows (Debug log, Clear/Save debug log, Heap, Screen EDID, Save EDID, Debug register) leave the trx64u menu; the generic F8 "Bug report" (`coreapp/src/corereport.cc`, already: versions, configuration, media, the core's registers, the log) also writes the heap and the screen's EDID - for every core.
- **R9 (Alex 2026-11-17, feedback on the click dummy; replaces R4's single core tab):** "F5 (C64): tab 1 is too much. Split TRX64 + Recording into an extra tab 'TRX' and the cartridge section to 'Expansion'", then, shown two pictures, "own tab Expansion" (translated): F5 C64 = tabs C64 | TRX | EXPANSION | VIDEO | AUDIO | INPUT. C64: Machine, Drive A, Drive extras, Hardware (DMA ID, bus mode, badline, SuperCPU detect). TRX: TRX64 (Freeze mode, Turbo control, CPU speed) and Recording (Timewarp ring, Instruction trace, Save frame, Save the ring). EXPANSION: Cartridge (preference, save changed cartridge, GAME/EXROM, bus sharing ROMs/I/O1/I/O2/interrupts), REU (on, size, preload, image, offset), Ultimate audio, UCI.
- **R10 (Alex 2026-11-17, click dummy F5 > Input):** "can we build in the USB gamepad logic here like on the Amiga? So that a pad via USB or controller can be used as a joystick, in port 1 or 2" (translated): F5 > Input gets a USB pad/controller as joystick, port 1 or 2. Notes: this is the generic pad service of T156 (`coreapp/src/pad.h`, `pad.cc`, `padwiz.cc`): a core declares a `PadSpec` (the register of each player, its button names, the default map) and gets USB pads and "Map buttons"; NES, SNES, Neo Geo, PET (T216) and the Amiga (T225) use it. Alex 2026-11-17: "SNES, NES and NeoGeo use that too?" - yes. For trx64u the same declaration; Read 2026-11-17: the TRX64-Ultimate gateware has it - `designs/c64_basic/ultimate_sys.vhd` (T38), I/O page 3, offset 0x30 = port 1, 0x31 = port 2, bits 4:0 up, down, left, right, fire written active low (inverted into `app_joy1`/`app_joy2`, OR-ed with the physical ports in `app_input.v`): no gateware change, the app writes them (WASD through `u64.fx_misc` stays as it is).
- **R11 (Alex 2026-11-17, shown three foot lines):** "new, short": the foot of a core menu list (every core, T212 D16) reads "UP/DOWN CHOOSE   RETURN DO IT   ESC BACK" plus the core's letters and "+/- PAGE"; no "F1-F8 AREA" and no "1-N TAB" (the rail and the tab strip show them).
- **R12 (Alex 2026-11-17, shown three pictures):** "leave the button out": Home draws the "F3 Library" button only where its rows leave room (the A1200 at 480p has none); the key F3 still opens the Library.
- **R13 (Alex 2026-11-17, shown two pictures):** "leave the hint out": F3 Search keeps its field on one line; where it does not fit (480p) the idle hint gives way, the status line still says how to type; 1080p unchanged.
- **R14 (Alex 2026-11-17, asked about the heading over the SID page rows):** "in the Audio menu it should be called reDIP:SID ... when it is about the interface functions between DE00 and DFFF (UltiSID on/off), then still UltiSID" (translated): F5 > Audio's heading over "SID sockets >" and "Emulated SIDs >" reads "reDIP:SID"; rows about the UltiSID's I/O interface ($DE00-$DFFF) keep the name UltiSID.
- **R15 (Alex 2026-11-17, shown three pictures):** F5 > Expansion's last block (Ultimate audio, UCI) stands under the heading "ULTIMATE".
- **R16 (Alex 2026-11-17, shown three pictures):** R1's hotkeys default to CTRL+T (Timewarp) and CTRL+O (Monitor, as trx64g's C= O); both can be learned anew on F7 > Hotkeys.
- **R17 (Alex 2026-11-17, R2 follow-up, "yes, clear the RAM"):** F8 "Restart core" restarts trx64u with the C64's RAM cleared, as the removed "Reboot, clear memory" did (`machine.clear_reboot` with `ram_memonly`); generic: a core declares in its TOML whether a restart clears its RAM.
- **R18 (Alex 2026-11-18, shown the heading in capitals and in the brand spelling, pictures question-redip-A-caps / -B-brand):** "reDIP, so branding please" (translated): F5 > Audio's heading reads "reDIP:SID"; a brand keeps its spelling inside the capitals of headings, tabs and chips (R14 stands).
- **R19 (Alex 2026-11-18, asked whether F8 "Power cycle" is a real power cycle and what "Return to host" does):** "To keep it consistent with MultiCore it should be called 'Return to host' for a build with MultiCore" (translated). Facts given to him: "Power cycle" sends the ESP32 control module `CMD_MACHINE_REBOOT` (the board goes off and on, the FPGA then loads the host from flash 0); the other cores' "Return to host menu" is an ICAP IPROG with the T135 D3 return marker in the hand-over page (power stays on, the host shows its menu and does not start its default core); trx64u's bitstream has no ICAP. Asked whether the name alone is enough (after a power cycle no marker survives, so a host with direct boot starts its default core) or the way back must end in the host menu like the other cores', Alex the same morning: "return to host vs power cycle: leave it as it is for now" (translated): F8 keeps "Power cycle" and "Power off" under every host; no rename, nothing built for R19 now.
- **R20 (Alex 2026-11-18, after the row audit and TRX64-Ultimate's answer, `docs/ui/trx64u-row-audit-2026-11-18.md`):** "unser Menu darf nur
  zeigen was der Code kann" and, for the rows our app gets wrong, "reparieren. das muss ja funktionieren wenn es da steht" (translated:
  "our menu may only show what the code can do"; "repair. It has to work if it is there"). What the bitstream cannot do leaves the
  menu (values, rows; TOML); what our app gets wrong is repaired; TRX64-Ultimate changes nothing. D24 exception (same decision): the
  repairs may grow trx64u's own files (`coreapp/cores/c64.cc`, `c64_cart.cc`, `cbm1541.cc`, `coreapp/src/trx64u_ops.cc`, `u64cfg.cc`,
  `ring.cc`, `ringfile.cc`, `ringops.cc`), one ledger exception line each ("T228 R20"); the code of the 49 removed rows goes at the same
  time. Per row of the audit's PARTIAL list:
  - Out, the bitstream cannot: 30 and 33 the value Both (33 also External), 34 GeoRAM Mode, 35 16 MB, 36 PAL-60/L and NTSC-50/L, 44-45
    $DE00-$DFE0, 46 Joystick input with the J hotkey, 51 Board; 31-32 bus sharing only with preference Manual; 47 (no keyboard mask in
    the bitstream: the C64 also sees a hotkey's keys) said in the manual.
  - Labels: 52-56 Ethernet; 58 the password is the FTP login; 50 Keys and help without C= R/Z/B/K and the power-on line, with CTRL+R.
  - Repaired: 1/7 the program name cleared at every reset; 2 the REU in the machine line only when it is on; 3 Reload ROMs puts the
    chosen ROM files back; 22-24 and 26 a ROM row takes effect at once, also back to built-in and 1541.rom; 6 the REU back after an
    eject; 20 Set as 1541 ROM stores the choice; 25 Reset drive with C64 = No works (drive register b1); 29 SLOT_CTRL b1 written
    (writes to a real cartridge); 4, 5, 27 Timewarp refused and the ring stopped while the REU is on, restarted after turbo (A08); 28
    Save frame writes the real model and the cartridge and drive sections; 37-41 the picture follows a System mode change; 38 Auto
    picks from the EDID; 42-43 the socket SID type detected (6581 voltage); 57 the mDNS name follows the host name; 8-19 the file
    actions only where they work and without the 192-entry cut (/flash: Alex's answer pending).
  - Kept: 21 (an unsupported cartridge type is refused, the message names it).
- **R21 (Alex 2026-11-18, asked whether trx64u may write /flash "as TRX64-Ultimate does"):** "trx64-Ultimate ist eine firmware, die
  NICHT uns gehört. DU wolltest das UI nicht in das Repo geben sondern hier bauen, weil wir noch nicht soweit dass da UI abstrahiert
  sind. TOUGH LUCK! jetzt bau das UI so, dass es den vollen Umfang von TRX64-Ultimate schön, sauber und richtig darstellt und die
  Dinge auch so funktionieren" (translated: "TRX64-Ultimate is a firmware that does NOT belong to us. YOU did not want to put the UI
  into that repository but to build it here, because the UI is not abstracted there yet. TOUGH LUCK! Now build the UI so that it
  shows the full scope of TRX64-Ultimate nicely, cleanly and correctly, and the things also work that way"). The rule for trx64u:
  everything TRX64-Ultimate's firmware does on its bitstream is in the menu and works the same way; what does not work there either
  (the bitstream cannot) stays out; TRX64-Ultimate's behaviour is taken over, never asked again. So: /flash is writable as there
  (rows 8-19, 20 copies to /flash/roms); the removed rows whose function works in TRX64-Ultimate's firmware come back working; the
  DHCP/static rows exist for Ethernet and for WiFi; the password guards what it guards there. Replaces R20 where it differs.
- **R22 (Alex 2026-11-18, after the Telnet remote menu was built on t228-c-telnet):** "Kann telnet einfach raus bitte ? komplett ?"
  (translated: "Can telnet just go out, please? Completely?"). Telnet is out of trx64u completely, an exception to R21: no "Telnet
  remote menu service" row, no port 23 server, no text screen of the menu (coreapp/src/telnetgui.*, telnetscr.* deleted), and the
  network password row does not name Telnet. Audit row F41 is closed by this decision.
- **R23 (Alex 2026-11-18, asked whether the last two large parts of TRX64-Ultimate are built or go out like Telnet: the tape recorder -
  "Sample tape to TAP", "Capture save to TAP", "Finish Rec. to TAP" and UCI FINISH_CAPTURE, about 600 lines; the UCI HTTP target 6,
  about 1700 lines):** "raus" (translated: "out"). Both stay out of trx64u, an exception to R21; the UCI answers "21,UNKNOWN COMMAND"
  for FINISH_CAPTURE and target 6. SoftIEC target 5 is out anyway: the bitstream has no iec_processor (cores/c64u/core_sources.tcl).
- **R24 (Alex 2026-11-18):** ".g71 haben wir doch gar nicht ... ?!" (translated: "we do not have .g71 at all ...?!") - t228-a-drive had
  built .g71 as a 1541 side 0, against T104.1 ("Out: the 1571 (.d71/.g71) - ruled out from the start"); taken out (13f864014). Asked
  whether .d71 stays for "Load into MP3 Drv" (a GEOS RAM drive in the REU, no drive): ".d71 kommt komplett raus !" (translated: ".d71
  goes out completely!"): no .d71 file type, a 1571 RAM drive counts as none (no Save MP3 Drv of it), the UCI refuses .d71/.g71 and
  the RAM disk commands of a 1571 drive (1f382f502).
- **R25 (Alex 2026-11-18, after the one RISC-V build of the R21 work: the core app's RAM region 0x30000-0xE90000 overflowed by 345,436
  bytes; the core app is one image for every core, built once and copied into each .cor, with one fixed FreeRTOS heap of 0x7A0000):**
  "Dann lass uns das mit der App pro Core machen beim Build bitte. Dann kann der trx64u seinen angepassten heap haben und der rest bleibt
  wie es ist" (translated: "Then let us do the app per core in the build, please. Then trx64u can have its adjusted heap and the rest
  stays as it is"). The build links the core app once per core, each image with its own core's code only (the objects are compiled once);
  each .cor gets its own image. trx64u gets a heap sized for its image; every other core keeps 0x7A0000. Tests, the menu simulator and
  the emulator keep the image with every core. The code stays generic (D24): only the link differs per core.
  Built (t228-int d828d48c4): the mechanism links an image of its own for any core (core app Makefile target `own`, ci/trxapps.sh
  OWN_IMAGES); used for trx64u (coreapp_trx64u: its core only, heap 0x950000). Every other core keeps the shared image, which leaves trx64u
  out and keeps 0x7A0000. Measured: shared image 486 KB free in the RAM region, trx64u 312 KB (start-up stack and growth); both app
  files fit the boot slot (1,763,388 and 1,755,620 of 1,966,068 bytes). Native tests and the menu simulator keep every core; the
  emulator runs trx64u on its own image.
- **R26 (Alex 2026-11-18, asked which of two decisions holds for trx64u's WiFi - T184 D3, Alex 2026-11-06: "WiFi settings set and
  edited in the host under F8. In the cores only shown, and on/off", or R21, which had given trx64u TRX64-Ultimate's WiFi menu: Select AP,
  Enter AP manually, Connect to last AP, Disconnect, Forget APs and DHCP/static address rows for WiFi; test_desc's T184 check was red on
  them):** "A" (T184 D3). An exception to R21: trx64u sets nothing of the WiFi; it shows the WiFi state and the one row WiFi On/Off like
  every core, and the WiFi is set in the host under F8. The five WiFi actions (audit missing function 22) and the WiFi address rows
  (missing function 23, rows 52-56 for WiFi) go out with their code; Ethernet keeps its DHCP/static rows (R21). Replaces R21's
  "DHCP/static rows exist ... for WiFi".
- R1-R9 replace the earlier decisions of this spec where they differ (D3, D7, D8, D13, D16, D18 and the S2 choices DC1-DC14); branch t228-s2 stays unmerged. The proposal is rendered on branch t228-mock (render bench `mock_shots()`), shown as a click dummy on the concept page.

### Decisions during S2 (decided by Claude on Alex's delegation 2026-11-16 night; Alex can overturn each at S2b)
Alex 2026-11-16 (translated): "you start T228 overnight ... be the advisor here, decide for me". Each decision follows a D-row or the
S1 table where one exists; only DC2, DC6, DC7, DC9, DC11 and DC12 are new choices (DC1 and DC3 are Alex's).
- DC1 (Alex 2026-11-17, overturning Claude's first DC1, which made Softboot a Library file action on .cfw/.ue2/.u64): "DC1 raus unter
  Multicore" (translated: "DC1 out under MultiCore"). trx64u offers no Softboot while it runs under the MultiCore host: not in F7 Apps,
  not as a file action. The decision is generic, from the host context, not a core name in the code.
- DC2 The rail heading "DIRECT" goes too, in every core (generic, like D4). Why: with SHIFTED gone it heads the only group and
  separates nothing (an all-caps heading needs a reason, ux-review R11).
- DC3 (Alex 2026-11-17, replacing Claude's first DC3, which moved 7 Timewarp actions to an F1 tab "Recording"): "im Ringview Speichern IST
  ein Dump, das ist gut. Der Ring wird bitte in TRX64 gespeichert, der dump auch" and, on where the actions come from, "lass sie erstmal weg,
  nichts dazu erfinden wo es in Teilen noch gar keinen Code zu gibt (Marker)" (translated: "in the ring view, saving IS a dump, that is good.
  The ring is saved in TRX64, please, the dump too"; "leave them out for now, invent nothing where in part there is no code yet (markers)").
  - The 7 rows came from T104.2 (0c511b65b, 2026-10-28), built after the UX concept's mock-up `timewarp_actions.xml`, not from the trx64g
    firmware, whose ring view has the frame keys and saves a dump.
  - Out of the menu: Start recording, Stop recording, Marker here, Clear markers, Back to live. The F1 tab "Recording" is gone; F1 is Home.
    The ring's on/off stays the F5 switch "Timewarp ring".
  - "Save frame" (the dump, `tw.dump`) and "Save the ring" (`tw.ringdump`) go to F5 TRX64, section Recording, beside the ring switches
    (Claude's reading of "in TRX64"; Alex can correct it at S2b).
- DC4 F5 keeps 7 tabs (Machine, TRX64, Memory and I/O, Video, Audio, SID, Input), so the generic `TRX_TABS_MAX` goes from 6 to 8.
  Why: the tabs follow from the S1 table, D13, D14 and D16; folding Input into another tab would hide what it is.
- DC5 The Home machine-info line names the REU only while it is enabled. Why: the line describes the machine as it runs (T212 D13).
- DC6 A section heading that repeats its tab's title is not drawn (e.g. "Machine" over "MACHINE"), in every core (generic). Why: it
  repeats the title (ux-review R10).
- DC7 The old F4 Diagnostics rows that stay go to F8 System, in a tab of their own, "Diagnostics": debug log and clear/save log,
  screen EDID and save EDID, Heap, Debug register. Instruction trace stays only in F5 TRX64 > Recording (D13), with no second row.
  Why:
  - F4 opens the Monitor overlay, which owns the keyboard: "2" types into its command line (S1 finding 6, R10). A Diagnostics tab
    beside it cannot be reached.
  - The rows are device and developer values, and F8 holds the device. Bug report is already in the generic F8 Support (S1 table).
- DC8 (reading D16, not a new choice) The F5 Audio tab keeps its Speaker section. Alex's Q10a answer took the option "own F5 tab SID
  (recommended, Audio then has 3 sections: Volumes / Pan / Speaker)". D16's "volume and pan only" means without the SID rows.
- DC9 F8 Actions uses the generic rows on trx64u too: "Reload core" and "Return to host menu", not an own "Restart core". Why: the S1
  table merges trx64u's "Restart core" into the generic F8 Actions row, and one action has one name on every core.
- DC10 The F8 tabs System / Network / Device stay trx64u-only; other cores keep one System tab. Why: trx64u has 43 network rows
  and the device settings (D18, S1 table). A tab exists only where a core has rows for it (D14), so this changes no other core.
- DC11 The Home picture line ("the core's own picture") is not drawn when the core reports no picture size, in every core
  (generic). Why: on trx64u the line names an internal term and tells nothing (ux-review R5/R6). The machine line already says
  PAL/NTSC, and the output mode is the F5 Video "Picture" row.
- DC12 No compact tab strip. Step 1c built one: a strip wider than its canvas shows the open tab by name and the others as number keys.
  It is dropped again. Why:
  - Only trx64u's F5 (7 tabs, 640 px) would ever use it; no other core has more than 4 tabs per area.
  - ue2emu draws trx64u on the 960 canvas in every mode, so the compact strip can never be shown in a picture (ux-review R7, finding 4),
    and code no picture can prove does not ship.
  - S3 checks the F5 strip on the board at 480p. If it overflows there, the strip comes back from commit 4737d0039.
- DC13 (Alex 2026-11-17, replacing Claude's first DC13, which removed the flash cfg): "Mach das mal optional mit Parameter. Evtl
  ersetzen wir generell das UI mit unserem auch für standalone Installationen. Und dann muss man seine settings ja irgendwie
  persistieren können. Also auch ohne Multicore als Host System." (translated: "make it optional with a parameter; we may replace the
  UI with ours for standalone installations too, and then the settings must persist somehow, also without MultiCore as the host").
  Today a start without a .cor writes `/flash/trx64u/c64.cfg` (board.h:15); with a .cor the cfg is in the core folder. The change:
  - A generic parameter of the app's start context decides whether a start without a .cor keeps its settings in a flash cfg. It is not
    a core name in the code; the builder names where it lives.
  - Under the MultiCore host it is off (D11), so the settings of a start without a .cor stay in memory.
  - A standalone installation, our UI in place of the stock one, turns it on, so the settings persist without a host.
  - `start_migrate_cfg` stays: it reads an old flash file once.
  - The emu scenario S11 covers both values of the parameter.
- DC14 The generic F8 keeps its single-row sections (Network/WiFi, Reset) as T212 approved them. The step 1d ux-review listed folding them
  as a low item; folding would change F8 in every core, which is T212's layout, not T228's. Not done in T228.
- From the spec, not new:
  - F4 is the Monitor rail entry (D3, variant A), so the rail reads "MONITOR", not "TOOLS".
  - The old F4 Diagnostics content goes where the S1 table puts it: Bug report to F8 Support, System information/Board/Uptime to F8
    Status, the cartridge tools to F7 Apps (D5).
  - Create folder goes to F3 Library (S1 table).
- Found, outside T228 (for Alex): T212 D16 says no list area's foot repeats "F1-F8 AREA". The generic `menuctl.cc` foot still prints
  it on every area of every core; only the drive list and pages follow D16.

## §4 Out

## §5 Built

### S2 step 1 (steps 1, 1b and 1c, branch t228-s2, commit 4737d0039, 2026-11-16/17, not merged)
Three Opus pre-commit reviews, the last "COMMIT: yes" (scratchpad t228/step1c/REVIEW3.md); ux-review FAIL with 5 findings (step 1d).
- **Structure.** trx64u's menu.toml is on the T212 structure:
  - F1 Home: resets and memory actions on top (D8), then the Drive A / Cartridge port / Program slots (D5)
  - F2 Timewarp; F3 Library; F4 Monitor (D3)
  - F5: Machine, TRX64, Memory and I/O, Video, Audio, SID, Input (DC4)
  - F7 APP: Settings and Apps
  - F8: System / Network / Device (DC10)
  - F6, the Discard/Defaults/Save bars, Clear config and Auto save config are gone (D9-D11).
- **DC2** done: no "DIRECT" or "SHIFTED" rail heading in any core.
- **DC4:** TRX_TABS_MAX and MENU_STRIP_TABS are 8 (static_assert in ui.cc). The compact strip built in 1c is dropped again (DC12, step 1d).
- **DC5** done: the Home machine line names a setting with `show_state` only while that state holds (REU size while reu.on); unit in test_cut.cc.
  The unit swaps in a copy of the board's reu.on rule: accepted, and ue2emu shows the board rule (Home with the REU off, then on).
- **DC6** done on tabs with `ui = { sections = true }`: a section heading equal to the tab title is not drawn. Other layouts do not apply it
  (no core is affected today).
- **Record v4:** media drive-list fields and a top-level `machine_info`.
  - descrec.py always writes v4, and an older core app refuses it (accepted: host app and core app ship together).
  - `descrec_apply` keeps the base settings (C++ and the application's own items) when the record has none of its own, and logs when they do
    not fit (DR_CSETS 330).
  - Tests use the board's order (menu_build, then apply).
- **Smaller changes:**
  - The F3 browse "Create folder" node is gone (the generic Library has "Create folder here").
  - c64_desc sets no_tone, because TRX64-Ultimate has no tone filter.
- **Picture fix:** the Picture/Scale/Smooth lookups and menu_route_of match the op and the canonical key, because the record keeps a hidden
  "HDMI Scan Resolution" with picture.apply. Units in test_desc.cc. In ue2emu, the Picture row opens the mode page and applies 576p / 480p.
  - The hidden setting ran picture.apply at start, restart and config load (review 3 M1); it is settings.noop since step 1d.
- **check_menu_concept:** each exemption pins the built name (F4 "Monitor", F7 "APP"; F5 tabs 3-7 cite DC4).
- **Tests:** the step 1 "dev.sh test rc 0" came from runs that skipped desc and keywalk (dev.sh tier bug, fixed on main 7c1e47626); the real
  run is in step 1d+1e below. The 10 failing tests/ui steps are a1200/atari/c128/vc20/nes features that fail the same way on main (stale since
  T212); they are not caused by this branch and get rewritten separately.

### S2 step 1d+1e (branch t228-s2, commit bbfb7295b, 2026-11-17, not merged)
Opus pre-commit review 5 "COMMIT: yes" (scratchpad t228/step1e/REVIEW5.md); its comment findings 1-3 are fixed in the commit.
- **M1:** the hidden "HDMI Scan Resolution" applies settings.noop, so the application's Picture row is the only picture setting.
  - desc_check refuses a core setting that uses the key or the op of Picture, Scale or Smoothing. It runs in the tests only; on the board the
    op+key match of the lookups is the guard.
  - A Picture choice stored on main under "HDMI Scan Resolution" (or written there over REST) now does nothing; the app's Picture starts at
    Auto once. This goes into the release notes.
- **DC11** done: no Home picture line without a picture size, in every core.
- **DC12** done: the compact strip is gone; trx_strip_probe reports the tab count. The render bench skips a strip wider than its canvas and
  notes it ("c64 480p F5 tab 1: 7-tab strip ends at x 646, the canvas holds 516"). 576p is compact too (room 596), so about 50 px of tab 7
  "Input" are cut there; the render bench checks 1080p/720p/480p only, so the S3 board check covers 480p and 576p.
- **DC6:** pos_text skips only the title row.
- **Audio labels:** Master, reDIP:SID n, Socket, Enable, Volume, Off (DC8 keeps Speaker). The keywalk golden moves 1025 of 113339 probes, all
  TRX64U F5 (the key 5 jumps into Audio from every F5 tab; only status, selected label and value change).
- **Tests** (forced runs on the builder, PASS lines quoted in REVIEW5): dev.sh test 90 units PASS (descrec, libscan, desc, keywalk, cut);
  integrate render 0 failed (392 strips, 7 skipped by DC12; 504 legends); emu all scenarios passed; tests/ui 138 passed, 10 failed (the
  baseline above); riscv ok; check_d24 rc 0 (the ledger can shrink: menu.toml 2229, menu_rec.inc 2328).
- **Open:**
  - The ux-review of 1d+1e (before the merge).
  - tools/descrec.py refuses only the key "picture" at pack time, not Scale/Smoothing and not the three ops (desc_check's rule); step 2.
  - Step 2: D12, D17, D18, DC1 (no Softboot under the MultiCore host), DC3, DC7, DC13 (flash cfg by parameter; emu S11 both values).
  - D19: manual text and pictures after S2.
  - The contract note (record v4, `sections`, base-settings merge) in docs/contracts/trx64u-firmware-handover.md waits until both sides change.

### Integration (branch t228-int, 2026-11-17/18, not merged)
Base: t228-menu = the S2 steps 1-2 and DC3 above, the click-dummy commit with its scaffolding taken out again (2deb16742), main merged.
- **Steps merged** (each built on its own branch, checked in the menu simulator, T236):
  - t228-video 57ebfe658: the core menu fills the frame on trx64u's bitstream (PX_CTRL scale bits, menu frame from the gateware).
  - t228-report c3998fe98: R8 - the bug report names the heap and the screen's EDID (generic, every core).
  - m4: R11 foot (9ad488b83); an empty media slot says how to fill it (a5345513b); F7 apps under the heading "Apps" (9afc4b96c); Softboot
    hidden under the MultiCore host in flat lists too (DC1, c0e41ec8f); F5 Video without a "Picture" row over the PICTURE heading
    (c8f6a190e); R13 (7a5295689); R12 (ca679f312).
  - m2: R5-R9 - pages of several groups, a heading over page rows, a System tab's groups as pages (18c0fb92e); trx64u F5 C64 | TRX |
    Expansion, the SID pages under a heading, F8 one System tab (ab5528c56).
  - m1: R1 - the `menu.screen` op, screens a row opens, hotkeys declared by a core's tasks (a883ff0db); trx64u's two Home rows and two
    hotkeys (d1a6b82d2).
  - m3: R10 - the pad service drives the host's joystick lines, a menu record declares a pad (03e9bf965); F5 > Input takes a USB pad as
    joystick in port 1 or 2 (93e1dd92a).
  - On top: R14 and R17 (372ff53c4), the R9 trace hint (bfc4a2b73), trx64u's Picture list on the VIC path (17d3c22de), T235's no-EDID
    flag (c8f988a8a), then main db05a4cde (5a8847010, no conflicts: main's T234 redo touches only the Amiga copies, tools/hdmi_modes.py,
    host/sim and docs).
- **Expectations** (e5c8e11f1, 56a2932da, fdd798729; no product code): the ops goldens get `menu.screen` and `pad.port`; trx64u has 14
  tasks and 156 core settings, areas F1 F3 F5 F7 F8; check_menu_concept pins F5 C64 | TRX | Expansion | Video | Audio | Input, F7 Settings,
  F8 System; test_cut opens Timewarp and the monitor through the Home rows (every key check of both screens unchanged); the render bench's
  legend floor is 480 (trx64u walks 6 views fewer per canvas: 498 legends = 498 lists). menu_c64, ids and keywalk are written by test_desc
  and test_keywalk (UPDATE_GOLDEN=1, diag.cor installed as run.sh does); with only the R11 foot put back, keywalk reproduces the old golden
  for every core but TRX64U.
- **Proof** (once, on the builder): `=== dev.sh riscv: ok`; dev.sh test green after the two stale expectations ("=== apptests ok (tier
  fast)"); "coreapp render: 304166 checks, 0 failed", "MOCK 72 pictures, 0 text overlaps, 0 objects outside or cut"; host render "===
  apptests hostapp_render: done in 188s"; "tests/hostapp/emu_host: all scenarios passed", "tests/coreapp/emu: all scenarios passed, every
  control failed as it must"; tests/ui "138 passed, 10 failed, 0 errors" (the 10 = the a1200/atari/c128/vc20/nes baseline above; every
  trx64u feature passed). ue2emu: the trx64u menu fills 1920 x 1080 (Home, F5, F7, F8 judged by Claude beside the A1200).
- **trx64u.cor for S3** (not on the board): coreapp.bin 5b8e8855... with the pin's bitstream (main-31e69921), sha256
  fcc3fe81959693f71b33043c503b21caf2fb9d8a043a3f614cfbc01662948445.
- **Open:** the gate before the merge (review agents, ux-review in ue2emu); for Alex: F5 > Audio's heading draws "REDIP:SID" in capitals
  like every heading, R14 names "reDIP:SID"; S2b (Alex in ue2emu, D6) before S3 (board); D19; check_d24 says the ledger can shrink
  (menu.toml 2230 -> 2105, menu_rec.inc 2356 -> 2209, diag.cc ids 16 -> 15); tests/ui's rows_shots pictures (t209-*) of trx64u and the
  A1200 share their file names.

### Gate on t228-int (2026-11-18 night, fdd798729)
Three review lenses (shared code, trx64u against the decisions, code defects), each finding re-read by a skeptic, and the ux-review in
ue2emu (70 full frames, trx64u beside the A1200).
- **Confirmed and fixed on the branch (2026-11-18, e72141140 .. 60e385775; how in "Gate fixes" below):**
  - The F7 headings "Hotkeys" and "Menu" had become one "Menu and keys" for every core (from step 2's "Menu and keys section"); no
    decision covers it, T212 D12/S7 name "Hotkeys". Back to main's headings.
  - Power cycle and Power off (F7 More until now) were gone from trx64u without a decision; the S1 table puts them on F8 System > Actions.
  - Timewarp's and the monitor's default keys (R16) could double a key a stored config gives a fixed action; the stored key wins.
  - XInput pads did not reach trx64u's pad service (the claim asked the C descriptor, trx64u's pad is in its record); R10 says "like
    on the Amiga", which takes them.
  - The test helper for trx64u's menu skipped the board's hk_extend_tasks step, so no test saw R1/R16's hotkey items.
  - ux-review: the sections renderer drew REU rows the model hides while the REU is off; Keys and help (D12) showed two key legends;
    the merged volume row was labelled "Master", D15 names it "Volume".
- **ux-review verdict PASS** (no blocker, no major). Minor findings that are older and generic (the same on the A1200) stay out of T228:
  Home draws no status line, the pad wizard's foot, the Picture page's chip "Settings > Video", the single-tab strips, wording drifts,
  F3 Online's empty SEARCH pane. Questions for Alex, one at a time: the REDIP:SID heading (pictures question-redip-A-caps /
  -B-brand); a confirm on Reset to host defaults and Restart core (settled by R27); F8 Status rows focusable; Home's Program row while empty.

### Gate fixes and D19 (branch t228-int, 2026-11-18 night, head bde51ad43, not merged)
- **Fixes:** the F7 headings are Hotkeys and Menu again (e72141140). Power cycle and Power off stand on F8 System > Actions through a
  generic anchor `<area>/<tab>/actions` the System tab places under its Actions heading (8537d5be7, cc2cc02c6). A task's hotkey never
  doubles a fixed action's or an earlier task's key; the Hotkeys page then shows none for it (9cd489fe3). The XInput claim follows a pad
  the record declares, set again right after the bundle is read (b636a03f8); a pad that enumerates before that point is not claimed
  (S3 checks a pad plugged in at start). The trx64u test helper runs hk_extend_tasks as the board does; a unit asserts CTRL+T and CTRL+O
  (30f5d3295). The monitor's `diag` goes to F8 (da958e642). A setting with show_state is left out of a flat or sections list while its
  state does not hold, as the model already did; this also hides the PET's SuperPET rows on the other models (T216 P2) (9985e10c6).
  The text and hex views carry one foot (11503aeb8). F5 > Audio's merged row is "Volume", key "Vol Master" kept for stored configs
  (bb3b53b40). The biggest bug report (trx64u's menu, a 256-byte EDID, a 16 KB log) is 23166 of 24576 bytes, nothing cut; the DDC
  enable moved inside the I2C lock (feb93403e; app/video/videomode.cc is built into the host app too). Goldens by their generators
  (363a9ce91); d24 ledger tightened (60e385775).
- **D19** (f78b4269d, bde51ad43): manual 11.1.3, 11.1.10, 11.1.12, 11.1.14, 11.1.16, 11.2.1 to 11.2.4 and 10.7 follow the built
  menu; the `core-*.png` pictures remade in ue2emu at 1920 x 1080, seven new for trx64u, `core-actions.png` replaced by `core-app.png`.
  The other cores' per-core task lists point at 11.1.3 (where tasks stand: resets and slot-free tasks on Home, a medium's tasks on its
  slot page, machine-setting tasks in the F5 tabs - menutree.cc T212 D8); their place was not checked core by core.
- **Proof** (once): `=== dev.sh riscv: ok`; `=== dev.sh test: ok` (`test hotkeys: PASS`, `test desc: PASS`, `test keywalk: PASS`,
  `test corereport: PASS`); "tests/hostapp/emu_host: all scenarios passed", "tests/coreapp/emu: all scenarios passed, every control
  failed as it must"; render "coreapp render: 310473 checks, 0 failed", "MOCK 72 pictures, 0 text overlaps, 0 objects outside or cut",
  "=== apptests ok (tier integration)"; tests/ui "138 passed, 10 failed, 0 errors" (the same 10 a1200/atari/c128/vc20/nes steps; every
  trx64u feature passed). ue2emu pictures of every changed screen opened by Claude (scratchpad t228fix/pics).
- **trx64u.cor for S3** (not on the board): sha256 428333d76155227090d8464ca0681e270b485ee18f442bc1a6add8fcfdea470c (the pin's
  bitstream; coreapp.bin 555ac58b..., version "0.3.0-dev+363a9ce9", the same bytes as the build of 60e385775 - only the ledger and
  the manual changed after).
- **Open:** S2b (Alex in ue2emu, D6), then S3 on the board; the REDIP:SID question.

### After the gate (branch t228-int, 2026-11-18 morning, not merged)
- **R18** (194bc959d): `shout()` (app/view/trxview.cc, also in the host app) copies the brand "reDIP:SID" verbatim and puts the rest
  in capitals. menusim 1080p, F5 > Audio at the bottom: the heading reads "reDIP:SID" over "SID sockets >" and "Emulated SIDs >"
  (scratchpad t228r18/f5-audio-redip.png, opened by Claude). No test or golden names "REDIP". RISC-V build and tests not run for it:
  once before the merge.
- The trx64u.cor of 428333d7 predates R18: S3 needs a new pack from the branch head.
- **R19:** left as it is for now (Alex 2026-11-18); nothing built.
- **S2b, first look (Alex 2026-11-18, ue2emu window, app of 194bc959d):** F5 > Video > OUTPUT shows rows TRX64-Ultimate does not have.
  Alex: "Do we have analog video and scanlines? You were supposed to put ONLY things into the UI that really exist in TRX64-Ultimate.
  Do I have to check every single thing?" (translated). Checked against the pinned bitstream (TRX64-Ultimate 31e69921): "HDMI scan
  lines" works (C64_SCANLINES -> vic_scaler, top.v:1547); "Analog video mode" does not (no analog video, ultimate_sys.vhd:231),
  "Digital video mode" does not (U64_HDMI_ENABLE, board IO 0x08, not decoded), "Adjust color clock" does not (app_i2c.v:138 keeps the
  app off the CDCE). The rows came from Gideon's U64 list that TRX64-Ultimate's firmware still carries (u64_config.cc:417-421), taken
  over without a check of the bitstream. Alex said yes to an audit of every trx64u row against the bitstream and the firmware, with
  evidence per row (workflow, 2026-11-18).
- **Row audit (2026-11-18, workflow wf_df16c7a6-a53):** every trx64u row against the pinned bitstream (TRX64-Ultimate
  `designs/c64_basic` of 31e69921) and its firmware, evidence per row, every verdict other than WORKS verified a second time:
  338 rows, 228 WORKS, 58 PARTIAL, 52 FAKE, plus 8 rows TRX64-Ultimate has that the menu lacks. The table is
  [docs/ui/trx64u-row-audit-2026-11-18.md](../ui/trx64u-row-audit-2026-11-18.md): read it before checking a row again. Cost: 15
  agents, 5.3 M tokens (Alex: "Wahnsinn"). TRX64-Ultimate's own analyses had the video answer already
  (`docs/gap-audit-gideon-app.md` G11: no AVID pins in top.v; `docs/gideon-menu-tree.md`: Adjust Color Clock has no menu path); the
  audit brief cited neither (Alex: "you could simply have looked in the TRX64-Ultimate repository", translated).
- **The dummies out (t228-int 4383257dd, TOML only, D24):** the 49 FAKE rows of menu.toml - F5 Video: analog/digital video mode,
  adjust color clock; F5 Audio: the Speaker group (7), paddle override, reDIP:SID filter curve/resonance/digi level (6); F5 C64:
  freeze drive in menu, GEOS copy protection, SpeedDOS cable, DMA load mimics ID, bus operation mode, UCI; F5 Input: 5 mouse rows;
  F7: filename squeeze, the Apps heading + 4 apps (not shipped); F8: 11 network service rows, the debug stream (4). 13 value lists
  without a user went too; F5 Audio lists no Speaker group. The code that reads these keys keeps its defaults (u64cfg `resolve()`,
  `cfg_value`/`cfg_text`; `push_text` keeps the stack's own value). `menu_rec.inc` regenerated (ops check against
  `ops_trx64u.txt`). Not changed: 800 x 600 and 1024 x 768 (generic picture list, in ue2emu only; the board drops them), the J hotkey
  (generic). Menu simulator pictures (720p) of F1, F5 1-6, F7, F8: no empty heading, no gap; `dev.sh riscv` ok (coreapp.bin
  09808867).
- **S2b, second look (Alex 2026-11-18, ue2emu window, app of t228-int 4383257dd):** "also beim anschauen sieht gut aus"
  (translated: "well, looking at it, it looks good"). S2b done.
- **Open (2026-11-18, after R20-R26):** the PARTIAL rows are decided row by row (R20, R21) and merged into t228-int with
  R22-R26 and the per-core image (R25); the tests are aligned with the code once (unit, lint, emulator scripts, UI features).
  Left: the one confirming test pass and its goldens (`menu_c64.txt`, `ids.txt`, `keywalk.txt`), the emulator check with
  Alex, the review, the merge to main; then S3 on the board.
- **R27 (Alex 2026-11-18, in the emulator; translated: "Yes, give the 3 rows the pick list, please"):** the ROM rows were text fields
  where the firmware has a drop-down. Kernal ROM, Basic ROM,
  Char ROM, ROM for 1541 mode and Unique ID open a pick list (FW STRFUNC: files of /flash/roms by size; Not set / Default); every
  setting's pick list ends with "Enter manually" (FW config_menu.h:118-125). A UX pass over every page found more; fixed without a
  question (firmware or bug): the confirm of F8 "Reset to host defaults" (FW configio.cc:147), <- on the empty pad page, the status
  cleared on an area or tab change, the name left in F3 search results, state lines without focus, the wording. Kept: Restart core
  without a confirm (FW "Reboot (Clr Mem)", R17), Home directory as text (FW CFG_TYPE_STRING; folder picker = T204), write actions on
  Flash (writable on the monolith, R21).
- **Pre-push review (2026-11-18, t228-int 64eee219b):** the cartridge tools (`trex_crt.u2a`, in every package since R21) called the
  C64 service unchecked, which is null outside the TRX64 line: the app names the need `cart_port`, the app index offers it only where
  the core gives that service, and the app returns at once without it. Safe mode (RESTORE held at the start) writes nothing to the
  stored `.cfg` but a save on purpose. A pending notice is set after the menu reopens where it was left. A page that comes or goes
  keeps the current tab by its id. Generic effects on every core, kept as the generic menu (coordinator; Alex may overturn): the
  keys C= Z, B, K in the menu (Z restarts the core without a confirm, as the Restart core row, R17); safe mode by RESTORE; a letter
  that no row holds starts a quick seek in the Library; Move, Cut, Rename, Delete, New folder and Paste are left out where the path
  is not writable or the file is read only.
- **TREX CRT in 0.2.0 (Alex 2026-11-18, translated: "No, ship it, I'll look at it right away. It is only an app"):** the cartridge
  tools (T104.3, eight screens) ship with 0.2.0 although no person and no UX pass has seen their LVGL screens yet (never in a package
  before R21); Alex looks at them with the package. If they are bad or do not work, they do not go to GitHub and stay in development
  (Alex 2026-11-18, translated: "if it is crap / does not work, it does not go to GitHub but stays 'in development'").
  Alex's look passed (2026-11-18, translated: "Yes, it may. I even dumped Lykia (PTV Megabyter) successfully."): TREX CRT goes to
  GitHub with 0.2.0.
- **Board test of 0.2.0 (2026-11-18):** package v0.2.0-892eec45 with a trx64u.cor packed by hand from it, the host updated by its
  .txu; Alex (translated): "everything works" (2-3 cores, trx64u, TREX CRT).
- **Menu speed on the board, after 0.2.0 (Alex 2026-11-18, translated: "trx64u is dead slow in the UI ... is it the big .toml? I think
  we have to think of another concept ... but after the release"; "the A1200 is incredibly fast in comparison"; "the app re-renders
  the whole UI on every key press .. something is very suboptimal .. I think the emulator just does not show it"):** the board reads
  the compiled menu record (322 entries from menu.toml), it parses no TOML. Measure on the board first (time per key press, what is
  drawn again), then the concept; the emulator runs on the Mac's CPU and hides it. Related: T231 (a cursor move redraws only what changed).
- **Merged to main (2026-11-18):** after the final run on t228-int 22bf93132: unit tier ok (all suites), emulator scripts ok, UI
  suite 175/175; two review rounds (the second found three faults in the first round's fixes: the app index asked the C64 service
  before its context was set, the loader took cart_port for a library, the settings made again after the merge dropped safe mode);
  ue2emu: TREX CRT was refused on trx64u for want of room in the state table (STATES_MAX 200 -> 320, OPS_MAX 300 -> 400, 4.4 KB);
  now F7 lists the three tools on trx64u, the Dump screen opens, the A1200 lists none. The first tag run (2446) went red in the
  CI tier that `dev.sh test` does not run: two negative controls (a `sed` against fsif.h before R21's fs_flash_rw(), the corereport
  link without R8's descrec.cc) and the render/UX rules (R20 hides the swap hotkey where no setting swaps; the mock took the HOTKEYS
  heading for the row); fixed in tests only (2f70c31c8, 76bc14370), a scan of all 215 controls found no other, coreapp:cross and
  coreapp_render green in the integration tier; v0.2.0 moved to this second merge. Open: S3 on the board with release 0.2.0.
- **trx64u back in the release (2026-11-18):** the line of 2026-11-17 that set PIPELINE to false in release/imports/trx64u.pin
  stayed in at the merge, so tag run 2454 packed no trx64u.cor; the line is out. The board test of 0.2.0 runs with a trx64u.cor packed
  by tools/pack_import_cor.sh from that package's coreapp_trx64u.bin and the pinned bitstream, as ci/package.sh packs it on a tag.
- **After 0.2.0 (Alex 2026-11-18: "I cannot keep waiting"; option A asked, B taken for now):** RETURN on a row with fixed values opens
  the list of the values, as FW config_menu.cc:108-114 (every core); until then RETURN steps to the next value. Also after 0.2.0: groups
  in FTP hosts and Emulated SIDs, one name for the back key, "Hex View" in sentence case (generic). From the UX pass over all cores: the
  F3 search status stays after <- inside F3; the 1541-mode ROM list names the built-in "Built-in" while the row shows `1541.rom`; the
  UI state export marks a row that opens a page (Hotkeys) as not enabled; the file actions of the other C64-family cores
  (`cbm1541_desc.h`) are still in title case.
- **R21 fixes (2026-11-22 night, branch `t228-fix-ranges`; found by the TRX64-Ultimate session while porting u64cfg):** `u64cfg.cc`
  read a range setting through `V()`, which gives the index into the range, not the number. "UltiSID 1/2 6581 Offset"
  (range -1024 .. 1023) reached `resid8_plan` 1024 too high, so the Custom filter ran with the wrong offset. `V()` now adds the
  setting's base, as `FV()` already did (a list's base is 0, so the lists read as before); the two mouse ranges (base 1), which
  `V() + 1` handled, read the same values. `uci_drive_do` in `trx64u_ops.cc` printed an `OpResult` message that was never set when
  the index was not 0; the result is zeroed now. Neither file grows (D24 gate). Not checked on the board.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: Spec 11-15 (Alex).
