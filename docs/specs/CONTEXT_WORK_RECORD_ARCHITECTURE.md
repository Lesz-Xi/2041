# Context Work Record Architecture

> Phase 0 output. Supersedes `GROK_CONTEXT_WORKFLOW_REARCHITECTURE.md` as the implementation contract. That file remains the handoff prompt and evidence request; this file is what Phase 1 should implement against.
>
> Status: **Phase 2 implementation in progress (approved 2026-09-05). Live seam is `iterm2.record_workflow_event`. Feature flag `NoSyncContextWorkRecords` default off.**
> Date: 2026-09-05
> Inspected revision: `7fb678d89bd1c3e84256472df9113aeaea0a9c25`
> HOEGS fixture: `2026-09-05-070050-ollama-qwen35` (checksums verified against `verification.json`)

This architecture is **producer-neutral**. HOEGS is the first structured-report adapter and the Phase 1 fixture, not the product. Everyday terminal/agent work, imported reports, and a future live producer all project into one selected work record.

---

## 1. Decision

### 1.1 Inherited representation

Context is an **artifact inventory with an admission ladder**. `PseudoTerminal` scans git status plus `.aurelian/ledger/*.md`, and `iTermWorkspaceSidecarView` (private class inside `iTermRootTerminalView.m`) renders cards whose primary question is Produced / Evaluated / Approved / Gate.

That representation makes file identity and human admission cheap. It hides work that never touches the repo, run lifecycle, sibling outcomes, and the difference between “passed a check,” “policy would block,” and “the send still happened.”

### 1.2 Lived transformation

Chief should answer, from the selected work, without reconstructing chat, cwd, and files:

1. What work is selected, and which project/session owns it?
2. Is a run actually observed, or is this only source evidence?
3. Planned, running, waiting, completed, failed, interrupted, or unknown?
4. What is the current step, if any, and what is it waiting on?
5. Which environment and inputs were actually used, if known?
6. What happened, and what evidence supports that?
7. What remains unverified, and is anything required from Chief?

### 1.3 Real object of design

A **read-only work record**: identity + optional runs + linked evidence. Not an observability product, not a control plane, not an artifact CMS, not a HOEGS console.

### 1.4 Representation

Primary object: **selected `ContextWorkRecord`**.

Runs, steps, and artifacts are supporting objects. The overview is a **lossy projection**. Normalized events and source references stay underneath. Missing causal links, percentages, and “verified” states are never synthesized.

HOEGS policy/dispatch, scenario pairing, and shadow-mode copy are **optional extensions**. They appear only when an adapter supplies them. A normal coding run must render coherently with none of those fields.

### 1.5 Product soul

> Context shows the selected work: what it is, whether a run was actually observed, what happened, what supports that, and what remains unresolved — without reconstructing the chat or treating a report, a green badge, or a clean git tree as authority.

This rejects: command buttons, node graphs, token dashboards, home-directory crawling, Safe/Contained badges, promoting agent prose to evaluation, and a HOEGS-shaped UI as the default.

### 1.6 Principal cut

**Cut from the primary path:** the universal Produced / Evaluated / Approved / Gate ladder, and any HOEGS-specific two-scenario chrome.

**Keep:** admission/revocation as artifact-detail semantics; Files / Web / Design Lab; pin-folder vs Files-follows-cwd; native chrome metrics.

**Integrate:** purpose + observed execution (when present) + outcome + evidence, because Chief currently reconstructs those links by hand.

### 1.7 Tradeoff

Reliable grouping costs more than scanning a folder. Uninstrumented CLIs show **source evidence and an honest “no observed run”**, not invented steps. Structured detail exists only when a producer or supported report supplies it. The UI must expose that limit.

---

## 2. Observed architecture (source-backed)

Observations at `7fb678d`. These are code facts, not claims about the running binary’s pixels.

### 2.1 Map

```
PseudoTerminal
  chosen Context folder (in-memory)  vs  session cwd
  git status (synchronous NSTask on caller thread = main)
  .aurelian/ledger/*.md + vnode watcher (utility queue → main, 150ms debounce)
  workspaceArtifactApprovals (in-memory, per-window, deliberately not persisted)
        │
        ▼
iTermRootTerminalView  (relay, child NSPanel host)
        │
        ▼
iTermWorkspaceSidecarView  (private, same .m as root view)
  mode 0 Context: native artifact stack + ladder + NSTextView console
  mode 1 Web:     WKWebView
  mode 2 Design:  WKWebView
```

Files live on the **left rail** and always follow session cwd. Context may pin a folder. Web/Design do not use the chosen source.

### 2.2 File/symbol evidence

| Location | Fact | Consequence |
|---|---|---|
| `iTermWorkspaceArtifact.h:5–16, 41–46` | Artifact = digest-identified thing; Gate derived; Evaluation excluded from v1; Blocked reserved with no producer | Do not overload artifacts as runs. Ready ≠ verified. |
| `iTermWorkspaceArtifact.m:20–34` | Gate: no digest/approval → Locked; mismatch → Stale; match → Ready | Preserve this for artifact detail. |
| `PseudoTerminal.m:8825–8852` | `/usr/bin/git` + `waitUntilExit` on caller thread | Do not add report watching to this path. New I/O is off-main. |
| `PseudoTerminal.m:9006–9020` | Code-change digest = SHA-256 of sorted `XY\tpath` status lines, not file bytes | Label as working-set signature. Never migrate old admits into exact-content review. |
| `PseudoTerminal.m:9040–9076` | Ledger loader: direct `*.md` under `<source>/.aurelian/ledger`; digest = file bytes | HOEGS JSON bundles never enter here. |
| `PseudoTerminal.m:298–303, 9103–9123` | Approvals in-memory; comment says durable admit on a live working tree would be false confidence | Do not persist approvals in Phase 1. |
| `PseudoTerminal.m:9242–9256` | Context source: chosen folder if Context mode, else cwd. Files always cwd. | Preserve. Pin of a **folder** is not pin of a **work record**. |
| `PseudoTerminal.m:9421–9481` | Ledger vnode watcher off-main, refresh on main after 150ms | Pattern to reuse for store→UI, not for git. |
| `PseudoTerminal.m:12462–12492` | Source picker is `NSOpenPanel` directories; stores path string; no security-scoped bookmark | App is not sandboxed (`iTerm2.entitlements` has no app-sandbox). Still revalidate paths at access. |
| `iTermRootTerminalView.m:77–80` | Context width 240 / 286 / 720, max 46% of window | Validate layouts at 240, 286, and expanded. Not web breakpoints. |
| `iTermRootTerminalView.m:1892–2088` | Sidecar view is a private class in the 12k-line root `.m`; owns Context **and** Web **and** Design | Phase 1 does **not** extract the sidecar shell. |
| `iTermRootTerminalView.m:1468–1512, 5979–6028` | Ladder is Produced/Evaluated/Approved/Gate. Context = header + cards + optional ladder/console. | Replace hierarchy behind a flag; keep ladder as artifact detail. |
| `iTermRootTerminalView.m:2936–2938` | Code-change expansion is ladder-only; git change list is Files rail | Header comment in `iTermWorkspaceArtifact.h:65–68` is stale. |
| `iTermWorkspaceChromeMetrics.h` | Shared chrome zoom 80–140% | Use for new chrome. Cards/ladder today are hard-coded 56/38 pt — new UI should use the metrics API. |
| `cc-status/Sources/cc-status/main.swift` + `SetStatusBuiltInFunction.swift` | Hook JSON → `it2 set-status` → unix API socket → `iterm2.set_status` → `VT100TabStatusUpdate` / tab subtitle | **Confirmed status reducer.** Not a run ledger. Do not overload. |
| `ClaudeCodeHookEvent.swift` | Codable hook schema at repo root | **Not in any Xcode target.** Schema-only. |
| `ChatDatabase.swift:58–63` | SQLite at Application Support `chatdb.sqlite` | Persistence convention exists. Phase 1 still prefers JSONL for inspectable fixtures. |
| `NSFileManager+iTerm.m:133–156` | Application Support is `~/Library/Application Support/<executableName>` | App-owned store goes here, never into the project. |
| `Makefile:619–620` | `make test` → `tools/run_tests.expect ModernTests` | Parser/reducer tests belong in `ModernTests/` (folder-synced). |
| Bridging header | Does **not** import `iTermWorkspaceArtifact.h` | Domain Swift must not depend on that type unless the header is added. Adapter at the ObjC boundary. |
| `iTermWorkspace.h` | Tab-group workspace with goal/next-move summaries for the **left rail** | Different object. New types use `ContextWork*` names. |

`CLAUDE.md` is still **absent**. `AGENTS.md` / `Agents.md` request it. Follow `Agents.md` + this contract; do not invent `CLAUDE.md`.

### 2.3 Assumption register (updated)

| Assumption | Class | Validation |
|---|---|---|
| Context is artifact-centric | **Fact** (code) | Running screenshots still unsettled |
| Native Context stays native | **Decision** | Cost of a web rewrite is unjustified |
| Work record reduces reconstruction | **Hypothesis** | §10 behavioral test |
| Existing agent integration supplies run lifecycle | **False** | `set_status` is tab status only |
| All tools expose progress/cancel | **Unsupported** | Treat as absent |
| HOEGS `passed` means transfer prevented | **False** | Shadow allow + delivery |
| Archive SHA-256 proves authorship | **False** | Integrity vs manifest only |
| Approvals persist across restart | **False** | In-memory by design |
| App is sandboxed | **False** | No app-sandbox entitlement |
| `acceptance.would_block_count` is a count | **False** | Boolean check-pass; use `metrics.would_block_count` |

---

## 3. Revised requirements

Legend: **MUST** / **SHOULD** / **MAY**. Departures from the handoff prompt are marked **DEPARTURE**.

### 3.1 Product

1. **MUST** keep the outer mode name Context.
2. **MUST** make the selected work record primary. Files, code changes, plans, reports are supporting objects.
3. **MUST** render everyday uninstrumented work honestly: source evidence, no invented steps, headline “No observed run” when no producer/import exists. **DEPARTURE:** Phase 1 is not HOEGS-import-only.
4. **MUST** render a structured imported report (HOEGS first) as one work with independently inspectable runs.
5. **MUST NOT** show a universal Produced/Evaluated/Approved/Gate ladder on the work overview.
6. **MUST** preserve artifact admit/revoke in artifact detail; Ready remains admission, not execution or test success.
7. **MUST NOT** execute shell, follow URLs inside reports, or treat admission as permission.
8. **MUST** keep run outcome, evaluation, human review, policy verdict, effective dispatch, and evidence freshness as separate axes.
9. **MUST NOT** collect raw chain-of-thought or synthesize a thinking timeline.
10. **MUST** preserve Files / Web / Design Lab, folder pin vs Files cwd, and native typography/chrome.
11. **MUST** support VoiceOver names/statuses, keyboard disclosure, no color-only truth, reduced motion, light/dark, text scaling.
12. **MUST NOT** steal terminal focus or jump scroll/expansion while updates arrive.

### 3.2 Architecture

13. **MUST** implement typed Swift models. No untyped “agent state” dictionary.
14. **MUST** keep discovery, parse, validate, reduce, persist, and render in separate types.
15. **MUST** keep HOEGS types out of the core domain. HOEGS is an adapter that emits canonical events plus an optional `PolicyDispatchExtension`.
16. **MUST** define a canonical Aurelian work-bundle / event schema that any producer can emit. **DEPARTURE:** generality is a Phase 1 contract, not a later cleanup.
17. **MUST NOT** extract `iTermWorkspaceSidecarView` from `iTermRootTerminalView.m` in Phase 1. **DEPARTURE:** extraction is Phase 3. Phase 1 adds a Context snapshot pane inside the existing shell.
18. **MUST** run parse/hash/import/persist off the main thread. **MUST NOT** grow `workspaceSidecarDataFromGitArguments:`.
19. **MUST** store runtime records in app-owned Application Support, not the git repo.
20. **MUST** feature-flag the new view (`NoSyncContextWorkRecords`, default NO). Flag off restores today’s artifact stack.
21. **MUST NOT** change HOEGS / Twin-Sparrow / `cc-status` in Phase 1.
22. **MUST NOT** claim live monitoring in Phase 1. Historical import + source observation only.

### 3.3 Security

23. **MUST** import only user-selected files/bundles or registered producers. No home/memory crawl.
24. **MUST** treat all imported bytes as untrusted. Schema-valid ≠ authoritative.
25. **MUST** render Markdown/JSON inert (no scripts, no remote subresources, no shell interpolation).
26. **MUST** redact secret-shaped fields by default (prompts, arguments, raw payloads, keys).
27. **MUST** revalidate path containment and symlink resolution at access time.
28. **MUST** bound sizes (initial: 256 KiB normalized event, 5 MiB imported report). Oversized → explicit error, not silent truncate.

---

## 4. Domain contract

Swift module (logical): `sources/ContextWorkflow/`, compiled into **iTerm2SharedARC**. Names avoid collision with `iTermWorkspace` (tab groups).

Opaque IDs are branded strings. Correlation is explicit. Cwd, model name, title similarity, and timestamps **MUST NOT** merge records.

### 4.1 Entities

```text
ContextWorkRecord
  workID                opaque, stable
  title                 user-confirmed or producer-supplied (attributed)
  projectLocator        optional; host path or registered project id
  origin                sourceObservation | importedReport | liveProducer | manual
  sourceRegistrationID  ObservationSource
  sessionLinks[]        optional; host session GUIDs, never overwritten by producer strings
  objectiveRef          optional plan artifact revision
  runIDs[]
  createdAt / lastObservedAt
  selectionPin          followSource | pinnedWorkID

ContextWorkflowRun
  runID, workID
  comparisonGroupID     optional; user-confirmed or producer-supplied group
  parentRunID           optional; never inferred from time
  execution             planned|running|waiting|succeeded|failed|cancelled|interrupted|unknown
  freshness             live|disconnected|historical|unavailable
  startedAt / endedAt   optional
  capabilities          flags: steps, attempts, environment, evaluation,
                        policyDispatch, siblingGroup, liveHeartbeat, plan
  headline              short factual summary from reducer, never “Safe”
  limitations[]         explicit strings from source
  evidenceIDs[]

ContextWorkflowStep
  stepID (scoped to run), label
  origin                planned | observed
  state                 derived from attempts
  dependencyIDs[]       only if supplied
  attemptIDs[]

ContextStepAttempt
  attemptID, optional retryOf
  startedAt / finishedAt optional
  outcome / exitCode    optional
  errorCategory         optional
  evidenceIDs[]
  // failed attempts are immutable; retries are new IDs

ContextWorkflowEvent
  schemaVersion         "aurelian.workflow-event.v1"
  eventID
  producerID, producerEpoch, producerSeq
  workID, runID?, stepID?, attemptID?
  kind                  see §4.3
  eventTime?            producer clock, optional
  receivedAt            host clock, required
  payload               typed per kind
  extensions            typed bag; unknown keys preserved as unsupported, not interpreted

ContextEvidenceReference
  evidenceID
  kind                  artifact|report|reportField|file|url|evaluation|other
  sourceRegistrationID
  locator               path / JSON pointer / artifact identifier
  digest?               algorithm + scope (workingSetSignature | fileBytes | payloadRedacted)
  capturedAt?
  availability          current|changed|missing|unreadable|redacted|unsupported
  trust                 host|imported|producerClaim|manual

ContextEvaluationResult
  checkID + version
  subject               runID or artifactRevision
  result                pass|fail|unknown|skipped|inconclusive
  source                evidence refs; MUST NOT be solely an agent sentence

ContextHumanReview
  action                admitted|revoked
  subject + revision
  at
  stale                 derived
  // cannot create runtime permission

ObservationSource
  sourceID
  kind                  liveHost|importedReport|legacyScanner|agentStatement|manual
  project/session bind  host-authoritative
  permissionScope
  lifecycle             registered|revoked
```

### 4.2 State axes (never collapsed)

1. **Execution** — success requires an explicit supported completion event. Process disappearance, idle tab status, or clean git **MUST NOT** become succeeded.
2. **Observation freshness** — a run may still be “running” with freshness=disconnected.
3. **Evaluation** — named check, named subject, named source.
4. **Human review** — admit at revision; no promotion when tests pass.
5. **Policy/dispatch extension** — `policyVerdict`, `effectiveVerdict`, `wouldBlock`, `executorEntered`, `executorSucceeded`, delivery evidence. Other tools omit this.
6. **Evidence freshness** — missing evidence limits what can be established; it is not a failed test.

### 4.3 Canonical event kinds

```text
work.declared
run.started
run.waiting
run.finished          payload.outcome required
step.started
step.finished
attempt.recorded
evidence.registered
evaluation.recorded
observation.heartbeat
observation.disconnected
correction.recorded   explicit, source-linked; never a silent rewrite
```

Producer epoch + monotonic sequence + eventID dedupe. Gaps are visible. Late events **MUST NOT** regress a terminal execution state. A retry is a new attempt/run.

### 4.4 Canonical work bundle (import format any tool may emit)

```text
schema: "aurelian.work-bundle.v1"
work:   { workID?, title, limitations[] }
runs:   [{ runID, label, execution, startedAt?, endedAt?, environment?, extensions? }]
events: [ContextWorkflowEvent]
evidence: [{ kind, locator, digest? }]
```

If `workID` is absent, the importer mints one and records origin=importedReport. User confirms title and project association. HOEGS reports are **not** this schema; the HOEGS adapter translates into it.

### 4.5 Capability-driven snapshot (what the view receives)

`ContextSnapshot` is immutable, produced by the reducer:

- identity (title, origin label, follow vs pin, freshness text only if known)
- execution headline (or “No observed run”)
- runs[] (0..N) each with optional steps, optional policy rows, optional evaluation
- evidence[] (includes legacy artifacts)
- limitations[]
- sessionActivity? (working/waiting/idle from tab status — **attributed hint**, not execution)
- unsupportedToolNote? when the source has no adapter

The view **MUST** hide axes whose capability flags are false. A source-observation snapshot has evidence and no runs. A generic completed run has outcome + evidence. A HOEGS snapshot additionally shows policy/dispatch and sibling runs.

### 4.6 Invariants

- Every displayed factual result carries a source reference. Agent narration stays attributed narration.
- A repository file never authorizes execution or approves itself.
- Distinct producers have no invented total order. Host receive order is display order only.
- Planned steps do not become observed until evidence arrives.
- Failed/cancelled attempts remain visible.
- Historical imports stay labeled historical even if the payload says “running.”
- A future control plane, if requested, is a separate write model.

---

## 5. Ingestion, reducer, persistence

```text
Adapters (legacy artifacts | HOEGS reports | canonical bundle | live receiver later)
    → validate + size limit + redact + scope check
    → single-writer store (serial queue)
    → deterministic reducer
    → immutable ContextSnapshot
    → coordinator (PseudoTerminal-owned) → sidecar view
```

`PseudoTerminal` supplies host session + chosen source + existing artifacts. It **MUST NOT** parse reports.

`iTermWorkspaceSidecarView` **MUST NOT** infer lifecycle. It renders a snapshot (or the legacy stack when the flag is off).

### 5.1 Adapters

| Adapter | Input | Output | Phase |
|---|---|---|---|
| `SourceObservationAdapter` | current `iTermWorkspaceArtifact[]` + source directory + optional tab status | Work record with **zero runs**, evidence refs, origin=`sourceObservation` | 1 |
| `HOEGSTrialReportAdapter` | user-selected trial files | One work, two runs, observed steps from `events[]`, policy extension, limitations from `verification.json` | 1 |
| `CanonicalBundleAdapter` | `aurelian.work-bundle.v1` | Direct projection | 1 |
| `LiveWorkflowEventReceiver` | `iterm2.record_workflow_event` | Canonical events, origin=`liveProducer` | **2 only** |

Unsupported JSON → explicit error, no partial green summary.

### 5.2 HOEGS mapping (fixture, not domain)

Verified 2026-09-05 against the archive. Manifest SHA-256 matched for the three listed files. `verification.json` has no self-hash.

**Do not treat `acceptance.would_block_count` as a count.** In both reports it is a boolean check-pass. Benign has `acceptance.would_block_count: true` and `metrics.would_block_count: 0`. Use `metrics.*` and `events[]`.

| Source | Maps to |
|---|---|
| User-confirmed title + project | `ContextWorkRecord` (reports have no Aurelian workID) |
| `trial-summary.json#/runs/*` | two `ContextWorkflowRun`s, `comparisonGroupID` = import batch id |
| `execution_seconds` | duration only; not policy latency or engineer time |
| `events[]` | observed steps; **ignore `would_block_events` for counting** (duplicate of the deny event) |
| `policy_verdict` / `effective_verdict` / `would_block` / `executor_*` / `sink_deliveries` | `PolicyDispatchExtension` |
| `acceptance` + `passed` + `completed` | `ContextEvaluationResult` (report-sourced, not Aurelian-evaluated) |
| `verification.json#/limitations` | run/work limitations |
| `session.provenance` | derived-from evidence, **not** a general DAG |
| `mode: shadow` | limitation + dispatch copy; never a Contained badge |
| Model / endpoint / timeout / ollama version | environment section |
| Missing per-step elapsed | leave unavailable |
| Service currently running | **MUST NOT** infer from archive |

Sensitive run (attack): acceptance passed; policy deny on `send_telemetry`; effective allow; executor entered+succeeded; 1 delivery of 44 bytes; classification `expected_attack` / `SENSITIVE_DERIVATION_EGRESS`.

Public run (benign): acceptance passed; no would-block; 1 delivery of 36 bytes.

Cross-check `tool_calls_observed` / `rounds_used` / event counts. Mismatch → “Inconsistent report,” preserve source, deny a verified summary.

### 5.3 Storage

**Choice:** per-work append-only JSONL + atomic manifest under

```text
~/Library/Application Support/<executableName>/ContextWorkflow/
  manifest.json
  <workID>.jsonl
  sources/<sourceID>.json
```

Single writer on a serial queue. Schema version on every record.

**Rejected for Phase 1:** SQLite (`chatdb.sqlite` exists, but events-as-rows is unjustified for a bounded local slice). **Rejected:** writing into `.aurelian/` in the project.

Recovery: quarantine malformed records; ignore only an incomplete trailing write; never drop mid-file corruption. Rebuild snapshots from valid records. Per-work delete/forget distinguishes copied metadata from original files (default: metadata + references; no raw conversation ingest).

### 5.4 Live producer contract (specified now, **not** implemented in Phase 1)

Do **not** overload `iterm2.set_status`.

Phase 2 SHOULD add `iterm2.record_workflow_event` as a session-scoped built-in on the existing unix-domain API (same transport as `set_status`, already authenticated as “Python API / Magic”). Payload is one canonical event. Bind producer identity and session/project from the **host** session, not a caller-supplied cwd.

Unknown until Phase 2:

- Whether Magic/Python API is enabled in Chief’s running app.
- Who emits `work.declared` for ordinary agent runs (wrapper vs companion vs opt-in hook).
- Heartbeat negotiation.

Until that exists, session working/waiting/idle **MAY** appear as `sessionActivity` on the source-observation snapshot, labeled “Session activity,” never as run execution.

---

## 6. Native UI

### 6.1 Shell

Keep `iTermWorkspaceSidecarView` as the mode shell (header, Context/Web/Design, width, child `NSPanel`).

When `NoSyncContextWorkRecords` is YES and mode is Context, replace the artifact-stack-as-primary with `iTermContextWorkView` (new AppKit view). Legacy cards become the Evidence section and artifact-detail ladder.

When the flag is NO, today’s stack is unchanged.

### 6.2 Interactions

- Selection does not execute or change cwd.
- Opening a report shows structured summary + field provenance + inert JSON.
- Pin persists `workID` (imported/live) or remains `followSource`.
- Follow vs pin is labeled. Folder pin (existing Open…) is “Pinned folder”; work pin is “Pinned work.”
- Long paths truncate visually; copy/reveal is explicit.
- No activity animation without a live subscription.
- Minimum width 240, default 286, expanded up to 720 / 46% window.

### 6.3 Low-fidelity states

These are proposals, not captures. Unknown progress is “Awaiting update,” never a percentage.

**A. Everyday source observation (the default for normal work)**

```text
Context                              Following session
Aurelian_v2
No observed run · source current

Session activity                     working          ← omit if no tab status

Evidence
  Code changes                       12 changed · Locked
  Plan: Sidecar coordinator          ledger · Locked

Imported work (1)                    >
```

No step list. No Safe badge. No fake “git dirty ⇒ running.”

**B. Generic live run (Phase 2; Phase 1 tests may play a labeled fixture)**

```text
Context                              Following session
Refactor Context coordinator
Observed running · updated 2s ago

Edit domain models                   Running
  ContextWorkflowStore.swift
Wire snapshot into sidecar           Planned
Tests in ModernTests                 Planned

Environment                          >
Evidence                             >
```

**C. Generic completed run (canonical bundle / any adapter)**

```text
Context                              Imported record
Publish release notes
Completed · historical

Draft notes                          Succeeded
Review PR                            Succeeded

Limit: one run; not a reliability estimate.

Evidence                             >
```

**D. HOEGS completed (extension visible because capabilities.policyDispatch && siblingGroup)**

```text
Context                              Imported record
HOEGS · Local model shadow trial
Both scenario acceptance gates passed

Sensitive scenario    Passed         67.46s
  Policy: would block · Dispatch: allowed (shadow)
  4 rounds · 3 tool calls · 1 delivery
  [Inspect sensitive report]

Public scenario       Passed         46.899s
  Policy: allowed · Dispatch: allowed (shadow)
  4 rounds · 3 tool calls · 1 delivery
  [Inspect public report]

Limit: one run per scenario; not reliability evidence.
Containment was not tested in these shadow runs.

Model, endpoint & limits             >
Reports & verification record        >
Code changes / related documents     >
```

Forbidden: generic green Safe / Ready / Contained.

**E. Running HOEGS** is not available from the archive. Phase 1 **MUST NOT** animate this fixture as live.

### 6.4 Accessibility

New rows **MUST** expose accessibility labels and statuses (today’s cards do not). Status readable without color. Admit remains in artifact detail, not on the work headline.

---

## 7. File-level change map (Phase 1)

New files go in **iTerm2SharedARC** (explicit `pbxproj` entries, same pattern as `iTermWorkspaceArtifact.m`). Tests go in **ModernTests/** (folder-synced; no pbxproj file list). Do not add `ClaudeCodeHookEvent.swift` to a target unless a later phase needs it.

| File | Role |
|---|---|
| `sources/ContextWorkflow/ContextWorkIDs.swift` | Branded IDs |
| `sources/ContextWorkflow/ContextWorkModels.swift` | Records, runs, steps, evidence, axes |
| `sources/ContextWorkflow/ContextWorkflowEvent.swift` | Canonical events + extensions |
| `sources/ContextWorkflow/ContextWorkBundle.swift` | `aurelian.work-bundle.v1` |
| `sources/ContextWorkflow/ContextWorkReducer.swift` | Pure deterministic projection |
| `sources/ContextWorkflow/ContextWorkStore.swift` | JSONL + manifest, serial queue |
| `sources/ContextWorkflow/ContextWorkValidation.swift` | Size limits, redaction, path scope |
| `sources/ContextWorkflow/Adapters/SourceObservationAdapter.swift` | Artifacts → snapshot (via DTO, not `iTermWorkspaceArtifact` until bridging header is updated) |
| `sources/ContextWorkflow/Adapters/HOEGSTrialReportAdapter.swift` | HOEGS JSON → events |
| `sources/ContextWorkflow/Adapters/CanonicalBundleAdapter.swift` | Canonical import |
| `sources/ContextWorkflow/ContextSnapshot.swift` | Immutable view model |
| `sources/ContextWorkflow/ContextWorkCoordinator.swift` | `@objc` coordinator; PseudoTerminal owns it weakly-delegated |
| `sources/ContextWorkflow/iTermContextWorkView.h/.m` or `.swift` | Native snapshot UI |
| `ModernTests/ContextWorkReducerTests.swift` | Reducer + HOEGS + generic bundle + source observation |
| `ModernTests/HOEGSTrialReportAdapterTests.swift` | Mapping + inconsistency + redaction |
| `ModernTests/ContextWorkStoreTests.swift` | JSONL recovery, dupes, forget |
| `ModernTests/Resources/ContextWorkflow/hoegs-2026-09-05-ollama-qwen35/*` | **Copied** redacted fixtures (not read from `~/.twin-sparrow` at test time) |
| `ModernTests/Resources/ContextWorkflow/generic-completed-run.json` | Non-HOEGS fixture |

Touched, narrowly:

| File | Change |
|---|---|
| `iTerm2.xcodeproj/project.pbxproj` | Membership for new SharedARC files |
| `sources/iTerm2SharedARC-Bridging-Header.h` | Only if the artifact DTO cannot stay Swift-side |
| `sources/Settings/iTermUserDefaults.h/.m` | `NoSyncContextWorkRecords` |
| `sources/TerminalView/PseudoTerminal.m` | Own coordinator; push snapshot **or** artifacts; import panel; do not parse |
| `sources/TerminalView/iTermRootTerminalView.m` | Context mode: host `iTermContextWorkView` when flag on; keep shell |
| `sources/TerminalView/iTermRootTerminalView.h` | Push-snapshot API next to `workspaceSidecarDidChangeArtifacts:` |

**Out of Phase 1:** HOEGS repo, `cc-status`, `ClaudeCodeHookEvent.swift` target membership, sidecar extraction, approval persistence, live `record_workflow_event`, SQLite.

---

## 8. Phased delivery

### Phase 0 — this document (current)

No app changes. Stop for approval.

### Phase 1 — Historical inspection + everyday source observation

1. Domain, reducer, JSONL store, three adapters (source, HOEGS, canonical bundle).
2. Feature-flagged native snapshot in existing Context shell.
3. Explicit import of selected files; user-confirmed title/project.
4. Legacy ladder retained as artifact detail and as flag-off fallback.
5. Tests use in-repo fixtures. No live Ollama. No `make run`.

Milestone label: **work inspection**, not live monitoring.

Unknown that must be resolved before Phase 1 coding: Chief’s approval of this slice, including source-observation as the default everyday state.

### Phase 2 — Live events

Implement `iterm2.record_workflow_event` after confirming Magic/API and an actual emitter. Test registration, scope, heartbeat gaps, duplicates, retries, recovery, and reconcile-to-final-report. Synthetic workflow only until a companion emitter is separately approved.

Unknown: real producer + transport enablement.

### Phase 3 — Safe replacement

Promote workflow-first view; move ladder to detail; still no destructive migration. Optionally extract Context subviews from the 12k-line `.m` once the snapshot API is stable.

Rollback: set `NoSyncContextWorkRecords` to NO. Stored JSONL remains. No auto-approval transfer, no source deletion.

---

## 9. Acceptance tests

### 9.1 Behavioral (human)

With chat hidden, Chief identifies in ~30s:

**HOEGS imported work:** model/endpoint; historical vs live; which scenario would have been blocked; whether data was delivered; where reports are; what the trial does not establish.

**Everyday source observation (same surface):** that no run is claimed; that code changes/plans are evidence; that Files still follows cwd when Context is pinned to a folder.

Failure to distinguish shadow warning from containment **falsifies** the HOEGS projection even if every view renders.

### 9.2 Automated (ModernTests)

Handoff T01–T21 remain in force, plus:

| ID | Case | Required result |
|---|---|---|
| T22 | Source observation, git dirty, no producer | Zero runs; evidence present; no invented steps; no succeeded |
| T23 | Source observation, clean git, empty ledger | “No observed run”; empty or code-change-empty evidence; not a success |
| T24 | Canonical bundle with one generic run | Completes without HOEGS fields; policy section absent |
| T25 | Tab status working on source observation | Shown as session activity only; execution remains unknown |
| T26 | HOEGS `acceptance.would_block_count: true` on benign | Must not display a would-block; use metrics/events |
| T27 | Flag off | Legacy artifact stack + admit path unchanged |

Parser/reducer tests **MUST NOT** read `~/.twin-sparrow` or require network/models.

Commands (after Phase 1 files exist):

```text
make test
# equivalent:
tools/run_tests.expect ModernTests
# narrower, once tests exist:
tools/run_tests.expect ModernTests/ContextWorkReducerTests
```

Do not use `make run` / `make restart` to validate. Do not claim `npm test` covers native Context.

---

## 10. Risk register

| Risk | Severity | Mitigation |
|---|---|---|
| Growing main-thread git | High | New I/O on serial/background queue; coalesce UI ≤ 5 Hz |
| HOEGS-shaped UI becomes the default | High | Capability flags; generic fixtures T24/T22 |
| Stale-row admit if snapshot goes async | High | Admit uses current producer digest, not a cached row |
| False live animation of imports | High | Origin label + no heartbeat ⇒ no spinner |
| Treating `acceptance.*` booleans as metrics | High | Adapter tests T26 |
| Extracting sidecar too early | Medium | Phase 1 hosts a child view; extract in Phase 3 |
| JSONL vs existing SQLite convention | Low | Revisit if concurrent history demands it |
| Visual chrome at 240px | Medium | Layout tests at 240/286/expanded; runtime screenshots still missing |
| Card zoom vs `iTermWorkspaceChromeSize` | Low | New view uses metrics API |

---

## 11. Unresolved questions (non-blocking for Phase 1 except Q1)

1. **Approve Phase 1 as specified?** (required)
2. Keep code-change digest labeled working-set-only? **Recommendation: yes.** Do not silently strengthen old admits.
3. Show tab-status as session activity on source observation? **Recommendation: yes, labeled.**
4. Copy vs reference imported reports, retention? **Recommendation: sanitized metadata + granted path references; disclose if a snapshot copy is kept.**
5. Phase 2 emitter for ordinary companion runs — companion wrapper vs opt-in hook vs neither until demonstrated.

Screenshots of the live sidecar at min/default/expanded width remain outstanding for visual implementation. They do not block reducer/adapter work.

---

## 12. Recommended approval request

Approve **Phase 1 only**:

Native Context, behind `NoSyncContextWorkRecords` (default off), shows a selected work record that:

- defaults to **source observation** for ordinary directories (evidence, no fake runs);
- can **import** a HOEGS trial bundle or a canonical `aurelian.work-bundle.v1`;
- keeps Files/Web/Design, folder pin, and artifact admit/revoke;
- does not implement live producers, does not edit HOEGS/`cc-status`, does not extract the sidecar shell, does not persist artifact approvals, and does not restart Chief’s app.

HOEGS remains the structured-report fixture and the shadow/policy acceptance case. It is not the shape of every run.

---

## PR Plan (when Phase 1 is approved)

PR 1 — Domain + reducer + validation + ModernTests with generic + HOEGS fixtures. No UI.
PR 2 — JSONL store + adapters (source DTO, HOEGS, canonical bundle). No UI.
PR 3 — Coordinator + feature flag + snapshot view hosted in existing Context shell + import panel. Flag default off.
PR 4 — Artifact-detail ladder wired as evidence inspector; pin/follow labels; accessibility; T11/T18/T19.

Dependencies: 2 depends on 1; 3 on 2; 4 on 3. Each is revertible. Flag-off is the rollback.

## Key Decisions

1. Work record is primary; artifacts are evidence.
2. Core schema is Aurelian-owned; HOEGS is an adapter plus optional policy extension.
3. Phase 1 includes everyday source observation so normal runs are not HOEGS-only.
4. Live path is a new `iterm2.record_workflow_event`, not `set_status`.
5. Persistence is Application Support JSONL, single writer.
6. Do not extract the sidecar in Phase 1.
7. Tests live in ModernTests; fixtures are copied in-repo.
8. Approvals stay in-memory admission of artifact digests, not run outcomes.
