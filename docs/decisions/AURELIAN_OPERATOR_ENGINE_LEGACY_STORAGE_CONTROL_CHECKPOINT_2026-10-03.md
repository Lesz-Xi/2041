# Operator + Engine — legacy storage control checkpoint

Task date: 2026-10-03. Final tests/measurements observed on the local 2026-10-04 clock.

**Decision: the missing legacy comparison is now established at the isolated fixture boundary. Keep SQLite as the preferred substrate; do not finalize a whole-ledger production schema or copy the legacy success/cache contract into authored persistence.** Production backup consistency, observation retention/deletion and remaining P0/P1 exits are still pending. This is not running-app integration or a release gate exit.

See the [frozen control contract](AURELIAN_OPERATOR_ENGINE_LEGACY_STORAGE_CONTROL_CONTRACT_2026-10-03.md), [characterization](../evidence/operator-engine-foundations/legacy-storage-characterization.json), [verification](../evidence/operator-engine-foundations/legacy-storage-verification.json), and [storage/read-path decision](AURELIAN_OPERATOR_ENGINE_STORAGE_READ_PATH_DECISION_2026-09-29.md).

## Findings — persistence and trust before speed

1. **Legacy JSONL and inventory are not one publication.** `ContextWorkStore.swift:93–112` updates cache, replaces a work's JSONL, then publishes the manifest separately. At the owned after-JSONL kill boundary, a new target survives and is readable by its known raw ID, but is absent from manifest inventory. The prior work remains intact. Fresh-process exact-event replay repairs inventory without duplication; this is not an authored commit receipt or an atomic multi-file transaction.
2. **A failed call can leave cache ahead of disk.** A before-JSONL throwing hook leaves the target in the instance cache without its file or manifest entry. A real owned root-as-file obstruction reproduces cache-before-write-failure in the macro-off regression. Same-instance exact retry can persist the cached event while reporting zero new events and issuing zero append notifications. Every throwing case includes a subsequent unique-event positive control proving the observer receives one notification. The after-manifest throw is a lost-acknowledgment model, not a real filesystem error.
3. **Legacy fallback is not native corruption/freshness checking.** `loadManifest` (`ContextWorkStore.swift:155–163`) maps malformed/unreadable manifests to empty inventory. `loadJSONL` (`178–207`) quarantines malformed middle lines while retaining other decodable events; a trailing incomplete line is ignored. Original JSONL bytes remain unchanged in the regression. A warm cache (`55–64`) does not observe an independent instance's append. These are pinned compatibility limitations, not strengthened guarantees or demonstrated production incidents.

**Minimal direction:** preserve inspection of old histories, but do not treat legacy inventory, append counts or cache visibility as authored authority. The isolated native receipt/admission contracts remain the separate stronger path. Any legacy semantic repair, reconciliation UI or migration requires its own compatibility review; none is performed here. Existing raw-ID collision characterization remains applicable; globally unique IDs in the timed workload intentionally avoid conflating that separate defect with growth cost.

## Matched observation workload

All three candidates receive the same deterministic workflow events: three projects, 12/48/192 globally unique works, four events per work, fixed whole-second dates and a 1024-byte synthetic label. A common input-byte SHA-256 agrees across all six runs of each profile. All event inventories agree after fresh-instance reopen; native envelopes additionally preserve the supplied original bytes and qualification. Native registration is measured separately: three sources per workload, not one per work.

The helper is compiled with `-O`, Swift 5 and warnings-as-errors. Each table cell is the median of two fresh fixture runs' p95s or totals, not a statistical superiority claim.

| Candidate | Works | Append/capture path p95, ms | Warm selected-history p95, ms | Fresh-instance reopen + full inventory verification, ms | Present store files, KiB |
|---|---:|---:|---:|---:|---:|
| Legacy | 12 | 1.13 | 0.012 | 2.7 | 69.0 |
| Bundle | 12 | 9.87 | 2.183 | 45.6 | 104.8 |
| SQLite | 12 | 3.84 | 1.632 | 44.5 | 3134.1 |
| Legacy | 48 | 1.15 | 0.014 | 20.3 | 276.1 |
| Bundle | 48 | 17.23 | 6.217 | 604.9 | 417.1 |
| SQLite | 48 | 13.33 | 6.151 | 606.8 | 1717.0 |
| Legacy | 192 | 1.75 | 0.013 | 226.7 | 1104.2 |
| Bundle | 192 | 55.44 | 23.925 | 9358.4 | 1666.4 |
| SQLite | 192 | 53.84 | 24.990 | 9229.8 | 5053.9 |

**Interpretation:** legacy is cheaper in these measured paths, with weaker checks and a per-work cache. Native capture includes canonical event encoding, qualified envelope checks and whole-ledger validation/publication. Native history reads decode/validate the persisted ledger and verify/extract original events; legacy warm reads return cached events. Inventory intentionally uses the current APIs: native history and visibility checks each reread the ledger per work; legacy uses per-work JSONL and cached manifest metadata. These are operational comparisons, not identical trust contracts, a codec-only benchmark, or the optimized native admitted-alias path. No read-policy optimization was enabled for this slice.

The similar large-profile native inventory totals reinforce the existing decision not to ship repeated whole-ledger projection reconstruction. They do not establish how much time belongs to a particular codec phase. A real selected-work representation still needs bounded reads and correct invalidation; the existing host/read foundations do not solve all cold/changing-ledger costs.

**Cut:** no replacement legacy implementation, production schema finalization, migration adapter or UI wiring. **Tradeoff:** retaining native integrity/qualification while moving to an indexed representation adds transaction, invalidation and restore obligations; weaker cached reads are not an acceptable shortcut.

File sums include current SQLite journal/auxiliary files and vary with checkpoint state; they are not monotonic capacity forecasts, write amplification, blocks or peak RSS. Reopen totals include fresh objects and full verification, not new-process startup, cold page caches or UI latency. These sequential synthetic results establish neither sustained contention/fairness nor live session capacity.

## Verification and scope

- **21 owned SIGKILL/restart cases:** nine legacy (three boundaries × three runs), plus twelve native (two candidates × two capture boundaries × three runs). Prior event survives; target visibility matches the asserted boundary; two exact replays do not duplicate the event. Native original bytes and admission are checked. No power-loss/torn-write proof follows.
- **Three throwing/retry cases**, each with a positive notification control; **three disposable hook-removal controls**. Removing the selected hook makes its writer exit normally without READY rather than satisfy stopped-writer readiness.
- **18 matched workload profiles**, with 6,048 timed event append/capture operations and twenty warm selected-history queries per run. All source/harness hashes remain unchanged during the final run.
- **Nine actual legacy store tests, macro off, standalone**, including four new limitation regressions; **95 authored-work + three native identity standalone tests**, zero failures. This slice did not rerun the hosted/full ModernTests suite; the prior 161 selected hosted tests remain historical host evidence.
- The complete macro-off comparison probe compiles and passes bootstrap/replay/readback. Removing the guarded blocks from the legacy source reproduces its HEAD implementation, ignoring blank lines. The application project does not define the probe flag; ordinary builds contain no probe API/calls.
- The first fixture attempt had four equality failures because new tests used subsecond `Date()` values while the incumbent ISO-8601 encoding preserves whole seconds. Tests now use fixed whole-second dates; production date/persistence behavior was not changed. The earlier complete comparison run remains temporary historical evidence; durable measurements/hashes describe the final positive-control run.
- Prior index blobs, unrelated dirty-file contents/status and HEAD `d3dfaf0` are preserved. New task files are explicitly added; shared changes remain unstaged. No commit/push, app launch/wiring, feature enablement, production-store access, migration or external execution.

## Next proof

Establish backup consistency while independent writers are active: recover a usable authored/observation pair with exact receipts, original bytes, namespace membership and admission/revocation/deletion state, or reject it explicitly. Observation and authored ledgers are separate transactions; copying files or rebuilding a quiet fixture is insufficient. Follow with observation retention/deletion and replay-invalidating restore semantics before final backend/schema judgment. Sustained/global resources, live restoration/ingress/editor lifecycle, C12, accessibility and human benefit remain separate pending proofs. **P0/P1 remain partial; P2–P5 and all six release gates remain pending.**
