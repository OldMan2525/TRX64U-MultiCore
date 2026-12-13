# T292 — The small 0.3.1 issues are fixed: drive names follow the bus ID, P packages patches, the cores check reads every core, Atari CAR type 75 runs

**Status:** DONE (2026-12-11: P1-P4 and D3-D5 merged, #296, #299, #301; board S1, S4, S5 pass the same day). PROPOSED 2026-12-10, asked by Alex: "read the issues tagged 0.3.1, go through everything, what is missing so you can work
through them". D1, D2 decided; P3 and P4 need no decision.
**Repo:** TRX64U-MultiCore: the generic core app (P1), the host app (P2, P3), the atari800 core's app (P4).
**Number:** T292 (registry: the table in `TODO.md`).
**Origin:** issues #272 (P1), #292 (P2), #288 (P3), #259 (P4), all labelled 0.3.1. The other 0.3.1 issues have their own specs:
#285/#294 = T290 (D8), #278 = T170 F1, #217 = T279.1.
**Depends on:** T180 D2, D5 (the drive slot "Drive A"); T271 (the `.txp`); T148 (the core folder); T192 D24 (no per-core code).
**Milestone:** M2.

Open (one line, as in the TODO table): Done 12-11: board pass (S1 drive name, S4 .txp from Mech's patch, S5 cores check, S6)

---

## §1 The problem

- **P1 Drive names (#272).** A Commodore core's mount options call its drive "Drive A:" (the `name` of the slot in
  `cores/{c128,c264,c64scpu,vc20}/app/desc.toml` and `CBM1541_MEDIA` in `coreapp/cores/cbm1541_desc.h:95`). A Commodore user knows the
  drive as 8. The drive's bus ID is the F5 setting "Drive Bus ID" (8-11), applied by `drive.set_bus_id` (`coreapp/cores/cbm1541.cc:251`,
  `set_bus_id(8 + n)` in Gideon's drive code), so the app always knows it. The internal slot name "Drive A" (`[mount] names`,
  `mount_notify_name`) is not shown and stays.
- **P2 P on a firmware file without a bitstream (#292).** P in the host file browser packages a `.ue2`/`.cfw` as a `.cor`
  (`BROWSE_CONVERT`, `host_core_rows.cc:674`). A file with only an application is a patch for a Gideon bitstream; it must become a
  `.txp` (T271). A `.txp` names the bitstreams it fits (`bits [{idcode, sha256}]`); an application-only file does not say which.
- **P3 Cores and ROMs stops early (#288).** `scan_medium` (`host/app/lib/coremaint.cc:370`) lists at most 64 entries of `<medium>/cores`
  (`list.list(cores, e, 64)`) and keeps at most `CM_CORES` 24 cores (`coremaint.h:14`). The cores folder holds a `.cor` and a folder per
  core: 22 cores of the package fill more than 64 entries, so the cores after the cut are not read and their files are offered for
  deletion as belonging to no core. Read from the code; the tester's count (20) is not reproduced yet.
- **P4 Atari CAR type 75 (#259).** Great Axe (`greataxe-v1.13-atarimax.car`, header type `0x4B` = 75, 1 MiB) is refused: "CAR type 75 is
  not one this core has". Type 75 is the Atarimax 1 MB flash cartridge, new version, which starts in bank 0. The gateware has the mode
  (`cart_mode_atarimax8n` = `"00010000"`, `cores/atari800/rtl/a8core/cart_logic.vhd:87`, bank switch at line 621, no start bank set);
  the app's table `types[]` (`cores/atari800/app/lib/atari_cart.cc:8`) has no row for 75. Other CAR types whose mode the gateware has
  may be missing from the table too (#259: "research if there are any other cart types").

## §2 Scenarios — what proves it is solved

| # | Part | Scenario | Proof |
|---|---|---|---|
| S1 | P1 | A Commodore core with a drive shows "Drive 8" in its mount options; F5 "Drive Bus ID" 9 makes it "Drive 9" at once | emulator (ue2emu, VC-20 and C128 profiles), UX review |
| S2 | P1 | A core whose slot name has no setting in it (CPC "Drive A", Atari "D1") shows its name as before | emulator |
| S3 | P2 | P on a `.ue2`/`.cfw` with a bitstream packages a `.cor` as today | host unit test |
| S4 | P2 | P on an application-only `.ue2`/`.cfw` writes a `.txp` that the host then offers for the core it fits | host unit test, board once |
| S5 | P3 | Cores and ROMs with every core of the package on one medium reads them all and offers no file of a listed core for deletion | host unit test with a folder of 30 cores, board once |
| S6 | P4 | Great Axe (CAR type 75) starts on the atari800 core | board (Alex's eye or a screenshot) |
| S7 | P4 | Every CAR type whose mode the gateware has is in the table; a type the gateware lacks is refused with the message of today | app unit test |

## §3 Decision

- **D1 (Alex, 2026-12-10): a drive's shown name follows its bus ID (P1).** Asked whether the label follows the F5 "Drive Bus ID" (zdooder's
  proposal in #272) or is always "Drive 8"; Alex asked whether the core can tell what the drive is ("with the Commodore drives yes,
  because it is Gideon's application part, right?") - yes, the app holds the setting - then "ja bitte" (yes please). Generic, no
  per-core code (T192 D24): a slot's `name` in `desc.toml` may name a setting, `name = "Drive {Drive Bus ID}"`; the core app puts in the
  setting's current value and redraws when it changes. Earlier (Alex in #272, 2026-12-07): a number instead of a letter for the
  Commodore cores, the core app's TOML holds the name and its rule; the other cores keep what fits them.
- **D2 (Alex, 2026-12-10): a patch's bitstream is the core the person picks (P2).** Asked: (A) P lists the installed Commodore/Gideon
  cores, the person picks the one the patch changes, the `.txp` takes that core's bitstream (IDCODE and SHA-256), name and version
  prefilled from the file name; (B) the `.txp` lists every installed Commodore bitstream. Alex: "A passt" (A fits). Earlier (Alex in
  #292, 2026-12-10): "if file includes bitstream -> .cor; no bitstream -> .txp"; missing fields are asked.
- **D4 (Alex, 2026-12-10): a `.ue2`/`.cfw` in `cores/` is a firmware source, not an orphan (P3).** Asked: (A) `.ue2` and `.cfw` in `cores/` count as a firmware
  source and are not offered for deletion; (B) leave it. Alex (translated): "A. Whoever wants to delete can do it over FTP." Built in `coremaint.cc` (the `.ue2` joins the
  `.cor`/`.cfw` skip and the `.cfg`/`.icon` match); test: `test_coremaint`; manual 8.7.3.
- **D5 (Alex, 2026-12-10): the six patch fields are one form page (P2).** Asked: "The six patch fields are one page each. A) one form page with all six fields:
  UP/DOWN selects a field, RETURN edits it, a button 'Write patch' writes the file; B) leave it." Alex: "A ok." Built in `host_core_flow_patch.cc`; manual 9.5.7.

- **D3 (Alex, 2026-12-10): the Library's status after a mount names the drive (P1).** Asked: "In the Library, the status after mounting says only
  'Mount Disk: <file>' and not which drive gets it. A) name the target: 'Mount to Drive 9: <file>', the name following the bus ID as on Home; B) leave
  it". Alex answered "A".

## §4 Out

Nothing decided yet.

## §5 Decisions taken while building

**P1 (#272), built 2026-12-10, branch t292-coreapp.** `coreapp/src/medialabel.h` (`media_label`, header only): a slot name with `{Setting key}` takes that setting's
current value text; no braces, an unclosed brace, an unknown key or a text setting leave the text as written (no crash). Used where the name is shown: the Home/media
row (`MenuCtl::row`), the drive page title, the eject toast, the mount status line, the mount hint, and the bug report's media lines (`corereport.cc`). The internal
slot name ("Drive A": `[mount] names`, `mount_notify_name`, state and REST keys) is untouched. The compiled descriptor of a slot (`CBM1541_MEDIA`, `cbm1541_desc.h`;
used by c264, c64scpu, vc20) and `c128.cc` carry the same name as the four `desc.toml` files: `Drive {Drive Bus ID}:` (the colon stays, as before). Not checked at
compile time: a `{key}` that no setting has is shown as written (a typo shows). Golden files moved: `menu_{c128,c264,c64scpu,vc20}.txt` (the row prints the template),
`keywalk_{c128,c264,c64scpu}.txt` (hashes of the walked rows; `ids_*.txt` unchanged). Also moved: the `.feature` files `t212_vc20`, `t212_c128`, `t170_c128_drive_chip`
(`move to "Drive 8:"`), the manual 11.1.16/11.4.3 row name.

**P4 (#259), built 2026-12-10.** The build reads `cores/atari800/gen/a8core/cart_logic.vhd` (`core_sources.tcl` globs `gen/`, "never the pristine rtl/ copy"); its
`cart_mode_*` constants equal those of `rtl/`. Mode source lines below are `gen/a8core/cart_logic.vhd`; CAR numbers, names and sizes from atari800's `DOC/cart.txt` and
`src/cartridge_info.h` (master, fetched 2026-12-10).

| CAR type | Name | KB | Mode | Gateware line |
|---|---|---|---|---|
| 75 | Atarimax 1 MB Flash (new) | 1024 | 0x10 atarimax8n | 88, bank switch 622 |
| 5 | DB 32 KB | 32 | 0x70 db_32 | 165, 580 |
| 15 | OSS one chip 16 KB (M091) | 16 | 0x04 oss_16k (its bank bits `a0 & !a3` are the M091 table) | 73, 604 |
| 18 | Bounty Bob Strikes Back 40 KB | 40 | 0x73 bounty_bob | 168, 828 |
| 53 | Low bank 8 KB (RD4 only, $8000) | 8 | 0x14 right_8k (RD4, no RD5, same electrical mapping) | 92, 736 |
| 61 | MegaMax 2 MB | 2048 | 0x22 megamax16 | 109, 631 |
| 68 | Atrax 128 KB (interleaved) | 128 | 0x42 atrax_int_128 | 152, 707 |
| 69 / 70 | aDawliah 32 / 64 KB | 32 / 64 | 0x48 / 0x49 dawli | 158-159, 566 |
| 76 | 16 KB Williams | 16 | 0x0F williams_16 | 86, 639 |
| 80 / 160 | JRC64 linear / interleaved | 64 | 0x4A / 0x4B | 160-161 |
| 83 | SIC+ 1024 KB | 1024 | 0x27 sic_1024 | 114 |
| 84 / 85 | Corina 1M+8K EEPROM / 512K+512K SRAM+8K EEPROM | 1032 / 520 | 0x72 / 0x71 corina_1024 / corina_512 | 166-167, 453 |
| 86-93 | XE Multicart 8 to 1024 KB | 8 .. 1024 | 0x68 .. 0x6F xemulti | 141-148 |
| 104-111 | J(atari)Cart 8 to 1024 KB | 8 .. 1024 | 0x18 .. 0x1F jatari | 97-104 |
| 112 | DCart 512 KB | 512 | 0x11 dcart | 89 |

Refused as before ("CAR type N is not one this core has"), no gateware mode: 4, 6, 7, 16, 19, 20, 71-74, 159 (5200 cartridges); 62, 65, 66 (The!Cart); 77 (MIO), 78
(Telelink II), 79 (Pronto), 81 (MDDOS), 82 (COS32); 94-102 (Ram-Cart); 103 (SiDiCar). Gateware modes with no CAR type of atari800: `sdx_side2` 0x4C, `sdx_u1mb` 0x4D.
Not in the table although in the gateware: the commented `oss_034M` (0x07).
Open point, not changed: whether the core backs the Corina 512 SRAM and the EEPROM writes is not proven here. The added rows are a name and size correspondence read from
the code; only type 75 is a requested board scenario (S6). The load of types 3, 45 and 85 and the type 3 mode are in the review fixes below.

**Review fixes (2026-12-10).** MiSTer's loader (`Main_MiSTer`, `support/atari8bit/atari800.cpp`, master): `cart_def` line 146 `{ 3, "OSS 2 Chip 034M", TC_MODE_OSS_043M, 16 }` and 182
`{ 45, ..., TC_MODE_OSS_043M, 16 }`; `atari800_open_cartridge_file` lines 657-689 loads types 3 and 45 as six 4 KB banks: file offsets 0, 8K, 4K, 12K for type 3 (0, 4K, 8K,
12K in file order for 45), then bank 4 = file 0 AND bank 2, bank 5 = (8K for type 3, 4K for 45) AND bank 2; lines 701-706 for type 85: the 8 KB behind the 512 KB are copied to
+1 MB and 512 KB to 1 MB is zeroed.
1. CAR 85: `a8_insert_cart` (`cores/atari800/app/lib/atari_media.cc:163-175`) reads the EEPROM from file offset 512K into +1M (`CART_CORINA_EEPROM_TO`, `atari_cart.h`) and zeroes
   512K to 1M; the gateware reads it at 1M (`cart_logic.vhd:457-463`). Test: `test_atari_media.cc:136-167` (sampled 512 KB, the EEPROM at 1M, zero above 512K).
2. CAR 3: mode 0x04 became 0x06 (`atari_cart.cc:9`), the banks are made by `cart_oss_banks` (`atari_cart.cc:73-87`), called from `a8_insert_cart` (`atari_media.cc:141-152`);
   type 45 (mode 0x06 already) takes the same path, which MiSTer does too (before, its banks 4 and 5 were never written). Test: same block, both types, all six banks.
3. `docs/manual/11-cores.md:98`: trx64u's Home reads `Drive A:` again (its descriptor is in TRX64-Ultimate).
4. `coreapp/src/menuctl.cc:770`: the comment example is now "Drive 8:".
5. `MenuCtl::drive_title()` / `fill_drive_title()` (`menuctl.cc:766-781`, `menuctl.h`): the open drive page's title is worked out from the slot name at every paint
   (`title()`, `tab_name()`). Test: `test_cbm1541.cc:2167-2178` (the title reads "Drive 8", then "Drive 9" after the bus ID changes with the page open).
6. Test: a text setting inside the braces stays as written (`test_cbm1541.cc:2155-2166`, "Drive {Slot Tag}:").
Units: `a8_media` "test_atari_media: 154 checks, 0 failed" PASS; `cbm1541` "cbm1541: 1560 checks, 0 failed" PASS; the c128 group PASS.

**Scenario rows.** S1: unit `cbm1541` (vc20 app, `CA_GROUP=vc20 CA_UNITS=cbm1541`, "cbm1541: 1556 checks, 0 failed", "test cbm1541: PASS"): Home row "Drive 8:", then
Drive Bus ID 9 gives "Drive 9:"; the pictures made while building were temporary, the UX review comes from the coordinator's emulator run. The unit `c128_keywalk`/`c128` pass. S2: same unit (plain names "Drive A", "D1", unknown key, open brace, cut buffer, no core)
(the Atari rows D1: .. D4: are plain names). S7: `a8_media` "test_atari_media: 143 checks, 0 failed" (Great Axe header, every added row, every refused
type). S6: needs coordinator: board.

**S6 on the board (2026-12-10, Alex).** `atari800.cor` of pipeline run 48578452716 (branch `t292-coreapp`, artifact `deliver-atari800`,
`host_key ff29cc74` = the board's host) written over `/SD/cores/atari800.cor` (sha256 `85f3b2b3cf486760...`, read back and compared);
`greataxe-v1.13-atarimax.car` (CAR type 75, 1,048,592 bytes) in `/SD/Atari800/`. Alex (translated): "ok, Great Axe looks good." S6 passes.

**UX review of P1 (2026-12-10, ux-specialist, images of run 48578452716 in ue2emu, 480p/720p/1080p): PASS.** VC-20 Home "Drive 8:", F5 Drive Bus ID 9
gives "Drive 9:" at once and 8 again "Drive 8:"; a 61-character `.d64` at bus 9 is cut in the middle at 480p with the label intact; the drive title
"Drive 9"; the eject toast "Drive 9: ejected"; C128 and C264 at bus 9 "Drive 9:"; S2: CPC "A:"/"B:" and Atari "D1:".."D4:" unchanged. Not rendered:
the SuperCPU (the installed ue2emu refuses `[round]` in `cores/c64scpu/app/ue2emu.toml`, an emulator version gap). Found, older than this change: the
library's mount foot "Mount Disk: <file>" did not name the drive (asked, built as D3 below).

**D3, built 2026-12-10.** `media_action_label()` (`coreapp/src/medialabel.h`) works out the label for the status that `MenuCtl::run_action_inner` sets after a file action:
the slot is the one whose `mount` or `replace` equals the action's label or is its prefix up to a space ("Mount Disk" for "Mount Disk Read Only"); with exactly one such
slot and its shown name (`media_label`, a trailing ':' dropped) not already in the label, the status reads "<label> to <shown name>: <file>". Otherwise as before: Atari
"Mount D1:", CPC "Mount A:", Amiga "Mount DF0" already hold the name; an action no slot takes ("Run Disk") is unchanged. No per-core code. Test `cbm1541` (vc20 app,
`test_cbm1541.cc`, block "T292 D3"): bus 8 "Mount Disk to Drive 8: t.d64", the Read Only variant, bus 9 "... Drive 9: ...", "Run Disk" unchanged, a slot "D1:" with "Mount D1:"
unchanged: "cbm1541: 1579 checks, 0 failed", "test cbm1541: PASS". Groups c128 (19 programs) and atari800 (40 programs) PASS. Manual 11.1.16 names the status.

**D3 review (2026-12-10).** The pre-push review found odd texts where a slot's name is a plain word: "Insert tape to Tape", "Run to Cartridge",
"Mount S7 unit 1 to S7.1" (CPC, PET, ZX, NES, SNES, Neo Geo, Coleco, Apple II). Fixed: the drive is named only when the slot's name follows a setting
(`{...}`, D1), which today are the Commodore drives; every other core's status stays as before. Unit `cbm1541` gained the tape and cartridge cases:
"cbm1541: 1581 checks, 0 failed", "test cbm1541: PASS".

### P3 (#288) cause and fix
- **Cause (read from the code, not reproduced on a board).** `scan_medium` read `<medium>/cores` with `list.list(cores, e, 64)`
  (`coremaint.cc:376`, and the same 64 in `cm_scan`'s step count, `:489`) and `HostCm::list` capped it again at 64
  (`hostfs.cc:251`, `static HostDirEntry tmp[64]`). A core is a `.cor`, a folder and often a `.cfg`/icon, so 22 cores are well over 64
  entries; entries after the cut were never seen. The folder-of-a-core test (`has_cor`, `c.folder`) and the `.cfg` test run against that
  list, so a core whose `.cor` lay behind the cut had its folder and `.cfg` judged "belongs to no core" and offered for deletion. `CM_CORES`
  24 (`coremaint.h:14`) cut the core list the same way (22 cores fit, 24+ did not), the ROM and saves listings were cut at 64 too. The
  only sign was `rep->truncated`, which the page printed as a line but which did not stop the deletion offer.
- **Fix.** The cores folder is read into `CM_DIR` 256 entries, `CM_CORES` is 64, every other folder `CM_SUB` 64. Every listing goes through
  `lst()`: a buffer that comes back full sets `incomplete`, so does a core list over `CM_CORES`. An incomplete scan marks no entry
  deletable (`ndelete` 0) and the page says "A folder was too large to read to its end: nothing is offered for deletion." `HostCm::list`
  allocates its temporary buffer for the caller's `max` (heap, freed at once) instead of a static 64. A folder that is there and cannot be listed
  (`n < 0`: read error or no memory, `orphan_folder`, `folder_has_cor`) is not an empty folder: it sets `incomplete` too. On DEL the page says "The scan was
  incomplete: nothing is offered for deletion." instead of "Nothing belongs to no core". The page's line buffer stays 200 lines (the page has at most 198: 64 cores, 80 orphans,
  16 duplicates, the notes); a line that does not fit sets `truncated` (it was dropped silently).
- **RAM (static, measured with `sizeof`; `CmEntry` and `HostDirEntry` are 72 B).** `le0` 256 + `le2` 64 + `lroms` 64 entries against `le[3][64]` + `lroms[64]`: 23,040 against 13,824 = +9,216 B;
  `CmReport` 27,080 -> 37,160 = +10,080 B (`g_rep` in `host_core_cm.cc`, 64 cores of 252 B); page lines unchanged at 200; the static `tmp[64]` of `HostCm::list` (64 x 72 = 4,608 B) is gone, a
  transient heap block of 18,432 B (256 x 72) during the 256-entry listing replaces it. **P3 adds 14,688 B of static RAM** (9,216 + 10,080 - 4,608) and 18,432 B of heap while the cores folder is read.
- **Proof.** `tests/hostapp/test_coremaint.cc`, S5 block: 30 cores with folder, `.cfg` and icon (150 entries): 30 cores read, only the junk
  file after them is offered; a cores folder of 300 files, and 70 cores (over `CM_CORES`): `incomplete`, `ndelete` 0; a folder that exists and cannot be listed (`Ram::fail_list`, for
  `folder_has_cor` and for `orphan_folder`): `incomplete`, `ndelete` 0, and the same tree read whole offers the junk (control). Run by hand: `test_coremaint: 0 failed`; with the two
  `g_cut = true` of the unlistable folders taken out the two unlistable-folder checks go red.
  Picture: the page over a card with 30 cores (`host-tree_cm30`, 90 entries) lists them; over a cores folder of 300 files (`host-tree_cmbig`) the page's first line says
  "A folder was too large to read to its end: nothing is offered for deletion." and the foot has no DEL (pictures `cores_cm30.png`, `cores_cmbig.png`, menusim host mode, 1080p).
  The bench's `BenchCm::list` (`tests/hostapp/host_rig.h`) had the same static 64 and is the board's now.

### P2 (#292) P on a firmware file with no bitstream
- **The test for "no bitstream".** `cfw_probe` answers `CFW_ERR_NO_BIT` when `find_first_bit` finds no valid .bit header; `cfw_probe_app_only` (`cfw.cc`) then looks for the application record
  `{0x30000, length, 0x30000}` (4-byte aligned, `length` plausible and inside the file) behind the pre-header of a .cfw or from the start of a .ue2 and fills `CfwInfo`. A file that has a
  bitstream answers `CFW_ERR_HAS_BIT`. The record is not required to end at the file's end (a vendor .ue2 may carry an ESP32 image set behind the application). The fixture
  (`mktxptest.py`, `mktree.py`) is a vendor-style .ue2 with the bitstreams left out. **Real files** (the coordinator ran `cfw_probe` and `cfw_probe_app_only` on four patch files of two
  third-party patches, a "SoftPatch" and a "FlashPatch" each): `cfw_probe` NO_BIT, `cfw_probe_app_only` OK, application at 0x30000, 1,284,368 and 1,017,340 bytes; the Soft and the
  Flash file of one patch carry the same application SHA-256 (the reviewer's finding). The full firmware `update_1.2.1.ue2`/`.cfw`: `cfw_probe` OK, `cfw_probe_app_only` HAS_BIT. The scan
  for the bitstream and for the record is bounded by `CFW_SCAN_MAX` (the browse cursor runs it).
- **Dispatch.** `hc_convert_job` (`host_core_flow_convert.cc`) hands a file with an application and no bitstream to `hc_patch_job` (`host_core_flow_patch.cc`), every other .ue2/.cfw to the
  convert job as before; both derive from `HcDstJob`, so `hc_convert_dst` and the screen's "written" note serve both. The panel of such a file says "An application only, no bitstream" and its foot is its own, `HCF_BR_PATCH` ("P make patch  C copy  M move  twice deletes  up a folder": A, S and R refuse
  on such a file, so the full-firmware foot is not shown).
- **The pick.** `hc_patch_cores` (`host_core_txp.cc`): the boot menu entries whose state is ok, changed or not yet checked, decided from the files (as `hc_entry_start_config` does, so
  a lazy reset does not make the page say there is no firmware): a .cfw/.ue2, or a large .cor (`cor_probe`) whose origin is foreign or backup (generic, no core names). None: the page says "Add the firmware this patch is for", nothing is written. `hc_patch_base` takes the entry's IDCODE (`cfw_probe`), the SHA-256 of
  its bitstream (`hc_bitsha_now`, the stored one while the file is unchanged) and the product/version the firmware names itself (`cfw_read_self`).
- **The fields.** Asked one page each, prefilled: name and version from the file name (`hc_patch_name_version`: "prkl-1.2.1s2p30.ue2" gives "prkl" / "1.2.1s2p30"), base product and
  version from the picked firmware, author and ESP32 version empty (the page does not accept an empty field or an ESP32 version that is not `1.14`/`V1.14`). `esp_tested` is written equal to
  `esp_version`. The ESP32 image set inside the file is not read for a prefill: `esp_inspect` is in the esp32 library, the flow is in the flash library, and a call across the two
  is not something to try without the RISC-V link.
- **The file.** `txp_write` (`txp.cc`) builds the manifest as `tools/txp_pack.py` does (compact JSON, sorted keys), writes `<file>.part` while it hashes the application as it is copied, compares that hash with the one in the manifest
  (the manifest's hash is taken in a first read; a source that reads differently the second time gives `TXW_ERR_VERIFY` and nothing changes), reads the file back (SHA-256 of what was handed over
  against the file on the medium) and replaces the target only then: the old file steps aside to `<file>.old`, the new one is renamed into place, and the old one comes back if that fails. It goes to `/SD/patches/<stem>.txp` (`hc_patch_file_name`: plain ASCII, at most 31 characters with ".txp"), i.e.
  it is registered at once; no SD card or an existing file of that name (asks, RETURN replaces) are handled as in `hc_fo_register_txp`. The replace question takes RETURN or Y (T271 D14). After the write the flow reads the file as the host
  does (`txp_probe`, `txp_verify_app`, `txp_fits` for the chosen bitstream) and calls `hc_cfgov_forget` (registry and the configs counts: the row marker, the "configs" key of the foot and a large
  .cor's badge), so the registry offers it for that core's Config menu without another step. For a core whose entry is still marked changed (no stored bitstream hash) the page says to press R first.
- **RAM (static).** `txp.cc`'s two transfer buffers (reader and writer) share one 32 KiB buffer (`g_chunk`) and the two manifest buffers one `g_mf` (4,097 B, the reader's old size); `cfw.cc`'s two 4 KiB scan
  blocks share one `g_blk` (the old `find_first_bit` one); the probes of `hc_patch_cores`, `hc_patch_base` and `hc_patch_file` are on the heap while they run (a `CfwInfo` is 340 B). **P2 adds
  about 177 B of static RAM**: `w[96]` of `hc_patch_base`, the `WriteUi` of the write page (80 B), the panel's flag. The patch job and its page (`HcPage` about 1.4 KiB, the fields about 0.4 KiB) live on the heap while the job runs.
- **Proof.** `test_txp_host` (182 checks, 0 failed; the patch job is driven with a key list: pick, the six fields, the replace question with Y and with another key, the result page, the configs
  count of the core going up by one after the write, the "press R" line for a changed entry; a source that reads differently the second time leaves the old file; `hc_patch_cores` while the entries are not yet checked): `cfw_probe_app_only` on a firmware with and without a bitstream (S3, S4), the pick, `hc_patch_base` (SHA-256 and IDCODE of the chosen
  entry), name/version/file name from the file name, `txp_write` refusing an empty author and leaving nothing, a written file read back with `txp_probe`/`txp_verify_app`, its bits equal to the
  chosen entry's, the application's bytes equal to the file's, and `hc_entry_patch_count` going from 2 to 3 for that core only; the replace case. Pictures (menusim host mode, tree `txp`):
  `patch_pick.png`, `patch_author.png`, `patch_done.png`, `foot_apponly.png` (the panel and its foot), `foot_fullfw.png` (a full firmware keeps its foot); S3: `s3-cor.png` (P on a file with a bitstream writes `c64u-1.2.1.cor` as before).
  The written file passes `tools/txp_pack.py check`.
- **Open for the board:** the full flow on the real host with a real application-only file (the unit drives the job over the test's fixture, the pictures come from the menusim).

### UX review of P2 and P3 (2026-12-10, ux-specialist, pipeline image of run 48605456577): FAIL, fixed
1. **BLOCKER, uppercase hex.** The board's printf writes `%x` in capitals; the .txp manifest held `"idcode":"0362C093"`, which `txp_pack.py check` and the host's `get_hex` refuse.
   Fix: `txp.cc` writes the idcode from its own lower-case table (`hex_lower`); `get_hex` accepts A-F and hands on lower case (the hashes are compared as text). Tests: `test_txp_host` (the written
   manifest has no capital hex digit; a manifest in capitals reads back, `txp_fits` holds). Other `%x` writes found: `legacy.cc:252` stamp `crc %08x` (read back with `strtoul(..,16)`, either case: ok),
   `hostui.cc:4191` host key text for the report (display only), `host_core_flow_fileops.cc:434`, `host_core_rows.cc`, `coreboot.cc`, `legacy.cc` console lines (display). `fwconvert.cc` already has `hex_lower`. No other file written for a lower-case reader.
2. **False "No half-written file" text.** After a failed read-back the new file stays. Now (`host_core_flow_patch.cc`) a new file is removed again; a patch that was there is replaced and cannot be taken back, and the page says so. Test: read-back failure, both cases.
3. **480p clipping.** Pick and field pages: lines of at most 50 characters, long texts wrapped (`put_wrapped`). Cores and ROMs: columns (`\t`-divided cells drawn at 38/52/66 % of the width, `hostui.cc`), shorter head and question texts, file names cut at 17 with "...".
4. **Pick rows** show the version and, when another row has the same name, the file name. The failure page shows the whole reason, wrapped.
5. **Cores and ROMs**: position "1-16 of 70" (entries only) right of the title (`hc_cm_pos`); `coremaint.cc` counts `.cor` files past `CM_CORES` (`cores_found`), the page says "64 of 70 cores read - delete is off".
6. **Hint twice**: `HcPage.hint_foot` keeps the pick and field pages' keys in the footer only. The panel line shows the application size with `ui_size_text`.
7. **Manual**: 9.5.6-9.5.8 (P on an application-only file), 5 (panel text).
Not decided here: whether the six patch fields become one form (question for Alex). Pictures that need a new image: all `p2b-*` (pick, fields, result, config) and `p3-*` `cm-*`, `foot-apponly` at 480p/720p/1080p.

**D5 (P2 form), built 2026-12-10, branch t292-host.** `PatchJob` keeps its steps (core pick, fields, replace question, write, result); the six field pages became one form
page `Patch fields` (rows `> name: value`, the last row `Write patch`; `HcPage` has 8 lines: "For <core>", six fields, the button; keys in the foot only via `hint_foot`).
The form opens on the first invalid field, else on the button. RETURN on a field opens the one-field line editor (the old page, other fields no longer listed there) and returns
to the form; ESC in the editor restores the value. `Write patch` is off ("(not yet)", message names the first bad field) while `field_ok` fails for any field, the same checks
as before. Values longer than the row are cut with "..." to 50 characters (the 640x480 width); ESC on the form cancels as before. Test: `test_txp_host` (`patch_keys` drives
core, three field edits, write; added: empty author keeps Write off, ESC in the editor, ESC on the form).

**Pre-push review of the UX fixes, D4 and D5 (2026-12-10).** Fixed: the Cores and ROMs file column cut a long name with `%.14s`, which the
RISC-V printf ignores (the whole name would have been drawn on the board): cut by hand now; a subfolder of `cores/` that holds a `.ue2` counts as
a core folder like one with a `.cor` or `.cfw` (D4); manual 8.x quotes the shortened second delete question. `tests/hostapp/run.sh` rc 0,
`test_coremaint: 0 failed`.

**UX review again (2026-12-10), PASS.** Image of run 48650519181 (`776444a1`), ue2emu at 480p, 720p, 1080p: the app-only foot "P make patch", the pick list
with versions, the D5 form (opens on the first invalid field, "(not yet)" with the reason, RETURN refused there, editor round trip), "Patch written", the
written `.txp` extracted from the SD image passes `tools/txp_pack.py check` (lower-case hex), the Config overlay offers it ("c_prkl 1.2.1s2p30 [Patch]",
"1 patch"); P on a full file packs a .cor as before; Cores and ROMs with 36 cores ("1-17 of 40" ... "27-40 of 40", DEL offered) and 70 cores ("64 of 71 cores
read - delete is off", no DEL), the `.ue2` in cores/ never offered (D4). Low findings left for later: the result pages repeat "any key returns" in the panel;
at 480p a "missing kernal.bin, char.bin" cell and the app-only panel title are cut with an ellipsis.
- **Board, 2026-12-11 (integration `7b6a89d8`; Alex, the Board Test page, 4 of 4 PASS):** S1: the VIC-20 Home row reads `Drive 9:` at once after
  Drive Bus ID 9, the mount says `Mount Disk to Drive 9:`; S4: P on `Mech_SoftPatch_1.2.1.ue2` (a third-party application-only file) wrote the
  `.txp`, the config list of Commodore 1.2.1 offered it and it started; S5: Cores and ROMs read every core of the card. Found there, not part of
  T292 (Alex, translated): "+/- do not page here .. that should be the SDK's default and the view can rewrite it (see Edit F5 in the boot menu)";
  now T296 (0.3.2).
