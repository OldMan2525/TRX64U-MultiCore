# T269 — POT X/Y work in the C= cores: a 1351 mouse and paddles on the real port, a USB mouse as a 1351

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS (2026-11-28; 2026-12-04: the USB mouse passed on the board in the c128 and the c64scpu, the real 1351 did not, fixed; 2026-12-05: the real 1351 passed in both, see §5): the other board steps are open; merged in the bundle `integ-1204` (T283 D3).
**Repo:** TRX64U-MultiCore — gateware of the C128, C64SCPU and VC-20 cores plus one shared module in `cores/c64u/` (the VC-20 keeps a copy); the
mouse library of the generic core app (`coreapp/src/mousesink.cc`); no host, no contract change.
**Number:** T269 (registry: the table in `TODO.md`; T268 is taken on branch `fw/u24-ultimate-rest`).
**Origin:** GitHub issue #146 (tester, release 0.2.1, C64 Ultimate, core c128): "POT X/POT Y not recognized, C1351 Mouse not
usable in all related C= cores. Attach the mouse in port 1 as usual, test values with basic, stays 255." Plan of 2026-11-28:
C1. T259 D19 (Alex, 2026-11-28): its gateware goes into the same full build as T259 P6.
**Depends on:** T259 P6 (one full build), T104.1 5.6 (the mouse library), T103 (the paddle ports of the contract).
**Milestone:** M3.

Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)

---

## §1 The problem

A tester plugs a 1351 into port 1, starts the C128 core and reads `PEEK(54297)` / `PEEK(54298)` ($D419/$D41A): always 255.
Paddles and the 1351 do not work in any of our C= cores.

**Why 255, from the code.** The SID model (`vendor/icepi/c64_redip_sid/reDIP-SID/gateware/sid_pot.sv`) runs a 9-bit counter: 256
cycles discharge (`:41` `discharge = pot_cnt[8]`), then 256 cycles count; the POT register loads the count while `pot_charged` is high (a level, `:64`: a line high from the first count cycle reads $00),
or 0xFF when it never does (`:64-68`). `pot_charged` = the comparator of the port CIA 1 selects (`c64_top_c128.v:1081-1084`), synced
in `layer2_c128.v:612`. But nothing ever discharges the port's lines:
- the reDIP wrapper drops the SID's `pot_discharge` (`vendor/icepi/c64_redip_sid.v:239-260` connects only `pot_charged`, `:257`);
- so the top ties it: `c64_top_c128.v:792` `assign pot_dis = 1'b0`;
- and the pin is released anyway: `layer2_c128.v:617` `paddle_dis_en = pin_ctrl[5]`; the app writes PIN_CTRL only as 0x13 / 0x00
  (`cores/c128/app/lib/c128.cc:415`, the datasette), so b5 is never set. `PADDLE_ADJ` is a tie-off (`layer2_c128.v:302,311`).

A 1351 times its answer from the SID's discharge; with no discharge the comparator never reports "charged" in the count phase and
the SID loads 0xFF. A paddle has the same problem (its capacitor is never emptied).

**The cores today:**

| Core | Chip with POT inputs | POT state today |
|---|---|---|
| c128 (both modes) | SID (reDIP, `SID_REDIP`, `core_sources.tcl:78`) | comparators wired, no discharge (above) |
| c64scpu | SID (reDIP, `core_sources.tcl:63`) | the same: `c64_top_c64scpu.v:745` `pot_dis = 0`, `:1033-1036` select, `layer2_c64scpu.v:578` `paddle_dis_en = pin_ctrl[5]` |
| vc20 | VIC 6561, POTX/POTY at $9008/$9009 (`m6561.vhd:454-455` reads the inputs straight) | constant: `vc20_core.vhd:241-242` `i_potx => x"FF"`, `i_poty => x"FF"`; pins tied off `layer2_vc20.v:394-397` |
| c264 | none (TED) | pins tied off `layer2_c264.v:382-385`; nothing to do |
| pet | none | pins tied off `layer2_pet.v:361-364`; nothing to do |
| c64u | not built (no `core.toml`) | — |

**The board path.** The joystick ports' POT lines (pins 5 and 9) are not FPGA pins. The FPGA has four comparator inputs
`PADDLE_CMP[3:0]` (E14, L6, N5, L4, LVCMOS18) and two outputs `PADDLE_DIS` (N22) and `PADDLE_ADJ` (AA20, LVCMOS33): `host/pins.xdc:289-296`,
Gideon's `host/c64u.xdc:213-217,408,418,470-474`. Every core gets them through the contract (`contract/layer2_ports.txt:112,187-190`) and
drives them through `OBUFT`s released while decoupled (`host/top.v:1635-1636`, `cores/c128/mono/top.v:1646-1647`). Measured on the board
(T175, `docs/todo/T175.md:46`, 2026-11-15): idle every CMP bit reads 1, a pin pulled to ground reads 0; of the six settings
(DIS low/high x ADJ released/low/high) only **DIS low + ADJ high** pulled both pot lines of port 2 low; DIS high never did. What DIS
and ADJ are was a hypothesis (TRX64-Ultimate T47 §4.6: DIS high = discharge); this data point does not support it.

**Gideon's design.** His C64 core's VHDL is not in `vendor/gideon` (124 VHDL files, none names a paddle or pot). His software shows the
interface: "Paddle Override" (`software/u64/u64_config.cc:460`), the override bytes `C64_PADDLE_1_X..2_Y` and `C64_MOUSE_EN_1/2` at
`C64_IO_BASE + 0x32-0x37` (`software/system/u64.h:140-145`), written by `JoystickOutput::apply` (`software/io/c64/joystick_output.cc:132-138`)
from a USB mouse paced by `MousePotPacer` (`mouse_pot_pacer.h`). Measured on his core (TRX64-Ultimate T47, 2026-10-08): a USB mouse moves
$D419/$D41A within $00-$7F.

**The USB mouse here.** The host app has USB mouse support (`host-app/software/io/usb/usb_hid.cc:106` `usb_hid_set_mouse1_position`).
The core app's mouse library takes every report (`coreapp/src/mouse_board.cc:38`); a core without a `[mouse]` record drops it
(`coreapp/src/mousesink.cc:80-82`). Only amiga, amiga1200 and zxnext have one. Its `pot1351` backend hands the position to Gideon's
`JoystickOutput` (`mouse_board.cc:22-25`), which writes `C64_IO_BASE + 0x32/0x33`; our host decodes only 0x30/0x31 there
(`host/ultimate_sys.vhd:1195-1199`, the joystick bits to `app_joy1/2`), so a position never reaches a core. The buttons would (0x30).

**Parts:**
- **P1** A real 1351 in port 1 of the SID cores (c128 both modes, c64scpu): the lines are never discharged.
- **P2** Real paddles in port 1 and port 2 of the SID cores: the same path.
- **P3** VC-20: POTX/POTY are constants.
- **P4** A USB mouse as a 1351 in the SID cores: the position has no receiver.
- **P5** What works today keeps working: nothing plugged reads 255; a USB pad's buttons B/X on the POT lines (`vendor/icepi/c64_keyboard.v:383-384`).
- **P7** (Alex, 2026-12-03) The C128 has no row to choose the USB mouse as a 1351, and no way to put it on port 2.
- **P6** Room and timing: the C128 is at Slice 8,122 of 8,150 (99.7 %, `T257` §"Last measured").

## §2 Scenarios — what proves it is solved

Board steps for Alex or the tester (Alex, 2026-11-28: no test benches for this). Alex owns a USB mouse, no paddles and no 1351
(TRX64-Ultimate T47 Q1, 2026-10-03); the real-port steps need the tester's devices (Q5).

| # | Solves | Scenario | Proof (board step) |
|---|---|---|---|
| S1 | P1 | c128 in C64 mode and in C128 mode, 1351 in port 1: `10 PRINT PEEK(54297);PEEK(54298):GOTO 10` shows values that change while the mouse moves, never a constant 255 | board, photo or the tester's report on #146 |
| S2 | P1 | the same on c64scpu | board |
| S3 | P1 | 1351 in port 1, a 1351 program (GEOS with the 1351 input driver) on c128 (C64 mode) and c64scpu: the pointer follows the mouse in both axes without jumps; the left button selects | board |
| S4 | P2 | paddles in port 1 on c128 and c64scpu: the S1 loop runs across the range while each paddle turns; paddles in port 2 read the same from a program that selects port 2 ($DC00 b7, interrupts off) | board |
| S5 | P3 | VC-20, paddles in port 1: `10 PRINT PEEK(36872);PEEK(36873):GOTO 10` follows the paddles | board |
| S6 | P4 | c128 (C64 mode) and c64scpu, a USB mouse and no 1351: the S1 loop changes within $00-$7F; GEOS (1351 driver) moves the pointer; left button selects | board (Alex's USB mouse) |
| S7 | P5 | nothing in port 1: the S1 loop shows a steady value (255 if the empty line stays low, $00 if it rises at once: the level load of `sid_pot.sv:64`, open until measured); a USB pad's B button reads 0 in $D419 while held | board |
| S9 | P7 | c128, F5 Input tab: the row "USB mouse as" (key `USB Mouse`: 1351 Port 1 / 1351 Port 2 / Off, D10) is there once in c128 and c64scpu, default Port 1, saved with the core's settings and read back after a restart | units `c128_usbmouse`, `c64scpu_usbmouse`; ue2emu picture of the tab at 480p / 1080p; board |
| S10 | P7 | a mouse report reaches POT_X1 / POT_Y1 and POT_MODE (b0 on, b1 port 2, b2 left, b3 right button) while the row is on; the host's joystick 1 gets nothing (D10) | units `c128_usbmouse`, `c64scpu_usbmouse`; board: C128 BASIC `PRINT POT(1),POT(2)` changes while the mouse moves |
| S11 | P7 | Off: POT_MODE 0, a held button released, the reports reach neither the pot lines nor the buttons; Port 1 / Port 2 bring them back | units `c128_usbmouse`, `c64scpu_usbmouse`; board |
| S12 | P7 | the generator serves port 2 while POT_MODE b1 is set ("USB mouse as" Port 2), independent of "Joystick ports": SID POT X / Y of port 2 (`POT(3)`, `POT(4)`) follow the mouse, port 1 reads its own comparators; mode off: both ports read the comparators; the value the SID loads is exactly the one written | bench `c128_pot` (cases 6, 7, the range 0..255, no mutant); board |
| S14 | P7 | D10: on the mouse's port every joystick source is masked (pad, physical port's lines, pad pot buttons, keyboard joystick emulation), the buttons drive fire / up there, the other port is untouched, Off masks nothing | bench `c128_pot` case 8 (`mouse_mask`, no mutant); board: a joystick on the mouse's port does nothing, the mouse's buttons select in GEOS |
| S13 | P7 | C64 mode, GEOS (csdb release 190963, D64) with its 1351 driver: the pointer follows the USB mouse in both axes, right direction, left button selects | board (Alex) |
| S8 | P6 | the full build of T259 P6: `=== core c128: WNS` ≥ 0, the same for c64scpu and vc20, no `FAILED` | CI build log |

## §3 Decision

- **Scope (Alex, 2026-11-28, translated): "#146 then only into the 8-bit C= cores, please."** That is the c128, the c64scpu and the vc20;
  the c264 and the pet have no POT inputs (§1), the Amiga and the other cores are out.
- **The USB mouse as a 1351 goes into the same build (Alex, 2026-11-28, translated, on Q2): "Right away, yes."**
- Built without benches, wired and parsed, then the builder (Alex, 2026-11-28, translated: "Just build the stuff in, off to the
  builder. Forget this whole test aria.").

The design as proposed:

- **D1 The SID's discharge drives the port.** A copy of the reDIP wrapper, `cores/c64u/c64_redip_sid_pot.v` (module
  `c64_redip_sid_pot`), identical to `vendor/icepi/c64_redip_sid.v` plus the output `pot_dis` from `sid_api`'s `pot_discharge`. The
  vendor wrapper is host-pinned (`contract/host_pin.txt:241`), so it is not edited. c128 and c64scpu instantiate the copy; `pot_dis`
  is no longer tied to 0. The comparators keep feeding `pot_charged` through the existing CIA 1 select.
- **D2 The pins' behaviour is a register, not a build.** New byte `POT_PINS` in `cores/c64u/c64u_io.v` at 079 (free; the file is
  shared by c128 and c64scpu, not host-pinned): for DIS and for ADJ an enable and a level, once for the discharge phase and once for
  the count phase (8 bits). It replaces PIN_CTRL b5. The core app writes it at the core's start from the core's TOML; changing it is a
  `.cor` re-pack, no Vivado run. First value from the only board data (§1): discharge = DIS low + ADJ high, count = both released.
- **D3 A pot generator for the override.** `POT_MODE` (07A, b0 = port 1 override on) and `POT_X1` / `POT_Y1` (07B/07C). While b0 = 1,
  port 1's `pot_charged` comes from a generator, not the comparators: an 8-bit count of phi2 from the end of the SID's discharge
  phase, `charged = count >= value`. The SID then loads the byte itself, in its own 512-cycle window, the way it reads a real line.
  Lost: a mux on the SID's read data at $D419/$D41A (cheaper by a few LUT, but a value would change outside the SID's window).
- **D4 The mouse library writes the core's registers.** The `pot1351` backend (`coreapp/src/mousesink.cc`) paces with
  `MousePotPacer` and writes the pacer's `potX()`/`potY()` to the registers its `[mouse]` record names (`reg_dx` = POT_X1,
  `reg_dy` = POT_Y1, `reg_btn` = POT_MODE), instead of `usb_hid_set_mouse1_position`. Buttons keep their path (`buttons()`, 0x30).
  `desc_check.cc:167` ("the 1351 uses no register of the core") changes accordingly. c128 and c64scpu `desc.toml` get
  `[mouse] kind = "pot1351"`. Generic library code, no per-core C (T192 D24).
- **D5 VC-20.** The same shared module in a counter mode of its own (the 6561 model has none): a 512-cycle counter on the VIC's phi2
  (256 discharge, 256 count, load on `charged` or 0xFF), port 1's comparators X1/Y1, `vc20_core.vhd` takes the two bytes instead of
  `x"FF"`; `POT_PINS` in the VC-20's register page. No USB-mouse override (no 1351 software base on the VIC-20).
- **D6 One shared module** `cores/c64u/pot_port.v`: port select, generator, phase counter (VC-20 mode by parameter), pin drive
  from `POT_PINS`. Per core: the top's wiring, the register bytes, the TOML A rows (T264 check).
- **D7 Built with T259 P6** in one full build (T259 D19).

- **D8 The USB mouse is a row (Alex, 2026-12-03, translated):** "There is NO option under Input to say 'USB mouse as 1351' ... so I cannot use the USB mouse at all. That works
  with Gideon's 3.15a and 1.2.1 ... it is C++ code in the app, look at what they do and how." and "Build me the C128 core again so that the USB mouse serves as a 1351,
  selectable." (earlier, on the photo of the F5 Input tab: "That makes no sense ... I can neither say USB mouse = 1351, nor which port."). This replaces Q4's "a menu row only
  if Alex asks": he asks. Built for the C128 first (the c64scpu and the VC-20 take it by their TOML later): the generic operation `mouse.mode` (mouse library, `MouseApi::set_enabled`),
  the C128's core setting `USB Mouse` (Off / 1351), group input, default 1351, in `desc.toml` and `c128.cc`. The key is not Gideon's "Mouse Mode": that key belongs to the
  application (`baseset.h`, `desc_check.cc` refuses it in a core).
- **D9 (replaced by D10) The port is the one of "Joystick ports" (parity with Gideon, §5):** his firmware offers no port choice for the mouse; the Joystick Swapper moves the paddle lines (`C64_PADDLE_SWAP`)
  and the joystick lines together. Here too: the mouse's buttons go to the host's joystick 1, which the swap (`c128_joyswap.v`) turns into the core's port 2, and the generator of
  `cores/c128/pot_port.v` follows the same bit (`rg_joy` -> `pot_port2`): Normal = port 1, Swapped = port 2. No new register: POT_MODE stays one bit.

- **D10 The mouse has a port setting of its own (Alex, 2026-12-03, UX, translated):** "Best would be in the settings too: Joystick ports: Normal/Swapped; USB mouse as: 1351 Port 1 / 1351 Port 2 / Off - you understand? And when it is a port, then the joystick must 'logically' not be read from it".
  This replaces D9's "the mouse's port follows Joystick ports". The setting `USB mouse as` has the values `1351 Port 1`, `1351 Port 2`, `Off`, independent of `Joystick ports`; the same name, place and values in every core with the 1351 mouse (c128, c64scpu; the VC-20 has none, D5; R4).
  The generator's port is chosen by the app (POT_MODE, a bit for port 2), no longer by the joystick swap bit. On the mouse's port every joystick source is masked (USB pad, keyboard joystick emulation, the physical port's digital and pot lines, the pad's pot buttons); only the mouse drives it (left = fire, right = up). The other port keeps the joystick as configured; mouse and joystick on the same port: the mouse wins. Built 2026-12-03 (architect's answers): the setting `USB Mouse` / "USB mouse as" = `1351 Port 1` | `1351 Port 2` | `Off` (the order of the operation `mouse.mode` 0 / 1 / 2, default Port 1) in c128 and c64scpu; the mouse library writes the buttons into the byte it already owns, `reg_btn` = POT_MODE (b0 on, b1 port 2, b2 left button = fire, b3 right button = up; 4 bits in `c64u_io.v`, no new SDK field for them; `coreapp/api_lock.toml` changes only by D8's `MouseApi.set_enabled` and `op mouse.mode`, the unreleased 4.1 headers), and no longer into the host's joystick 1 (`MousePots::buttons` stays for a sink that names no register); the generator's port is POT_MODE b1 (`pot_port` input `port2`, c64scpu's `cores/c64u/pot_port.v` has it now too); the masks are the module `mouse_mask` (in the two `pot_port.v`) between the joystick sources and `c64_keyboard` in `c64_top_c128.v` / `c64_top_c64scpu.v`: bits 0-6 of the mouse's port (lines, the pad's pot buttons) cleared, the keyboard's joystick emulation of that port off, then the buttons OR-ed; bits 7-9 (the pad's overlay / reset chords) stay; `vendor/icepi/c64_keyboard.v` is untouched. `c64_keyboard`'s own `joy_invert` (flags[7]) is not read by these cores. The stored value of the old two-value row (Off / 1351) reads as another entry now (before any release).
- **D11 The default of "Mouse Sensitivity" is 1 in the c128 and c64scpu (Alex via the #146 tester, 2026-12-05):** asked which default he wants for the USB mouse speed, the tester answered "1" (earlier: "The sensitivity of USB mouse is too high, 1 is the ideal (USB MODE ONLY)"). Both cores declare the row themselves, as the Amiga cores do (§5, 2026-12-05).


### Open questions for Alex

1. ~~Q1~~ Taken: DIS low + ADJ high (T175 data); a `.cor` re-pack changes it without a Vivado run.
2. ~~Q2~~ Answered (Alex, 2026-11-28, translated): "Right away, yes." The USB mouse as a 1351 (D3, D4) is in this build.
3. ~~Q3~~ Answered by the scope (Alex, 2026-11-28, translated): "#146 then only into the 8-bit C= cores, please." The VC-20 is one: D5 is in.
4. ~~Q4~~ Taken: on automatically while a USB mouse is plugged, as Gideon's firmware does (`C64_MOUSE_EN_1`); a menu row only if Alex asks.
5. Q5: the real-port steps (S1-S5) need a 1351 and paddles: the #146 tester's devices; Alex checks the USB mouse (S6).

## §4 Out (to decide with Alex)

- c264 and pet: the machines have no POT inputs; nothing is built.
- `trx64u.cor` and `trx64g.cor`: not built in this repository.
- ~~USB mouse on port 2~~ (2026-12-03, D10 builds it: the setting "USB mouse as"; before, D9: the C128's mouse follows "Joystick ports"; the c64scpu and the VC-20 stay port 1). Overriding port 2 independent of the swap: not built (Gideon has none).
- The mouse wheel as a pointer axis (Gideon's mode "Mouse", `usb_hid.cc:1604-1613`) and the modes Cursor / Mouse + Cursor / Mouse + Wheel: the mouse library hands the sink only dx, dy and the
  buttons; our menus are keys only, so a mouse that is not a 1351 does nothing (Off). To decide with Alex.
- A real paddle or 1351 in the physical port 2 with "Joystick ports" Swapped: the comparators are not exchanged (only the generator and the joystick lines follow the swap; Gideon's `C64_PADDLE_SWAP` is not read).
- Scaling a paddle's range: the board's comparator threshold is not the SID's; values are shown as measured.
- A real SID in a socket on the same lines (T37): who discharges then is not handled.
- The diag core's paddle measurement (T175 S4) as a precondition: not needed, D2 makes the pins a register.

## §5 Decisions taken while building

Built on branch `t269` (from `t259-p5`), 2026-11-28, without benches (Alex, 2026-11-28). Checks run, each green: yosys `read_verilog -sv -noautowire`
of every changed Verilog file (with and without `TAPE`) and an elaboration of `pot_port` in both modes; GHDL analyse and elaboration of the VC-20's VHDL
(`--std=08`, `vc20_regs.vhd` also `--std=93c`; `vic20.vhd` does not analyse in 93c before this change either); `c++ -fsyntax-only` with the flags of
`tests/coreapp/run.sh` of `mousesink.cc`, `desc_check.cc`, `mouse_exports.cc`, `engines.cc`, `c128.cc`, `c64scpu.cc`, `vc20.cc` (each app's `drvtab.h`)
and of `mouse_board.cc` (FreeRTOS headers of `vendor/gideon`, `__riscv_xlen` and `reent.h` stubbed); `tools/check_d24.py`; `tools/check_core_names.py`;
`tools/toml_a_list.py check` and `tools/toml_a_gen.py check` for c128 (214 bytes), c64scpu (97), vc20 (42); `tools/sdk_api.py check` (hash unchanged);
`tools/descrec.py compile` of the three `desc.toml`.

Where the two new modules live: not in `cores/common`, which is in the `shared:` section of `host/layers.txt` (a new file there changes the
host pin, T94 D13, and would route the host again). `c64_redip_sid_pot.v` and `pot_port.v` are in `cores/c64u/` (the C64U source tree
c128 and c64scpu read in place, in both cores' keys); the VC-20 keeps its own copy, `cores/vc20/pot_port.v` (T164 3a: copies, not
links; its key covers `cores/vc20`). `tools/host_pin.sh --check`: the host is unchanged. `tests/rtl_check/test_rtl_check.py` still names
17 / 15 / 7 blocks for c128 / c64scpu / vc20; `rtl_check` now reports 20 / 16 / 8 (the c128 count was off before T269), the test is not changed here because its group would run and its vc20 case is red on integration already; its group runs only when `tools/rtl_check.py` or `tests/rtl_check` change.

What was built:
- **D1** `cores/c64u/c64_redip_sid_pot.v`: the vendor text with the output `pot_dis` (`:60`) = `sid_api` `pot_discharge` (`:263`). c128
  `c64_top_c128.v:804-825`, c64scpu `c64_top_c64scpu.v:757-778` instantiate it; `assign pot_dis = 1'b0` is gone. `vendor/icepi/c64_redip_sid.v` is unchanged.
- **D2** `cores/c64u/c64u_io.v:134,255-258,415-418`: POT_PINS 079 (reset 0), POT_MODE 07A (b0, reset 0), POT_X1 / POT_Y1 07B / 07C (reset 0xFF), all
  read back. POT_PINS: b0 DIS driven, b1 DIS level, b2 ADJ driven, b3 ADJ level in the discharge phase, b4-b7 the same in the count phase. The pins
  follow it in layer 2 (`pot_pins`, `pot_port.v:91`; c128 `layer2_c128.v:615`, c64scpu `layer2_c64scpu.v:576`), so PIN_CTRL b5 is no longer read by
  these cores and PADDLE_ADJ left the tie-off (`tie_ff` W 330 -> 328, 337 -> 335). The first value 0x0D (Q1) is a `[[reset_write]]` in each `desc.toml`
  (c128 `:83`, c64scpu `:58`, vc20 `:313`) and `reset_writes` in the compiled descriptors (`c128.cc:1207`, `c64scpu.cc:462`, `vc20.cc:294`).
- **D3** `pot_port.v:40-63` (VC20 = 0) in the tops (c128 `:1090`, c64scpu `:1042`): the generator counts the SID's own strobe
  (`vic_phi2_n && !vic_stall`), held at 0 in the discharge phase; charged = g > value. From the code (`sid_api.sv` `start`, `sid_core.sv` `voice_cycle`,
  `sid_pot.sv`): the SID samples two clocks after the strobe, g is then its count + 1, so it loads exactly the value. Derived, not measured. POT_X1 /
  POT_Y1 are taken in the discharge phase only, so a value never changes while the SID counts. Comparators, CIA 1 PA6/PA7 select and the USB pad's POT
  buttons are as before (P5).
- **D4** The mouse library. A pot1351 record names the three registers or none (`desc_check.cc:167-171`). With registers, `mouse_sink_pace`
  (`mousesink.cc:36` `pot_pace`) asks the board's `MousePotLines` (`mousesink.h:33`) for the two values, writes POT_X1 / POT_Y1 when they change or
  when the override turns on, then POT_MODE b0 = 1 while a mouse is registered (Q4: `usb_hid_get_active_mouse_interfaces`, the rule of Gideon's
  `C64_MOUSE_EN_1`), 0 when none is. The board side `mouse_board.cc:36` holds its own `MousePotPacer` (position x 2, `MOUSE_POT_COUNTS_PER_STEP`) and
  advances it only when the library writes, so two writes a driver can see between two of its reads stay inside one pacing window. A record with no
  register keeps the old path (`MousePots::position` -> `usb_hid_set_mouse1_position`): TRX64-Ultimate's trx64u and the library's existing tests
  (`cores/amiga*/app/tests/test_mouselib.cc`, `test_desc.cc`) see no change. Buttons unchanged (`MousePots::buttons`, 0x30). `mouse_api.h`: comments only.
  `[mouse] kind = "pot1351"` (c128 `desc.toml:89`, c64scpu `:64`) and the same spec in the compiled descriptors; the mouse library in `sdk.toml`
  (c128 `:65`, c64scpu `:60`); TOML A block `pot` (c128 `gateware.toml:125`, c64scpu `:111`).
  - Decided while building: c128 and c64scpu run their own service (`c128.service`, `c64scpu.service`, 20 ms), not `media.poll`, so the service calls
    `mouse_sink_pace(c)` (`c128.cc:1064`, `c64scpu.cc:374`), as `zxnext.cc` does. The values change at most every 20 ms; the pacer allows 63 counts in
    any 24 ms, so two writes in a row share one window: about 63 pot counts per 40 ms, some 60 % of the fastest pointer on Gideon's firmware.
  - What follows from the library: every USB mouse report of these cores goes to the 1351 (the mouse makes no cursor keys there any more), and the base
    adds the F7 rows Mouse Sensitivity and Mouse Acceleration (`baseset.cc` `wanted`: a core with a mouse record).
- **D5** `pot_port.v:64-88` (VC20 = 1) in `layer2_vc20.v:343` on sys_clk: a 9-bit counter on the rising edge of the 6561's phi2 (`vc20_core.vhd`
  `pot_cyc`, `o_p2h` `:241`, `:372`), port 1's comparators X / Y, the values into `i_potx` / `i_poty` (`:250`). POT_PINS at 0x0B4 (`vc20_regs.vhd:154,195`,
  the generated constant `R_POT_POT_PINS`, `gateware.toml:218`); the pin drive `layer2_vc20.v:347`.
- **D6** One file `cores/c64u/pot_port.v`, two modules: `pot_port` in the machine's clock, `pot_pins` in the clock of POT_PINS (the register needs no
  synchronizer; the phase crosses in two flip-flops).
- Source lists: `core_sources.tcl` of c128 and c64scpu (core read and `l2_v`) and of vc20; `rtl_check_sources.tcl` of c128 and c64scpu; the file lists of
  the C128 and C64SCPU machine benches and their regenerated `tb_*_ports.vh` / `tb_*_inst.vh` (the c64scpu generator also added the missing `scpu_fast`).

Not proven:
- Every board step, S1-S7. The generator's exact load value is read from the SID model, not measured.
- S7: with the discharge on, an empty port reads 255 only if its line stays below the threshold for the 256 count cycles. T175 measured idle 1 without
  a discharge; what pulls the line up, and how fast, is not known. If an empty port reads low, the count-phase bits of POT_PINS are the place (a re-pack).
- Room and timing (P6, the C128 at Slice 99.7 %): four register bytes with read-back, the generator and the pin drive; no estimate (Alex: none). S8 is
  the full build of T259 P6.
- `tests/rtl_check/test_rtl_check.py` counts the blocks of c128 (17), c64scpu (15), vc20 (7): each has one block more now. That optional group runs only
  when `tools/rtl_check.py` or `tests/rtl_check` change; not updated, not run.
- Not run (Alex: no tests): the native units, the render bench, ue2emu (the two new F7 rows), the RISC-V build, the benches.
- The `ifndef SID_REDIP` path (trx_sid): its `pot_dis` drives the generator as well; no core builds it.
- 2026-12-02 (T277): the C128 reads its own copy `cores/c128/pot_port.v` (TRX64-Ultimate U29 D8, port 1's two lines crossed on the board,
  #146); the c64scpu still reads `cores/c64u/pot_port.v`, the VC-20 its `cores/vc20/pot_port.v`, both in the old order until their pass.
  Reversed on 2026-12-04: the cross was a misreading, see "2026-12-04: tester board pass of the USB mouse" below; the file is the order of `cores/c64u/pot_port.v` again.

### 2026-12-03 (D8, D9): Gideon's USB mouse, compared, and what was built for the C128

Gideon's software (`vendor/gideon/software`, the code that runs in 3.15a / 1.2.1):
- Settings, group "Joystick Settings" (`u64/u64_config.cc:3187-3200`): "Joystick Input" = CFG_JOYSWAP (Normal / Swapped / WASD ..., `:281`, `:392`), "Paddle Override" (`:460`, en/dis, default
  Enabled) = `C64_PADDLE_EN` (`:1305`), "Mouse Mode" (`:396`: Cursor / Mouse / Mouse + Cursor / Mouse + Wheel, default Mouse; modes `io/usb/hid_decoder.h:333-336`), "Mouse Sensitivity" (1..16, 8, `:397`),
  "Mouse Acceleration" (Off / Adaptive, `:398`), the wheel rows (`:399-400`), "Menu Mouse Navigation", and the two info rows "USB Mouse" / "USB Mouse HID Mode" (`:402-403`).
- Port: always port 1. `usb_hid_set_mouse1_position` (`io/usb/usb_hid.cc:81`) multiplies the position by 2 (`MOUSE_POT_COUNTS_PER_STEP`, `:79`) and calls `JoystickOutput::setMousePosition`; the pacer
  (`io/c64/joystick_output.cc`, `mouse_pot_pacer.h`) writes `C64_PADDLE_1_X/Y` (`:132-135`, regs 0x32/0x33) and `C64_MOUSE_EN_1` = a USB mouse is registered (`joystick_output.cc:136`; `usb_hid.cc:337`). The buttons
  are the port-1 joystick output (`usb_hid.cc:1675-1681`, left = fire 0x10, right = 0x01, middle = 0x02). There is no setting for the mouse's port: "Joystick Input: Swapped" sets `C64_PADDLE_SWAP =
  CFG_JOYSWAP & 1` (`u64_config.cc:1306`; the gateware that reads it is not in the tree) and swaps the joystick lines (`:1313`), so the mouse moves to port 2 with it.
- Mode: Cursor sends the motion to the cursor keys only; every other mode feeds the pointer (`hid_decoder.h:431-448`); Mouse also steers the pointer with the wheel (`usb_hid.cc:1604-1613`), Mouse + Wheel
  gives the wheel to the joystick output (`:1619`). Sensitivity and acceleration scale the report before any of this (`:1462`, `:1497`).
Here before this change: motion, buttons, pacing (position x 2, `MousePotPacer`) and the on-while-plugged rule were as Gideon's (§5 above); what was missing was the row: the C128 declares no
`mouse_driver` capability, so the application's "Mouse Mode" (`baseset.cc:24`) is not offered, and nothing else switched the mouse. Sensitivity and acceleration rows were already there (`base.mouse_sens`, `base.mouse_accel`).
Built: D8 (row `USB Mouse`, `mouse.mode`: `engines.cc`, `mousesink.cc` `g_on`, `mouse_api.h` `set_enabled` appended; `sdk_api.py update`, `ops_amiga1200.txt` +1 line), D9 (`pot_port.v` input `port2`,
the generator `gen1` / `gen2`; `layer2_c128.v:729` `.pot_port2(rg_joy)`, the port added through `c64_core_c128.v`, `c64_top_c128.v`, the generated `tb_c128_*.vh`).

### 2026-12-03 (D10): the port setting, the masks, and the Y report

Built as D10 says (architect's answers 1-3). Tests: bench `cores/c128/sim/run_pot.sh` (`tb_pot.v` case 8 = `mouse_mask`: port 1 / port 2 / off, the buttons, the emulation, the other port untouched; cases 6 / 7 now take the port from POT_MODE b1), units `c128_usbmouse`, `c64scpu_usbmouse` (three values, the POT_MODE byte, nothing to the host's joystick 1), goldens (`menu_`, `keywalk_`, `ids_` of c128 and c64scpu, `ops_amiga1200.txt`: `mouse.mode` = Port 1 | Port 2 | Off). Not built in a full Vivado run here (the pipeline does it); the c64scpu's `pot_port.v` has no bench of its own (its generator is the c128's, diffed line by line, the old comparator order kept).
Y bug (board 2026-12-03, X moves, Y does not): the write path (app `wr` -> `c64u_io.v` page 0, the same clock, no toggle) and the report path were read and show no asymmetry; the HID parsing of `usb_hid.cc` (our copy against `vendor/gideon`: the same decoder, X and Y through the same `HidReport::getValueFromData`, the same sensitivity / acceleration, the same `MousePotPacer` axes). The cause is NOT found; the BASIC check on the board (`PRINT POT(1),POT(2)` while the mouse moves up / down) tells whether POT Y moves at all.
Review of the D10 diff (one agent): comments of both `pot_port.v` corrected, the held mouse button is dropped while no mouse is plugged (`pot_pace`; units cover unplug / replug). Known and accepted: on the mouse's port the pad's bits 4-6 are masked, so a pad's reset / overlay chord (needs bits 4-6) does not fire from that pad, and a pad Y held there still switches to keyboard control; `mouse_mask` of c64scpu (`cores/c64u/pot_port.v`) is the same text as the c128's (benched there) but has no sim of its own. UX review: no ue2emu pictures yet (the pictures need the RISC-V app images of both cores, not built by an agent); static check: both rows are identical (label, values, group, order after "Joystick ports").

### 2026-12-03 (D10, Y report): the register path and the SID, simulated; no cause in them

Board (c128.cor dd5af9e4, run 47123152796, C64 mode, "USB mouse as" = 1351 Port 1, BASIC with CIA 1 IRQ off, PA = $5F then $9F, POTX = PEEK(54297), POTY = PEEK(54298)): only PA6-POTY and PA7-POTX ever move, always the same number in the same frame (35/35, 55/55, 101/101, 113/113); PA6-POTX and PA7-POTY stay 255; JOY 31. GEOS 64 2.0 (1351 driver): left/right works, up/down does not.
Simulated, the real parts: bench `c128_pot` case 9 (`cores/c128/sim/tb_pot.v`, run `sh cores/c128/sim/run_pot.sh` from the repository root, Verilator): the application's write sequence of `mousesink.cc pot_pace` (POT_X1 0x07B, POT_Y1 0x07C, POT_MODE 0x07A, one byte each, a one-clock `we`) into the real `c64u_io`, its three outputs into `pot_port` (the wiring of `c64_top_c128.v:1096`), the real `c64_redip_sid_pot` (sid_api, sid_pot), CIA 1 PA selected as the BASIC test did (DDRA $FF, PA $5F / $9F), POTX / POTY read at $D419 / $D41A. Result, all PASS: port 1 mode x = 35, y = 90 gives PA6 POTX 35 / POTY 90 and PA7 255 / 255; port 2 mode x = 101, y = 12 gives PA7 101 / 12 and PA6 255 / 255. The board pattern is NOT reproduced. Read line by line and found symmetric: `c64u_io.v:257-259` (decode), `layer2_c128.v:417/729` and `c64_core_c128.v:548` (names), `pot_port.v:48-61` (vx/vy, gx/gy, charged[0] = X, charged[1] = Y), `c64_redip_sid_pot.v` `.pot_charged({pot_y, pot_x})`, `sid_api.sv` $19 = xy[0], $1A = xy[1], `sid_pot.sv` `pot.xy[i] <= pot_cnt` from `charged[i]`; the app: `c128.cc:1211` {X1, Y1, MODE}, generated `DRV_pot_pot_x1/y1/mode_ADDR` = 0x101A0079 + 2 / 3 / 1, `mousesink.cc:36-80`, `mouse_board.cc:36-60` (x and y through the same pacer), `usb_hid.cc:1591` (motion_x, motion_y in that order).
Not covered by the bench and so still open: the real CPU / CIA bus timing of the read (the bench reads at a fixed phase), the board's empty-port comparator lines with POT_PINS 0x31 (modelled as never charging), what GEOS selects in $DC00. The whole-machine bench needs the C128 ROMs and GHDL (not on this Mac). Next board step that separates the cases: read POT_MODE / POT_X1 / POT_Y1 back (`rd` of 0x07A-0x07C, REST or the core app) while the mouse moves, and repeat the BASIC test with the mouse unplugged.

### 2026-12-03 (D10, Y report): cause found in the whole machine - the SID wrapper answers the CPU's read from the previous access

Bench: the whole C128 core (`c64_core_c128`: real 8502, CIA 1, MMU, arbiter, reDIP SID wrapper, `pot_port`), synthetic ROM (`tools/gen_c128_test.py potm1 potm2 potr1 potr2`, no ROM image), C64 mode, `sh cores/c128/sim/run_machine.sh potm1 potm2 potr1 potr2` from the repository root in `trx64-sim-env` (the generic `run_machine.sh` build). The program is the BASIC test and the GEOS variants: DDRA $FF / PA $5F and $9F, DDRA $C0 / PA $40 and $80, DDRA $00; after each a wait of ~5000 cycles, then `lda $D419`, `lda $D41A`. `potm1` / `potm2`: POT_MODE / POT_X1 / POT_Y1 on the core's inputs (port 1 x 35 y 90, port 2 x 101 y 12; the register path into those inputs is case 9 of `c128_pot`). `potr1` / `potr2`: generator off, a real 1351 on the comparator lines (`+CMPX1= +CMPY1= +CMPX2= +CMPY2=`: the line goes high N machine cycles after `pot_dis` falls; X1 on `pot_cmp[1]`, Y1 `[0]`, X2 `[2]`, Y2 `[3]`).
- **Red before the fix, all four programs.** `potm1` ($D419 / $D41A per variant): 00/35, 00/ff, 00/35, 00/ff, 00/35 instead of 35/90, ff/ff, 35/90, ff/ff, 35/90. `potm2`: 00/ff, 00/65, 00/ff, 00/65 ... (x of port 2 in POTY, POTX 0). `potr1`: 00/ff everywhere. So a read of $D419 returns 0 (or the byte of the last SID write: $0F after `sta $D418`) and a read of $D41A returns POTX; the Y value never reaches the CPU. With `+POTTRACE` (`POTRD` lines): the SID's own POT registers are right (`sid1_pot 23 5a` = 35 / 90, select lines right, `cia1_pa_out` / DDRA as written) at the same moment the CPU latches 0.
- **Cause.** `cores/c64u/c64_redip_sid_pot.v` (the vendor wrapper text, `vendor/icepi/c64_redip_sid.v:229-233`): `addr_latched = clk_phi ? addr : addr_r` (and cen, we, din). The 8502 takes its data (`cpu6510_c128.v` `din_r <= din` at `phi2_n`) and `sid_api` latches its access (`op_*`, `sid_api.sv:163`) in the first clock where `clk_phi` is already 0 (`vicii_c128.v:457` `phi2_n = phi2_cycle && !phi_gen[0] && phi_phase_start[0]`). There the wrapper hands the SID `addr_r` / `cen_r`, which are updated only at that same edge (`:211-217`), i.e. the access BEFORE; `sid_api` `r = bus_i.phi2 & ...` (`:133`) is also 0 (phi2 = clk_phi). So the SID answers with its bus value (`dbus_value`: what it returned or was written last) instead of the register: a read of $D41A showed the value of the $D419 read before it. Measured at the `phi2_n` clock of `sta $D418`: latched address $09, cs not selected, `op_valid` 0, `op_reg` $09 - the write's own access is not the one the SID latches. Real 1351 and generator share this path, so both fail the same way; the tester's real 1351 (T277) is the same fault.
- **Fix.** `c64_redip_sid_pot.v`: `ph = clk_phi || phi2_n`; cen / we / addr / din are `ph ? bus : *_r` and `bus_phi2` of `sid_api` is `ph`. In the `phi2_n` clock the bus still is the current access (the arbiter changes it after that edge), so the SID sees the access the CPU takes its data from. Same module for c64scpu (instantiated by `c64_top_c64scpu.v`), so it is fixed there too; its `pot_port.v` comparator order is untouched.
- **Green after the fix:** `potm1`, `potm2`, `potr1`, `potr2` PASS (all five CIA variants, both ports, X != Y, the other port reads 255 / 255); `op_valid` 1, `op_reg` $18, `op_data` $0F for `sta $D418`; `run_pot.sh` (cases 1-9, D10 masks and buttons) PASS; `run_machine.sh boot c64mode fast` PASS. The generator's D10 joystick mask is not touched by this change.
- **Not checked:** the board (c128.cor of the pipeline run); the other machine programs of `run_machine.sh` (`z80back`, `iec`, `cache_*` ...) and the c64scpu's own benches were not run; the effect of the fix on the SID's audio (writes were taken from the previous access before) is not measured, only that the access latched by `sid_api` is now the CPU's own. A SID that is read at $D41B / $D41C (OSC3 / ENV3) was returning the same stale bus value before the fix.

### 2026-12-04: board pass of the Y fix (c128)

Board (Alex, 2026-12-04): `c128.cor` 9f2ae851 and `c64scpu.cor` acb66491 from run 47201245471 (`t269-mouse-fix` at 739f92aea, the SID wrapper fix
80c0a947a), "USB mouse as" = 1351 Port 1. Alex (translated): "So the mouse works, in BASIC, in the Bios [read as GEOS, the step asked for] and sound via the SID".
- Proven in the c128: both axes reach the CPU (the Y report of 2026-12-03 is gone) in BASIC and in GEOS with its 1351 driver: S6 and S13 for the c128.
  The SID still plays after the wrapper change (the open point "effect of the fix on the SID's audio" above, heard, not measured).
- c64scpu SID sound (the same wrapper, `c64_top_c64scpu.v:757`): board 2026-12-04, `c64scpu.cor` acb66491, Alex (translated): "I was still to
  test the SID on the SCPU: all good!" (speed not named).
- Still open on the board: S6 on c64scpu (the USB mouse there, not reported), S1-S5 and S7 (a real 1351, paddles, the VC-20, an empty port),
  S9 (ue2emu pictures), S11, S12 (port 2), S14; S8 is the bundle's build.
- Review of the bundle (one agent, 2026-12-04): PASS; the wrapper is used only by c128 and c64scpu (not c64u, c64ref, vc20 or the host).
- c64scpu did not synthesize in the bundle run 47354091983 (`[Synth 8-439] module 'mouse_mask' not found`), and c128 was built there
  with the old SID wrapper: the merge of `host-room` into `integ-1204` (5bd98a2df) took `cores/c64u` from `host-room` with the host's
  files and so rolled back D10's and the SID fix's changes to `cores/c64u` (`pot_port.v`, `c64_redip_sid_pot.v`, `c64u_io.v`,
  `c64u_cw.vh`). A first fix (a copy of `mouse_mask` for c64scpu, 2c5640ea5) only moved the error (`port2` missing, run 47375374735).
  Fixed by restoring `cores/c64u` to the bundle's state before the merge (4338246a8) and dropping the copy; `cores/c64u` is read only by
  c128 and c64scpu (their keys move, both are built again), not by the host or the reference core.
- Merged with T283 into the bundle branch `integ-1204` (T283 D3, Alex 2026-12-04: "test the other pink branches, merge everything integrated, build everything once").

### 2026-12-04: tester board pass of the USB mouse; the real 1351 (c128 swapped axes, c64scpu none), fixed

Board (tester Elrondo46, #146, translated from his English): `c128.cor` a43795083a94f89c and `c64scpu.cor` 6b24ba6456e0bd1d from integration run
47389547209 (package 43c44afd).
- "Okay in USB mouse C128 and SCPU is Okay, default speed is too high" (the default Mouse Sensitivity 8 is Gideon's; the row "Mouse sensitivity"
  1-16 is in F5, input group, added by the application to every core with a `[mouse]` section, `coreapp/src/baseset.cc:23-28` and `base_ui.inc`: not changed).
- "In 1351 X and Y are just inverted, X is Y and Y is X (this is nearly good) just invert it. The speed is also OK. (C128)"
- "In SCPU mode 1351 is not here at all."
- Scenarios: S6 passed on c64scpu (USB mouse, tester) and on c128 (tester as well); S1 and S3 on c128: axes swapped, fixed, board open; S2 and S3 on
  c64scpu: no reading, fixed, board open.
- Cause 1 (c128, axes swapped): the cross in `cores/c128/pot_port.v` (T277, U29 D8) was derived from board readings of 2026-12-02 taken while the SID
  wrapper bug (§5 "the SID wrapper answers the CPU's read from the previous access") still made a read of $D41A return the POT X register. The uncrossed
  order (PADDLE_CMP[0] = X1, [1] = Y1) is shown by: (a) 2026-12-01 the diag core read the 1351 in port 1 as X 79..186, Y 71..184 in that order; (b) 2026-12-02
  GEOS 128 on the uncrossed core with the wrapper bug: "Only horizontal move of the mouse moves vertically", i.e. the X register (CMP[0]) shown in Y, so
  horizontal motion is on CMP[0]; (c) 2026-12-04 with the wrapper fixed and the cross in: X and Y swapped.
- Cause 2 (c64scpu, no reading): POT_PINS started at 0x0D; the C128 uses 0x31 (DIS driven low in the discharge, high in the count, ADJ released), the
  setting the diag core read a 1351 with (T277 D7) and the C128 now reads the 1351 with. The c64scpu's comparator order (`cores/c64u/pot_port.v`) was already uncrossed.
- Changed: `cores/c128/pot_port.v` (the lines of `cores/c64u/pot_port.v`: header comment, `cmp` port comment, `charged[0]`/`charged[1]`, the VC-20-mode detects;
  comment states the new truth); `cores/c128/sim/tb_pot.v:6-7,113` (`setN` puts X1 Y1 X2 Y2 on lines 0..3); `cores/c64scpu/app/desc.toml:56-60`
  and `cores/c64scpu/app/lib/c64scpu.cc:461-464` (POT_PINS 0x0D -> 0x31, comments as the C128's).
- Run: `sh cores/c128/sim/run_pot.sh` (Verilator): `PASS tb_pot`, `PASS run_pot` (case 9 e.g. `PASS case9 port 1 mode, PA6: POT X: got 35 expected 35`).
  `CA_GROUP=c64scpu CA_UNITS="c64scpu c64scpu_desc c64scpu_usbmouse" tests/coreapp/run.sh`: `test_c64scpu: 380 checks, 0 failed`, `test_desc: 147 checks, 0 failed`,
  `test_usbmouse: 29 checks, 0 failed`. No unit or golden asserted 0x0D. Not run: RISC-V build, Vivado, other benches.
- TRX64-Ultimate's U29 D8 crossed the same lines in its own `pot_port.v`; that repository is not changed from here (the coordinator tells its session).
- Not proven: board (the c128 and c64scpu need a new .cor; the tester's 1351 decides).

### 2026-12-05: tester board pass of the real 1351 after the fix: passed in the c128 and the c64scpu

Board (tester Elrondo46, #146): `c128.cor` 586e5cc520c395b3 and `c64scpu.cor` 1343d99504e59658 from integration run 47446101351 (package 3da24215,
PR #242). Asked: the real 1351 with "USB mouse as" = Off, in port 1 and port 2, in both cores, does the pointer follow in both axes.
- "All test passed correctly for the 2 cores with 1351 pure and USB (Thanks for old Hardware)".
- "NOTE: The sensitivity of USB mouse is too high, 1 is the ideal (USB MODE ONLY)". He found the row; it is the same row, scale and configuration key
  (0x5D, the host's USB driver) as the Amiga cores' own "Mouse sensitivity" (`coreapp/src/mousesink.cc:134`, `baseset.cc:215`). The default stays 8 (Gideon's).
- Scenarios: S3 passed on c128 and c64scpu (port 1 and port 2, the tester's 1351 program); S1 and S2 (the PEEK loop itself) not reported in this pass,
  the pointer following in both axes needs the POT values to change; S6 passed again (USB).

### 2026-12-05: Mouse sensitivity default 1 in c128 and c64scpu (D11)

Alex via the #146 tester, 2026-12-05: the default of "Mouse sensitivity" in `c128` and `c64scpu` is 1 (the base row's is 8, range 1-16, config key 0x5D).
- How: each core declares its own row like the Amiga's (`cores/amiga/app/desc.toml:124-131`): `cores/c128/app/desc.toml` and `cores/c64scpu/app/desc.toml`, right after "USB mouse as"
  (key "Mouse Sensitivity", group "input", values "1".."16", `default = 0`, `base = 1`, `apply = "mouse.sens"`), and the same `Setting` in `c128.cc` / `c64scpu.cc` (`settings[]`, which descgen
  compares with the TOML). The operation `mouse.sens` is generic (`coreapp/src/engines.cc:201`, the mouse library's `set_sensitivity`, the same library `mouse.mode` uses); `desc_check.cc:341` accepts the own row,
  `baseset.cc` `wanted()` does not add the base row (declared key). The base "Mouse Acceleration" row is still added by the application. No change in `coreapp/` or `uicore/`.
- Proof: `CA_GROUP=c128` and `CA_GROUP=c64scpu` `tests/coreapp/run.sh`: `test_usbmouse: 39 checks, 0 failed` each (row once, 16 values, base 1, default "1", group input, apply mouse.sens; `ops_set` of the default
  leaves `mouse_sink_scaling(0x5D)` = 1), `descgen` and `test_desc` 0 failed with the menu, id and keywalk goldens regenerated for the new row.
- Not proven: board (needs new .cor; the tester's USB mouse decides).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: 12-05: real 1351 + USB mouse pass c128, c64scpu (tester); open: paddles, VC-20, S1/S2 PEEK loop. paddles and VC-20 not tried (no paddles here); the 1351 passes on c128 and c64scpu.
