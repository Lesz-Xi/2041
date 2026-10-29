# 2041 / Aurelian — Operator + Engine Integration Plan

> **Current sequencing/status:** use the [master TODO and gate ledger](AURELIAN_OPERATOR_ENGINE_TODO.md). The merged build/CI repair is verified at main `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c`; the mutation boundary is specified in the [native mutation coordinator contract](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md). Earlier milestone/status and phase-level next-action text below retain their historical planning context; they are not current runtime or publication claims. P0/P1 remain partial, P2–P5 and all six release gates remain pending. The contract now records B01–B05 design selections and a fixture-v1 candidate/API freeze for review, including an explicit unsupported-writer scope amendment. Four unchanged-codec characterization checks are not API-red or coordinator acceptance. Chief has accepted M06 and authorized API-red/isolated implementation. The [synchronous vertical-slice checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md) records actual API-red, 200 standalone executions, ten SIGKILL cases and four compiling sensitivity controls. The [selected-read final-publication increment](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) now adds actual factory API-red, 32 × 10 current native tests / 600 backend fixture completions, four S3 variants and current regressions. The [managed export/backup increment](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md) now adds scoped non-admitting previews/count-only diagnostics, actual read-route API-red, 46 × 10 = 460 current native executions / 880 backend completions, five E sensitivity variants, five compiler type refusals and current regressions. This covers only MC18 preview and MC19 non-grant/legacy-rejection subsets; eligible managed backup/certification remains unsupported. The 200/320/460-execution milestones remain historical. The [current S1 physical-ordering checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) adds three tests and a compiling late-authority-publication control without changing canonical native implementation/API bytes: 49 × 10 = 490 executions / 940 explicit backend completions, zero failures/skips. All six named S groups now have compiling sensitivity evidence across fourteen variants, not full coordinator acceptance. The [MC01–MC28 coverage delta](../evidence/operator-engine-foundations/native-s1-mc-coverage-delta.json) names remaining obligations; MC25 independent same-effect clients/commit accounting is next, then MC26 repeat attribution and typed-unknown/bounds work. Complete MC16/MC18/MC19/MC acceptance, derived/mutation lifecycle delivery, matching full native/hosted acceptance and independent review remain pending. Unsupported mutation lifecycle/abort APIs require an explicit reviewed amendment, not silent implementation.

- **Version:** 0.1 — 2026-09-29
- **Status:** Approved for implementation; execution in progress. The isolated native host increment passes 161 selected hosted tests (95 authored-work), 95 standalone + 3 identity tests, 140 repeated host test executions and targeted host/publication/read sensitivity controls. A reused native factory owner now supplies bounded command/read lanes and opaque window handles; async validation, reserved saves, newer-draft protection, locked final-clock sampling and lifecycle seams are tested without holding window metadata locks across backend I/O. Defaults are eight commands plus eight reads, not a global eight-job cap. The running app still does not call this factory, supply authored observation admission, wire editor bodies/recovery or connect native lifecycle/Sidebar projections. The isolated legacy observation comparison now passes 21 process-boundary cases, three throwing/retry cases with positive notification controls, three hook-removal controls and 18 matched workload profiles; nine macro-off legacy tests and 95 authored-work + 3 identity standalone tests pass. Legacy remains a weaker cache/split-publication contract, not a replacement native backend. See the [legacy storage checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_LEGACY_STORAGE_CONTROL_CHECKPOINT_2026-10-03.md). The isolated native backup pair now passes 15 standalone tests, 150 repeated executions, 12 independent-writer cases, 24 death/replay cases and four sensitivity variants; it captures under ordered reservations and publishes/validates a complete pair without a live restore API. See the [backup pair checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CHECKPOINT_2026-10-03.md). The isolated [retention/preflight checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CHECKPOINT_2026-10-03.md) now passes 16 native tests across 160 executions and four guard-removal controls; namespace payload deletion retains revocation metadata, and read-only exact-current preflight denies stale bytes/scope or missing current registration/authority. Current-source backup characterization also passes 150 executions, 12 independent-writer cases, 24 death/replay cases and four controls. This is not live restore or a complete retention policy. The [backup ownership/recovery-authority target contract](../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md) now records ownership, policy gates, independent authority/freshness, intent ordering and certification/fencing requirements plus 38 specification-only acceptance cases. The newly authorized [authority-core checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CHECKPOINT_2026-10-03.md) implements the isolated metadata model and deterministic witness seams: 27 × 10 native test executions with 520 completed backend fixtures, 32 process-death/replay cases and five sensitivity controls. Separate coverage maps 14 modeled, 14 partial and 10 deferred cases, not 38 production passes. The original specification/historical evidence remain unchanged. The core performs no actual body effect/capture/provider/scheduler/restore action and is not app-wired. Live responsiveness/restoration/ingress, sustained/global memory/fairness, production backup ownership/scheduling/expiration, recovery of current authority after store loss, integrated retention policy and final backend/schema remain outstanding. Reference validation remains default; no app/bridge wiring, migration or commit/push occurred. P0/P1 remain partial; P2–P5 and all six gates remain pending. Historical 147/135/122-test evidence is preserved. See the [native foundation evidence](../evidence/operator-engine-foundations/README.md), [native host checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CHECKPOINT_2026-10-03.md), [host contract](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CONTRACT_2026-10-03.md), [storage decision](../decisions/AURELIAN_OPERATOR_ENGINE_STORAGE_READ_PATH_DECISION_2026-09-29.md) and [scheduling checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_READ_SCHEDULING_CHECKPOINT_2026-09-30.md).
- **Task Type:** Implementation planning · **Mode:** Strict.
- **Goal:** Integrate the advisory, evidence-linked work loop thoroughly, including a verified 10+ session workflow, without changing ordinary terminal use or implying external execution authority.
- **Relevant Context:** [Specification v0.1](../specs/AURELIAN_OPERATOR_ENGINE_SPEC.md), [D1–D7 decisions](../decisions/AURELIAN_OPERATOR_ENGINE_PRE_SPEC_DECISIONS_2026-09-29.md), [architecture research](../research/AURELIAN_OPERATOR_ENGINE_ARCHITECTURE_RESEARCH_2026-09-29.md).
- **Expected Artifact:** A dependency-ordered implementation and verification plan with bounded ownership, deliverables, acceptance gates, and rollback behavior.
- **Claim Boundary:** Source facts and planning inferences are distinguished from proposed behavior. No implementation, capacity, durability, security, or UX-benefit claim is established by this plan; implementation evidence is recorded separately.
- **Authorization:** Chief explicitly approved executing this plan. Implementation and isolated verification proceed under its dependency/proof gates. Ordinary-user enablement, live-data migration, external execution and human experiments retain their separate authorization boundaries; no repeat approval of this plan is required.

## 1. Integration decision

**Build the native truth boundaries before the interface that displays them.**

```text
P0  Baseline, contracts, fixtures, toolchain
 ↓
P1A Canonical identity and revision semantics
 ↓
P1B Authored storage characterization and native authoring service
 ↓
P2  Validated shared projection and Context navigation
 ↓
P3  Operator vertical slice
 ↓
P4  Engine / comparison vertical slice
 ↓
P5  Concurrent-session proof, regression, evaluation, rollout
```

This refines the specification's P0–P5 sequence without changing its product scope. Each phase exits with an inspectable patch, tests, and evidence; a blocked gate stays blocked rather than becoming a caveat on release.

**Real object of integration:** A selected work and its exact authored revisions, qualified observations, supporting evidence, and corrected next decision—not a session fleet or a generic agent-state object.

**Cut:** No new Run/Retry/Cancel/Send/Publish controls, execution grants, automatic continuity admission, scientific compiler, mandatory mandate, or competing Context dashboard.

**Tradeoff:** Native identity, revision, persistence, and recovery add complexity and attention. The loop must demonstrate sufficient accuracy/correction benefit against Context plus a manual note. Reduce complexity if it fails that comparison.

## 2. Established seams and material unknowns

| Evidence / assumption | Classification | Planning consequence |
|---|---|---|
| `ContextWorkRecord` has multiple session links and run IDs | Source-supported | Preserve many sessions/runs per work; do not create one Operator per terminal |
| Default `ContextWorkCoordinator` uses `.appStore`; `ContextWorkLiveHub.shared` uses the same store | Source-supported | Per-window selection can coexist with shared observations; new authored storage also needs one app-wide writer/service |
| Current store caches appended events before completing JSONL/manifest persistence | Source-supported behavior, not a demonstrated failure incident | Characterize legacy behavior; never copy its success semantics into authored receipts without proof |
| Existing store falls back to a temporary root when Application Support is unavailable | Source-supported | New durable authorship must fail closed/read-only if its durable root is unavailable, not claim temporary storage is durable |
| Sidebar/native bridge and legacy `create` facet exist | Source-supported | Extend a validated message family; preserve wire/preference compatibility |
| Exact sidebar regeneration command | Unknown in inspected Sidebar/tools paths | Find or establish a pinned reproducible generation step in P0; do not assume a root npm build |
| Test wrapper/CI disable signing; Makefile warns disabled signing may create a stub/stale app | Source-supported guidance discrepancy | Verify a working signed/ad-hoc test build and loaded resources before accepting baseline test results |
| Durable authored backend, alias isolation, and 12-session responsiveness | Unknown | Characterization and integration proof are release gates |
| Better resumption from richer records | Product hypothesis | Independent fixture answers and separately approved human comparison |

Source anchors: `sources/ContextWorkflow/ContextWorkModels.swift`, `ContextWorkCoordinator.swift:31–45`, `ContextWorkLiveIngest.swift`, `ContextWorkStore.swift:60–92`; `Makefile:35–45`, `tools/run_tests.expect`, `.github/workflows/test.yml`.

**Next action:** Resolve these unknowns in their assigned phase; no recommendation may silently become an implementation fact.

## 3. P0 — Freeze the baseline and implementation contracts

### Work

1. Capture HEAD, relevant dirty-tree/index fingerprints, feature flags, tool versions, baseline app/resource identity, and applicable contribution/build guidance. Existing sidebar/native changes overlap this task's future files: preserve them and review task-owned hunks separately.
2. Resolve the signing/test-runner discrepancy. Confirm the tested executable and bundled Sidebar resources actually reflect the chosen source snapshot; compilation success alone is insufficient.
3. Find the Sidebar TypeScript generation process. If none is established, specify a minimal pinned process, validate it on a copy, and review it before changing generated output. No unrequested installs or dependency updates.
4. Establish isolated test stores, temporary fixture projects, and an isolated test app/profile. Do not use ordinary app records, real credentials, or active working sessions as fault-injection targets.
5. Freeze v1 typed contracts: native IDs/qualified aliases, exact revision bytes/digests, UInt64 versions on the wire, command/result schemas, feature prerequisites, surface generations, payload limits, cursor rules, and native editor ownership.
6. Prepare six independently adjudicated fixture profiles from spec Section 21, covering coding and design. Preserve Context plus one manual note as the baseline.
7. Create a conformance ledger: each R01–R48 → responsible module/phase → T01–T18 → evidence location → pending/passed/blocked. Document any approved spec amendments rather than silently changing semantics.
8. Define the C12 concurrency scenario in Section 9 and freeze workload/performance acceptance budgets after baseline measurement, before testing the new path.

### Deliverables

- Baseline/toolchain report and reproducible test/resource-generation instructions.
- Fixture data plus independent expected answers and source-support judgments.
- Conformance ledger and bounded implementation batch/file ownership.

### Verification / exit

Relevant existing Context native tests and Sidebar harness run on a verified matching build. Existing failures are recorded as baseline failures, not hidden by retries or attributed automatically to this feature. Toolchain blockers pause dependent work.

**Tests:** Establish baseline for T01–T18; do not mark future feature tests passed.

**Next action:** Approve contract freeze and the isolated foundation/characterization batch.

## 4. P1A — Canonical identity and pure revision semantics

### Work

1. Prove native project identifiers survive restart, including legacy projects missing an identifier. Require explicit project selection for authored records; directory changes do not silently move authorship.
2. Implement the native canonical-work resolver and qualified observation associations. Native adapter/import identity plus project qualifies external IDs; producer labels remain attribution, not authentication.
3. Characterize existing legacy stream/cache collisions. A qualified UI label is not isolation: ambiguous or already mixed histories cannot be admitted as authoritative associations. Preserve existing event bytes and expose unresolved linkage.
4. Ensure new stream handling preserves namespace before merging. If Context changes are necessary, review backward-compatible mapping/migration separately; do not rewrite legacy history in place as host-authored events.
5. Implement pure typed models/reducers for mandate revisions, target-compatible dispositions, continuity admission/correction/resolution, comparison revisions, and next-decision selection.
6. Freeze exact typed content bytes once, then hash/store those bytes. Enforce size/Unicode/schema/version bounds, reference lineage, same-work supersession, and cycle prevention.
7. Define the per-window selection/generation state separately from shared workVersion and authored data. Session focus/closure/restart is not permission or human identity.

### Deliverables

- Native identity resolver and pure authored-state reducer, with narrow interfaces.
- Qualified association fixtures and legacy ambiguity characterization.
- Deterministic state-transition and conflict tests.

Suggested new native responsibilities may live in `sources/ContextWorkflow/` beside existing modules. Names and file count remain implementation choices; do not instantiate a service per record type.

### Verification / exit

Same external work/run IDs across projects/adapters remain isolated. Same-directory unrelated work stays separate. Changed revisions do not inherit acceptance. Corrections replace current retrieval without destroying history. Two windows can select different work without shared selection mutation.

**Tests:** T04–T07 and pure portions of T03/T10/T14. **Gate:** G-IDENTITY.

**Next action:** Freeze canonical/reference and reducer contracts before durable writer integration.

## 5. P1B — Storage characterization and native authoring service

### Work

1. Characterize current JSONL/manifest behavior as the compatibility/control baseline. Compare SQLite and versioned whole-file bundles under the same isolated failure harness; avoid three production implementations.
2. Test interruption around every publication boundary, disk-full/permission errors, missing/corrupt payloads, duplicates, concurrent corrections, restart, export/rebuild, deletion/replay, and unknown commit status.
3. Select the backend only after recording outcomes and tradeoffs. SQLite favors related atomic updates but needs journal/synchronous/backup/migration decisions; bundles favor inspectable files but need explicit multi-record publication and recovery semantics.
4. Implement one app-wide authored writer/service; windows own editors and selection, not independent writers to the same durable files. Keep observation storage logically distinct.
5. Implement compare-and-swap workVersion/head checks, target-compatible dispositions, atomic head/revision/receipt changes, and request-ID idempotency. Same request/same content returns the receipt; changed-body reuse rejects.
6. Return committed, rejected-with-no-new-commit, or unknown_commit. Publish caches only after the documented commit boundary; query unknown status by request ID before retrying.
7. Reject durable writes when Application Support is unavailable; never silently use a temporary store as successful durable authorship.
8. Implement withdrawal, deletion/tombstone/generation behavior, explicit export preview, and exact-byte rebuild validation. No automatic foreign-import admission or live-data migration.
9. Add content-free diagnostics for request outcome, version conflict, queue delay, recovery, and privacy invalidation. Do not log raw prompts, notes, paths/locators with secrets, or evidence bodies.

### Deliverables

- Comparative storage report and backend/configuration decision.
- Native authoring service and recovery/export/retention implementation.
- Fault-injection evidence and migration/backup/rollback boundaries.

### Verification / exit

No phantom Saved state, partial visible authored commit, lost correction, blind retry, or resurrected deleted payload. Unknown schemas open read-only/error rather than being overwritten. Observation-store compatibility is preserved.

**Tests:** T12–T15; integrated T05–T07. **Gates:** G-STORAGE and G-RETENTION.

**Next action:** Prototype the native authority/intent/certification state machine under the [backup ownership/recovery-authority contract](../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md), using a deterministic fixture witness and the 38 acceptance specifications. No production provider connection, timers, app wiring, migration or restore executor. The contract requires independently recoverable current authority plus fresh authentication; another local file or an old signature is insufficient. Provider/failure-domain/key/consent selection and cadence/retention/storage policy values remain production blockers. Keep exact-current preflight as the implemented baseline, production schema selection open and all phase/release gates pending.

## 6. P2 — Shared projection, validated bridge, and Context navigation

### Work

1. Extend `ContextWorkCoordinator`/snapshot responsibilities through narrow collaborators. Join authored work to qualified observation streams without synthesizing runs, passes, or observation timestamps.
2. Publish versioned readonly DTOs with discriminated states for selected work, intent, review, availability, attribution, storage, operations, and comparisons. No new TypeScript `any` escape.
3. Integrate delegates through `PseudoTerminal`, `iTermRootTerminalView`, and `iTermWorkspaceRailView` without dependency/retain cycles. Keep persistence and report parsing out of terminal-view orchestration.
4. Validate the actual expected WKWebView, main frame, bundled document/navigation boundary, schema, command fields, size, scope, generation, and native lookup membership. Scheme-only checks or caller-supplied project IDs are insufficient.
5. New Web messages may request selection/navigation/native editors/confirmation; they cannot submit arbitrary durable bodies, shell commands, scripts, or legacy plugin actions.
6. Navigate Context to exact qualified work/run/evidence. Missing/changed targets remain unavailable; no same-title substitution or fallback to an unrelated work.
7. Bound projection pages and envelope/excerpt sizes. Use native scope/revision-bound cursors, generation checks, cancellation of obsolete lookups, and coalesced UI invalidations.
8. Keep source I/O, hashing, persistence, and projection assembly off the main thread. UI refresh coalescing may omit obsolete visual snapshots, not silently discard unique durable events or authoring receipts.
9. Add the default-off work-loop feature prerequisite without silently enabling Context flags or modifying legacy scripts/plugins. Test absent/unsupported projections and unknown message versions.

### Deliverables

- Shared native projection and validated work-loop message family.
- Exact Context navigation and bounded Sidebar rendering interfaces.
- Bridge rejection, scope, and asynchronous-selection tests.

### Verification / exit

Cross-project messages, remote/foreign frames, stale generations, oversized Unicode bodies, unsafe versions/cursors, unknown fields, and executable locators reject before effects. Operator/Engine/Context agree on work within each window.

**Tests:** T01, T03, T09, T11, T16, T17. **Gate:** G-BRIDGE.

**Next action:** Connect native authorship through the Operator editor only after validation tests pass.

## 7. P3 — Operator vertical slice

### Work

1. Replace enabled Operator's session-centered primary view with selected-work purpose, advisory intent, exact review state, retained next decision, and limitations. Preserve session access in Workspace and legacy feature-off behavior.
2. Implement native mandate editing: local dirty draft, Save draft, Save intent, exact-revision review, and history. Save intent publishes revision/disposition/receipt together without external dispatch.
3. Implement explicit continuity retention, correction, question resolution, withdrawal, and next-decision designation. Suggestions/prefilled text remain drafts until explicitly retained.
4. Bind editors to original project/work/generation/version. Dirty selection/close offers Save/Discard/Stay; concurrent change offers conflict/current-revision review, never silent retarget or last-writer-wins.
5. Show Saved locally, Advisory, and missing/support warnings independently. Preserve keyboard access, meaningful labels, focus return, non-color states, and bounded rail presentation.
6. Exercise begin → save → restart → resume → correct → inspect history as one vertical path with absent and changed evidence.

### Deliverables

- Native mandate/continuity editors and enabled Operator projection.
- Complete advisory-authoring/resumption workflow.
- Dispatch spies and editor/conflict/accessibility tests.

### Verification / exit

Accepting/saving intent invokes zero terminal/script/plugin/tool actions. Edited intent needs new acceptance. Corrections are current only when explicitly retained. No observed run stays absent; authored save is not a completion/verification badge.

**Tests:** T02, T05–T07, T15, T17. **Gate contribution:** G-UX comprehension prerequisites.

**Next action:** Integrate evidence inspection/comparison without expanding execution authority.

## 8. P4 — Engine and comparison vertical slice

### Work

1. Render supported inspection operations and qualified observations for selected work. Observation capability booleans must not enable execution controls.
2. Preserve outcome, attribution, freshness, and evidence availability independently: Reported succeeded, observation disconnected, and No observed run have different meanings.
3. Enable exact run/evidence inspection in Context and focus only native-resolved associated sessions. Closed/unresolved sessions report unavailable rather than selecting a substitute.
4. Implement native comparison drafts and complete reviewed saves: exact baseline/variant, question, conditions, authored interpretation, limitations, result, and revision-bound accepted_comparison disposition.
5. Test wrong-task/wrong-condition comparisons despite valid links. Permit inconclusive/not_comparable; do not compute unsupported scores or causal effects.
6. Retain conclusion opens a prefilled continuity editor only. A separate explicit Retain action admits its exact comparison/support references.
7. Display Engine while preserving v1 `create` facet wire/preferences, accessible naming, menus/tooltips, and legacy client/feature-off compatibility.

### Deliverables

- Engine observation/inspection view and optional comparison editor.
- One complete compare → inspect evidence → retain/correct next-decision path.
- Source/runtime Sidebar parity and legacy-facet compatibility tests.

### Verification / exit

Engine has no hidden execution-control route. Changing sources or comparison revisions never silently preserves current support/acceptance. Comparison interpretation remains human judgment, not an evaluation pass or scientific proof.

**Tests:** T08–T10, T16, T17. **Gate:** G-COMPAT.

**Next action:** Run integrated C12/recovery/regression proof before ordinary-user enablement.

## 9. P5 — Concurrent-session proof, evaluation, and guarded rollout

### 9.1 C12 — Explicit 10+ session acceptance scenario

C12 refines existing T01/T03/T04/T07/T12/T17 coverage; it does not silently add/change the specification's numbered requirements.

1. Use **at least 12 active sessions, three fixture projects, and two windows**, including several sessions for one work and unrelated work sharing a directory.
2. Include instrumented fixture runs and ordinary uninstrumented shells. Use safe local synthetic workloads; no external models, private transcripts, or production data.
3. Deliberately reuse producer/work/run IDs across scopes; include multiple source associations, late/out-of-order/duplicate observations, disconnects, closed sessions, and changing directories.
4. Rapidly switch/pin selection while hashing/resolving sources and refreshing projections. Verify each window keeps its selected work and late results cannot publish into a different scope.
5. Submit conflicting edits/corrections from both windows. Exactly one conflicting authored version may commit; others return explicit conflicts. Replay identical requests and reconcile unknown results.
6. Restart the isolated test host after synthetic interrupted writes; verify exact head/receipt/revision and session-association recovery.
7. Measure baseline/new-path input responsiveness, selection-to-correct-projection latency, p95 lookup/save latency, CPU, memory, queue depth/age, and recovery time. Record workload rate, hardware, source version, warm/cold conditions, and flags.
8. Assert **zero wrong-scope associations, false Saved acknowledgments, lost committed authored changes, or stale cross-work publications**. Reconcile unique accepted fixture observations; overflow/gaps must be explicit, not silently called complete observation.
9. Compare against budgets frozen in P0, not thresholds invented after results. Optional 25-session stress is exploratory, not a new supported-capacity marketing claim.

Deterministic harness tests precede an isolated real-app run. Simulated session identifiers alone do not establish live UI capacity. If responsiveness fails, measure the actual bottleneck before adding batching/indexes or changing persistence.

### 9.2 Regression and product evaluation

1. Run all T01–T18 evidence paths plus C12; rerun relevant Context/native and Sidebar regressions on the final matching binary/resources.
2. Verify normal terminal, Workspace, scripts, companion hooks, plugin actions, import/source inspection, and feature-off behavior remain unchanged. New acceptance must not invoke any of those execution paths.
3. Complete native keyboard/VoiceOver, narrow/long-content, focus, error, and non-color-state checks. Use a separately approved UI inspection workflow; screenshots supplement interaction tests rather than replace them.
4. Validate baseline/proposed views for the six fixture profiles. Keep purpose, enforcement level, last evidenced result, and next decision independently correct.
5. Seek separate approval for a Chief-only counterbalanced usability comparison. False enforcement/unsupported-verification beliefs are failures; 60-second orientation remains provisional. Do not claim population productivity from a local trial.
6. If accuracy does not improve while burden grows, cut fields/review/path complexity before expanding features.

### 9.3 Release and rollback

1. Keep the feature default off until G-IDENTITY, G-STORAGE, G-BRIDGE, G-RETENTION, G-COMPAT and applicable G-UX evidence are reviewed.
2. Enable only in an explicit local trial after approval; retain a documented gate/evidence report, schema version, known limitations, and rollback instructions.
3. Disable new projections/authoring without deleting authored data or changing existing terminal behavior. Older code must not downgrade/overwrite unknown authored schemas.
4. Any future migration uses reviewed backups, dry-run validation, interruption/recovery tests, and separate authorization. Feature disable is not a substitute for reversing destructive data migration.
5. Record diagnostic outcome/version/performance information without source content. Do not silently turn on external telemetry.

**Deliverable:** A release-readiness report with every requirement's evidence, C12 results, unresolved blockers, and honest limits. **Next action:** Seek explicit enablement approval; do not infer it from passing unit tests.

## 10. Verification execution and evidence contract

### Planned entry points — not executed by this planning pass

- Native tests: `iTerm2.xcodeproj`, shared `ModernTests` scheme and `ModernTests/ModernTests.xctestplan`. Existing entry points include `make test`/`tools/run_tests.expect` and CI `xcodebuild test`; signing/runtime-resource identity must be resolved in P0 before choosing the final command.
- Sidebar harness: `node tests/aurelian_sidebar_rename_test.mjs`, after reading its current implementation and freezing baseline behavior; add focused fake-DOM/VM tests for the new projection/intent contracts.
- Sidebar typecheck/generation: actual command/toolchain remains a P0 deliverable, not an assumed npm workflow.
- Build/UI tests: isolated matching test app, captured result bundles/logs, no auto-install/restart of Chief's active app.

Each evidence record includes source snapshot/dirty-tree identity, command, toolchain, fixture version, target/configuration, result/exit code, and artifact locator. Passing unit tests do not prove WebView-origin isolation, power-loss durability, live session capacity, or product benefit; record the appropriate integration/fault/runtime/human evidence separately.

Use bounded timeouts and safe cleanup. Do not blindly execute repository setup/clean/install targets: some targets alter dependencies/submodules or the installed application. No package installs, development server, app launch, destructive cleanup, or API calls during planning.

**Next action:** Establish the verified command matrix in P0, then run and record the appropriate tests at each phase.

## 11. Ownership, review, and approval boundaries

- Native foundation lane owns canonical identity, pure records/reducers, authoring persistence, and typed operation semantics.
- Native integration lane owns coordinator/view delegates, native editors, Context navigation, and WKWebView validation.
- Sidebar lane consumes frozen DTOs/fixtures, owns rendering/accessibility/naming and source/generated parity; it cannot invent state, identity, permissions, or write authority.
- Verification lane owns independent negative fixtures, fault/concurrency tests, resource-identity checks, and conformance evidence; expectations must not be produced by the view under test.

These are bounded responsibilities, not a claim that agents have been spawned. Parallel work starts only after shared contracts are frozen and file ownership is assigned. Serialize edits to shared coordinator/view/project files; require an explicit handoff for overlapping changes. Review each batch before widening the boundary.

No unrelated refactor, new app server, terminal-engine rewrite, SER mutation, copied package internals, or generic state-object consolidation. Keep context evidence, authored continuity, optional comparisons, and execution authority distinct.

## 12. Definition of done

- [ ] All R01–R48 have reviewed evidence through T01–T18; C12 has deterministic and isolated live-app results.
- [ ] Identity/alias scopes, exact revision binding, conflict/idempotency behavior, and support warnings are demonstrated.
- [ ] Selected backend passes the documented fault/restart/export/delete tests with honest durability limits.
- [ ] Bridge-origin/frame/navigation/scope rejection is demonstrated within the first-slice threat model.
- [ ] Operator/Engine/Context form one optional usable loop with no execution grants or fabricated observations.
- [ ] `create` compatibility, feature-off behavior, source/runtime parity, accessibility, and ordinary terminal regressions pass.
- [ ] Product evaluation supports the claimed local benefit, or the path is simplified and reevaluated; unapproved human evaluation remains pending and blocks its claims.
- [ ] Rollback preserves data; migrations and enablement have explicit approval.
- [ ] Documentation describes implemented behavior and remaining limits, not a planned capability presented as available.

**Requested next approval:** P0 baseline/contract closure plus P1A/P1B isolated native foundation and storage characterization. Do not begin P2–P5 implementation until those gates are reviewed; no live-data migration or human trial is included in that approval.
