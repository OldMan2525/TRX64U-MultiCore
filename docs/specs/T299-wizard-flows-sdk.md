# T299 — A wizard flow runs at the occasion it is written for (a new installation, an update, a core), played by one player in the SDK, and it explains by showing

**Status:** PROPOSED (2026-12-12), asked by Alex, for 0.3.3; onboarding parts proposed by the UX agent 2026-12-12 (P6-P12, §2, the design in §3, §4 and §6 are proposals, nothing in them is decided); scenarios of P1-P5 not written yet.
**Repo:** TRX64U-MultiCore — the host application (`host/app/lib/`), the generic core app and the SDK (`coreapp/src`, `app/sdkpkg`), the flow files.
**Number:** T299 (registry: the table in `TODO.md`).
**Origin:** Alex, 2026-12-12, about T294 (translated): "T294: the wizard is a 'config' file plus the 'player', right? What matters to me is
that at a fresh install we have one wizard and at an update we can show and ask other things that relate to it. The cores should be able to use it
too. So an SDK function. Does not have to be 0.3.2, then 0.3.3."
Alex, 2026-12-12, during the board test of T294 (translated): "The wizard should also explain how it works. So smaller overlays over the menu,
markings, and so on. Let the UX agent extend the spec." and "The wizard should have everything to do an onboarding. How does the menu work?
Finding ROMs? Creating folders? Explanatory." These lead to P6-P12.
**Depends on:** T294 (the flow file `wizardFlow.toml` and its player in the host, 0.3.2; T294 D9: by itself only after a new installation).
**Milestone:** M3.

---

## §1 The problem

T294 builds one flow (`wizardFlow.toml`) and one player in the host: six steps, shown by itself once after a new installation (D9) and from
F8 > Setup. An update shows nothing, and a core cannot run a flow at all.

T294's pages are pictures of text. Page 3 describes the folder layout, page 5 lists the keys of four views in a table, and the person is
not on any of these views while reading. Whoever has read page 5 still has to find F5 on the rail, find `A auto` in the key bar and guess which
row is meant. The wizard does not yet teach the menu; it describes it.

Parts:
- **P1 Flows per occasion.** A flow names the occasion it is for: a new installation (T294's flow), an update of the host (from one version to
  another), started by hand (F8). The host picks the flow that fits the occasion.
- **P2 The update flow.** At the first start after an update the host shows and asks what relates to that update: new or changed settings and
  defaults (for example T294 D7's consequence: a host `System` of NTSC 60 Hz now makes cores NTSC), new cores in the package and the ROMs they need.
- **P3 The player as an SDK function.** The core app and every core built from the SDK can run a flow from its own `.cor`/TOML (for example at a
  core's first start: its ROMs, its folders, a setting to choose), with the same step types as the host.
- **P5 Steps that act on the boot menu** (board test of T294, 2026-12-12): show the boot menu, set the auto core, and take the cores into the menu
  (how many there are, which go in). T294's page 5 only explains the boot menu; it changes nothing. P5 is carried by P8 (show, set Auto) and by
  the step type `menu` of P8 (take cores into the menu).
- **P4 One set of step types.** `info`, `picture`, `folders`, `roms` and what P2 and P3 need are defined once and shared by host and cores.
- **P6 Coach marks.** A step can put a small panel over the LIVE page and mark one real element of it: a row of the boot menu, a rail item, a key
  of the key bar, a row of F8 Settings. The person sees the element in the place where it will be later.
- **P7 Do-it steps.** A step can wait for the person to press a real key (F5, then A) and goes on when the host has done what the key does. The
  person learns by doing, in the real menu.
- **P8 Tour: how the menu works.** Boot menu, configs (RIGHT), the auto core (F5, A), the cores in the menu (F3, A), Boot behaviour (F8), C= at
  power-on, the search (C= + SPACE). Carries P5.
- **P9 Tour: finding ROMs.** Which ROMs a core needs and where they go, how to read F8 > Cores and ROMs, VICE's file names (T289).
- **P10 Tour: the core folders.** The folder layout of one core (T240): what `roms/`, `saves/` and `configs/` are for, shown in the real File Browser.
- **P11 Anchors and tours are generic data.** The elements a step can mark are named by a small grammar the host and the core app both
  resolve; the tours are TOML; no core name is in code (T192 D24). A core can ship a tour of its own menu (P3).
- **P12 Replay.** Each tour can be started by itself later, not only inside the first-start run.

## §2 Scenarios — what proves it is solved

Scenarios S1-S5 and the proofs of P1-P4 are not written yet (the parts above are Alex's, 2026-12-12). The scenarios below are the UX agent's
proposal for P5-P12; ids start at S10 so they do not collide. Pictures come from the menu simulator (`tools/menusim/run.sh --host`, tree `_wiz`
of `tests/hostapp/render/mktree.py`, `--mode 480p|720p|1080p`), the emulator (`tests/hostapp/emu_host.sh`, ue2emu), a host unit (`tests/hostapp/`,
happy path, no mutation tests: coordinator brief 2026-12-12) or a named board step. A tour is judged with the `ux-review` skill (R1-R11) on
emulator pictures before it goes to a person.

| # | Solves | Scenario | Proof |
|---|---|---|---|
| S10 | P6 | A mark is a 3 px frame around the rectangle of the live element, grown by 3 px and cut to the content area; it covers nothing of the element's text (R2) | menusim pictures, one per anchor kind (`nav`, `key`, `row`, `part`, `item`, `status`, `title`, §3); unit `test_coach` (placement function over rectangles: the frame's inner rectangle is the element's) |
| S11 | P6 | The panel never covers the mark, the status line, the key bar or the header chips, at any anchor of S10 (R2); of the free sides it takes the one that covers the fewest labels | unit `test_coach` over the rectangles of the 3 modes (for each anchor: panel rectangle does not meet the mark, the status line, the bar, the chips); menusim pictures of the wireframes of §3 |
| S12 | P6 | The mark follows the element at 480p, 720p and 1080p (R7) and when the list scrolls or the view is built again; the panel keeps to the content area at 480p | menusim pictures of the same step at `--mode 480p`, `720p`, `1080p` (each opened); unit: the anchor is resolved again at each wizard revision; ue2emu picture at 1080p and 480p where the emulator offers the mode (say so when it does not) |
| S13 | P6 | A flow file with an anchor, a `wait` or a `goto` the host does not know (or may not use, S17) is not refused: the step runs as a plain panel without the mark, page text and key bar say nothing odd, the console prints `[host] wizardFlow.toml line N: <why>; the step runs without it` | `test_wizard` (parser: unknown anchor kind, unknown name, a name on the deny list; the step list is the same length); menusim picture of the unmarked panel |
| S14 | P6 | An anchor that is known but not on the screen now (a row past the window, `part:config` on a core without configs, a boot menu with no row): the step runs unmarked, the panel is centred in the content area, the foot of the panel says `(not on this page now)` | menusim pictures with the empty menu (`_wiz` without entries) and a 1-row menu; unit for the resolver's `false` |
| S15 | P7 | A `do` step that waits for `entry.default` (A on F5): the real key makes the entry the auto entry, the step goes on by itself, the next step marks the row that now carries `auto` | unit `test_coach` (keys through `hc_ui_input` in a coach step: the event is seen after the intent ran); menusim key walk F5, A (pictures before and after); ue2emu flow `T299 menu tour` (`emu_host.sh`: F5, A, `boot.cfg` read back with `tests/updater/fatread.py` names the entry) |
| S16 | P7 | A step that waits can always be left and skipped: RETURN skips it (no action), LEFT goes back, ESC ends the wizard; a key that is not the waited one does nothing and the panel says which key to press | `test_coach` (each key in a wait step: state after it); menusim key walk with a wrong key (picture of the hint) |
| S17 | P7 | A real action that costs data or starts a machine can never be waited for or passed through: `entry.start`, `entry.remove`, `browse.delete`, `browse.format`, `browse.update`, `browse.restore`, `browse.convert`, `cores.delete` and every `web.*`; RETURN in a coach step goes on and does not start the core | `test_wizard` (a `wait` naming each denied intent degrades as in S13); `test_coach` (RETURN on the boot-menu step: the next step, `entry.start` not called); ue2emu: on the boot-menu step RETURN, the core does not start |
| S18 | P7 | A wait fires only when the intent was not refused: A on a file that is not a core (browser) leaves the step waiting and the host's note stays readable (status line not covered) | `test_coach` (an intent with a bad note: no event); menusim picture (note and panel together) |
| S19 | P6, P7 | While a coach step is up the key bar names exactly the keys that work in it: the waited key's segment (taken from the view's own bar), the passed cursor keys, `RETURN next` (`skip` on a wait), `LEFT back`, `ESC ends`; the view's own bar is back when the step ends (R10) | menusim pictures of the bar on a `mark` step and a `do` step; `test_coach` (the bar text from the step) |
| S20 | P8 | The menu tour walks F1 (row, state circle, `RIGHT configs`), F5 (`A auto`), F8 (`Boot behaviour`), then the text-only steps C= at power-on and the search; each step shows the real view with the mark on the element the text names | menusim pictures of every step at 720p and 480p (tree `_wiz`); ue2emu flow `T299 menu tour` (first start, the whole tour with the keys a person presses, pictures `t299-menu-*.png`) |
| S21 | P5, P8 | Set the auto core in the tour: after A on F5 the chosen entry carries `auto`, `boot.cfg` names it, the Done page lists `Auto core: <name>`; at the next power-on with Boot behaviour `Auto` that core starts | `test_wizard` (the result row); ue2emu flow (`boot.cfg`); board step B1: tour, power-cycle by Alex, the auto core starts |
| S22 | P5, P8 | Set Boot behaviour in the tour: RIGHT on `Boot behaviour` (F8) steps the real setting (`set.inc`), the panel names the value now in force, the Done page lists it | ue2emu flow (the stored value read back after the keys; the store the F8 row writes); menusim picture |
| S23 | P5 | Take cores into the menu: a `menu` step names the cores in the `cores/` folders that are not in the boot menu (count, then names as many as one row holds), offers `Put them into the boot menu` and `Leave them out`, and puts the first 32 in the menu order of their folder; more than 32 are named on the Done page as not added | `test_wizard` over the RAM disk (n found, n added, 33 cores: 32 added and the rest named); menusim pictures of both choices and of the Done page |
| S24 | P9 | The ROM tour opens the real F8 > Cores and ROMs page, marks the first core's line, then the `missing` part of it, then names the folder `<core>/roms/` and says that VICE's names work (T289); the wording agrees with the wizard's ROM page (D10: both stay) | menusim pictures at 480p and 720p (`_wiz`: C128 with a missing ROM, a core with `no folder yet`); `test_wizard` (the text and the first missing core come from `cm_rom_list`, not from the TOML) |
| S25 | P9 | A machine with no missing ROM gets the variant that says so and does not mark a `missing` part that is not there (S14) | menusim picture with a tree whose cores have all ROMs |
| S26 | P10 | The folder tour shows the File Browser inside the first core folder that has its three sub-folders (`$core`), marks `roms/`, `saves/` and `configs/` one after the other, and each panel says what it is for; with no such folder it shows the text only (S14) and the page of T294 stays the way to make them | menusim pictures with `_wiz` (folders present) and with a tree without folders; `test_wizard` (the browser path is built with `corefolder_dir`/`corefolder_sub`, as T294's folder step) |
| S27 | P12 | F8 > Setup starts the whole run or one tour by itself; a tour started by itself ends at its last step and writes nothing but what its `do` steps did | menusim: F8, Setup, the pick, one tour (pictures); `test_coach` (no `[Setup]` write, no Done page for a single tour) |
| S28 | P11 | Anchors are grammar, not code: no core name and no page name beyond the intents' names is in the resolver; a new anchor kind needs no change in a core's code | `check_d24` rc 0, `check_core_names` ok (lint); `test_coach` (the resolver over a table of two fake views) |
| S29 | P3, P11 | A core plays a tour of its own menu: a core's TOML carries steps of the same keys; the core app plays it over its live menu with `item:<node id>` anchors; ESC ends it; no per-core code in `coreapp/` | host unit for the shared flow module (same parser tests as the host); `tests/ui` feature with a core profile (`# core: <profile>`, keys, pictures of a marked row of that core's menu, 960x540 and 480p); `check_d24` rc 0; board step B2: the core's tour at its first start |
| S30 | P6 | RAM and redraw: a key in a coach step redraws the four frame strips and the panel's labels only; the panel is one `TrxPage`; the resident LVGL objects are counted and written in §5 | `pages_lint.sh` (panels count 10, all page changes through `TrxPage`); the render bench's object count; menusim `--stats` for the key (R8) |
| S31 | P1, P7 | The wizard's page 1 text says what is true: with `do` steps "Nothing changes until you pick a change on a page and press RETURN" is false (`host/app/wizardFlow.toml:18`); the text names the steps that change something | menusim picture of page 1; `test_wizard` (the built-in flow equals the generated `.inc`) |

## §3 Decision

- **D1 (Alex, 2026-12-12): flows per occasion and the player as an SDK function, for 0.3.3.** Quoted under Origin.
- **D2 (Alex, 2026-12-12): host.cfg names the pending occasion.** Alex (translated): "Can't we set a flag in the config file?" and then
  "Better would be: Wizard = new / update / none." T294 D20 builds the item `[Setup] Wizard` with these three values for 0.3.2: `new` is written by
  the boot that creates host.cfg and plays the new-installation flow; `none` is the default; `update` exists but nothing sets or plays it in 0.3.2.
  This spec decides who sets `update` (P2) and which flow plays it.

- **D3 (Alex, 2026-12-12): the boot menu steps of P5 come with this spec in 0.3.3, not in 0.3.2.** Asked in the board test of T294 (Alex,
  translated: "what the wizard does not do at all is show the boot menu, set Auto, the number of cores / take cores into the menu"):
  extend T294 for 0.3.2 or take them into T299 for 0.3.3? Alex: "0.3.3 with T299".

### Design (proposal, UX agent 2026-12-12)

Everything below is a proposal. It is read from the code as of 2026-12-12 (file:line in each item); nothing is built. The decisions that are
Alex's are in §6.

**Why this shape (read, 2026-12-12).**
- Every action of the host menu is already an intent with a name (`HC_ACT_LIST`, `host/app/lib/host_core.h:48-67`: `nav.edit`, `entry.default`,
  `browse.add`, `config.list`, `set.inc` ...). A key resolves to one in its context (`hc_resolve`, key map `host_core.cc:50-90`; `A` in the Edit menu is
  `ENTRY_DEFAULT`, `host_core.cc:88`). The service reaches the same intents. So "the person pressed A on F5" is one fact the model already has: the intent
  `entry.default` ran.
- Every key bar is built from segments, each tied to the intents whose key it names (`struct Seg`, `host_core.cc:216-224`; `F_MENU`, `F_BROWSE`
  `host_core.cc:233-254`), joined by four spaces. So "the key bar's `A auto`" has an identity: the segment of intent `entry.default`.
- The rail's five items are objects of the screen (`nav_box[NAV_N]`, `hostui.cc:954`); the declared rows of F8 have declared names
  (`settings.boot`, `settings.cores`, `hostdecl.cc:101-111`); the search overlay already opens "the page of a hit and selects its row" (manual
  4.4.4).
- The F keys are on the rail, not in the key bar (`docs/manual/04-boot-menu.md:8-16`, picture `boot720.png`). A mark on "F5" is a mark on the rail item
  `F5 Edit menu`.
- A small panel over a live page exists twice: the T192.4 search overlay (`hostui.cc:4577`, `trx_find_show`) and the config overlay
  (`hostui.cc:2608-2625`, with a 72 % dimmer, `oc_root` opacity 184). A panel with a four-strip frame exists once: the list selection
  (`marks_build`, `hostui.cc:1094`). The wizard's own panel is full-page with an opaque backdrop (`hostui.cc:3063-3066`, D17 of T294). A coach step needs no
  backdrop: the page is the subject.
- Every key is the wizard's while it is open (`HCX_WIZARD`, `host_core_ui.cc:827`); no F key and no view key reaches the page below. A do-it step
  must let exactly some of them through.

**Two kinds of page, one player.** A step of type `info`, `picture`, `folders`, `roms` is a panel page as in T294 (backdrop, full panel). A step of
type `mark`, `do` or `menu` is a coach page: no backdrop, the live view under it, a mark and a small panel. The counter stays "Setup n/N" over the six
steps of T294 D4; the steps of one tour (key `tour`, below) count as one step, and the panel shows the position inside the tour at its right edge
(`2/7`, the place of the ROM list's `1-11 of 20`, T294 D15).

**Anchors.** A step names the element by a string `kind` or `kind:name`. The grammar is small and the names are the host's existing names. The
resolver is the screen's (it has the objects); the model only carries the string, so no LVGL is in the shared module.

| Anchor | Element | Resolved from | Example |
|---|---|---|---|
| `nav:<intent>` | the rail item whose key is that view's | `nav_box[]`, `hostui.cc:954`; names `nav.menu`, `nav.browse`, `nav.edit`, `nav.net`, `nav.settings` | `nav:nav.edit` |
| `key:<intent>` | the segment of the key bar that names that intent | the footer's `Seg` table (`host_core.cc:216-254`) and the label's text, measured per line with `lv_text_get_size` as `set_foot` does (`hostui.cc:1031`; the compact bar wraps between segments) | `key:entry.default` |
| `row:sel`, `row:#<n>`, `row:<name>` | the selected row, the n-th visible row, the visible row with that name | the page's row objects (`Row`, `hostui.cc:1217`, `:1353`); a row not in the window is not found (S14) | `row:#1`, `row:roms` |
| `part:<tag>` | one part of the selected row: `auto`, `config`, `state`, `path` | the parts the row family builds (the `auto` badge, the `C` column, the pictogram, the path line); a part the row lacks is not found | `part:auto` |
| `item:<declared name>` | an F8 row by its declared name | the table `hostdecl.cc:101-111` | `item:settings.boot` |
| `status` | the status line under the list | the page's status label | `status` |
| `title` | the page title | the page's title label | `title` |

No `area:` anchor: an element that fills the page cannot be marked without the panel covering what it points at (S10, S11). A whole list is marked
by its first row.

An anchor, a `wait` or a `goto` the host does not know is data, not an error: the step runs as a plain panel (S13). Contrast: a `type` the host does not
know still refuses the whole file (T294 design, `wizard.cc:243` reads `type`; a flow with a new type on an older host runs the built-in flow and page 1 says
so); a flow written for 0.3.3 therefore degrades cleanly on 0.3.2.

**Flow TOML: new keys and step types.** The reader's subset stays (`[[step]]`, `key = "string"`, `key = ["a", "b"]`, comments; T294 design).

| Key | Used by | Meaning |
|---|---|---|
| `type = "mark"` | step | a coach page: panel and mark, RETURN goes on |
| `type = "do"` | step | a coach page that waits for the person's key (below) |
| `type = "menu"` | step | an action step as `folders`: the cores in `cores/` that are not in the boot menu, two choices (`yes`, `no`, as T294 D11) |
| `tour = "<name>"` | any step | consecutive steps with the same name are one tour: one number in "Setup n/N", a position at the panel's right edge, a name for F8 > Setup (P12) |
| `anchor = "<anchor>"` | `mark`, `do` | the element (table above); none: a centred panel (C= at power-on is not on the screen) |
| `goto = "<name>"` | `mark`, `do`, `menu` | the view the step needs, brought up by the player when the step is entered and again when the person comes back with LEFT: `nav.*`, `set.cores_open`, a declared name (`settings.boot` selects its row), or `browse:<path>` (the File Browser inside a folder; `$core` is the first core that has its three folders, as in T294's folder step). Only intents that change what is shown, never one that writes |
| `wait = ["<intent>", ...]` | `do` | the step goes on when one of these intents ran (not refused) from the person's key; names are `HC_ACT_LIST` names |
| `allow = ["<intent>", ...]` | `do`, `mark` | intents that pass through to the view without ending the step (typically `cursor.up`, `cursor.down`) |
| `hint` | `do` | the panel's line when another key is pressed ("Press A to continue."); default: `Press <key> ...` made from the first `wait` name's key |
| `title`, `text` | all | as T294 |

A flow file of the T294 six steps keeps running unchanged: the old step types and keys are untouched, and the raise of the limits (S31, §6) is the only change
the reader needs for the tours.

**Keys in a coach step.** Context `HCX_WIZARD` stays, with a coach state. The keys:

| Key | Action |
|---|---|
| RETURN | next step (on a `do` step: skip, nothing is done); never the view's RETURN (never `entry.start`) |
| LEFT | back (the previous step's `goto` is played again) |
| ESC, RUN/STOP | ends the wizard, as on every page (T294 D4, D16) |
| the waited key (`wait`) | goes through to the view and acts; the step goes on when the intent ran and its note is not a failure |
| `allow` keys | go through to the view, the step stays |
| any other key | nothing happens; the panel's hint line says which key to press |

The player resolves the key in the view's context, not in `HCX_WIZARD`: `act = hc_resolve(view_ctx, key)`; if `act` is in `wait` or `allow` it is
handed to the normal handler (`host_core_ui.cc`, the branch after `:827`); then the player is told the intent and its outcome. The outcome is a new field of
`HcUiResult` (`host_core_ui.h:84` has none): `done`, false when the intent refused (its note tone is warning or bad; `hc_ui_note` carries the tone). The
intents of S17 are refused at parse time. F keys are not passed unless they are the waited intent: the person cannot wander off the tour by accident, ESC is the
way out.

**The key bar in a coach step.** The view's own bar names keys the tour blocks (`C rename` on F5 while the step waits for `A`). R10: each context owns
its foot and names exactly the keys that work in it. So the player replaces the bar: the segment of the waited intent (taken from the view's `Seg`
table, so its words are the view's), the passed keys, then `RETURN next` (`RETURN skip` on a `do` step), `LEFT back`, `ESC ends`. A `key:<intent>` anchor
marks that segment in this bar. The status line of the view stays and is never covered.

**The coach panel: placement rules.** The panel is one overlay object group in the overlay container, shown and hidden with `TrxPage` (T167 rule,
`hostui.cc:1086`; `pages_lint.sh` keeps it).
1. Mark = the element's rectangle grown by 3 px on every side, cut to the content area (right of the rail, between the header and the key bar), frame 3 px, in
   cyan (the colour of the `host` label in the header). The selection mark of lists is violet (`marks_build`): a mark in the same colour would read as a
   second cursor (R11: a device must carry information).
2. Panel width: the text's widest line plus 40 px, at most 400 px at 960 px; at 480p at most the content width minus 16 px. Text: at most three lines of
   `F_SMALL`, at most 5 lines with the title; the title is `Setup n/N - <title>`, the tour position at its right edge.
3. Candidate sides in this order: below the mark, right of it, above it, left of it; gap 10 px; the panel is cut inside the content area. A candidate is
   valid when it meets neither the mark, nor the status line, nor the key bar, nor the header chips. Of the valid candidates the one that covers the fewest
   visible labels wins, ties by the order above. (`lv_obj_get_coords` of the screen's labels; no knowledge of what a label means.) For the folder tour this
   puts the panel over the right-hand info pane, for the ROM tour under the marked line (wireframes below).
4. No valid candidate: the panel is centred in the content area at its smallest size, no connector, and the mark stays (it is never covered because rule 3
   keeps a candidate away from it; centring is used only when the anchor is not found, S14).
5. A connector, 2 px, cyan, from the panel's edge to the mark's nearest edge. It is the only arrow; there is no bitmap and no animation.
6. No dimmer. The page under the panel stays at full brightness (the config overlay's 72 % dimmer repaints the whole content area for each change; a key in a
   coach step repaints four strips and the panel, S30).
7. The anchor is resolved again whenever the wizard's revision changes, the view is built again or the canvas is laid out again for another output mode (the start-up case is
   `trx_splash_relayout`, `hostui.cc:2319`), so the mark follows at 480p, 720p and 1080p (S12).

**Wireframes** (960x540 canvas; 1 character = 10 px across, 1 line = about 20 px down; the key bar is drawn one line high; `####` the mark, `====` the coach
panel, `:` the connector, `[[ ]]` the marked key).

Step M1 of the menu tour: a mark on the selected row of the boot menu (`anchor = "row:sel"`, `goto = "nav.menu"`).

```
+--------------------------------------------------------------------------------------------------+
| TRX64 host                                  app 0.3.3  host 0.3.3  [SD] [USB]  LAN 192.0.2.189   |
+-------------------+------------------------------------------------------------------------------+
|                   | Boot menu                                                                    |
| > F1 Boot menu    | Pick a core.                                                                 |
|                   |                                                                              |
|   F3 File Browser | ############################################################################ |
|                   | # Com  Commodore 128                           auto    1.0  P  (ok)        # |
|   F5 Edit menu    | ############################################################################ |
|                   |             ^                                                                |
|   F7 Network      |             :                                                                |
|                   |   +==========================================+                               |
|   F8 Settings     |   | Setup 5/6 - Boot menu                2/7 |                               |
|                   |   |                                          |                               |
|                   |   | Each row is a core you can start.        |                               |
|                   |   | The circle at the right is its state:    |                               |
|                   |   | green starts, yellow needs a check       |                               |
|                   |   | with R, red does not start.              |                               |
|                   |   |                                          |                               |
|                   |   +==========================================+                               |
|                   |                                                                              |
|                   |                                                                              |
|                   |                                                                              |
|                   | hash ok                                                                      |
|                   |                                                                              |
+-------------------+------------------------------------------------------------------------------+
| RETURN next    LEFT back    ESC ends                                                             |
+--------------------------------------------------------------------------------------------------+
```

Step M4: a `do` step on the Edit menu, the mark on the key `A auto` in the key bar (`anchor = "key:entry.default"`, `wait = ["entry.default"]`,
`allow = ["cursor.up", "cursor.down"]`). The bar is the player's.

```
+--------------------------------------------------------------------------------------------------+
| TRX64 host                                  app 0.3.3  host 0.3.3  [SD] [USB]  LAN 192.0.2.189   |
+-------------------+------------------------------------------------------------------------------+
|                   | Edit menu                                                                    |
|   F1 Boot menu    | Order, auto entry and names. Boot behaviour: F8.                             |
|                   |                                                                              |
|   F3 File Browser | +--------------------------------------------------------------------------+ |
|                   | | Auto: Commodore 128      Menu: /Flash/boot.cfg                           | |
| > F5 Edit menu    | +--------------------------------------------------------------------------+ |
|                   |                                                                              |
|   F7 Network      | +--------------------------------------------------------------------------+ |
|                   | | Commodore 128   /SD/cores/c128.cor                 auto  (ok)  1.0       | |
|   F8 Settings     | +--------------------------------------------------------------------------+ |
|                   |                                                                              |
|                   | +--------------------------------------------------------------------------+ |
|                   | | Apple IIe   /SD/cores/apple2.cor                   (ok)  1.0             | |
|                   | +--------------------------------------------------------------------------+ |
|                   |         +==========================================+                         |
|                   |         | Setup 5/6 - Boot menu                4/7 |                         |
|                   |         |                                          |                         |
|                   |         | Press A to make the selected core the    |                         |
|                   |         | auto core. It starts at power-on when    |                         |
|                   |         | Boot behaviour is Auto.                  |                         |
|                   |         +==========================================+                         |
|                   |                 :                                                            |
+-------------------+------------------------------------------------------------------------------+
| UP/DOWN select    [[A auto]]  RETURN skip    LEFT back    ESC ends                               |
+--------------------------------------------------------------------------------------------------+
```

Step R1 of the ROM tour on F8 > Cores and ROMs (`goto = "set.cores_open"`, `anchor = "row:#1"`). The panel sits under the marked line and covers other
cores' lines, which the step is not about.

```
+--------------------------------------------------------------------------------------------------+
| TRX64 host                                  app 0.3.3  host 0.3.3  [SD] [USB]  LAN 192.0.2.189   |
+-------------------+------------------------------------------------------------------------------+
|                   | Cores and ROMs                                                1-17 of 20     |
|   F1 Boot menu    | Each core keeps its ROMs and saves in a folder beside its .cor.              |
|                   | Cores (folder beside the .cor, its ROM files, its saves)                     |
|   F3 File Browser | ############################################################################ |
|                   | # SD amiga.cor        ROMs 0/1   saves 0   missing Kickstart               # |
|   F5 Edit menu    | ############################:############################################### |
|                   |                 +==================================================+         |
|   F7 Network      |                 | Setup 4/6 - ROMs                     1/3         |         |
|                   |                 |                                                  |         |
| > F8 Settings     |                 | ROMs 0/1: one ROM file is needed, none is there. |         |
|                   |                 | The names after missing are the files the core   |         |
|                   |                 | looks for. Any one of them works.                |         |
|                   |                 |                                                  |         |
|                   |                 +==================================================+         |
|                   |   SD c128.cor         ROMs 0/1   saves 0   missing boot0.rom                 |
|                   |   SD c264.cor         ROMs 0/2   saves 0   missing kernal.bin, ...           |
|                   |   SD coleco.cor       no folder yet                                          |
|                   |   SD ddt_novic.cor    no ROMs    saves 0                                     |
|                   |                                                                              |
|                   |                                                                              |
|                   |                                                                              |
|                   |                                                                              |
+-------------------+------------------------------------------------------------------------------+
| RETURN next    LEFT back    ESC ends                                                             |
+--------------------------------------------------------------------------------------------------+
```

Step F2 of the folder tour in the File Browser (`goto = "browse:$core"`, `anchor = "row:roms"`). The panel takes the right side: it covers the browser's
info pane, not the rows `saves/` and `configs/` of the next steps.

```
+--------------------------------------------------------------------------------------------------+
| TRX64 host                                  app 0.3.3  host 0.3.3  [SD] [USB]  LAN 192.0.2.189   |
+-------------------+------------------------------------------------------------------------------+
|                   | File Browser                                                                 |
|   F1 Boot menu    | Media and files. A adds to the menu, C copy, M move, DEL delete.             |
|                   |                                                                              |
| > F3 File Browser | +---------------------------------+  +-------------------------------------+ |
|                   | | /SD/cores/c128/                 |  |                                     | |
|   F5 Edit menu    | |                                 |  | +================================+  | |
|                   | | > ..                            |  | | Setup 3/6 - Core folders   2/4 |  | |
|   F7 Network      | |#################################|  | |                                |  | |
|                   | |# > roms                        #|<-- | roms/ holds the ROM files of   |  | |
|   F8 Settings     | |#################################|  | | this core. A missing file is   |  | |
|                   | | > saves                         |  | | named on F8 > Cores and ROMs.  |  | |
|                   | |                                 |  | +================================+  | |
|                   | | > configs                       |  |                                     | |
|                   | |                                 |  |                                     | |
|                   | | * c128.cfg                1 KiB |  |                                     | |
|                   | |                                 |  |                                     | |
|                   | |                                 |  |                                     | |
|                   | |                                 |  |                                     | |
|                   | |                                 |  |                                     | |
|                   | +---------------------------------+  +-------------------------------------+ |
|                   |                                                                              |
|                   |                                                                              |
+-------------------+------------------------------------------------------------------------------+
| RETURN next    LEFT back    ESC ends                                                             |
+--------------------------------------------------------------------------------------------------+
```

**The tours (the texts are proposals; English UI text, no internal terms).** Each is a sequence of the steps above in the flow file; the player has no
text of its own.

Menu tour (P8, carries P5), `tour = "Boot menu"`:
- M0 `menu` (P5): "3 cores are on the card but not in the boot menu: coleco, ddt_novic and snes." Choices `Put them into the boot menu` / `Leave them out`. Later:
  "F3 adds a core, F5 removes one."
- M1 `mark`, `goto = "nav.menu"`, `anchor = "row:sel"`: "Each row is a core you can start. The circle is its state: green starts, yellow needs a
  check with R, red does not start. RETURN starts the core; here RETURN goes on."
- M2 `mark`, `anchor = "key:config.list"` (absent when the selected core has no configs, S14): "RIGHT opens the configs of a core that has some, marked
  C. A config is a saved set of the core's settings."
- M3 `do`, `anchor = "nav:nav.edit"`, `wait = ["nav.edit"]`: "Press F5. The Edit menu orders the boot menu."
- M4 `do`, `anchor = "key:entry.default"`, `wait = ["entry.default"]`, `allow = ["cursor.up", "cursor.down"]`: "Press A to make the selected core the auto core. It
  starts at power-on when Boot behaviour is Auto."
- M5 `mark`, `anchor = "part:auto"`: "The auto tag moved to this core." (the row that now carries it).
- M6 `do`, `goto = "settings.boot"`, `anchor = "item:settings.boot"`, `wait = ["set.inc", "set.dec", "set.activate"]`: "Boot behaviour decides what happens at power-on.
  RIGHT changes it: Auto starts the auto core, Last the core you used last, Menu shows this menu."
- M7 `mark`, no anchor: "Hold C= while you switch the board on to see the boot menu, whatever Boot behaviour says."
- M8 `mark`, no anchor: "C= + SPACE opens the search: it finds any page or row of the menu by its name."

ROM tour (P9), `tour = "ROMs"`, after the wizard's own ROM page (T294 D10: both stay):
- R1 `mark`, `goto = "set.cores_open"`, `anchor = "row:#1"`: "Each line is a core. ROMs 0/1: one ROM file is needed and none is there. The names after
  missing are the files the core looks for; any one of them works."
- R2 `mark`, no anchor: "Copy the file into the core's roms/ folder on the card, by FTP or with a card reader. VICE's file names work for every Commodore core. No ROM comes
  with the firmware."
- R3 `mark`, `anchor = "title"`: "This page is the maintenance view: open it again from F8 > Cores and ROMs whenever a ROM changes."

Folder tour (P10), `tour = "Core folders"`, after T294's folder choice:
- F1 `mark`, `goto = "browse:/SD/cores"`, `anchor = "row:$core"`: "Each core has its .cor file here and a folder with the same name."
- F2 `mark`, `goto = "browse:$core"`, `anchor = "row:roms"`: "roms/ holds the ROM files of this core."
- F3 `mark`, `anchor = "row:saves"`: "saves/ holds its saves and snapshots."
- F4 `mark`, `anchor = "row:configs"`: "configs/ holds the configs you save in the core's menu. The core writes its settings file itself."

**The player is shared (P3, P4).**
- The flow reader, the step list, the coach state machine (what a key does, when a `do` step goes on, the Done page's rows) and the anchor grammar move from
  `host/app/lib/wizard.cc`, `host_core_wiz.cc` to a generic module under `coreapp/src/` (the host already reads `coreapp/src` files such as `hostcfg.cc`,
  `corefolder.cc`, `hostshare.h`). No LVGL, no FreeRTOS, as `host_core_wiz.h` says today. The name is not "wizard": the core app has a different
  `MenuWizard` (`coreapp/src/menuflows.h:8-12`, `menuctl.h:533-535`: a module's pad-mapping wizard that owns the keys), and two things of that name in one
  menu controller would be read as one. The proposal is `tour`/`coach` for the module's names; the user-visible word stays "Setup" in the host.
- The screens differ. The host draws with `hostui.cc`; the core app draws with its own renderer (`uicore`). Each app supplies the resolver (anchor string
  -> rectangle, or "not found") and the intent source: the host's intents (`HC_ACT_LIST`), the core app's (`MenuCtl::run_intent`, `menuctl.cc`).
- Anchors in a core's menu: `item:<node id>`, `tab:<id>`, `area:<F key>` names come from the core's TOML menu descriptor (the node ids it already carries,
  `cores/<name>/app/desc.toml`). The grammar is identical; the names are the core's data (D24: no core name in code). Where a core's tour is stored (the
  descriptor, or a file beside it) follows T239.3's TOML contracts and is not decided here.
- The core app opens a tour only where it opens its search overlay: from an idle page, not in an application's screens, not while a text field, a
  picker, a job, a `MenuWizard`, the viewer or a question holds the keys (`MenuCtl::find_can_open`, `menuctl.cc:5967`).
- In the core app a tour is one more key-table stage (as `KS_WIZARD` for the pad wizard, `menuctl.cc:4968`), so its keys and its bar come from the same
  stage table as every other context (R10).

**What a person's real actions mean.** A `do` step runs the real function: A on F5 changes `boot.cfg`; RIGHT on `Boot behaviour` changes `host.cfg`. The
Done page lists these as it lists the changes of T294 D13 (`Auto core: Commodore 128`, `Boot behaviour: Auto`). Page 1 of the flow says so (S31): T294's
page 1 promises "Nothing changes until you pick a change on a page and press RETURN" (`host/app/wizardFlow.toml:18`), which a `do` step contradicts. Whether
a do-it step may act for real is Alex's question (§6, Q2).

**Limits that bind (read).** The reader refuses more than 12 steps (`WZ_STEPS`, `wizard.h:14`; `wizard.cc:206-208`) and a flow file over 8192 bytes
(T294 design, `wz_flow_read`). The six steps of T294 use about 2.6 KB. The tours above are about 24 more steps and about 7 KB of text with their keys. Both
limits rise, or the tours are separate files (§6, Q9). `WizMem` holds `WzFlow` once per open (4.4 KB at 12 steps, T294 §5); 32 steps are about 12 KB of
the heap while the wizard is open, plus 74 bytes per step for the Done page's rows.

**Resident objects.** The coach panel adds one overlay group: four frame strips, one connector, one panel box with title, three text lines, a position
label and a hint label (about 12 objects, resident once built as every overlay panel, `pages_lint`: 9 overlay panels today, 10 with it). The wizard's own
panel and backdrop stay for the panel pages.
- **D4 (Alex, 2026-12-12): the tours replace pages 3-5 of T294.** Asked (§6 Q1): replace the explaining text of pages 3, 4 and 5 with the tours and
  keep the choices (folders, ROM list); keep pages 3-5 and end each with an optional tour; or keep the wizard and offer the tours only from F8 > Setup.
  Alex: replace pages 3-5 (the UX proposal (a)).
- **D5 (Alex, 2026-12-12): a do-it step acts for real; the Done page lists it.** Asked (§6 Q2): may a do-it step change something (A on F5 sets the
  auto core, RIGHT on Boot behaviour changes it)? Yes, and the Done page lists it; yes, with an undo row on the Done page; or no, the tour only marks.
  Alex: yes, the Done page lists it (the UX proposal (a)). Page 1's sentence "Nothing changes until you pick a change on a page and press RETURN" is to
  be rewritten for it (S31).
- **D6 (Alex, 2026-12-12): RETURN in a coach step is always next.** Asked (§6 Q3): RETURN always goes to the next step (RETURN on a marked boot-menu row
  starts no core), or the view's RETURN acts and another key (SPACE) goes on? Alex: always next (the UX proposal (a)).
- **D7 (Alex, 2026-12-12): the first-start run plays all three tours.** Asked (§6 Q4): all three in the order folders, ROMs, menu; only the menu
  tour (the other two from F8 > Setup); or none (all from F8 > Setup)? Alex: all three.
- **D8 (Alex, 2026-12-12): F8 > Setup opens a pick list.** Asked (§6 Q5): one row `Setup` that runs everything (T294 D18); a pick list with `Setup` and
  one row per tour; or one F8 row per tour? Alex: the pick list (`Setup` = the whole run, then one row each for the folder, ROM and menu tours).
- **D9 (Alex, 2026-12-13): "creating folders" means the core folders only.** Asked (§6 Q6): the core folders of T240 (explained and made by the folder
  step, as T294); also a `New folder` key in the File Browser (own spec); or both? Alex: the core folders only. No `New folder` key.

## §4 Deliberately out

(Proposals of the UX agent 2026-12-12, to decide with Alex; none is decided.)

- Copying a ROM or a core inside the wizard (the F3 copy and move flow, `browse.copy`): the ROM tour names the way (FTP, card reader, F3), it does not run it.
- A way to get ROMs (download, registry): T239.4 part 2, as T294 §4.
- A practice mode that blocks writes (a `do` step is a real action, §6 Q2).
- Tours for F7 Network and WiFi, the Picture page (V), the File Browser's other keys (format, convert, update, restore) and the web page.
- A `New folder` key in the File Browser: the browser has none (`host_core.cc:71-73` and the key table `docs/manual/05-file-browser.md:35-48` list no such intent). It is a
  product feature with its own spec, not a wizard step (§6, Q6).
- Marks on the board or on the keyboard (C= at power-on is text only), animations, sound, bitmap arrows, typing practice.
- Content of the tours of each existing core: this spec builds the mechanism and the host's three tours; a core's tour is that core's task.
- Per-tour "seen" flags and a progress record: `[Setup] Wizard` (T294 D20) stays the only mark.
- Localisation: English only, as the menu.
- A coach step over the picture question (T164 Q7), a running job or the wizard's own pages: the question comes first, as in T294.

## §5 Building

(empty)

## §6 Open questions (Alex)

One question per line; each has its options. UX proposal marked where there is one. Nothing is decided.

- **Q1** (answered: D4) Where do the tours sit in the six steps of T294 D4? (a) They replace the explaining text of pages 3, 4, 5 and keep the choices (folders, ROM list); (b) pages
  3-5 stay as built and each ends with "Show me on the real menu" (a tour, optional); (c) the wizard stays as built and the tours are only in F8 > Setup. UX proposal: (a).
- **Q2** (answered: D5) May a do-it step act for real (A on F5 changes the auto core; RIGHT on Boot behaviour changes it)? (a) Yes, and the Done page lists it; (b) yes, with an undo
  row on the Done page that puts the old value back; (c) no, the tour only marks and the person presses RETURN. UX proposal: (a).
- **Q3** (answered: D6) RETURN in a coach step: (a) always next, never the view's RETURN (a person who presses RETURN on a boot-menu row does not start the core); (b) the view's
  RETURN acts and another key (SPACE) goes on. UX proposal: (a), as every wizard page.
- **Q4** (answered: D7) Which tours does the first-start run play? (a) All three, in the order folders, ROMs, menu; (b) only the menu tour, the other two from F8 > Setup; (c) none, all
  from F8 > Setup.
- **Q5** (answered: D8) What does F8 > Setup become? (a) One row `Setup` that runs everything (today, T294 D18); (b) a pick list: `Setup` and one row per tour (R10: one row per
  action); (c) one row each in F8 for the tours.
- **Q6** (answered: D9) "Creating folders": (a) the core folders of T240 only (explained and made by the folder step, as T294); (b) also a `New folder` key in the File Browser (a product
  feature, own spec); (c) both.
- **Q7** Take cores into the menu (P5): (a) one choice adds every core found, up to 32; (b) a list with a cursor, A adds the selected one (the F3 way, repeated); (c) only the
  cores the person marks. What if more than 32 cores are found?
- **Q8** When does a core's own tour (P3) play? (a) At the core's first start (no settings file yet); (b) only from a row of the core's menu; (c) both.
- **Q9** Limits of the flow file (12 steps, 8192 bytes today): (a) raise them in one file to about 32 steps and 16 KB; (b) one file per tour (`/Flash/trx/tours/<name>.toml`), the
  wizard's file lists them.
- **Q10** Where does the ROM tour end up beside the wizard's ROM page (T294 D10: both stay)? (a) Keep both: the page is the state of every core, the tour the page you return to;
  (b) drop the tour and let the ROM page's text point at F8 > Cores and ROMs.
