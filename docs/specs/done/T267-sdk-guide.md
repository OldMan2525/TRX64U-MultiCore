# T267 — a developer outside this repository gets from zero to a `.cor` of their own core with one guide to the SDK

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS (2026-11-28): the guide is written and its Mac steps ran; the wiki page is not published yet.
**Repo:** TRX64U-MultiCore — documentation only: `docs/dev/sdk-guide.md`, `README.md` §5, the head of `docs/dev/core-app-guide.md`; the wiki page made from the guide.
**Number:** T267 (registry: the table in `TODO.md`).
**Origin:** Alex, 2026-11-28, translated: "The SDK needs a guide too, I think ... best in the wiki and linked in the readme too."
**Depends on:** T239.3 (the SDK, base API 4.0), T261 (the SDK releases of the pipeline).
**Milestone:** M2.

Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)

---

## §1 The problem

- **Who:** a developer outside this repository who builds the app of their own core.
- **What they want:** take the SDK, build the app, check it, pack a `.cor`, start it.
- **What there is today:** the package's `README.md` (a reference of its folders and tools), `api.md` (the contract),
  `docs/dev/core-app-guide.md` (78 KB, a reference, read at SDK 0.4.6 / base 3.4) and `docs/dev/core-guide.md` (the gateware). No page
  gives the path in order; which release to take, which commands run without the RISC-V compiler and what each prints had to be put
  together from those pages and the CI scripts.

Parts:

- **P1** The path from zero to a `.cor`, in order, each step with its command and its expected result, and where each was run.

## §2 Scenarios

```gherkin
Scenario: a person follows the guide from zero to a .cor
  Given a Mac with python3, make, a host C++ compiler and SDL2, and no RISC-V compiler
  When  the commands the guide tags [Mac] run in order in an empty folder
  Then  each prints the result the guide names, and `cor_pack.py check` accepts the .cor (exit 0)
  And   every step that needs the RISC-V compiler or the board says so and names where its facts come from
```

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | The [Mac] steps of the guide, in order, from an empty folder to a checked `.cor` | the steps run on the Mac as listed (§5) | Mac, by hand |

## §3 Decision

- **D1** One page, `docs/dev/sdk-guide.md`, in the style of `docs/manual/`: numbered steps, one command block each, the result after it.
  It points to the package's `README.md` and `api.md` and to the two developer guides instead of repeating them.
- **D2** The worked example is `ddt_novic`, the smallest core with an app of its own (three TOML files, one source file).
- **D3** Each command carries a tag: **[Mac]** ran on the Mac, **[CI]** needs the RISC-V compiler and is the pipeline's command and
  result (`ci/lane.sh`), **[Board]** read from the host application's code.
- **D4** `README.md` §5 links the guide next to the two developer guides; `core-app-guide.md` gets a pointer and one line on the SDK
  version under its title. The coordinator publishes the wiki page.

## §4 Out

- **A starter core as a repository of its own: stage 2.** Alex, 2026-11-28, translated: "I am tempted that we create a starter core as
  a repo that can do nothing except show the menu. But that is stage 2 then." The guide names it as coming, without a link.
- **No rewrite of `core-app-guide.md` for base 4.0** (the brief of 2026-11-28): only the pointer and the version line.
- **The [CI] and [Board] steps are not run for the guide:** the Mac has no RISC-V compiler, and the board is not used.

## §5 Decisions taken while building

- **S1 run (2026-11-28, Mac, SDK `sdk-0.6.0-3624ec20`):** the [Mac] commands of the guide, verbatim, in an empty folder:
  `trx64-sdk-0.6.0.tar.gz: OK`; `sdk 0.6.0`, `base_api 4.0`; `example.menu.bin` 489 bytes; `test_example: ok`; the sparse clone of
  `main` (3624ec2); `out/desc.bin` 507 bytes; `app_build: 0 sizes named in sdk.toml, 76 sources compiled for the core, 1 library sources`;
  menusim (with 6.2) `key F1 -> area 0 tab 0 "Home" row 0`; `test_regs: ok`; rtl_check 1 finding (F2); `ce06145b`; heap
  `libraries keep 0 of 11494288 bytes, 11494288 left`; `ddt_novic.cor: 2308808 bytes`; `cor_pack.py check` exit 0. Not run:
  `make app` and the link (no RISC-V compiler: `make[1]: riscv32-unknown-elf-g++: No such file or directory`), the window of the
  simulator, the board steps.
- **The app image of the Mac run:** `out/app.bin` was record 3 of the published `ddt_novic.cor` of `main-3624ec20` (the pipeline's link
  of the same commit). With `--version 0.1.0-dev+3624ec20` the packed `.cor` is byte for byte the published one, and the record compiled
  from the package outside the repository is byte for byte its record 6.
- **F1: the menu simulator of SDK 0.6.0 does not start from the package.** `tools/sdk_pack.sh` leaves three things out of `menusim/`:
  `tools/core_toml.py` with a `cores/` folder (`tests/coreapp/srclist.sh` runs `core_toml.py lanes`: `srclist: tools/core_toml.py lanes
  failed`), `app/sdkpkg/maps` (`descrec: .../menusim/app/sdkpkg/maps: No such file or directory`) and
  `host-app/software/components/u64_str.h` (`menuctl.cc` includes it). With the three added by hand it ran. The guide says how (6.2).
  Fixed (2026-11-28, branch `sdk-menusim`): `tools/sdk_pack.sh` now puts `tools/core_toml.py`, `app/sdkpkg/maps/*.map.toml` and
  `host-app/software/components/u64_str.h` into `menusim/` and makes the empty `cores/`; `tools/sdk_check.sh` is red when one of them is
  missing and, where SDL2 and a C++ compiler exist, starts `bin/menusim --desc example/app/desc.toml --keys F1 --shot` from the package.
  Run on a Mac-built package: the example and `cores/ddt_novic/app/desc.toml` both give `key F1 -> area 0 tab 0`. When the fix is in a
  published SDK, 6.2 and its three rows in section 11 go.
- **F2: `rtl_check.py` of 0.6.0 reports one finding on `ddt_novic`'s TOML A:** `block geom, property lines (dir r): byte +0x1
  (0x101A0036) has no read in the RTL` (`ddt_regs.v` answers `GEOM_LINES[15:8]`, 0 for 200 lines; the check counts a byte that answers
  the constant 0 as no read). The lane's `tools/toml_a_list.py check ddt_novic` passes. The guide shows both (8.1, 8.2).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: Guide in README + wiki 11-28; menusim fix for the SDK package made, ships with the next SDK (§5 F1).
