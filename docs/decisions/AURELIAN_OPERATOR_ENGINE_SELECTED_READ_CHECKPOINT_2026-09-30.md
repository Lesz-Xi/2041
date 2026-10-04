# Operator + Engine — selected-work read checkpoint

Task date: 2026-09-30. Tests observed on the machine's local 2026-10-01 clock.

**Decision: retain the current write/checkpoint representation and add opt-in, validated native read reuse with bounded selected-work pages. Do not finalize the backend or wire production projections.** This checkpoint advances P1B; P0/P1 and all six release gates remain partial/pending.

## Operation, representation and preserved invariants

The real operation is retrieving one exact native-qualified work and its references. The prior representation decodes and validates every unrelated work/receipt on every single-work or admitted-alias lookup. The alternative retains validated dictionaries and builds a selected-work revision/disposition index once per observed checkpoint. Every reuse re-reads persisted bytes and computes SHA-256; mtime, size, producer labels and a local write counter are not freshness proof.

- Native project membership is checked on every lookup. The opaque native cursor binds store owner, membership/read generations, exact checkpoint digest, work and offset.
- New bytes undergo the same complete schema/content/reference/receipt validation, including unrelated state. Cache values are discarded on read/validation failure; unknown acknowledgments, exact local replay and local write attempts also invalidate reads. Receipt replay remains acknowledgment, not renewed observation admission.
- The separate namespace snapshot is still locked against independently opened writers through admission lookup/publication. Its validated bytes may be reused, but `requireAlias`/`requireLive` run for every operation inside that persisted lock.
- History pages contain at most **32 revisions** and **512 KiB of revision bodies**. A requested body budget must be 128–512 KiB, ensuring at least one validated revision fits. Selected work IDs are bounded to 1024 UTF-8 bytes. Rows retain exact revisions, head/active flags and current dispositions; mandate/next-decision headers retain exact references. UUID lexicographic order is deterministic, not chronological.
- A page is immutable point-in-time data. It is not an execution capability, ongoing admission, or a publication guarantee across a later window selection change.

This reduces repeated reconstruction/search, not all ledger-size-dependent cost. The first selected page sorts that work's revisions and builds its disposition index. Any observed checkpoint change invalidates all cursors, including changes to unrelated work; failures and locally attempted writes invalidate even if exact old bytes are restored. Byte identity does not establish that no unobserved intermediate checkpoint ever existed.

## Evidence

An instrumentation-only baseline was captured before adding reuse. At 192 works, full work/alias inventory inspection took 22.0–22.4 seconds. Authored decoding consumed 5.9–6.1 seconds, authored validation 14.5–14.7 seconds, and authored read I/O about 0.16 seconds. This supports decoder/validator reuse; it does not establish CPU, allocation or UI/main-thread attribution beyond the instrumented elapsed phases.

Paired profiles use identical persisted fixtures for reference/indexed modes, three projects, four revisions per work, 16 warm samples, `-O`, and two runs at each 12/48/192-work size on both candidates. All 24 profiles passed state/alias/exact-revision checks.

### 192-work paired ranges (two runs per candidate)

| Candidate | Reference warm work/alias pair p95 | Indexed warm pair p95 | Indexed two-page pair p95 | Reference inventory | Indexed inventory | Indexed cold pair |
|---|---:|---:|---:|---:|---:|---:|
| Bundle | 113.8–117.6 ms | 2.30–2.48 ms | 1.97–2.00 ms | 21.59–21.96 s | 0.421–0.428 s | 70.5–71.4 ms |
| SQLite | 113.2–116.3 ms | 2.43–2.48 ms | 2.21–2.24 ms | 21.91–25.32 s | 0.457 s | 71.4–74.3 ms |

Indexed warm/inventory/page stages perform **zero decoding and zero validation** and still perform persisted I/O/hashing and native admission checks. The experimental **10 ms warm-pair/page-pair p95 budget**, frozen before the paired run, passed all four large indexed profiles. This is not a production performance acceptance: OS page caches are uncontrolled, mode order is recorded, and the sequential sample size is small.

- **69 standalone authored-work + 3 ObjC identity tests pass**; thirteen new tests cover reuse/reference parity, bounded exact pages, independent corrections/withdrawal/deletion/receipt invalidation, head/disposition changes, cursor/membership isolation, same-length malformed bytes, unrelated corruption, unavailable reads/restoration, unknown acknowledgments and cached native admission.
- **135 selected hosted tests pass**, exit 0, xcresult reports no failures/skips. This supersedes the selected 122-test checkpoint without rewriting its evidence. It is not the full ModernTests suite.
- Disposable controls: three selected regressions pass intact; removing the shared fingerprint check produces **9 expected assertions across all three tests**; removing the persisted namespace snapshot lock produces **2 expected assertions in the cached-lookup revocation test**. Original source bytes are unchanged by these controls. These are sensitivity results, not production failures.
- Current-source recovery reruns: **12 authored SIGKILL/restart + 12 namespace SIGKILL/restart cases**, and **6 growth/quiescent owned-rebuild profiles**, pass. These reruns use the unchanged reference/default policy; cached unknown-commit, deletion and restore behavior is separately exercised by the new tests. No indexed persistence schema was introduced.
- Existing Sidebar harness: **19 tests pass**; unrelated Sidebar/rail/terminal/icon working-tree bytes remain untouched. The hosted run used that existing worktree, the existing test plan's `-suite iterm2-tests`, and owned isolated DerivedData/fixtures, not a clean checkout or complete credential sandbox.

See `selected-read-contract.json`, `selected-read-baseline.json`, `selected-read-workload.json`, `selected-read-controls.json`, `selected-read-authored-process.json`, `selected-read-namespace-process.json` and `selected-read-verification.json` under `docs/evidence/operator-engine-foundations/` for exact hashes, commands, stages and limits.

## Cut, tradeoff and remaining blockers

**Cut:** no frontend coalescing workaround, production projection/bridge wiring, live ingress binding, migration, external execution or backend-finalization claim. `validateEveryRead` remains the default; validated reuse requires explicit native opt-in. The running-app factory still supplies no admission provider.

**Tradeoff:** the smaller change preserves the existing CAS/write/recovery/schema contract, but retains a decoded ledger and still reads/hashes whole checkpoint bytes. Cold validation is not made bounded or fast; a first-page index build is not bounded-time. Peak allocation/RSS, secure erasure and retention/deletion of copies are not established. An indexed SQLite schema remains a possible subsequent choice if I/O/memory/cold or write costs require it; this evidence does not settle that choice.

**Remaining high-priority production boundary:** no cancellable bounded read scheduler, accepted queue/backpressure budget, main-thread placement or delayed-publication selection guard exists. Native/backend lock wait is measured, not constrained by the experimental warm budget. Production observation retention, concurrent backup consistency, comparable legacy JSONL/manifest controls, live fresh/legacy ingress, application restoration, integrated UX and C12 remain unproved. SIGKILL is not power-loss proof; quiescent owned rebuild is not concurrent production backup.

**Next move:** test a bounded off-main-thread native read scheduling/publication contract against selection churn, writer contention, cancellation and retained-memory pressure before approving any projection wiring. Keep final schema/backend selection and all release gates pending until their own evidence exists.
