# T300 — The application tests of a branch finish in a few minutes and stop at the first red test

**Status:** PROPOSED (2026-12-13, Alex). Being built on branch `t300-fast-apptests`.
**Repo:** TRX64U-MultiCore. Parts: CI (`ci/apptests.sh`, `.github/workflows/apptests.yml`, `matrix.yml`), the test harness (`tests/ctlcache.sh`, a compiler wrapper)
and the dev loop (`tools/dev.sh test`).
**Number:** T300 (registry: `TODO.md`).
**Origin:** Alex, 2026-12-13, about 02:30 (translated): "Why does this happen all the time? Code can be checked deterministically ... Why does no small script
check: what did I change, did I adapt the right tests?"; "it takes quite long too, doesn't it?"; "Then rebuild it, please." Before that, the same night: "run as
few tests as needed, keep the pipeline steps lean, parallelize what can be parallelized, do not iterate over the CI."
**Depends on:** T100 D13/D14 (tests as cached units), T174 (tiers, `tools/dev.sh`), T239.5 D25 (the first red job ends the run).
**Milestone:** M3.

---

## §1 The problem

A push of branch #336 (T297, host code only) went red in the apptests job. The job then ran 8 more minutes before the run stopped. The same tests
before the push (`tools/dev.sh test`, the same tier as the CI's branch run) took 528 s. Measured 2026-12-13:

| | CI branch run (49045283685) | `tools/dev.sh test` on the builder |
|---|---|---|
| hostapp | 56 s (red), 32 units run, 0 from the cache | 166 s, 49 run, 11 from the cache |
| coreapp | 199 s, 67 run, 0 from the cache | 223 s, 55 run, 12 from the cache |
| coreapp:cross, loader | 14 s, 7 s | 25 s, 7 s |
| after the red suite | the other suites, then the render benches: 8 min to the cancel | - |

- **P1 The CI's test cache is never found on a branch.** The apptests job logs `Cache not found for input keys: ci-cache-apptests-<sha>, ci-cache-apptests-`.
  A GitHub cache can be restored only from the run's own branch or the default branch (`main`). `main` runs no tests (T239.1 D51), so no cache exists
  for a branch to restore: every branch run builds and runs every unit of every touched suite.
- **P2 A change of host code runs the core application suites in full.** `host/app` is in the shared input list of every suite (`ci/apptests.sh`
  `common`), so coreapp, coreapp:cross and loader run. With no unit cache (P1), each of their units runs again, although none of them reads the changed file.
- **P3 Every unit compiles its sources again.** A unit is one `c++ ... -o test a.cc b.cc ...` line; `host_core.cc`, `cor.cc`, `cfw.cc` and the rest are
  compiled once per unit that links them. Most of the 166 s of hostapp are the compiler.
- **P4 The suites run one after the other.** hostapp, coreapp, coreapp:cross and loader read nothing of each other; only the negative controls run in parallel.
- **P5 A red suite does not stop the job.** The other suites and the render benches still run; D25 cancels the run only when the job ends.

## §2 Scenarios

```gherkin
Scenario: S1 (P1, P2) a branch run finds the test cache of integration
  Given the last green integration run left its test cache
  When  a branch that changes only host code is pushed
  Then  the apptests job restores that cache, and every unit whose reads are unchanged comes from it ("from the cache N" > 0 in every suite);
        the core application suites run no unit that reads only core application files
```
Proof: one CI branch run after the merge, its apptests log (the restore line and the `units (dyn)` lines).

```gherkin
Scenario: S2 (P3) a source is compiled once per run
  Given several units link the same source with the same flags
  When  the suite runs with no cache
  Then  the source is compiled once; the other units take the object; a unit's key and verdict are the same as before
```
Proof: `tools/dev.sh test` on the builder on T297's tree, compiler cache statistics (hits) in the log; the unit lines PASS as before.

```gherkin
Scenario: S3 (P4) the suites run side by side
  Given a branch touches hostapp, coreapp, coreapp:cross and loader
  When  the tests run
  Then  the four suites run at the same time; the job takes as long as the longest suite, not the sum; each suite's output stays readable
```
Proof: `tools/dev.sh test` on T297's tree: total time against 528 s.

```gherkin
Scenario: S4 (P5) the first red suite ends the job
  Given one suite goes red
  Then  the other suites are stopped and the job ends red within seconds (D25 then cancels the run); the red suite's log is printed in full
```
Proof: a branch-local unit change that fails, run once with `tools/dev.sh test`, the job's end time.

```gherkin
Scenario: S5 the measured result
  Then  `tools/dev.sh test` on T297's tree (cold cache) takes at most 3 minutes, and a second run with nothing changed at most 1 minute
```
Proof: the two `dev.sh test` lines in §5.

## §3 Decisions

Technical choices, made by the coordinator (Alex, 2026-12-13: "rebuild it"); Alex may revise any of them.
- **D1 (P1):** the test cache travels as an artifact: the apptests job of a green integration run uploads its cache folder; a branch run downloads it from the
  last green integration run before the tests and uploads its own. No repository setting (the default branch) changes.
- **D2 (P3):** a compiler wrapper splits a multi-source build into one compile per source through `ccache` (in the build image, 4.5.1), then links; the key of
  a unit (its `-MM` list) is computed as before. The compiler cache lives for the run (CI) or in `/ccache` (dev loop).
- **D3 (P4):** `ci/apptests.sh` starts the touched suites in parallel, each with its output in a file, printed whole when it ends; the control jobs are shared out.
- **D4 (P5):** the first red suite kills the others and the job ends red at once.
- **D5 (P2):** no change to the suite lists: with the cache found (D1), a core application unit that reads no changed file comes from the cache.

## §4 Out

- The render benches and the emulator scripts keep their own rules (T174 D2.6, D2.8).
- No new test tier, no change to what a PASS means.

## §5 While building
