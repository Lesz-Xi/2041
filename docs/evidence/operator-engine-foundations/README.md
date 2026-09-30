# Operator + Engine — native foundation checkpoint

Task date: 2026-09-29. Tests observed on the machine's local 2026-09-30 clock.

**Status: partial implementation, not a release-ready integration.** Chief approved execution of the integration plan. This checkpoint implements isolated native foundations and records their proof boundaries. It does not claim P0/P1 exits, UI completion, production storage selection, or live multi-session capacity.

## Implemented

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
