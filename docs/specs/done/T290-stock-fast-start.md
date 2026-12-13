# T290 — A stock firmware started from the host sees the C64 Ultimate keyboard board (#285)

**Status:** DONE (2026-12-11: every part merged, #293 and #300; board pass of D8 and D10 the same day). PROPOSED 2026-12-10, building on `exp-285-bling-delay`.
**Repo:** TRX64U-MultiCore — host gateware (`host/`, configuration speed, `BLING_LED` gate, boot ROM), host application
(`host/app/lib/`: the stock flash copy, the fast-start record, the ESP32 power cycle).
**Number:** T290 (registry: `TODO.md`).
**Origin:** issue #285 (Starlight); Alex 2026-12-10, translated: "build that, so 1, 2, 3, 4, and then we test it".
**Depends on:** T112/T115 (the legacy start of a stock `.cor` through a flash copy and IPROG, `host/app/lib/legacy.cc`).
**Milestone:** M2.

---

## §1 The problem

A tester starts Commodore 1.2.1 (or another stock firmware) from the host. Its LED Lighting page shows only "LED Strip (if
installed)" and the keyboard lighting stays off. Flashed natively, the same firmware shows the keyboard and starts the rainbow.

Measured on Alex's board, 2026-12-09/10 (boundary-scan SAMPLE of G18 `CIA_PWR_EN`, J16 `BLING_KEYB`, R16 `BLING_LED`; the
host's `BLING_KEYB` edge recorder; JPROGRAM at a set time after power-on):

| Stock gateware configured after power-on | Keyboard board detected |
|---|---|
| 1.075 s (JPROGRAM at 0.001 s) | yes |
| 1.576 s (JPROGRAM at 0.502 s) | yes |
| 2.142 s (JPROGRAM right after the first configuration) | no |
| any reload without a power-on (JPROGRAM, IPROG) | no |

- **P1 The announce is once per power-on.** The keyboard board sends one byte (0x4C) to J16 after power-on and never again until
  the next power-on (the menu's ESP32 power cycle counts: the rainbow came after it). Only the stock gateware sets
  `BLING_RX_FLAGS` bit 2 from it; the application only reads the bit and waits for it forever when it is 0.
- **P2 The host is too slow.** Today the stock firmware starts about 13.5 s after the host's configuration (host application,
  menu, staging, IPROG). The deadline lies between 1.576 s and 2.142 s after power-on.
- **P3 Both bitstreams load slowly.** Stock 1.2.1 and our host both load SPIx1 with the same COR0 (`0x02223FE5`); the stock
  configuration takes 1.07 s. The host bitstream is 1,604,761 bytes compressed. The flash is a W25Q128JV; only D0/D1 are in
  Gideon's XDC, so quad SPI is not available; dual output read (0x3B) uses the same two lines.
- **P4 The host takes the announce.** The host's `bling_io` sends WS2812 frames from its configuration on; in the first
  measurement the byte came 0.3 ms into that frame, so the host can trigger the one announce before any stock gateware runs.
- **P5 A start from the menu has no power-on.** The board announces only after a power-on, so a menu start needs one.

## §2 Scenarios — what proves it is solved

```gherkin
Scenario: S1 auto boot of a stock core detects the keyboard
  Given boot behaviour Auto (or Last) with a stock .cor (Commodore 1.2.1) as the core to start
  When  the board is powered on (switch or ESP32 power cycle)
  Then  the host shows "Starting" for 1.5 s, arms the one-shot record and triggers the ESP32 power cycle (D9)
  And   the stock firmware runs, the LED Lighting category lists the keyboard (not "LED Strip (if installed)"), the rainbow runs
  And   its gateware is configured at most 1.5 s after the power cycle's power-on (boundary-scan log)
```
Proof: board; REST read of the stock firmware's LED category after an ESP32 power cycle, the bscan timing log, Alex's eye once.

```gherkin
Scenario: S2 menu start of a stock core detects the keyboard
  Given the host menu, a stock .cor in the list
  When  the person starts it
  Then  the host arms a one-shot fast start and triggers the ESP32 power cycle; the stock firmware comes up with the keyboard
  And   the next power-on after it returns to what boot.cfg says (the one-shot is used up)
```
Proof: board, REST.

```gherkin
Scenario: S3 the menu stays reachable
  Given S1's configuration
  When  C= or fire on port 1 is held while "Starting" shows
  Then  the host menu comes up; no power cycle, no fast start
```
Proof: board (Alex holds the key once).

```gherkin
Scenario: S4 the host still boots and updates
  Given the host bitstream loaded with the faster configuration (dual SPI, higher CCLK)
  When  the board is powered on with direct=0, and a host update (.txu, .ue2) is run
  Then  the host menu comes up; the update writes and the board starts the new host
```
Proof: board.

```gherkin
Scenario: S5 a broken fast start never leaves a dead board
  Given a fast-start record or flash copy that is damaged, missing or for another bitstream
  When  the board is powered on
  Then  the host starts normally (menu or today's direct start); nothing is erased by the boot ROM
```
Proof: unit tests of the record parser and the header patch (negative controls allowed: flash persistence), one board start
with a record whose CRC is wrong.

```gherkin
Scenario: S6 the stock picture is right after a fast start
  Given S1 or S2
  Then  the stock firmware's picture has HDMI and its border in place (the CDCE clock bytes legacy_clocks() sets today)
```
Proof: Alex's photo.

```gherkin
Scenario: S7 our own cores are unaffected
  Given the host menu
  When  trx64u and another core with keyboard lighting start
  Then  their keyboard lighting works as before
```
Proof: board.

### D8 scenarios (boot behaviour Auto / Last / Menu, issue #294)

```gherkin
Scenario: S8 Auto starts the default entry with its auto config
  Given boot behaviour Auto and a default entry with the auto config "x"
  When  the board is powered on (D9: "Starting" 1.5 s, no key held)
  Then  the entry starts with config "x"
```
Proof: host unit test (start choice, `test_directboot`; config choice, `test_hostcore`), board.

```gherkin
Scenario: S9 Auto without an auto config starts plain
  Given boot behaviour Auto and a default entry with no auto config
  Then  it starts with no config; with no default entry the menu comes up with the note "No auto core is set"
```
Proof: host unit test.

```gherkin
Scenario: S10 Last starts the core started last, with its config
  Given boot behaviour Last, and the host recorded entry E with config "y" when E was started (menu, RETURN, RIGHT overlay, network)
  When  the board is powered on
  Then  E starts with config "y" (also when E has another auto config; also "no config" when that was chosen)
  And   Flash:/trx/boot.state is written at a start only when the record differs from what it holds; boot.cfg is not touched
```
Proof: host unit tests (`test_bootcfg` record round trip, `test_hostcore` record at a start and no write for an equal one), board.

```gherkin
Scenario: S11 Last or Auto starts a stock core through the one-shot record and the power cycle
  Given boot behaviour Auto or Last and the core to start is a stock core
  Then  the start is D7's (one-shot record, ESP32 power cycle), as S1
```
Proof: S1's board proof (the start sequence is the one the direct phase already ran); unit test of the choice.

```gherkin
Scenario: S12 Last with a core that is gone starts the menu
  Given boot behaviour Last and the recorded core is not an entry of the menu any more (or none was recorded yet)
  Then  the menu comes up with the note "Last core: none yet or no longer in the menu"; nothing starts
```
Proof: host unit test, menu simulator picture.

```gherkin
Scenario: S13 Menu brings up the boot menu
  Given boot behaviour Menu
  When  the board is powered on
  Then  D9 runs first ("Starting" only when a core starts: here the menu comes up at once), no countdown line, nothing starts by itself however long the menu waits
```
Proof: host unit test (`test_directboot`), menu simulator picture (no countdown line).

```gherkin
Scenario: S14 RETURN on a row with an auto config starts with it
  Given the boot menu, the row of an entry whose auto config is "x"
  When  RETURN is pressed on the row (or the network starts the entry)
  Then  the entry starts with config "x"; an entry without an auto config starts plain
```
Proof: host unit test (`test_hostcore`, the config an entry start takes), emulator.

```gherkin
Scenario: S15 RIGHT's overlay has "No config" for a plain start
  Given the configs overlay of an entry
  Then  its first row is "No config" (before: "Plain start"); RETURN on it starts the entry with no config, whatever its auto config is
```
Proof: host unit test (`test_cfgov`, `test_txp_host`), menu simulator picture.

```gherkin
Scenario: S16 an old boot.cfg is read
  Given a boot.cfg with direct=1 (and countdown, autostart_s), or direct=0, and no boot.state
  Then  it reads as Auto (direct=1) or Menu (direct=0); countdown and autostart_s are ignored; no boot.cfg at all or one with no direct= line reads as Auto (the old default)
```
Proof: host unit test (`test_bootcfg`).

```gherkin
Scenario: S17 a downgraded host still reads the file
  Given the new host wrote boot.cfg and boot.state
  Then  boot.cfg holds direct=1 for Auto and Last and direct=0 for Menu, and countdown=0; no autostart_s, boot= or last= line; boot.state holds boot= and the last= line (when one is recorded)
  And   a core application that rewrites boot.cfg (also one built before this change, which drops what it does not know) leaves boot.state, so Last and its record survive
```
Proof: host unit test (`test_bootcfg`).

```gherkin
Scenario: S18 F8 shows one row "Boot behaviour" and REST has one field
  Given the host settings page (F8)
  Then  one row "Boot behaviour" with the value Auto, Last or Menu replaces Direct boot, Autostart from menu and Autostart delay; RETURN or RIGHT cycles forward, LEFT back
  And   REST: `set.boot` cycles the value, `settings.boot` sets it by name (auto, last, menu) and reads it back; `set.direct`, `set.auto`, `set.secs_*`, `settings.direct/auto/secs` and the web page's countdown are gone; the bug report line is "Boot behaviour"
```
Proof: host unit tests (`test_hostapi`, `test_hostcore`, `test_report`), menu simulator pictures of the three values.

## §3 The decision

- **D1** (Alex 2026-12-10, point 2) The **boot ROM** does the fast start: it reads a fast-start record from a fixed flash place,
  samples C= and fire (as `menukeys_sample()`), copies the stock application from flash into DDR2, writes the handover page and
  the clock bytes the record holds, and issues IPROG to the flash copy. No hashing on the way: the record carries a CRC32, the
  FPGA checks the bitstream's own CRC. Any doubt = normal host start.
- **D2** (point 1) The **host bitstream loads faster**: dual SPI and a higher CCLK in `host/pins.xdc`.
- **D3** (Alex 2026-12-10: "Ja patch den Bitstream im Flash / DDR2 dann") The **flash copy** of a stock bitstream gets a
  patched header: dual SPI (BSPI, read opcode 0x3B), a higher CCLK (COR0), the CRC made right. The vendor file on the medium is
  not changed. Note: BSPI is written before RCRC (outside the CRC), COR0 after it (inside).
- **D4** (point 3) The host keeps **`BLING_LED` silent** from its configuration until the host application enables it.
- **D5** (point 4) A **menu start** of a stock core writes a one-shot record and triggers the ESP32 power cycle (as the stock
  firmware's "Power Cycle"); the boot ROM marks a one-shot record used by programming a byte (no erase).
- **D6** (Alex 2026-12-10: "Ja, darfst du selbst auslösen klaro") The session may trigger the ESP32 power cycle itself for the
  T290 board tests.
- **D7** (Alex 2026-12-10, translated: "When I boot, switch the board on or select a core, the loading of the core must recognize that it
  now needs the ESP32 power cycle ... start once more and then jump directly through the boot loader into this bitstream. And this
  concerns only Commodore cores. And it does not matter at all whether I have them on autoboot or not.") Every start of a stock core
  (`cfw_vendor`: a `.cfw`, or a `.cor` made from one), menu or direct, ends in the fast start with the keyboard detected: a direct start
  that finds no record arms the persistent record and triggers the ESP32 power cycle as the menu start does (no old-way start of a stock
  core any more); the power-ons after it are started by the boot ROM from the persistent record, without the host application. The
  persistent record stays (Alex 2026-12-10, translated: "I did not strike the fast boot"). Our own cores are not touched.
  The persistent part is superseded by D9.
- **D8** (Alex 2026-12-10, translated: "We extend the spec: boot behaviour (auto/last/menu). Auto: fast boot of the 'A' core. Last: the
  last booted core. Menu: start the boot menu.") The host gets one boot-behaviour setting with three values: **Auto** fast-boots the
  default core, **Last** the core started last, **Menu** brings up the boot menu. They replace Direct boot, Autostart from menu and
  its delay (Alex 2026-12-10, translated: "Autostart from menu can go then! There are only these 3 options").
  Tracked as issue #294 (Alex, 2026-12-10, milestone label 0.3.1): the F8 row "Boot Behaviour" with the three choices; Auto boots the
  core and the config set to Auto; Last needs a flag that records the last core; no timer-triggered boot from the menu.
  Alex, the same day (translated): "Also .. when a core has a config and it is marked 'auto', it is always started with the auto config,
  please." A core entry with a default ("auto") config starts with that config every time: Auto, Last and RETURN on its row in the boot
  menu. This replaces T198 D1/D8's "RETURN on the row stays a plain start"; RIGHT (the configs overlay) still picks another config.
- **D9** (Alex 2026-12-10, translated: "Now that we know we have to start the bitstream through the ESP32 power cycle, booting should
  be: read the boot.cfg settings, then the keyboard check and show 'starting' for 1.5 s, then start the core with fastboot or the
  menu." - "And slower is ok, today it is 8-11 seconds depending on the medium. For an auto boot to 1.2.1 ... so without the direct
  boot hack with the speed.") **Boot order:** every power-on runs the host application first: it reads `boot.cfg`, shows "Starting"
  for 1.5 s and checks the keys (C=, fire on port 1), then brings up the menu (Menu, or a key held) or starts the core (Auto, Last).
  A stock core starts through the one-shot record and the ESP32 power cycle (D5, D7); our own cores start as today, without a power
  cycle (D7: "this concerns only Commodore cores"). **The persistent record goes**: the boot ROM starts a core only from a one-shot.
- **D10** (Alex 2026-12-10, answer "A" to: "RETURN on a core starts it with its auto config, but the row only shows the 'C' box, not which config. A) the
  status line under the list names it for the selected entry, e.g. 'RETURN starts with: Charlie'; B) leave it, RIGHT shows the configs") The status line of the
  boot menu names the config RETURN starts the selected entry with. No auto config: the line stays as it was.

## §4 Deliberately out

- No change to Gideon's or Commodore's applications or to the files on the medium (Alex 2026-12-09).
- Quad SPI: D2/D3 of the flash are not in Gideon's XDC.
- Detection after a reload without a power-on: impossible (P1).

## §5 Building

Built on `exp-285-bling-delay` 2026-12-10, one commit per step. Nothing is run on the board; the unit tests below ran on the Mac.

### 5.1 Facts read from the code and the files (no comment quoted)
- **Header walk.** The stock 1.2.1 and Gideon recovery `.bit` files and our own compressed `c64_basic.bit` were walked with a script that follows the packets
  (type 1 / type 2, register, word count). CRC rule proven on all of them: CRC-32C (reflected 0x82F63B78) over every register write after `CMD RCRC`, each write as its
  32 data bits then its 5 register bits, LSB first; the register is reset by `CMD RCRC` and after each check word. Both check words of each file reproduce.
  Stock 1.2.1 header: `BSPI=0x0000000B` before `RCRC`, `COR0=0x02223FE5` after it (inside the CRC).
- **OSCFSEL** is COR0 bits 22:17. Measured on real bitstreams: 0x00 = CONFIGRATE 3, 0x11 = 16, 0x21 = 33 (the 33 value is in Gideon's recovery build and our T15 run 291
  bitstream). The host's `pins.xdc` said 16 (its old comment said 33): the host and the stock 1.2.1 both configured at 16 MHz x1. 12.8 Mbit / 16 MHz = 0.80 s, which with
  about 0.27 s of start-up work is the measured 1.07 s.
- **BSPI** 0x0000013B = opcode 0x3B, bus width bits 9:8 = 1 (x2). This value is from the register layout (opcode in 7:0, width in 9:8; x1 = 0x0B, so the pattern is
  confirmed on one end); the build's own header will show the value Vivado writes for SPIx2: check it (`python3 -I` header walk) before the board test.
- **Readers of the host header.** The boot ROM `flash_axss`, `cfw.cc scan_config`, `flashfw.cc axss_walk`, `tools/trx_pkg.py`, `cor_pack.py host_key_from_bit` walk the
  packets by header and count; none reads the BSPI value. The host bitstream's BSPI word change breaks none of them.
- **Flash map** (`flashfw.h`, `w25q_flash.cc`, `docs/c64u-flash-layout.md`): 0x000000-0x1DFFFF host bitstream slot (blank behind the image, enforced by `fw_write`),
  0x1E0000-0x21EFFF recovery slot, 0x21F000-0x21FFFF the guard record's sector, 0x220000-0x3FFFFF application slot, 0x400000-0xFE7FFF flash drive (FAT12), 0xFE8000-0xFFFFFF
  config pages (24 sectors, written by the stock firmware's config store: spoken for).
- **The flash gate** (`host/flash_gate.vhd`, instance with `g_low_limit => 0`, `g_wren_pass => true`) lets WREN, page program and status reads through at every
  address: the boot ROM can program the used word of a one-shot.

### 5.2 D2 host bitstream (item 1)
`host/pins.xdc`: `CONFIG_MODE SPIx2`, `BITSTREAM.CONFIG.SPI_BUSWIDTH 2`, `CONFIGRATE 33`. Why 33 and not more: the justification is in the XDC comment (master CCLK
tolerance, flash clock-to-output, half-period budget; only 33 fits the paper budget with the assumed tolerance, the tolerance is +-50 % per DS181, stated so in the XDC; x2 at 33 MHz has the same per-line rate as a x1 33 MHz build, which Gideon's recovery build is).
Host configuration time: 12.8 Mbit / (2 x 33 MHz) = 0.19 s of data against 0.80 s. `tools/host_pin.sh --update` run.

### 5.3 D4 BLING_LED silent (item 2)
`host/top.v`: `BLING_LED` follows `bl_led_gated = bl_app_en & bl_led_frame`. `bl_app_en` is set by a write of 0xB1 to IO window byte 0x9FF of the bling board
(`U2P_IO_BASE + 0x09FF`), any other value clears it, power-on 0. For the board test the JTAG register 0x100070 chose the source ([1:0] 0 = as the application enables,
1 = frames whatever the application says, 2 = high, 3 = bit 4) and 0x100071 cleared the edge recorder; both went in 5.13. The application (`blingled.cc`) enables it once the menu loop runs and before it
starts one of our own cores. A direct start of a stock firmware never reaches either, so the host stays silent through its whole direct path as well.

### 5.4 D3 patched flash copy (item 3)
`host/app/lib/bitpatch.cc`: dual SPI and OSCFSEL 0x21 patched in the RAM copy of a `.cfw` bitstream, CRC check words recomputed. Order in `legacy_stage`: read, SHA-256 check
against the manifest (a `.cor` only, and a `.cor` is not patched), then patch, then compare / write / stamp CRC all on the patched bytes. The patch refuses (leaves the bytes) when
the stream's own check words do not reproduce, when it has no sync, BSPI, COR0 or no check word after COR0, or is cut. The stamp prefix of a `.cfw` is now `cfw3|`, so an
old unpatched copy is written again. Real-data proof (by hand, results not stored in the repository): the stock 1.2.1 `.bit` and Gideon's recovery `.bit` patched with the
test binary's `--real` mode, then walked with the independent script: both check words right, 7 bytes and 2 bytes changed. Our own older compressed `c64_basic.bit` has no BSPI write
and is refused as designed.
The staged application is written as `/Flash/legacy/fullcore.app` (one run of clusters, `f_expand`, compared and written only when it differs): the staged image under the
address map, 128-byte padded, which the boot ROM copies to 0x30000 as it is.

### 5.5 D1/D5 record place and format (item 4)
Place: **0x21F800-0x21FFFF, the second half of the guard record's sector** (`FSR_ADDR`, `faststart_rec.h`). Evidence, from code: the guard record is the 16 bytes at 0x21F000
(`fw_write_record`, `record_read` in `bootrom.c`, `guard.cc`, `hostrecovery`); the readers read the first page only (`fw_read_record` reads page 0, the boot ROM reads 16 bytes,
the recovery program one page); nothing else in `host/`, `tools/`, `ci/` or `tests/` addresses 0x21F100-0x21FFFF. The sector today holds the 16-byte guard record and
the rest erased (0xFF), owned by the guard writer by convention only (its test asserts bytes 16 and 4095 are 0xFF after `fw_write_record` on a blank flash: still true).
**This is a decision, not a proof of "unused"**: the guard writer erases the whole sector and so deletes the record (the host application writes it again at the next start),
and the record writer erases the sector and writes the guard's first half back (power cut in that window: the guard record is missing, the boot ROM then starts the
application without the CRC check, as it does with no record; tested by `test_faststart_flash`). The alternatives and why not: the last sector of the bitstream slot
(0x1DF000: needs `FW_BIT_SLOT` and ten tests and tools to move, and the slot's blank check), the config sectors (the stock firmware's config store allocates pages
there), the application slot tail (an application update erases it), the flash drive (a file system).
Format and rules: `faststart_rec.h` (64-byte header, CRC-32 over header bytes 0-55 and the hand-over bytes, a `used` word outside the CRC, hand-over bytes at +64).
`fw_write_faststart` programs a blank place without an erase, does nothing when the record is equal, erases once otherwise; the first page (magic, CRC) is the last thing written.
The host writes a one-shot at every start of a stock firmware, menu or direct (D9; before that a direct start wrote a persistent record), and removes the record at every host start that
reaches the menu and at every start that is not a stock firmware. A large `.cor` (an own core, with its start file) never gets a record.

### 5.6 D1 boot ROM (item 5)
`host/bootrom/bootrom.c`: after the flash bitstream's stamp matches the running build (as the flash boot), no JTAG request, `fast_start()`: read the 64-byte header, check magic, version,
kind, used word, the ranges (the same rules as `faststart_check`), the CRC (streaming the hand-over bytes into the DDR2 page while it runs, the rest of the 4 KiB zeroed), look at the keys,
copy the application from the flash into DDR2 (`SPI_FLASH_DATA_32` loop), look at the keys again, ~~program the used word of a one-shot, set the "tried" marker and the boot magic, write
the clock synthesizer bytes (same register sequence as `legacy_clocks`) and wait 20 ms~~ (order superseded by 5.13: the failed form of the marker, the used word, the clock synthesizer
bytes (same register sequence as `legacy_clocks`, then 20 ms), the full marker and the boot magic), then IPROG to the bitstream copy through the ICAP loader registers. The I2C master is the
host's `app_i2c.v` (a command waits while the synthesizers are being programmed by `cdce_i2c.v`), so the boot ROM needs no wait of its own for them.
Fall back: a fast start whose bitstream copy does not configure falls back to this host (golden at 0); the boot ROM finds its marker at 0xFF40/0xFF44, clears it and the boot magic
(otherwise the magic would send the CPU into the firmware's application) and starts normally. ~~A marker that survives a power cycle by DRAM remanence costs one normal start.~~
Superseded by 5.13 (D9): such a marker is read as a failed fast start like any other, the host brings up the menu with the note "Fast start failed - menu".
Size: text+data 4148 -> 5552 bytes, bss 1056; 8192 BRAM minus the 1 KiB stack the linker asserts: 560 bytes of margin left (after the review fixes 5.10: text+data 5932, bss 1060, 176 bytes of margin, linker assert passed).

### 5.7 D5/D6 power cycle (item 6)
A menu start of a `.cfw` calls `legacy_fast_oneshot`: arm, `esp_power_cycle` (CMD_IDENTIFY then MACHINE_REBOOT, as the menu's own Power Cycle), no return. If the request cannot go out the one-shot is
cleared and the start goes on as before. REST: `POST /v1/powercycle` (same transport and token as the other `/v1` commands) answers 202 and runs `esp_power_cycle` in the UI task.

### 5.8 Not as the spec says, or open
- **C= at power-on.** The C64U keyboard board reports its keys over BLING_KEYB, and it only sends its announce (so, presumably, its key reports) about 1.5-2 s after power-on, after the boot ROM has
  decided. Fire on port 1 and an external C64 keyboard are read at once; C= on the C64U keyboard may not be seen by the fast start (S3 for C= is not guaranteed). The boot ROM looks twice,
  the second time as late as it can. Not measured.
- **Flash protection.** The F8 "Protect Flash from updates" setting (default off) is not applied by a fast start: the boot ROM does not write the status registers.
- **Time.** Estimate of power-on to stock configured, in the report of the build session. The biggest term is the application copy at 25 MHz SCK (`g_init_rate => 1` in `ultimate_sys.vhd`):
  50 MHz (`g_init_rate => 0`) would halve it; it is a gateware change of the flash port for every access and is not made here.
- **Stale files.** The record does not hash the files: a medium edited by another firmware (FTP) can leave the record pointing at changed data; the FPGA's own CRC catches a bad bitstream (fall back),
  nothing catches a bad application file.
- **Tests.** Run 2026-12-10: the RISC-V build and the test units (927 passed, 0 failed), pipeline run 48440268629 green (lint, apptests, Vivado of the host and of
  every core). Not run: the sims.

### 5.9 Coordinator QC (2026-12-10)
- **Converted stock `.cor` files were left out.** The build patched and armed only `.cfw` files (`!ci.from_cor`, `cfw_is_name`), but the boards' boot menus start
  Commodore 1.2.1 as a `.cor` (`commodore-121.cor`, the installer's backup; `update_1.2.1.cor`, converted). Now `cfw_vendor()` (`cfw.cc`) decides: every `.cfw`, and a
  large `.cor` whose manifest origin is foreign or backup (`CfwInfo.cor_origin`, set by `probe_large_cor`). Our own large cores keep their bytes and get no record.
- **The SHA check of a patched copy.** When the copy in RAM is already patched, the manifest's SHA-256 cannot match it: the stage now reads the file again (checked)
  instead of hashing the patched bytes and logging a false "differed from its SHA-256".
- **Remove before merge:** the `bl_test` mux and the edge recorder in `host/top.v` (measurement code, needed for the board test); keep `bl_led_gated`. Done in 5.13.

### 5.10 Review fixes
- **B1** `bootrom.c`: file-scope `fs_failed` is set when the marker is seen at the top of `main()`; `fast_start()` is skipped then, so a failed fast start cannot loop with a persistent record.
- **S1** `legacy.cc`: `fast_drop()` clears the record (`legacy_fast_clear`) once per stage before the first flash write (`write_file`, `stamp_remove`, `stamp_write`), so the record never outlives the files it names; nothing is erased when nothing is written. `bootrom.c`: the boot ROM reads the first 1 KiB of the bitstream copy and takes the normal start unless the sync word 0xAA995566 is in it (any byte offset). Not unit-tested (`legacy.cc` needs the board image).
- **S2** `bootrom.c` `flash_mark_used`: reads the used word back; not 0 (write-protected flash) = normal start, no IPROG.
- **S3** `bootrom.c`: bounded waits (I2C busy about 20 ms each, flash status poll 100 ms); a timeout is the normal start. ~~The clock bytes are now written before the marker and the boot magic are set, so a timeout there leaves nothing behind.~~ Order superseded by 5.13 (the clock bytes after the failed marker and the used word).
- **S4** `legacy.cc` `legacy_stamp_text`: a vendor `.cor` stamps `cor3|`, an own `.cor` keeps `cor2|`; `test_stamp.cc` checks both and `run.sh` links the units the extracted function now needs.
- **S5** `legacy_fast_oneshot`: waits 5 s for the power cut, then clears the record and returns false (the old jump path runs).
- **S6** `host_core.cc`: the start file is written before the one-shot (once; the later call is skipped).
- **S7** `bootrom.c` `keys_held`: `ITU_BUTTON_REG & ITU_BUTTON2` (the register the normal path reads for "Lock") counts as held.
- **N1** `prep_bit`: `bit_patched` is set only for a vendor firmware.
- **N2** `legacy_stage`: no RTC time in the hand-over page of a vendor firmware.
- **N3** left as is (see 5.8 "Remove before merge").
- **N4** `host/pins.xdc`: comment states +-50 % (DS181) and the per-line argument; CONFIGRATE unchanged.
- **test_hostcore** (coordinator): the stubbed `legacy_stage` now fills `plan.info` as `cfw_probe` does (`from_cor` for a non-`.cfw` path, `cor_origin` from `stub_cor_origin`), so a large own `.cor` leaves no record again; new case: a `.cor` with origin backup arms a persistent record like a `.cfw`. 927 passed, 0 failed.

### 5.11 Board test (2026-12-10 night)
Run 48440268629: `null_full.bit` at 0, `hostapp.app` (`0.3.0-dev+3984cdff`) at 0x220000, guard sector 0x21F000 erased; host 4536A893. Timing: boundary-scan
SAMPLE of G18 (`CIA_PWR_EN` output enable = a design is configured) and R16 (`BLING_LED`), from the ESP32 power cycle (`POST /v1/powercycle`) or a JPROGRAM.
"R16 changes" = level changes of `BLING_LED` in the follow window; 0 = the stock application waits for the keyboard board (P1).

- **Header** of the host bitstream as Vivado wrote it: BSPI 0x0000013B, COR0 0x02423FE5 (OSCFSEL 0x21). `bitpatch.cc` writes the same values into the stock copy.
- **S4, the boot part: PASS.** Host configured 0.199-0.201 s after power-on (the old host: about 0.8 s); the menu comes up, REST answers. Not run: an update
  (.txu, .ue2) from this host.
- **S2: PASS, 2 runs.** Menu start of Commodore 1.2.1 (`commodore-121.cor`, origin backup): stage, one-shot record, ESP32 power cycle. Host 0.199 s, IPROG
  0.891 s, stock configured 1.154 s after power-on (both runs); R16 62 and 72 changes in 15 s. The record after the start: kind 2, used word 0 (programmed by
  the boot ROM). The next power-on: host only (0.199 s), the menu.
- **Negative control:** direct start with no record (direct=1, first power-on): the old start, stock configured 11.757 s after power-on, R16 0 changes.
- **Persistent record:** written by the direct start (kind 1, used word FFFFFFFF). JPROGRAM: host 0.198 s, IPROG 0.890 s, stock 1.156 s after the JPROGRAM.
  Without a power-on the keyboard board cannot be detected (P1).
- **S5: PASS.** The persistent record with one CRC bit flipped (0x21F83C): the boot ROM console shows no "Fast start", the host boots from flash ("Running") and
  does the direct start. The boot ROM sends only 0x03, 0x06, 0x02, 0x05 and 0xFF to the flash (`bootrom.c`, every `SPI_FLASH_DATA =` line): no erase.
- **S7: PASS.** `trx64u.cor` (large core, its own copy of the host top, no gate): R16 891 changes in 10 s. atari800 (DFX, packed for host 4536A893 with
  `tools/dev.sh cor`): R16 952 changes in 10 s, the gate stays open under the core application. The DFX `.cor` files on the card are refused ("routed against host
  388C3B62"), as after every host change.
- **S1, S3, S6: open.** They need a person at the board: a power-on while the stock runs (the host can only cycle the power while its menu is up), fire or C= held
  at power-on, the picture.

- **S2 by Alex (2026-12-10 morning):** "starting from the boot menu - perfect!" (translated).
- **S3, fire on port 1 (Alex, 2026-12-10 morning):** with a persistent record in flash (old direct boot), fire held at power-on gave the host menu ("Port 1 works", translated); the menu removed the record. C= at the boot ROM was not tried (D9 moves the key check into the host application).

Found on the board:
- **The marker outlives the stock.** After a fast start the marker stays in DDR2 while the stock runs. A reload without a power-on (JPROGRAM, a reconfiguration
  by the stock) is taken as a failed fast start: console "Fast start failed", the normal start once (with direct=1: the old start). Seen 4 times. The keyboard board
  cannot be detected after such a reload anyway (P1). `openFPGALoader --dump-flash` reloads the FPGA at its end, so a dump is followed by a fast start.
- **`/v1/info` is no proof.** The stock answers "C64 Ultimate" with and without the keyboard board detected.
- **The first power-on of a direct start.** The direct start writes the persistent record and then jumps the old way (late, no keyboard); only the next power-on is
  fast. The menu clears the record, so after every visit to the menu the first power-on is again without the keyboard. Decided: D7 (the direct start cycles the
  power as the menu start does; the persistent record stays).
- **T284.** The large cores' copies of the host top (`cores/*/mono/host/top.v`) have no gate. A large core built from `host/top.v` keeps `BLING_LED` silent until its
  application writes 0xB1 to `U2P_IO_BASE + 0x9FF`; no core application does that today.

### 5.12 D9 step 1 (host application)
Built (host application only; no gateware, `host/bootrom/` unchanged):
- `host_core.cc` `hc_start_sequence`: a stock core (`cfw_vendor`) started by the direct boot goes the menu's way: start file, `legacy_fast_oneshot` (one-shot record + ESP32 power cycle), and
  only when that returns the old jump. The host writes no persistent record any more (`legacy_fast_arm` is called with `FSR_ONESHOT` only). Own cores start as before.
- `hostui.cc` `direct_phase`: with a core to start the key window is 1.5 s from the moment the start line is up (`DIRECT_KEY_WINDOW_MS`, the start file's window line follows it);
  with nothing to start it stays 0.5 s from the start of the decision (`DIRECT_MENU_KEYS_MS`, as before: a late C= still stops the countdown). `bling_led_enable()` is called before it
  (the flag `bling_on` is set, the menu's later enable is skipped).
- Loop guard (`legacy_fast_failed`, `directboot.cc` rule `DB_FASTFAIL`, note "Fast start failed - menu", the only new text): at the start of `direct_phase` the host looks for a failed fast
  start of this boot, (a) an unused one-shot record is still in the flash (`faststart_oneshot_pending`: magic, kind, used word not 0 as the boot ROM reads it; the CRC and ranges are not checked, a record the boot ROM
  refused is still there), or (b) the boot ROM's DDR2 marker `FS_MARK0 == 0 && FS_MARK1 == ~0x54535446` (the bitstream did not come up, the FPGA fell back to the host); the marker is cleared
  by the read. Then no start: the menu with the note, no countdown, a STARTLOG line, and the record is cleared by `legacy_fast_clear` at the end of `direct_phase` as before. A menu start is a
  person's action and has no guard.
- DDR2 0xFF40-0xFF47: read from the code, grep over `host`, `tools`, `ci`, `cores/common`, `coreapp` finds only `bootrom.c` (and its generated image) using them, no address computed from a base; the application's blocks in that area are the guard blocks at
  0xFF60-0xFFFF (`guard.h`). A reload of the FPGA without a power-off (JPROGRAM, a flash dump) is read as a failed fast start once (5.11): one menu start, then clean.
- Units: `test_directboot` (rule and text), `test_faststart` (`faststart_oneshot_pending`), `test_hostcore` (direct start of a `.cfw` and of a `.cor` with origin backup: one-shot + power cycle, no persistent arm).

Not built yet:
- D8's setting (Auto / Last / Menu replacing Direct boot and Autostart from menu with its delay): `boot.cfg` `direct=` and the menu countdown stay as they are.
- ~~The boot ROM still accepts a persistent record~~: built in 5.13 (a persistent record is refused; one left by an older host is cleared at the next visit of `direct_phase`).
- The measurement code (`startrec`, the key-sample counters) stays.
- ~~**Loop not covered (review B1)**~~: fixed in 5.13 (the failed form of the marker first, then the used word, then the clocks). It was: the boot ROM marked a one-shot used before it
  wrote the clocks, so an I2C failure left a used record and no marker; the host could not see it and a direct boot would arm and cycle again. Not seen on the board.
- A start of `hostui.cc` that skips `direct_phase` (the recovery start) leaves the marker word; a later reload without a power-off reads as a failed fast start once.

### 5.13 Gateware run (D9 boot ROM, measurement code out)
Alex 2026-12-10 (translated): "Just do a gateware run." Host gateware and boot ROM only; the host application changes only in comments and one console line (review fixes below).
- **D9 in the boot ROM** (`bootrom.c` `fast_start`): the record is taken only when its kind is `FSR_ONESHOT` and its used word is 0xFFFFFFFF. A persistent record is a doubt
  like any other: the normal start, and `direct_phase` clears it. The other checks (magic, version, ranges, CRC, keys, sync word) are unchanged.
- **Loop closed (5.12, review B1).** New order after the second key look (review of 2026-12-10: a used word that did not program left the stock clock bytes in both
  synthesizers, so the host came up on wrong clocks): the failed form of the marker (`FS_MARK1` = ~"FTST", `FS_MARK0` = 0, the form `main()` leaves after a fall-back and
  `legacy_fast_failed` reads), the used word, the clock bytes (when the record has them), then the full marker (`FS_MARK0` = "FTST"), the boot magic, IPROG. Every exit
  before the failed marker leaves an unused one-shot, every exit after it leaves the failed marker. In the binary (`objdump -d`, `main` with `fast_start` inlined) the
  stores to 0xFF44 and 0xFF40 (0x80000DB4, 0x80000DB8) come before the first byte to the flash (WREN 0x06 at 0x80000DD0), and the first I2C write of the clock bytes
  (0x80001080, CDCE open) comes after the used word's read-back (0x80000EA0). What the host application sees after each exit:

  | Exit of `fast_start` | Written so far | The host (`direct_phase`) |
  |---|---|---|
  | no record, wrong magic, a persistent record, a used one-shot (0) | nothing | no failure: the normal decision; a persistent record is cleared |
  | one-shot with another version or a torn used word (not 0, not all ones) | nothing | unused one-shot: menu with the note, record cleared |
  | ranges, CRC, C= or fire (both looks), no sync word in the copy | at most DDR2 (the hand-over page from the CRC on, the application after the sync word) | unused one-shot: menu with the note, record cleared |
  | the used word does not program (status poll 100 ms, read-back not 0) | DDR2, the failed form of the marker, the used word maybe in part | marker (and an unused one-shot when the word is not 0): menu with the note, record cleared; synthesizers untouched |
  | an I2C timeout while writing the clock bytes | DDR2, the failed form of the marker, the used word programmed (0), the synthesizers in part | marker: menu with the note, record cleared; the synthesizers keep part of the stock bytes |
  | IPROG, the copy does not configure, the FPGA falls back to the host | all of the above, the full marker, the boot magic | `main()` turns the marker into the failed form: menu with the note, record cleared |

  A write-protected flash keeps the one-shot armed and `legacy_fast_clear` cannot remove it: every power-on then ends in the menu with the note, never in a second power cycle.
  Not changed: an I2C timeout leaves the synthesizers with part of the stock bytes for the host's own start (as before, 5.10 S3); a used word that does not program no longer does.
- **Measurement code out** (`host/top.v`): the `BLING_LED` source mux and its JTAG register 0x100070 (`bl_test`); the `BLING_KEYB` edge recorder (`bk_mem` 1K x 32, one RAMB36 in
  the synthesis log of `bit-host-4536a893eaae755a`; read at 0x300000-0x3003FF, its count at register 11 = 0x10000B, its clear at 0x100071) with `bk_time`, `bk_count`,
  `bk_rdata` and `dbg_is_edge`. `BLING_LED` = `bl_led_gated` (D4 kept); the two-stage `BLING_KEYB` synchronizer of `bling_keyboard` stays (`bk_s[1]` as before). 0x100070,
  0x100071, 0x10000B and 0x300000 read 0 and take no write now. Users found (`git grep` over the tree, the private overlay): `tools/bling_uart.py` reads 0x300000 and register
  11; it stays for the large cores, whose copies of the host top (`cores/<id>/mono`) still have the recorder, and its docstring says so. Nothing else addresses them.
- **Boot ROM image:** `tools/build_bootrom.sh`'s `make` in the pipeline's build image (`ghcr.io/jondalar/trx64u-build@sha256:706a976b…`) on the builder; the same image
  rebuilt the packages of `ce7847ae9` byte for byte first. text+data 5,932 bytes, bss 1,060 (`__bss_end` 0x80001B50); the linker's limit is 0x80001C00 (8 KiB less the 1 KiB
  stack): 176 bytes left (188 with the order before the review of 2026-12-10). Both packages (`host/bootrom_pkg.vhd`, the bench's `bootrom_noguard_pkg.vhd`) regenerated
  (sha256 `58bba7ff…`, `8f11e77c…`), `tools/host_pin.sh --update` run. `host/bootrom/Makefile` now names `../app/lib/faststart_rec.h` as a prerequisite of both objects.
- **Checked** (2026-12-10, review fixes, on a full-history clone of `38791b99d` on the builder): `ci/lint.sh` in the sim image, every leg rc 0: tree `=== lint done in 6m05s`
  (its one `FAIL slots` line is the selftest's late fetch, followed by `ok   cpc slot model`), sdk `=== lint done in 0m18s`, host `ok   boot ROM package not older than its
  source (T265 P5)`, core:c64ref `ok   layer-2 contract`. yosys `read_verilog -sv -noautowire host/top.v`, with and without `-DNO_JTAG_DBG`: rc 0, no implicit net, the 10
  warnings of before (tri-state, MMCM parameters). `tools/check_bootrom_fresh.sh`: rc 0 (source and both packages last changed in `38791b99d`). `tools/host_pin.sh --check`:
  `host pin: the host is unchanged (293 files)`. `tests/hostapp/run_faststart.sh`: `47 checks, 0 failed`, `2398 checks, 0 failed`. Not compiled: `legacy.cc` (no Mac-side
  unit builds it; the RISC-V build is the coordinator's).
  The bench `flash_boot` (tier 2, GHDL) has no fast-start case; not run. Gap (CI scripts not changed): `check_bootrom_fresh.sh` watches `host/bootrom`, not
  `host/app/lib/faststart_rec.h`, which `bootrom.c` includes; a change of that header alone is not caught by the check, only by the Makefile's rebuild.
- **Review fixes (2026-12-10)** besides the order above: `faststart_rec.h` no longer says the host re-creates the record at every start (no code does: the guard writer's
  erase removes it, the next start of a stock firmware writes a new one-shot); the register-map comment of `host/top.v` says what the code answers (register groups 0-6 of
  bits 7:4, register 13 {0, frames the MAC sent}, 14 {0, PHY carrier edges}, the console ring at 0x200000-0x2FFFFF), comment only; `legacy_fast_failed` prints "the record
  could not be read" when there is no flash or `fw_read_faststart` fails (the record then counts as no unused one-shot, as before; no other change).
- **Expected cost** (estimate from the removed logic: two counters of 31 and 32 bits, the recorder's read path in the JTAG read mux, register 11, the 5-bit source register
  and its mux): host about -80 to -130 LUT, about -70 FF, one RAMB36 less. The baseline is run 48440268629: `host.utilization_pb_l1_opt.rpt: | Slice LUTs* | ... | 14047 |
  ... | 19400 | 72.41 |`, `RAMB36/FIFO*` 21 in `pb_l1`, `host.utilization.rpt` 20,110 LUT and 46 RAMB36. Measured in run 48517123826 (`7bda6b905`, host
  entry `host-ff29cc7413d32634`): `host.utilization_pb_l1_opt.rpt: | Slice LUTs* | 11220 | 2778 | ... | 13998 | ... | 19400 | 72.15 |`, `RAMB36/FIFO*` 20
  in `pb_l1`; `host.utilization.rpt: | Slice LUTs | 20047 | ... | 32600 | 61.49 |`, `RAMB36/FIFO* | 45`. So -49 LUT in `pb_l1`, -63 in all, one RAMB36 less:
  below the estimate (the recorder's read path was smaller than assumed).

### 5.14 Board (2026-12-10, D9 on the board)

- Flashed with `flash_t290.sh` (bitstream at 0, application at 0x220000, guard sector 0x21F000 erased, the recovery slot part of the block
  0x210000 unchanged), rc 0: the full host bitstream `core-null-d3a289501794d5c1/null_full.bit` and `hostapp.app` of run 48517123826
  (`7bda6b905`). The record half of the guard sector was blank before (`ffff…` at 0x21F800).
- Alex tested it on the board: "Klappt" (it works), then "Ab nach integration damit" (off to integration with it). Asked later which
  scenarios, Alex (translated): "I did S1 already, S3 too." **S1 pass** (auto boot of 1.2.1 with the keyboard lit, Alex's run on this
  build) and **S3 pass** (key held while "Starting" shows: the menu), both board 2026-12-10 by Alex. **S6 pass** (Alex, asked whether
  1.2.1's picture after the fast start looked normal - HDMI steady, border in place: "Ich finde ja", I think so). His photo of the same
  session shows the host menu of the flashed build: "app 0.3.0-dev+7bda6b90", "host 0.3.0-dev+7bda6b90 / FF29CC74" (the host entry
  `host-ff29cc7413d32634` of run 48517123826). D8 (Auto/Last/Menu) is not built; S1 ran with today's direct boot.

### 5.15 D8 built (boot behaviour Auto / Last / Menu, issue #294)

Branch `t290-d8-boot-behaviour`. Host application and the SDK's `bootcfg` only (no gateware, no boot ROM).
- **boot.cfg** (`coreapp/src/bootcfg.cc`): `boot=auto|last|menu` and `last=<path>|<config>` are new; `direct=` (1 for auto and last, 0 for menu) and `countdown=0` are still written for a host that reads the file after a downgrade; `autostart_s` is gone. A file with no `boot=` line reads from `direct=` (1 auto, 0 menu); one with neither line reads Auto (the old default of a missing `direct=`, not "otherwise menu"); `countdown=` and `autostart_s=` are ignored. `bootcfg_set_last` records only the path of an entry of the menu and says whether the record changed; `bootcfg_last_index` finds the entry (-1 = none or gone).
- **Start choice** (`directboot.cc`, `host_core_txp.cc` `hc_boot_target`): `DirectIn` carries `boot` and `target` (Auto: the default entry, Last: the recorded entry). Menu = `DB_OFF`; Last with no core = new `DB_NOLAST` ("Last core: none yet or no longer in the menu"). The config comes from `hc_boot_target`: Auto the entry's auto config, Last the recorded one (`No config` stays none even when the entry has an auto config); a patch that is gone or no longer fits is dropped as before (`hc_entry_config_resolve`). `directboot_stops_countdown` is gone. `startrec_cfg` and the start log name the behaviour ("boot Auto").
- **Last record** (`host_core.cc` `hc_start_sequence`): `hc_last_record` runs after the staging has succeeded and before the one-shot or the jump (a start that fails in the staging records nothing), and writes boot.cfg only when `bootcfg_set_last` says the record changed. The menu picture's key (`snap_text`) is made without the `last=` line, so a start does not invalidate it.
- **RETURN and the network** (`host_core_ui.cc`): RETURN on a row and `web.start` without a named config start the entry with `hc_entry_start_config` (its auto config); the RIGHT list's first row is "No config" (was "Plain start") and starts plain.
- **F8 / REST / report**: one row `Boot behaviour` (`SK_BOOT`, values Auto / Last / Menu, RETURN/RIGHT forward, LEFT back); the kinds `SK_DIRECT`, `SK_AUTO`, `SK_SECS` and the items `settings.direct/auto/secs`, `set.direct/auto/secs_*` are replaced by `settings.boot` / `set.boot` (a `set` takes `auto`, `last`, `menu`); the report line is `Boot behaviour`; the web status JSON has `"boot"` instead of `"countdown"`; `/v1/countdown`, `WEB_COUNTDOWN`, `web.countdown` and the page's countdown form are removed.
- **Countdown**: nothing starts from the menu; the countdown code is removed (5.16).
- **Installer** (`update_trx.cc`): writes `boot=auto`, `countdown=0`, `direct=1`.
- **Manual**: chapters 00, 02, 03, 04 (4.6 and 4.7 rewritten, 4.11), 06, 07, 08 (8.2 new, 8.3 gone, 8.9), 10, 13, 15, 16. The pictures `img/host-settings.png` and `img/host-settings-autostart.png` still show the old rows (figure 8-2 is removed from the text, not the file): to be shot again in the emulator.

Scenario evidence (Mac side, `nice -n 15`, one run each; `tests/hostapp/run.sh` not run as a whole):

| Scenario | Evidence |
|---|---|
| S8, S9 | `test_directboot` "directboot: ok" (decision), `test_hostcore` "933 passed, 0 failed" (`hc_boot_target`: auto config, plain, none) |
| S10 | `test_bootcfg` "all ok" (record, round trip), `test_hostcore` (record written once, not again, not for a non-entry, not after a failed staging; "No config" beats the auto config) |
| S11 | the start sequence is the one S1 ran on the board (a `.cfw` or vendor `.cor` goes through `legacy_fast_oneshot` for the menu and the power-on start alike, 5.12); needs coordinator: emulator or board for Last on a stock core |
| S12 | `test_directboot` (`DB_NOLAST`), `test_bootcfg` (record of a removed core: -1), `test_hostcore`; the note picture needs the emulator (the note is set in `direct_phase`, which the menu simulator does not run) |
| S13 | `test_directboot` (boot=menu), render bench "D8 ...: label 0 bar 0" for every behaviour; picture `/private/tmp/claude-501/-Users-alex-Development-TRX64U-MultiCore/0ca06245-af10-4231-a6a6-09d268feb49b/scratchpad/t290d8/bootmenu.png` (no countdown line) |
| S14 | `test_hostcore` (`hc_entry_start_config` gives the auto config), render bench (`g_started_cfg == "Games"` for RETURN, "Demo collection" for the list's pick, patch for a patch default); RETURN through the real key path: needs coordinator: emulator |
| S15 | `test_txp_host`, `test_cfgov` (row 0 "No config"), render bench (RETURN on it starts plain); picture `.../t290d8/overlay.png` |
| S16 | `test_bootcfg` (direct=1 auto, direct=0 menu, no line auto, boot= wins in either order, countdown/autostart_s ignored); render bench (old file opens as Menu / Auto) |
| S17 | `test_bootcfg` (the three behaviours: boot=, direct=, `countdown=0`, no `autostart_s`; `last=` round trip), `test_libguard` (the core application's rewrite keeps `boot=` and `last=`) |
| S18 | `test_hostapi` (2054 checks: `settings.boot` set / refuse / activate; the old fields are gone), `test_hostcore` (cycle both ways, save at once), `test_report` ("Boot behaviour: Last"), `test_webui`, `test_webnet`; render bench "2686 checks, 0 failed" (F8 row and saves); pictures `.../t290d8/f8_auto.png`, `f8_last.png`, `f8_menu.png` |

Not run: the RISC-V build, `tests/hostapp/emu_*` (`emu_t135_direct.sh` S6 and S7 are rewritten for the new behaviour but not run; `emu_t271_auto.sh` still describes a countdown start and RETURN-plain and needs a rework; the steps `settings-direct-toggled` and `settings-direct-back` of `emu/parity.walk` press the old row), the sims.

### 5.16 D8: the countdown removed, emulator scripts, pictures

Branch `t290-d8-boot-behaviour`. D8 has no timer-triggered start from the menu, so the code the first agent left for the render bench is gone.
- **Removed (host/app/lib)**: `hc_countdown_tick`, `hc_countdown_stop`, `hc_countdown_give_up`, `hc_cd_running`, `hc_cd_dead`, `hc_cd_left_ms`, `hc_cd_set`, the `HCC_*` bits and their state (`host_core.cc/.h`); `HcCountdownTexts` / `hc_countdown_texts` and the `countdown|...` line of the menu dump (`host_core_rows.*`, golden `hostrows.txt`); the text `countdown` of the model and of the UI state JSON (`host_core_model.cc`, `hostdomain.cc`, `hostmodel.h`); `hostui.cc`: the countdown box, label and bar, `cd_update`, `menu_rows_sync` (the menu always has its full row count, `mrows_cd` is gone), the countdown term in the menu picture's settle signature and eligibility, the loop's tick, `countdown_top` of the geometry dump and the bench hooks `hostui_test_cd_tick/cd_vis/countdown/cd_state/cd_running`. The ask over the API and every key no longer call a stop. Net 111 insertions, 346 deletions in 23 files.
- **Kept**: `coreapp/src/bootcfg.*` reads no `countdown=` and writes `countdown=0` as 5.15 says (nothing in it served the countdown); the restart countdowns of the update and restore pages are another thing and stay.
- **Tests**: `test_hostcore` (the three idle-state checks are gone: 930 passed, 0 failed), `test_menusnap` (all passed), `test_cfgov` (55 checks, 0 failed), render bench (2678 checks, 0 failed; the D8 block now asserts that the menu page has no `countdown` line in every behaviour, and the settle test no longer has a countdown state). Old `countdown=` lines stay only in the tests that read an older boot.cfg on purpose (`test_bootcfg`, `test_report`, `test_libguard`, the core application's render bench, `render.cc` S16).
- **Emulator scripts (not run, no emulator here)**:
  - `emu_t271_auto.sh`: reworked to four runs. Run 2 (nothing pressed): Auto starts the firmware with its auto config. Run 3 (C= held for the menu, RETURN on the row): starts with the auto config too. Run 4 (C= held, RIGHT, first row "No config", RETURN): plain. Three PASS lines. Risk to look at: the start of a fake firmware by Auto goes through the fast-start path; if the emulator ends it differently from the old countdown start, the run 2 end condition needs the halt text of that path.
  - `emu/parity.walk`: the steps `settings-direct-toggled/-back` are `settings-boot-last`, `settings-boot-menu`, `settings-boot-auto` (twelve UP clamp on the first row, then RETURN three times); header comment fixed. The walk compares against an old host ELF (229b60be8): its settings rows and report differ from now on by design (Direct boot vs Boot behaviour), so the old side must be an ELF built from the integration tip.
  - `emu_t135_direct.sh` S6/S7: read against the code, no change needed (decision text, `boot=menu` / `direct=0` read back, row order Boot behaviour first). `emu/uihost.py`: the `/v1/countdown` form must now answer 404. `emu/cfg_web.py`, `emu/parity_walk.py`, `emu_host.sh`: comments only.
  - The coordinator runs: `emu_t271_auto.sh`, `emu_t135_direct.sh` (S6, S7), `emu/uihost.py`, `emu/parity_walk.py` with a tip ELF as `--old`.
- **Manual pictures** (the coordinator shoots them in the emulator; none drawn by hand): `img/host-settings.png` (row "Direct boot on", help text of the old row; the caption in 08 and 10 says "ten rows"), `img/host-compact-576-settings.png` (same). Every boot menu picture still shows the old subtitle "Pick a core. The auto entry starts when the countdown ends." and the footer "any key stops the countdown": `img/host-boot-menu.png`, `img/first-start-boot-menu.png`, `img/host-menu-empty.png`, `img/host-compact-480-menu.png`, `img/host-compact-800-menu.png`. `img/host-edit-menu.png` shows "Countdown and direct boot: F8." in its subtitle (now "Boot behaviour: F8."). `img/host-settings-autostart.png` is removed: nothing referenced it.

### 5.17 D8: review fixes (boot.state, notes, walk, manual)

Branch `t290-d8-boot-behaviour`. Findings of the review, all in the branch; nothing pushed.
- **boot.state** (design fix): a core application built before this change rewrites boot.cfg through its own `BootCfg` (`libguard.cc` `LibGuard::write`) and drops `boot=` and `last=`; the pinned trx64u/trx64uk `.cor` applications are such applications, so Last would have fallen back to Auto. `boot=` and `last=` moved out of boot.cfg into `/Flash/trx/boot.state` (the folder of `host.cfg`, `txp.cfg`, `ui.token`), written only by the host, only when its text differs from what was last read or written, through `hostfs_save` (it reads the file back; the host's file code has no atomic rename). Format, text, two lines: `boot=auto|last|menu`, and `last=<path>|<config>` once a core was started. boot.cfg keeps `direct=` (1 Auto and Last, 0 Menu) and `countdown=0`, and `bootcfg_parse` reads no `boot=` or `last=` any more. With no boot.state (first start after the update, downgrade and upgrade) `direct=` decides and boot.state is written at the next change; a boot.state that contradicts `direct=` (menu against not menu: an older host changed the row) loses, its `last=` is kept (`bootstate_apply`). A start now writes boot.state only (`hc_last_record`); a change of the behaviour writes boot.cfg (`direct=`) and boot.state. `HcPlatform` has two optional hooks `state_load` and `state_save`. The installer writes `direct=1` and no `boot=`. Bug report and picture key: the report's settings text carries the two boot.state lines; the picture key covers boot.cfg and `boot=` (not `last=`).
- **Notes**: `DB_NOCFG` shows "boot.cfg could not be read - menu" (`directboot_has_note`, no late start); under Last the notes of the file rules read "Last core: ..." (`directboot_text(r, boot)`).
- **Recorded config**: a rename or delete of a config is followed by the config Last starts with (`hc_last_follow`, called from `follow_default`); "Boot safe graphics mode" records the core with its auto config.
- **Scripts**: `emu_t271_auto.sh` leftover of the old three runs deleted; `emu_t135_direct.sh` patches `direct=` (no `boot=` line any more) and reads back `direct=0`; `parity.walk` `settings-ftp-toggled` takes five `key down` (the emulator ELF is the board build, `HOSTAPP_FLASH_LOCK` 0: rows Boot behaviour, Picture, Analogue out, A/V colour, WiFi, FTP; the Protect row exists in the render bench and the menu simulator only).
- **Manual**: 4.6.2 and 7.3.5 (a power-on start asks nothing, a web start asks as RETURN does), 4.7.2 (note of rule 1, "Last core:"), 4.8.3, 8.1.6, 8.2.3, 8.9 (new 8.9.6), 2.4.6, 10 (report); README step 6 and 7.
- **Tests** (Mac, `nice -n 15`, one run each): `test_bootcfg` "all ok" (state round trip, a state against `direct=`, a core application's rewrite), `test_directboot` "directboot: ok" (NOCFG text and note, Last wording), `test_hostcore` "943 passed, 0 failed" (boot.state written only on change, a failed state save, an old core application's rewrite, no state, safe start, follow), `test_cfgov` "57 checks, 0 failed", `test_libguard` "146 checks, 0 failed", `test_startfile` "147 checks, 0 failed", render bench "2678 checks, 0 failed". Not run: all emulator scripts, the RISC-V build.
- **Not done (Alex, 2026-12-10):** the cleaner fix - the core application's crash counter `lib_attempt` (T104.1 5.5) in a file of its own, so
  that no core application rewrites `/Flash/boot.cfg` - was proposed; Alex (translated): "Let us leave it for now." `boot.state` covers the
  boot behaviour and Last against such rewrites meanwhile.

### 5.18 D8: emulator runs and manual pictures (2026-12-10)

Image: the `host` and `emu-host` artifacts of pipeline run 48568054999 (`hostapp_emu.elf`, version `0.3.0-dev+dc0a3fb6`); core application `coreapp.bin` of the `shared-app` artifact; `vc20.cor`, `amiga.cor`, `amiga1200.cor` of the `deliver-*` artifacts. Kit made with `ci/emu_kit.sh` (fresh `flash.bin`). Emulator: `~/Development/u64-emulator/target/release/ue2emu` (checkout of 2026-12-07). Old side of the walk: the `host` artifact of integration's newest green pipeline run 48528344237.
- **Emulator build vs scripts (found, fixed in this commit set):** this ue2emu puts `/flash` at 0x400000 (`--board c64u` is a type-2 FPGA, `c64roms.rs locate_flash_disk`); `emu_t135_direct.sh`, `emu_host.sh`, `emu_t254_fwname.sh` read the FAT at 0x580000, so `prep` could never find `boot.cfg` ("FAIL prep: boot.cfg is not direct=1", also with the integration image). `tests/updater/fatread.py` has `flash_volume()` (tries 0x400000, then 0x580000; the one with a root directory entry wins) and the three scripts use it; `emu_t135_direct.sh` starts from the kit's `flash.bin` when `--kit` has one (the old `run/flash.bin` is the old layout). `parity_walk.py` asked for `kit/profiles/VIC-20.toml` (a DFX name) and skipped with 77; it copies every `kit/profiles/*.toml` now.
- `emu_t271_auto.sh` (four runs): `PASS T271 S4: Auto starts the firmware with its auto config`, `PASS T271 S4: RETURN starts the firmware with its auto config`, `PASS T271 S4: RIGHT, No config starts the firmware plain`; no `FAIL` and no emulator exit error in any run (3 lines for 4 runs: run 1 only prepares).
- `emu_t135_direct.sh --kit <dir> --old-elf <integration tip>`: S1, S2, S3, S4 (three), S5, **S6** (`boot behaviour Menu (direct=0, no boot.state) ... nothing starts by itself`) and **S7** (both lines: `boot.cfg ... direct=0 and holds no boot= line`, `then power-on: as S6`) PASS; one FAIL, `S3 control: the elf before Q9 ...`: the control needs an ELF from before T135 Q9, the integration tip is after it (it does not start the default from the held fire), so that line is red by the choice of `--old-elf`, not by this branch. `emu_t135_direct: 1 FAIL`.
- FTP row of the settings walk: the walk's five DOWN from `Boot behaviour` end on `WiFi` (items[5]; RETURN opens the WiFi page: `70_settings-ftp-toggled` showed `.screen = "settings/wifi"`); `settings.ftp` is items[6]. `parity.walk` has six DOWN now; rerun: `.focus = "settings.ftp"`, `.screen = "settings"` in `70_` and `71_`.
- `emu/parity_walk.py` (old = integration tip, new = this image, walk `parity.walk`): `parity_walk: FAILED` - 80 of 80 steps with a text difference, 2 layout-unchanged steps with differing pixels. Not a pass. The differences, counted per step after the op indices are normalised: `web.countdown` op gone (80), `settings.direct`/`settings.auto`/`settings.secs` and their ops replaced by `settings.boot` / `set.boot` (kind choice instead of toggle, value Auto/Last/Menu), the Settings help texts, and the settings rows shifting under the walk's fixed DOWN counts; seven steps differ by the header chip (`LAN <the emulator's address>` against `no network`), a timing difference of the emulated network, not of D8. The walk has no list of declared D8 changes (as it has for T192's actions), so it cannot go green against a host that has the old rows; a walk of the new image against a later new image is the usable comparison. Left as it is.
- `emu/uihost.py` (new image): `FAIL` x4: `the add ran as a job and finished: []`, `wait for the entry added again`, `wait for the entry added once more`, `the start ran the same sequence as the key script (icap partial found)`; 83 PASS, among them `the countdown form is gone with the setting (T290 D8)` (404). The same four fail with the integration image (it has 9 FAIL: those four and the five that are D8 itself: `settings items with ids`, `set settings.boot last/auto: gone`, a refused value, the countdown form). Causes seen in the script, not in the branch: the wait predicate wants a `check` job with phase `done` in the state, which this host does not list after the add; the start check wants the log line `icap: the partial of`, a DFX start, and `vc20.cor` is a large core. Not changed.
- **Last survives a restart, and `/Flash/trx`** (ad-hoc run on the kit flash, no test-only setup): add the VIC-20 (A), C= held for the menu, F8 RETURN once (Auto -> Last), F1, RETURN twice (start): flash read back, `/trx` holds `HOST.CFG` and `boot.state` = `boot=last` + `last=/USB0/cores/vc20.cor|`. A second boot of that flash, nothing pressed: `direct boot: decision START (cfg 1, boot Last ...)`, then `direct boot: jump`. The folder `/trx` already exists at that point because `host.cfg` is written first on a blank flash; the host creates it (`save_file(true, ...)`), the kit flash held only `roms`.
- **Pictures** (`docs/manual/img/`, copies in `scratchpad/t290d8_pics/`), from the real host application in ue2emu with keys only (F3, DOWN, RETURN, A, R, F5, DEL, F8; C= held for the menu), blank kit flash, a stick with `cores/vc20.cor`, `amiga1200.cor`, `amiga.cor`: the 960 x 540 ones are the 1920 x 1080 `png` scaled by 1/2 (T121's way), the compact ones are the emulator's own size with `--screen 480p60`, `576p50`, `800x600`. `host-settings`, `host-boot-menu` (second row selected), `first-start-boot-menu`, `host-menu-empty` (one entry added, then removed in the Edit menu, so that `boot.cfg` exists: on a blank flash the note `boot.cfg could not be read - menu` shows), `host-edit-menu`, `host-compact-480-menu`, `host-compact-800-menu`, `host-compact-576-settings` (720 x 576 frame with the 720 x 540 canvas). They show: sub line `Pick a core.`, no countdown, row `Boot behaviour` first, ten rows, the `L` core-type square, `Boot behaviour: F8.` in the Edit menu subtitle.
- **Manual text changed:** 03 figure 3-1 caption (header chips of the emulator), 04 figure 4-1 caption and alt text (no third entry for another contract; no countdown), 4.2.2 `Version` row (the `L`/`P` square), figures 4-4, 4-6, 4-7 captions, 08 figure 8-1 caption, 10 figure 10-1 caption (the picture is the page before the report). Not changed, seen: the header of the new pictures has no `contract` chip while 3.2.3 and 4.1.5 list one.

### 5.19 D8: UX review (2026-12-10)

- ux-specialist, images of run 48568054999 in ue2emu (480p/720p/1080p, keys only): **PASS** with findings. Fixed here: the change notes of
  "Boot behaviour" now read like the row help, "<Value>: ..." (`host_core_ui.cc`; manual 8.2.4); "Last core: none yet ..." is muted, not amber,
  since it is the normal state right after choosing Last (`hostui.cc`); the config overlay's sub text shows only the row range "1-8 of 14"
  (it said "12 configs   1-8 of 14", the range counting No config and the safe start, R5; `host_core_cfgov.cc`). The reviewer fixed the
  manual's header chips (no `contract` chip, up to five) and `C` for the config marker. Left as they were: the foot names RETURN and R with an
  empty menu (older than D8); the status line does not name the auto config that RETURN uses (a question for Alex).
- After the fixes: `tests/hostapp/run.sh` rc 0; render bench rc 0, every block 0 failed.

### 5.20 D10: the status line names the auto config (2026-12-10)

- `hc_entry_auto_text()` (`host_core_rows.cc`) asks `hc_entry_start_config()`, the call the RETURN path itself makes (`host_core_ui.cc`, `HCA_ENTRY_START`): the entry's `defcfg` as the start resolves it, so a `.txp` patch default shows (as `patch <name> <version>`) only when the start would take it. A row that is not startable, or whose start resolves to nothing, gets no suffix.
- The boot menu (`hostui.cc`, `menu_status`) draws it in a second label `m_note2` behind the state word's label: `<state word> - RETURN starts with: <config>`; the state word keeps its state colour, the suffix is muted. A note replaces both (as it replaced the word). The name is cut by hand at 28 characters with "...", and the label itself dots at the column end. The editor's status line is unchanged (RETURN does not start there).
- The REST/UI snapshot has no status line (rows carry `badge`, not the line), so no field was added.
- At 480p (640x480, compact) the line is the state word ("ready", 5 characters) plus " - RETURN starts with: " (23) plus at most 28 for the name: 56 characters at the longest (about 410 px in Montserrat 14), in a column of at most 484 px (canvas 640, navigation at least 132, margins 12 each); a longer text is cut by the label's dots.
- Tests: `tests/hostapp/render/render.cc` (T198 block): with the auto config set on row 0 the second label reads exactly ` - RETURN starts with: <defcfg>` and the first label stays the badge; row 1 without one reads empty. Picture `t290_status_auto_480.png`.
- D10 review (2026-12-10): the status line asked `hc_entry_start_config()` on every cursor move; for a patch default the rows do not know
  (an entry not yet checked, a registry not yet read) its fallback re-reads the registry and hashes the whole file. Now the line asks
  `hc_entry_start_config_known()` (the known patch rows only, no file read, no hash; such a patch is named nothing, the start still resolves it
  fully); the 28-character cut no longer splits a UTF-8 character. `tests/hostapp/run.sh` rc 0, render bench rc 0, 3290 checks, 0 failed.
- **Board, 2026-12-11 (integration `7b6a89d8`, host update installed; Alex, the Board Test page, 7 of 7 PASS):** F8 Boot behaviour steps Auto, Last, Menu with
  its notes; Menu: nothing starts; Last: the VIC-20 starts by itself after a power cycle; Last survives a TRX64U start (TRX64U again after the
  power cycle, F8 still Last); Last on Commodore 1.2.1 starts it through the ESP32 power cycle (S11); D10: the status line names the config
  RETURN starts with; Auto set back.
