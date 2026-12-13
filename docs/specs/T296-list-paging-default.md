# T296 — + and - page every list of the menu by default; a view may give the keys another meaning

**Status:** BUILT, merged into integration 2026-12-11 (#316); board steps open (§5).
**Repo:** TRX64U-MultiCore — the shared list code of the SDK (host menu and core app), the host's Cores and ROMs page.
**Number:** T296 (registry: the table in `TODO.md`).
**Issue:** [#311](https://github.com/Jondalar/TRX64U-MultiCore/issues/311) (0.3.2 backlog item, Alex 2026-12-11).
**Origin:** board test of 0.3.1 (2026-12-11, T292 S5): in the host's Cores and ROMs page `+` and `-` do not page. Alex (translated):
"+/- do not page here .. that should be the SDK's default and the view can rewrite it (see Edit F5 in the boot menu)."
**Depends on:** T209 (one-line lists), T292 P3 (Cores and ROMs with up to 64 cores).
**Milestone:** M3.

---

## §1 The problem

Every list paged by its own code, and only some of them. Read from the code (2026-12-11, before this change):

| # | List | Where | Paged with + / - before | Own meaning of + / - |
|---|------|-------|-------------------------|----------------------|
| H1 | Boot menu (F1) | `host_core.cc` key map, `host_core_nav.cc` `hc_nav_act` | yes, own intent `MENU_PAGE_*` | none |
| H2 | File Browser (F3), its copy/move pick, the .cfw/.ue2 pick | `host_core.cc` (three contexts, three copies of the row), `host_core_nav.cc` `browse_page` | yes, own intent `BROWSE_PAGE_*` | none |
| H3 | Config overlay over F1 / F3 | `host_core_cfgov.cc`, `host_core_ui.cc` `cfgov_input` | no (8 rows, long config lists scroll one row at a time) | none |
| H4 | Boot menu editor (F5) | `host_core_nav.cc` `HCX_EDIT` | no, and no Page Down / Page Up either | + / - (and =) move an entry up / down (`host_core.cc`, ENTRY_MOVE_*) |
| H5 | Cores and ROMs (F8) | `host_core_cm.cc` `key_inner` | no (UP / DOWN scroll one line; the 0.3.1 board test) | none |
| H6 | Settings (F8), WiFi page, Picture page | `host_core_nav.cc` `hc_nav_settings_act`, `hc_nav_wifi_act`; `host_core_ui.cc` `hc_ui_pm_key` | no | none; all rows are visible (nothing to scroll) |
| H7 | WiFi access point list (modal job) | `host_core_flow_wifi.cc` | yes, a private `sel +/- rows` copy (no window, no margin) | none |
| H8 | WiFi authentication pick (modal job) | `host_core_flow_wifi.cc` | no | none; 9 rows (a window when the pick shows fewer) |
| C1 | Library browser (F3 layout `library`) | `menuctl.cc` `page()`, `menukeytab.cc` `KS_PAGING` | yes, intent `MI_PAGE_BROWSER` and an inline copy of `listwin_page` | none |
| C2 | Generic pages (rows of a tab, a split or status page) | `menuctl.cc` `page()` (ten rows), `KS_MAIN` Page Up / Down | Page Up / Down only; + / - are the volume keys (`KS_VOLUME`); the foot says "+/- PAGE" when the list is longer than its window (T209 D4) - a foot that named keys that did not page | none |
| C3 | Picker lists (picklist / node `list`, "load set", file / folder picker) | `menuctl.cc` `pick_key`, three raw handlers with ten-row copies | Page Up / Down only | none |
| C4 | Pick pages that fit (search form, picture modes) | `menuctl.cc` `pick_key` | no | none; 5-7 rows |
| C5 | Sheet of a file's actions (`chooser_`) | `menuctl.cc` | Page Up / Down (`move(10)`) | none; a short sheet |
| C6 | Text viewer, monitor / memory grid, application screens | `KS_VIEWER`, `KS_APP`, `KS_APP_TERM` | own keys | all keys are the view's own (a text, not a list of rows) |

Where the keys were read: the host has one key map (`HcKey` table, context per page) and the core application has one stage table (`KeyRow`, `menukeytab.cc`);
`listwin_page` / `listwin_fix` (`coreapp/src/listwin.h`, the host builds it from `coreapp/src`) is the movement the host's lists use; the core application's Library
had an inline copy of it (`MenuCtl::page`). The volume keys: `KS_VOLUME` (C64 keyboard SHIFT+ / SHIFT- = `{` `}`, USB `+` `_` `-`), live on every idle page.

## §2 Scenarios - what proves it is solved

| S | Scenario | Proof |
|---|----------|-------|
| S1 | Every list context of the host takes + / - / Page Down / Page Up as a page without a row of its own (`hc_ctx_is_list`); a context that is no list (questions, colour test, network page) does not | `tests/hostapp/test_listpage.cc` (units: key map for 9 list contexts, 5 non-lists) |
| S2 | A view may take the keys for itself: the boot menu editor keeps + / - as move up / down and Page Down / Page Up page; its foot names `+/- move ... PGDN/PGUP page` | `test_listpage.cc` (resolve, legend); menu simulator log of F5, `+`, `-` (the entry moves and moves back) |
| S3 | One page function: the boot menu and the editor page as `listwin_page` does (the editor with its own window); the settings and WiFi page (all rows visible) go to the last / first row | `test_listpage.cc` (menu 20 entries to both ends, editor against `listwin_page`, settings, WiFi page); `test_browser_n.cc` (browser, 3000 entries, now through `LIST_PAGE_*`) |
| S4 | Cores and ROMs pages with + / - (the lines move by the rows the page shows, no line skipped), its foot names the keys once the list is longer than the window | menu simulator, tree `cmbig` (88 lines): `cmbig_top.png` (lines 1-15, foot `UP/DOWN scroll  ESC back  +/- page`), `cmbigp.png` (16-33) |
| S5 | The config overlay, the WiFi access point list and authentication pick page with the same default; the access point list's private copy is gone | overlay: menu simulator, tree `cfgpg` (mktree.py: one entry, 16 configs listed, 18 rows, 8 shown): `cfgov_top.png` (1-8 of 18), `cfgov_pp.png` (+ +: 11-18, selection on its row 2), `cfgov_pppm.png` (+ + + -: 3-10); WiFi access point list: `tests/hostapp/test_hostwifi.cc` scenario `scan_many_paging` (30 access points, 10 rows: sel/first 0/0, 12/10, 22/20, 29/20, 17/10, 7/0, 0/0 equal `listwin_page` at every key, blocking and stepped job); the authentication pick (9 rows, all shown) has no second page |
| S6 | The core application: + / - page every list - the Library (as before, through `listwin_page`), a generic page whose list is longer than its window, the picker lists; the volume keys stay SHIFT+ / SHIFT- there | `tests/coreapp/test_listpage.cc` (key table: stage order, the rows, the old intent gone); menu simulator, core Atari 800 with a 60-file stick: `t296_lib_*.png` (foot `+/- PAGE`; 60 files, window of 19 rows at 1080p: + gives the windows 20-38, 39-57, 43-61 (clamped at the end), - gives 24-42, 5-23: the window moves by exactly the 19 rows it shows) |
| S7 | A view of the core application takes + / - for itself through its own key table (`KS_CORE`) or an application stage above `KS_PAGING`; the stage order is the contract | `tests/coreapp/test_listpage.cc` (`KS_CORE`, `KS_APP`, `KS_PICK`, `KS_ENTRY` before `KS_PAGING`) |
| S8 | The foot of each list names + / - where they page and names nothing else | host: `hc_foot_page` for the menu, browser, editor, Cores and ROMs, overlay; core: `footer_legend` (unchanged text) now true because `KS_PAGING` is live exactly where `paged_` is |

## §3 Decision

- **D1 (Alex, 2026-12-11): built for 0.3.2.** Asked: "In the board test, + and - did not page in Cores and ROMs. Does that go into
  0.3.2?" Alex (translated): "Yes."

- **D2 (Alex, 2026-12-11): SHIFT +/- is the volume.** Asked: bare + and - page on core-app pages with a long list, so a USB keyboard has no volume-up there - keep it, or give volume its own keys everywhere? Alex (translated): "Then let us make SHIFT +/- the volume." **BUILT** (2026-12-11), by key and modifier, not by character:
  the core application reads the USB keyboard's modifier byte and the SHIFT of the latest key press from the report hook that already exists (`usb_hid_set_keyboard_sink` -> `rawkeys_usb_report`, now recorded for every core: `rawkeys_usb_mods`, `rawkeys_usb_press`);
  `MenuCtl::resolve_local` (the board's own keyboard: `uiapp_local_key`, run.cc's getch loop, and `MenuCtl::key`) samples it for the key being read (a tap shorter than the menu task's poll counts for 400 ms, the first key after it only; the latch is consumed by that key) and the SHIFT travels in the intent (`MenuIntent::shift`, the 6th field of the service's `@id.arg.key.stage.row.shift` text), so the continuation after a declining row resolves with the same SHIFT; a remote client's key has none; `menu_volume_key` (`menukeytab.cc`) makes the logical `KEY_VOL_UP / DOWN` of the
  volume rows from the character and the SHIFT; `KS_PAGING` is skipped for `+` / `-` while SHIFT counts. The two reads (`rawkeys_usb_press`) are one word: the press count and its SHIFT cannot be torn. Physical keys (the USB driver has ONE map, the US usages: `keymap_normal` / `keymap_shifted` in `keyboard_usb.cc`, no layout setting):
  | keyboard | page down / up (where a list pages) | volume up / down |
  |---|---|---|
  | C64 | `+` / `-` (matrix keys, no SHIFT) | SHIFT+`+` / SHIFT+`-` (arrive as `{` `}`) |
  | USB, any layout | keypad `+` / keypad `-`; the key at the US `-` position (German: the key labelled sharp s) bare = page up; Page Down / Page Up | SHIFT + keypad `+` / `-`; SHIFT + the US `=` key (usage 0x2E, German: the key labelled acute accent) = volume up; SHIFT + the US `-` key (usage 0x2D, German: sharp s) = volume down |
  | USB, German keyboard: the key labelled `+` | it is the US `]` position: char `]`, SHIFT `}`; it is no page key and no volume key (the old rule took `}` from it as volume down; the SHIFT of the USB report now rules that out) | - |
  On a page where no list pages the bare `+` / `-` stay the volume (T160); on a USB keyboard the bare main-row `=` is `=`, so the German `+`-labelled key can never be a page key.
- **D2a (proposal, built): the default lives in the SDK list code, once per key table.** `coreapp/src/listwin.h` is the list code of both applications: `listwin_page` /
  `listwin_fix` move, `listwin_key` (+ `LISTWIN_KEY_DOWN/UP`) names the default keys. Host: the key map has a pseudo context `HCX_LIST` (rows `+` `-` Page Down Page Up,
  intents `LIST_PAGE_DOWN/UP`, API names `list.page_down/up`); `hc_resolve` asks the context's own entries first and `HCX_LIST` second for every context `hc_ctx_is_list`
  names. The per-view rows (`MENU_PAGE_*`, `BROWSE_PAGE_*`, three browser contexts x four rows) are gone. Core application: `KS_PAGING` (`+` `-` -> `MI_PAGE`, the intent of Page
  Up / Down) stands between the core's own table and `KS_VOLUME`; it is live in the Library and on a page whose list is longer than its window (the foot's own condition,
  `paged_`); `MI_PAGE_BROWSER` is gone; the pickers' raw handlers take `LISTWIN_KEY_*` and share one `pick_page`.
- **D3 (proposal, built): a view overrides by having its own entry first.** Host: an entry for the key in the view's context wins (F5: `+` `-` `=` stay ENTRY_MOVE_*;
  Page Down / Page Up page; the legend names `PGDN/PGUP` where `+` `-` are taken: `hc_key_name` skips a default key the view takes). Core application: a row of the core's key
  table (`KS_CORE`) or an application stage (`KS_APP`, `KS_APP_TERM`, `KS_PICK`, `KS_ENTRY`) is walked before `KS_PAGING`.
- **D4 (proposal, built): a list that shows all its rows pages to its last / first row** (Settings, WiFi page, Picture page): the same function with window = list.

- **D3 (Alex, 2026-12-11): the boot menu editor's foot does not name the paging keys.** Asked: the foot wraps at 640 x 480 with `PGDN/PGUP page` alone on the second line - drop it, shorten it to `PG page`, or leave it? Alex (translated): "A, I think it should be in the manual and then everyone gets used to it." `hc_edit_foot` returns the base foot; Page Down / Page Up keep paging; the manual (`06-edit-menu.md` 6.1.3) names them; the other contexts keep `+/- page` (`hc_foot_page`).

## §4 Deliberately out

Decided with Alex or by the coordinator, built (the list is what the spec still says about each):
- **Q1 (answered, D2, built): volume on a USB keyboard.** On a page whose list is longer than its window, bare `+` and `-` page; the volume keys there are SHIFT with the + / - key (table in D2). Was open: SHIFT+= and the keypad `+` are the same
  character as `+`; solved by the modifier of the USB report, not by the character. Open point (facts only): the USB driver has no keyboard layout, so a German keyboard's keys sit at the US positions (the `+`-labelled key is `]`); the table in D2 says which labelled keys do what.
- **Decided (coordinator, technical): the text viewer, memory grid and application screens** (C6) keep their own keys; they are text, not rows of a list.
- **Decided (coordinator): page by the rows the window shows everywhere; built 2026-12-11 (ui.cc, screens.cc call set_page_rows/note_first; pick_page and MenuCtl::page use them). Was: the core application's generic pages page by ten rows** (`move(10)`, as Page Up / Down always did), the pickers by ten rows, the Library by the rows it shows; a window-exact
  page for the generic pages needs the screen to tell the controller its window (units of variable height).

## §5 Building

Built 2026-12-11 on branch `t296-list-paging` (not pushed). Files: `coreapp/src/listwin.h`, `menuctl.cc`, `menuintent.h`, `menukeytab.cc`; `host/app/lib/host_core.{h,cc}`,
`host_core_nav.cc`, `host_core_cm.cc`, `host_core_cfgov.{h,cc}`, `host_core_ui.cc`, `host_core_rows.cc`, `host_core_flow_wifi.cc`, `hostdecl.cc`; `tools/check_host_keys.py`
(`host_core.cc`, the key map, may name Page Up / Down); `tests/hostapp/test_listpage.cc`, `tests/coreapp/test_listpage.cc`, the two `run.sh`, `test_browser_n.cc`.
- API: the declared actions `list.page_down/up` serve all views; `menu.page_down/up` and `browse.page_down/up` stay as aliases of them (`hc_act_by_name`, `hostdecl.cc`).
- Evidence: see the table in §2; unit lines and pictures are in the hand-over.
- Not proven: the authentication pick (9 rows, all shown) has no list long enough to page; `hostui.cc` was built only in the menu
  simulator; no `tools/dev.sh` (RISC-V build, full tests) was run, as ordered.
- Found at the first build, fixed in the second round: in the Atari 800 simulator the Library's window did not follow the page (the selection moved, the window stayed at 1-19): `set_page_rows` was
  called only by the library layout of `screens.cc`; the flat list of `ui.cc` now tells it too (`a800wpp.png`). `page_rows_` is the open list's window everywhere.
- Fifth round (2026-12-11, ux-review finding): `+` once from the top gave the window 6-24 (5 rows moved, 14 repeated): `MenuCtl::page` computed the page's first row, but `ui.cc` `list_window` / `listv_window` (the flat list that draws the Library of a core without the `library` layout, and the generic pages) started the window at its own `g_first` and followed the selection; only `screens.cc` read `scroll_first()`, and only for its library layout. Now `MenuCtl::page` and the picker pages publish the first row (`page_first()`, `page_rev()`), `ui.cc`, `screens.cc` (units, library) start the window there once per page, and `AppDlg` (choose / edit / file pickers) pages by its 14-row window instead of ten rows. Units: `test_f3.cc` (`page_first()` is 8 / 16 / 8 in the Library block, the window's rows in the generic block). Pictures `t296_lib_1.png` ... `t296_lib_5.png`.
- Sixth round (2026-12-11, branch run 48812028362 red in `contrib`, local full suites): a page now starts from the window that holds the selection (`listwin_fix` before `listwin_page` in `MenuCtl::page` and `pick_page_`: after END and at once PAGE UP no draw had moved the window yet); `test_contrib.cc` names its picker window (10 rows) and expects selection 34 (window 27-36, T209 margin). The Amiga keywalk golden moved on one probe only, Page Down (0x95) on F8 of a 14-row list in a 10-row window: selection 6 (window 4-13) instead of 9, the T296 page by the window's rows; regenerated (`keywalk_amiga.txt`, 12 lines). The same for the 17 other cores with a keywalk (branch run 48819715272 red in `ddt_novic`): compared probe by probe with `integration`, 15 move only on Page Down (F8, and F5 on C128); NES and Coleco also on `_` (not a volume key without the USB SHIFT, D2), and because the volume stays across probes, every later probe that shows it moves too. All 18 goldens regenerated; every core's lane units (unit, service, ui, api: 80 steps) pass locally.

- Second round (2026-12-11): `menu.page_down/up` and `browse.page_down/up` stay as aliases of `list.*` (`hc_act_by_name`, `hostdecl.cc`; `test_hostapi` 2062 passed, `check_api_doc` ok - the SDK doc check does not cover host actions). Window-exact paging built (see Decided above); unit added to `cores/atari800/app/tests/test_f3.cc` (`CA_GROUP=atari800 CA_UNITS=a8_f3 tests/coreapp/run.sh`: PASS, 176 checks after the fourth round). Picture `a800wpp.png`: Library after two `+`, window 25-43 follows.
- Third round (2026-12-11): the a8_f3 block rewritten (the F8 tab has 14 rows, window 4: the model `listwin_page` decides), D2 built (units: `test_f3.cc` D7 block, `nes_volume`, `listpage`), the sheet of a file's actions pages by its window (`+` `-` Page Up / Down; `screens.cc` tells the sheet's rows; unit at the end of `test_f3.cc`). The foot legend names no volume key (and did not before): nothing to change there. S5 proven (overlay picture, WiFi unit; the modal lists take `+` `-` only, no Page Down / Page Up: `check_host_keys` keeps key names in the key map). Pictures in `scratchpad/t296/`.
- Fourth round (2026-12-11, review findings): the SHIFT of D2 was sampled only inside `MenuCtl::key()`, which the board's keyboard does not use (run.cc -> `uiapp_local_key` -> `act()->resolve` -> the service -> `apply`): on the board `shift_` was always false. Now `resolve_local` samples on the producer side and `MenuIntent::shift` carries it; proof on the board's path: `cores/amiga/app/tests/test_uiapp.cc` (last block; USB SHIFT+- / SHIFT+= through `uiapp_local_key`, SHIFT+[ / SHIFT+] are no volume, bare `+` on F1 is the volume; `amiga_uiapp` PASS 247 checks). Home reset `paged_` (the page's "longer than its window" no longer follows to Home: `go()` and `ui.cc`; unit at the end of the generic-page block of `test_f3.cc`). The boot menu editor's Page Down / Page Up moved `efirst` but the refill decision compared only `mfirst` / `bfirst`: now `hc_nav_windows` / `hc_nav_windows_moved` (unit in `tests/hostapp/test_listpage.cc`; pictures `edpg_top.png`, `edpg_pgdn.png`, `edpg_pgdn2.png`, `edpg_pgup.png` at 640 x 480, mktree tree `_edpg`: rows and highlight follow, position `5-8 of 20`; the editor foot is `UP/DOWN select    +/- move    A auto    C rename    DEL twice removes    PGDN/PGUP page`, it wraps to a second line at 640 x 480 and nothing is cut). `menu_keymap_key_of(MI_PAGE, +-1)` names Page Down / Page Up again. The application screens' foot follows `KS_PAGING`. Open: the board steps (USB keyboard SHIFT with `-`, `=`, keypad; a C64 keyboard; the host editor and Cores and ROMs) are not run.
