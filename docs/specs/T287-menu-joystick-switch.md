# T287 — The menus are keyboard menus: a joystick moves them only when the host's F8 setting allows it

**Status:** PROPOSED (2026-12-06, Alex).
**Repo:** TRX64U-MultiCore. Host app (`host-app/`): the F8 row, the stored value, its own menu input. Hand-over page
(`coreapp/src/handover.h`, shared by host and core apps): the value for the core. Generic core app (`coreapp/src/`) and the SDK
apps: reading it. TRX64-Ultimate firmware (`trx64u.cor`, `trx64uk.cor`): reading it too (contract change on both sides).
**Number:** T287.
**Origin:** Alex, 2026-12-06 (translated): "Why does our menu take the joystick as INPUT! I never wanted that, that is how Gideon
does it, but I don't want it, it is a keyboard menu (native, P7 and USB)." Then: "Can we make that settable with a global parameter in
the host under F8 (Allow Joystick navigation in Menu on/off)? And then all cores + host read the toggle?"
**Depends on:** nothing. Related: #258 (an Amiga mouse in a joystick port drives the menu).
**Milestone:** M2.

---

## §1 The problem

- **Who.** A person in the host menu or in a core's menu, with a joystick, a mouse or a paddle in a control port.
- **What they want.** The menus answer the keyboard only: the native matrix, the P7 keyboard and USB.
- **What happens today.**
  - Both apps read keys through our copy of Gideon's `Keyboard_C64` (`host-app/software/io/c64/keyboard_c64.cc`,
    `getch_nowait` in `coreapp/src/run.cc:80`).
  - Its `scan()` reads joystick port 2 before the keyboard. Up/down/left/right become cursor keys, fire becomes RETURN
    (`keyboard_c64.cc:265-300`). On the U64 II it also reads the other port (`:301`).
  - While a joystick line is low, the scan takes the joystick and not the keyboard.
  - An Amiga mouse pulls the same lines with every movement, so the menu runs off on its own (#258).
- **What exists already.** `Keyboard_C64::set_keyboard_only(true)` skips every joystick read (`keyboard_c64.h:52, 75`, our
  modification, PROVENANCE). The core app sets it only during a diag test (T175, `joystick_menu()` in `coreapp/src/run.cc:942`,
  `menu_input = "keyboard"`). The host app never sets it.
- **Parts.**
  - **P1** The setting: one host F8 row, On/Off, stored with the host's settings.
  - **P2** The host menu follows it.
  - **P3** The value reaches every core app: a new field of the hand-over page.
  - **P4** The generic core app and the SDK apps follow it, and an old host's page without the field reads as Off.
  - **P5** `trx64u` and `trx64uk` follow it (TRX64-Ultimate firmware, contract `docs/contracts/trx64u-firmware-handover.md`).
  - **P6** The diag test's `menu_input = "keyboard"` (T175) still wins while a test runs.

## §2 Scenarios

| # | Solves | Scenario | Test (bench / board step) | Where it runs |
|---|---|---|---|---|
| S1 | P1 | F8 shows the row `Joystick in menus` with Off (default) and On; the value survives a restart of the host | host app emulator pictures (ux-review) and a unit test of the stored value | `tests/hostapp`, ue2emu |
| S2 | P2 | Off: a joystick held up or fire pressed in either port does not move the host menu, the keyboard does (native, USB); On: the joystick moves it as today | unit test of `scan()` with the flag over a joystick row; board step | `tests/hostapp`, board |
| S3 | P3 | The host writes the field at every core start; `handover_menu_joystick()` gives it back; a page without the field (older host, noise) gives Off | unit test of the hand-over functions | `tests/coreapp` |
| S4 | P4 | A core app started with Off ignores the joystick in its menu, with On it follows it; the same for an SDK core (C128, A1200) | unit test of the start path; board step on one core of each kind | `tests/coreapp`, board |
| S5 | P4 | Off, an Amiga mouse in port 1 of the A500, moved: the menu does not move (#258) | board step (Alex, the mouse) | board |
| S6 | P5 | trx64u and trx64uk with Off: the joystick does not move their menu | board step after the FW session's build | board |
| S7 | P6 | A diag test with `menu_input = "keyboard"` keeps the joystick off while it runs, also with On; after the test the F8 value is back | unit test of `joystick_menu()` | `tests/coreapp` |

## §3 Decision

- **D1 (Alex, 2026-12-06).** One global setting in the host's F8, On/Off; the host and every core read it.
- **D2 (coordinator).** Default Off: Alex never wanted the joystick in the menu.
- **D3 (coordinator).** Transport: a field after `host_version` in `struct Handover`, with its own check word mixed with `sum`
  and `id_sum` like the config and the time fields. Older readers ignore it; a block without it reads as Off.
- **D4 (coordinator).** No new scan code: the apps call the existing `set_keyboard_only()`. The diag test's switch (T175)
  sets it for the test and gives back the F8 value afterwards.

## §4 Out

- The keyboard as a joystick in games (`MATRIX_WASD_TO_JOY`, `hw_keyboard_joystick`): a game feature, untouched.
- A per-core value under F7: Alex asked for one global setting.

## §5 Built

Nothing.
