# T183 — A Game Boy Advance cartridge plays on the C64U as a large core, if it fits the XC7A50T

**Status:** NOT IN MULTICORE (2026-12-13, Alex: "Auf keinen Fall die Gameboy Cores rein in die liste"; the core lives in `Jondalar/TRX64U-MC-GameBoy`). Before: PROPOSED (2026-11-05, Alex). Study only; the main question is go or no-go. Expected verdict of this study: **does not fit as the
upstream core is written; decided only by a synth-only trial (S2) that costs no core code.** Every "proposed, coordinator" is the coordinator's
proposal, not a decision of Alex's.
**Repo:** TRX64U-MultiCore — if it goes: a new large core `cores/gba/` (`mono/core.toml`, `delivery = "cfw"`, glue in `trx/`), its core
application `coreapp/cores/gba.cc`, `tools/vendor_gba.sh`, `tools/gba_gen.py`, benches in `cores/gba/sim/`.
**Number:** T183 (registry: `TODO.md`).
**Origin:** Alex, 2026-11-05 (translated): "the last cores that are missing: ... GameBoy (color / advance). Prepare the specs, so we can build
them bit by bit." (the Game Boy and Color are T173).
**Depends on:** T142 (DDR2 cartridge path, line caches, hold on a miss; the flat-build figures), T143 (second large core, same shape), T136
(own `pix_layer` copy of a large core), T120. Nothing else.
**Milestone:** M3.

---

## §1 The problem

Alex wants a Game Boy Advance. It is the first core on the list whose size is a real question: a 32-bit ARM7TDMI, a four-layer tile/affine
PPU with sprites, windows and blending, DMA, timers, six sound channels, 96 KiB of video RAM, 32 KiB + 256 KiB of work RAM and a cartridge up to
32 MiB. The study answers: does MiSTer's GBA core fit the XC7A50T beside the host, can its memories live behind our DDR2 with its 293-693 ns
latency (T142 S2), what has to be cut, and what is the BIOS.

### What there is (cloned 2026-11-05, shallow, read only; nothing executed)

| Source | Commit / date | Licence | What it is |
|---|---|---|---|
| `MiSTer-devel/GBA_MiSTer` | `93790a02`, 2026-07-22 | repo level: **GPL v2** (GitHub API `gpl-2.0`, `LICENSE` file is the GPL version 2 text of June 1991). The VHDL files carry **no header**; `GBA.sv` and `ddram.sv` carry "Copyright (C) 2019 Robert Peip" / "Sorgelig" lines. The text says version 2; "or later" is not stated anywhere I read. | VHDL, 1.03 MB in `rtl/`: `gba_cpu.vhd` (ARM7TDMI, ARM and Thumb, 183 KB), `gba_gpu*.vhd`/`gba_drawer*.vhd` (PPU, about 290 KB), `gba_memorymux.vhd` (bus, 76 KB), `gba_dma*.vhd`, `gba_sound*.vhd`, timers, serial, `gba_gpioRTCSolarGyro.vhd`, `gba_bios.vhd` (the BIOS as a 4096 x 32 array, 83 KB), `gba_savestates.vhd`, `gba_cheats.vhd`; SystemVerilog top `GBA.sv`, SDRAM and DDR controllers |

**Licence verdict (P1): usable TREX-internal as GPL v2 (only), with two actions.** (1) `NOTICE` must say GPL v2 and that the files carry no header; the
T120 inventory gets the row. Our glue is separate files with their own licence; the combination is internal, as every other core here. (2) The
**BIOS** (below). Nothing else in `rtl/` is third-party code of another licence that I found (no vendor IP in the VHDL; `pll.v` and `*.qip` are Intel
files and are not copied).

### The BIOS (P1b)

The GBA does not boot without BIOS code at `$00000000` (SWI functions such as Div, CpuSet, LZ77, ObjAffineSet, the interrupt entry). The upstream README
says: "Opensource Bios from Normmatt is included, however it has issues with some games. Original GBA BIOS can be placed to GBA folder with name
boot.rom"; the "Homebrew BIOS" menu setting avoids the logo check. What I could establish:

- The embedded array is `rtl/gba_bios.vhd` (4096 words = 16 KiB). Its header names no origin.
- `github.com/Normmatt/gba_bios`, the repository the README's wording points to, is on GitHub a **fork of a disassembly of the Nintendo BIOS**
  (description "Disassembly of the Game Boy Advance BIOS", no licence field). A disassembly of the original is derived from Nintendo's copyrighted
  code. Whether the embedded 16 KiB is that disassembly's output or an independent work is **not established** by what I read. Until it is, it
  must not go into a release, a `.cfw` or a package (`CLAUDE.md`: ROM, Kickstart and disk images never go into a release).
- `Cult-of-GBA/BIOS` (`github.com/Cult-of-GBA/BIOS`, last push 2025-04-06): "A Game Boy Advance replacement BIOS. Written completely in ARM assembly
  from scratch." Licence MIT (GitHub API `MIT`). Its README says high accuracy is a non-goal and the sound functions are not all implemented
  (TODO list). It is the clean candidate for an embedded BIOS, to be built with an ARM assembler and compared by our tests (S9).
- The original BIOS (16 KiB) is the user's file in the core's `roms/` folder, never in the tree.

### What the machine needs (S: read from the VHDL; sizes from the generics)

| Memory | Size | MiSTer | Notes |
|---|---|---|---|
| Cartridge ROM | up to 32 MiB (`Softmap_GBA_Gamerom`, 8,388,608 words) | SDRAM (README recommends it over DDR: "some games may slowdown or lose sync when using DDR-RAM") | N access 4 cycles = 238 ns, S 2 cycles = 119 ns at 16.78 MHz (16 bit bus) |
| EWRAM | 256 KiB (`Softmap_GBA_WRam`) | SDRAM/DDR | 16-bit bus, 3 cycles = 179 ns per half-word, a 32-bit access 358 ns |
| IWRAM | 32 KiB (`gba_memorymux.vhd:297`) | block RAM | 8 tiles |
| VRAM | 96 KiB (`gba_gpu_drawer.vhd:719` 4 x 8 bit x 2^14 words = 64 KiB, `:751` the upper 32 KiB) | block RAM | 24 tiles |
| BIOS | 16 KiB | block RAM | 4 tiles |
| Palette + OAM | 1 KiB + 1 KiB (`gba_gpu_drawer.vhd:789-986`, 7 x 256 B byte RAMs) | block RAM | about 3.5 tiles |
| Line buffers | 16 x (256 x 16 bit) in `gba_gpu_drawer.vhd:1701-1988` of which 6 serve the 2x resolution mode (`_hd0/_hd1`) + 2 in `gba_top.vhd:1145,1168` | block RAM | about 5 tiles without the 2x ones |
| Gamepak prefetch cache | 1024 x 32 bit (`gba_memorymux.vhd:327`) | block RAM | 1 tile |
| Save memory | SRAM 32 KiB, Flash 64/128 KiB, EEPROM 512 B/8 KiB (`Softmap_GBA_FLASH`, `_EEPROM`) | SDRAM/DDR | type found by a string scan of the ROM (`FLASH1M_V` in `GBA.sv:263`) |

Clocks: `rtl/pll.v` gives 100.663296 MHz (`clk100`, exactly 6 x 16.777216 MHz) and 50.33 MHz for video. The core's own state machines run on `clk100`;
`gba_top.vhd` has `GBA_cputurbo` ("cpu free running, all other 16 mhz"), which says the 16.78 MHz timing is clock enables on the 100 MHz clock.

### Which shape (S: `docs/specs/T142-snes.md` §1, `cores/snes/mono/core.toml`)

DFX is out for any GBA: `pb_l2` is 13,600 LUT / 40 tiles / 40 DSP. A **large core** is the only frame: host and core flat in one bitstream, started as
a `.cfw`, its own copy of `pix_layer`, DDR2 region `0x01000000 - 0x07FFFFFF` for the core (112 MiB, T142). Measured on this board (T142 §1 from the C128's
flat build, `utilization_hier.rpt`): host 11,417 LUT, 13,573 FF, 13 tiles (+3.5 with the menu overlay), 9 DSP. The **highest flat result that has ever
routed is the C128's 87.27 % = 28,451 LUT**, i.e. **17,034 LUT for core and glue together**; 100 % of 32,600 would leave 21,183, which no routed design
has reached. The SNES routed at 21,769 LUT (66.8 %) with 71 of 75 tiles (T142 §5), the Neo Geo at 26,832 (82.31 %), 72 tiles (T143 §5).

### Parts (MECE; every §2 scenario solves exactly one)

- **P1 Licence and BIOS** (above).
- **P2 Logic fit**: ARM7TDMI + PPU + DMA + sound + glue in what is left of 32,600 LUT.
- **P3 Block RAM**: against 75 tiles.
- **P4 Memory latency**: ROM and EWRAM in DDR2 at 293-693 ns against 119-358 ns bus cycles.
- **P5 Clock and timing**: a 100.66 MHz machine on the Artix-7 beside the host.
- **P6 The machine runs**: ARM and Thumb instruction set, exceptions, DMA, timers, interrupts, BIOS calls — from our own test programs.
- **P7 Picture**: 240 x 160 into the frame buffer (15-bit colour, 59.73 Hz).
- **P8 Sound**: two direct-sound FIFOs + four PSG channels.
- **P9 Input and media**: ten buttons, ROM load, save types.
- **P10 Extras** MiSTer has (2x resolution, savestates, rewind, cheats, flicker blend, shaders, solar sensor/gyro/tilt/rumble, RTC): all open.

### The numbers per part

**P2 Logic area — [E], not measured; this is the verdict part.** No resource report is in the repository (`GBA.srf` is a list of suppressed messages) and
I will not quote Intel ALM figures from memory as measured. Two independent estimates from this project's own measurements:

- *By source size against the SNES, which is measured.* Non-comment VHDL lines of the machine (counted 2026-11-05, savestates, cheats, BIOS data,
  GPIO and serial excluded): GBA about **12,150**; the SNES subset (S-CPU, S-PPU, S-DSP, S-SMP, 65C816, SPC700, PKGs) about **7,400**, which routed at
  about **10,350 LUT** core plus glue (T142 §5). Ratio 1.64 → machine about 17,000 plus glue 1,500-2,000 = **18,500-19,000 LUT**.
- *By parts.* ARM7TDMI with ARM and Thumb decoding, 31 banked registers, barrel shifter and a 32 x 32 multiplier: 3,500-5,500 LUT; the PPU with four
  background layers, text and affine modes, bitmap modes 3-5, 128 sprites with affine, windows, mosaic, alpha blending and brightness: 7,000-11,000;
  bus mux, DMA (4 channels), timers, interrupts, cartridge GPIO: 2,500-4,000; sound (2 FIFO + 4 PSG channels, mixer, bias): 1,500-2,500; glue 1,500-2,000
  → **16,000-25,000 LUT, centre about 20,000**.

Both land at **18,500-20,000 LUT against 17,034 that has ever routed (87.27 %)**. Even the low end of the by-parts bracket (16,000) sits at the ceiling, and
this project's estimates have been wrong by factors of 0.8 (SNES) and 4 (NES).

**Verdict: no-go for the core as upstream wrote it (expected 18,500-20,000 LUT against 17,034 usable). It is not impossible; it is not likely.** What would have to give,
in the order of the saving ([E]):
1. 2x resolution path (the `_hd` line buffers and the second drawers' width): 1,000-2,000 LUT, 6 tiles. Never instantiate savestates, rewind, cheats, the
   `gba_gpu_colorshade.vhd` shader (about 15 KB of VHDL), flicker blend: nothing saved against the figures above (they are not in the count), but each
   must stay out.
2. Sprite/affine throughput: the PPU is line-parallel; a re-pipelined drawer that shares one multiplier set would save thousands of LUT but is a rewrite of
   about 290 KB of VHDL, not a port.
3. The host's share: the flat build already drops Ethernet, the VIC path and the C64 text layer (`mono_env` of the NES/SNES). No further host cut is known.
4. Not free: the ARM7TDMI is the one block that cannot be traded away.
Nothing in 1-3 closes a 1,500-3,000 LUT gap reliably; it is the synth-only trial that settles it, and it costs a day, not a core.

**P3 Block RAM — [E] from the generics.** IWRAM 8 + VRAM 24 + BIOS 4 + palette/OAM 3.5 + line buffers 5 + cartridge cache 1 + frame writer 2 + save/ROM
caches (ROM 8 KiB 2, EWRAM 4 KiB 1, save RAM 1) = **about 50.5 tiles**, with EWRAM (64 tiles), ROM and saves in DDR2. Host 13 (overlay stubbed as the C128 and
Neo Geo do) → **63-64 of 75: fits**, in the range of the SNES (71) and the Neo Geo (72). Block RAM does not decide the verdict; logic does. EWRAM in block
RAM (64 tiles) is impossible.

**P4 Memory latency — [S] machine, [bench-model] DDR2.** The GBA bus mux already waits on a handshake (`sdram_read_ena`, `sdram_read_done`) and has a
prefetch buffer with a second dword (`cache.vhd`, `sdram_second_dword`), so the machine tolerates slow memory without a new hold mechanism. But the budget is
short: an N access to ROM is 238 ns, an EWRAM half-word 179 ns, our DDR2 round trip 293-693 ns. Every cache miss costs more than the bus cycle itself. MiSTer's own
README says the DDR variant (several hundred ns on the DE10-Nano) slows or desyncs some games. We hold the whole machine on a miss (the SNES way): speed drops
instead of correctness, but picture and sound are machine-timed, so frame rate and pitch fall with the miss rate. Code that runs from EWRAM (common, 256 KiB)
and random ROM reads (N accesses) miss most. [E]: 5-15 % of the clocks held on mixed software, more on EWRAM-heavy games; S5 measures it.

**P5 Clock and timing — [E].** 100.66 MHz is a real clock in the upstream design (`clk100` into every entity), not an enable over a slow clock. The SNES
timed at 21 MHz enables with multicycle paths (`cores/snes/core_timing.tcl`). Here six cycles of a 100 MHz clock separate the enables, and the
upstream VHDL was written for Cyclone V, not with multicycle paths in mind: the ARM core's 183 KB of deep combinational code (barrel shifter into ALU
into address register) at 100 MHz on a -1 Artix-7 is a risk of its own, with the host's 150 MHz DDR2 clocks beside it. Recipe like the SNES: every
clock an enable on the host's `cpu_clk` if it is fast enough; the host's clocks are read in the first step.

**P7 Picture — [S].** 240 x 160, 15-bit BGR, 59.73 Hz: 77 KB a frame, 4.6 MB/s — far below the C128's 26 MB/s. RGB565 in the frame writer, 4 buffers, the T136
pattern. The 2x mode (480 x 320, 307 KB a frame) is out of the fit.

**P8 Sound — [S].** Direct sound A/B (8 bit, DMA-fed FIFOs) + PSG 1-4, mixed with the bias level, to `audio_l/r`, 32,768 Hz mix. Pitch stalls with the miss
rate (P4) unless the sound domain is decoupled; the flat core's FIFO to the host mixer as T142 D5.

**P9 Input and media — [S].** Ten buttons (A, B, L, R, Select, Start, 4 directions): joystick = D-pad + A, keyboard the rest (as the SNES). ROM into DDR2 by
the core application (up to 32 MiB), the save type found as in `GBA.sv` (strings `EEPROM_V`, `SRAM_V`, `FLASH_V`, `FLASH512_V`, `FLASH1M_V`), the save
file `<core folder>/saves/<image name>.sav`, written back on change.

### Second candidate: kewalker/gba-core (read 2026-12-04)

Alex, 2026-12-04 (translated): "Take this repo into the markdown as a reminder for us", then "send a separate agent off". Read only; shallow clone
into a scratch directory, nothing of it in this tree, nothing posted on its repository. Every line below that is not marked [E] is read from its
files or measured; yosys is not Vivado (see the break-even line).

| Source | Commit / date | Licence | What it is |
|---|---|---|---|
| `kewalker/gba-core` ("GBA by BitBird") | `11da6c7d`, 2026-12-03; version 0.4.0 (`pocket/Cores/BitBird.GBA/core.json`); the shallow clone shows one commit | project-authored files **GPL-3.0-only** (`LICENSE` is the GPL v3 text of 29 June 2007; `LICENSE-SCOPE.md`: "No option to use later versions is granted"); the 99 `.sv` files of `src/rtl/` carry **no header, no SPDX line** (grep), so the grant is the repository-level statement only | openFPGA core for the Analogue Pocket (Cyclone V 5CEBA4F23C8, Quartus 18.1): SystemVerilog `src/rtl/` 1.0 MB (`arm7tdmi_core.sv` 119 KB, `gba_memory_map.sv` 105 KB, `gba_ppu.sv` 78 KB), Pocket shell `src/fpga/` (APF, Intel PLL/DDIO), savestates `src/rtl/state/`, overlays `src/rtl/overlay/` |

**Licence (P1) - found, not decided.**
- `LICENSE-SCOPE.md`: GPL-3.0-only covers "the GBA implementation under `src/rtl/`", scripts, docs and the project's own additions. Not covered, own terms:
  the Analogue APF files `src/fpga/apf/` and the template parts of `core_bridge_cmd.v`, `core_top.v`, project files, constraints (APF agreement "contains
  its own MIT/GPL compatibility provision"); the Intel/Altera generated IP (`mf_pllbase*`, `mf_datatable.v`, `mf_ddio_bidir_12.v`, `pin_ddio_clk.*`, the build-ID script).
  `THIRD_PARTY_NOTICES.md` and `docs/source-attribution-inventory.json` list them.
- Files we would read: the machine in `src/rtl/` only (`cpu`, `bus`, `dma`, `interrupts`, `timers`, `serial`, `apu`, `ppu` = 0.37 MB, and the machine-side files of `memory/`
  and `top/`). Not needed: `src/fpga/`, `pocket/`, `src/rtl/overlay/`, `src/rtl/state/` (savestates, Pocket Memories), `gamepak-catalog.hex` (a table of retail game
  codes and CRCs, origin not stated), the committed Pocket bitstream `bitstream.rbf_r`.
- **Lineage is not established by the author.** `README.md` and `THIRD_PARTY_NOTICES.md`: MiSTer GBA (GPL-2.0), mincer-ray's and wolfshow's Pocket ports were "inspected for
  architecture, cycle accounting, cache behavior and Pocket integration"; MiSTer GBA at `93790a02`; "credit alone would not authorize copying or translating its
  implementation under another license"; "This audit does not certify clean-room development or rule out all derivation." The language differs (SystemVerilog against
  MiSTer's VHDL). The README also states LLM assistance ("I used LLMs to help with research and development"; the notices name OpenAI Codex).
- This repository (`LICENSING.md`): our own code GPL-3.0-or-later; a vendored core keeps the licence its upstream states, with `NOTICE` and the licence text in `rtl/`, our glue
  around it GPL-3.0-or-later; the SNES row is the same shape (headerless files, licence by the repository's `LICENSE`, GPL-3.0). No "-only" row exists in the table today.
  Whether GPL-3.0-only code may sit beside our GPL-3.0-or-later glue in one tree and in one `.cor`, and what the unresolved MiSTer lineage means for that, is Q8/Q9 below.

**Size (P2, P3) - measured with yosys, not Vivado.** Recipe: `synth_xilinx -family xc7 -top gba_system_top -flatten`, yosys 0.70, top parameters as `core_top.v:2687-2691` sets them
(`EXTERNAL_CARTRIDGE`, `EXTERNAL_EWRAM`, `RENDER_SCHEDULER`, `NATIVE_TIMING`, `FAST_CPU`, `SDRAM_EWRAM`, `SDRAM_ROM`, `EXTERNAL_SAVE`, `RTC_PERSISTENCE` = 1, `EEPROM` = 0), Pocket shell and
overlays not read. Its fit reports are not in the repository: `docs/build-validation.md` gives ALMs and slack only; no register, M10K or DSP figure (grep).
- yosys reads the SystemVerilog only after edits in a scratch copy (never in the clone): `$fatal` in `GBK_SIM` assertions (`arm7tdmi_core.sv:755`, `gba_compat_graphics.sv:38`,
  `gba_obj_row_cache.sv:229,252`) is not a task yosys knows; `GBK_SIM` is needed because outside it every memory is an Intel `altsyncram` instance, and with it
  `gba_memory_map.sv:198-205` shrinks IWRAM/VRAM/EWRAM to 1,024 words (restored to 8,192 / 24,576 / 65,536); `ramstyle`/`romstyle` attributes ("MLAB", "M10K") force
  mappings xc7 does not have (`no valid mapping found`) and were stripped; `gba_mosaic_coordinate` fills a 16 x 2^8..2^9 ROM in a constant loop that keeps the yosys frontend busy
  for over ten minutes, replaced by a RAM stand-in (not counted); the serial EEPROM model `mem` has no xc7 mapping (`EEPROM` = 0, 512 B / 8 KiB, small);
  `rtl/overlay/gba_playtime_format.sv:149` is a syntax error for yosys (Pocket-only, left out). The BIOS array reads asynchronously in the `GBK_SIM` branch, so yosys builds it as LUT RAM
  (an artifact, see below).
- Run A (`GBK_SDRAM_EWRAM`, `GBK_SDRAM_ROM`, `GBK_CPU_OVERLAP`, `GBK_DMA_WORD_REUSE`, `GBK_GAMEPAK_PREFETCH`; no savestate, fast-forward, playtime, link): **24,585 LUT2-6** (+429 INV), **11,290 FF**,
  1,283 CARRY4, **35 DSP48E1**, **61 RAMB36 + 3 RAMB18**, 1,459 RAM64M + 40 RAM32M (LUT RAM).
- Run B (all 42 `VERILOG_MACRO` of `src/fpga/ap_core.qsf`, i.e. as shipped incl. savestate and link): 25,403 LUT2-6, 11,823 FF, 35 DSP, 68 RAMB36 + 3 RAMB18. The Pocket extras cost about 0.8k LUT.
- Per module (run A, not flattened, one instance each): `arm7tdmi_core` **11,642 LUT**, 3,133 FF, 519 CARRY4, 7 DSP (about 45 % of the per-module sum); `gba_memory_map` 2,758; `gba_ppu` 1,078; `gba_dma` 789;
  `gba_psg` 752; `gba_obj_row_cache` 679; `gba_cartridge_rtc` 551; `gba_serial` 518; `gba_apu` 499; `gba_timers` 383; `gba_bios_ram` 2,227 + 1,408 RAM64M (artifact: the 16 KiB BIOS belongs in
  4 tiles). The PPU group (`gba_ppu`, `gba_obj_row_cache`, `gba_text_row_cache`, affine, colour effects, render scheduler) is about **2,400 LUT**: its row-cache structure (`gba_text_row_cache`, `gba_obj_row_cache`) and the 133 MHz render clock suggest a serial renderer, not
  MiSTer's line-parallel one [E]; T183's by-parts guess (PPU 7,000-11,000, ARM 3,500-5,500) is the wrong way round for this source.
- Machine without BIOS artifact and without the Pocket memory/save glue (PSRAM/SDRAM controllers, CDC, save engines, about 1.5k): **about 20,800 LUT** (flat total minus per-module figures, +-5 %) against 17,034 usable
  for core and glue together. **Break-even:** Vivado would have to land at 0.82 of yosys' count for the machine alone to reach the ceiling. The repository holds no yosys-to-Vivado ratio (T275 quotes its yosys figures as "generic, not the Vivado number"); the only number that answers it is the T183 S2 trial.
- The author's own fit: **17,917 ALMs** on the Cyclone V for the full 0.4.0 image, setup slack +0.287 ns (`docs/build-validation.md:5`, `docs/build-validation-0.4.0-receipt.json`); 18,074 ALMs for the 0.1.0 image
  (`build-validation.md:156`). That includes the Pocket shell, savestates, overlays, fast-forward and the SDRAM/PSRAM glue. ALMs are not LUTs; no conversion is claimed.
- Block RAM (36 Kbit tiles): yosys counts 62.5, of which 48 are the 96 KiB VRAM mapped wide (ideal 24 as in the table above). Adding the BIOS (4) and the mosaic ROMs (6 instances of 16 x 2^8 x 13 bit = 2 tiles or
  16 x 2^9 x 14 bit = 4 tiles, from the parameters, [E] 12-18) gives about **55-61 tiles** for the machine; with the host's 13: **68-74 of 75**. Tighter than T183's 63-64. DSP 35 + host 9 of 120: fits.

**Memories (P4).** Clocks from `mf_pllbase_0002.v:34-46`: 12.288 MHz video/audio, **39.936 MHz CPU** (`core_top.v:2762`), 133.12 MHz render (`.fast_clk`), SDRAM controller on the 74.25 MHz bridge clock.
`gba_cycle_scheduler.sv:5` (`TICK_NUMERATOR=2048,TICK_DENOMINATOR=4875`): the machine runs 2.38x faster than a GBA, charges the emulated bus and internal cycles as debt, consumes it at 16.777216 MHz,
with `EXECUTION_LOOKAHEAD=16` (`gba_system_top.sv:14`). No 100 MHz clock as in MiSTer (P5 is a 40 MHz problem here, the CPU core is written for it).
| Memory | Where | Source |
|---|---|---|
| IWRAM 32 KiB, VRAM 96 KiB, palette 3 x 1 KiB, OAM 1 KiB, BIOS 16 KiB, row caches, PSG wave RAM | FPGA block RAM / LUT RAM | `gba_pocket_iwram.sv`, `gba_vram_dualport.sv`, `gba_pocket_palette.sv`, `gba_oam_ram.sv`, `gba_bios_ram.sv` |
| EWRAM 256 KiB | Pocket SDRAM behind a **64-word** cache | `GBK_SDRAM_EWRAM` (`ap_core.qsf:842`), `gba_system_top.sv:731` |
| Cartridge ROM up to 32 MiB | Pocket SDRAM behind a **2,048-word (8 KiB)** cache + prefetch; or live from the Game Pak slot (`GBK_GAMEPAK_NATIVE_BUS`) | `ap_core.qsf:844`, `gba_system_top.sv:672` |
| Save SRAM / Flash 64+128 KiB / EEPROM 512 B+8 KiB | not in the FPGA: bridge to the SD card, or write-back to the cartridge | `docs/installation.md`, `GBK_EXTERNAL_SAVE` |
The SDRAM controller (`gba_sdram_controller.sv:7-9,14`: `TRCD=2`, `TRP=2`, `READ_PIPELINE=3`, a 64-bit `rsp_data` over a 16-bit DQ bus, i.e. a 4-beat burst) answers in roughly a dozen 74 MHz clocks, about 160 ns [E, from the
parameters, no bench]; our DDR2 round trip is 293-693 ns (bench model, T142 S2), 2-4 times as long, and the cache in front of EWRAM is 256 bytes. The scheduler turns a late answer into time debt that the 2.38x headroom pays
back, so a miss costs picture and pitch only once the debt passes the lookahead; the design holds no bench for that and neither do we. Same position as T183 P4: S5 would measure the held fraction.

**BIOS (P1b).** The core ships none and embeds none: `data.json` slot "BIOS", `required: true`, `size_exact: 16384`, address 0; `gba_bios_ram.sv` is a RAM the Pocket bridge fills, so the user's 16 KiB file is the BIOS
(`docs/installation.md`). The core does not check the file (the BIOS CRC only goes into the savestate identity, `core_top.v:1461`). It models BIOS read protection; its simulations run "five real-BIOS service runs"
(`build-validation.md`, 0.2.1). Whether `Cult-of-GBA/BIOS` (MIT) works with it is **not tested by the author and not tested here**; nothing I read replaces a BIOS service in hardware.

**Its own claims.** No all-games claim ("not an exhaustive all-games claim", `docs/known-issues.md`); reported on the Pocket: Pokemon Emerald and FireRed, Golden Sun, Dawn of Souls, Minish Cap, Wario Land 4, Final Fantasy IV and I.
Link cable: Emerald trade with a GBA SP over the Pocket's physical link port (`core.json` `link_port`); `gba_serial.sv` is the register/transfer side (`GBK_LINK_MULTIPLAYER`), the port is Pocket hardware. Saves: SRAM,
Flash 64 KiB (Macronix, SST, Panasonic) and 128 KiB (Macronix, Sanyo), EEPROM 512 B/8 KiB; Atmel 64 KiB Flash played but not written. RTC: cartridge RTC (`gba_cartridge_rtc.sv`, 551 LUT) with persistence sidecars; it
uses its own clock, not the cartridge's. Pocket-only, not for us: Play Cartridge (Game Pak slot, write-back, backups), Memories/sleep (savestate), overlays, aspect, display modes, fast-forward, turbo, the SDRAM/PSRAM controllers.
Relevant for us: CPU, bus, PPU, DMA, timers, APU, serial, RTC, the save-type engines, the cycle scheduler.

**Comparison.**
| | MiSTer GBA (T183 above) | kewalker/gba-core |
|---|---|---|
| Language, size | VHDL, 1.03 MB `rtl/` | SystemVerilog, 0.37 MB machine in `src/rtl/` (1.0 MB with Pocket shell, state, overlay) |
| LUT | [E] 18,500-20,000, not measured | yosys xc7: 24,585 (A) / 25,403 (B) flat; machine alone about 20,800; own fit 17,917 ALMs (Cyclone V, whole image) |
| FF | not estimated | 11,290 (A) / 11,823 (B) |
| Block RAM (tiles) | [E] 63-64 incl. host | about 55-61 for the machine, 68-74 with host (yosys 62.5 counted, VRAM mapped wide) |
| DSP | not estimated | 35 |
| Clock | 100.66 MHz `clk100`, enables | 39.936 MHz CPU, 12.288 video, 133.12 render; debt scheduler, 2.38x headroom |
| External memories | ROM, EWRAM, saves in SDRAM/DDR | ROM, EWRAM in SDRAM behind 8 KiB / 256 B caches; saves via SD bridge |
| Licence | GPL v2 (text), headerless files | GPL-3.0-only (scope file), headerless files; APF and Intel files own terms; MiSTer lineage not ruled out by the author |
| BIOS | embedded 16 KiB array of unstated origin; user's optional | none; user's 16 KiB required, unchecked |

**Does it change the expected verdict? No on logic, partly yes on evidence.** Measured, not guessed, this source is not smaller than MiSTer's estimate: the machine alone is about 20,800 yosys-LUT against 17,034, and
the CPU, not the PPU, is the large block. What changes: (1) P5 gets easier (a 40 MHz CPU clock instead of 100 MHz); (2) P4 starts from a design that already decouples emulated from real time; (3) there is a second source
with a real fit report (17,917 ALMs) and hardware-tested saves, RTC and link behaviour; (4) the S2 trial can run on SystemVerilog that Vivado reads directly (no GHDL step); (5) block RAM is tighter, and the licence/lineage
question is new. The verdict stays "no-go as written, decided by the S2 trial"; the trial now has two candidate sources.

**Not checked:** a yosys-to-Vivado ratio (no Vivado, as ordered); the EEPROM model's size (`EEPROM` = 0); the mosaic ROMs and the BIOS in block RAM (analytic only); `FAST_CPU=0`, `EXECUTION_LOOKAHEAD` and `GBK_CPU_OVERLAP` variants (default
lookahead 16 and overlap on were used); whether `arm7tdmi_core` is smaller in Vivado with the register file `r` as LUT RAM (yosys builds it from 3,133 flip-flops); any simulation or bench of the core; whether its git history
(shallow clone) shows the MiSTer lineage; its releases page; the mincer-ray port.

## §2 Scenarios — what proves it is solved

The first scenario is the gate: nothing but the study's own measurement is paid for before S2 is green. Test programs are our own (assembled by a script,
no third-party ROM in the repository); commercial games are hand steps.

```gherkin
Scenario: S2 the machine, without the extras, fits the board (the go/no-go gate)
  Given the vendored machine (CPU, PPU, DMA, timers, sound, memory mux), no savestates, no rewind, no cheats, no shader, no 2x path, memories as P3
  When  Vivado synthesises it alone (synth only, out of context, XC7A50T) on the builder
  Then  the report line "Slice LUTs" of the machine is at most 14,500, so that glue and host land at or below the 87.27 % of the C128 (28,451 LUT)
  And   the control: the same run with the 2x path and the shader left in must report more LUT than the clean one (a trial that cannot tell them apart proves nothing)
```

| # | Solves | Scenario | Test (bench / board step) | Where it runs |
|---|---|---|---|---|
| S1 | P1 | The vendored tree equals the upstream commit (`SHA256SUMS`); `NOTICE` says GPL v2, headerless files, and names the BIOS in use with its licence. Control: one changed byte -> lint red. The embedded BIOS is the MIT one or none | `tools/vendor_gba.sh --check`, `ci/lint.sh` | CI lint |
| S2 | P2 | see Gherkin; the number decides go or no-go with Alex | `tools/gba_area.sh` (after `tools/nes_area.sh`, T95) | builder, by hand |
| S3 | P2, P3 | The flat build routes at <= 87.3 % LUT, <= 72 tiles, WNS >= 0 on `cpu_clk` and the machine clock, from `utilization.rpt` + `utilization_hier.rpt` of `cores/gba/mono/build.sh`. Control: none beyond the reports; the lane is red when a number is over | Vivado of lane `large-gba` | CI `bitstream` |
| S4 | P6 | Our ARM and Thumb test programs (every data-processing opcode with all flag cases, shifts and rotates, MUL/MLAL, LDM/STM, SWP, branch with exchange, exceptions and banked registers, condition codes) store a signature in IWRAM; the bench reads exactly it. Control: one opcode patched to a wrong condition -> signature differs, bench FAIL | `cores/gba/sim/cpu/run.sh` | `ci/sims.txt` tier 2 |
| S5 | P4 | The S4 programs plus a ROM-walking and EWRAM-running program, ROM and EWRAM through the DDR2 model with 293-693 ns, give IWRAM/VRAM/palette dumps bit for bit equal to the run with an ideal memory; the held fraction of the clocks is reported (target below 15 %, the number is the result). Control: cache bypass serving a stale line -> a dump byte differs | `cores/gba/sim/mem_ref/run.sh` | tier 2 |
| S6 | P5 | The machine's clock closes: WNS >= 0 at the clock of S3, or the documented enables with multicycle constraints if the first fails; the constraint file names each exception. Control: one path that really is longer than its enable allows must make WNS negative | `cores/gba/core_timing.tcl` + Vivado report | CI `bitstream` |
| S7 | P7 | A test program draws mode 0 (text), mode 1/2 (affine), mode 3/4/5 bitmaps, sprites with affine, windows, alpha; the bench hashes the frame buffer words against the golden hash of the first run checked on the board by eye. Control: red/blue swapped -> hash differs | `cores/gba/sim/video/run.sh`, board step B1 | tier 2, board |
| S8 | P8 | A program plays direct sound from a DMA FIFO at a known rate and each PSG channel in turn; the audio samples show the expected frequencies per channel and silence for the others. Control: all channels disabled -> the bench demands silence AND a non-silent run before, so a dead capture fails | `cores/gba/sim/sound/run.sh` | tier 2 |
| S9 | P1b, P6 | Our test program calls the BIOS functions (Div, DivArm, Sqrt, ArcTan2, CpuSet, CpuFastSet, LZ77/Huffman/RLUnComp, BitUnPack, ObjAffineSet, BgAffineSet, Halt, VBlankIntrWait) and compares the results with values computed in the bench's script, not taken from any BIOS. Control: a result changed in the expectation -> FAIL | `cores/gba/sim/bios/run.sh` | tier 2 |
| S10 | P9 | The application loads a ROM into DDR2, finds the save type by string, creates the save on change and reloads it; keypad bits for ten buttons from the C64U's joystick and keyboard. Control: save file removed -> RAM empty and the test says so; two keys swapped -> FAIL | app tests (`ci/apptests.sh`) + `cores/gba/sim/pad/run.sh` | app tests |
| S11 | P6, P7, P8, P9 | Alex's commercial cartridges (one with SRAM, one with Flash, one with EEPROM) play: picture, sound, buttons, a save survives a restart. Hand step, with a photo | board step B2 | board session |

## §3 Decision

Nothing is decided with Alex. **Proposed, coordinator:**

**T1 Gate first:** S2 before any glue. If it reports more than 14,500 LUT for the clean machine, T183 stops and goes to §4 as "does not fit" by
Alex's decision; nothing else is built. If it reports 11,000-14,500, go on with the cuts of P2 1.-2. If it reports less, go.
**T2 Large core, flat, host unchanged,** `cores/gba/mono/` on the pattern of `cores/snes/mono` (T142 D1); lane `large-gba`; `delivery = "cfw"`.
**T3 Memories as P3:** IWRAM, VRAM, BIOS, palette, OAM, line buffers in block RAM; ROM (to 32 MiB), EWRAM (256 KiB) and the saves in DDR2 behind write-through
line caches that take the machine's enable away on a miss; ROM at the core base `0x01000000` (32 MiB), EWRAM at +0x2000000, saves above, the frame buffers at a 1 MiB stride.
**T4 Source base:** the upstream `rtl/` pristine by `tools/vendor_gba.sh`, converted by `tools/gba_gen.py` (GHDL to Verilog, every clock an enable) into a tracked `gen/`, as T142.
Not copied: `gba_savestates.vhd`, `gba_statemanager.vhd`, `reg_savestates.vhd`, `gba_cheats.vhd`, `gba_gpu_colorshade.vhd`, the `_hd` paths (generics/ports tied off),
`sdram.sv`, `ddram.sv`, `pll*`, `GBA.sv`.
**T5 BIOS:** the MIT replacement BIOS built from source, if Alex allows it (Q2) and S9 passes; otherwise the user's original `boot.rom` from `<core folder>/roms/`, no embedded BIOS.
**T6 Picture, sound, input, saves** as T142 D7 and P9: `gba_fb.v` after `nes_pixw.v`, `gba_audio.v`, `gba_pad.v`, `coreapp/cores/gba.cc` after `snes.cc`.
**T7 Verification:** only our own test programs (S4, S5, S7-S9), assembled by a script; board steps by hand with Alex's cartridges.

## §3a Open questions for Alex (one per line, to be asked one at a time, in the order they block)

1. **Q1** Is the synth-only trial of the clean machine (S2: a day on the builder, no core code) the go/no-go gate, and does a result above 14,500 LUT stop the core?
2. **Q2** BIOS: the MIT replacement BIOS (accuracy a non-goal, some sound calls missing) embedded and the user's original optional — or only the user's original?
3. **Q3** Which extras stay out for good so that the fit is measured without them: 2x resolution, shaders, flicker blend, savestates, rewind, cheats, solar sensor/gyro/tilt/rumble?
4. **Q4** The RTC of the Pokemon-class cartridges (GPIO RTC): in v1, or later?
5. **Q5** If the machine is held on DDR2 misses, are frame rate and pitch falling by up to 15 % in the worst games acceptable in v1?
6. **Q6** Key map for the ten buttons on the C64U's joystick and keyboard (A on fire, the rest on keys)?
7. **Q7** Does the S2 trial run on `kewalker/gba-core` (SystemVerilog; machine about 20,800 yosys-LUT, 55-61 tiles) instead of or beside `GBA_MiSTer`?
8. **Q8** Provenance: its author states he inspected MiSTer GBA (GPL-2.0) and does not rule out derivation; do we take a GPL-3.0-only, headerless-file source on that statement, or is the lineage settled with the author first (by you, not on his repository)?
9. **Q9** May a GPL-3.0-only vendored core sit beside our GPL-3.0-or-later glue in one tree and one `.cor` (LICENSING.md has no "-only" row yet)?

## §4 Out

Decided with Alex later; the candidates are the questions above.

## §5 Decisions taken while building

(empty)

---
