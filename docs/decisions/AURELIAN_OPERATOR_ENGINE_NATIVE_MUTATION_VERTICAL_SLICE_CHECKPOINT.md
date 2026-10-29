# Native mutation coordinator — synchronous owned-fixture vertical slice

**Status: implemented/probed partial slice, not complete coordinator acceptance or app integration.** Chief accepted the Section 11 fixture scope/API candidate and authorized actual API-red plus isolated implementation with “Authorized. Proceed thoroughly.” No commit/push, production/live-data use, provider enrollment, human trial or running-app enablement is inferred.

Base: `Lesz-Xi/2041` merged main `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c`. Task branch: `feat/operator-engine-native-mutation-fixture`; original dirty checkout and the preceding document-review worktree remain preserved. [Contract](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md), [master TODO](../plans/AURELIAN_OPERATOR_ENGINE_TODO.md), [structured evidence](../evidence/operator-engine-foundations/native-mutation-vertical-slice-verification.json).

## 1. Actual implementation

- `sources/ContextWorkflow/ContextNativeMutationCoordinator.swift`: native-only owned-root creation/reopen, non-Codable client/lineage/incarnation/root-bound owners and commands, canonical command journal and same-observation-CAS deletion receipts.
- Three explicitly versioned managed envelopes reuse incumbent bundle/SQLite physical checkpoints. Canonical round-trip checks reject unknown fields; logical payload stamps map to exact physical-byte CAS. Existing ordinary v1 codecs/stores reject these envelopes. No live/unmanaged root conversion or compatibility fallback exists.
- Shared exclusive nonblocking file gate is acquired before backend/store locks. Missing/rebound gate, aliased/non-owned roots, foreign owner/registration, invalid root/schema/payload or stale commands deny access. Gate contention returns busy without accepting an intent or introducing a queue/fairness guarantee.
- Native deletion publishes descriptor + durable denial in one authority CAS, reserves one modeled effect, invokes incumbent namespace deletion through its private adapter, and reconciles only from receipts/readback. Privacy denial and cleanup result remain separate.
- Current synchronous source/admission/envelope/association reads, authored work/receipt reads, bounded observation/selected-authored pages and count-only pair diagnostics are gated. Cursor wrappers bind owner/current authority and observation stamps. Unaffected source controls pass; historical authored bodies/receipts are not erased or made newly authoritative by observation cleanup.
- `ContextRecoveryAuthority.swift` adds two bounded pure fixture bridges: canonical metadata inspection and completion of a newly generated empty/unconfigured synthetic seed pair. Neither writes a root, reconstructs execution authority or adds an abort transition. Existing machine semantics/tests remain unchanged.
- The new source is registered in the shared native Xcode source phase. ModernTests uses the existing synchronized test group. Project syntax is valid; registration is **not** proof of a full Xcode build or hosted CI.

## 2. Replay and failure semantics

Recorded same-ID commands reconcile only; they never reserve/run another effect. Scope reuse/stale preparation rejects. Exact reserved/no-receipt/unchanged pair finalizes rejected-with-no-local-commit while retaining denial. An interrupted intent without reservation stays `pendingUnreserved`; there is still no abort/resume API.

Pending effects with matching receipts and unchanged non-target projection can finalize committed against exact physical pair digests. Unexplained foreign changes remain inconsistent, preserve changed bytes and do not advance the authority checkpoint. Missing/unavailable evidence can throw a content-free native/store error; it must not be presented as a no-commit rejection. Complete typed unknown/unavailable delivery remains M10 work.

**Implementation clarification of B03/B04:** a finalized committed command can acknowledge its prior publication after a later *recognized native* namespace deletion when the current pair exactly equals the authority's already-recorded current checkpoint and its retained receipt binding is valid. This is not reconciliation of new foreign bytes, does not rebase/change an outcome, and grants no renewed source eligibility. The two-successive-deletion replay test verifies no authority write on that acknowledgment. Foreign drift before finalization still fails the projection proof.

## 3. Executed evidence and accounting

| Evidence | Actual result | Claim ceiling |
|---|---|---|
| API-red | Baseline incumbent graph compiled; new actual XCTest failed at missing `ContextNativeMutationCoordinator` and fixture types | Intended missing API, not a generic SDK/compiler failure |
| Native XCTest | 20 unique tests × 10 runs = **200 executions**, zero failures/skips; **360 independently parsed backend fixture completions** | Synchronous fixture subset, not all MC01–MC28 |
| Process interruption | **10 actual SIGKILL cases**, five boundaries on each backend, each independently reopened/replayed | Process interruption, not power loss/app disaster recovery |
| Compiling sensitivity controls | **S2/S4/S5/S6** compile and fail their intended assertions on both backends | **S1/S3 unexecuted**; M12 not closed |
| Incumbent regressions | Authored 95; project identity 3; authority 27; backup 15; retention 16; Node source 24; zero failures | Selected standalone/source suites, not complete hosted ModernTests/CI |
| Project/source hygiene | PBX plist syntax and source tests pass; original checkout preserved | No app enablement/rollout proof |

`tools/test_native_mutation.py`, `tools/test_native_mutation_death.py`, `tools/test_native_mutation_controls.py` and `tools/verify_native_mutation_checkpoint.py` record pinned compile inputs, source/log hashes, completion counts and intentional negative evidence. The structured report lists all 28 MC rows as partial/pending rather than relabeling the subset as 28 passes. The original 38 authority specification cases/historical conformance are unchanged.

### Retained harness corrections

- Initial implementation compile failures exposed optional reconciliation bindings, initializer-defer capture and an optional incumbent selected-page result. Explicit handling fixed them; they are not API-red evidence.
- The death helper's first `_exit(99)` raced its posted SIGKILL. The harness rejected it; corrected runs require actual `-SIGKILL` status. Exit 99 was not counted as process-death proof.
- Combined XCTest stderr/stdout interleaved inside buffered fixture markers on repetitions. Aggregate validation rejected those logs. Final accounting drains/parses stdout separately from diagnostic stderr; mixed-stream repetitions are excluded from the 200/360 totals.
- Pair capture initially validated/hashes under simultaneous source reservations. Review moved copying under observation→authored reservations and all validation/hashing afterward, with the outer native gate still held.

## 4. Open implementation/proof boundaries

1. **Async final publication is not implemented.** The candidate `publishSelectedRead` ticket/binding/slot seam and cached/pending result races remain M09/MC16/S3. Synchronous gated return does not establish async publication safety.
2. Scoped export previews and the managed backup adapter beyond private pair readback/count diagnostics are incomplete. General writers, host/app wiring, certification and restore activation remain unsupported; refusal is not integration proof.
3. Cancellation/close/deadline delivery and complete typed unknown/unavailable outcomes remain incomplete. No preemption of SQLite/filesystem I/O is claimed.
4. Full metadata capacity/overflow, alias/rebind/legacy-source, competing exact-command, lifecycle and measured lock-hold matrix remains open. One sequence-overflow test is not the entire bounds proof.
5. S1/S3, complete MC01–MC28, full native build/hosted CI and independent implementation review remain pending. C12/live responsiveness, final production schema and all six product release gates remain unproved.

**Next authorized work:** finish the async final-publication seam and its positive/sensitivity races before expanding routes. Preserve the closed native API, gate-first order, no raw store/backend handles or arbitrary delivery callbacks, and the unreserved-intent limitation. No new implementation authorization is needed for the already accepted fixture scope; publication/enablement retain separate gates.
