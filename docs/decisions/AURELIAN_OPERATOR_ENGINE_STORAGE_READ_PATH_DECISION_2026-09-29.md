# Operator + Engine — storage/read-path checkpoint decision

Task date: 2026-09-29. Measurements observed on the local 2026-09-30 clock.

**Decision: keep SQLite as the preferred substrate, but do not finalize either whole-ledger candidate as the production projection/read path.** This refines D5 without enabling the feature or replacing the approved specification. P0/P1 remain partial; all release gates remain pending.

## Established boundary

`ContextDurableObservationAdmission.swift` persists a native namespace record before capture in a ledger/root separate from authored records. Registered native project, operation/association UUID, adapter and ingress origin qualify original event bytes before aggregation. Reopening resolves membership from this ledger; old object handles do not regain validity. Legacy records cannot be converted to fresh ingress by reusing their operation ID. Revocation, malformed-input quarantine and changed-event ambiguity persist. Export has an archive schema and is not a reopenable native admission ledger.

Both tested backends now hold a persisted namespace snapshot against independent writers across authored association publication/lookup. Bundle holds its file lock; SQLite reserves the source ledger with an immediate transaction. This is **not** a transaction across source bytes, authored state and external execution. A receipt acknowledges authored publication, not observation completeness, producer authentication or task correctness.

A disposable lock-removal control fails the independent-writer regression for both candidates. The native snapshot must remain stable until publication ends; a one-time check is insufficient.

## Measurements

Evidence: [durable namespace/workload record](../evidence/operator-engine-foundations/durable-namespace-workload.json). Two fresh fixture runs per candidate/profile, three projects, 12/48/192 works, four mandate revisions per work; shared raw producer/work/run/event identifiers across native scopes. Native helper compiled with `-O`.

Numbers below are medians of the two runs' operation p95s or inspection totals; no statistical superiority claim is made.

| Candidate | Works | Authored write p95, ms | Namespace write p95, ms | Reopen + full inventory verification, ms | Owned rebuild + full verification, ms |
|---|---:|---:|---:|---:|---:|
| Bundle | 12 | 9.75 | 6.18 | 88.8 | 108.3 |
| SQLite | 12 | 6.30 | 2.01 | 90.0 | 105.5 |
| Bundle | 48 | 22.89 | 8.61 | 1376.3 | 1484.0 |
| SQLite | 48 | 19.13 | 4.62 | 1368.6 | 1462.0 |
| Bundle | 192 | 77.99 | 20.08 | 21953.7 | 23315.5 |
| SQLite | 192 | 78.15 | 15.61 | 21904.5 | 23111.5 |

At 192 works the authored payload is about 2336 KiB and the observation payload about 468 KiB. Original-store aggregate file sizes are about 2804 KiB (bundle) versus 10416 KiB (SQLite including its current journal/auxiliary files). This is **not** peak allocation, filesystem block usage or write amplification; the sample is taken before the owned rebuild.

All 12 workload/rebuild profiles preserve authored states/heads, exact receipts, namespace identity and original observed bytes. Twelve additional owned namespace SIGKILL/restart cases preserve prior committed events, distinguish before/after target publication and replay without duplicates. The separate authored crash harness also passes again.

## Interpretation and cut

[Fact] `ContextAuthoredWorkStore.work` decodes/validates a full authored ledger for a single work. `associatedWork` validates the source snapshot and authored ledger for a single alias. The harness deliberately repeats those operations while inspecting each work, exposing repeated whole-ledger reads/validation.

[Inference] The current read representation is unsuitable for repeated production projection assembly. Similar large-profile totals across the two substrates give no basis for declaring SQLite's whole-BLOB representation scalable. These totals are inventory verification cost, **not** application startup, UI latency or 192 live-session capacity.

[Hypothesis] Common codec/validation work contributes substantially to the similar large-profile costs. Stage profiling is needed before assigning a percentage or claiming a causal bottleneck.

**Real operation:** read a bounded selected-work view and its exact indexed references without repeatedly reconstructing unrelated work. **Cut:** do not connect the current whole-ledger lookup loop to the production projection path or hide its cost with frontend coalescing. Keep these candidates as integrity/reference and backup characterization fixtures.

**Tradeoff:** a native validated index/cache or indexed SQLite schema adds invalidation, transaction and restore complexity. Its reads must remain tied to native project membership, exact persisted versions, correction/deletion state and cursor generations. A fast stale or cross-project result is not an improvement.

## Next proof

1. Instrument decode/validation/I/O phases and characterize an indexed native selected-work read path against the same owned fixtures, including concurrent correction/deletion and independent-writer invalidation.
2. Establish bounded query/queue budgets before integrated performance acceptance; synthetic sequential results do not establish those budgets.
3. Re-run exact receipts, namespace locking, corruption, unknown acknowledgment, backup/rebuild and deletion controls against any selected schema. Do not trade integrity for speed.
4. Only then finalize the backend/schema and connect native ingress, window restoration and the P2 bridge/projection. No live-data migration or archive-admission UI is authorized by this checkpoint.

## Remaining uncertainty

Live ingress origin binding, comparable current JSONL/manifest growth/fault/performance control, production backup consistency under concurrent writers, retention/deletion of app-owned observations, cancellation/backpressure, content-free diagnostics, application restoration, UI/main-thread placement and C12 remain unproved. Owned quiescent snapshot rebuild is not a production backup policy; SIGKILL is not power-loss proof. The running-app service remains unconnected and still supplies no admission provider.
