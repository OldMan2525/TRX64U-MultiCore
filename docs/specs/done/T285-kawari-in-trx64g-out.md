# T285 — The package carries TRX64 Kawari (`trx64uk.cor`) and no longer carries `trx64g.cor`

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: BUILDING (2026-12-04, Alex; branch t285 built, S1/S4 wait for the CI package run, S5 for the board).
**Repo:** TRX64U-MultiCore — the import pins (`release/imports/`), the import and package code (`ci/imports.py`, `ci/collect.sh`,
`ci/package.sh`, `ci/promote.py`, the ROM check), their tests, the documentation and the wiki page Cores. The Kawari core itself is
built and released in `Jondalar/TRX64-Ultimate-Kawari`; nothing of it is built here.
**Number:** T285 (registry: `TODO.md`).
**Origin:** Alex, 2026-12-04 (translated), after the question what is missing for the Kawari core and TRX64-Ultimate to be current in the
next release: "Then do that for Kawari. And trx64g is out from now on."
**Depends on:** T239.3 D21 (imports by pin), T261 (release form of a pin), T276 (promote: `release.txt`).
**Milestone:** M3.

---

## §1 The problem

- **P1 Kawari is not in the package.** `trx64uk.cor` (TRX64-Ultimate with the VIC-II Kawari) has its own repository and releases
  (v0.2.1, 2026-12-04, with the #189 HDMI fix); its pipeline publishes the pre-releases `uk-<branch>-<sha8>` in the shared builds
  repository `Jondalar/trx64mc-builds` (its `ci/pkg.env` `BUILDS_TAG_PREFIX=uk-`), e.g. `uk-v0.2.1-137d86a0` with `trx64uk.cor`
  (3,637,259 bytes, SHA-256 `3fd5158d…1864`) and `trex_crt.u2a`. This package has no pin for it, so a user gets it only from the Kawari
  repository.
- **P2 `trx64g.cor` goes.** It is pinned at `u18-82fe1b90` (the old Gitea form); TRX64-Ultimate's `fw-main` builds no longer carry it.
  Alex: out from now on. Today the package, the ROM check (T239.1 D44: the part of the C64 character ROM Gideon's application holds),
  `release.txt` (`trx64g strip`), tests and the documentation all name it.
- **P3 cuts across:** the ROM check of a package lets only known ROM windows through (T261 D9 for `trx64u.cor`); `trx64uk.cor` is the
  same TRX64-Ultimate design with another VIC and may carry the same window.

## §2 Scenarios — what proves it is solved

| # | Solves | Scenario | Test | Where it runs |
|---|---|---|---|---|
| S1 | P1 | the package of an `integration` run holds `cores/trx64uk.cor` byte for byte as pinned (SHA-256 of the pin) | the package job's import check (`ci/imports.py` finish) and its log line | CI package |
| S2 | P2 | the package holds no `trx64g.cor`, and no code path, pin or ROM exception names it | grep check in lint (as `tools/check_no_old_core.py`) + the package listing | CI lint, CI package |
| S3 | P1, P2 | the import, collect and promote tests pass with the new pin set | `ci/test_*` that cover `ci/imports.py`, `collect.sh`, `promote.py` | CI lint |
| S4 | P3 | the ROM check passes `trx64uk.cor` with exactly the window it carries, and nothing more | the package job's ROM check line | CI package |
| S5 | P1 | `trx64uk.cor` from the package starts from the host menu on the board | board, Alex (the Kawari .cor is already on the card from its own release) | board session |

## §3 Decision

- **D1 (Alex, 2026-12-04).** Kawari into the package; `trx64g.cor` out of it from now on.
- **D2 (coordinator).** Kawari is pinned in the existing release form: `RELEASE=uk-v0.2.1-137d86a0` of `Jondalar/trx64mc-builds` (the
  builds repository both pipelines share), `COR_FILE=trx64uk.cor`. No `U2A` line: its `trex_crt.u2a` is byte for byte the one the
  `trx64u` pin already ships (SHA-256 `4992891b…3c76`), and `ci/imports.py` refuses a U2A two pins list. `release.txt`: `trx64uk keep`
  (its version is the Kawari release's own).
- **D3 (coordinator, from T261 D9).** If `trx64uk.cor` carries the window of the C64 character ROM its Timewarp font needs, the ROM check
  allows exactly that window for it, as for `trx64u.cor` (Alex, 2026-11-25 on T261 D9, translated: "The C64 ROMs are everywhere on the net
  ... Just carry on with it"). Alex may reverse this.

- **D4 (Alex, 2026-12-05).** 0.3.0 RC3 takes a clean Kawari release v0.2.2 instead of v0.2.1 (answer to the coordinator's question
  which Kawari build goes into RC3, translated: "1, clean version 0.2.2"). v0.2.2 is the content of `uk-main-c14cec99`: TRX64-Ultimate U29 D9
  (port 1's POT comparators no longer crossed, the 1351 axes, T269) and U29 D10 (Mouse Sensitivity default 1, T269 D11). The pin moves to its
  tag build `uk-v0.2.2-<sha8>` once the Kawari session reports it; RC3 waits for that pin.

## §4 Out

- Rebuilding or changing the Kawari core or TRX64-Ultimate from here.
- Removing `trx64g.cor` from cards that already hold it (users and the test board keep what they have).

## §5 Build notes

- **Pin.** `release/imports/trx64uk.pin`, release form: `RELEASE=uk-v0.2.1-137d86a0`, `COR_FILE=trx64uk.cor`, `COR_SIZE=3637259`, `COR_SHA256=3fd5158d...1864`
  (downloaded from `Jondalar/trx64mc-builds` and measured 2026-12-04: `shasum -a 256` and `wc -c` equal the pin; the release's `trex_crt.u2a` is 89,045 bytes with
  SHA-256 `4992891b...3c76`, the one in the `trx64u` pin, so no U2A). `ci/imports.py names` lists `imp-trx64u-*` and `imp-trx64uk-*`, `ci/imports.py u2a` lists only
  `trex_crt.u2a`. `release.txt`: `trx64uk keep`. `ci/imports.py`, `collect.sh`, `package.sh`, `fetch_bits.py`, `order.py`, `promote_package.py` are generic over the pins:
  only their comments named trx64g.
- **ROM check (D3, S4).** `python3 -I tools/check_public_tree.py --allow-trx --files trx64uk.cor` (and the same on the pinned `trx64u.cor`, `fw-main-fde82e26`): clean,
  both without the flag too. Control: the same file with the first 1,000 bytes of the character ROM appended is refused (`holds roms/characters.901225-01.bin`). So
  `trx64uk.cor` carries no window of any private file, and neither does the pinned `trx64u.cor`: no exception is added. The old exception was a `cor=trx64g.cor` tag
  on `basic`, `characters` and `module.bin` in `ci/private.txt` (`COR_ALLOWED` of `tools/check_public_tree.py`); the code never listed `trx64u.cor`, so T261 D9's window
  was not wired. `COR_ALLOWED` is empty now, the tags are out of `ci/private.txt`, and a `.cor` that carries any of the three is refused.
- **trx64g out (S2, S3).** `release/imports/trx64g.pin` and the `trx64g strip` line deleted; the package, collect, fetch, order, imports, prerelease and release-notes
  texts name trx64u and trx64uk; `tools/release_notes_mc.py` no longer writes the "exceptions are inside the TRX64 files" paragraph. `tools/test_promote_package.py`
  and `ci/test_entry_names.py` use trx64uk as the second import (the fixture keeps a `strip` policy so the mechanism stays tested; the repository's policy test
  expects `keep` for both). New: `tools/check_no_trx64g.py` (pin file, `release/imports/*` line, import/collect/package/promote/fetch/release-note code), wired into
  `ci/lint.sh` after `check_no_old_core.py`, selftest plants a pin, a policy line and a package line.
- **Kept on purpose.** The REST code of the core app (`coreapp/src/rest*.cc|h`, `restinput`, `httpreq`, `restsrv`) names trx64g as the reference behaviour of
  Gideon's REST (T268); `start.cc` and `uiapp.cc` comments and `tests/coreapp/test_startfile.cc` describe a foreign start file a user's old `trx64g.cor` leaves (§4: cards
  keep it); `tools/pack_import_cor.sh` and its test are the BIT-form packer (no pin uses it since T239.3 D46; a later cleanup is a decision with Alex). No behaviour
  was removed, so no coreapp unit test was run.
- 2026-12-05 (D4): the pin moves to `uk-v0.2.2-edfc8548` (Kawari tag v0.2.2 on `edfc8548`, the content of `uk-main-c14cec99` plus docs):
  `trx64uk.cor` 3,632,538 bytes, SHA-256 `d7b534e94cae82ef11e6a4886c90c6477ca935d08f2f8b88c6f95a7ca09fda7e`, equal to the line in that
  pre-release's `SHA256SUMS`; its `trex_crt.u2a` is still `4992891b…3c76`, the trx64u pin's, so no U2A line. `python3 ci/test_imports.py`: OK (7 tests).

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: Merged #239; S1, S2 proven 12-04; D4 pin Kawari v0.2.2 (12-05); open: board S5.
- 2026-12-07: the pin moves to `uk-v0.3.0-18f787fa` (Kawari release v0.3.0 on `18f787f`, bitstream `c64uk-778beda1d4d81465`): `trx64uk.cor`
  3,668,602 bytes, SHA-256 `3bf4162e2d86bd209967269635a37cc30937a881bf82e4740bc24e625fd56a49`, the same in the Kawari release and in the builds
  repository's pre-release (read 2026-12-07); its `trex_crt.u2a` is byte for byte the one of the trx64u pin, so the pin still lists no U2A.
  New since v0.2.2 (Kawari session): the board buttons (left and middle = menu, right = reset; issue #265, T195 as their K6) and CI keys;
  not tried on a board yet. Alex 2026-12-07: 0.3.0 waits for this tag and trx64u's.
