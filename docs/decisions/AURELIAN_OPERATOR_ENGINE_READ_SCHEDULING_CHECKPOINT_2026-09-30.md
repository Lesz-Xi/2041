# Operator + Engine — native read scheduling/publication checkpoint

Task date: 2026-09-30. Verification observed on the machine's local 2026-10-01 clock.

**Decision: add an isolated bounded native worker and window-owned result slot. Do not wire the running app, approve P1 exits, or finalize storage.** This extends the selected-read checkpoint rather than replacing its writer/schema/admission contract. All six release gates remain pending.

## Representation and operation

A successful read is not automatically an eligible publication. The actual operation is publishing the latest exact read for one native window while checkpoint identity, membership, selection, cancellation and deadline still agree.

- Unbounded completion callbacks hide ordering, retain arbitrary closures/bodies and leave stale-result rejection to consumers.
- Holding the existing window-selection lock across I/O would expose ordering but risk blocking selection and lock inversion with the store.
- The selected representation is **one bounded per-service draining worker plus one bounded result slot per native window**. Queue metadata is distinct from persisted workVersion, window selection, source admission, cached evidence and publication status. Request tickets retain status, not a completion closure/page. UUID store identity avoids pointer-reuse admission.

This reduces work on obsolete requests and makes the last publication checks local. It does not manufacture a globally bounded app/service topology or a current-authority claim from a displayed point-in-time page.

## Implemented contract

`ContextSelectedWorkReadScheduler.swift` has one off-main worker, a default cap of **8 active+queued requests** (configurable hard maximum 16), **250 ms queue-start delay** and **1000 ms publication lifetime**, measured with a monotonic clock. Pending same-window requests coalesce; a new accepted request supersedes an older active request. Saturation rejects explicitly without queuing another Dispatch callback. Per-job autorelease pools prevent one continuously drained block from retaining all temporary Foundation objects.

`ContextAuthoredWindowSelection` creates bindings and pulls/invalidates result slots using metadata only. Selection replacement clears the slot and rotates its selection generation; dirty editors remain immutable and are not silently discarded. No delivery callback acquires the window-selection lock from inside the store.

`ContextAuthoredWorkStore.publishSelectedRead` is background-only. It checks native store, project membership and read/membership generations, then reserves the persisted authored snapshot and rechecks SHA-256. The snapshot remains stable against independently opened authored writers through the short ticket/slot update. A non-mintable publication permit prevents callers from bypassing that boundary through the ticket API. The ticket rechecks cancellation/deadline; the slot checks selection generation, work and latest request. The page's native proof is not Web/producer serializable.

Lock order:

1. Window -> slot for selection replacement/binding/pull.
2. Store -> persisted checkpoint -> ticket -> slot for publication.
3. Never slot -> store/window. Scheduler state is released before store/checkpoint I/O. No arbitrary delivery callback is invoked inside these locks.

Cancellation removes queued jobs promptly and suppresses active publication at defined boundaries. **It does not preempt a filesystem/SQLite operation.** An active ticket is not falsely completed while that call is still in flight. Stop rejects new admission, cancels pending/active requests and queues cache purge; it is not an instantaneous quiescence guarantee.

Native pressure/stop schedules authored/namespace decoded-cache purge on the worker. Windows explicitly discard completed slots. Cache byte counters represent original checkpoint size, **not decoded heap/RSS**. Consumer-held page copies and allocator retention remain outside owned-reference cleanup. Persistent ledgers and authoritative in-memory fixture admission catalogs are not deleted by cache pressure.

## Verification and sensitivity

- **81 standalone authored-work + 3 ObjC identity tests pass.** Twelve new scheduler tests cover off-main execution, bounded slots, active+queued capacity, cancellation slot reclamation, coalescing/latest-request ordering, selection churn, preserved dirty editors, cancellation/deadlines during locked publication, queue expiry, independent writer changes, persisted publication locks, metadata access while store I/O is blocked, pressure/stop and foreign-store/membership denial.
- **147 selected hosted tests pass**, no failures/skips, exit 0. This supersedes the selected 135/122-test counts without rewriting historical artifacts. Not the full ModernTests or clean-checkout CI suite.
- Six disposable publication controls execute five selected regressions each. Intact: zero failures. Removing late cancellation: 4 expected assertions; late deadline: 4; exact checkpoint guard: 6; persisted publication reservation: 2; selection/latest slot guard: 4. Failures are restricted to the corresponding target test. Both backend fixtures are exercised. Original sources are unchanged by controls.
- Existing read controls rerun: intact passes; fingerprint removal yields 9 expected assertions, namespace-lock removal 2. The schema/CAS/default reference-policy recovery reruns pass **12 authored + 12 namespace SIGKILL/restart cases**, and **6 quiescent owned growth/rebuild profiles**.
- **24 paired reference/indexed read profiles** rerun with current sources; integrity and experimental warm budgets pass. At 192 works, indexed work/alias p95 is 2.35–3.23 ms. These runs overlapped separately owned hosted/recovery verification, so they are not machine-idle causal performance comparisons.
- Existing Sidebar harness: **19 tests pass**; strict regeneration and hosted JS/HTML/CSS resource parity are byte-identical. Unrelated local working/index state is protected. The hosted test plan still uses `-suite iterm2-tests` and isolated existing DerivedData/fixture stores, not a complete credential/production-data sandbox.

## Owned saturation and retained-state measurements

The contract/budgets were frozen before the workload run. Both candidates run twice at 12/48/192 works, three projects and four revisions per work. Each fresh process creates 16 synthetic native window objects, holds the first read, admits eight requests and rejects eight at saturation; it then releases/publishes the eight pages and requests pressure cleanup. **All 12 profiles preserve state/reference integrity and meet the experimental budgets.**

At 192 works:

| Measurement | Bundle (two runs) | SQLite (two runs) |
|---|---:|---:|
| Metadata admission/rejection p95 | 0.008 ms | 0.009–0.010 ms |
| Eight published warm burst | 15.00–15.26 ms | 15.77–16.24 ms |
| Process peak RSS increase from pre-store baseline | 13.20–14.62 MiB | 13.20–13.42 MiB |
| Warm original authored checkpoint byte count | ~2.28 MiB | ~2.28 MiB |
| Warm original namespace checkpoint byte count | ~0.46 MiB | ~0.46 MiB |
| Eight slot revision bodies combined | 38,368 bytes | 38,368 bytes |
| Owned checkpoint/slot counters after pressure | 0 / 0 / 0 | 0 / 0 / 0 |

Baseline process RSS was ~6.89 MiB; warm/post-pressure RSS remained ~20.1–21.5 MiB. Clearing owned references does not force the allocator/OS to reclaim resident pages. The experimental 64 MiB peak-delta budget and zero-owned-reference cleanup checks passed; this is not a global memory bound, secure erasure, leak proof or production memory-warning acceptance. The workload does not measure sustained cold/writer churn or the maximum 64 MiB ledger.

See `read-scheduling-contract.json`, `read-scheduling-workload.json`, `read-scheduling-controls.json`, `read-scheduling-verification.json` and the associated current-source rerun artifacts under `docs/evidence/operator-engine-foundations/` for exact hashes, counters, commands and limits.

## Cut, tradeoff and remaining high-priority boundaries

**Cut:** no live app/Sidebar bridge, producer ingress, ordinary-user enablement, migration, external execution, model acquisition or human experiment. Reference validation remains the default; no storage schema changed.

**Tradeoff:** serial bounded ordering and local stale-publication denial favor integrity/small retained state over parallel throughput. Reads/publication still perform full-checkpoint I/O/hash; cold validation and first-index construction remain size-dependent. Deadlines suppress late publication, not elapsed syscall/lock waits. Cache purging invalidates other cached read proofs/cursors conservatively.

**Remaining:** this is a per-service cap, not global admission across arbitrarily constructed schedulers. The native host must own one appropriate app/store service, connect pressure/window-close lifecycle, and prevent synchronous selection/editor/store validation from blocking the main thread. Existing synchronous APIs were not made main-thread-safe by moving this new read path off-main. Actual selection-to-visible-projection latency, live session/writer load, scheduling fairness, sustained RSS and C12 remain unproved.

Legacy JSONL/manifest controls, final backend/schema choice, live fresh/legacy ingress, application restoration, concurrent production backup and observation retention/deletion also remain pending. SIGKILL is not power-loss proof; quiescent owned rebuild is not concurrent production backup. No transaction is added across observation/authored ledgers or external execution.

**Next move:** close the native host ownership/async-selection/lifecycle contract in isolated tests before any projection wiring; then finish legacy storage controls and backup/retention evidence for the backend decision. This checkpoint is dependency-gated, not a P0/P1 or release exit.
