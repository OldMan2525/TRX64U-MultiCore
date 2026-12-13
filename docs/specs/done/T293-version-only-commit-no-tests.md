# T293 — A commit that changes only version files runs no tests

**Status:** DONE (2026-12-11): every scenario proven, S2 and S3 by the version-only branch run 48794600056; merged with #313.
**Repo:** TRX64U-MultiCore — CI: the dispatcher (`ci/dispatch.py`) and the matrix (`.github/workflows/matrix.yml`).
**Number:** T293 (registry: the table in `TODO.md`).
**Issue:** [#310](https://github.com/Jondalar/TRX64U-MultiCore/issues/310) (0.3.2 backlog item, Alex 2026-12-11).
**Origin:** Alex, 2026-12-11, while the branch `release-0.3.1` (PR #305: only `bundle.toml`, `host-app/version.toml`, `coreapp/version.toml`,
`contract/version.toml` from 0.3.0 to 0.3.1) ran the SDK lane, the host menu lane, a core lane and the emulator tests (translated): "why we
then run all SDK unit tests and so on again ... I have given up understanding that". Asked whether such a commit needs tests at all, he
answered (translated): "That would make sense, yes".
**Depends on:** T221 (the version files, `ci/version.sh`), T239.5 (the matrix and the dispatcher).
**Milestone:** M3.

---

## §1 The problem

- **Who:** Alex, waiting for a release PR; the CI queue.
- **What happens today:** the version files are compiled into the host menu, the core application and the SDK (the version a display
  shows, the `.cor` manifest). The dispatcher reads them as source changes of those parts and runs their lanes with every unit test,
  the app tests and the emulator tests. For #305 that was about an hour of runs for four changed lines; the content keys of the
  bitstreams do not move (`contract/version.toml` lies outside `host/` for that reason), so no gateware is built.
- **Why it matters:** a release takes two such runs (the version branch, then `integration`) before `main` can promote, and the tests
  prove nothing new: the code they test is the code `integration` already tested; only the version string differs.

Parts: P1 the dispatcher recognises a push whose changed files are all version files; P2 such a push builds what carries the version
(the images and the package, so `main` can promote it) and runs no test job; P3 the summary says why the tests were left out.

## §2 Scenarios — what proves it is solved

| # | Part | Scenario | Proof |
|---|---|---|---|
| S1 | P1 | A push that changes only `bundle.toml`, `host-app/version.toml`, `coreapp/version.toml`, `contract/version.toml` and/or the `version` line of a `core.toml` is recognised as version-only; a push with one more changed line of any file is not | `ci/test_plan_version.py` (plan.py over a throw-away repository), `ci/test_orchestrate.py` (dispatcher) |
| S2 | P2 | Such a push builds the apps and the package with the new version and runs no test job (apptests, unit tests of the lanes, emulator tests); lint still runs | one branch run, its job list |
| S3 | P3 | The run's summary names the rule and the files | the same run's summary page |

## §3 Decision

- **D1 (Alex, 2026-12-11):** a commit that only changes version files runs no tests. Lint stays (it checks the SemVer files,
  `tools/check_versions.py`).

- **D2 (what counts as "a commit"; decided by the coordinator 2026-12-11, a technical rule, Alex informed in the session):** the dispatcher sees the range
  of the push (`ci/plan.py`: the diff, without rename detection, from the base to the head), not one commit. The push is version-only when every
  changed path is a version file that differs in its top-level `version` line alone - one of `bundle.toml`, `host-app/version.toml`,
  `coreapp/version.toml` (its `base_api` is no version bump), `contract/version.toml`, `cores/<id>/core.toml`, a large core's
  `cores/<id>/mono/core.toml` - or documentation, with at least one version file among them. Documentation is an input of the package (`docs/manual/12-roms.md`
  becomes ROMS.txt, manual chapters go into the core deliveries, `LICENSE` and `api.md` into the SDK), so it rides along because the lanes rebuild and pack
  it, not because it is tested. Any other changed path (a code file moved into `docs/` counts as a deletion), a new or removed version file, or no known base makes
  the push ordinary.
- **D3 (which jobs are tests):** off on a version-only push: keys, apptests, sims, the unit tests/comparison/mock-bitstream steps 2, 4, 7, 8-10 of the lanes,
  and the emulator jobs (12). Kept: dispatch, approve, lint (every leg), the lanes' build, bitstream, collect and package steps, update, pre-release. The
  rule is the same switch the push to `main` already has (T239.1 D51, input `tests`), made per run by the dispatcher (output `run_tests`).
- **D5:** the run's summary says what the base is; "the code is the code that run tested" only where the base is the last green run of the branch.
  On a push to `main` or a tag, or a promote run, it makes no claim about lint or builds. On a feature branch the host menu's emulator test is off, so the
  VIC-20 lane is not started for it (`matrix_lanes`).
- **D4:** a push to `main` or a tag runs no test job anyway and `promote` takes the package over; the new rule changes nothing there.

## §4 Deliberately out

- A version-only push still builds every lane and the package (the version is compiled into the apps); skipping builds is not part of this.

## §5 Building

- `ci/plan.py`: `is_version_only`, plan.json key `version_only`. `ci/dispatch.py`: output `run_tests` (false on a version-only plan), `apptests` false, no sim
  leg, summary line naming the rule and the files, lint cells stay lit. `.github/workflows/matrix.yml`: dispatch output `run_tests`; every test gate
  (`inputs.tests`) except the lint job's now also needs `run_tests != 'false'` (a missing output keeps the tests on); header, input description and sims comment updated. `ci/lint.sh` runs the new test.
- Measured (2026-12-11, `nice -n 15`): `python3 -I ci/test_plan_version.py` -> `test_plan_version: ok` (after the review fixes 21 cases, among them mono/core.toml of vc20, base_api change, a move of code into docs, `make()` plan.json `version_only` true/false; first 10: four files, one file, core.toml version line, docs
  beside, docs only (not), plus one source line (not), core.toml sources line (not), version key inside a table (not), new core.toml (not), no change (not));
  `python3 -I ci/test_orchestrate.py` -> `test_orchestrate: ok` incl. ten `T293` lines (the six below plus: a non-green base is named and not claimed tested, a green base is, a push to main claims no lint/build, a host-app branch starts no lane only for host-emu) (run_tests false/no apptests/no sims, lanes+package+lint stay, ordinary
  plan true, docs-only unchanged, summary names rule and files, lint cell lit and test cell not); `orchestrate.py check` ok; matrix.yml parses.
- S2 proven (2026-12-11, push run 48794600056 of `b699d682d`, the version bump to 0.3.2 alone on `t293-version-only-dispatch`): apptests,
  sims and the emulator jobs skipped; in the SDK lane step 2 (unit tests) and both steps 7 skipped, step 6 (build) and the deploys ran; in the host
  menu lane step 2 (unit tests) skipped, step 6 (build) ran; lint (tree, host, sdk) ran.
- S3 proven (same run, summary page, table 2): "No tests on this run (T293): this push changes only version files (bundle.toml,
  host-app/version.toml, coreapp/version.toml, contract/version.toml; a core.toml only in its version line) and documentation. The version is
  compiled into the applications, so they are built and packed. Lint still runs. Base: last green run 48792242516 ...".
