# CI measurement and verification

## Audit refresh: 17 November 2026

The baseline is the latest **30 consecutive Verify runs**, created between
6 November 13:45:25 UTC and 17 November 01:53:47 UTC, at or before
[run 43998985809](https://github.com/tinkertanker/tapplet/actions/runs/43998985809).
The oldest is [42228065060](https://github.com/tinkertanker/tapplet/actions/runs/42228065060).
There are 13 PR, 11 scheduled and 6 push runs: 21 succeeded, 4 failed and 5
were cancelled. Every run is attempt 1. This is a workload baseline, not a
controlled before/after experiment.

Durations below come from the complete attempt-specific Jobs API inventory
(`actions/runs/<id>/attempts/1/jobs?per_page=100`). Job runtime is completion
minus start, including setup, cleanup and cancelled work; it is neither CPU
time nor billed time. Skipped jobs are excluded. One cancelled workflow,
42229788471, has no jobs and no measured runtime. Percentile 90 is nearest rank.

| Job | Executed jobs | Median | p90 | Total runner-minutes |
| --- | ---: | ---: | ---: | ---: |
| `changes` | 29 | 6s | 8s | 2.93 |
| `node` | 29 | 121s | 215s | 99.48 |
| `ipad` | 23 | 384s | 450s | 142.18 |
| `ipad-ui` | 16 | 1133.5s | 1423s | 305.98 |
| `deploy-api` | 6 | 24s | 27s | 1.68 |

Total: **448.17 macOS minutes (81.2%) and 104.10 Linux minutes**. The repository
is public, and these are standard GitHub-hosted `macos-15` / `ubuntu-latest`
runners. [GitHub's billing rules](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
make this compute free. Reducing it saves capacity and waiting time, not a
GitHub runner invoice. Artifact storage and Xcode Cloud usage are separate;
neither actual billing nor Xcode Cloud build usage was available for this audit.

Workflow creation to last executed job completion, including queues and job
dependencies, has median/p90 **531/1125s for PRs**, **1112/1672s for pushes**
(5 with jobs), and **1175/1441s for schedules**. These include failed and
cancelled runs; they are not successful-feedback or PR-to-merge latency claims.
The sample is small and mixes code changes, label events and nightly work.

Installed dependencies hit 28/29 times. Restore took a median 2s; the single
`npm ci` took 5s. Browser/OS installation took median 43s, p90 142s, with a
1652s cancelled outlier. Full Node verification plus dry-run build took median
63s across 27 executions. Native setup/build/unit steps took median 34/50/260s;
the UI test step took 1075.5s. The existing bounded parallel runner and exact
dependency cache already address the earlier Node bottlenecks.

### Proposal and safety boundaries

The [OpenClaw article](https://vincent.build/openclaw-ci-cost-reduction/) and
its [pinned workflow](https://github.com/openclaw/openclaw/blob/a7d05c7af04aa17ac57c994da238d0c60f058ca6/.github/workflows/ci.yml)
support measuring before selecting work. Its `ci-changed-scope.mjs` returns
full scope when diff resolution fails; its much larger deterministic planner,
runner providers and sponsored-compute savings are not Tapplet measurements.
The learned selector is observational, not permission to skip tests.

1. **Repair coverage before optimising it.** The native matcher misses
   `services/api/src/briefLimits.json`, which `apps/ipad/project.yml` bundles
   and `GuidedBrief.swift` reads. Preserve the full Node suite, all existing job
   names, native Release/unit commands, and UI label/nightly/manual policy.
   Unknown paths or unavailable diffs must select full native coverage under
   that policy; do not infer that an unrecognised input is irrelevant.
2. **Recover useful failure evidence.** In run 43331081697 the diagnostics step
   exited 149. Its retained `devices-after.json` says the selected iPad was
   `Shutdown`; `simulator-launch.log` says process spawn failed because it was
   not booted. Do not reboot it or retry a failed test to manufacture a pass.
   Collect host evidence and skip only the impossible simulator-log command.
3. **Balance the existing two Node slots.** Measure starting the slow browser
   and API suites first, leaving all eight checks and the build intact. Keep
   the change only if paired full-suite runs improve wall time without an
   unacceptable CPU cost. No new test selector, runtime or cache is needed.
4. **Qualify Xcode Cloud filtering separately.** Audit the live trigger and
   propose an inclusion rule for `apps/ipad/**` plus the bundled limits JSON;
   test API-only, docs-only, native, shared-resource, rename and mixed changes.
   Settings changes and any paid runs require explicit approval. No live
   trigger state or projected Xcode Cloud dollar saving is claimed here.

Do not skip unchanged nightlies: ten scheduled runs on the current source SHA
include both failures and passes. Do not weaken
`testOptionalBlankAnswerHasOneSkip`; its intermittent failure has a separate
owner. Native preboot overlap was tried and reverted in commit
[`eb93ff6`](https://github.com/tinkertanker/tapplet/commit/eb93ff6b63c0515a5f0b92a4c70dfa52de66217d)
because contention slowed the builds. Do not repeat it without a controlled
Mac experiment. Test deletion, sharding, browser-cache addition and Node
path-based omission are not justified by this baseline.

The branch-rules API returned an empty list, but classic branch-protection
inspection returned HTTP 403. This does **not** prove there are no required
checks. No check name or repository setting is to change. Paid Mac runs,
pushes, PRs, merges and settings changes remain approval-gated.

### Native safeguards implemented locally

`ipad-changes.sh` now checks the bundled limits before the API-only exclusion.
It skips only known non-native owners; unrecognised inputs select native jobs.
The diff must succeed before it can select nothing. NUL-delimited filenames
and disabled rename detection preserve both sides of a move, including a
native input moved into `docs/`. Nightly/manual selection and the existing UI
label policy stay intact. This may **increase** native compute for inputs the
old allowlist silently missed; it is a coverage repair, not a saving claim.

`ipad-diagnostics.sh` records the simulator's state and collects host simulator
logs even when that device has shut down. It runs the device's `log show` only
when booted. Individual diagnostic errors retain stderr and emit warnings;
the preceding `xcodebuild` failure still fails the job. The two-minute limit,
xcresult upload, seven-day retention and every native assertion are unchanged.

Verification on Linux: `node --test scripts/ci.test.mjs` first failed both
cases against the extracted original workflow commands (missed bundled JSON;
exit 149 on Shutdown), then passed after the fixes. It uses real disposable
Git histories for both push and PR diffs, renamed inputs, unusual filenames,
unknown inputs, missing base and failed diff. The diagnostics boundary is
simulated for Shutdown, Booted and a logging-command failure; retained files
and warnings are asserted. This is **not** a macOS integration test.
`npm test` passed all 77 results with zero skips; Bash syntax and actionlint
1.7.12 passed. The subsequently authorised native qualification is below.

### Native qualification: 17 November 2026

The user approved one `mac.medium` satellite, without uploads or settings
changes. Validation used Xcode 26.3 (17C529), iOS Simulator SDK 26.2, an iPad
Pro 13-inch (M5), and checksum-verified XcodeGen 2.44.1. Before generation, all
92 mirrored native/CI input files matched the orb's committed source. The
retained evidence records its exact revision; only this documentation changed
after the run.

| Operation | Outcome | Wall time |
| --- | --- | ---: |
| Unsigned generic iOS Release build | `BUILD SUCCEEDED`, exit 0 | 15s |
| Debug `TappletTests` | 78 passed; 0 failures/skips; exit 0 | 51s |
| Debug `TappletUITests` | 18 passed; 0 failures/skips; exit 0 | 346s |
| Fixed diagnostics, Booted device | Both log sources retained; exit 0 | 14s |
| Original diagnostics, Shutdown device | Reproduced exit 149 | — |
| Fixed diagnostics, Shutdown device | Host logs retained; exit 0 | 1s |

Both xcresult summaries independently report the counts above. The unchanged
`testOptionalBlankAnswerHasOneSkip` passed in 40.485s without retry flags or
assertion changes. Diagnostics left the selected device in its starting state
in both cases, and emitted no collection warnings. The Shutdown path recorded
why device-side `log show` cannot run, rather than rebooting the device.

The native commands used project `apps/ipad/Tapplet.xcodeproj`, scheme
`Tapplet`, the existing configurations/test-target filters and loopback API
URL, with `CODE_SIGNING_ALLOWED=NO`. Validation-only overrides were `-jobs 2`
and `COMPILER_INDEX_STORE_ENABLE=NO`. DerivedData was isolated at
`apps/ipad/.derived-data/ci-device` and `apps/ipad/.derived-data/ci-simulator`.
The unit and UI commands ran sequentially on the same satellite; unlike
separate GitHub jobs they shared simulator/build state. These times prove
execution, **not** a hosted native speedup. Swap remained at zero.

Full commands, logs, both xcresult bundles, summaries, checksums and real
Booted/Shutdown diagnostics were copied back to
`.amp/in/orb-backup/mac-validation/tapplet-validation/`. The satellite was
stopped after preserving that evidence. No signing credentials were installed,
no builds were published, and repository/Xcode Cloud settings were unchanged.

### Full-suite ordering experiment

Three paired runs used the same two-vCPU Linux orb (about 4 GB RAM), Node
22.23.5, locked dependencies and installed Chromium/WebKit. The check inventory
was identical on both sides: 75 repository, 481 API, 13 model and 20 browser
test results, both typechecks, both corpus checks and the dry-run API build.
Each pair ran longest-first then the old order, with no suites running
concurrently across trials. An initial old-order run took 81.48s and is
reported separately as warm-up, not included in the paired medians. The two
new CI regression tests were added to `npm test` after this comparison.

| Pair | Old order wall | Longest-first wall | Old CPU user + system | Longest-first CPU user + system |
| --- | ---: | ---: | ---: | ---: |
| 1 | 74.23s | 64.11s | 78.24s | 77.30s |
| 2 | 76.50s | 65.63s | 80.12s | 79.01s |
| 3 | 73.55s | 66.00s | 78.20s | 80.08s |
| Median | **74.23s** | **65.63s** | **78.24s** | **79.01s** |

The measured wall-time saving is **8.60s (11.6%)**. Median CPU time increased
0.77s (1.0%), so this is better overlap, not less computational work. The
runner count and two-command ceiling did not change. Browser tests start
earlier instead of forming the last long tail; type errors can consequently
appear later. All checks still finish and any failure still fails verification.
The existing process-isolation and ephemeral-port reasoning below still applies.

Reproduce the pair after installing CI's locked dependencies and browsers:

```sh
/usr/bin/time -p node scripts/run-checks.mjs eval:browser:test api:test test eval:model:test api:typecheck eval:typecheck examples:validate eval:artifacts api:build
/usr/bin/time -p node scripts/run-checks.mjs test api:test api:typecheck eval:typecheck examples:validate eval:artifacts eval:model:test eval:browser:test api:build
```

The final `npm run verify -- api:build`, including both new CI regression
tests, exited 0 in **66.22s**: 77 repository, 481 API (18 files), 13 model and
20 browser results passed with zero skips, alongside both typechecks, both
corpus checks and the API build. A script-inventory comparison confirmed
that reordering removed no check. Actionlint and `git diff --check` passed.

These are local measurements, not a prediction of hosted p50/p90 or native
speedup. After an authorised PR run, compare Node
verification separately from browser setup and cache misses; confirm all named
checks appear. Retain nightly/full manual validation and compare equivalent
commits before attributing any whole-workflow saving to this change.

## Existing verification runner

`npm run verify` runs the same eight checks listed in `package.json`, with at
most two npm commands active (one on a single-core host). CI appends the API
dry-run build with `npm run verify -- api:build`. Commands retain their own
test workers, isolation, browsers, timeouts and typechecker settings.

Every command finishes even if another fails; any non-zero exit, signal or
failure to launch fails the aggregate. This replaces fail-fast ordering, not
the checks themselves. Output streams live, followed by a per-command timing
table in the log and GitHub job summary. A slow failure can therefore take
longer to report overall, but the run retains all available check results.

## Baseline: 30 consecutive GitHub runs

Measured on 4 November 2026, covering 17 October–3 November: 8 PR runs, 4 pushes
and 18 schedules. The Jobs API supplies step durations and job creation/start
timestamps. Queue time below is **job creation to start**, excluding dependency
waits and any delay before GitHub creates a scheduled run. Native jobs were
created a median 8 seconds after workflow creation, after `changes` completed.

| Measurement | Samples | Median | Range |
| --- | ---: | ---: | ---: |
| Node queue | 30 | 3s | 2–4s |
| Node job, including setup and cleanup | 30 | 144s | 116–200s |
| Installed-dependency restore | 30 | 2s | 0–7s |
| `npm ci` on installed-cache misses | 3 | 7s | 7–8s |
| Playwright browser and OS dependency install | 30 | 42s | 32–85s |
| Original serial `verify` | 30 | 90.5s | 70–104s |
| API dry-run build | 30 | 2s | 1–2s |
| Native queue | 26 | 4s | 2–366s |
| Native setup action | 26 | 34s | 9–78s |
| Unsigned device Release build | 26 | 48s | 27–58s |
| Debug unit-test step (build + launch + tests) | 26 | 260s | 129–615s |
| UI queue | 20 | 3.5s | 2–366s |
| UI setup action | 20 | 38.5s | 14–93s |
| UI test step (build + launch + tests) | 20 | 842s | 551–1048s |
| Whole UI job | 20 | 917s | 617–1118s |

The installed-dependency cache hit **27/30** times: 7/8 PRs, 3/4 pushes and
17/18 schedules. Hits are identified by the skipped `npm ci` step, corroborated
by cache-hit logs. Both extant caches are on `refs/heads/master`: approximately
90 MB installed dependencies and 100 MB npm downloads. Master already seeds
the cache; no additional seeding job is warranted. The last installed-cache
miss, [run 40594651510](https://github.com/tinkertanker/tapplet/actions/runs/40594651510),
saved the key that subsequent runs hit. Keep the exact fingerprint and pristine
pre-test save. This change touches fingerprint inputs, so its first run may miss.

In [the latest baseline run](https://github.com/tinkertanker/tapplet/actions/runs/41739580154),
Playwright spent about 23 seconds installing OS packages and 8 seconds fetching
the browsers. A browser-only cache cannot eliminate the OS setup. There is no
measured cache-restore saving here to justify adding another cache yet.

## Local serial/parallel comparison

Measurements used the same two-vCPU Linux orb, Node 22.23.4, locked dependencies
and installed Chromium/WebKit, based on commit
[`fa6fb46`](https://github.com/tinkertanker/tapplet/commit/fa6fb46e52a8e1308a50c22965b809c31856e8b2).
No benchmark suites ran concurrently with each other. Browser/setup time is
excluded from both sides; these numbers are not hosted GitHub speedup claims.

| Command | Wall time | Result |
| --- | ---: | --- |
| Original `&&` chain plus API build, including the new runner tests | 102.81s | All pass |
| `npm run verify -- api:build`, trial 1 | 73.52s | All pass |
| Same, trial 2 | 74.15s | All pass |
| Same, trial 3 | 73.25s | All pass |

The final runner's median is **73.52s**, saving **29.29s (28.5%)** against the
exact serial command with equivalent tests. Earlier per-command serial profiles
were 116.26s, 103.19s and 105.03s; the third also included the new runner tests.
Their median per-command times were 21.13s root tests, 25.98s API tests, 4.11s
API typecheck, 2.74s eval typecheck, 0.33s example validation, 0.47s artifact
evaluation, 12.79s model tests, 35.93s browser-evaluator tests and 1.62s build.
Two-command prototypes took 68.22s and 67.56s before adding the runner tests;
the final-command numbers above include their overhead and are the claim.

No workflow was dispatched and no changes were pushed to obtain these numbers.
Check the new per-command job summary after an authorised CI run to measure the
hosted improvement, including cache misses and browser installation.

## Why command-level parallelism is safe

Both TypeScript commands use `noEmit`. Corpus validation reads the canonical
HTML and compares existing generated fixtures; it does not regenerate them.
Tests use separate processes/browser contexts, disposable temporary directories
and ephemeral server ports. The build alone writes `services/api/dist`; no
other check consumes that output. No new dependency or external service is
needed. The two-command ceiling avoids unbounded nested test/browser workers.

The runner regression test uses real npm scripts in a temporary package. A
rendezvous proves overlap; event records prove the concurrency ceiling and
completion of every check. Independent failures in each of three queue
positions must fail the aggregate even when later checks pass. Its serial
implementation failed these tests; the parallel implementation passed all five
test results on both two-core and single-core CPU affinity. Empty arguments
and an unavailable npm executable also exit 1.

Coverage comparison: all original scripts and test-file arguments remain;
only five runner test results are added. The full passing counts are now
**77 repository tests, 486 API tests across 18 files, 13 model tests and 20
browser-evaluator tests**, with zero skips, plus both typechecks, both corpus
checks and the API build. API containment still runs Chromium **and WebKit**.

## Native investigation is separate from the Node speedup

No native job, path filter, label/schedule gate, command, simulator selection,
result bundle, diagnostics or artifact-retention setting changed. The workflow
still gates deployment on the entire Node job. There is no native speedup claim
and the initial Node-only change did not rerun native tests. The separately
requested assertion fix and Mac validation are recorded below.

Timestamped logs in run 41739580154 separate the native costs:

- Simulator discovery alone took about 26–27 seconds. Xcode selection took
  4–5 seconds; pinned XcodeGen installation took 3–4 seconds; project generation
  took less than a second. Caching XcodeGen would address very little time.
- Unit tests: approximately 52 seconds to the last build output, another
  167 seconds until XCTest began, then 75 tests in 13.9 seconds. The launch
  interval includes simulator/install/test-runner work, not measured boot time
  alone. The unit job also compiles the UI test target under the existing scheme.
- UI tests: approximately 59 seconds to the last build output, another
  152 seconds until XCTest began, then 16 tests in 627.6 seconds. Most UI time
  is actual test execution, with substantial launch and teardown overhead too.
- A [successful comparison run](https://github.com/tinkertanker/tapplet/actions/runs/40781949346)
  used the same Xcode 26.3 / iOS 26.2 and ran the 16 UI tests in 513.6 seconds.

Seven recent UI runs failed. The latest baseline failure was a stale assertion
at `apps/ipad/UITests/TappletUITests.swift:279`: it expected “its revision history”
while `AppletProjectCard.swift` displays “all its earlier versions”. This is
not a timing failure to conceal with retries, skips or relaxed assertions.
[Its existing xcresult and diagnostics artifact](https://github.com/tinkertanker/tapplet/actions/runs/41739580154/artifacts/13281406753)
was uploaded successfully; its original seven-day retention remains in force.
An earlier failure was in `testReopenedEditorShowsAChangeStillBeingMade`, so
the stale copy assertion does not explain every historical failure.

Preboot overlap or separate build/test phases could help native launch time,
but need a Mac experiment with the same destinations, configurations, test
counts and xcresult evidence before changing the gates. No runner purchase,
typechecker replacement, test-isolation relaxation or affected-test filtering
is part of this change.

## Follow-up: stale assertion fixed and verified on a Mac satellite

The user separately requested this fix. Only the expected confirmation string
changed; the exact-copy assertion, cancellation, retained-tapplet assertions
and screenshot attachments remain. Application code did not change.

On an Amp `mac.medium` satellite using Xcode 26.3 (17C529), iOS 26.2 and an
iPad Pro 13-inch (M5) simulator:

- Before: the unchanged deletion test reproduced the line-279 failure;
  `xcodebuild` exited 65 after 88 seconds.
- After: the full Debug suite passed **75 unit tests and all 16 UI tests**,
  with zero failures or skips; `xcodebuild` exited 0 after 290 seconds.
  The deletion-cancellation test passed in 16.155 seconds. The earlier
  `testReopenedEditorShowsAChangeStillBeingMade` failure did not recur.
- Both xcresult bundles and logs were retained. The passing test's screenshots
  were inspected: the new copy is visible, and cancellation keeps the tapplet
  with its Open button. These timings are validation evidence, not a native
  performance comparison against GitHub's runners.

The canonical `xcodebuild test` command used project `apps/ipad/Tapplet.xcodeproj`,
scheme `Tapplet`, configuration `Debug`, the same explicit simulator destination
before and after, `CODE_SIGNING_ALLOWED=NO`, and the loopback API URL. Local
validation added `-jobs 2 COMPILER_INDEX_STORE_ENABLE=NO` and isolated DerivedData
at `apps/ipad/.derived-data/assertion-simulator`. The before run selected only
`TappletUITests/TappletUITests/testDeletingATappletCanBeCancelled`; the after run
used no test filter. No signing, release, deployment or workflow changes were
needed for this follow-up.

## Reproduce without changing shared state

Install locked dependencies and the same browsers as CI, then compare serial
and parallel execution on the same idle machine:

```sh
npm ci
npx playwright install --with-deps --only-shell chromium webkit
time sh -c 'npm test && npm run api:test && npm run api:typecheck && npm run eval:typecheck && npm run examples:validate && npm run eval:artifacts && npm run eval:model:test && npm run eval:browser:test && npm run api:build'
time npm run verify -- api:build
```

For hosted timings, read `gh run list --workflow ci.yml --limit 30 --json
databaseId,createdAt,event` and `gh api
repos/tinkertanker/tapplet/actions/runs/<id>/jobs`; inspect a sample with
`gh run view <id> --log`. Cache inventory is available from
`gh api repos/tinkertanker/tapplet/actions/caches`. These are read-only queries;
no workflow or deployment needs to be triggered to collect the baseline.
