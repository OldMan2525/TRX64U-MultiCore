# T266 — the Home directory of every core is chosen with a folder picker, as a medium is mounted

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS (2026-11-29): built, in integration since 11-29 (PR #177; phase D of the 0.3.0 plan, Alex's order 2026-11-28); S2 board step open.
**Repo:** TRX64U-MultiCore — the generic core app (`coreapp/base_ui.toml`, the row kinds of the settings page, the file browser's picker), for every core; no core code, no gateware.
**Number:** T266 (registry: the table in `TODO.md`).
**Origin:** GitHub issue #168. Alex at the board, 2026-11-28 (board test of `main-3624ec20`, NES, APP (F7), Settings, "Home directory"), translated: "QoL: a picker here like at the medium mount. For all cores. So a new todo and an enhancement on GitHub please."
**Depends on:** T180 D10 / T192.3 D30 (the Home directory setting), the medium mount's file picker.
**Milestone:** M3.

---

## §1 The problem

- **Who:** a person in any core's menu, APP (F7), Settings.
- **What they want:** set the folder the core's Home (F1) and Library open at.
- **What happens today:** the row "Home directory" is a text row (`coreapp/base_ui.toml`, `[[core_setting]] key = "Home Directory"`, `text = true`, `maxlen = 60`;
  `coreapp/src/base_rows.inc:26`). RETURN opens a text editor: "Type the text; RETURN takes it, an empty text clears it, <- cancels". The person has to type a path such as
  `/SD/NES/games` on the C64 keyboard, without seeing which folders exist; a typo gives a folder that does not exist.
- **Why it matters:** every core has the row; mounting a medium already offers a picker that walks the folders, so the same person meets two ways to name a place.

Parts:
- **P1** The row's kind: "Home directory" opens a folder picker (the medium mount's browser, folders only, a "use this folder" choice) instead of the text editor.
- **P2** Every core: the row is base UI (`base_ui.toml`), so the change is generic; no core's TOML or code changes.
- **P3** The value: the chosen folder is stored as today (the same key, the same path text), so a saved setting stays valid; clearing it stays possible.

## §2 Scenarios — what proves it is solved

| # | Part | Behaviour | Proof |
|---|------|-----------|-------|
| S1 | P1 | APP (F7), Settings, "Home directory", RETURN: a folder picker opens at the current value (or the medium's root when empty); RETURN on a folder enters it, a "use this folder" row takes it; the row then shows the path. | ue2emu feature with pictures, `ux-review` PASS |
| S2 | P1, P3 | The picked folder is what Home (F1) opens at after the next start; an empty value (cleared) behaves as today. | ue2emu feature; board step by hand |
| S3 | P2 | The same row behaves alike on three cores of different kinds (a C64-type core, an Amiga, a cartridge console). | ue2emu features of three cores |

## §3 The decision

Taken from Alex's words (2026-11-28, translated: "a picker here like at the medium mount"); the details by the coordinator, 2026-11-29, from what the
application already has, to be confirmed at the board step (S2):

- **D1 The picker is the one the application has.** The row opens the pick screen of the file rows (T185 D4, `MenuCtl::begin_pick_file`) in a folder
  mode: folders only, no files; RETURN on a folder enters it, `..` goes up. Row 0 is "[ use this folder ]", the wording of the application's
  folder picker (`AppDlg::pick_folder`, `svctab.h` `pick_folder`); it takes the folder shown. It opens at the current value, or where the Create
  task's folder browser opens when the value is empty or can no longer be read, then at the root of the media.
- **D2 Clearing.** Row 1 is "No folder": it clears the value (an empty Home directory behaves as today). The file rows have "No file" in the same place.
- **D3 No text entry.** The picker replaces the text editor; a folder that does not exist cannot be named any more.
- **D4 The value.** The same key ("Home Directory"), the same path text and length (60), so a saved value stays valid (P3). The row shows the path,
  cut in the middle when it is long (R5), "Not set" when empty.
- **D5 Generic.** A new row kind (a `folder = true` row of the base UI TOML, the base's only one), nothing per core (P2, D24).

## §4 Out

- The medium mount's own browser (F1 / F3) is not changed.
- A folder row in a core's UI TOML: possible with D5, none is added.

## §5 Built

Branch `t266`, 2026-11-29. Not run on the board.

- **Row kind (D5).** `Setting::kind` 4 = a folder (`coreapp/src/desc.h`), stored, loaded and set over REST exactly as the text kind 1 (every `kind != 0` path of `settings.cc` / `settings_ops.cc` already did that), so the saved value, the key and `home.apply` are untouched (D4, P3).
  `base_ui.toml`: "Home Directory" has `folder = true` in place of `text = true` (maxlen 60, default "" as before); `tools/gen_base_ui.py` emits kind 4 into `base_rows.inc`.
- **Record format extended, version kept.** A folder row is the text row's time code with the file bit set - a combination the readers refused before, so every existing core record decodes as it did (all 17 `cores/*/app/desc.toml` compile byte-identical, review 11-29); an older application refuses a record that has a folder row. `tools/descrec.py` (writer `folder = true`, refused together with `file`; reader sets `"folder"`; `decoded_to_doc` writes it back) and `coreapp/src/descrec.cc` (`folder` next to `file`, `d.kind = 4`). No core row is added (§4); the C reader's folder path has no unit test (only the Python writer and reader do), the Home directory itself is a base row and does not go through a record.
- **Picker (D1, D2, D3).** `menuctl.cc`: `begin_pick_file` opens the file rows' pick screen in folder mode for kind 4 (`pick_folder_`, `pick_head()` = 2 rows on top): row 0 "[ use this folder ]", row 1 "No folder", then `..` and the folders (`load_pick` lists folders only); RETURN on a folder enters it, `..` / LEFT goes up, ESC cancels (the existing keys). It opens at the value when that folder can be read, else at `start_path`, else at "/" (the list of the media; "[ use this folder ]" there says "Pick a medium first" and refuses). `pick_take` keeps the choice through `settings_set` (the REST setting call). RETURN on the row no longer opens a text editor.
- **Row display (D4).** `menuctl.cc` EK_SETTING: "Not set" when empty; a path over `FOLDER_SHOW` (40) characters is cut in the middle with "...".
- Also: `corereport.cc` prints kind 4 like a text; `menutree.cc`'s description dump says "a folder the person selects"; comments in `desc.h`, `descrec.h`, `menubuild.h`, `tools/descrec.py` updated.
- Unit: `tools/test_descrec.py` `test_a_folder_setting_is_kind_4_and_reads_back` (124 tests OK); `gen_base_ui.py --check`, `check_todo.py`, `check_d24.py` green. No `tools/dev.sh`, no benches.

| # | Evidence |
|---|----------|
| S1 | menusim pictures (1080p, 960x540 canvas; a stick of 3 files in 3 nested folders from `scratchpad/t266/stick.txt`): `<core>_1_row` (row "Not set"), `_2_picker` (opened at /usb0), `_3_inside` (after entering a folder), `_4b_set_short` / `_4c_set_cut_middle` (row after "[ use this folder ]"; the 47-character path is cut in the middle), `_5_reopen_at_value` (the picker opens at the value), `_6_no_folder` (row back to "Not set"). `ux-review` agent not run. |
| S2 | Board step by hand: not run. The saved text is the same key and path as before; `home_dir()` and F1 are not changed. |
| S3 | The same pictures for `vc20`, `amiga` and `nes` (menusim). |

A chosen path longer than 60 characters (the setting's maxlen, D4) is refused before the call with "This folder's path is longer than 60 characters; choose a folder higher up" (`MenuCtl::pick_take`); the picker stays up (`vc20_7_too_long_msg`). The limit stays 60 (D4).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: In integration 11-29 (#177; menusim 3 cores); S2 board step by hand and ux-review open.
