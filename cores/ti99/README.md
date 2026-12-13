# TI-99/4A core (experimental)

**Large core** (from v0.3.2 on, T284 / issue #321): one full bitstream with its own copy of the host (`mono/`, built by `mono/build.sh`,
descriptor `mono/core.toml`), started by the host menu like the other large cores; no partition, so it no longer depends on the host's key.

A community-built core, ported from [zeldin/Mega99](https://github.com/zeldin/Mega99) (LGPL-3.0) by [OldMan2525](https://github.com/OldMan2525) with Claude's help,
as an early effort and a proof that a core can be built on this host without the maintainers' involvement.
It is **experimental**: it boots to the TI title screen and TI BASIC and takes keyboard input on a C64 Ultimate. Everything
else below is untested or not done. No support is promised (see CONTRIBUTING.md).

## ROMs (not in the repository)
Copy the console ROM and the three GROMs to the stick, with the names of MAME's `ti99_4a` set:
`994a_rom_hb.u610`, `994a_rom_lb.u611` (console ROM, high and low bytes, 4096 bytes each),
`994a_grom0.u500`, `994a_grom1.u501`, `994a_grom2.u502` (6144 bytes each). A wrong size or a read-back mismatch is
reported in the core menu.

## What works (C64 Ultimate on release 0.2.0, 1920x1080 HDMI)
- Boot to the title screen, TI BASIC, typing and running programs; TMS9918 picture (280x240, 3x by default; the Scale setting fits or fills the screen).
- Keyboard, mapped by the symbols printed on the C64 keys: `Shift+2` is `"`, `Shift+7` is `'`, `Shift+8` / `Shift+9` are `(` `)`,
  `Shift+/` is `?`, `Shift+:` / `Shift+;` are `[` `]`, `:` and `+ - * @ ^` as printed. C= is FCTN (C= + P is also `"`),
  CTRL is CTRL, left-arrow is QUIT (FCTN+=), DEL / Shift+DEL are DEL / INS, HOME is BEGIN, RUN/STOP is CLEAR, cursor keys as FCTN+S/D/E/X.
- Host features of the generic application: reset, reload ROMs, settings menu, hotkey to the host menu.

## Loading and saving programs (new in this branch, not yet tried on a board)
- **Disk (DSK1-DSK3):** Mega99's TI disk controller (FD1771) with the app as its service processor. Needs the controller's DSR from MAME's `ti99_fdc`
  set on the stick: `fdc_dsr.u26` and `fdc_dsr.u27` (4,096 bytes each; optional, without them the console does not see the controller). Images are V9T9
  sector dumps (`.dsk`, SSSD 90 KB to DSDD 360 KB, read as Mega99 reads them); writes go straight into the file. In the Library a `.dsk` offers
  Mount DSK1 / DSK1 and reset / DSK2 / DSK3; "Create blank TI disk" makes an initialised 90 KB SSSD disk. Setting "Disk controller" (On by default).
  In BASIC: `SAVE DSK1.NAME`, `OLD DSK1.NAME`; Editor/Assembler and Extended BASIC load from disk as on the real machine.
- **Cassette (CS1):** `.tap` (the byte stream Mega99 records, leader added on play) and `.wav` (PCM 8/16 bit, mono/stereo, 2-48 kHz). "Insert tape (CS1)"
  makes it ready; it runs only while the TI's motor is on, so `OLD CS1` and pressing ENTER at "PRESS CASSETTE PLAY" is all. `SAVE CS1` is recorded
  (the cassette output decoded into bytes); when the TI stops the motor the menu says how many bytes were recorded and "Tape: Save recording" writes a
  `.tap` (answer N to "CHECK TAPE"). "Tape: Rewind" plays the tape from the start again.
- **Cartridges:** "Insert cartridge and reset" on any of
  - `.bin` sets: `...C.bin` (ROM bank 0), `...D.bin` (bank 1), `...8.bin` / `...9.bin` (banked ROM, 9 = inverted order), `...G.bin` (GROMs 3-7,
    8 KB per GROM in the file); the other files of the set with the same name are loaded with the one picked.
  - MAME `.rpk` (zip with `layout.xml`; boards standard, paged, paged377, paged378, paged379i, minimem, mbx), read as Mega99 reads them.
  - MiSTer `.m99` (Tools/createImage.py: 100-byte header with the board type, then ROM and GROM).
  The ROM is kept in DDR2 (up to 2 MB, 256 banks: the FinalGROM 99 images fit) behind a 4 KB line cache in the core (`rtl/trx/ti99_crom_cache.v`, after the
  cartridge path of TRX64-Ultimate); the GROMs are the core's GROMs 3-7. "Remove cartridge" empties it.

## Not tested yet / not done
- Sound (TMS9919 and speech), joysticks, the turbo and 32K RAM card settings.
- Cartridges over 2 MB of ROM, GROM-emulating boards (gromemu), writing back to a cartridge's flash, the p-code card; the TIPI and speech parts are left out of the build.
- Disk, cassette and `.bin` cartridges are built and checked in simulation and in the app's unit tests only (see above).
- PAL / NTSC timing in all four System Modes (the clock follows the System Mode, but only one mode was run on a screen).

## How it is built
`cores/ti99/rtl/src` is Mega99 trimmed to fit the 13,600 LUT / 40 BRAM partition (diff in `rtl/mega99-trims.patch`, files and sha256 in `rtl/NOTICE`).
`rtl/trx` is ours: `ti99_win.v` (the app's ROM aperture to Mega99's wishbone map), `ti99_regs.v`, `ti99_keys.v`,
`ti99_pixw.v` (picture into the DDR2 frame buffer), `clkgen_nco.v` (clock enables that follow the System Mode), `ti99_tape.v` (the cassette deck at wishbone 0x7F0000), `ti99_core.v`.
The benches are in `sim/` (`iverilog -g2012`). The application side is the core's own app, `app/` (T280): `app/lib/ti99.cc` (ROM operations, hooks), `app/desc.toml` (menu data), `app/gateware.toml` (the register map), `app/sdk.toml` (what it is linked from), tests in `app/tests/`.

The host's ROM aperture hands the core block-relative addresses (CHAR 0x0000, KERNAL 0x2000, BASIC 0x4000); `ti99_win.v` undoes that and
the register `WBADD` (0x0A2) selects which GROM slot an image goes to. Anyone porting another core will meet this.

## Licence
Mega99 files: LGPL-3.0 (`rtl/src/LICENSE-Mega99.txt`). Our files: as in LICENSING.md. See `rtl/NOTICE` and PROVENANCE.md.
