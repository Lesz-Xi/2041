# Operator + Engine — master TODO and gate ledger

## 1. Scope and how to use this list

**Scope: the entire approved Operator/Engine integration workstream**, including native foundations, privacy/recovery dependencies, P0→P1A→P1B→P2→P3→P4→P5, all R01–R48/T01–T18, C12 and all six release gates. This is not a backlog for unrelated terminal rendering, design experiments or other projects. Later execution/scientific/expanded-memory capabilities are listed only as excluded, separately specified boundaries.

Snapshot baseline: remote `Lesz-Xi/2041` main `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c`. Its [post-merge CI run](https://github.com/Lesz-Xi/2041/actions/runs/37246120942) passed native/source/Python gates. Authoring this list does not execute future tests or close product gates.

**Current authorization: accepted fixture-v1 scope/API candidate, actual XCTest API-red and isolated implementation/proof**, following Chief's “Authorized. Proceed thoroughly.” The [synchronous vertical-slice](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md), [selected-read final-publication](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) and [scoped export/backup](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md) checkpoints record actual progress and remaining gaps. The [S1 physical-ordering checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) now supplies the formerly missing S1 control and an explicit MC coverage delta without changing native implementation/API bytes. No commit/push, live-data migration, app enablement, provider operation or human trial is claimed. Preserve original dirty files/index; work from isolated task-owned branches.

Canonical references: [specification](../specs/AURELIAN_OPERATOR_ENGINE_SPEC.md), [approved integration plan](AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md), [D1–D7 decisions](../decisions/AURELIAN_OPERATOR_ENGINE_PRE_SPEC_DECISIONS_2026-09-29.md), [historical conformance ledger](../evidence/operator-engine-foundations/conformance.json), [new coordinator contract](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md).

- `[x]` = the narrowly described deliverable exists with linked evidence, not a phase/release pass.
- `[ ]` = incomplete, including partial work whose integrated exit is not proved.
- **PARTIAL** = isolated implementation/evidence exists; closure below remains outstanding.
- **GATED** = a dependency review or additional authorization must happen first.
- Update a checkbox only with exact source snapshot, test/command, result and evidence locator. Keep failed/earlier evidence historical. Source integration ≠ app integration; model coverage ≠ production acceptance.

| Order | Current status | Exit owner / next boundary |
|---|---|---|
| P0 | PARTIAL; build gate repaired, fixture gold/budgets/contract closure pending | Native + verification; freeze and review remaining baseline |
| P1A | PARTIAL isolated identity/reducers/admission/window state | Native + verification; prove app ingress/restoration and scope round-trip |
| P1B | PARTIAL isolated stores/host/backup/retention/authority | Native + verification; coordinator proof, production schema/retention decisions |
| P2 | PENDING / GATED | Native integration + Sidebar; validated shared projection/bridge |
| P3 | PENDING / GATED | Native editors + Sidebar; advisory Operator loop |
| P4 | PENDING / GATED | Native editors + Sidebar; inspection/comparison loop |
| P5 | PENDING / GATED | Verification + independently adjudicated evaluation; C12/regression/rollout |

## 2. Completed bounded milestones — do not redo or inflate

- [x] H01 — Record approved D1–D7, specification R01–R48/T01–T18 and phase plan ([decisions](../decisions/AURELIAN_OPERATOR_ENGINE_PRE_SPEC_DECISIONS_2026-09-29.md)).
- [x] H02 — Implement isolated authored identities, exact revisions/dispositions/receipts, optimistic conflicts and restart/replay foundations ([foundation evidence](../evidence/operator-engine-foundations/README.md)).
- [x] H03 — Implement qualified native observation admission, namespace-before-capture and original-byte envelopes; keep legacy histories non-authoritative ([foundation evidence](../evidence/operator-engine-foundations/README.md)).
- [x] H04 — Implement isolated window selections/editor bindings, selected reads and persisted-byte validation; no live UI claim ([selected-read checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_SELECTED_READ_CHECKPOINT_2026-09-30.md)).
- [x] H05 — Implement bounded read scheduling/publication and isolated native host; bodies/lifecycle remain app-unwired ([host checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CHECKPOINT_2026-10-03.md)).
- [x] H06 — Characterize legacy observation storage and bundle/SQLite candidates; SQLite preferred, final indexed schema not selected ([storage decision](../decisions/AURELIAN_OPERATOR_ENGINE_STORAGE_READ_PATH_DECISION_2026-09-29.md), [legacy checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_LEGACY_STORAGE_CONTROL_CHECKPOINT_2026-10-03.md)).
- [x] H07 — Implement isolated ordered checkpoint-pair capture/publication and historical validation ([backup checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CHECKPOINT_2026-10-03.md)).
- [x] H08 — Implement namespace payload deletion and exact-current restore diagnostic, not secure erasure or activation ([retention checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CHECKPOINT_2026-10-03.md)).
- [x] H09 — Write backup ownership/recovery-authority target design and 38 specification cases ([target contract](../decisions/AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md)).
- [x] H10 — Implement isolated body-free authority metadata model; coverage is 14 modeled / 14 partial / 10 deferred ([authority checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CHECKPOINT_2026-10-03.md)).
- [x] H11 — Publish/review/merge the six source PRs in dependency order; this is source integration, not release acceptance ([repository PR history](https://github.com/Lesz-Xi/2041/pulls?q=is%3Apr+is%3Amerged)).
- [x] H12 — Merge clean-checkout/CI repair PR #7 and verify exact merged tree plus post-merge hosted checks ([CI checkpoint](../decisions/AURELIAN_CLEAN_CHECKOUT_CI_CHECKPOINT.md), [merge receipt](https://github.com/Lesz-Xi/2041/pull/7#issuecomment-5985922220)). Native: 2,598 reported / 72 skipped / zero failures; source: 24 passed; Python: 147 passed; mypy: 37 files.

## 3. NOW — contract-first coordinator slice

**Depends on:** H08/H10/H12. **Owner:** native foundation + verification. **Boundary:** proposed owned-fixture operation, no live executor.

- [x] D01 — Author reviewable coordinator contract, representation alternatives, operation identity, outcome table, route inventory and limits.
- [x] D02 — Author whole-workstream TODO with requirement/test/gate coverage.
- [x] D03 — Capture merged base and preserve original checkout HEAD/index/status/dirty tracked content.
- [x] M01 — Select B01 at design level: separately versioned managed envelopes, canonical command/receipt proof fields and whole-physical-byte CAS; actual codec characterization exposes unknown-field receipt loss. Runtime encoding/proof remains M07–M13.
- [x] M02 — Select B02 candidate gate/publication order and conditional no-cycle argument in contract 11.2. Actual managed entry coverage, lock/race behavior and cost remain unproved under M09/M11/M12.
- [x] M03 — Select B03: recorded-command reconciliation only, no automatic resume; exact reserved/no-receipt/start proof can finalize rejection, but unreserved intent remains pending without a new abort protocol.
- [x] M04 — Select B04: require receipt + preserved non-target state; unexplained drift stays unresolved, with no merge/rebase or fabricated checkpoint update.
- [x] M05 — Assign B05 native route owners and explicit managed-v1 support table in contract 11.4. General writers/app-host/certification are unsupported, not integrated passes.
- [x] M06 — Chief accepts the explicit managed-root scope/API candidate and authorizes API-red + isolated implementation with “Authorized. Proceed thoroughly.” No app/production/publication or independent-review pass inferred.
- [x] M07 — Capture actual initial XCTest API-red: incumbent graph compiles, added XCTest fails at intended missing coordinator/fixture types ([checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md)). Selected-read [factory red](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) and [export/backup read-route red](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md) are also captured. Export red diagnoses `authoredExportPreview` and `backupDiagnostic`; chained downstream missing members were not independently diagnosed.
- [ ] M08 — PARTIAL: synchronous owned-fixture namespace deletion implemented with canonical descriptors and same-CAS receipts on both backends; full frozen surface/bounds/acceptance closure remains open ([evidence](../evidence/operator-engine-foundations/native-mutation-vertical-slice-verification.json)).
- [ ] M09 — PARTIAL: unmanaged codecs/stores reject managed envelopes; gated reads/association diagnostics/selected pages pass. [Selected-read final publication](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) checks exact authority/source/request under a retained gate. [Scoped export previews/count-only backup diagnostics](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md) now exercise MC18 preview and MC19 non-grant/legacy-rejection subsets. Full MC16/MC18/MC19, derived delivery, eligible backup/certification and app surface closure remain open; unsupported routes are not integration passes.
- [ ] M10 — PARTIAL: receipt/readback commit/rejection, pending-unreserved, no blind resume, foreign-drift preservation and read-only historical acknowledgment against recognized native heads pass. Complete typed unknown/unavailable/lifecycle delivery remains open.
- [ ] M11 — PARTIAL: [all 28 MC obligations have an explicit current subset/gap map](../evidence/operator-engine-foundations/native-s1-mc-coverage-delta.json). Current fixtures do not close the whole matrix. Execute the remaining applicable obligations on both backends with independent completion, interruption/reopen, conflict and failure accounting; unsupported routes are not passes.
- [ ] M12 — PARTIAL: [current S1 evidence](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) detects physical denial publication delayed until after real cleanup, on bundle and SQLite. Alongside current S2/S4/S5/S6, four S3 and five E variants, all six named S groups now have compiling intended-failure evidence: fourteen variants, not fourteen groups or full coordinator acceptance. Five additional compiler refusals preserve non-grant/Codable boundaries. Retain historical thirteen-variant [export evidence](../evidence/operator-engine-foundations/native-export-backup-verification.json), earlier checkpoints and the E5 correction; do not backdate S1.
- [ ] M13 — PARTIAL: current native mutation 49 × 10 = 490 executions / 940 explicit backend completions, zero failures/skips. Fresh authored 95 + identity 3 + authority 27 + backup 15 + retention 16, selected scheduler controls, ten existing SIGKILL/reopen cases and 24 explicitly selected Node source tests pass ([S1 verification](../evidence/operator-engine-foundations/native-s1-verification.json)). Matching full native/app build, hosted CI/source parity and broader host regression closure remain pending; local source checks are not hosted CI.
- [ ] M14 — PARTIAL: [S1 checkpoint](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) records scoped self-review, provenance/preservation and the current 28-row coverage delta. Independent implementation review and execution of the remaining MC/typed-unknown/lifecycle obligations remain open. Preserve the original 38-case specification, historical results and failed harness attempts.
- [ ] M15 — Obtain publication approval, commit only task-owned files, observe PR and post-merge hosted CI on exact heads; do not blanket-stage the original checkout.
- [x] M16 — Characterize unchanged authored/observation codecs: four checks confirm receipt-field loss and unsupported-schema rejection ([codec review evidence](../evidence/operator-engine-foundations/mutation-contract-codec-review.json)). Not API-red, MC/S execution or full regression evidence.

## 4. P0 — remaining baseline and contract closure

**Depends on:** accepted product scope and matching build. **Owner:** native + verification.

- [ ] B01 — Reconcile current source/evidence chronology into a current conformance review; keep older reports labeled historical.
- [ ] B02 — Freeze v1 native IDs/qualified aliases, wire UInt64 encoding, exact content/disposition rules, DTO/result schema and limits before bridge integration.
- [ ] B03 — Define isolated matching test app/profile and resource identity without installing over/restarting the active app.
- [ ] B04 — Prepare six coding/design fixture profiles: ordinary evidence; no run; correction; reused producer IDs; missing/changed support; well-cited wrong comparison.
- [ ] B05 — Independently adjudicate expected purpose/enforcement/last-result/next-decision answers and support judgments; proposed views cannot define their own gold.
- [ ] B06 — Freeze plain Context + one manual note baseline, source/app/flag identity and conditions.
- [ ] B07 — Measure baseline and freeze C12 responsiveness/memory/queue/recovery budgets before new-path evaluation; do not invent thresholds after results.
- [ ] B08 — Review the complete command matrix, fixture isolation and explicit skipped/unsupported coverage; 72 existing native skips are not passing feature evidence.
- [ ] B09 — Assign bounded module/file ownership and escalation/handoff rules; do not claim subagents were spawned.

## 5. P1A — identity, revisions and current support (PARTIAL)

**Owner:** native foundation; integrated exits require later native host/app wiring.

- [ ] I01 — Prove native project registry identity and source namespace restoration through actual app host ingress; explicit project selection, no cwd/title fallback.
- [ ] I02 — Preserve namespace before live observation merging; adapter/project/association-qualified keys survive round-trip and restart.
- [ ] I03 — Keep legacy collisions/ambiguous already-mixed histories unavailable; no relabeling/import becoming fresh scope.
- [ ] I04 — Prove foreign projects/adapters and reused raw work/run/event IDs cannot cross-bind through integrated selection/admission.
- [ ] I05 — Prove exact revision/disposition/supersession/correction cycle rules across native editors and projections, not only reducers.
- [ ] I06 — Prove independent window selection, pinned work/bookmarks, persisted selection and source restoration through live lifecycle.
- [ ] I07 — Prove support availability can change without changing saved authorship/review; no replacement source by title/directory.
- [ ] I08 — Close integrated T04–T07/pure T03/T10/T14 obligations and submit G-IDENTITY evidence for review.

## 6. P1B — storage, hosting, retention and recovery (PARTIAL)

**Owner:** native foundation + verification. Coordinator M01–M15 is first, not a substitute for this list.

- [ ] S01 — Finalize production indexed/projection schema and SQLite transaction/journal/synchronous/backup choices from comparative evidence; do not promote whole-BLOB prototype as finished schema.
- [ ] S02 — Prove real durable root failure is read-only/error, never temporary-root Saved success; no production-store access in fixtures.
- [ ] S03 — Connect one app-wide writer/host with native-owned registration/admission and bounded windows/command/read lanes; no per-window competing writers.
- [ ] S04 — Supply caller-owned editor bodies/recovery and lifecycle/pressure handling while preserving original binding and newer drafts.
- [ ] S05 — Prove actual save reservation/outcome beats late close/cancel/expiry, including lost acknowledgment and exact reconciliation.
- [ ] S06 — Review schema/version compatibility and malformed/unknown/oversized checkpoint behavior; never overwrite unknown data.
- [ ] S07 — Prove final-backend faults: disk-full, permissions, interrupted publication, corruption, missing payload, repeated IDs and independent conflicts.
- [ ] S08 — Implement/review authored withdrawal/deletion and invalidation of derived packs/current retrieval; namespace deletion does not delete authored copies.
- [ ] S09 — Review explicit export preview, content disclosure, native destination selection and non-admitting import/rebuild.
- [ ] S10 — Revalidate ordered pair capture, current closure, receipts/tombstones and file/root rebinding on final schema.
- [ ] S11 — Review content-free diagnostics; protect raw notes/prompts/event bodies/secret locators from logging.
- [ ] S12 — Measure sustained/global memory and queue/fairness behavior; cleared references and prototype counters do not prove RSS recovery.
- [ ] S13 — Close integrated T12–T15 and applicable T05–T07; submit G-STORAGE/G-RETENTION proof. Logical deletion is not power-loss or secure-erasure certification.

### Separately gated production recovery dependencies

These are visible obligations, not production implementation approval or permission to choose defaults.

- [ ] K01 — Select independent authority/provider failure domains and authenticate fresh heads; local metadata plus fixture witness is not independent survival proof.
- [ ] K02 — Select key/identity recovery, provider failure/outage/rollback handling and loss-of-local-authority procedure.
- [ ] K03 — Review metadata disclosure/consent and secret storage before any enrollment or transmission.
- [ ] K04 — Review actual certified-pair body/schema/closure validation and exact current-head enrollment; hashes/fixture descriptors do not authenticate portable lineage.
- [ ] K05 — Select backup cadence, queue/coalescing/backpressure, age/quota/catalog policy and retention values; no silent production defaults.
- [ ] K06 — Review expiration/cleanup/tombstone/receipt compaction without resurrecting denials or erasing needed reconciliation evidence.
- [ ] K07 — Prove current authority survives relevant local loss and cannot be reconstructed from a stale backup or old signature.
- [ ] K08 — Specify atomic restore reservation/activation, revalidation at action boundary, cancellation/outcome and conflict handling; a preflight diagnostic is not a lease.
- [ ] K09 — Separately authorize any provider enrollment/connection/transmission or activation executor, then test owned fixtures before production.
- [ ] K10 — Update 38-case coverage with actual evidence; retain modeled/partial/deferred distinctions and authentication/physical-erasure limits.

## 7. P2 — shared projection, bridge and Context navigation (GATED)

**Depends on:** reviewed identity/storage/retention seams and approved P2 entry. **Owners:** native integration + Sidebar.

- [ ] P201 — Build one shared selected-work projection joining authored truth and qualified observations; never synthesize runs/passes/timestamps.
- [ ] P202 — Freeze readonly versioned DTOs/discriminated state for scope, authorship/review, outcome, attribution, freshness, availability and limitations; no new `any`.
- [ ] P203 — Integrate narrow delegates through coordinator/window/root/rail; prove no retain/dependency cycles or view-owned persistence.
- [ ] P204 — Validate expected WKWebView, app-owned document/main frame and navigation, not scheme-only or caller project labels.
- [ ] P205 — Allowlist message/schema/fields, UTF-8 byte/precision/size/version/cursor checks and exact native scope/generation/head lookup before effects.
- [ ] P206 — Permit only native selection/navigation/editor/confirmation requests; no arbitrary bodies, shell commands, scripts, plugins or executable locators.
- [ ] P207 — Resolve exact work/run/evidence in Context; changed/missing source remains unavailable with no substitute.
- [ ] P208 — Bound pages/excerpts and cursor lifetimes; reject obsolete results, coalesce UI invalidations without dropping durable observations/receipts.
- [ ] P209 — Keep I/O/hash/persistence/projection work off main; wire close/pressure/cancellation without false save results.
- [ ] P210 — Keep prerequisite/default-off behavior explicit; absent/unsupported/unknown projections fail safely without changing Context flags.
- [ ] P211 — Run T01/T03/T09/T11/T16/T17 plus origin/frame/navigation/bypass controls; submit G-BRIDGE evidence before the new message family is enabled.

## 8. P3 — Operator advisory authoring loop (GATED)

**Depends on:** P2 exit and native editor integration approval. **Owners:** native editors + Sidebar.

- [ ] P301 — Present selected purpose, advisory intent, exact review, retained next decision and limits—not session fleet or memory feed.
- [ ] P302 — Implement local draft/Save draft/Save intent/current review/history; revision/disposition/receipt publish together.
- [ ] P303 — Bind editor to original project/work/generation/version; dirty selection/close offers Save/Discard/Stay.
- [ ] P304 — Handle stale head/version/conflicts explicitly; no silent retarget, lost update or timestamp-based last-writer-wins.
- [ ] P305 — Implement explicit continuity retention, correction, resolution, withdrawal and next-decision selection; suggestions/imports remain drafts.
- [ ] P306 — Show Saved locally, Advisory, missing support and no observed run separately; acceptance cannot dispatch legacy/terminal/tool actions.
- [ ] P307 — Prove begin→save→restart→resume→correct→inspect history with absent/changed evidence.
- [ ] P308 — Test zero-dispatch spies, native conflicts, keyboard/error focus/labels and T02/T05–T07/T15/T17; review the vertical slice before P4.

## 9. P4 — Engine inspection and optional comparison (GATED)

**Depends on:** P3 exit; no execution-control expansion. **Owners:** native comparison editor + Sidebar.

- [ ] P401 — Render only supported native inspection operations; capability flags never enable Run/Retry/Cancel/Send/Publish.
- [ ] P402 — Preserve reported outcome, attribution, freshness, disconnected/unknown/no-run and evidence availability independently.
- [ ] P403 — Navigate exact evidence in Context; focus only native-resolved associated sessions, with closed/unresolved unavailable.
- [ ] P404 — Implement native comparison draft/reviewed save with exact baseline/variant/question/conditions/support/interpretation/limitations.
- [ ] P405 — Bind accepted comparison disposition to exact revision; wrong task/conditions remain inconclusive/not_comparable despite valid citations.
- [ ] P406 — Retain conclusion opens a prefilled continuity editor; only separate explicit Retain admits it.
- [ ] P407 — Display Engine while preserving v1 `create` wire/preferences, menus/tooltips/accessibility and legacy client/feature-off behavior.
- [ ] P408 — Prove compare→inspect→retain/correct loop, changed-source/revision warnings, T08–T10/T16/T17 and source/generated/runtime parity; submit G-COMPAT.

## 10. P5 — C12, regression, comprehension and rollout (GATED)

**Owners:** verification, native integration and independently adjudicated evaluation. Approval for human trials/migration/enablement remains separate.

- [ ] V01 — Prepare deterministic C12 fixtures: at least 12 active sessions, three projects, two windows, many sessions per work and unrelated work sharing a directory.
- [ ] V02 — Include observed fixture runs and ordinary uninstrumented shells; synthetic/public-safe sources only.
- [ ] V03 — Reuse producer/work/run IDs across scopes; inject late/out-of-order/duplicate observations, disconnects, closed sessions and cwd changes.
- [ ] V04 — Exercise rapid select/pin and pending hashes/projections; zero wrong-scope associations or stale cross-work publication.
- [ ] V05 — Exercise conflicting edits/corrections, exact replays, interrupted writes/restart and unknown reconciliation; no false Saved/lost committed change.
- [ ] V06 — Measure responsiveness, correct-selection latency, warm/cold p95 lookup/save, CPU/RSS, queue depth/age, recovery, workload rate/hardware/flags against frozen baseline budgets.
- [ ] V07 — Account for unique accepted observations and explicit overflow/gaps; never call incomplete observation complete.
- [ ] V08 — Run an isolated matching real-app C12 test after separate app-run approval; simulated identifiers/independent-window fixtures are not live capacity proof.
- [ ] V09 — Keep optional 25-session exploration labeled exploratory, not supported-capacity marketing.
- [ ] V10 — Run all T01–T18 relevant integration paths on matching final binary/resources and keep skipped/blocked cases visible.
- [ ] V11 — Prove ordinary terminal, Workspace, scripts/plugins/hooks, import/evidence inspection and feature-off regression; zero new acceptance dispatch.
- [ ] V12 — Verify keyboard/VoiceOver, focus/error announcement, narrow/long content, non-color labels and main-thread responsiveness through approved interaction tests.
- [ ] V13 — Freeze baseline/new-view comparison and independent six-profile gold; measure purpose/enforcement/last-result/next-decision comprehension.
- [ ] V14 — Obtain separate Chief-only human-trial approval; measure accuracy, lookup/resumption/correction effort and active attention, not only speed or trust.
- [ ] V15 — Treat false enforcement/unsupported-verification beliefs as failures; 60-second orientation is provisional, not population productivity proof.
- [ ] V16 — Cut fields/review/path complexity if burden grows without accuracy improvement; review any spec amendment rather than silently lowering criteria.
- [ ] V17 — Review all six gate evidence packages and per-requirement closure; no gate passes through unit-test totals alone.
- [ ] V18 — Prepare explicit release/readiness limits, default-off trial instructions and rollback that preserves records/observations.
- [ ] V19 — Separately approve enablement and any migration; backup/dry-run/interruption proof first, no older-schema overwrite or destructive “disable”.
- [ ] V20 — Verify rollback/feature-off against final matching resources and content-free diagnostics; no external telemetry by default.

## 11. All six release gates — NONE CLOSED

| Gate | Current state | Evidence required for closure / dependency |
|---|---|---|
| G-IDENTITY | [ ] PARTIAL native only | I01–I08; real registry/ingress/selection correlation and ambiguous-source handling |
| G-STORAGE | [ ] PARTIAL prototypes only | S01–S07/S10/S13; final schema/config, receipt/durability/fault/rebuild and root behavior |
| G-BRIDGE | [ ] PENDING | P201–P211; actual view/frame/document/navigation/type/scope rejection |
| G-RETENTION | [ ] PARTIAL deletion/model only | M01–M15/S08–S11/relevant K tasks; integrated payload/pack/backup/export/privacy/replay proof |
| G-COMPAT | [ ] PENDING integrated behavior | P407/P408/V10–V12/V20; `create`, feature-off, loaded resources and ordinary terminal |
| G-UX | [ ] PENDING | B04–B07/V13–V16; independent gold, approved comparison, error/burden evidence |

## 12. Requirement closure checklist — all R01–R48

The rows below retain the historical conformance ledger's exact requirement text, phase mapping and partial/pending status. They are **unchecked integrated closure obligations**, not a new declaration that partial_native is current production proof. Append source/command/result/artifact and review date to the canonical evidence when closing a row. Every requirement must keep its specification T mapping; no row is fully passed by this document.

| Closure | Requirement / exact specification obligation | Phase / native owner lane | Required tests | Historical status |
|---|---|---|---|---|
| [ ] R01 | One selected logical work MUST be shared by all three surfaces within a window; independent windows may select different work. | P2, P5; see canonical modules | T01 | partial_native |
| [ ] R02 | Intent acceptance MUST NOT create external execution authority or trigger legacy script/plugin/terminal actions. | P1B, P3; see canonical modules | T02 | pending |
| [ ] R03 | Execution state, observation freshness, evidence availability, attribution, and human disposition MUST remain independently represented. | P2, P4; see canonical modules | T03 | pending |
| [ ] R04 | Missing observations, measurements, support, or capabilities MUST remain explicit; never synthesize them from prose, elapsed time, cwd, or clean Git state. | P2, P4; see canonical modules | T03 | pending |
| [ ] R05 | Authored records MUST be project-scoped; raw producer IDs, titles, paths, model names, and timestamps MUST NOT be authoritative merge keys. | P1A; see canonical modules | T04 | partial_native |
| [ ] R06 | Saved revisions and human dispositions MUST bind exact content and preserve correction history, subject to explicit privacy deletion. | P1A, P3; see canonical modules | T05 | partial_native |
| [ ] R07 | Ordinary terminal/session use MUST remain available without creating a mandate, comparison, or continuity entry. | P2, P5; see canonical modules | T01 | pending |
| [ ] R08 | Operator MUST prioritize intent and human decision, not session identity or a memory feed. | P1A, P3; see canonical modules | T05 | partial_native |
| [ ] R09 | Mandate editing MUST distinguish local draft, saved draft, accepted intent, and historical review; every visible mandate remains advisory. | P1A, P3; see canonical modules | T05 | partial_native |
| [ ] R10 | Save intent MUST publish its revision/disposition/receipt together, or not acknowledge success. | P1B, P3; see canonical modules | T02 | pending |
| [ ] R11 | Review MUST bind the exact current revision; edited content requires a new review rather than inherited acceptance. | P1A, P3; see canonical modules | T05 | partial_native |
| [ ] R12 | Continuity MUST require explicit native authorship/retention; imported or suggested text is never admitted automatically. | P1A, P1B, P3; see canonical modules | T06 | partial_native |
| [ ] R13 | Corrections MUST preserve lineage, replace active retrieval correctly, and prevent cycles/cross-work supersession. | P1A, P1B, P3; see canonical modules | T06 | partial_native |
| [ ] R14 | Next-decision selection and dirty-editor handling MUST be explicit and must not silently discard or retarget content. | P1A, P1B, P3; see canonical modules | T07 | partial_native |
| [ ] R15 | Engine MUST display only native-supported operations; no future controls advertised as working or inferred from observation flags. | P4; see canonical modules | T08 | pending |
| [ ] R16 | Run summaries MUST preserve outcome, attribution, and freshness separately; unknown/disconnected is not failure/cancellation. | P2, P4; see canonical modules | T03 | pending |
| [ ] R17 | Engine MUST direct detailed evidence inspection to Context, not duplicate a results surface. | P2, P4; see canonical modules | T09 | pending |
| [ ] R18 | Comparisons MUST preserve baseline, variant, conditions, exact support, and authored limitations; reference integrity is not comparability. | P1A, P4; see canonical modules | T10 | partial_native |
| [ ] R19 | Comparison conclusion MUST not imply scientific identification, automated measurement, or automatic continuity admission. | P1A, P4; see canonical modules | T10 | partial_native |
| [ ] R20 | Native canonical identity and project membership MUST be checked before any authored read/write or observation association. | P1A; see canonical modules | T04 | partial_native |
| [ ] R21 | Producer aliases MUST be qualified by native association and project; collisions/ambiguous legacy histories MUST not become automatic joins. | P1A; see canonical modules | T04 | partial_native |
| [ ] R22 | Revision references MUST identify the exact record and saved revision; server/native-owned fields cannot be supplied as authority by the caller. | P1A, P3; see canonical modules | T05 | partial_native |
| [ ] R23 | Work/source selection MUST survive restart according to explicit persisted identity rules; missing project identity MUST fail closed for authorship rather than fall back to cwd. | P1A; see canonical modules | T04 | partial_native |
| [ ] R24 | Multi-window reads, editor saves, and asynchronous projections MUST respect selection generations and conflict detection. | P1A, P1B, P3; see canonical modules | T07 | partial_native |
| [ ] R25 | Manually authored metadata MUST not create synthetic run observations, evaluation passes, or observation timestamps. | P2, P4; see canonical modules | T03 | pending |
| [ ] R26 | Writes MUST use optimistic concurrency on the expected per-work version and exact target head; no timestamp-based last-writer-wins. | P1A, P1B, P3; see canonical modules | T07 | partial_native |
| [ ] R27 | Frozen bytes, revision identities, and applicable dispositions MUST remain consistent across restart/export/rebuild. | P1B; see canonical modules | T14 | partial_native |
| [ ] R28 | Correcting/withdrawing/deleting continuity MUST invalidate active projections and derived context packs; historical use must be explicitly requested/labeled. | P1A, P1B, P3; see canonical modules | T06 | partial_native |
| [ ] R29 | Support changes MUST be displayed independently of saved authorship/review state; no changed source is silently substituted or treated as current support. | P2, P4; see canonical modules | T09 | pending |
| [ ] R30 | New intents MUST originate from the verified app-owned document/main-frame boundary; remote Web content cannot access this authoring route. | P2; see canonical modules | T11 | pending |
| [ ] R31 | Transport/schema/command/payload fields MUST be allowlisted and size-bounded, with runtime narrowing; no new TypeScript `any` escape. | P2; see canonical modules | T11 | pending |
| [ ] R32 | Native scope/selection/head validation MUST precede effects; arbitrary locators, stale editor contexts, or foreign IDs cannot choose a write destination. | P2; see canonical modules | T11 | partial_native |
| [ ] R33 | Authoring results MUST distinguish durable success, rejection with no commit, and unknown commit status; no optimistic Saved acknowledgment. | P1B; see canonical modules | T12 | partial_native |
| [ ] R34 | Duplicate internal requests MUST be idempotent for the same exact scope/content; reused IDs with different content MUST be rejected. | P1B; see canonical modules | T12 | partial_native |
| [ ] R35 | A new authored revision, affected head/disposition/supersession links, workVersion, and request receipt MUST become visible as one committed authored change. | P1B; see canonical modules | T13 | partial_native |
| [ ] R36 | Success MUST be acknowledged only after the chosen backend's documented durability boundary; failed/unknown writes cannot publish phantom cache success. | P1B; see canonical modules | T13 | partial_native |
| [ ] R37 | Recovery MUST reconcile incomplete publication, duplicate requests, corruption, missing payloads, and concurrent revision conflicts without silently returning an empty successful history. | P1B; see canonical modules | T13 | partial_native |
| [ ] R38 | Versioned export/import validation and rebuild MUST preserve identities, exact revision bytes, dispositions, and corrections, while keeping imported material non-authoritative until explicitly admitted/associated. | P1B; see canonical modules | T14 | partial_native |
| [ ] R39 | Default capture MUST exclude raw transcripts, prompts, credentials, full source copies, and external content telemetry; explicitly selected references/content are reviewed by the user. | P1B, P2, P3; see canonical modules | T15 | partial_native |
| [ ] R40 | Reads/retrieval/exports MUST obey project scope and retention state; no default cross-project context pack or home-directory crawl. | P1B, P2, P3; see canonical modules | T15 | partial_native |
| [ ] R41 | Deleting authored payload MUST remove its active/derived retrieval copies and prevent old requests or stale context packs from resurrecting it; external originals are not implicitly deleted. | P1B, P2, P3; see canonical modules | T15 | partial_native |
| [ ] R42 | Export MUST be explicit, preview scope/sensitive content, use a native destination picker, and preserve lineage without pretending imported authorship is a current local grant. | P1B, P2, P3; see canonical modules | T15 | partial_native |
| [ ] R43 | Visible Engine naming MUST preserve the Slice 1 legacy `create` facet wire/persisted value; `engine` is not silently accepted as a second canonical value in v1. | P2, P5; see canonical modules | T16 | pending |
| [ ] R44 | Work-loop enablement MUST be gated and must not silently enable/alter existing Context flags, script actions, plugins, or terminal behavior. | P2, P5; see canonical modules | T16 | pending |
| [ ] R45 | Disabling/rolling back the new feature MUST restore legacy navigation without deleting authored records or corrupting existing observations. | P2, P5; see canonical modules | T16 | pending |
| [ ] R46 | Interactive controls MUST support keyboard navigation, focus return, meaningful accessibility roles/labels, and non-color state distinctions; native dialogs announce errors/conflicts. | P2, P3, P4, P5; see canonical modules | T17 | pending |
| [ ] R47 | Source I/O, hashing, persistence, and large projection assembly MUST not block the main thread; requests/results must be bounded, cancelable where appropriate, and generation-checked. | P2, P3, P4, P5; see canonical modules | T17 | pending |
| [ ] R48 | Release acceptance MUST include correct comprehension and burden evaluation against the plain-note baseline, not only implementation presence or screenshot polish. | P5; see canonical modules | T18 | pending |

## 13. Test-group evidence checklist — all T01–T18

These rows copy the specification's acceptance matrix, not a claim that named test groups were run. Native suite totals do not replace each integration/evaluation obligation. MC01–MC28 and S1–S6 are additional coordinator cases under M11/M12, not renumbered T tests.

| Closure / test group | Requirements | Required evidence |
|---|---|---|
| [ ] T01 — Shared selection and ordinary terminal | R01, R07 | Three surfaces agree per window; ordinary shell works with no authored records |
| [ ] T02 — Acceptance is not dispatch | R02, R10 | Save/accept records invokes zero terminal/script/plugin/tool actions; one durable authoring receipt |
| [ ] T03 — Orthogonal observation states | R03, R04, R16, R25 | Producer claim, disconnected run, no run, and attributed-only evaluation remain distinguishable |
| [ ] T04 — Project/ID isolation | R05, R20, R21, R23 | Stable native project/work IDs; duplicate external IDs across projects/adapters cannot cross-bind |
| [ ] T05 — Operator authoring/review | R06, R08, R09, R11, R22 | Saved draft/intent distinction, exact review binding, old acceptance becomes historical after edit |
| [ ] T06 — Explicit continuity admission | R12, R13, R28 | Suggestions not retained; correction/resolution lineage, cycle rejection, active/historical retrieval |
| [ ] T07 — Dirty editors and window conflicts | R14, R24, R26 | Save/Discard/Stay; stale context/version conflict; no retarget/lost update |
| [ ] T08 — Supported operations only | R15 | Observation capability flags cannot enable Run/Retry/Cancel or generic method dispatch |
| [ ] T09 — Context evidence navigation | R17, R29 | Exact selected work/run/evidence retained; missing/changed source is not replaced |
| [ ] T10 — Comparison adequacy and admission | R18, R19 | Well-cited wrong task marked not comparable; exact revision-bound comparison disposition; qualitative authorship; Retain opens editor without auto-admission |
| [ ] T11 — Bridge validation | R30, R31, R32 | Wrong view/frame/navigation/schema, unknown fields/actions, UTF-8 boundary/size and version-precision cases, invalid cursors, foreign IDs rejected before effects |
| [ ] T12 — Acknowledgment/idempotency | R33, R34 | Duplicate exact request one effect; changed-body reuse rejects; unknown status reconciles rather than blind retry |
| [ ] T13 — Authored storage faults | R35, R36, R37 | Same fault suite across candidates; no partial/phantom commits; recovery agrees with receipt/head |
| [ ] T14 — Exact revision export/rebuild | R27, R38 | Frozen byte digests, review and correction lineage, unknown schema handling; imports not current grants |
| [ ] T15 — Scope/privacy/deletion | R39, R40, R41, R42 | No default transcript/content capture; explicit export; deleted payload/derived packs do not resurrect |
| [ ] T16 — Naming/feature compatibility | R43, R44, R45 | `create` persists; Engine visible only in enabled path; legacy actions and observations remain unaffected |
| [ ] T17 — Accessibility/responsiveness | R46, R47 | Keyboard/VoiceOver/error focus; non-color labels; no main-thread file/hash/write work; obsolete results discarded |
| [ ] T18 — Human comprehension/burden | R48 | Frozen comparison protocol, four orientation answers, correction/error detection, attention and repair cost |

## 14. Infrastructure upkeep and publication discipline

- [ ] O01 — Decide branch-protection/account-plan policy with the maintainer; do not change repository visibility or billing to bypass the restriction. Use explicit reviewed acceptance meanwhile.
- [ ] O02 — Update actions targeting deprecated Node 20 to reviewed supported action versions; observe a real PR/main run rather than treating warning removal as proof.
- [ ] O03 — Review Ubuntu runner migration/pinning and arm64 runner capacity notices; preserve architecture/dependency-stamp validation and explicit queue/failure status.
- [ ] O04 — Preserve raw logs/result bundles before short hosted-artifact retention expires when needed for an accepted evidence package.
- [ ] O05 — Verify exact published head, merge tree and post-merge checks for every implementation increment; empty checks are not passing CI.
- [ ] O06 — Keep local dirty branch/index/unrelated files protected; no reset/pull/switch/blanket add to synchronize remote main.
- [ ] O07 — Maintain current task docs/conformance links without silently rewriting historical checkpoint claims; journal/architecture snapshot updates are separate authoring tasks.

## 15. Intentionally excluded / future specification only

- [ ] X01 — Any actual terminal/tool/provider execution, bounded execution grants or Run/Retry/Cancel controls requires a separate executor/actor/grant/receipt specification and authorization. It is not an advisory Operator TODO to implement now.
- [ ] X02 — Scientific compilation/experiments require separate semantic adequacy/applicability/assumption evidence and experiment authorization.
- [ ] X03 — Expanded categorized memory requires separate admission/retrieval/temporal/privacy evaluation; do not merge context, memory, delegation and planning into generic agent state.
- [ ] X04 — Unrelated terminal rendering, app redesign, model acquisition and external package copying remain outside this workstream.

## 16. Immediate handoff

**Next bounded action:** MC25 independent same-effect coordinator clients with explicit physical commit accounting, then MC26 different-ID repeated namespace attribution and the [remaining MC/typed-unknown/bounds delta](../evidence/operator-engine-foundations/native-s1-mc-coverage-delta.json). Use existing accepted APIs where possible; mutation lifecycle/abort/cancel extensions require a reviewed contract amendment. [S1](../decisions/AURELIAN_OPERATOR_ENGINE_NATIVE_S1_CHECKPOINT.md) is now demonstrated, with 490 current executions/940 backend completions and all six S groups represented by fourteen variants. MC16 selected-read, MC18 preview and MC19 non-grant remain subsets. Matching full native/hosted verification and independent review follow remaining coverage. M06/M07 are delivered; M08–M14 remain partial/open. Do not start P2–P5, add eligible backup/certification, enroll providers or perform live restore to shorten the TODO. Historical 200/320/460-execution evidence remains unchanged; none of these totals is complete coordinator or product acceptance.
