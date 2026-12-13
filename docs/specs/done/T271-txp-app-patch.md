# T271 — A `.txp` app patch (a vendor firmware's application without its bitstream) starts from the boot menu as an option of the core whose bitstream it names

**Status:** DONE (2026-12-07). Merged (D1-D19 on 2026-12-03; D20, D21 with #240 on 2026-12-04); board S3 pass 2026-12-03, S4 and S6 pass
2026-12-07; the build-time choices confirmed by Alex (D22).
Earlier: BUILDING (2026-12-03, branch `t271-txp`); decided 2026-11-29 / 2026-12-02 (D1-D19, #196 worked in); Jusii delivered a real `.txp` the same day. Alex 2026-12-03 (translated): "T271 is done from Jusii's side. Read the issue and then we build, please."
**Repo:** TRX64U-MultiCore — the host app (boot menu, file browser, the start path of a full firmware), the file format (a spec page for
outside authors), tools (a packer and a checker).
**Number:** T271 (TODO.md table; T270 is the Amiga interlace spec, T272 and T273 are taken).
**Origin:** Alex, 2026-11-29, after a forum exchange with Jusii, the author of PRKL (app-only patches of the C64 Ultimate firmware).
Alex asked (forum, 19:29): "would you be willing to talk about a specific version for MultiCore users? Like a .txp (next to .ue2/.cfw)? I
guess you don't want to publish a full 8MB file ... I would want to allow people to run your patch version like softboot, but it should
'tell' the MultiCore boot loader which bitstream it is relying on." Jusii (19:41): "You guessed right, I don't want to ship the bitstream,
so prkl stays as app-only patches. A .txp next to .ue2/.cfw sounds like good fit for that. [...] How about you write the spec for the .txp
as you know what the boot loader needs, and I review it and build to it? Few things I would like to see in it: the bitstream identified by
hash, not only by FPGA version number. The version stayed 0x22 when the CPU got new instructions, so number alone doesn't tell if app runs
on it; which ESP32 version the app needs, as prkl checks it and I think your boot does not write the ESP; some checksum and version field so
your loader can refuse broken or wrong file. And one question, where the bitstream comes from on users device? From official firmware file
what user has on the stick?" Alex to this session (translated): "New spec: soft patches for firmwares ... basically another extension
that can be set as a 'config' for a core (I'd like that!) ... the bitstream must be hashed, he will meet our format if we give him a spec."
**Depends on:** T223 (boot menu entries and their configs), T137 / T254 (a vendor firmware as a boot entry, its version), the full-firmware
start path (`host_core.cc` `hc_start_sequence`, `legacy.cc` `legacy_jump`).
**Milestone:** M3.

---

## §1 The problem

An outside author changes only the application of a vendor firmware (Commodore's C64 Ultimate 1.2.1, the RISC-V program) and will not
ship the vendor's bitstream. A MultiCore user wants to start that patched application on the vendor's bitstream from the boot menu, and
still start the unpatched firmware too.

What the host does today (read in the code, 2026-11-29):

- A `.ue2` / `.cfw` or a large `.cor` in the boot menu starts as a full firmware: the bitstream goes to `/Flash/legacy/fullcore.bit`
  (`hostapp/legacy.h:12-14`), the application waits in the DDR2 at 0x03000000 (`STAGE_APP_ADDR`, `coreboot.h:12`), a trampoline at
  0x03F00000 copies it to 0x00030000 and sends IPROG; the new bitstream's boot ROM sees `[0xFFFC] == 0x1571BABE` and jumps to `[0xFFF8]`
  = 0x30000 (`cfw.h:13, 23-25`, `legacy.cc:526-563`). The numbers in the forum post (bitstream 0x000000, application 0x2200000) are the
  flash layout of an installed firmware, and the application's address there is 0x220000 (`flashfw.h:15-21`), not 0x2200000.
- In a `.ue2` the host finds up to 8 `.bit` files and takes the first whose IDCODE matches the FPGA, the application record
  `{0x30000, len, 0x30000}` behind the last one, and the ESP32 set (`cfw.cc:360-429`, `espinspect.h`).
- A bitstream is identified by hash in a large `.cor` (`bit_sha256`, `cor_pack.py:807-813`; `fwconvert.cc:119-126` writes it for a
  converted vendor file). `known_fw.h` knows four vendor files by their SHA-256; Commodore 1.2.1 is not among them.
- A config is `<core folder>/configs/<name>.cfg`, read only by the core application after its start (`configlist.cc:23`, `run.cc:647`); it
  cannot choose a bitstream or an application, and a `.cfw` / `.ue2` entry takes no configs (`host_core.cc:714` `hc_ecfg_ok`).
- No start of another application on a running bitstream exists any more (`apps/softboot` left with T261 D6, b2ac65667).
- Nothing at boot reads or writes the ESP32's firmware; Settings has a manual inspect and write of the set in a `.cfw` / `.ue2`
  (`host_core_flow_esp.cc`).

Parts:

- **P1 The file.** A format an outside author builds to: the patched application, the bitstream it needs (by hash), what else it needs
  (the ESP32 firmware), its own identity and version, a checksum, so that the host can refuse a broken or wrong file.
- **P2 Registering it.** The user registers the patch once; the host offers it at every core it fits (D12).
- **P3 Starting it.** The boot menu starts the core with the patch or without.
- **P4 The bitstream's source.** Where the host takes the named bitstream from on the user's device.
- **P5 The ESP32.** What the host does when the module's firmware is not the one the patch needs.
- **P6 The page for the author.** The format as a document Jusii can review and build to.

## §2 Scenarios

Agreed with Alex 2026-11-29 ("passt").

| # | Solves | Scenario | Proof |
|---|---|---|---|
| S1 | P1, P6 | the packer builds a `.txp` from an application image and the manifest values; the checker takes it, and refuses a broken one with its reason (wrong magic, an application whose SHA-256 is not `app_sha256`, no `bits` entry) | tool test |
| S2 | P2, P4 | the file browser on a `.txp`: the command registers it, the copy lands in `/SD/patches/` (no SD card: it says so and registers nothing; a known file name asks Replace? Y/N, D14); when no core of the boot menu has one of its `bits` hashes (D7) it is registered anyway and the host names the firmware it needs (`base`, e.g. "C64 Ultimate 1.2.1"); the Config menu of every core whose bitstream is in `bits` lists it, of no other core (D12) | app test, emulator |
| S3 | P3 | the Config menu shows the `.txp` as a patch; started with it, the bitstream comes from the core and the application from the `.txp`, and the patched firmware runs | board, with Jusii's real `.txp` |
| S4 | P3 | the `.txp` as the default: the countdown boots the patch, RETURN on the row still starts the core plain | app test, board |
| S5 | P4 | the core's `.ue2` is replaced by another firmware: the `.txp` is greyed with its reason, neither starts nor can be the default; where it was the default, the countdown starts the core plain | app test |
| S6 | P5 | the module's ESP32 the same or newer: no question; older or not read: "Boot anyway? Y/N", N goes back to the menu, Y starts | app test, board |
| S7 | P1 | a `.txp` damaged after it was registered: the start refuses it with its reason | app test |
| S8 | P2 | the `.txp` deleted in `/SD/patches/` with the file browser (F3): it is gone from every Config menu; a core that had it as its default starts plain; the Config menu offers no delete on a patch row (D12) | app test |

With it: Commodore 1.2.1 goes into `known_fw.h`, so the vendor file is known by name.

## §3 Decisions

- **D1 (the attaching to one core is replaced by D12; Alex, 2026-11-29; translated: "I would find it great if in the browser you can add a .txp with some command to 'valid cores' as
  an option in the 'C'onfig menu ... then I can start the core with the patch, or without").** A `.txp` is attached in the file browser:
  a command offers the boot menu's cores whose bitstream is the one the `.txp` names ("valid cores"), and adds it to the chosen one. In that
  core's Config menu (RIGHT on its boot menu row; Alex's "C") it is then an option next to its configs: the core starts with the patch or without. So the bitstream comes from a
  core entry the user already has (P4): a vendor `.ue2` / `.cfw` or a large `.cor` whose bitstream has that hash.
- **D2 (Alex, 2026-11-29; translated: "the version should be in the .cor, plus the ESP32 hash where possible. If we are 'further' (as now
  with 1.30 on the ESP32 against the 1.14 in the firmwares), fine; if it does NOT fit, ask 'boot anyway Y/N'?"; asked whether ".cor" meant the patch file: "yes sorry, so in Jusii's .txp").**
  The `.txp` names the ESP32 firmware version its application needs (the image hash once named here is dropped, D19). At the
  start the host asks the module for its version: the same or a newer one starts without a question; an older one, or none read, asks
  "Boot anyway? Y/N". The host writes nothing to the ESP32 on its own (P5).
- **D3 (Alex, 2026-11-29: "ja bitte", to: the container as the `.cor`'s, or a small fixed binary header).** A `.txp` is built like a `.cor`
  (`tools/cor_pack.py` docstring, `hostapp/cor.cc`): its own magic `TRXTXP01`, the body length, then records `{u32 type, u32 len, value}`:
  a JSON manifest and the application. The manifest names the patch (name, version, author, the vendor firmware it is based on), the
  bitstreams (`bits`, D7), the application (`app_size`, `app_sha256`, `app_load`, `app_entry`: 0x30000) and the ESP32 (D2: version; no
  image hash, D19). The host checks the header and manifest as for a `.cor` and refuses a file that does not match (P1). A packer and a checker
  come with it for the author (P6).
  **The addresses, for whoever builds this (Alex, 2026-11-29: "the main thing is that your Claude session understands what it is to
  build").** A `.txp` carries nothing new: its application is the vendor's own application, patched, so `app_load` and `app_entry` are the
  values of the vendor's own application record, `{dest 0x30000, len, run 0x30000}` (the host checks them in every `.ue2`, `cfw.cc:415`).
  0x30000 is the RAM (DDR2) address the application is linked for and runs at; 0x220000 is where an installed firmware keeps that record
  in the flash (`bootrom.c:85` `FLASH_APPL`), and the vendor's boot ROM copies it from there to 0x30000. Starting a `.txp` is the start of a
  `.ue2` / `.cfw` / large `.cor` today (`hc_start_sequence`, `legacy_jump`): the core entry's bitstream to `/Flash/legacy/fullcore.bit`,
  the application into the DDR2 (staged at 0x03000000, copied to 0x30000 by the trampoline), the magic at 0xFFFC, IPROG; the only
  difference is that the application comes out of the `.txp` instead of the entry. Nothing is written to the flash's application slot.
- **D4 (the place is replaced by D12: `/SD/patches/`; Alex, 2026-11-29: "Kopieren", to: copy the file into the core's folder, or keep a reference to where it was).** Attaching copies
  the `.txp` to `<core folder>/configs/<name>.txp` (the core folder: the entry's path without its extension, for a `.ue2` / `.cfw` as for a
  `.cor`). The Config menu lists it there next to the `.cfg` files; the original on the stick may go (P2).
- **D5 (Alex, 2026-11-29; translated: "Yes, but then the core menu needs 'valid txps' and something to choose from, doesn't it?", to: may a
  `.txp` be a core's default config, so the countdown boots the patch).** Yes. The choice is the one configs have today: the Config overlay
  lists `<core folder>/configs/` (`host_core_cfgov.cc`), its default key makes the selected row the entry's auto config (`hc_cfgov_default`,
  the seventh field of `core=` in `boot.cfg`), the menu editor's row cycles it (`HCA_ENTRY_DEFCFG_PREV/NEXT`), its delete key removes it.
  New: a `.txp` row is marked as a patch, and the host checks that the entry's bitstream still has one of the `.txp`'s `bits` hashes (the user may
  have replaced the `.ue2` with a newer firmware); one that no longer fits is greyed with its reason and can neither start nor be the default.
  The D2 question (ESP32 older or unknown) stops the countdown too and waits for the key (P3).
- **D6 (Alex, 2026-12-01, translated: ".txp directly after 0.3.0 is ok").** T271 is built right after the release 0.3.0, for
  0.3.1 (the host part of T259 moved to 0.3.0 by T259 D29); Jusii's review (#196: a `bits` list per FPGA, `esp_tested`, FlashPatch) is worked in first.

- **D7 (Alex, 2026-12-02, translated: "Yes, because he will build the .txp. He builds the .ue2/.cfw today, and that holds both bitstreams
  too"; #196 point 1).** The manifest names its bitstreams as a list, one entry per FPGA: `bits: [{"idcode": "0362c093", "sha256": ...},
  {"idcode": "03631093", "sha256": ...}]` (the IDCODE each bitstream writes to its IDCODE register), so one `.txp` serves the 50T and
  the 100T, as the vendor `.ue2` does. A core entry fits when its bitstream's SHA-256 is one of the list. The hash is SHA-256 over the
  whole `.bit` file, header included, as `tools/cor_pack.py pack-large` takes it (official 1.2.1: `u64e2_50t.bit` `d481e391...4dc763`,
  `u64e2_100t.bit` `aef8a9da...905edc`, #196).

- **D8 (Alex, 2026-12-02, translated: "Yes, we can do that. He automatically has the ESP32 version that was in the last Commodore or
  Gideon release, whatever he builds his firmware on. But we work together with him now ... so we do it that way."; #196 point 2).**
  The manifest carries `esp_tested` (e.g. "1.14"): the ESP32 version the application was tested with, the one of the vendor release
  its firmware is built on. It is information only: the D2 rule stays (the same or a newer module starts, an older or unknown one asks
  "Boot anyway? Y/N"); the host shows `esp_tested` in that question and in the report.

- **D9 (Alex, 2026-12-02, translated: "Yes please, then we have the double safeguard: our recovery boot and his flasher, which
  recognises our base and refuses"; #196 point 3).** The prkl FlashPatch (an app-only updater: it writes 0x220000, the case of #151)
  refuses when the MultiCore host is installed. What it reads: the T265 guard record in the flash, 0x1000 below the application
  (0x21F000 on the 50T, 0x3BF000 on the 100T), four words `{magic, length, crc, check}`, valid when magic = 0x47585254 ("TRXG") and
  check = ~(magic ^ length ^ crc) (`host/bootrom/bootrom.c:89-92`, `:417-430`), and the application's CRC matches (D17). The T265 recovery stays the second safeguard; Jusii's
  FlashPatch is taken as one more updater for the T265 board steps S2-S5.

- **D10 (Alex, 2026-12-02: "Ja"; #196 point 4).** The manifest also carries `format` (the number of its layout, as the large `.cor`
  has; a host refuses a format it does not know), `app_commit` (the git commit the application was built from, as `pack-large` takes
  it) and `base` (the vendor firmware as product and version, e.g. "C64 Ultimate" "1.2.1"; the host shows it when no core fits).

- **D11 (Alex, 2026-12-02, translated: "Yes, we leave it that way; at heart he only delivers an 'extended' app for a bitstream that
  comes from Gideon (via C=)"; #196 point 5c).** No settings per config: the vendor application and a `.txp`'s application share the
  vendor's SPI-flash config pages, as they do in the vendor firmware. The host keeps its own settings in `/Flash/trx/host.cfg` and never
  writes those pages (`host-app/software/hostapp/hostcfg.h:1-7`), so neither touches the host's.

- **D12 (Alex, 2026-12-02, translated: "a .txp should not start 'on its own' .. rather, like the 'C' for cores with the matching
  bitstream, there should be the option that I can start them 'with patch', also preset as config"; "Yes, by itself ... I should
  'register' a patch somehow, but then via the 'config' at the matching core (== bitstream fits the patch) the patch is offered too").**
  Replaces the attaching of D1 and the place of D4:
  - Registering: the file browser's command on a `.txp` copies it to one central folder, `/SD/patches/` (Alex: "ja"). It is
    registered even when no core of the boot menu fits; the host then names the firmware it needs from `base` (D10; Alex: "ja").
  - Offering: the Config menu (RIGHT on the boot menu row) of every core entry whose bitstream's SHA-256 is in the `.txp`'s `bits` (D7) lists every such
    registered patch next to its configs, by itself; no other core shows it. A core added later that fits shows it too; a core whose
    bitstream changed no longer does (or greys it, D5).
  - Default: per core entry, as D5 (the countdown boots the patch, RETURN starts the core plain).
  - Removing (Alex, translated: "No, the patch must be deleted in the F3 browser and THEN it is gone"): only by deleting the file in
    `/SD/patches/` with the file browser; the Config menu has no delete on a patch row. A core that had it as its default starts plain.
  - A `.txp` never starts on its own: no boot menu entry of its own, and the file browser on a `.txp` offers registering, not a start.

### The file as decided (for the author, P6; D3, D7, D8, D10)

Little endian, built like a `.cor` (`tools/cor_pack.py` docstring):

```
0   magic "TRXTXP01"
8   u32 length of everything after this header
12  records: u32 type, u32 length, value (back to back, no padding), each once, in this order:
      1 manifest   compact JSON, keys sorted
      3 app        the application image: the .app's bytes without its 12-byte header (D13)
```

The record numbers are the `.cor`'s (1 manifest, 3 app), so the host's reader serves both. The manifest:

```json
{
  "format": 1,
  "name": "prkl", "version": "1.2.1s2p19", "author": "...",
  "base": {"product": "C64 Ultimate", "version": "1.2.1"},
  "bits": [{"idcode": "0362c093", "sha256": "d481e391...4dc763"},
           {"idcode": "03631093", "sha256": "aef8a9da...905edc"}],
  "app_size": 1300000, "app_sha256": "...", "app_load": 196608, "app_entry": 196608, "app_commit": "...",
  "esp_version": "1.14", "esp_tested": "1.14"
}
```

- `format`: the layout of this manifest; a host refuses a format it does not know (D10).
- `bits`: one entry per FPGA, the IDCODE the bitstream writes and the SHA-256 of the whole `.bit` file, header included (D7).
- `app_*`: the application record's size and SHA-256, load and entry 0x30000 (196608, D3), the commit it was built from (D10);
  at most 4 MiB (§5).
- `esp_version`: the ESP32 firmware the application needs; the same or newer starts, older asks once per module version (D2, D16); unknown asks only while the patch has no Y at all (D21).
  `esp_tested`: the version it was tested with, shown only (D8). No image hash (D19).
- `base`: the vendor firmware it is built on, shown when no core fits (D10, D12).
- What the host checks (#196 second review, points 2-4, 6): it refuses a file whose `app_size` is not the app record's length, whose
  `app_sha256` is not the record's, or whose `app_load` / `app_entry` are not 0x30000. "Compact JSON, keys sorted" is what the packer
  writes; the host parses any valid JSON and does not check the order. `idcode`: lower-case hex, eight digits, no prefix; a core fits
  by the SHA-256 alone, the IDCODE is information. The manifest has no checksum of its own: a damaged application fails `app_sha256`,
  a damaged `bits` entry fits no core.

- **D13 (Alex, 2026-12-02: "Ja"; #196 second review, point 1).** The application record holds the `.app` form of the application
  without its 12-byte header (the form the vendor updates carry; it differs from `ultimate.bin` only in filler bytes between sections,
  0xFF instead of 0x00). `app_sha256` is the SHA-256 of exactly the record's bytes.

- **D14 (Alex, 2026-12-02: "Ja"; #196 second review, point 7).** The Config menu shows a patch by its manifest's `name` and
  `version`, so two versions can be registered side by side (the file names carry the version). Registering a file whose name is
  already in `/SD/patches/` asks: "prkl 1.2.1s2p19 is already registered. Replace? Y/N".

- **D15 (Alex, 2026-12-02: "Einverstanden"; #196 second review, point 10).** The `/Flash` file system is shared as the settings are
  (D11): a started `.txp` application may read and write there (prkl: `/Flash/config/server.json`, `/Flash/config/branding.json`, its
  Web Remote page in `/Flash/html`, which the user copies by hand or keeps the official one). `/Flash/trx` and `/Flash/legacy` belong
  to the host: a `.txp` application writes nothing there.

- **D16 (Alex, 2026-12-02, translated: "This ESP warning only the first time please", then "Ja" to: once per patch and module
  version).** The D2 question "Boot anyway? Y/N" comes once per patch and ESP32 module version. After Y the host remembers the pair in
  its own file `/Flash/trx/txp.cfg` (host-owned; not `host.cfg`, T271 §5) and asks again only for another patch or when the module reports another version; after N nothing is remembered
  and the next start asks again. A remembered pair no longer stops the countdown (D5).

- **D17 (Alex, 2026-12-02: "Ja", after "I have the impression that it is really a lot of safeguarding"; #196 second review, point 12;
  amends D9).** A full reinstall of the vendor firmware leaves the guard record in place: Gideon's updater (`update_u64ii.cc:177-178`,
  `prog_flash.cc` `flash_buffer_at`) and the host's own reinstall (`flashfw.cc`) erase only the sectors they write, and the 50T
  bitstream of 1.2.1 ends at 0x2172F9, before the record's sector 0x21F000. So the FlashPatch refuses only when the record is valid
  AND the application is still the host's: the CRC-32 (zlib: reflected 0xEDB88320, init 0xFFFFFFFF, final inverted) over `length`
  bytes from the application address (0x220000 / 0x3C0000) equals the record's `crc` (`host/bootrom/bootrom.c:280-296`, `:315`,
  `:371`). After a vendor reinstall the CRC differs and the FlashPatch works as usual. Nothing changes on the host (no clean-up of the
  record by a reinstall: the CRC check covers both ways). The four words are little endian: the flash holds `54 52 58 47` first.

- **D18 (Alex, 2026-12-02, translated: "It does nothing. 'Start the patch via config or .txp'"; #196 second review, point 13).**
  Under MultiCore (the check of D9 / D17) the prkl SoftPatch does nothing, like the FlashPatch: both only say "Start the patch via
  config or .txp" (the registered `.txp` in the core's Config menu, D12).

- **D19 (Alex, 2026-12-02, translated: "Only the version number is enough, I think"; #196 second review, point 5).** No `esp_sha256`:
  the ESP32 set is several images and the host compares only the version (D2, D16). D2's optional image hash is dropped.
- **D20 (Alex, 2026-12-04, translated, on open point (a) of §5: "Yes it should, and the question about the ESP mismatch shall
  only come the first time; after that, when I have pressed "Y", it shall always boot with that combination!!!").** A patch as the
  default starts from the direct boot like any other default when no question is due (the module's version fits, or the pair was
  answered with Y). After one Y the pair (patch, module version) boots without a question from every start path: direct boot,
  countdown, RETURN in the menu, the network. Only when a question is really due does the direct boot bring up the menu, and the menu
  then asks it at once for the auto core (Y starts it, N stays in the menu). Found on the board 2026-12-04: `default=1` was
  Commodore 1.2.1 with `@Prkl_1.2.1s2p19.txp`, `direct=1`, `countdown=0`; the start log said "Direct boot is off (countdown runs)"
  for starts #496-#499 while no countdown ran, and `/Flash/trx/txp.cfg` did not exist (no Y was ever remembered).
- **D21 (coordinator, 2026-12-04, from D20).** A module version the host cannot read at that moment (the direct boot comes before
  the WiFi module answers; `hc_patch_esp_answer` remembers nothing for an unread version today) does not bring the question back:
  a patch with a remembered Y boots when the version cannot be read, and a Y given while the version could not be read is
  remembered for that patch too. Alex may reverse this.

- **D22 (Alex, 2026-12-07, "passt !", translated: "fine!").** The build-time choices of §5 stand: (2) a patch that does not fit is greyed only
  where it is the entry's default, otherwise not listed; (3) REST and web start a patch through the existing `start with config` with
  `@<file>`, no route of its own; (b) the "Patch" badge stays as in the mock pictures.

### Mock pictures (2026-12-02, host menu simulator, mock data; branch `t271-mock`, not merged)

`docs/specs/done/T271-mocks/`: the file browser on a `.txp` (P registers it), the three register messages (registered with the cores it
fits; no core fits yet, names `base`; no SD card), the Config menu of a fitting core with two patch rows (badge "Patch", one "auto"),
the same patches greyed at a core whose firmware does not fit, the ESP32 question (D2, D8, D16). The Config menu opens with RIGHT on
the boot menu row, as for configs today.

## §4 Out

Decided with Alex, 2026-12-02 ("Ja"):

- **No bitstream in a `.txp`.** It carries the application only; the bitstream always comes from a core entry the user already has
  (a vendor `.ue2` / `.cfw` or a large `.cor`, D1, D7).
- **No install into the flash.** The patched application runs from the RAM only; the flash's application slot (0x220000) is never
  written (D3).
- **No write to the ESP32.** The host reads the module's version and asks "Boot anyway? Y/N" where D2 says so; it flashes nothing (P5).
- **No settings per config.** The vendor application and a `.txp`'s application share the vendor's config pages (D11).
- **No start of a `.txp` on its own** (D12): it starts only as an option of a fitting core.

## §5 Build notes

- Answers to #196 point 5, from the code (2026-12-02): the application record of a `.txp` carries no 12-byte `{dest, length, run}`
  header: those three values are the manifest's `app_load`, `app_size`, `app_entry` (D3); which bytes it holds: D13.
  The largest application is 4 MiB: the start stages it at 0x03000000 (`hostapp/coreboot.h:12-13` `STAGE_APP_MAX` 0x400000; the vendor
  start path asserts the same, `hostapp/legacy.cc:35`); prkl's ~1.3 MB fits.

### Built 2026-12-03 (branch `t271-txp`; code read, not comments)

- **File and tools (S1):** `tools/txp_pack.py` (pack, check; shares `cor_pack.py`'s record and bitstream code), `tools/test_txp_pack.py` (round trip, wrong magic, `app_sha256`, no `bits`, `app_size`, load / entry, format, ESP form, duplicate key; lint leg `txp_pack test`).
  Jusii's real file (`.txp` SHA-256 `5b4f7b20...4369`) passes the Python checker and the C++ reader (`TXP_REAL=<file> tests/hostapp/run.sh`).
- **Reader:** `host/app/lib/txp.cc` (`txp_probe`: header, two records, manifest; reads any valid JSON in any key order, a key twice is refused; `\u` escapes are not printable ASCII and are refused, the packer writes none;
  `txp_verify_app`, `txp_fits`, `txp_esp_check`). The host's `cor_json_get` could not be used: the manifest's `base.version` comes before the patch's `version` in sorted order.
- **The entry's bitstream (D7):** SHA-256 of the whole `.bit` `cfw_probe` picks (`hc_bitsha_file`, `host_core.cc`); the official 1.2.1 `.ue2` gives `d481e391...` (50T) and `aef8a9da...` (100T), as in #196 (checked on the vendor file here, not committed).
  A `.cfw` / `.ue2` stores it in its boot.cfg entry's `hash` field when added (`hc_fo_add_full`) or, for an older entry, once in the quiet pass (`migrate_one`); it counts only while size and mtime are the stored ones (`hc_ebitsha`: a changed file has none until R).
  A large `.cor` takes it from its manifest. Commodore 1.2.1 is in `known_fw.h` (`update_1.2.1.ue2`, `62fa562a...`).
- **Registry and rows (S2, S5, S8):** `host_core_txp.cc`; `/SD/patches/*.txp`, a file that does not parse is not offered. A patch is an entry's default config named `@<file name>` (so at most 31 characters: registering refuses longer ones).
  Rows of an entry: every patch that fits, and the entry's default patch when it no longer fits, greyed with its reason (this is how D5 / S5 and D12 "no other core shows it" are both kept). Foreign firmware gets no "Boot safe graphics mode" row (nothing is handed over to it).
  Registering: `hc_fo_register_txp` (file browser P): checks the file and its application hash, copies (read back), says the cores that offer it or the firmware it needs; Replace asks Y/N: its own key context `HCX_BROWSE_ASK_REG` (Y or RETURN replaces); the plain F3 copy / move question is unchanged (RETURN replaces, any other key, Y included, cancels). Deleting a `.txp` in `/SD/patches` clears every entry's default that named it.
- **Start (S3, S4, S7):** `hc_start_sequence`: a config `@file` calls `hc_patch_prepare` (file parses, application hash, entry's bitstream fits now: the stored hash while the file is unchanged, else the file is hashed), then `legacy_stage(..., patch)`: the application comes from the `.txp` (staged at 0x03000000 under the entry's address map), the flash's application slot is not touched, no start file is written for it.
  Countdown and direct start use `hc_entry_start_config`: a default patch that is gone or does not fit starts plain (S5, S8).
- **ESP32 (S6, D16):** `hc_patch_esp`, question page `host_core_txp_page.cc`, modal in `hostui.cc` (`confirm_patch_esp`, asked by RETURN, the Config row and the countdown alike, after the "replaces the host" question of a `.ue2`). The module's version is `wifi_detect` (`esp_module_version`). Remembered pairs (application SHA-256, module version) are in `/Flash/trx/txp.cfg` (`host_core_txp_io.cc`), not in `host.cfg`'s ConfigManager store: one small file the host owns, no Gideon config machinery.
  A module version that could not be read is remembered as `ack|<sha>|*` (D21): that patch no longer asks while the version is unread.
- **Decisions taken while building, to confirm with Alex:** (1) (replaced by D20) a patch as the default started from the menu only. (2) A greyed row only for the entry's default (see above), not for every full firmware. (3) The REST / web `start with config` accepts `@file` for a fitting patch (`hc_cfgov_exists`), no new route.
- **UX review (menu simulator pictures, 2026-12-03):** FAIL on first pass, fixed: notes cut at 480p (shorter texts: "Registered: prkl 1.3.2s1p01. Needs C64 Ultimate 1.3.2.", "Cannot register: no SD card. The patches are kept on it."), refusals read "Cannot register: ...", the ESP question's last line shortened. Open for Alex: the "Patch" badge on every usable patch row tells little (the reviewer proposes dropping it; the mock had it).
- **Decisions of the coordinating session as architect, 2026-12-03:** (1) the greyed row only for the entry's own default patch (D5 and D12 both hold); (2) no "Boot safe graphics mode" row on a vendor firmware overlay; (3) the remembered ESP pairs live in `/Flash/trx/txp.cfg`, host-owned (D16 "its own settings"); (4) a patch file name has at most 31 characters, registering a longer one refuses with "Cannot register: name over 31 characters. Rename it." (test `test_txp_host`).
- **D20, D21 built (2026-12-04, branch `t271-d20`; board and RISC-V build not checked):**
  - Direct boot: `direct_phase` (`hostui.cc`) no longer clears `in.direct` for a patch default. After the default's file is found (`DD_OK`, no key held) it sets `in.ask` = the entry's start config is not a patch any more (card not mounted yet: the start would go plain unnoticed) or `hc_entry_default_asks` (question due). `directboot_decide` (`directboot.cc`) answers `DB_ASK` for `DD_OK` with `ask`, else `DB_START` (new `DirectIn.ask`, `DbReason DB_ASK`; `directboot_needs_file` counts both). `DB_ASK` brings the menu up with the countdown given up and sets `direct_ask_pending`; the main loop (`hostui_run`) then calls `start_default("direct boot (ESP32 question)")`, the same function the countdown's end calls (`start_any` with the entry's default config, so `confirm_patch_esp` asks): Y starts, N stays in the menu. `DB_START` runs `direct_run` unchanged (the patch comes from `hc_entry_start_config`).
  - One rule for every start path: the question is `hc_patch_esp().ask` (`host_core_txp.cc`), read by `confirm_patch_esp` for RETURN on a patch, the Config row, the countdown, the network and the new direct-boot start; only `direct_run` (no question) is reached when `ask` was false a moment before.
  - D21: an `Ack` has `anyver`; the file line `ack|<sha>|*` (a Y given while the module's version could not be read); older lines `ack|<sha>|<major>.<minor>` load as before, a line that is neither is skipped. Known version: asks unless that exact pair has a Y (D16); version unread: asks only when the patch has no Y at all (`ack_has_any`). `hc_patch_esp_answer` writes `*` when the version is unread (not twice).
  - Start log: `startrec_decide` no longer says "(countdown runs)" when boot.cfg says countdown 0: "Direct boot is off (countdown is 0: the menu waits)"; `DB_ASK` reads "Auto core: ESP32 question due, the menu asks it and starts the core (countdown stopped)".
  - Why `/Flash/trx/txp.cfg` never appeared (from the code, not measured): (1) a Y was only written when the module's version was read (`hc_patch_esp_answer` returned before the write for an unread version) - the version is read through `wifi_detect` (`esp_module_version`, `espreboot.cc:30`) and can fail early; (2) no start reached `confirm_patch_esp` (`hostui.cc` `start_any`): the direct boot with a patch default was switched off (`in.direct = 0`), `countdown=0` ran no countdown, and RETURN on the row starts plain (S4), so on the board 2026-12-04 no question was ever asked; (3) with a module that fits, no question is due and nothing needs writing. `/Flash/trx` exists (token, guard files use it), `hostfs_save` reads the file back (`hostfs.cc:69`).
  - Proof: `test_directboot` (patch default and question: `DB_START` / `DB_ASK`, key and file rules first), `test_startfile` (log text with countdown 0, `DB_ASK` line), `test_txp_host` (D21 unread version with and without a remembered Y, `*` line written once and reloaded, older lines load, another patch / another known version asks). Not checked: RISC-V build, the emulator, the board (S4 with `direct=1`, `countdown=0`, and S6).
  Still open for Alex: (a) decided 2026-12-04 as D20 (direct boot with a patch default; one Y per pair, then always); (b) the "Patch" badge stays as in the mock pictures.
- **F3 Replace question (review 2026-12-03):** origin/integration took RETURN as yes and every other key, `y` included, as no (its test asserted `y` cancels; the foot reads "RETURN replaces it, any other key cancels"); the first build of T271 had made Y a yes for every copy. Reverted: plain F3 copy / move is as before; only the registering of a `.txp` asks "Replace? Y/N" and takes Y.
- **UX review with emulator pictures (2026-12-03, 480p / 720p / 1080p):** FAIL on first pass, fixed: three texts cut at 480p ("changed: press R", the ESP32 question's last line "The host changes nothing on the module.", the long-name refusal), a greyed patch row's key bar offers no "D auto". Not changed: the key bar under the generic "Start full firmware?" question shows the overlay's keys (the question is not T271's); the "Patch" badge (Alex).
- **Review findings left open for Alex (2026-12-03):** (1) fixed, see above; (2) the countdown starts a `.ue2` / `.cfw` plain when its stored bitstream hash is unknown or stale (`ES_UNKNOWN`, `ES_CHANGED`) although its default is a patch: press R on the entry; (3) `hc_entry_default_asks` is used by tests only; (4) after the ESP32 question's Y the module version is read a second time for the remembered pair; (5), (6) fixed, see above; (7) no bench covers the patch branch of `legacy_stage` (stubbed): the board step S3 is its proof; (8) the quiet pass hashes each older `.ue2` / `.cfw` entry once per boot until a hash is stored.
- **Review list decided (the coordinating session as architect, 2026-12-03):** item 1 fixed: a patch default is `@<file>.txp` (`config_name_patch`, `configlist.h`; `hc_txp_defcfg`), a config file of that shape is not listed (`configlist_add`), a plain config `@x` is a config again. Item 5 fixed: registering refuses a name that fails the config name rule as `@<name>` ("Cannot register: plain ASCII, no special characters. Rename it."). Item 6 fixed: a large `.cor`'s badge and marker count configs only (`hc_cfgov_nconfigs`). Review follow-ups: the registry skips a hand-copied file whose `@name` the config rule refuses; saving or renaming a config to `@<x>.txp` is refused. Units in `test_txp_host`. Items 2, 3, 4, 7, 8 accepted as they are (2: R on the entry restores the hash; 7: board step S3 is its proof).
- **State 2026-12-03 (late):** pushed as `t271-txp`, run 47083852827 green (lint legs, host menu lane, host emulator tests, apptests). That run makes no `.txu` (ci/select.sh update: a feature branch needs "[bundle]" in the head commit or a dispatch with extra = update). UX re-review of the emulator pictures (480p / 720p / 1080p): PASS (open for Alex: the "Patch" badge, the key bar under "Start full firmware?"). Still open: the `.txu` run, the board steps S3, S4, S6 with Alex.
- **State 2026-12-03 (hand-over):** built and verified on the final tree: `tests/hostapp/run.sh` rc 0, render bench 2478 checks 0 failed, `tools/dev.sh riscv` ok, `tools/dev.sh test` ok (before the last two commits; those two only touch text and the config-cache drop, covered by the local suites above); emulator pictures `tests/hostapp/emu_t271_txp.sh` at 480p / 720p / 1080p. Not done: the push of `t271-txp` and its run, and the board steps S3, S4, S6 with Alex (install the `.txu`, add `update_1.2.1.ue2`, register Jusii's `.txp`, Config row start, default + countdown, plain RETURN starts the stock firmware, ESP32).
- **Board 2026-12-03 (Alex, `.txu` trx64host_update_a66af27e, Jusii's `Prkl_1.2.1s2p19.txp`):** registering works; started from the Config overlay the patch runs ("Starting Commodore 1.2.1", the firmware shows "PRKL ADDITIONS"): **S3 PASS**.
  **S4 BUG:** the patch set as the auto config was not booted by the countdown, only from the Config overlay (Alex, translated: "You can reproduce that in the emulator!!!").
  Cause (code): the countdown takes the patch name from `hc_entry_start_config`, which kept it only when the entry's row list listed the patch as fitting. That list needs the entry's lazy check to be through (`hc_ebitsha`: state `ES_OK`; `hc_efull`: set by the check) and the registry to have been read with the card present (`load()` in `host_core_txp.cc` cached an empty registry, forgotten only by file operations and `lazy_reset`). The countdown begins while the entry is still `ES_UNKNOWN` (`hc_startable` allows it) and a card that shows up after the first read was never looked at again: the start went plain. The Config overlay start does not depend on either, it is asked once the person is there.
  Fix: `hc_entry_start_config` decides from the files as they are now when the rows know nothing (registry read again, `hc_is_full`, `hc_bitsha_now`, `txp_fits`: the same checks as `hc_patch_prepare`); the main loop forgets the patch registry when the card or the media list changed (`status_media_changed`, `hostui.cc`). S5/S8 keep their answers (a default that does not fit or is gone starts plain: `test_txp_host`).
  Proof: unit `test_txp_host` (registry read without the card, entry unknown: the countdown's config is `@good.txp`; red before the fix: 3 failed, green after); emulator `tests/hostapp/emu_t271_auto.sh` (countdown starts "with the patch", RETURN on the row starts plain). Not reproduced in the emulator: the emulated card is there from the first frame and a small entry is checked before the countdown ends, so the emulator scenario passed before the fix as well; the late card and the slow check of a real firmware are what the unit builds. Board step to repeat: S4.
  **Key change (Alex, 2026-12-03, translated: "D auto should become A auto"):** the key that sets the auto entry / auto config is A (F5 editor, Config overlay; T209 D22), `host_core.cc`; manual 3.4.1, 4.11, 6.2, 13.6.3, 15; render bench and emulator scripts follow.
- **Board (Alex, 2026-12-07):** "S4 works, S6 works too" (translated). S4 (the countdown boots the patch default) and S6 (the ESP32
  question) pass on the board. All scenarios have their proof. Open before DONE: Alex confirms the build-time choices (2) and (3) above
  and (b) the "Patch" badge.
- **Wiki (2026-12-07, Alex: a page "how to build a patch .txp"):** the page "How to build a patch (.txp)" for outside authors, written from
  `tools/txp_pack.py` and `host/app/lib/txp*.cc`, `host_core_txp*.cc` (the packer run on the test data of `tests/hostapp/mktxptest.py`).
  Found while writing it, the code is right and this spec is silent: `--esp-tested` defaults to `--esp-version`; `esp_version` takes a `V`/`v`
  prefix; the host reads at most 4 `bits` entries and 40 manifest values; `author` is optional for the host, required by the packer;
  `esp_tested` is shown only in the ESP32 question.
- **DONE (2026-12-07):** every scenario has its proof (S1, S2, S5, S7, S8 app tests; S3, S4, S6 board), the open choices are D22.

- **2026-12-13, changed by T297 D14 (Alex: "once a bitstream or the app code is hashed, it is not needed again"):** a start no longer reads and hashes the patch's
  application (`hc_patch_prepare`, `host_core_txp.cc`). S7 changes: a patch damaged after it was registered is offered and started as it is; when the flash already
  holds that patch's pair (the stamp names the application's SHA-256 from the manifest) it boots from the flash, and when the pair has to be copied the staging checks
  the patch's application against that SHA-256 while it reads it (`legacy_stage`), so a damaged file is refused then. `test_txp_host` S7 asserts the start goes on.
