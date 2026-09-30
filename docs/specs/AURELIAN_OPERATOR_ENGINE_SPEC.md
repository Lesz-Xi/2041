# 2041 / Aurelian — Operator + Engine Specification

- **Version:** 0.1 — 2026-09-29
- **Status:** Detailed specification draft for review; not an implementation-completion, production-readiness, or execution-authorization claim.
- **Scope:** Slice 1: advisory work mandates, observation-linked Engine, authored continuity, and optional authored comparisons for coding/design work.
- **Task / discipline:** Analysis / Strict. Source facts, recommendations, and untested product hypotheses remain separate.
- **Authorization:** Chief requested this specification. Application implementation, migration, external execution, model acquisition, and human experiments are separate decisions.
- **Owner:** Native Aurelian host. Objective-C/Swift owns identity, validation, persistence, and consequential actions; TypeScript/JavaScript projects state and requests bounded interactions.
- **Baseline:** [Pre-spec decisions](../decisions/AURELIAN_OPERATOR_ENGINE_PRE_SPEC_DECISIONS_2026-09-29.md) D1–D7.
- **Evidence:** [SER synthesis](../research/AURELIAN_OPERATOR_ENGINE_SER_SYNTHESIS_2026-09-29.md), [architecture research](../research/AURELIAN_OPERATOR_ENGINE_ARCHITECTURE_RESEARCH_2026-09-29.md), [source index](../research/AURELIAN_OPERATOR_ENGINE_RESEARCH_SOURCES_2026-09-29.json).

## Contents

1. Purpose and product decision
2. Scope and explicit exclusions
3. Existing architecture and source boundaries
4. Vocabulary and invariants
5. Shared work selection and identity
6. Operator surface
7. Engine surface
8. Context integration
9. End-to-end workflows
10. Native record contracts
11. Revision, review, and correction semantics
12. Engine operation contracts
13. Sidebar/native protocol
14. Persistence and recovery contract
15. Evidence and source resolution
16. Privacy, retention, and export
17. UX, accessibility, and responsiveness
18. Compatibility and feature rollout
19. Failure behavior
20. Test and acceptance matrix
21. Product evaluation protocol
22. Implementation sequence and ownership
23. Unresolved proof gates
24. Decision traceability and review checklist

## 1. Purpose and product decision

**Product soul:** Aurelian lets Chief carry an intention through work, inspect what supports the result, and continue from a corrected next decision without rereading chat or surrendering authorship.

**Raw problem:** Intent, run observations, evidence, comparisons, and corrections are dispersed. A process/session list can show where something runs without explaining why it matters or what should happen next.

| Representation | Makes natural | Hides / costs | Decision |
|---|---|---|---|
| Session index — homomorphic | Locate/focus processes | Purpose and evidence relationships require reconstruction | Preserve in Workspace, not as Operator's primary object |
| Plain work note + Context — homomorphic | Cheap authorship and evidence inspection | Revision/support relationships remain manual | Evaluation baseline |
| Selected work + linked revisions — mixed | Resume purpose, trace outcomes, compare, correct | Native identity, persistence, and source-resolution work | Slice 1 target; must earn its complexity |

The human-facing projection compresses details. Native records and source references preserve the distinctions needed for inspection. This is not a universal graph or a general agent operating system.

**User-visible loop:**

```text
choose work
→ author/review intent
→ inspect actual observations, if any
→ inspect evidence in Context
→ optionally compare baseline and variant
→ retain or correct a next decision
→ resume the same work later
```

The transformation is a hypothesis: lower reconstruction and correction burden. A functioning schema or attractive UI does not prove it.

**Principal cut:** No new external execution-control surface in Slice 1.

**Principal tradeoff:** Explicit references, revisions, and authoring actions cost attention and storage complexity. Ordinary terminal use must not become dependent on this path.

## 2. Scope and explicit exclusions

### 2.1 Slice 1 includes

- One shared, native-owned selected-work identity across Operator, Engine, and Context.
- Human-authored work intent and advisory constraints, with immutable saved revisions.
- Revision-bound acceptance/rejection/deferral/withdrawal of intent.
- Existing producer-neutral run/evidence observations with honest attribution and freshness.
- Explicitly retained decisions, corrections, and open questions.
- Optional coding/design baseline-versus-variant comparisons with authored conclusions.
- Native record editors; project-scoped persistence, deletion, and explicit export.
- Compatibility with legacy Context observations and the existing sidebar bridge.
- Testable identity, revision, bridge, recovery, and comprehension requirements.

### 2.2 Slice 1 excludes

- Run/Retry/Cancel/Send/Publish/Commit commands added by this feature.
- Automatic agent assignment, general capability catalogs, fleet orchestration, or model selection.
- Enforcement of advisory filesystem/network/tool constraints over arbitrary CLIs.
- Automatic memory admission, transcript ingestion, scientific claim generation, or causal identification.
- Numerical experiment automation, scientific design checking, or model-weight adaptation.
- Sync, CRDT merges, cross-project retrieval, or external content telemetry.
- A second evidence dashboard, new permanent sidecar destination, or universal graph UI.
- Terminal parser/renderer/Rust-engine changes or a parallel application server.

Existing terminal, Plugins, workspace scripts, companion prompts, Files/Web/Design, and artifact-specific actions remain separate. Their presence does not make them governed by a mandate.

### 2.3 Requirement language

**MUST** is a target requirement for implementing this draft. It is not a claim that current code satisfies it. **SHOULD** permits a documented alternative. **Deferred** means out of Slice 1, not an unavailable control advertised in the UI.

Requirement identifiers R01–R48 connect to tests in Section 20. Contract names below are proposed semantic names; they do not claim existing classes or bridge actions.

## 3. Existing architecture and source boundaries

| Inspected seam | Existing fact | Consequence for this spec |
|---|---|---|
| `sources/Browser/Sidebar/sidebar.ts`, `.js`, `.html` | Facets are `workspace`, `operator`, `create`; Operator renders sessions; Create is empty | Visible Engine naming needs compatibility; preserve session access in Workspace |
| `sources/TerminalView/iTermWorkspaceRailView.m` | Sidebar messages enter a native dispatcher; `setFacet` accepts/persists `create` | Add a separate, validated work-loop message family; do not repurpose arbitrary legacy actions |
| `sources/ContextWorkflow/ContextWorkCoordinator.swift` | Owns selection/snapshots and observes the shared store | Integrate canonical work resolution here or through a narrow collaborator; no sidebar-owned registry |
| `ContextWorkIDs.swift` | Opaque work IDs and native UUID minting exist; source-observation IDs derive from directory | Reuse the ID type where suitable, not the assumption that every existing raw ID is host-owned |
| `ContextWorkLiveIngest.swift:38–51,75–78` | Supplied producer/work IDs accepted; project/session bound from host | Correlation is not authentication; external IDs need qualified native association |
| `ContextWorkModels.swift` | Execution, observation freshness, evidence availability, trust, and evaluation are separate | Reuse these meanings; avoid a single green status |
| `ContextRunCapabilities` | Booleans describe steps, attempts, environment, evaluation, policy, sibling grouping, heartbeat, and plan detail | These are observation capabilities, not execution permissions |
| `ContextWorkStore.swift:77–92` | Cache update precedes event-file/manifest writes; serial queue within a store | Characterize failures before extending consequential persistence; not a claim of observed corruption |
| `sources/Aurelian/iTermAurelianProjectsModel.h/.m` | Projects have persisted identifiers and paths | Prefer stable project identifier; prove restart stability, including legacy missing-ID inputs |
| `iTermRootTerminalView.m:2953–3008`; coordinator script methods | Import/reset/selection/evidence hooks coexist with script and companion hooks | New work-loop navigation reuses evidence inspection; legacy command paths remain outside mandate coverage |
| `ModernTests/ContextWork{Store,LiveIngest,Reducer}Tests.swift` | Existing native tests cover selected ingestion/reducer/store behaviors | Extend their harness; do not equate existing tests with the new proof gates |

The documented `NoSyncContextWorkRecords` flag defaults off. Source presence does not establish the running app's availability. No runtime screenshot, build, or test suite was performed for this draft.

## 4. Vocabulary and invariants

| Term | Meaning | Does not mean |
|---|---|---|
| Work | Native logical object tying purpose, references, and continuity together | cwd, process ID, or producer string |
| Mandate | Authored purpose, advisory constraints, acceptance evidence, and review expectations | Enforced sandbox or tool permission |
| Disposition | Human judgment about an exact saved revision | Proof of truth or permission to execute |
| Observation | Attributed information about a run/result | Host verification of every claim |
| Evidence reference | Locator plus identity/version information where available | Semantic support merely because a link exists |
| Authoring receipt | Durable acknowledgment of an app-owned record operation | Execution receipt or task-completion proof |
| Continuity | Explicitly retained decision, correction, or open question | Automatic authority or complete history |
| Comparison | Authored question with baseline/variant references and conditions | A controlled experiment or causal estimate by default |

- **R01:** One selected logical work MUST be shared by all three surfaces within a window; independent windows may select different work.
- **R02:** Intent acceptance MUST NOT create external execution authority or trigger legacy script/plugin/terminal actions.
- **R03:** Execution state, observation freshness, evidence availability, attribution, and human disposition MUST remain independently represented.
- **R04:** Missing observations, measurements, support, or capabilities MUST remain explicit; never synthesize them from prose, elapsed time, cwd, or clean Git state.
- **R05:** Authored records MUST be project-scoped; raw producer IDs, titles, paths, model names, and timestamps MUST NOT be authoritative merge keys.
- **R06:** Saved revisions and human dispositions MUST bind exact content and preserve correction history, subject to explicit privacy deletion.
- **R07:** Ordinary terminal/session use MUST remain available without creating a mandate, comparison, or continuity entry.

## 5. Shared work selection and identity

### 5.1 Project and work ownership

Slice 1 persistent authorship requires an explicitly selected registered project with a stable native `identifier`. Do not register a project or crawl a directory merely because cwd changed. An unregistered source remains inspectable; the authoring action offers an explicit project choice/registration or cancellation.

New authored work uses a native-minted opaque ID, preferably the existing `ContextWorkID` type with a reserved host prefix. The prefix is a routing convention, not authentication. Native membership in the authored store establishes ownership under this threat model.

A canonical `WorkHeader` holds project identity and authorship metadata. Existing `ContextWorkRecord` observation fields remain observation fields; do not set an invented `lastObservedAt` just because an intent was saved.

### 5.2 Observation associations

A qualified observation reference includes native project ID, native adapter/import association ID, source namespace, and external work/run/evidence IDs. A caller's producer label is attribution only.

A native association maps zero or more legacy observation streams to one canonical work. Existing event bytes and raw IDs are not rewritten as though the producer emitted host-owned IDs. No association is created from raw-ID equality alone. Qualification on a view is not proof that the underlying stored stream/cache is isolated: inspect its association/scope provenance, and reject authoritative linkage when mixed history cannot be separated. New stream handling must preserve namespace before merging, not attempt to repair identity only at rendering.

Association requires host-verifiable adapter context or explicit native human selection. Ambiguous, overlapping, or unknown-project associations remain unresolved. Slice 1 does not silently split or merge already conflated legacy histories; mark them ambiguous and withhold authoritative linkage.

A composite native projection joins canonical authored metadata to qualified observation streams. Context still renders evidence; the sidebar does not maintain a parallel work registry. Selecting an authored work with no streams produces an honest no-observed-run view, not a source fallback masquerading as its run.

### 5.3 Per-window behavior

- Selection and pin/follow state belong to the native window/coordinator.
- New work creation selects the work in that window only.
- A project switch must not display/write another project's authored data. A pin cannot override the project boundary silently.
- Background results carry selection generation and work identity; stale results are discarded.
- Open editors retain their original project/work binding. A selection change never silently retargets a save; offer an explicit return/reopen action.
- Shared record changes invalidate all affected projections, not other windows' selections.

- **R20:** Native canonical identity and project membership MUST be checked before any authored read/write or observation association.
- **R21:** Producer aliases MUST be qualified by native association and project; collisions/ambiguous legacy histories MUST not become automatic joins.
- **R22:** Revision references MUST identify the exact record and saved revision; server/native-owned fields cannot be supplied as authority by the caller.
- **R23:** Work/source selection MUST survive restart according to explicit persisted identity rules; missing project identity MUST fail closed for authorship rather than fall back to cwd.
- **R24:** Multi-window reads, editor saves, and asynchronous projections MUST respect selection generations and conflict detection.
- **R25:** Manually authored metadata MUST not create synthetic run observations, evaluation passes, or observation timestamps.

## 6. Operator surface

### 6.1 Primary question

**What am I trying to accomplish, what remains my decision, and what should I carry forward?**

The rail is a compact index, not a complete form. Detailed authorship opens a native sheet/popover associated with the selected work/window. No new permanent pane or settings dashboard is required.

### 6.2 Information hierarchy

1. Shared selected-work header: project, work title, current/pinned selection.
2. Intent summary: purpose, review state, persistent **Advisory** designation.
3. Next decision: latest explicitly selected active continuity item, or an honest absence.
4. Relevant support links and stale/missing warnings.
5. Secondary history/corrections, expanded only on request.

Agent/session rows remain reachable in Workspace. They are not presented as equivalent human Operators or authoritative reviewers.

### 6.3 Mandate editor

Required: purpose. Optional: in-scope work, excluded work, acceptance evidence, review expectations, and next unresolved question. Advisory exclusions are prose guidance; no fake permission checkboxes.

Actions:

- **Save intent:** Freeze a revision and an `accepted_intent` disposition atomically. Label the result locally saved/advisory.
- **Save draft:** Freeze a saved draft revision without acceptance. It is not an admitted decision.
- **Review intent:** Accept, reject, defer, or withdraw the exact current revision; reason is optional except when needed to explain a correction/conflict.
- **History:** Inspect prior revisions/dispositions and their historical support.

Unsaved editor content is local draft state. No durable draft autosave in Slice 1. Closing or changing selection prompts Save/Discard/Stay when dirty; Save is not silently chosen.

### 6.4 Continuity editor

Kinds: decision, correction, open question. Required: a nonempty authored statement. Supporting references and limitations may be empty; such a note is labeled **Authored — no supporting evidence**, not Verified.

The user explicitly retains an item. A correction identifies an exact same-work prior entry/revision and explains what changes; the old item remains historical unless deleted. Open questions may explicitly resolve a previous question without converting it into verified knowledge.

A user may designate one active entry as the **next decision**. Otherwise show “No next decision retained”; do not manufacture one from an agent summary or select one merely because it is newest. The default recent list includes only active retained entries for this work; superseded entries are in history.

- **R08:** Operator MUST prioritize intent and human decision, not session identity or a memory feed.
- **R09:** Mandate editing MUST distinguish local draft, saved draft, accepted intent, and historical review; every visible mandate remains advisory.
- **R10:** Save intent MUST publish its revision/disposition/receipt together, or not acknowledge success.
- **R11:** Review MUST bind the exact current revision; edited content requires a new review rather than inherited acceptance.
- **R12:** Continuity MUST require explicit native authorship/retention; imported or suggested text is never admitted automatically.
- **R13:** Corrections MUST preserve lineage, replace active retrieval correctly, and prevent cycles/cross-work supersession.
- **R14:** Next-decision selection and dirty-editor handling MUST be explicit and must not silently discard or retarget content.

## 7. Engine surface

### 7.1 Primary question

**What supported operation helps this work, what activity was actually observed, and what can the evidence tell us?**

Engine is neither a model picker nor a task/results dashboard.

### 7.2 Information hierarchy

1. Shared selected-work header.
2. Supported operations relevant to this work: inspect observations/evidence, open an authored comparison, focus a legitimately associated live session.
3. Observed runs: attributed outcome, observation freshness, missing details, and evidence count.
4. Optional comparison summaries, with human judgment and support status distinct.

Producer success without independent evaluation reads **Reported succeeded**, not Verified. Disconnected observation does not mean the process stopped. A reported evaluation with `attributedClaimOnly` remains a claim.

### 7.3 Starter comparison bench

The first bench is an optional native editor:

- question;
- baseline reference;
- variant reference;
- conditions/task/viewport/environment notes where relevant;
- observed differences linked to evidence;
- authored interpretation;
- limitations and result: `concluded`, `inconclusive`, or `not_comparable`.

A saved comparison draft requires a nonempty question; its baseline/variant may be incomplete. **Save comparison** requires both exact references and an authored interpretation/result; it commits the revision plus an `accepted_comparison` disposition and receipt together. Review state is derived from that disposition, never a caller-supplied `reviewed` flag. Two exact links do not prove that they compare the same task. Inspect mismatched task, revision, viewport, timing, evaluation coverage, and missing sources before adopting a conclusion.

Numerical values already present in referenced Context evidence may be displayed with attribution. Slice 1 does not compute new scores, significance, causal effects, or normalized performance. Qualitative judgment is legitimate when labeled as authored.

**Retain conclusion** opens a continuity editor prefilled with the exact comparison revision and support references. It does not silently admit the conclusion; a separate explicit native Retain action is required.

- **R15:** Engine MUST display only native-supported operations; no future controls advertised as working or inferred from observation flags.
- **R16:** Run summaries MUST preserve outcome, attribution, and freshness separately; unknown/disconnected is not failure/cancellation.
- **R17:** Engine MUST direct detailed evidence inspection to Context, not duplicate a results surface.
- **R18:** Comparisons MUST preserve baseline, variant, conditions, exact support, and authored limitations; reference integrity is not comparability.
- **R19:** Comparison conclusion MUST not imply scientific identification, automated measurement, or automatic continuity admission.

## 8. Context integration

Context remains the evidence/observation destination for this loop. Existing unrelated script/import/reset actions are preserved; this spec neither removes them nor declares them mandate-controlled.

When Engine requests an inspection, native code resolves the canonical work, qualified observation/run, and evidence reference before navigating. The Context header retains the same logical work identity as Operator/Engine. If the target is missing, show that state without switching to a different work or silently replacing the reference with similarly named evidence.

Imported/source-only work stays readable without authored records. Creating an authored work from it adds an explicit association; it does not imply observed execution or acceptance of imported claims.

A new native projection may enrich the existing Context snapshot with canonical work identity. It must not reinterpret an authored header as a producer event. Legacy observations and source views remain available when the work-loop feature is off.

## 9. End-to-end workflows

### W1 — Begin advisory work

1. Choose a registered project; create/select a native work.
2. Open the mandate editor; enter purpose and optional boundaries/evidence expectations.
3. Choose Save intent or Save draft.
4. Native validation freezes content, checks scope/version, persists, then acknowledges.
5. Operator shows Advisory plus the appropriate review state. No terminal/agent action is dispatched.

### W2 — Resume and inspect

1. Reopen the project and selected work.
2. Read intent and the explicitly retained next decision.
3. Open Engine; inspect an attributed observed run, or No observed run.
4. Open supporting evidence in Context using qualified references.
5. Return to the same work; retain/correct a decision if needed.

### W3 — Compare and continue

1. From Engine, open a comparison for this work.
2. Choose baseline/variant references in a native picker; check task/condition adequacy.
3. Save draft or save a reviewed conclusion with limitations.
4. A stale/missing source stays visible; select inconclusive/not_comparable when warranted.
5. Retain conclusion opens, but does not submit, a continuity editor.
6. Explicitly retain the statement and optionally designate it as next decision.

### W4 — Correct prior continuity

1. Select an active retained entry and open Correct.
2. Native editor binds the exact target revision and current work version.
3. Save correction; atomically publish the new entry, supersession relationship, active projection, and receipt.
4. History remains navigable; fresh context packs exclude the obsolete item as current.
5. A concurrent correction yields conflict; neither revision silently wins.

### W5 — Work without instrumentation

1. Continue ordinary terminal work.
2. Operator may retain intent; Engine says No observed run or shows historical source evidence.
3. Attach explicitly selected artifacts if useful; no filesystem crawling or run reconstruction from Git state.
4. An unsupported link can accompany an authored note with limitations; no false verified outcome appears.

## 10. Native record contracts

### 10.1 Common rules

Identifiers are opaque native-minted strings, not paths. Dates are native-recorded UTC timestamps; they are not conflict-ordering keys. A monotonic per-work `workVersion` orders authored changes: native UInt64, canonical unsigned decimal string on the wire to avoid JavaScript integer-precision loss. Invalid/overflow values reject; exhaustion cannot wrap. Work selection uses a separate per-window generation. Surface revisions use safe nonnegative integers within a generation; rotate the generation before exhausting that range.

All frozen content has a versioned schema, record ID, revision ID, and SHA-256 content digest. The native host serializes the typed content body once, stores those exact UTF-8 bytes, and hashes those bytes. Do not compare a digest of re-encoded/normalized content as though it identifies the originally reviewed bytes.

The body excludes its own digest. Its schema specifies included fields; metadata and mutable availability caches are outside the body. Reference binding uses the full record/revision/digest tuple, not a digest alone. Hashes establish byte identity, not approval authentication or semantic support.

### 10.2 Required conceptual records

| Record | Required fields | Optional / relationships | Ownership |
|---|---|---|---|
| `WorkHeader` | schema, native work ID, project ID, title, createdAt, workVersion, archive state | current mandate reference, next continuity reference, association IDs | Native authored store; one logical work |
| `RevisionRef` | record kind, record ID, revision ID, schema, content digest | none; null means absent, not latest | Native lookup-bound identity |
| `MandateRevision` | RevisionRef, work/project IDs, purpose, native authorship metadata, advisory mode | inScope[], exclusions[], acceptanceEvidence[], reviewExpectations[], unresolvedQuestion, previous revision | Immutable saved content |
| `HumanDisposition` | disposition ID, work/project IDs, exact target RevisionRef, typed decision, native timestamp, local-operator attribution | reason, supersedes disposition ID | Human judgment, not a grant |
| `ContinuityEntry` | RevisionRef, work/project IDs, kind, statement, explicit retention metadata | support refs[], limitations[], exact superseded/resolved entry, previous revision | Admitted authored context |
| `ComparisonRevision` | RevisionRef, work/project IDs, question, native authorship metadata | baseline/variant refs, conditions[], observedDifferences[], interpretation, limitations[], result | Authored content; review state derived from a separate disposition |
| `ObservationAssociation` | association ID, canonical work/project IDs, native adapter/import ID, namespace, external work ID | external run ID, native verification/association method, ambiguity status | Native correlation, not authenticated producer identity |
| `SupportRef` | native support ID, source kind, project scope, original locator identity, attribution | qualified observation IDs, source digest/scope, fragment locator, capturedAt, explicit limitations | Reference only; payload copying opt-in |
| `AuthoringReceipt` | request ID, work/project IDs, committed workVersion, affected revision refs, operation, native committedAt | deletion/withdrawal indication | Durable app-record acknowledgment |

These are linked responsibilities, not nine services. Swift types may reuse existing ID/evidence enums. TypeScript DTOs are readonly projections with discriminated states, not the durable model.

Disposition decisions are target-specific: mandate accepts `accepted_intent`, `rejected`, `deferred`, `withdrawn`; comparison accepts `accepted_comparison`, `rejected`, `deferred`, `withdrawn`. Wrong-target decision values reject. Continuity retention is its explicit admission operation/metadata, not acceptance of a mandate or comparison. `inconclusive`/`not_comparable` are comparison results and can accompany an accepted authored judgment; they are not execution/evaluation outcomes.

### 10.3 Field and payload limits — initial implementation budgets

All limits are UTF-8 byte counts, enforced natively and checked in the editor. No silent truncation.

| Value | Slice 1 limit |
|---|---|
| Work title | 512 bytes |
| Purpose, statement, question, interpretation | 8 KiB each |
| Constraint/condition/limitation item | 1 KiB each; 16 items per list |
| Support references | 32 per authored revision |
| Record revision content body | 128 KiB |
| Work-loop sidebar intent envelope | 16 KiB; no raw source/editor body allowed |
| Sidebar row/summary excerpt | 512 bytes; explicit excerpt marker, full content available in native detail |
| Work-loop projection envelope | 128 KiB; reduce pages/return cursors rather than exceed budget |
| Run/continuity index page | At most 50 items with native continuation cursor |

These are boundedness budgets, not empirically optimized UX thresholds. Export and existing producer ingestion have separate policies. A larger source is linked, not pasted into a record or bridge envelope. Projection excerpts end on valid Unicode boundaries and are visibly marked as excerpts; byte-limit handling must not corrupt text or silently truncate authored content.

### 10.4 Derived projections, not mutable truth fields

- Mandate review state is derived from the current revision and latest applicable disposition.
- Active continuity is derived from explicit retention, supersession/resolution, withdrawal, and deletion.
- Evidence availability/freshness is a separate cache with check time and method.
- Latest observed outcome retains run identity and attribution; it is not a WorkHeader completion flag.
- Archive hides work from default authoring lists but does not stop a process or delete its evidence.

## 11. Revision, review, and correction semantics

### 11.1 Mandate state transitions

| Operation | Required condition | Published result |
|---|---|---|
| Save draft | Native editor; valid scope; expected workVersion/head | New immutable draft revision; current review unreviewed |
| Save intent | Same; explicit user action | New revision + accepted_intent disposition + receipt in one commit |
| Accept/reject/defer/withdraw | Exact current RevisionRef and expected version | New immutable disposition; prior disposition historical |
| Edit after acceptance | New content saved | New current revision; old acceptance never inherited |
| Support changes | Resolver detects changed/missing source | Support warning; historical acceptance remains attributed to its exact original revision |
| Archive work | Explicit native action; valid current version | Archive metadata; no cancellation or authority change |

A saved new draft becomes the current revision and makes the previous acceptance historical. Unsaved drafts do not change the current revision. The UI must explain this before replacing an accepted intent with a saved draft.

Changing support availability does not rewrite a human disposition. It adds a support warning/review-needed signal; it does not prove the underlying statement false or silently authorize anything.

### 11.2 Continuity and comparison

Local suggestion/draft → explicit native retention → active authored entry → optional correction/resolution/withdrawal → history/deletion.

Corrections refer to exact retained entry revisions in the same work/project. No cycles, cross-project targets, or silent correction of an already superseded target. Concurrent changes require explicit review of the new current target.

Comparison saved drafts may be incomplete. A reviewed comparison requires both exact baseline/variant references, a question, an authored result/interpretation, and a current applicable `accepted_comparison` disposition. New content creates a new revision and does not inherit a prior acceptance. `not_comparable` and `inconclusive` are complete, truthful outcomes—not validation failures. A reviewed comparison remains an authored judgment, not an evaluation pass.

- **R26:** Writes MUST use optimistic concurrency on the expected per-work version and exact target head; no timestamp-based last-writer-wins.
- **R27:** Frozen bytes, revision identities, and applicable dispositions MUST remain consistent across restart/export/rebuild.
- **R28:** Correcting/withdrawing/deleting continuity MUST invalidate active projections and derived context packs; historical use must be explicitly requested/labeled.
- **R29:** Support changes MUST be displayed independently of saved authorship/review state; no changed source is silently substituted or treated as current support.

## 12. Engine operation contracts

Slice 1 operations are a small native-owned set, not a plugin-defined control catalog.

| Operation | Preconditions | Output | Side effect / failure |
|---|---|---|---|
| Inspect observed run | Qualified association resolves to selected work/project | Context navigation to exact run | Navigation only; ambiguous/missing association blocks |
| Inspect evidence | Native SupportRef resolves; source policy permits opening | Exact reference and availability view | No automatic fetch/execute; missing/changed/unreadable stays visible |
| Focus associated session | Native session link still exists and belongs to scope | Existing terminal focus | Navigation only; ended session reports unavailable |
| Compare evidence | Selected authored work; explicit native editor | Comparison draft/revision/receipt | App-owned write only; no trial execution |
| Retain comparison conclusion | Exact comparison revision resolves | Prefilled native continuity editor | No admission until explicit Retain |

Saving mandate/continuity belongs to Operator; inspection/comparison belongs to Engine; evidence detail belongs to Context. Operations are available only after their native handler and prerequisites are present. Producer flags do not enable them.

The ordinary shell and existing script actions retain their existing behavior and permissions. They are not invoked by these operations and are not counted as governed execution in product evaluation.

## 13. Sidebar/native protocol

### 13.1 Projection envelope

Keep `window.AurelianSidebar.setState(state)` and the current native handler transport. Add an optional versioned `operatorEngine` projection; absent/disabled means legacy behavior.

| Field | Contract |
|---|---|
| `schemaVersion` | `aurelian.operator-engine.surface.v1`; unsupported major version disables this surface safely |
| `surfaceGeneration` | Native opaque generation for this loaded app-owned document/window |
| `surfaceRevision` | Monotonic within generation; drop older deliveries |
| `selectionGeneration` | Native per-window generation for project/work selection |
| `selectedWork` | Null or a discriminated project/work/readiness projection |
| `operator` | Intent, applicable disposition, active next decision, limitations, supported action descriptors |
| `engine` | Qualified observations, operations, comparisons, pagination metadata |
| `storageState` | ready/loading/read_only/error; not a truth or authority badge |

Do not reuse the existing sidebar `revision` field as a durable workVersion. Do not send large logs, complete source bodies, credentials, private prompts, or arbitrary filesystem paths in this projection.

### 13.2 Work-loop sidebar intents

New family: existing `postMessage` transport with `action: "workLoop"`, versioned schema `aurelian.operator-engine.intent.v1`, native-issued surface/selection generations, request ID, allowlisted command, and narrow target identifiers.

Allowlisted commands: `selectWork`, `createWork`, `openEditor`, `inspectRun`, `inspectEvidence`, `focusSession`, `requestPage`, `requestExport`, `requestDelete`, `requestArchive`, `requestAssociation`.

`requestPage` accepts only an allowlisted index kind and a native-issued opaque cursor bound to project/work, index revision, and surface generation. An invalidated cursor returns a refresh-required result, not records from another scope. The caller cannot choose an unbounded page size.

These initiate navigation or a native editor/confirmation. Raw editor content and durable authoring mutations do not enter through arbitrary sidebar messages. Native editors create typed internal authoring commands and capture expected revision/workVersion.

An intent cannot carry a shell command, script kind, executable locator, permission grant, filesystem destination, or a general method name. Existing `pluginClick` and workspace-script routes are not reused by `workLoop`.

### 13.3 Validation sequence

1. Validate the actual WKWebView/document, main frame, permitted bundled page/navigation, transport/schema, payload size, and command allowlist.
2. Validate native-issued generation/context and resolve the native project/work membership; reject stale or foreign scope.
3. Resolve target references natively. A supplied ID is a lookup request, not authority.
4. Present the native editor/confirmation or perform permitted navigation.
5. For authoring, validate body limits, exact expected head/version, support/lineage rules, and immutable request identity.
6. Commit through the authored persistence boundary, then acknowledge and publish.

Generation values protect context/replay handling; they are not claimed to defend a compromised native host or hostile same-user process. Render source text as text, never executable HTML. Unknown commands/fields are rejected for this mutation-capable family.

- **R30:** New intents MUST originate from the verified app-owned document/main-frame boundary; remote Web content cannot access this authoring route.
- **R31:** Transport/schema/command/payload fields MUST be allowlisted and size-bounded, with runtime narrowing; no new TypeScript `any` escape.
- **R32:** Native scope/selection/head validation MUST precede effects; arbitrary locators, stale editor contexts, or foreign IDs cannot choose a write destination.
- **R33:** Authoring results MUST distinguish durable success, rejection with no commit, and unknown commit status; no optimistic Saved acknowledgment.
- **R34:** Duplicate internal requests MUST be idempotent for the same exact scope/content; reused IDs with different content MUST be rejected.

### 13.4 Typed internal authoring commands

Native editors/confirmations submit a separate internal command, not a freely addressable Web API. Common fields: command schema, native request ID, captured editor/context binding, project ID, canonical work ID (absent only for create), expected workVersion/head, allowlisted operation, and typed content. Identity, timestamps, actor attribution, digests, and receipts are assigned/verified natively.

| Operation | Typed input / precondition | Atomic authored change |
|---|---|---|
| Create work | Selected stable project; title; creation request expects absence | Native WorkHeader and receipt |
| Save mandate | Purpose/body; expected current head/version; explicit draft/intent choice | Revision/head; accepted_intent disposition only for Save intent; receipt |
| Save disposition | Exact current mandate/comparison RevisionRef; target-compatible decision | New disposition/current review projection and receipt |
| Retain/correct continuity | Statement/kind/support; expected work version; exact current target for correction | Entry/revision, explicit admission, supersession/resolution if applicable, receipt |
| Designate next decision | Exact active retained continuity reference; current version | WorkHeader selection and receipt; no inferred next action |
| Save comparison | Question/body; expected head/version; explicit draft/review choice | Revision/head; accepted_comparison only for complete reviewed save; receipt |
| Bind observation | Qualified native association; current work version; unresolved/foreign targets reject | Explicit association and receipt, never producer authentication |
| Archive/withdraw/delete | Native scope preview/confirmation; exact target/version | Declared lifecycle/privacy change and receipt under retention policy |

Draft-preserving rejection or unknown commit status follows the result contract below. Each editor operation is one explicit human action; separate records do not imply a sequence of redundant dialogs.

### 13.5 Internal result contract

| Result | Meaning | UI handling |
|---|---|---|
| `committed` | Durable AuthoringReceipt exists | Show Saved locally; publish native snapshot |
| `rejected` | Precondition/validation failed; no new commit | Keep draft; show actionable safe error |
| `unknown_commit` | Storage outcome cannot yet be established | Keep draft; query by request ID; do not create a new blind retry |

Errors include unsupported_schema, oversized, invalid_field, stale_context, wrong_project, ambiguous_association, missing_target, changed_revision, conflict, idempotency_conflict, storage_unavailable, source_unavailable, and deleted_target. Messages must not expose unrelated project content or credentials.

## 14. Persistence and recovery contract

### 14.1 Ownership and backend choice

Authored records live in app-owned Application Support, outside project source trees. Existing Context observations remain producer-neutral and compatible. New persistence must not silently promote the current observation store into an authority ledger.

SQLite is the leading candidate; versioned file bundles and extending the current store are comparison candidates. **Backend selection remains conditional on gate G-STORAGE.** A constrained prototype may use a disposable fixture store; it cannot claim durable production authorship or enable the feature for ordinary use.

### 14.2 Required guarantees

- **R35:** A new authored revision, affected head/disposition/supersession links, workVersion, and request receipt MUST become visible as one committed authored change.
- **R36:** Success MUST be acknowledged only after the chosen backend's documented durability boundary; failed/unknown writes cannot publish phantom cache success.
- **R37:** Recovery MUST reconcile incomplete publication, duplicate requests, corruption, missing payloads, and concurrent revision conflicts without silently returning an empty successful history.
- **R38:** Versioned export/import validation and rebuild MUST preserve identities, exact revision bytes, dispositions, and corrections, while keeping imported material non-authoritative until explicitly admitted/associated.

No transaction spans arbitrary external source files, the observation store, and external execution. A saved SupportRef records what was selected/checkable at that time; later missing source bytes are an availability state, not proof the authored commit failed.

Slice 1 requires export validation and a rebuild/restore harness, not a new general authored-import UI. Imported archive identities/dispositions remain provenance until a native admission/association decision; they must not overwrite a live head or become accepted current authorship automatically. A later user-facing import path needs its own identity-conflict and admission contract. Existing Context report imports remain observation/source inputs.

### 14.3 Commit/recovery procedure

1. Validate scope/body/lineage and obtain current authored state on the serialized writer boundary.
2. Look up the request's committed receipt under the same scope. Same content returns its receipt without reapplying; different content rejects.
3. Compare expected workVersion/target head; assign native revision IDs and frozen bytes.
4. Commit related authored records and receipt atomically using the selected backend; do not mutate visible caches first.
5. Acknowledge committed state; asynchronously publish refreshed per-window projections.
6. After crash/unknown status, recover from durable records and request receipt, not UI memory. Do not assume an absent response means no commit.

Canceling an editor closes local drafting. Canceling a save after commit began does not promise rollback; reconcile the request status. Source digest/availability checks performed outside this transaction carry timestamps/methods and do not imply atomic ownership of external bytes.

### 14.4 Characterization required before backend freeze

| Test condition | Required evidence |
|---|---|
| Crash before/after content and head/receipt publication | Only complete authored commits visible, or explicit recoverable incomplete state |
| Disk full, permission loss, encoding/write failure | No false Saved/cache success; draft retained |
| Duplicate same request / different-body reuse | One effect / explicit idempotency conflict |
| Concurrent saves/corrections from two windows | One commit and explicit stale/conflict result, not lost update |
| Restart after completed/unknown write | Receipt lookup and heads agree |
| Corrupt/missing payload or blob reference | Safe error/limited view; no fabricated complete history |
| Export → validate → rebuild | Exact reviewed bytes and active/historical relationships preserved |
| Privacy deletion + replay/rebuild | Deleted payload does not reappear from cache, export rebuild, or an old request |

Compare candidates under the same failure harness. If SQLite is chosen, record journal/synchronous settings, one-writer strategy, checkpoint/backup behavior, migrations, and DB/blob recovery. If bundles are chosen, document prepared/committed visibility and flush/recovery assumptions. Neither gets a blanket power-loss or exactly-once external-effects guarantee.

## 15. Evidence and source resolution

Use existing availability meanings: current, changed, missing, unreadable, redacted, unsupported. Separately record last check, check method, digest scope, and support judgment when authored.

- Existence/current availability is not semantic support or proof of byte equality.
- A `workingSetSignature` is not interchangeable with `fileBytes`; redacted payload hashes are not hashes of original source bytes.
- Exact fragments can still support the wrong task/comparison. The editor exposes source identity, revision/conditions, and limitations.
- Slice 1 may use file locations, report-field pointers, or explicit source locators. It does not invent stable scholarly quote selectors without a normalization/indexing contract.
- Resolution/hash work stays off the main thread; cancellation and selection-generation checks prevent late delivery to another work.
- Never silently follow a changed locator to a same-title file. Offer explicitly labeled rebinding that creates a new authored revision/reference.
- Opening a URL/file uses a native, scheme/path-policy-validated navigation/reveal flow. No `javascript:`, command execution, or automatic network fetch merely to retain a reference.
- Before an available source is presented as byte-matching, compare the relevant bytes/digest scope. Cached results display their checked time; unverified/changed conditions remain visible.

Support can be absent or unresolved for an authored question/decision. Such entries remain useful context but carry their actual evidence limits. Human-authored causal language is not forbidden or promoted by keyword detection; it stays an attributed assertion. The platform must not convert that wording into a causal-proof or scientific-verification badge.

## 16. Privacy, retention, and export

### 16.1 Defaults and threat model

- **R39:** Default capture MUST exclude raw transcripts, prompts, credentials, full source copies, and external content telemetry; explicitly selected references/content are reviewed by the user.
- **R40:** Reads/retrieval/exports MUST obey project scope and retention state; no default cross-project context pack or home-directory crawl.
- **R41:** Deleting authored payload MUST remove its active/derived retrieval copies and prevent old requests or stale context packs from resurrecting it; external originals are not implicitly deleted.
- **R42:** Export MUST be explicit, preview scope/sensitive content, use a native destination picker, and preserve lineage without pretending imported authorship is a current local grant.

The native host and app-owned UI are trusted for the first slice. Defend malformed/untrusted source data, stale views, accidental association, and cross-project misuse. Do not advertise resilience against hostile same-user disk writers, a compromised host, comprehensive sandbox escape, or every prompt injection. Hashes are not cryptographic approver authentication.

### 16.2 Correction, withdrawal, deletion

Correction preserves history. Withdrawal removes current use while preserving inspectable historical authorship. Deletion removes the chosen app-owned payload; references display unavailable/deleted rather than substituting content.

Deletion is an explicit native confirmation with scope preview. It invalidates affected caches/context packs and pre-deletion editor generations. Retain only permitted minimal tombstone/request metadata; where the user purges that metadata, rotate the relevant context/store generation so old clients cannot replay creates against the purged state. The backend-specific deletion/rebuild procedure is part of G-RETENTION.

Do not promise secure erasure of filesystem backups, old external exports, source originals, or SSD blocks. Exported copies are disclosed as outside the live store's deletion boundary.

### 16.3 Context packs

Slice 1 requires correct active continuity views; automatic model injection is deferred. If an explicit context export is provided, it is ephemeral and contains scoped active intent/entries, necessary exact support references, unresolved limits, and pack provenance. It excludes superseded material as current and never contains execution permission.

Archival/historical inclusion requires an explicit choice and labeling. Selecting newer timestamps alone never resolves truth conflicts.

## 17. UX, accessibility, and responsiveness

### 17.1 Layout and pacing

Keep existing material/theme and thin native/sidebar vocabulary. No new visual system is authorized by this spec.

- Rail: compact selected-work orientation plus the relevant intent/run/continuity/comparison rows.
- Native sheet/popover: detailed editing/review and conflict resolution.
- Context: detailed observations/evidence.
- History: secondary disclosure, not the primary path.
- One principal action appropriate to the current state; avoid stacked review prompts or one approval dialog per backend record.

Narrow rails truncate presentation with a full accessible label/tooltip; stored text is never truncated. Long forms scroll within the native editor and keep Save/Discard/Stay behavior available. Reduced motion remains supported; no fabricated progress or thinking display.

### 17.2 Required copy distinctions

| Situation | Preferred copy | Avoid |
|---|---|---|
| Accepted intent | Intent accepted · Advisory | Execution approved / permission granted |
| Authored save | Saved locally | Task completed / verified |
| No instrumentation | No observed run | Idle/failed inferred from absence |
| Producer success | Reported succeeded | Verified success |
| Disconnected | Observation disconnected | Run stopped |
| Unsupported source | Support unavailable/unsupported | Safe / green inferred completeness |
| Unknown commit | Save status unknown — check status | Save failed — retry blindly |
| Comparison judgment | Authored comparison · inconclusive/not comparable where relevant | Causal effect proved |
| Feature prerequisite absent | Work records unavailable; explain prerequisite | Empty data implying no work exists |

### 17.3 Accessibility/performance targets

- **R46:** Interactive controls MUST support keyboard navigation, focus return, meaningful accessibility roles/labels, and non-color state distinctions; native dialogs announce errors/conflicts.
- **R47:** Source I/O, hashing, persistence, and large projection assembly MUST not block the main thread; requests/results must be bounded, cancelable where appropriate, and generation-checked.
- **R48:** Release acceptance MUST include correct comprehension and burden evaluation against the plain-note baseline, not only implementation presence or screenshot polish.

Performance instrumentation records queue/lookup/render/save latency and errors without content. No numeric latency claim is made before measurement. Bound page sizes and cancel obsolete work rather than moving full histories into the browser or active model context.

## 18. Compatibility and feature rollout

- **R43:** Visible Engine naming MUST preserve the Slice 1 legacy `create` facet wire/persisted value; `engine` is not silently accepted as a second canonical value in v1.
- **R44:** Work-loop enablement MUST be gated and must not silently enable/alter existing Context flags, script actions, plugins, or terminal behavior.
- **R45:** Disabling/rolling back the new feature MUST restore legacy navigation without deleting authored records or corrupting existing observations.

### 18.1 Naming and protocol compatibility

When enabled, `create` displays **Engine** in HTML/JS/native labels, accessible names, and tooltips. No rename of stored preferences is needed for Slice 1. Existing legacy clients still receiving `create` remain valid. A future `engine` wire-value migration needs its own versioned compatibility decision.

Operator's new intent projection is opt-in behind the same feature. With it off, legacy operators/session behavior remains unchanged. New fields are optional; old bridges must safely ignore them, and new clients must tolerate absence with legacy rendering.

### 18.2 Feature prerequisite

Proposed internal feature name: `NoSyncOperatorEngineWorkLoop`, default off. Exact integration belongs to the implementation review. Effective enablement also requires the existing Context work-record feature and all release gates. Do not silently flip either preference.

If prerequisites fail, disable only new authoring/navigation affordances, retain ordinary terminal use and legacy source views, and explain the absence. A corrupt authored store must not become an empty, apparently successful account.

### 18.3 Data compatibility

Existing observation events remain `aurelian.workflow-event.v1`; do not insert mandate acceptance into `evaluation.recorded` or reuse policy fields as grants. Authored records have their own versioned schema and migration rules.

Legacy IDs are qualified references, not renamed producer history. Unknown authored schema versions open in a safe read-only/error state; they are not overwritten by a downlevel client.

## 19. Failure behavior

| Failure | Required user/system outcome | Forbidden shortcut |
|---|---|---|
| Wrong project or unregistered authorship scope | Reject write; offer explicit project choice | Bind by current cwd |
| Reused producer/work ID | Qualify/resolve or show ambiguous association | Raw-ID automatic join |
| Selection changes while editing | Preserve original draft; require explicit return/reopen | Save into new selection |
| Another window updates head | Keep draft; show current revision/conflict | Last-writer-wins |
| Source changed/missing | Preserve reviewed reference/history; show limits | Substitute newest same-title artifact |
| Valid links target wrong task | Permit not_comparable/inconclusive; require authored judgment | Automatic pass from citations |
| Storage unavailable/unknown write | No false acknowledgment; reconcile request ID | Mutate cache then label Saved |
| Corrected note retrieved later | Current active correction plus traceable history | Old statement silently remains current |
| Delete while background retrieval runs | Invalidate generation and reject stale publication | Deleted content reappears |
| Unknown/malicious bridge command | Reject before effects; safe diagnostic | Fall through to legacy script dispatcher |
| No observed run | Explicit absence; source-only evidence permitted | Infer success/running from activity or Git |
| Feature disabled | Legacy behavior, retained authored data | Delete data or change terminal behavior |

## 20. Test and acceptance matrix

These are planned tests, not results. Existing native tests are in `ModernTests`; the existing sidebar harness is `tests/aurelian_sidebar_rename_test.mjs`. New suites must use project-local harness patterns, temporary stores, and synthetic/public-safe fixtures—no real API keys or unsafe external effects.

| Test | Requirements | Evidence to collect |
|---|---|---|
| T01 — Shared selection and ordinary terminal | R01, R07 | Three surfaces agree per window; ordinary shell works with no authored records |
| T02 — Acceptance is not dispatch | R02, R10 | Save/accept records invokes zero terminal/script/plugin/tool actions; one durable authoring receipt |
| T03 — Orthogonal observation states | R03, R04, R16, R25 | Producer claim, disconnected run, no run, and attributed-only evaluation remain distinguishable |
| T04 — Project/ID isolation | R05, R20, R21, R23 | Stable native project/work IDs; duplicate external IDs across projects/adapters cannot cross-bind |
| T05 — Operator authoring/review | R06, R08, R09, R11, R22 | Saved draft/intent distinction, exact review binding, old acceptance becomes historical after edit |
| T06 — Explicit continuity admission | R12, R13, R28 | Suggestions not retained; correction/resolution lineage, cycle rejection, active/historical retrieval |
| T07 — Dirty editors and window conflicts | R14, R24, R26 | Save/Discard/Stay; stale context/version conflict; no retarget/lost update |
| T08 — Supported operations only | R15 | Observation capability flags cannot enable Run/Retry/Cancel or generic method dispatch |
| T09 — Context evidence navigation | R17, R29 | Exact selected work/run/evidence retained; missing/changed source is not replaced |
| T10 — Comparison adequacy and admission | R18, R19 | Well-cited wrong task marked not comparable; exact revision-bound comparison disposition; qualitative authorship; Retain opens editor without auto-admission |
| T11 — Bridge validation | R30, R31, R32 | Wrong view/frame/navigation/schema, unknown fields/actions, UTF-8 boundary/size and version-precision cases, invalid cursors, foreign IDs rejected before effects |
| T12 — Acknowledgment/idempotency | R33, R34 | Duplicate exact request one effect; changed-body reuse rejects; unknown status reconciles rather than blind retry |
| T13 — Authored storage faults | R35, R36, R37 | Same fault suite across candidates; no partial/phantom commits; recovery agrees with receipt/head |
| T14 — Exact revision export/rebuild | R27, R38 | Frozen byte digests, review and correction lineage, unknown schema handling; imports not current grants |
| T15 — Scope/privacy/deletion | R39, R40, R41, R42 | No default transcript/content capture; explicit export; deleted payload/derived packs do not resurrect |
| T16 — Naming/feature compatibility | R43, R44, R45 | `create` persists; Engine visible only in enabled path; legacy actions and observations remain unaffected |
| T17 — Accessibility/responsiveness | R46, R47 | Keyboard/VoiceOver/error focus; non-color labels; no main-thread file/hash/write work; obsolete results discarded |
| T18 — Human comprehension/burden | R48 | Frozen comparison protocol, four orientation answers, correction/error detection, attention and repair cost |

Implementation verification must run the relevant new/changed native and sidebar tests and the agreed regression suite. Do not invent a root npm workflow for this native app. Build/test commands and target configuration are recorded when implementation is authorized; a test plan is not a passing test result.

## 21. Product evaluation protocol

### 21.1 Baseline and six profiles

Baseline: current Context plus one manual work note. Freeze the actual app/source version, enabled flags, sources, and conditions. If using static fixtures, label both views as prototypes and do not claim live functionality.

Six profiles, spanning matched coding/design tasks:

1. Ordinary observed work with usable evidence.
2. No observed run; intent/source evidence only.
3. Corrected/superseded intent or continuity.
4. Reused producer/work IDs across projects.
5. Changed/missing support.
6. Exact references supporting the wrong task/comparison.

Expected answers/support judgments are prepared independently of the generated projection. Do not let the proposed detector/view define its own denominator. Fixture construction/adjudication are pending.

### 21.2 Measurements and failure rules

Ask separately: purpose; actual delegation/enforcement level; last evidenced result; next decision. Measure answer accuracy, evidence lookup, active attention, correction effort, resumption time, and erroneous control/verification beliefs.

Initial UX target: four correct orientation answers within 60 seconds. It is provisional. Any false belief that an advisory mandate enforces a CLI, or that unsupported evidence proves a result, is an acceptance failure requiring correction—not an error averaged away by faster completion elsewhere.

Counterbalance order/use matched alternate tasks to reduce recall/learning effects. Separate wall time from active human attention. A Chief-only exploratory trial supports local usability findings, not population-wide productivity or causal product benefit.

**Stop/reshape rule:** If accuracy does not improve and burden increases against the note baseline, reduce fields/review/path complexity before adding capabilities or automation. User trust ratings and approval click rates are not correctness measures.

## 22. Implementation sequence and ownership

This sequence is a proposed future plan, not permission to execute it now.

| Stage | Deliverable / owner | Exit condition |
|---|---|---|
| P0 — Contract review | This draft, resolved blocking gates / Chief + native implementation review | Identity, boundary, and semantic contracts agreed; backend characterization scoped |
| P1 — Native foundations and characterization | Qualified identity resolver, record/storage candidates, revision reducer / Swift | T04–T07, T12–T15 evidence; backend decision written before ordinary-user enablement |
| P2 — Shared read projection | Work selection, Context association, versioned DTOs / native coordinator + rail | T01, T03, T09, T11 pass; no invented observations |
| P3 — Operator slice | Native mandate/continuity editors and rail projection | T02, T05–T07 pass; intent is visibly advisory |
| P4 — Engine/comparison slice | Supported inspection operations and authored comparison editor | T08–T10 pass; no execution-control route |
| P5 — Compatibility/UX proof | Naming, flags, accessibility, regression and frozen prototype evaluation | T16–T18 evidence; failure rules addressed; no blocked proof gate hidden |

Keep services minimal: one native authoring/correlation boundary with separated typed responsibilities is sufficient initially. No source-code copy from SER/Pi packages and no parallel TypeScript application backend.

### Likely integration files — existing, not all mandatory changes

- `sources/ContextWorkflow/ContextWorkCoordinator.swift`, `ContextWorkIDs.swift`, `ContextWorkModels.swift`, `ContextSnapshot.swift`: shared native selection/projection and qualified references.
- `sources/ContextWorkflow/ContextWorkLiveIngest.swift`, `ContextWorkStore.swift`: characterize compatibility; change only if the agreed identity/persistence design requires it.
- `sources/Aurelian/iTermAurelianProjectsModel.h/.m`: stable project lookup; do not rewrite registry ownership without evidence.
- `sources/TerminalView/PseudoTerminal.m`, `iTermRootTerminalView.m`, `iTermWorkspaceRailView.h/.m`: narrow delegate/projection/editor integration.
- `sources/Browser/Sidebar/sidebar.ts`, `.js`, `.html`, `.css`: optional projection and visible naming; keep source/runtime outputs synchronized using the established generation process.
- `ModernTests/ContextWorkStoreTests.swift`, `ContextWorkLiveIngestTests.swift`, `ContextWorkReducerTests.swift`, `tests/aurelian_sidebar_rename_test.mjs`: regression foundations; add focused new suites when implementing.

New native model/store/editor files live beside relevant native modules; exact names/targets belong to implementation review. Use delegates/closures and weak ownership to avoid cycles. UI HTML/JS/CSS belongs in external template/resources, not multi-line inline host strings. Root `CLAUDE.md` was absent during inspection; resolve applicable build/contribution guidance before coding rather than assuming a different repo's commands apply.

## 23. Unresolved proof gates

| Gate | Decision settled | Proof still needed | Blocks |
|---|---|---|---|
| G-IDENTITY | Native canonical work; project-qualified alias associations | Project UUID persistence, legacy collision behavior, selection/correlation round-trip, ambiguous-source handling | Authored/observation integration |
| G-STORAGE | Atomic authored publication and durable receipts; SQLite leading candidate | Comparative failure harness, configuration, migration/backup/rebuild decision | Durable writes and ordinary-user enablement |
| G-BRIDGE | App-owned native authoring; allowlisted navigation/editor intents | WK view/frame/navigation isolation, type/size checks, stale context rejection | New message family enablement |
| G-RETENTION | Explicit scoped capture/export/delete; no default transcript/content telemetry | Payload/index/pack deletion, tombstone/epoch/replay procedure, backup/export disclosure | Production retention/deletion promise |
| G-UX | One advisory work loop; Context evidence reuse | Fixture gold, baseline, error detection, accuracy and burden comparison | Product acceptance |
| G-COMPAT | Visible Engine; v1 wire/prefs remain `create`; legacy actions separate | All labels/accessible names, feature-off behavior, source/runtime sidebar parity | Rollout |

These gates are proof obligations, not requests to reopen settled product direction. They may lead to a narrower implementation if the contract cannot be met. None is passed by this document.

### Later capability expansion — separate specification required

Actual bounded execution would require an explicitly selected executor/action surface, authenticated/attributed actor policy appropriate to its threat model, content/scope-bound grants, revocation and resume checks, idempotent/reconciled effects, and receipts with tested coverage. Observation-only and cooperative integrations remain labeled accordingly.

Scientific compilation/experiments require independent object-adequacy/semantic-support evaluation before applicability routing, declared assumptions, and domain-specific evidence. Categorized memory expansion requires separate admission/retrieval/temporal/privacy evaluation. These are not hidden Slice 1 requirements.

## 24. Decision traceability and review checklist

| Pre-spec decision | Spec sections | Requirements / tests |
|---|---|---|
| D1 — coding/design, observation-first | 1–2, 6–9, 21 | R01–R04, R07, R15–R19; T01–T03, T08–T10, T18 |
| D2 — authorship only | 4, 6, 11–13 | R02, R09–R11, R15, R30–R34; T02, T05, T08, T11–T12 |
| D3 — native identity | 3, 5, 8, 10 | R05, R20–R25; T04, T07, T09 |
| D4 — minimal linked objects | 6–7, 10–11, 16 | R06, R08–R14, R18–R19, R27–R29; T05–T10, T14–T15 |
| D5 — conditional persistence | 14, 18, 22–23 | R33–R38, R45; T12–T14, T16 |
| D6 — baseline and failure profiles | 19–21 | R48; T18 plus negative cases in T03–T15 |
| D7 — scope/trust/retention | 5, 13, 15–18 | R20–R24, R30–R32, R39–R42; T04, T07, T11, T15 |

### Review checkpoints

- [ ] First slice and exclusions remain the accepted product boundary.
- [ ] Advisory intent is unmistakable; no new-loop acceptance dispatches legacy actions.
- [ ] Canonical identity and qualified observations work across projects/windows/restart.
- [ ] Record/revision/disposition/receipt contracts have no implicit grants or semantic proof.
- [ ] Backend and durability settings selected only after characterization evidence.
- [ ] Native editor/bridge scope and stale context rejection are demonstrated.
- [ ] Correction, deletion, and export preserve necessary distinctions without content resurrection.
- [ ] Context remains the evidence destination; optional comparison does not become another dashboard.
- [ ] `create` compatibility and feature-off behavior verified.
- [ ] Human comparison measures accuracy and attention, not only machine speed or subjective trust.

**Verification of this drafting pass:** Current source windows, prior decisions/research, and existing test patterns inspected. Artifact consistency/link/traceability checks are separate from implementation tests. No app code, runtime preference, project data, canonical SER state, model, database, executor, or human trial was changed or exercised.

**Next reasonable move:** Review this draft's contract and proof-gate table; then authorize P0/P1 characterization before application implementation. Do not treat a detailed specification as a passed verification gate.
