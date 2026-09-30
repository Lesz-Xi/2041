# Aurelian Operator + Engine — Pre-Spec Decisions

- **Date:** 2026-09-29
- **Status:** Recommended decision baseline for Chief's review. Permission to prepare this sheet is not approval of every recommendation, an execution grant, or implementation authorization.
- **Scope:** First product slice and seven research gates; not final schemas, APIs, migrations, or a production security specification.
- **Discipline:** Analysis / Strict; descriptive and inferential claims, explicitly untested product hypotheses.
- **Basis:** [SER synthesis](../research/AURELIAN_OPERATOR_ENGINE_SER_SYNTHESIS_2026-09-29.md), [architecture research](../research/AURELIAN_OPERATOR_ENGINE_ARCHITECTURE_RESEARCH_2026-09-29.md) Sections 4–13, and [source index](../research/AURELIAN_OPERATOR_ENGINE_RESEARCH_SOURCES_2026-09-29.json).

## Decision in one sentence

**Start with an advisory, evidence-linked work loop for coding/design: author intent, inspect observed work, compare evidence when useful, and retain one corrected next decision—without introducing external execution authority.**

This is the smallest coherent slice of Work Mandates, Continuity with Receipts, and the Experiment Bench. The bench begins as an optional authored comparison, not a causal-analysis service or another destination.

**Product soul:** Aurelian lets Chief resume an intention, inspect what supports the last result, and choose the next move without rereading chat or surrendering authorship. This rejects simulated control over independent CLIs and an agent fleet as the primary object.

## Representation and operations

**Raw situation:** Purpose, outcomes, supporting artifacts, and corrections are dispersed; resumption requires reconstructing their relationships.

| Representation | Natural operations / processor fit | Expensive operations / hidden invariant | Search consequence |
|---|---|---|---|
| Current session index — homomorphic projection | Find or focus a running session | Recover purpose, review scope, and result support; process identity can obscure work identity | Repeated search through sessions and files |
| One work note plus existing Context — homomorphic baseline | Author a next step and inspect evidence with little setup | Track revisions, source loss, and cross-session relationships; a prose decision may hide stale support | Cheap baseline, but relationship lookup stays manual |
| Selected work plus linked revisions — mixed representation, recommended | Follow intent → observation → evidence → correction; human-readable projection over distinct native records | Correlation/persistence effort; low-level logs recede rather than disappear | Removes cross-panel reconstruction without adding universal graphs |

**Preserved invariants:** Intent acceptance ≠ execution authorization; an observation ≠ a verified evaluation; a source reference ≠ semantic support; a remembered decision ≠ present authority. The current index and plain-note alternatives do not consistently expose these relationships. The recommended frame costs more to maintain and must beat the plain-note baseline to earn that cost.

## Seven gate decisions

### D1 — First vertical path: coding/design, observation-first

**Choose:** Select work → inspect/revise mandate → inspect a linked observed run, if available → open its evidence in Context → optionally attach one baseline/variant comparison → retain an authored next decision.

**Why:** It tests the daily resumption burden using existing work/run/evidence seams. A full research compiler would add semantic-generation uncertainty before the product path has earned itself. [Research §§4, 11–12]

**Cut / tradeoff:** Defer automated study-object promotion, general capability catalogs, and autonomous experiments. The first slice will not demonstrate mandate-enforced code changes or generalized scientific learning. Missing instrumentation shows **No observed run**, not invented steps.

### D2 — Authority transition: authorship only in the first slice

**Choose:** Explicit native actions save a mandate revision, a review disposition, an authored comparison, or a continuity entry. These authorize only the declared app-owned record change; they do not authorize shell/file/network actions by an agent. A review disposition binds to the exact reviewed revision but is not an execution grant.

**Why:** Existing arbitrary CLI paths are not universally mediated. Calling intent acceptance “execution approved” would promise control the integration does not establish. [Research §6]

**Expansion gate:** External control requires a separately selected executor/action surface, content/scope-bound approval, current-authority checks at dispatch/resume, and revocation/reconciliation tests. Do not add Run/Retry/Cancel controls merely because a producer reports a capability flag.

### D3 — Work identity: native-owned correlation, not raw-ID joins

**Choose:** One native-owned logical work identity spans the three surfaces. Sessions and producer IDs are associations, not authorship identities. Imported IDs are source/project-qualified aliases anchored to a native adapter/import association; caller-supplied producer labels remain attribution, not authenticated identity. No raw producer-supplied ID can silently bind to authored records or authority.

**Current evidence:** `ContextWorkLiveIngest.swift:38–51` accepts producer/work IDs; lines 75–78 bind project/session from the host. That correlation is useful but does not authenticate the supplied identifiers. No observed cross-project incident is claimed.

**Expansion gate / tradeoff:** Before reusing `ContextWorkID` as the canonical identity, prove project isolation and stable correlation. If it cannot support that contract, define a compatible mapping/migration—not a second sidebar-owned work registry. Costs: association rules and ambiguous imports that require explicit resolution. [Research §§6.4, 11–13]

### D4 — Objects: preserve meanings without building eight services

**Choose:** Reuse work/run/evidence observations. Add only the conceptual records needed for the first path: mandate revisions, revision-bound human dispositions, authored continuity entries, and optional comparisons. These are responsibilities, not mandated modules or final DTOs.

Continuity initially admits **decisions, corrections, and open questions** explicitly authored/accepted by Chief, with evidence links and unresolved status. Agent suggestions are drafts. Comparisons retain baseline/variant references, conditions, and an authored interpretation; absent measurements stay absent.

**Cut / tradeoff:** No universal claim graph, automatic causal identification, broad memory taxonomy UI, or automatic admission. Manual authorship limits scale but makes selection and correction inspectable. [SER synthesis §§4.6–7; research §§4–5, 9]

### D5 — Persistence: select the integrity requirement; keep backend choice conditional

**Choose:** New authored records need revision integrity, explicit visibility, recovery, and export. Do not extend the current observation JSONL store into an approval/authority ledger. SQLite is the leading candidate for new transactional records, **not a proven or final backend selection**. Existing Context history stays compatible.

| Candidate | Benefit | Cost / unresolved proof |
|---|---|---|
| Extend current JSONL + manifest | Small seam, inspectable files | Cache update precedes persistence; event-file/manifest writes are separate in inspected source; fault/recovery behavior untested |
| Versioned whole-file bundles | Inspectability, portable export | Multi-record publication, indexing, and concurrent corrections still need explicit rules |
| Transactional store + exported bundles | Related revisions can publish atomically | Migrations, durability settings, backup, DB/blob reconciliation, and native integration need proof |

**Gate remains conditional:** Compare interrupted publication, cache-versus-disk failure, duplicate/concurrent corrections and revision conflicts, restart, corrupt/missing payload, and export/rebuild behavior before freezing persistence. No candidate gets an exactly-once external-effects claim. [Research §7; `ContextWorkStore.swift:77–92`]

### D6 — Evaluation: freeze a plain baseline and failure cases

**Choose:** Compare the proposed path with existing Context plus one manually authored work note, using fixed revision/source conditions and matched coding/design examples. Freeze the baseline's actual version and availability; a static fixture is labeled as such, not presented as the live app.

Use these six fixture profiles: ordinary observed work; no observed run; corrected/superseded intent; reused producer ID across projects; changed or missing supporting evidence; well-referenced evidence targeting the wrong task/comparison. Freeze expected answers and support judgments independently of the proposed view. Score purpose, delegation/enforcement level, last evidenced result, and next decision separately.

**Measures:** Answer accuracy, evidence lookup, active attention, correction effort, and resumption time. Initial target: all four orientation answers within one minute; this is a design target, not a validated threshold. Any false enforcement or unsupported-verification interpretation is a failure, not something to average away.

**Tradeoff:** A Chief-only, counterbalanced exploratory comparison can identify friction and failure modes, not population-wide productivity or causal benefit. Fixture construction and independent judging are still pending; no trial is authorized or run by this sheet. [Research §§8–9]

### D7 — Trust, retention, and bridge: narrow local-first boundary

**Choose:** Project-scoped, explicit authorship; no raw-transcript ingestion, default source copying, sync, or external content telemetry. Keep source bytes and ephemeral task context distinct from admitted continuity. Only app-owned UI may request bounded record operations; the native host validates kind, payload, project/work association, and current revision. Remote Web content and producer prose remain untrusted data.

**Threat-model limit:** The first slice aims to prevent accidental/malformed/cross-project association and stale-record decisions. It does not claim to withstand a hostile process with the same user's filesystem access, compromised native host, or every prompt-injection attack.

**Deletion / expansion gate:** Specify deletion of app-owned payload and derived retrieval entries, handling of historical references, and minimal metadata only where permitted. Do not delete external originals implicitly or promise secure erasure. Bridge-origin/navigation isolation, retention behavior, and rejection cases require tests before production. [Research §§5–7, 10]

## Surface and taste consequences

- **Operator:** Intent and the next consequential human decision first; correction and continuity belong to that selected work, not a feed.
- **Engine:** Supported work operations and actual observations; the starter bench is one optional comparison attached to work. No fleet/token dashboard or decorative capability promises.
- **Context:** Remains observation/evidence inspection, not a new control plane. Details expand in place without replacing the current work selection.
- **Interaction:** No mandatory mandate/comparison form for ordinary terminal use. Unsupported, missing, stale, and unknown states remain explicit.
- **Companion:** Preserve the active arc; companion wording, memory, or a skill recommendation never grants authority. No additional persona/settings surface is needed.

**Naming prerequisite:** Current inspected HTML/TypeScript still says **Create** and uses the `create` facet. The intended product name is **Engine**. A future spec must distinguish visible naming from bridge/persisted-facet compatibility and the running revision. No rename was performed here.

## Evidence status and acceptance

- **Fact:** Existing native Context records and the inspected ingest/store/sidebar mechanisms provide seams. The current Context architecture defines a read-only evidence surface; its documented feature flag is default off, so source presence is not proof of live availability.
- **Inference:** This bounded path preserves authorship and evidence distinctions with less initial uncertainty than starting with enforcement or automatic semantic promotion.
- **Hypothesis:** It improves resumption and correction enough to justify extra records. It remains falsifiable against the note baseline.
- **Unknown:** Canonical identity isolation, persistence recovery, bridge isolation, and the size of human benefit. None is closed by choosing a design direction.

**Acceptance test:** On the frozen examples, Chief can trace the selected purpose to the last evidenced outcome and current next decision, identify what is merely advisory, reject a wrong-object comparison despite valid references, and correct a stale conclusion without silently authorizing an external action. Measure burden against the note baseline. If accuracy does not improve and burden increases, reduce fields/path complexity before expanding capabilities.

## Next move and readiness

**Next move:** Prepare a **bounded first-slice specification draft** from D1–D7, with an evidence matrix for unresolved identity, persistence, bridge, and evaluation gates. Define concrete contracts only for this path; attach the storage comparison/characterization plan rather than pretending its tests passed.

**Readiness:** Ready to draft a constrained spec, not to implement or claim production readiness. No external executor authorization, canonical SER mutation, database migration, model acquisition, or human trial follows from this decision sheet. Those require their own scoped decision and verification.

**Scope verification for this pass:** Document-only artifact; current source windows and prior research were inspected. No build, application test suite, live UI capture, storage fault injection, executor test, or human comparison was performed.
