# Operator + Engine — native foundation checkpoint

Task date: 2026-09-29. Tests observed on the machine's local 2026-09-30 clock.

**Status: partial implementation, not a release-ready integration.** Chief approved execution of the integration plan. This checkpoint implements isolated native foundations and records their proof boundaries. It does not claim P0/P1 exits, UI completion, production storage selection, or live multi-session capacity.

## Current increment — S1 physical denial-before-effect proof and MC coverage delta

The [S1 checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) adds three both-backend fixtures: persisted denial before reservation/effect, authority commit refusal without effect, and lost intent acknowledgment with denial but no reservation/deletion. Its disposable compiling control delays physical authority publication until after the real cleanup CAS while retaining receipt/scope guards. A separate physical observer detects the intended ordering violation on both candidates, and both real effects still complete. Canonical native implementation/API, original contract and historical checkpoints/evidence are unchanged.

[Current verification](native-s1-verification.json): **49 tests × 10 = 490 executions**, zero failures/skips, **940 explicit bundle/SQLite completions**. Fourteen compiling variants (one S1, four S2/S4/S5/S6, four S3, five E) now represent all six named S groups; they do not close coordinator acceptance. Five type refusals, ten existing SIGKILL/reopen cases, fresh authored 95 + identity 3 + authority 27 + backup 15 + retention 16, scheduler controls and 24 selected Node source tests pass. The initial missing death-harness CLI argument is retained separately from its corrected passing run.

The [28-row MC delta](native-s1-mc-coverage-delta.json) keeps each observed subset separate from its remaining obligation. **Next:** MC25 independent same-effect clients/physical commit accounting, then MC26 different-ID repeated namespace attribution and typed-unknown/bounds coverage. Mutation lifecycle/abort APIs, eligible backup/certification and app integration cannot be added silently. Matching full native/app/hosted verification and independent review remain open. Primary/prior repository state and historical artifacts are preserved; no commit/push, live-data operation, provider enrollment, migration or enablement. P0/P1 remain partial; P2–P5 and all six gates remain pending. Use the [master TODO](../../plans/AURELIAN_OPERATOR_ENGINE_TODO.md) for current sequencing; older pending/next-step statements below are historical snapshots.

## Prior increment — managed scoped export previews and count-only backup diagnostic

The authorized [export/backup checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md) adds distinct project-scoped authored/observation preview routes and a non-Codable, count-only managed pair diagnostic. Denied still-present observation histories cannot enter previews/diagnostics. After proved purge, historical tombstones/aliases and unaffected original event bytes remain distinct from live admission. Diagnostic capture releases ordered observation→authored reservations before validation/hooks, and the shared gate stays through synchronous return. No native snapshot, eligible backup/certification/restore grant, destination or consumer callback is added.

[Prior increment verification](native-export-backup-verification.json): **46 tests × 10 = 460 executions**, zero failures/skips, **880 explicit bundle/SQLite completions**. Five compiling E controls detect intended failures; the strengthened bundle reservation control uses a joined read-only independent-process lock probe rather than claiming a same-process writer proves that boundary. Five actual compiler refusals keep previews/diagnostics out of backup publication, restore assessment and Codable encoding. Current four S2/S4/S5/S6, four S3 and selected scheduler controls, ten existing SIGKILL/reopen cases, authored 95 + identity 3 + authority 27 + backup 15 + retention 16 and 24 source-only Node tests pass. API-red and all provisional/correction attempts remain retained.

**Scope:** MC18 scoped-preview and MC19 non-grant diagnostic/legacy-rejection subsets only. Full MC16/MC18/MC19/MC01–MC28, typed unknown/lifecycle delivery, S1, matching full native/hosted verification, independent review and app wiring remain open. Eligible managed backup/certification remains unsupported, not an integrated pass. Primary/prior worktree and historical artifacts are preserved. No commit/push, migration, live-data use or enablement. P0/P1 remain partial; P2–P5 and all six gates remain pending. Use the [master TODO](../../plans/AURELIAN_OPERATOR_ENGINE_TODO.md) for sequencing.

## Prior increment — managed selected-read final publication

The authorized [final-publication checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) separates opaque candidate preparation from fixed native ticket/slot publication, retains the shared independent-instance gate through final authored reservation/slot publication, and checks exact authority/source/client/request/selection and final cancellation/deadline state. It adds no consumer callback, app host, general writer or backup/certification grant.

[Prior increment verification](native-final-publication-verification.json): **32 tests × 10 = 320 executions**, zero failures/skips, **600 explicit bundle/SQLite fixture completions**. Four S3 compiling guard-removal variants fail intended assertions on both backends. Current S2/S4/S5/S6, selected scheduler controls, ten SIGKILL/reopen cases and authored 95 + identity 3 + authority 27 + backup 15 + retention 16 regressions pass. Two selected Node files pass 22 tests; do not relabel that as the historical full 24-test source CI run.

**Scope:** MC16 selected-read subset only. S1, complete MC01–MC28/MC16 and export/backup boundary closure, full matching native/hosted verification, independent review and app wiring remain open. Primary HEAD/index/status/dirty tracked content and prior synchronous checkpoint/evidence are preserved. No commit/push, migration, live-root use or enablement. P0/P1 remain partial; P2–P5 and all six gates remain pending. Use the [master TODO](../../plans/AURELIAN_OPERATOR_ENGINE_TODO.md) for current sequencing; older next-step/authorization statements below are historical.

## Prior implementation increment — isolated recovery-authority metadata core (task 2026-10-03)

The authorized [core checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CHECKPOINT_2026-10-03.md) implements a body-free native authority model on incumbent CAS, with separate revision/coverage counters, qualified irreversible denials, pending intent/outcome reconciliation, client/incarnation-bound non-Codable bindings and exact current certificate checks. A witness fixture controls challenge/head evidence outside backend locks. Assessment is only `fixtureAdmissibleDiagnostic`; no actual local body effect, provider authentication, scheduling or restore executor exists.

**Evidence:** [27 native tests × 10 = 270 executions](recovery-authority-characterization.json), zero failures/skips, **520 explicit completed backend fixtures**; five guard-removal controls detect challenge/digest/denial/certification/owner omissions. [32 SIGKILL/reopen cases](recovery-authority-process-characterization.json) preserve pre/post-commit outcomes and exact read-only replay. Independent fixture state exposes rollback; metadata, plain synthetic body files and witness heads are separately controlled, not proven independent failure domains. The new runner records unexpected Swift errors and verifies completion markers, correcting a provisional standalone accounting gap.

**Coverage:** the original 38-case specification stays unchanged. A [separate map](recovery-authority-acceptance-coverage.json) records **14 modeled / 14 partial / 10 deferred**, never 38 production passes. [Verification](recovery-authority-verification.json) records current-source hashes, scope/project/link checks, preserved historical evidence/index and 15 backup + 95 authored-work + 3 identity regressions, plus 48 retention executions/four controls. No full hosted/app/live workload, migration, enablement, provider connection, commit or push. The [implementation contract](../../decisions/AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CONTRACT_2026-10-03.md) limits metadata/journals and explicitly excludes actual body validation, replication/key/consent policy, production fencing and activation. P0/P1 and all six gates remain pending.

**Next:** review the isolated intent→incumbent-effect→outcome coordinator and read/admission denial overlay under owned fixtures; not provider hookup or live restore. New implementation authorization remains separate. Earlier evidence below stays historical.

## Prior planning increment — backup ownership and recovery authority (task 2026-10-03)

The [target contract](../../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md) defines an app-wide background backup owner, bounded scheduling/status, expiration/cleanup policy gates, independently recoverable body-free authority state, and an authenticated freshness witness. Authority revision and covered data/privacy epoch are distinct; a certificate cannot establish its own freshness or invalidate itself merely by being recorded.

The future authority-enabled path requires intent/denial before local effects, exact outcome reconciliation, current-head certification CAS and owner fencing. Saved locally, protected for recovery and authorized restore remain separate outcomes. The current exact-current preflight stays unchanged; no production recovery provider, automatic scheduling or restore executor was implemented.

**Specification verification only:** [38 acceptance cases](backup-recovery-authority-acceptance.json) and five required future sensitivity variants are recorded, not executed. The [document/scope verification](backup-recovery-authority-contract-verification.json) checks structure, links/hashes, unchanged executable files and prior index preservation; it is not runtime recovery or independent durability proof. Cadence/retention/storage values, provider authentication/failure domain/key recovery and metadata consent remain explicit production gates. P0/P1 and all six release gates remain pending.

**Next:** an isolated native authority/intent/certification state-machine prototype with deterministic fixture witness and failure/sensitivity tests. No provider connection, app wiring, production-store access or restore executor. Earlier implementation/test evidence below remains historical and unchanged.

## Prior increment — observation retention and restore preflight (task 2026-10-03)

Native background-only `deleteSourcePayloads(id:projectID:)` atomically revokes one native-fresh namespace and removes all its observation histories/envelopes, preserving a content-free tombstone. Legacy sources are rejected. Other observations and authored records/receipts/aliases are unchanged. Tombstones remain subject to the source-count bound; replay/reopen cannot renew them.

A read-only `assessRestore(_:registeredProjectIDs:)` recaptures current trusted native sources and checks physical scope, exact current bytes and independently supplied current project registration. Any changed snapshot is denied; missing/corrupt current authority is never replaced by the backup. Its non-Codable result is only a point-in-time diagnostic, not a restore permission or continued lease.

**Evidence:** 16 actual native tests across ten optimized repeats (**160 executions**, zero failures); four stale-byte/scope/membership/tombstone guard-removal controls produce their intended **2/2/8/2 assertion failures**. Current-source **15 backup + 95 authored + three identity standalone tests** pass. Backup characterization rerun on the changed native graph also passes **150 executions, 12 independent-writer cases, 24 death/replay cases and four sensitivity variants**. No full hosted suite/app launch was rerun.

**Scope:** logical namespace deletion only, not secure erasure, full-project erasure, backup expiration or live restore. Exact-current preflight also rejects harmless changes and cannot recover after loss of current authority. Retired aliases now close against validated payload-deleted tombstones; unexplained missing history still rejects. Older backups remain inspectable and can retain old bytes. No app/host/Sidebar wiring, production-store access, migration, enablement, execution or commit/push. Prior index entries/unrelated contents are preserved; existing source/document changes are not restaged. P0/P1 remain partial; P2–P5 and all six gates remain pending.

See the [contract](../../decisions/AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CONTRACT_2026-10-03.md), [checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CHECKPOINT_2026-10-03.md), [characterization](retention-fence-characterization.json), [current-source backup rerun](retention-fence-backup-characterization.json), and [verification](retention-fence-verification.json). [Pre-membership-review evidence](retention-fence-pre-membership-review-characterization.json) preserves the earlier passing result. Prior backup/host/legacy source hashes below are historical, not current-source hashes.

**Next:** production backup ownership/scheduling/expiration and recovery of independent current authority before any consequential restore or final production schema decision.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer PYTHONDONTWRITEBYTECODE=1 python3 tools/test_observation_retention.py --output /tmp/new-retention-evidence.json --repetitions 10 --controls
```

## Prior increment — concurrent native checkpoint pair (task 2026-10-03)

A new native backup primitive captures exact authored/observation payloads under **observation→authored persisted reservations**, releases source locks before validation/publication, and atomically publishes one complete native backup document through incumbent CAS. Linkage, schemas, hashes, exact receipts, original events and inactive namespace/deletion state are revalidated. Arbitrary-byte inspection returns counts, not a native snapshot or restore capability; portable archives use a separate non-admitting schema. Source roots/files must be distinct and existing; SQLite file-rebinding checks prevent retained handles from silently reading unlinked old databases.

**Evidence:** 15 actual standalone backup tests and **150 executions across ten optimized repeats**, zero failures; **12 independent-process writer cases**, **24 process-death/replay cases**, and **four reservation/hash/closure sensitivity variants** pass. Existing **95 authored-work + three identity standalone tests** also pass. Removing the observation reservation permits skew that closure validation rejects; removing the authored reservation weakens exclusion but need not corrupt a current atomic single-BLOB read. Prior complete publication survives pre-publication death; target complete publication survives post-publication death, with exact operation replay. SIGKILL is not power-loss proof.

**Bounds and scope:** 40 MiB combined raw / 64 MiB encoded, background-only I/O. These do not establish global RSS, scheduling/fairness or UI latency. No app call site/wiring, live restore, production-store access, migration, foreign archive admission, enablement, hosted/full-suite rerun or commit/push. Historical backups may contain later-deleted bodies or later-revoked eligibility; inspection does not authorize revival. The current app registry, editor/window state and external evidence files are not part of this pair. SQLite remains the preferred substrate, not a final indexed schema.

See the [contract](../../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CONTRACT_2026-10-03.md), [checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CHECKPOINT_2026-10-03.md), [characterization](backup-pair-characterization.json), and [verification](backup-pair-verification.json). The earlier 14-test result is preserved as [pre-file-identity-review evidence](backup-pair-pre-file-identity-review-characterization.json). Prior index entries/unrelated work/HEAD remain unchanged. **Next:** observation retention/deletion and stale-backup restore-admission fences, then production backup ownership/scheduling and remaining phase exits. P0/P1 remain partial; P2–P5 and all six gates remain pending.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash tools/test_checkpoint_backup.sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer PYTHONDONTWRITEBYTECODE=1 python3 tools/characterize_checkpoint_backup.py --output /tmp/new-checkpoint-backup-evidence.json
```

## Prior increment — legacy observation storage controls (task 2026-10-03)

The missing legacy JSONL/manifest comparison now passes **21 owned SIGKILL/restart cases**, **three throwing/retry cases with positive notification controls**, **three disposable hook-removal controls**, and **18 matched workload profiles**. All candidates receive the same synthetic observations (three projects, 12/48/192 unique works, four events per work, 1024-byte labels), with equal input fingerprints and fresh-instance event inventories. Native envelopes additionally preserve original bytes and admission. This is an observation comparison, not a legacy authored-store replacement or a comparison with historical mandate-write timings.

At 192 works, the median of two runs' append/capture-path p95s is **1.75 ms legacy / 55.44 ms bundle / 53.84 ms SQLite**. The legacy path is cheaper but has a weaker per-work cache and split JSONL/manifest publication. An after-JSONL kill leaves a known-ID-readable target absent from inventory. Failed calls can leave cache ahead of disk; same-instance retry can persist the event while reporting zero new events and issuing zero notifications. Malformed-manifest fallback, middle-line quarantine, trailing-line handling and independent-writer cache staleness are pinned compatibility limitations, not native corruption/freshness guarantees.

**Verification:** nine actual legacy store tests (macro off, four new regressions) plus 95 authored-work and three identity standalone tests pass. The complete macro-off probe compiles and passes; inactive hook blocks leave the HEAD legacy implementation unchanged, ignoring blank lines. The application project does not enable the probe flag. Source/harness hashes remain stable during the measured run; prior index blobs, unrelated work and HEAD remain unchanged. No hosted/full-suite rerun, app wiring/launch, enablement, production-store access, migration or commit/push is claimed for this slice. Prior 161-test hosted evidence below remains historical.

**Decision and next proof:** keep SQLite as the preferred substrate, not a finalized whole-ledger schema. Establish concurrent authored/observation backup consistency and retention/deletion/restore semantics before backend finalization and UI wiring. P0/P1 remain partial; P2–P5 and all six release gates remain pending.

See the [control contract](../../decisions/AURELIAN_OPERATOR_ENGINE_LEGACY_STORAGE_CONTROL_CONTRACT_2026-10-03.md), [checkpoint and measured table](../../decisions/AURELIAN_OPERATOR_ENGINE_LEGACY_STORAGE_CONTROL_CHECKPOINT_2026-10-03.md), [characterization](legacy-storage-characterization.json), and [verification](legacy-storage-verification.json). Task date is October 3; observed local test date is October 4. Reproduce with a new output path:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer PYTHONDONTWRITEBYTECODE=1 python3 tools/characterize_legacy_observation_storage.py --output /tmp/new-legacy-storage-evidence.json
```

## Prior increment — isolated native host (task 2026-10-03)

The new native host boundary passes **95 standalone authored-work + 3 identity tests**, **161 selected hosted tests**, and **140 host test executions across ten repeated runs**, with zero failures. Fourteen new regressions cover async selection/editor validation, shared factory/window identity, separate bounded command/read admission, dirty drafts, late cancellation/expiry, actual reserved-save outcomes, pressure/close/stop, conflicts/replay, recovery and locked final-clock sampling.

One owner has two serial lanes: eight active+queued commands and eight active+queued reads by default (combined sixteen, not eight globally). Store I/O does not hold the host window metadata lock. A separate draft generation prevents an old exact receipt from clearing newer edits. Close invalidates reads and preserves an original editor binding on a retained handle; caller-owned editor bodies/recovery are not wired. Active reserved writes report the actual store result, not false cancellation.

Seven host-control variants demonstrate targeted sensitivity: intact zero; final eligibility removed **8** expected assertions; reserved-write outcome **2**; newer-draft cleanup **2**; factory reuse **2**; early command-clock sampling **4**; early read-clock sampling **4**. Existing publication/fingerprint/namespace controls also retain their expected outcomes. The pre-clock-review 94/160/130-test evidence is retained under explicit historical names. All four existing native probe programs compile; Sidebar's existing 19-test harness and strict/source-hosted resource parity pass.

**Scope:** isolated native owner/factory/lifecycle seams only. The running app has no `openHost` call site or authored observation admission provider. No Sidebar/native editor UI/event-hook wiring, enablement, migration, execution, or commit/push. Prior staged blobs remain unchanged. Legacy synchronous window APIs are not exposed by host handles and must not be mixed with this path. No live responsiveness, sustained/global memory, C12, production backup/retention, phase exit, or release claim follows.

See the [native host contract](../../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CONTRACT_2026-10-03.md), [checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CHECKPOINT_2026-10-03.md), [verification](native-host-verification.json), and [controls](native-host-controls.json). Task date is October 3; observed local test date is October 4. The immediate isolated host dependency is addressed; comparable legacy storage controls, concurrent backup, observation retention/deletion and final backend/schema proof remain next, before remaining P0/P1 exits and projection wiring. All six release gates remain pending.

## Prior increment — read scheduling/publication (task 2026-09-30)

The isolated native scheduler/publication checkpoint passes **81 standalone authored-work + 3 identity tests**, **147 selected hosted tests**, **12 saturation/memory profiles**, and exact late-cancellation/deadline/checkpoint/lock/selection guard-removal controls. One per-service worker bounds active+queued requests to eight by default, coalesces pending same-window requests and publishes only to the current native window slot. Persisted authored snapshots stay reserved through the final ticket/slot checks. No arbitrary delivery callback or store I/O is placed in metadata binding/pull/invalidation.

At 192 synthetic works, an eight-result warm burst took **15.0–16.2 ms**; process peak RSS rose **13.2–14.6 MiB** from the pre-store baseline. Pressure cleanup dropped owned authored/namespace cache and slot-body counters to zero, while RSS remained around **20–22 MiB**. These are owned native object/process measurements, not live C12/UI, global memory bounds or secure erasure. Cancellation suppresses publication but does not preempt an in-progress filesystem/SQLite operation.

Current-source read/recovery regressions also pass: 24 paired profiles, read guard controls, 12 authored + 12 namespace process-death cases and six quiescent owned-rebuild profiles. The reference read policy remains default. One app-owned service, asynchronous selection/editor validation, pressure/window-close wiring, live ingress/restoration, legacy controls, backup/retention and final schema choice remain pending; all six gates remain pending.

See the [scheduling checkpoint](../../decisions/AURELIAN_OPERATOR_ENGINE_READ_SCHEDULING_CHECKPOINT_2026-09-30.md), [contract](read-scheduling-contract.json), [workload](read-scheduling-workload.json), [controls](read-scheduling-controls.json), and [current verification](read-scheduling-verification.json). Earlier 69/135 and 56/122 evidence remains immutable history.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/characterize_read_scheduling.py --output /tmp/new-read-scheduling-evidence.json
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/test_read_scheduling_controls.py --output /tmp/new-read-publication-controls.json
```

## Prior increment — selected-work reads (task 2026-09-30)

The new isolated checkpoint passes **69 standalone authored-work + 3 identity tests**, **135 selected hosted tests**, **24 paired read profiles**, and exact disposable fingerprint/namespace-lock controls. At 192 synthetic works, opt-in validated reuse reduces warm work/admitted-alias pairs from **113–118 ms p95 to 2.3–2.5 ms p95**; two bounded history pages take **2.0–2.3 ms p95**. Indexed warm queries perform zero decoding/validation, but still read/hash persisted bytes and retain native admission locks. Cold pairs remain **70–74 ms**; no production latency claim follows.

Native pages are bounded to 32 revisions / 512 KiB body bytes. Cursors bind owner, membership/read generation, exact checkpoint digest and work. Independent corrections, revocation, deletion, unavailable reads and corruption cannot be concealed by the cache. Reference validation remains the default; no running-app enablement or schema migration occurred.

Current-source recovery reruns pass 12 authored + 12 namespace SIGKILL/restart cases and six quiescent owned-rebuild profiles. All six release gates remain pending. Queue/cancellation, off-main-thread placement, retained-memory pressure, production backup/retention, legacy controls and integrated publication remain blockers.

See the [selected-read decision](../../decisions/AURELIAN_OPERATOR_ENGINE_SELECTED_READ_CHECKPOINT_2026-09-30.md), [contract/budgets](selected-read-contract.json), [paired workloads](selected-read-workload.json), [instrumentation-only baseline](selected-read-baseline.json), [sensitivity controls](selected-read-controls.json), and [current verification](selected-read-verification.json). Earlier evidence files are preserved, not rewritten.

Reproduce with new output paths:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/characterize_selected_reads.py --output /tmp/new-selected-read-evidence.json
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/test_selected_read_controls.py --output /tmp/new-selected-read-controls.json
```

**Historical scope:** the sections/tables below describe the previously published 56/122-test foundation checkpoint and its original proof boundaries. The new 69/135-test evidence above supersedes its selected test counts, not its pending integration/release gates.

## Implemented — prior published checkpoint

- `ContextAuthoredWork.swift`: project-qualified native work IDs; UInt64 versions encoded as canonical decimal strings; typed mandate, continuity, comparison and disposition records; frozen content-byte digests; exact revision review; optimistic version/head checks; explicit retention, correction, withdrawal, deletion and next-decision designation.
- Qualified aliases include project, native association, adapter namespace and external ID. Canonical length-prefixed decoding prevents delimiter collisions and rejects persisted cross-project alias mappings. These foundations do **not** qualify or repair existing Context observation histories.
- `ContextObservationAdmission.swift`: bounded in-memory namespace-before-merge foundation. Native registration handles wrap original event bytes; unknown, revoked, quarantined legacy/mixed and invalid sources cannot join authored work. Association writes/lookups default-deny without a provider and hold admission stable through publication. The running-app factory still has **no admission provider**; this catalog is not durable observation storage or live-adapter proof.
- `ContextDurableObservationAdmission.swift`: separate native observation ledger/root; namespace-before-capture publication; persisted project/adapter/origin membership; stable association IDs on independent process reopen; durable revocation/quarantine; original-byte envelopes; exact replay; project-scoped non-admitting archive export. Backend snapshot locks protect admission against independent namespace writers through authored publication. Both observation and authored stores remain isolated characterization candidates, not running-app services.
- `ContextAuthoredWindowSelection.swift`: independent window-local project/work/pin/follow state and opaque generation; explicit native bookmark files; immutable editor bindings; dirty-editor protection; locked window-bound submission and exact unknown-commit reconciliation. Native-instance disk reload is tested, not application window-restoration integration.
- `ContextAuthoredWorkStore.swift`: isolated whole-ledger bundle and SQLite characterization candidates, byte-level compare-and-swap, receipts and exact-request replay, changed-request rejection, unknown-commit reconciliation, scoped export and deletion replay invalidation. Missing stores are not silently reopened as empty stores. SQLite ordinary opens do not carry `SQLITE_OPEN_CREATE`.
- A single native service factory accepts an explicit app-owned root and registered project snapshot. It rejects a different root and is **not invoked by the running app**. Its SQLite wiring is experimental, not an evidence-complete production backend decision.
- Project registry exposes a readonly snapshot of already persisted valid identifiers. Tests show serialized identifiers survive reconstruction and legacy missing identifiers remain transient. No registry migration or silent legacy repair occurred.
- Native source/test target membership and actual `2O41.app/Contents/MacOS/2O41` ModernTests host paths are registered in the Xcode project.
- Sidebar strict compilation is reproducible through `sources/Browser/Sidebar/tsconfig.json`. ES2020/DOM and `types: []` avoid unrelated ambient packages. Regeneration leaves the existing `sidebar.js` byte-identical.

## Baseline repairs

1. Existing manifest dates were written using ISO-8601 but read with the default numeric-date decoder. `ContextWorkStore.loadManifest()` now uses the matching strategy. A new regression verifies live session/project association and observation date after reopening. The previously failing live-ingest coordinator test now passes.
2. Existing HOEGS, Rust parity and Workspace tree test calls were updated to their current Swift-imported APIs: optional duration unwrapping, `Data` feeding, callable cursor getters, nonnull fixture pointers, `ObjCBool` conversion, property assignment and throwing paste/trash overloads. Assertions retain their original behavioral intent.
3. The Rust parity helper now compares completed synchronous parser/terminal transitions and equal effective viewport dimensions. Joining threads pauses the executor; it does **not** drain queued tokens. A deterministic global-pause control failed with the old helper, then passed after this test-only correction. Ten repeated parity/fuzz iterations passed **190 test executions**. No production Rust engine or terminal behavior changed.
4. Authored ledger validation rejects corrupt receipts acknowledging an unrelated work. A regression runs this case against both candidate backends.
5. Storage characterization now reads back effective WAL/FULL/fullfsync/checkpoint-fullfsync settings, bounds bundle reads before allocating large payloads, limits SQLite BLOB allocation, exercises real permission denial and SQLite page-quota FULL, and injects partial-write/EINTR/ENOSPC through a narrow native syscall seam.
6. Twelve owned SIGKILL/restart cases reconcile receipts and exact request replay across both candidates. Bundle recovery removes exact owned prepared-file orphans under its writer lock; unrelated filenames remain untouched.
7. A legacy-store collision fixture demonstrates that reused raw work IDs can already contain two projects' event histories. This is a characterized compatibility limitation, not permission to admit the mixed stream through a new qualified display alias.

**Previous baseline blocker closed at the tested boundary:** the alternate-screen failure was an asynchronous test-helper completion error. The deterministic failed control and prior failed checkpoint are preserved in `verification.json`; a passing retry alone was not used as proof. The latest **122-test selected hosted regression passes**; immutable `verification-identity-checkpoint.json` preserves the previous passing 113/95-test checkpoints and earlier failed checkpoint. G-COMPAT remains pending for the future integrated feature and full agreed release regression, not because this selected baseline still fails.

## Verification

| Check | Result | Scope / limitation |
|---|---|---|
| Standalone authored-work XCTest | 56 tests, 0 failures | Includes identical candidate-backend cases and native identity/selection fixtures; not an app/UI test |
| Standalone ObjC project identity | 3 tests, 0 failures | Persisted snapshot/reconstruction and legacy behavior; not migration |
| Hosted authored-work XCTest | 56 tests, 0 failures | Actual ModernTests target importing app-native types |
| Hosted project identity | 3 tests, 0 failures | Actual test host |
| Selected hosted regression run | 122 tests, 0 failures; exit 0 | Selected scope only, not the entire ModernTests suite |
| Hosted live-ingest / reducer / store | 12 / 6 / 5 tests, 0 failures | Includes explicit legacy collision characterization |
| Hosted HOEGS adapter / Workspace tree | 9 / 9 tests, 0 failures | Selected existing regressions |
| Hosted Rust fuzz / parity | 2 / 17 tests, 0 failures | Also 190 executions across ten stress iterations |
| Authored process-death/restart harness | 12 cases, 0 failures, rerun with current sources | Before/after publication on both candidates; not power-loss proof |
| Durable namespace process-death/restart | 12 cases, 0 failures | Stable native membership/original bytes and exact capture replay across independent processes |
| Comparative growth / owned rebuild | 12 profiles, all integrity checks passed | Both candidates × 12/48/192 works × two fixture runs; not UI/session capacity proof |
| Sidebar existing harness | 19 tests, 0 failures | Existing naming/render bridge harness, not the new work-loop bridge |
| Strict TypeScript regeneration | Byte-identical runtime JS | TypeScript 5.9.2 from an existing installation; no install |
| Bundled Sidebar JS/HTML/CSS | Byte-identical to inspected source | Source/runtime resource parity for this host build |
| Baseline dirty-file hashes / HEAD | Unchanged | Pre-existing Sidebar, terminal, rail and other task-external work preserved |

The 39 KB executable is Xcode's debug launcher, **not evidence of a stub-only app**: the matching `2O41.debug.dylib` is approximately 188 MiB. Both payload hashes and bundled resource hashes are recorded in `verification.json`. The host was built ad-hoc with signing allowed, explicit Xcode macOS SDK, isolated DerivedData and temporary fixture stores. The existing test plan supplies `-suite iterm2-tests`. This is not complete app sandbox/credential/production-data isolation proof.

Reproduce standalone checks:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash tools/test_authored_work.sh
node --test tests/aurelian_sidebar_rename_test.mjs
node /Users/lesz/Developer/xi_pro_lab/node_modules/typescript/bin/tsc \
  -p sources/Browser/Sidebar/tsconfig.json --outFile /tmp/sidebar-proof.js
cmp sources/Browser/Sidebar/sidebar.js /tmp/sidebar-proof.js
```

The exact hosted command, SDK, result bundle location, failed control, prior failed checkpoint and current suite outcomes are in `verification.json`. `storage-process.json` durably records the twelve owned-process cases and source hashes. Reproduce that harness with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/characterize_authored_storage.py --output /tmp/new-storage-evidence.json` (output must not already exist). Raw temporary `.xcresult` bundles/logs remain at `raw_evidence_directory`; these are not guaranteed durable archives. Root `CLAUDE.md` remains absent, so applicable AGENTS/build/test guidance was used without inventing a root npm workflow.

## Identity / selection review

`identity-selection.json` records the prior identity checkpoint's source/log hashes, commands and proof limits. `identity-storage-process.json` preserves the new 12-case crash run; the earlier `storage-process.json` remains intact.

**Findings addressed:** the store previously accepted structurally qualified aliases without source admission. A disposable guard-removal control fails the new denial test on both candidates (one test execution, six assertion failures): it publishes a receipt and advances the work version when rejection is required. The guard-present implementation rejects with no receipt/version change. Checkpoint load now rejects malformed and foreign-project alias keys. Window-bound editor submission also closes the check/release/selection-change/publication race; gated publication tests exercise both backend candidates.

**Strengths:** original event bytes are unchanged; exact committed-request replay remains acknowledgment rather than renewed source admission; window generation, workVersion, preference persistence and authored receipts stay distinct; dirty editors retain their original binding after membership loss.

**Remaining high-priority boundary:** native integration must distinguish fresh ingress from already merged legacy histories **before capture**. The parser cannot infer provenance from event bytes. The in-memory catalog must not become a shortcut around durable namespace, restart admission, gap/backpressure and restore proof. All unqualified legacy histories remain denied—even apparently single-project histories—while existing Context inspection remains available.

**Verdict: Comment / dependency-gated, not approval for enablement.** Catalog/source and window locks intentionally cover publication for integrity. Production integration must schedule blocking I/O off the main thread and measure latency/backpressure. No live adapter, application restoration, bridge, editor UI or C12 capacity has been verified.

## Durable namespace / read-path review

`durable-namespace.json` records current source hashes, commands, the 122-test selected hosted result and scope boundaries. `durable-namespace-workload.json` records 12 namespace process-death cases and 12 growth/owned-rebuild profiles. `durable-authored-storage-process.json` preserves the current authored crash rerun; previous evidence remains intact.

**Resolved integrity finding:** a Swift-object lock alone does not stabilize a durable source against independent writers. `withLockedSnapshot` holds the bundle file lock or SQLite immediate transaction through the admission callback. Removing those persisted locks in a disposable control lets revocation finish during blocked authored publication on both candidates (one test, two expected assertion failures). The earlier control's two secondary consumed-signal waits are recorded, not treated as additional production failures.

**Remaining high-priority read finding:** current single-work/alias lookups reconstruct and validate full ledgers. At 192 synthetic works, both candidates have about 78 ms authored-write p95; reopen-plus-full-inventory inspection takes about 22 seconds. This is not startup or UI latency. Do not wire this lookup loop to production projections. SQLite remains preferred, but indexed selected-work read/invalidation proof must precede finalization. See the [storage/read-path decision](../../decisions/AURELIAN_OPERATOR_ENGINE_STORAGE_READ_PATH_DECISION_2026-09-29.md).

**Proof limits:** namespace persistence is tested across actual owned processes, but live fresh-ingress/legacy routing is not connected. Quiescent owned native snapshots rebuild into new fixture stores; foreign archive admission, concurrent production backup consistency and power-loss behavior remain unproved. Namespace retention/deletion and content-free diagnostics remain outstanding. No existing event file is rewritten or migrated.

Reproduce: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/characterize_qualified_observations.py --output /tmp/new-qualified-proof.json`. Output must be new. The helper uses marker-protected temporary roots and owns every killed process; no app or production store is opened.

## Comparative storage evidence — not a final selection

Both candidates pass the same isolated scenarios: publication-boundary exceptions, reopen/replay, duplicate/changed requests, stale/head conflicts, two independent concurrent writers, corrupt/unknown payloads, missing committed storage, scoped export, exact-byte roundtrip, deletion replay invalidation and twelve qualified synthetic associations.

| Candidate | Inspected mechanism | Demonstrated here | Missing characterization |
|---|---|---|---|
| Whole-file bundle | `flock`, prepared file, full sync, rename, directory sync | Boundary exceptions, real SIGKILL/restart, orphan cleanup, permission denial, real partial writes/EINTR, injected ENOSPC, CAS conflicts | Physical device-full/torn-write/power-loss behavior, indexed read/queue budgets and concurrent production backup policy |
| SQLite whole-ledger checkpoint | Verified WAL/FULL/fullfsync/checkpoint-fullfsync, immediate transaction | Same logical/crash/conflict cases, real permission denial and page-quota SQLITE_FULL with rollback | Physical device-full/power-loss behavior, indexed read/queue budgets and concurrent backup/checkpoint policy |
| Existing JSONL/manifest control | Separate event/manifest writes and cached observations | Baseline reopen regression, existing Context tests, explicit cross-project raw-ID collision | Equivalent full fault/performance characterization; no authored atomicity or namespace-isolation claim |

`SQLITE_FULL` here is a real SQLite page quota failure, not a physically filled filesystem. Bundle ENOSPC is a syscall-level injection after a real partial write. SIGKILL recovery is not power-loss durability. These distinctions remain explicit in evidence.

Whole-ledger prototypes use a shared 64 MiB limit during decode/publication; bundle reads bound allocation and SQLite limits BLOB length. This is not an established workload budget or indexed production schema. Sequential full-ledger growth/write and inventory inspection costs are now measured; queue growth, indexed-read budgets and UI-thread use still need characterization. Cold process-plus-inspection timings are not UI responsiveness measurements. The factory remains experimental and is not safe to connect merely because unit tests pass.

## Conformance and remaining work

- `conformance.json` maps all **R01–R48** to **T01–T18**, phases, responsible paths and available foundation evidence. No requirement or proof gate is marked fully passed from unit tests alone.
- `orientation-fixtures.json` seeds the six required synthetic profiles from specification section 21, independently of any generated projection. External/human adjudication remains pending; no human trial occurred.
- Twelve qualified synthetic associations across three fixture projects demonstrate model/store isolation only. **Zero live sessions and zero multi-window UI capacity are established by that test. C12 remains pending.**

Phase exits:

| Phase | Status | Next unresolved object |
|---|---|---|
| P0 | Partial | Selected baseline now passes; workload/performance budgets, fixture adjudication and final bridge contract freeze remain |
| P1A | Partial | Durable namespace/restart admission and window-state foundations tested; live ingress/coordinator/window-restoration integration and retention lifecycle remain |
| P1B | Partial | Crash/growth/owned rebuild measured; indexed native selected-work read proof, final schema/backend decision, production backup/retention/diagnostics and comparable legacy performance control remain |
| P2–P4 | Pending | Shared projection, validated main-frame bridge, native editors, Context navigation and Operator/Engine vertical slices |
| P5 | Pending | Live C12, full agreed regressions, accessibility, separately authorized human evaluation and explicit rollout |

**All six release proof gates remain pending.** Resume with indexed native selected-work read/invalidation evidence, remaining storage/retention/backup controls and final schema/backend decision. Connect live ingress, selection/restoration and P2 only after those dependency exits are reviewable. The selected baseline alternate-screen blocker is resolved. This is a dependency boundary inside the approved plan, not a request to approve the same plan again.

No live authored writes, preference enablement, migration, external execution, human experiment or commit was performed for this checkpoint. Existing feature behavior is unchanged apart from the narrowly tested manifest decoding repair.
