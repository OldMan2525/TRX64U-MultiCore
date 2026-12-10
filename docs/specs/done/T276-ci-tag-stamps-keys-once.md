# T276 — Integration builds the package once; main takes it over and a tag only stamps the version, and a run computes the bitstream keys once

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: PROPOSED (2026-11-30).
**Repo:** TRX64U-MultiCore — the pipeline (`.github/workflows/matrix.yml`, `ci/`); P4 is in the builder repository (`pull/`).
**Number:** T276 (TODO.md table).
**Origin:** Alex, 2026-11-30, after the 0.3.0-rc1/rc2 tag runs (translated): "A tag is meta information. It must not take this
long." - "The version should come from a property, not from the code or the build." - "first the CI is optimised".
**Depends on:** T239.5 (the matrix pipeline, D24, D28, D29), T221 (versions), T239.1 D47 (a release takes the files of its tag build).
**Milestone:** M3.

---

## §1 The problem

Releasing 0.3.0-rc2 took from the merge into `main` to the release about 75 minutes, and nothing was built: every bitstream was in
the cache, the apps came from their cache. Measured on the tag run of `v0.3.0-rc2` (46481301886, 18:10:05 to 18:39:38 UTC, 29.5 min):

| Job (critical path) | Time | Of which |
|---|---|---|
| Dispatcher | 4.0 min | 188 s "Work order": the keys of every bitstream entry (`ci/keys.sh`) |
| Bitstreams: the host | 6.7 min | 174 s "3 Key", 186 s "fetch" |
| Bitstream: c64scpu (one of 19) | 7.9 min | 222 s "3 Key", 222 s "fetch" |
| Lane c64scpu (B) | 4.0 min | 19 s app build (cache), 173 s step 11 "Package" |
| Package, update, pre-release | 4.0 min | |

Beside it, "Whole package: 11 collect" took 8.6 min (220 s entry names, 252 s collect).

Read from the code: every `ci/fetch_bits.sh` call without `FETCH_KEYS` runs `ci/keys.sh` and `ci/imports.py names` again
(`ci/fetch_bits.py:65` `entry_names`). The dispatcher computes the names, then the host job twice (key, fetch), each core's
bitstream job twice, each lane once more (step 11), the collect job once more. The same names, about 3 to 4 minutes each time, five
times on the critical path.

A tag run makes the whole package again, as a branch run does (lanes, bitstreams, package), only to write `X.Y.Z` where the main run
wrote `X.Y.Z-dev+<sha8>`. The version is already a property of the files, not of the code: the app carries a 64-byte field that
`tools/stamp_version.py` overwrites (`TRXVSTAMP`, `TRXHSTAMP`, `TRXBSTAMP`), the `.cor` names it in its header (`"version"`), the update
files and `INSTALL.md` are named and written from it.

The rc1 tag run went the other way: it took the `.cor` of the base's package (T239.5 D24), so the cores showed `0.4.0-dev+834448c2`
(fixed by T239.5 D29, which made the rc2 run repack every core). The TRX64 import `trx64g.cor` still carried `0.3.1-dev+82fe1b90` in rc2.

Parts:

- **P1 Tag = metadata.** A tag run builds and fetches nothing; it stamps the version into the package the main run made of the commit.
- **P1a Main = metadata.** The merge of `integration` into `main` has the tree `integration` was built and tested with (rc2: the
  integration run 15 min and the main run 15.5 min over the same tree `07729bd5`, sequence picture of 2026-11-30); the main run builds it again.
- **P2 Keys once.** A run computes the entry names once; every later job reads them.
- **P3 The imports.** `trx64g.cor` (and any import that is not pinned byte for byte) shows `X.Y.Z` in a release.
- **P4 The builder's slot.** A stopped build's claim holds a build slot until `claim_timeout_h` (11 h); today one stopped NeoGeo build
  halved the builder for the 14 cores of PR #193 (2026-11-30, the claim was removed by hand). Again on 2026-12-01: the c128 build of
  PR #205 failed at once and its claim held the key and a slot (the result was written by hand, Alex: "Ja").
- **P5 Fork builds.** The builder cannot build the gateware of an approved outside commit (a fork's pull request): the scratch job of
  `build.yml` mounts its folders by `${{ }}`, which act_runner 0.6.1 drops (T239.1 §5, open since 2026-11-20). PR #205 (Rick, C128 A/V)
  failed with "scratch mode needs /scratch and /results mounted" (Gitea run 5875, 2026-12-01); its `.cor` was built from the same commit
  pushed as a branch of this repository.

## §2 Scenarios

Agreed with Alex 2026-11-30 ("Passt").

| # | Solves | Scenario | Proof |
|---|---|---|---|
| S1 | P1 | a tag on a `main` commit: the run builds and fetches nothing, stamps the main package, and publishes the pre-release within 5 minutes of the main package; every `.cor`, app, `.txu`, `INSTALL.md` and the zip show `X.Y.Z`; every other byte equals the main package | the next tag run, its report line; a unit test that unstamps the tag package and compares it with the main package |
| S2 | P1a | a merge of `integration` into `main`: the main run builds nothing, it publishes the integration package of the same tree as `main-<sha8>` within minutes; a tag pushed before that waits for it | the next merge into `main`, its run's report line |
| S3 | P1a | a `main` commit without an integration package of its tree (D3): the main run builds as today and its report says why | a unit test of the choice; the report line of such a run when one happens |
| S4 | P2 | a run computes the entry names once, in the dispatcher; no later job runs `ci/keys.sh` | the job logs of a run; a unit test: the names a job reads equal what `ci/keys.sh` prints |
| S5 | P2 | an integration run whose bitstreams are all cached: its time against today's 15 min | the next integration run, its report line |
| S6 | P3 | `trx64g.cor` in a release shows `X.Y.Z` | the next tag run |
| S7 | P4 | a build stopped by hand frees its slot at the next poll | builder unit test (`pull/test_poll.py`) |
| S8 | P5 | an approved outside commit is built in scratch mode: the job gets its scratch folder, its result folder and the host entry read-only | builder unit test (`pull/test_build.py`); a scratch dispatch on the real runner |

## §3 Decisions

- **D1 (Alex, 2026-11-30, translated: "A tag is meta information. It must not take this long." - "The version should come from a
  property, not from the code or the build").** A tag run builds nothing and fetches no bitstream: it takes the package of the tagged
  commit and stamps the version (P1).
- **D2 (Alex, 2026-11-30: "Ja", to: the main run builds nothing either, it takes over the integration package of the same tree).**
  The package is built once, on `integration`; `main` and a tag are metadata on it (P1a). A tag run waits for the main package of its
  commit.
- **D3 (Alex, 2026-11-30: "Ja", to: without an integration package of the same tree the main run builds as today).** A commit made on
  `main` directly, or a tree whose integration package has expired (the artifact `package` is kept 14 days), is built by the main run
  itself; its report names the reason (S3).

- **D4 (Alex, 2026-12-01, translated: "Ok. Do the 2 points - but WITHOUT making the CI 'slower' if possible").** P4 and P5 are built
  and go into the builder's `main`. Neither adds work to a trusted run: P4 reads Gitea's run list only while a claim has no result,
  P5 changes only the scratch job.

## §4 Out

Nothing (Alex, 2026-11-30: "Ja", to: build the whole of it, P1 to P4, nothing left out).

## §5 Build notes

**P2 keys once (built, 2026-11-30; a real run still has to show it).**
- `ci/order.py` writes `entry-names.txt` (env `ENTRY_NAMES_OUT`: the names `ci/keys.sh` printed, then the imports' names) in the dispatcher's work-order step
  (matrix.yml, step "Work order"); the dispatcher uploads it as the artifact `entry-names` (retention 3).
- The jobs `host-bits`, `bits`, `core`, `collect` and `cor.yml` download it and export `FETCH_KEYS` and `CI_ENTRY_NAMES` (a step "Entry names (T276 P2 ...)"); `cor.yml`
  does it only when the artifact exists (a run by hand has no dispatcher and computes as before). `ci/fetch_bits.py` already honoured `FETCH_KEYS`.
- `ci/lib.sh`: `named_keys_on`, `named_key host|aux|core <id>|mono <id>` (strict: `CI_ENTRY_NAMES` set and the entry missing or twice = red). Call sites: `ci/pack_one.sh`
  (lane step 11 of a DFX core: host, core, reference core), and the collect path only when `CI_COLLECT_ONLY` is set too: `ci/bitstream.sh` (aux), `ci/bitstream_layers.sh`
  (host, core, reference core; `ooc_key` is computed only where a build needs it), `ci/bitstream_mono.sh`. `build_core`/`ooc_key` stay for a build. Without `CI_ENTRY_NAMES`
  (dev.sh, the builder, a Mac) everything computes as before.
- `ci/lane.sh package names` copies the downloaded file instead of running `ci/fetch_bits.sh --names` (which would have truncated the file it reads).
- Tests: `ci/test_entry_names.py` (order.py writes names + imports; fetch_bits subsets from the file; named_key incl. the red cases), registered in `ci/lint.sh`;
  `ci/test_keys.sh` item 8: the file order.py writes equals `ci/keys.sh`, and named_key returns every entry's key.
- Only a real run proves: that `ci/keys.sh` runs once (job logs) and the time of S5.


**P1, P1a promote path (built, 2026-11-30; a real run still has to show it).**
- `ci/promote.py find --mode main|tag` (step "Package - take over or build" of the dispatcher, only on a push to main or a v* tag): main = the newest green run of `pipeline.yml` on
  `integration` (push) whose commit has the tree of this commit and which still holds the artifacts `package` and `update`; tag = the run on `main` of the tag's commit, waited
  for (30 s poll, 70 min limit; no run within 3 min = build). Outputs `promote`, `from_run`, `from_sha`, `reason`; one report line in the run summary ("PROMOTE: ..." or
  "BUILD: <reason>", D3/S3). Without a package to take, or when GitHub does not answer, the run builds as before (the D29 path on a tag).
- `ci/dispatch.py --promote yes`: no lane, lint, test, bitstream, package or update (the documentation-only branch of the dispatcher); `ci/order.py` with `PROMOTE=true` keys nothing
  and writes an empty work order and an empty `entry-names.txt`. The dispatcher's timeout is 90 min for the tag's wait; `CI_BASE_COR` is not filled on a promote run.
- Job `promote` (matrix.yml): downloads `package` and `update` of `from_run` (cross-run `download-artifact`), `ci/promote.sh` -> `tools/promote_package.py`, uploads both under the
  same names; `prerelease` needs it (`(package and update) or promote`), `summary` lists it. `sdk-release` does not run (it needs the SDK lane).
- `tools/promote_package.py` (the logic of `tools/release_promote.py`, which has no caller since T239.1 D47 and is left as it is): host app/ELF stamps, `hostrecovery.bin` again a
  copy of the app (gap a), every `.cor` (`cor_pack.retag`: `version` and the app's TRXVSTAMP), the `.txu` again packed, `.cfw`/`.ue2` again made from the updater code of the source
  file and new blobs (gap b: the installer id and the name carry the new version or `main-<sha8>`), `manifest.json` and `SHA256SUMS` as `ci/package.sh` writes them (gap d), tag: `-dev+<sha8>`
  off, main: `-dev+<old>` -> `-dev+<new sha8>` (gap c; also for a core taken from the base's package with an older sha8). A `promoted` object in the manifest names the source. Gate
  inside the job: `tools/check_bundle.py`, `cor_pack.py check` of every `.cor`, every pinned import against its `COR_SHA256`, and the versions against `ci/version.sh` in its tag
  form (a tree that differs from the one the package was built from is red).
- P3: `release/imports/release.txt` (`trx64u keep`, `trx64g strip`; an import not named keeps its bytes); only a tag strips `trx64g.cor`, and only its manifest `version`.
- Defaults the coordinator set (not decisions of Alex): a tag whose main run is red stops red (nothing is released from a red main); `trx64g.cor` shows its own SemVer
  (`0.3.1`, as in 0.2.1) and not the bundle's; the `.cor` bit/app commit fields keep the commit the core was built from. Also a default: a tag waits for the main run to be
  completed (not only for its artifacts), so the pre-release comes a few minutes after the main package, not at the same moment.
- Tests: `tools/test_promote_package.py` (S1: tag and main package promoted, unstamped with the source's own strings, every file equals the source byte for byte; the pinned
  `trx64u.cor` unchanged, `trx64g.cor` `X.Y.Z` on a tag and untouched on main, the policy default keep, the gate passes) and `ci/test_promote.py` (S3: the choice; S2/S1 inputs:
  the dispatcher with `--promote yes` starts nothing, `order.py` with `PROMOTE=true` keys nothing); both in `ci/lint.sh`.
- Only a real run proves: the cross-run artifact download with the job token, tree-id matching against real runs (`head_commit.tree_id`), the 14-day expiry, that the updater
  code of the `.cfw` carries nothing that should change with the commit (it is reused byte for byte; its compile embeds gitinfo), SD/, `unzip.u2a` and the SDK tarball
  showing no commit, S5/S6 and the times of S1/S2.
- **Review 2026-11-30:** no blocking finding. Two fixes after it: a push to `main` waits (up to 70 min, every 30 s) for an integration
  run of the same tree that is still going, instead of building at once (main is often merged before integration finished); every read
  of GitHub's API in a wait is tried three times a poll apart (`ci/promote.py` `polled`). Tests `test_an_integration_run_of_the_tree_still_going_is_waited_for`,
  `test_a_short_api_outage_is_retried` (`ci/test_promote.py`, 13 tests OK). Known: a promoted `main` run publishes no
  `sdk-<version>-<main sha8>` (the integration run of the tree published the SDK).

**P4, P5 the builder (built, 2026-12-01; builder repository, branch `t276-p4`, merged into its `main`).**
- P4: `pull/poll.py` `run_ended`/`end_claim`: a claim whose Gitea build run is completed without a result gets the result rc -1 with the reason (`O_EXCL`, a real
  result is never overwritten) at the next poll; the key and the slot are free (S7, `pull/test_poll.py`).
- P5: one fork slot, one outside build at a time. act_runner 0.6.1 mounts only literal host paths, so the scratch job mounts `pull/fork-slot` as `/fork` (and the
  two lock files): the poll moves the run's `scratch/<run>-<sha8>` into the slot, copies the host entry of a core lane (regular files and plain folders only) and
  writes `.claim`, which `pull/build.sh` checks. The claim records poll-side that it holds the slot; it ends only when its Gitea build run is completed (the
  container is gone) or at the timeout, never because a result file appeared. Then the poll renames the slot to a private path, removes the host copy without
  following a link, and moves the folder back; the harvest takes an entry only when its real path is that folder. Job files (`.claim`, the result) are read
  without following links, regular files only, at most 64 KiB; anything else is "not valid" and fails the build, and no file of the job can stop the poll.
  `collect()` refuses setuid/setgid/sticky files. Accepted (builder README): a running approved job can hold the heavy lock and the slot up to build.yml's
  600 min; the maintainer's approval is the gate.
- Two reviews (2026-12-01): the first found that the first P5 layout (every fork's folders and the whole bitstream cache mounted) let one fork plant entries
  the poll would publish for another; the second found that a job could end its own claim early, stall the poll with a bad file, or race a symlink. Both
  are fixed in the layout above (builder commits `6a87f83`, `c058906`).
- S8 proof on the real runner (2026-12-01): Gitea run 5909 (first layout) and run 5911 (the slot, dispatched by hand from `t276-p4` with a slot prepared as the
  poll prepares it, lane `large:nope`): the job found `/fork/.claim`, fetched the source into `/fork/src`, ran `ci/bitstream_mono.sh` (stopped at the unknown
  lane, as meant) and wrote `{"rc": 1}` into `/fork/results/`. The test folders were removed afterwards. The poll's side is shown by its unit tests.
- Tests: `pull/run_tests.sh` (test_build 10, test_poll 66, test_publish 12, the others unchanged), all OK.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: P1-P3 BUILT, not yet run on GitHub; P4 stale claims, P5 fork builds: builder main (S8 shown); open: first real runs.
