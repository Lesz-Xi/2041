# Aurelian Operator + Engine — Architecture Research and Integrated Direction

- **Date:** 2026-09-29
- **Status:** Research and decision-support artifact; **not a specification or implementation authorization**.
- **Preceding artifact:** [SER source synthesis](AURELIAN_OPERATOR_ENGINE_SER_SYNTHESIS_2026-09-29.md).
- **Retrieval provenance:** [Source/retrieval index](AURELIAN_OPERATOR_ENGINE_RESEARCH_SOURCES_2026-09-29.json), including failed requests, placeholder pages, reading scopes, and original-byte hashes. The cache itself is temporary; hashes are not semantic verification.
- **Task:** Bring Work Mandates, Continuity with Receipts, and the Experiment Bench together; investigate the architecture before writing a spec.
- **Mode / claim boundary:** Strict research + analysis. Descriptive and inferential claims; design hypotheses explicitly marked. No formal guarantee is inherited merely by analogy.
- **Coverage:** 31 selected primary research, conceptual, standards, and official engineering sources across eight architecture areas. Reading depth varies and is recorded below. This is a bounded, comprehensive architecture review, not an exhaustive systematic literature review or a meta-analysis.

## 1. Direct answer

**Recommendation:** Build one coherent **accountable work-and-learning loop**, not three independent feature modules and not a monolithic learning agent.

```text
human purpose
→ explicit work object and unresolved question
→ relevant context and evidence
→ proposed operation with applicability and object-adequacy checks
→ review where judgment or authority changes
→ bounded execution only through a supported executor
→ observed outcome and linked evidence
→ criticism, correction, and optional experiment
→ selective, correction-aware continuity
→ next human decision
```

The loop is a user-visible path. Its underlying records preserve independent meanings:

- A source is not a claim.
- A claim's citation is not proof that the citation supports it.
- An eligible method is not an authorized action.
- An accepted plan is not a verified result.
- An execution receipt is not a causal conclusion.
- A remembered conclusion is not current authority.
- A paused workflow is not an exactly-once external action guarantee.

**Product consequence:** Operator owns authorship and consequential human judgment; Engine exposes applicable capabilities and supported execution; Context remains the selected-work evidence view. Continuity and experiments are operations on the same work, not new dashboards.

**Principal cut:** No five-tribe menu, universal graph-first UI, mandatory scientific form, generalized agent fleet, or unsupported Safe/Verified/Learned badge.

**Principal tradeoff:** This earns inspectability by paying for identity, versioning, provenance, correction, and human review. The architecture is only worthwhile if that cost is lower than reconstructing and repairing the work manually.

## 2. Research framing and method

### 2.1 Raw subject and representation choice

**Raw subject:** A person coordinates terminal, agent, research, and design work over time. Intent, execution, evidence, and learned decisions are scattered across sessions and artifacts. How can the product reduce reconstruction while preserving control and truthful uncertainty?

**Inherited representation:** Sidebar identity/session lists plus an execution/settings page. A homomorphic projection that makes processes visible while hiding why they exist and how outcomes earn trust.

| Alternative frame | Operations made cheap | Operations made expensive | Invariant exposed / hidden | Sources prioritized |
|---|---|---|---|---|
| Accountable work loop — mixed | Resume purpose, review a change, trace authorization and outcome | Identity/revision integration across producers | Approval ≠ execution ≠ evaluation; raw detail recedes | Provenance, workflow persistence, action mediation |
| Interactive epistemic compiler — mixed | Inspect support, surface assumptions, correct a shared object | Semantic extraction/grouping, tacit creative judgment | Formal structure ≠ semantic truth; arbitrary shell lifecycle is secondary | Tisane, PLanet, Syrup, ALCE |
| Experiment/revision loop — mixed | Compare alternatives against declared questions | Baseline construction, measurement and adjudication | Comparison ≠ causality; unconstrained exploration can be flattened | Evaluation validity, oversight studies, productivity trials |
| Agent-memory hierarchy — homomorphic working views over retained sources | Select relevant history under a context budget | Maintaining freshness and contradiction semantics | Retrieval ≠ successful use; original nuance may be lost | LongMemEval, MemGPT, long-context evaluation |

**Recommended layered frame:** Accountable work is the spine. Epistemic compilation, memory retrieval, and experiments are optional operations whose applicability follows the work object. Preserve source records underneath compressed views.

**Search reduction:** Skip generic AI dashboard catalogs, inspirational agent-personality lists, and adoption claims based on benchmark rankings alone. Prioritize the authority transition, source support, correction/retrieval, durable effects, and measured human burden.

**Verification path:** Test whether the representation makes actual resumption, correction, and authority judgments easier on coding, design, and source-synthesis tasks. A successful data structure or attractive diagram is insufficient.

### 2.2 Source strategy

1. Use primary papers and official project/standards documentation before commentary.
2. Separate empirical findings, conceptual patterns, normative standards, and product documentation.
3. Read original methods/scope/limitations where available, not only search highlights.
4. Treat local SER notes as research leads. Independently check strong claims against the referenced primary material.
5. Check publication/version dates when a newer version changes the architectural lesson.
6. Retain failures and contrary evidence; do not construct a bibliography that only endorses the proposed product.

**Channels used:** Exa discovery and extraction; direct public HTML/Markdown retrieval into a temporary research cache; Firecrawl direct-quote extraction from the Tisane publisher article when direct access returned 403; existing local source/docs/evaluation artifacts.

**Inclusion:** mechanisms relevant to source-bearing decisions, human authority, agent execution, long-arc memory, native/local-first persistence, and honest evaluation. Foundational material from 1975 onward plus contemporary research and documentation available in this pass.

**Exclusion:** vendor marketing as performance evidence; benchmarks used as universal guarantees; model capability announcements unrelated to the actual interface/runtime problem; automatic causal conclusions from a provenance graph.

### 2.3 Recency corrections and access boundaries

- **PLanet:** v1 (2025) made causal-design validation future work. The inspected v3, revised 2026-04-14, adds static analysis and user evaluation. This report uses v3 for current capability claims. Its checks still depend on domain assumptions and grammar scope. [S02]
- **METR:** the July 2025 historical experiment is not a current universal productivity estimate. The February 2026 follow-up explicitly reports selection and measurement problems. Both are included, with separate scopes. [S14–S15]
- **OpenTelemetry:** the former GenAI conventions file now points to a separate official repository. The current document was retrieved there and marks the conventions **Development**, not Stable. [S31]
- **LangGraph:** the requested durable-execution page redirects to the current Persistence page. Use that page's checkpointer/store distinction and the actual interrupt rules; do not cite a missing page as though its previous text was retrieved. [S24–S25]
- **Syrup:** primary thesis abstract reviewed; full thesis methods were not read. No population-level benefit or sample size is inferred. [S03]
- **Tisane:** publisher metadata/excerpt and targeted direct quotes reviewed; not a line-by-line full-paper replication. [S01]
- **Macaroons and Human–AI Guidelines:** venue/official research abstracts were read. Detailed algorithm/security proofs or all individual guideline validations were not independently reproduced. [S12, S18]
- Several direct requests timed out, a Tisane HTML route was absent, direct ACM access returned 403, and an optional checklist URL returned 404. Successful alternate sources replaced the relevant gaps; failures are not counted as evidence.

### 2.4 Material assumption ledger

| Assumption | Classification | Evidence or limitation | Effect on the recommendation |
|---|---|---|---|
| Existing native work/run/evidence records provide an integration seam | Supported | Selected current Aurelian source inspected; no live-feature activation claim | Reuse Context and native ownership instead of a parallel dashboard/server |
| SER's failure is relevant to consequential-object selection | Supported locally; transfer plausible | Preserved rejected retrieval-practice trial, not a broad multi-domain evaluation | Make object adequacy independently testable; do not claim universal extraction quality |
| One shared work identity is clearer than separate feature silos | Plausible | Representation analysis; no comparative Aurelian UX trial | Treat the unified path as a prototype hypothesis |
| Revision/content-bound decisions reduce stale-action ambiguity | Plausible mechanism | SER acceptance/handoff checks and security principles; no Aurelian executor test | Investigate binding and dispatch revalidation before making a control promise |
| Arbitrary external CLIs obey a displayed mandate | Weak / unsupported | No inspected universal mediation boundary | Reject the assumption; label unsupported scopes advisory/observed |
| A transactional local store will improve the consequential-record path | Plausible | Needed multi-record integrity; SQLite mechanism evidence, not measured migration outcomes | Compare storage alternatives and recovery before selecting one |
| The new loop improves human productivity or learning | Unknown | No product experiment; memory/oversight studies are not Aurelian validation | Pre-register a simple baseline, burden, quality and failure measures |
| Local approval attribution withstands hostile same-user processes | Unknown | Hashes and fields do not authenticate the approving actor | Choose the threat model; do not advertise cryptographic approval protection |
| Sensitive source and continuity data can be retained indefinitely | Weak / unsupported | Consent, deletion, export and diagnostic needs remain unresolved | Define payload retention and access separately from historical metadata |

**Irreducible problem:** Preserve the human's intended work, the exact object being judged, the scope of any supported authority, the observed outcome, and corrections—while making the next correct decision cheaper than reconstructing a session. Neither a graph database nor an agent orchestrator is itself that requirement.

## 3. Evidence landscape — research and conceptual sources

Source identifiers link to the bibliography in Section 14. Reported results are source findings, not measurements of Aurelian.

| Source / status | Method or contribution | Evidence used in this pass | Main limit | Architectural relevance |
|---|---|---|---|---|
| S01 Tisane — CHI 2022 | Mixed-initiative statistical-model authoring from conceptual and data relationships | Publisher abstract and targeted quotes; three researcher case studies; initial models still examined/revised by analysts | Does not establish arbitrary causal identification; depends on domain and model assumptions | Compile ambiguity into a shared reviewable object, not automatic correctness |
| S02 PLanet — arXiv v3, April 2026; publication status beyond retrieved version not asserted | DSL/matrix constraints for assignment and static testability analysis | Full HTML: 14/15 expressivity coverage, six think-aloud studies, analysis assumptions and limitations | HCI/human-subject grammar; assumes noninterference/random assignment conditions; some designs unsupported | Optional experiment-design adapter with explicit assumptions and bounded checks |
| S03 Syrup / Simon thesis — UCLA 2026 | Shared concept-role intermediate representation and negotiated interpretation | Primary thesis abstract describes design probes and graph-extraction consistency failures | Full methodology not reviewed; thesis is not field consensus | Human/AI revise a contestable representation; no canonical-graph promise |
| S04 ALCE — EMNLP 2023 | Evaluate answer correctness and citation precision/recall separately | Full HTML methods and limitations; retrieved citation does not imply entailment | NLI-based scorer imperfect; studied QA domains do not cover all code/design tasks | Separate reference integrity, support, completeness, and semantic selection |
| S05 Lost in the Middle — TACL 2024 | Controlled position/length experiments in QA and key-value retrieval | Full HTML experimental setup/results | Older evaluated models and limited tasks; not a fixed law about all 2026 models | Context budgets and position-sensitive tests, not infinite transcript replay |
| S06 LongMemEval — ICLR 2025 | Five memory abilities; indexing/retrieval/reading framework | Full HTML: 500 curated questions, updates/temporal/abstention, granularity and reading experiments | QA-based constructed histories; not authority enforcement or long-lived desktop usability | Memory is staged, dated, and correction-aware; facts alone can lose needed context |
| S07 MemGPT — 2023 preprint | Hierarchical external/working context and explicit paging | Full HTML architecture, document/chat settings and retrieval limitations | Self-directed memory edits do not inherently preserve provenance or authority boundaries | Borrow context tiering, not unrestricted autonomous memory admission |
| S08 ReAct — ICLR 2023 | Interleave actions with observation-driven planning | Full HTML main method/results and stated scope | Prompted behavior, not an authenticated action or security boundary | Evidence can redirect plans; keep proposed action and actual action distinct |
| S09 SWE-agent — NeurIPS 2024 | Agent-computer interface design and ablations | Full HTML small action space, feedback and benchmark experiments | Coding benchmark/model-specific findings; not native GUI or broad productivity proof | Capability contracts should fit the agent processor and minimize unnecessary context |
| S10 CaMeL — 2025 preprint v2 | Separate trusted control from untrusted data; runtime capability/data-flow checks | Full HTML design, threat model/non-goals; reported 77% versus 84% task utility in its setting | Trusted prompt/uncompromised-memory assumptions; text-only manipulation outside protected effects remains a non-goal | Enforcement is a tool-boundary property, not a prompt or sidebar label |
| S11 AgentDojo — 2024 research benchmark | Stateful tools, attacker-controlled data, objective utility/security checks | Full HTML: 97 tasks/629 security cases and limitations | Finite tasks/attacks; no guarantee against arbitrary adaptive environments | Test both task utility and unauthorized effects under malicious source data |
| S12 Human–AI Guidelines — CHI 2019 | 18 interaction guidelines | Official research abstract: 49 practitioners/20 products | Design guidance, not proof of this particular workflow | Explain limits, preserve correction/control, evaluate the actual experience |
| S13 Cognitive forcing — CSCW 2021 | Interventions to reduce overreliance | Full HTML: N=199, reduced overreliance with unfavorable ratings/unequal benefit | Artificial task/population; no universal dialog policy | Review effort is a cost; explanations alone are insufficient |
| S14 METR productivity — primary 2025 study/report | Randomized tasks with experienced open-source developers | Original team report: 16 developers, 246 tasks, 19% longer completion time in that setting | Historical tools, selected population and work; team now flags it as outdated | Machine speed and perceived utility are not decision/productivity measurements |
| S15 METR follow-up — primary February 2026 research update | Revisits study design under growing adoption | Original team report: recruitment/task-selection and concurrent-agent time problems | Authors call current effect estimates unreliable/weak | Define human attention, task mix, quality, and selection; do not reuse stale headlines |
| S16 Local-first — 2019 research/position paper | Ownership, offline operation, durability, collaboration and CRDT tradeoffs | Original author/project publication | Architectural direction, not experimental proof for our app; CRDTs do not solve authority merging | Native local ownership first; defer sync until invariants are defined |
| S17 Saltzer–Schroeder — 1975 security principles | Fail-safe defaults, complete mediation, least privilege | Original author-hosted text and targeted principle excerpts | General principles, not a specific implementation proof | Every relevant action path and resume/recovery path needs real mediation |
| S18 Macaroons — NDSS 2014 | Delegated authorization through attenuating contextual caveats | Official venue abstract/metadata | Full proof/implementation not reviewed; credentials still require a verifying executor | Borrow bounded delegation/attenuation, not homemade token cryptography |

**Interpretation:** These sources support the importance of representations, explicit boundaries, and evaluation. They do not collectively prove that the proposed integrated Aurelian interface will be safer, faster, or a better learning system.

## 4. Provenance and semantic adequacy

### 4.1 Provenance is a relationship model, not a truth engine

PROV-O/PROV-DM distinguish entities, activities, and agents and describe usage, generation, derivation, responsibility, revision, and delegation. Aurelian's artifacts, runs, and attributed producers are natural counterparts. [S19–S20]

**Recommendation:** Investigate a small PROV-compatible relationship vocabulary while retaining ordinary native records. Full RDF storage or a visible ontology browser is not necessary merely to preserve those distinctions.

Keep at least three questions separately answerable:

1. Which exact source/revision and process produced this artifact?
2. Does that source actually support this claim or comparison?
3. Is the claim the consequential object this next operation should inspect?

SER's preserved trial answered the first well and failed the third. ALCE shows why the second cannot be reduced to counting citations. [Local synthesis L14; S04]

### 4.2 Binding source fragments

The Web Annotation Data Model provides quote selectors with exact/prefix/suffix and position selectors. It explicitly defines normalization and Unicode code-point semantics. [S21]

**Recommendation:** Pair a source identity/revision with an exact fragment and an explicit locator/normalization policy. Position alone can drift when content changes; a quote alone can be ambiguous. The platform's JavaScript UTF-16 indices and Swift string indexing are not automatically the same coordinate system as a standard's Unicode code-point positions.

**Tradeoff:** Robust anchors require normalization/version work. A simple filename/line locator is cheaper and may suffice for local code, but should not be falsely presented as a durable scholarly fragment identity.

### 4.3 Object adequacy is an independent gate

**Synthesis:** A proposal may be structurally well-formed and grounded yet group different studies, omit null outcomes, select a speculative mechanism, or point at a non-consequential statement.

A useful pipeline separates:

```text
raw candidate generation
→ structural/reference validation
→ semantic-support and grouping assessment
→ selection of the intended work object
→ applicability routing
→ disposition and authority
```

These need not become six dialogs. Their evidence can appear in one compact review.

**Evaluation consequence:** Measure candidate omissions against an independent denominator before validator filtering. Human corrections improve the final artifact, not the original generator's recall. This mirrors the SER readiness package's distinction. [Local synthesis L16; S04]

**Next research action:** Freeze a small independently adjudicated set spanning study contrasts, code-change proposals, and design comparisons. Compare simple manual grouping with candidate-assisted grouping before selecting a production generator.

## 5. Context infrastructure and correction-aware memory

### 5.1 Three layers of memory, three different owners

**Recommendation:** Separate:

1. **Source archive:** immutable or explicitly versioned underlying content and observations, within retention permissions.
2. **Admitted continuity:** categorized facts/preferences/decisions/corrections/failures/procedures/open questions, with source links and active/superseded status.
3. **Task context pack:** a bounded, ephemeral retrieval result assembled for the current work.

A source archive is not active context; a context pack is not a durable decision; an admitted decision is not an execution grant.

MemGPT supports tiered context as an engineering pattern. LongMemEval shows why indexing, retrieval, and reading are separate failure points. [S06–S07] Current LangGraph documentation likewise distinguishes thread checkpoints from cross-thread stores; neither inherently defines epistemic admission. [S24]

### 5.2 Do not compress away the reason for a fact

LongMemEval reports that finer round-level granularity was useful in its experiments, while aggressive compression to individual facts harmed overall performance even when it improved a subtask. Retrieved evidence also remained difficult to use correctly. [S06]

**Recommendation:** Keep a small authored continuity statement with rehydratable source context. Use fact/decision extraction to improve indexing, not to destroy the only copy of the original rationale or contrary evidence.

Represent at least:

- where the item came from and its attribution;
- when it was recorded and, when relevant, when it was true;
- whether it is authored, reported, inferred, hypothesized, corrected, or revoked;
- project/user/work retrieval scope;
- source availability and sensitivity;
- what it supersedes and what still contradicts it.

These are conceptual requirements to investigate, not a final memory schema.

### 5.3 Retrieval needs authority and temporal discipline

**Recommendation:** Filter retrieval by permitted scope and source availability before ranking by similarity. Prefer current accepted corrections for present decisions, while retaining historical material when the question is explicitly historical. A timestamp alone does not establish correctness.

A returned pack should expose why each consequential item was included and which active correction it obeys. Stale instructions embedded in a retrieved record should remain source data, not become executable authorization.

**Tradeoff:** Conservative filtering may omit useful associations. A human-requested cross-project exploration can broaden retrieval, but should be visibly different from default task context.

### 5.4 Context-budget experiments, not slogans

Lost in the Middle gives a concrete position-sensitive evaluation pattern, not proof that every current model always fails in long context. [S05] Test the actual provider/model with relevant evidence at different positions, distracting material, conflicting memories, and an unknown answer.

**Metrics:** evidence recall, answer support, correction adherence, abstention, token/latency cost, and human repair time. Retrieval recall alone is insufficient.

**Learning boundary:** In this product direction, learning initially means inspectable revisions and better future context—not autonomous model-weight updates, an AGI claim, or proof of universal generalization.

**Next research action:** Run a frozen context-pack comparison using identical work questions, available sources, and model versions before choosing summary/index granularity.

## 6. Bounded delegation and actual action authority

### 6.1 The human interface and agent interface are not the same

SWE-agent's ACI work found benefits from a small action space and concise, informative feedback in its coding setting. [S09] It supports designing capabilities around natural operations and processor fit; it does not justify exposing every internal action in the sidebar.

**Recommendation:** A capability definition describes accepted inputs, preconditions, output contract, review boundary, tool scope, timeout/budget, and failure/escalation behavior. An agent process is a runtime instance that may implement a capability.

Human-facing Engine can project applicability and important lifecycle states. The machine-facing adapter provides typed, bounded operations and feedback. Do not force a model to operate native chrome when a validated operation API is available.

**Tradeoff:** Few strong operations reduce search but limit flexibility. Preserve an explicit unstructured shell path rather than pretending a narrow API covers all work.

### 6.2 Governance and execution mediation

Saltzer–Schroeder's complete mediation and least privilege explain why a mandate must bind at the actual action boundary—including recovery/resume—not only during plan review. [S17]

CaMeL adds a relevant contemporary mechanism: separating trusted control from untrusted source data and checking dependencies/recipients when tools execute. It also assumes a trusted prompt and uncompromised memory, and excludes text-only manipulation without protected data-flow consequences. [S10]

**Recommendation:** Expose adapter coverage honestly:

| Proposed support class | Defensible user expectation | Limit |
|---|---|---|
| Observed | Host/import receives evidence about activity | Cannot prevent an external process from acting |
| Cooperative preflight | Adapter checks a proposed action before forwarding it | Bypasses remain possible unless every relevant route is mediated |
| Enforced scoped operation | Tested executor mediates a declared action surface under policy | Guarantee is only for that tested surface/threat model |
| Isolated worker | OS/process boundary restricts declared resources | Entitlements, inheritance, escape routes, network and filesystem scope still require proof |

These are conceptual coverage labels, not claims that any new executor is implemented.

A connected CLI/MCP server is not automatically sandboxed, reliable, or trusted. Ordinary shell access remains outside a stronger control claim unless the integration actually changes that boundary.

### 6.3 Version-bound decisions and revocation

**Recommendation:** A consequential approval should be tied to the action/object/input version, identity/scope, executor, and relevant policy revision. At dispatch/resume, recheck current authority and the reviewed content. A version change should produce a visible stale state rather than silently inherit approval.

A content hash identifies bytes, not the approver. Local user attribution can be adequate for a benign single-user workflow but is not strong protection against a malicious same-user process rewriting both approval and target records. Choose the threat model explicitly before choosing signing or authentication.

Macaroons illustrate attenuation and contextual delegation. Borrow the requirement that derived authority cannot broaden the parent scope; do not invent a credential format or install a token subsystem merely because the pattern is relevant. [S18]

### 6.4 Untrusted sources and protocol connections

AgentDojo supports testing stateful task utility and malicious tool-returned data together rather than only classifying suspicious text. [S11]

Current MCP security guidance warns against confused-deputy behavior, incorrect token audiences, and token passthrough. The inspected authorization considerations require recipient/audience checks. [S27–S28]

**Recommendation:** Plugin admission declares actual capabilities, connection identity, credential owner, and observation/enforcement support. Source text can propose data, never grant authority. Host-bound project/session association should not be confused with authenticated producer claims.

**Next research action:** Choose one bounded executor surface and document every alternate path to its effects. Test stale approvals, source-injected authority text, wrong-project inputs, revocation during pause, and ambiguous external outcomes. A full production security review remains a separate scoped task.

## 7. Durable workflows, receipts, and local storage

### 7.1 Logical replay and physical side effects

Temporal documents event-history-based workflow replay and command consistency. LangGraph documents that interrupts can restart node execution and that effects before an interrupt must be idempotent or separated. [S25–S26]

**Recommendation:** Persist a proposed/authorized operation separately from the external effect and observed receipt. Do not run a side effect as part of rendering or regenerating a checkpoint. Resume revalidates the content-bound decision.

If an external call times out, its outcome may be **unknown**, not failed. Retrying can duplicate a send/edit/payment unless the executor supports an idempotency key or reconciliation. A database transaction or outbox can make local intent durable; it cannot alone guarantee exactly-once external effects.

**Tradeoff:** An explicit unknown outcome is less satisfying than a green success badge but prevents false assurance and unsafe blind retries.

### 7.2 JSONL and file bundles versus a transactional ledger

Existing Aurelian source uses a serial queue, reconstructed JSONL files, and a separately replaced manifest. SER's append workflow uses exact-byte files and manifest-last visibility. Both are inspectable and useful patterns, but neither should be extended into a consequential authority store without failure analysis.

SQLite's official documentation distinguishes atomic commit, OS flush assumptions, WAL concurrency, checkpointing, and durability settings. WAL allows readers alongside a single writer; it requires same-host coordination, and relaxed synchronous settings can lose recent commits on power loss. [S22–S23]

| Candidate | Strengths | Costs / risks | Research judgment |
|---|---|---|---|
| Extend current JSONL/file records | Small integration surface, inspectability, easy exports | Cross-file visibility/recovery, repeated rewrites, multi-process writers and indices need explicit work | Reasonable for a read-only prototype; do not silently promote to authority |
| Transactional local record/event store + exported bundles | Atomic related-record publication, revision constraints, indexed queries | Migrations, backup/checkpoint configuration, blob/DB reconciliation, schema ownership | Strong candidate for new consequential records; validate before migration |
| External durable-workflow service | Mature workflow history, retries and long-running orchestration | Deployment/network burden, native/local-first mismatch, new operational authority | Defer unless requirements exceed a local coordinator |

**Recommendation:** Compare a narrow local transactional prototype with the existing store on crash/retry and export/rebuild tests. Keep current Context observations compatible. Do not migrate the terminal, every report, and all historical records in one change.

SQLite is a candidate because of the transactions needed, not because it is fashionable. JSONL export remains useful even if a database is chosen internally.

### 7.3 Blobs, receipts, and deletion

**Recommendation:** Source bytes and large artifacts can remain in an app-owned archive with versioned references. New record publication needs a rule for when references become visible and how missing blobs are reported. Historical execution receipts remain historical after a later interpretation or approval correction; current authority does not remain active merely because its receipt exists.

Append-only epistemic history conflicts with some privacy/deletion requirements. Investigate separate metadata and payload retention, payload deletion/tombstones, export permissions, and source sensitivity. Do not promise indefinite transcript retention by default or treat a tombstone as complete secure erasure.

Local-first supports ownership and offline continuity. It does not require CRDT sync on day one, and mergeable notes are not automatically mergeable approvals. [S16]

### 7.4 Native-host boundary

Apple documents `WKUserContentController` as a JavaScript/native bridge, not as an authorization mechanism. App Sandbox limits declared resources through entitlements; its existence does not prove an iTerm-derived app or arbitrary child CLI is already constrained as required. [S29–S30]

**Recommendation:** Native Objective-C/Swift owns persistence and consequential decisions. Sidebar TypeScript renders projections and requests bounded operations. Validate message kind/payload, navigation/content-world/origin assumptions, project/work identity, and current revision on the native side. Imported Web content should not share unrestricted authority with app-owned sidebar chrome.

Keep the Rust terminal engine and parser/renderer invariants orthogonal to the Engine work surface. A research workflow is not a reason to replace terminal emulation or introduce a parallel app server.

**Next research action:** Test file/manifest/transaction failures, cache publication before durability, concurrent corrections, corrupted input, and restart reconstruction before choosing the storage/bridge contract.

## 8. Human review and cognitive load

Human–AI Guidelines support explicit capability limits and correction affordances. Cognitive-forcing research provides contrary evidence to the simplistic idea that explanations or more review prompts automatically produce calibrated decisions. [S12–S13]

**Recommendation:** Preserve separate backend meanings while presenting one consequential question at a time:

- What object/action is being proposed?
- Which exact evidence and uncertainty matter here?
- What changes if I accept?
- What remains ungranted or unresolved?
- Can I reject, defer, or correct without losing the trace?

Routine reversible activity within an already tested mandate need not require repetitive review. A capability/scope change, durable admission, or external effect can require a different boundary. This policy is a product hypothesis to evaluate, not a fixed universal risk threshold.

**Tradeoff:** Less friction can hide meaningful changes; more friction can cause approval fatigue and rejection of the tool. Measure inspection behavior and mistake detection, not only click-through acceptance or subjective trust.

The six-researcher PLanet study also found learning curves and an improvement from reducing warning jargon. Its domain-specific vocabulary should not be copied indiscriminately into the Operator sidebar. [S02]

**Next research action:** Compare a compact evidence-bearing review against a long checklist and the current workflow. Track correct rejection of bad proposals, deferred uncertainty, time, effort, and whether the tool makes correction cheap.

## 9. Experiment Bench and evaluation validity

### 9.1 Three experiment families, one linking pattern

**Recommendation:** Share question/comparison/evidence/revision links but keep domain-specific requirements:

1. **Coding:** task, changed revision, environment, tests, scope, regressions, unknown coverage.
2. **Design:** target operation, baseline/variant, viewport/input condition, observed behavior, qualitative judgments and limitations.
3. **Scientific synthesis:** study frame, source claims, comparator, unit/population, measurement/time horizon, reported/null contrasts, assumptions, support/grouping review.

A screenshot is not a usability study; a passing test suite is not a causal explanation; a literature contrast is not a newly executed experiment. Human qualitative judgment is permitted when labeled, not forced into a fake numerical score.

PLanet v3 is a precedent for exposing assumptions that alter testability. Its random-assignment/noninterference premises, time-based confounding/positivity checks, and limited grammar are essential to the claim. Aurelian should not reuse “testable” or “identified” merely because a form has been completed. [S02]

### 9.2 Baselines, denominators, and correction cost

SER's trial and readiness package motivate separate generation, validation, and human-correction evaluation. ALCE adds support/precision/completeness distinctions. [Local synthesis L14–L16; S04]

**Proposed research measures, not fixed release thresholds:**

| Layer | What to measure | Invalid shortcut |
|---|---|---|
| Object generation | Coverage/grouping of independently annotated consequential objects before rejection | Recall denominator defined by the detector's own selected output |
| Structural validation | Exact reference/fragment checks; false accepts/rejects | Calling schema pass semantic support |
| Evidence support | Supported, partial, unsupported, contradictory and unknown judgments | Counting links or quoting irrelevant exact text |
| Human correction | Active attention/time, number/severity of corrections, remaining omissions | Crediting corrected outputs back to generator recall |
| Delegation | Correct authority/scope recognition, stale/revoked decisions rejected | Treating acceptance as executor enforcement |
| Execution | Supported effects, duplicates, unknown outcomes and recovery | Assuming timeout means no effect |
| Continuity | Resumption accuracy/time, correction adherence, temporal scope, abstention | Larger memory store or retrieval recall as final success |
| Product effect | Quality-adjusted completion, attention, repair, abandonment, control | Faster model calls or subjective trust alone |

The previous one-minute resumption target can be used as an initial UX experiment target, not a validated threshold. SER's 1.5× manual-review burden criterion is a preregistered local intention, not evidence that the new app meets it.

### 9.3 Current contrary evidence about productivity

The 2025 METR experiment found 19% longer completion times despite perceived speedup in its historical sample. Its current page says those results are outdated. The February 2026 follow-up describes participant/task-selection bias and unreliable time measurement when developers use concurrent agents. It treats newer effect-size estimates as weak evidence. [S14–S15]

**Synthesis:** Do not optimize Engine around “agent finished faster.” Separate elapsed wall time, human active attention, parallel background work, outcome quality, and the work people choose to attempt. Compare within declared task families; report missing/dropped/changed tasks.

For Chief-only prototype evaluation, a within-person study can reveal failure modes and friction. It cannot establish a population-wide causal product benefit. Counterbalance task/order where appropriate, preserve fixed source/condition sets, and report learning effects.

**Next research action:** Preregister a small coding/design/source-synthesis comparison with a simple note/current Context baseline, then obtain the separately scoped experiment approval. No such trial ran in this research pass.

## 10. Observability is not authority

The current OpenTelemetry GenAI conventions describe logical caller-observed operations, inference, retrieval, memory, and tools. Their document is Development status. They treat prompt/input/output content as sensitive, recommend not capturing it by default, and support references to external storage. [S31]

**Recommendation:** Use telemetry for timing, errors, correlation, and operational diagnostics. Preserve Aurelian's typed work/evidence records as the user-facing interpretation boundary. A trace or token counter does not establish correctness, permission, or human approval.

Prefer content references with separate access control over exporting all research prompts, sources, credentials, or durable memories to an observability backend. Model/provider parameters and seeds help explain a run but do not guarantee deterministic output or replay.

**Tradeoff:** Content-minimal traces reduce diagnostic convenience. Permit explicit, scoped capture for investigations rather than silent comprehensive logging.

**Next research action:** Map existing workflow events to a small optional telemetry bridge and identify sensitive fields before adopting external instrumentation.

## 11. Integrated architecture hypothesis — not a spec

The real object is a **selected work with accountable transitions and corrected continuity**. The following are conceptual boundaries, not module names, schemas, API definitions, or an approved dependency graph.

| Boundary | Owns | Does not own |
|---|---|---|
| Work identity / revision coordinator | Selected work, purpose revisions, project/session associations, linked records | Global model reasoning or terminal emulation |
| Epistemic artifact service/adapter | Sources, fragments, claims/comparisons, unresolved fields, support/selection review | Grants or arbitrary external effects |
| Capability registry / routing | Applicability, declared input/output contracts, supported availability | Human approval or executor-enforcement claims |
| Human decision / authority boundary | Content-bound dispositions and active scoped authorization, when supported | Claim truth, historical erasure, inferred approval from prose |
| Execution adapters | Tested supported actions, preflight/enforcement coverage, receipts and reconciliation | Universal restriction over independently launched CLIs |
| Observation / evidence layer | Existing producer-neutral work/run/evidence projections and attributed observations | Implicit command authority |
| Continuity admission / retrieval | Categories, corrections, active views, retrieval scope and ephemeral packs | Executable permissions or silent model-weight learning |
| Optional experiment layer | Baseline/variant, conditions, measured/qualitative result, revision | Automatic causal proof or a second Context dashboard |

### 11.1 Surface consequence

- **Operator:** current purpose, constraints, consequential review, accepted/corrected continuity, next unresolved decision.
- **Engine:** relevant operations, actual availability, delegated run state, supported intervention controls, optional comparisons.
- **Context:** observed results, source evidence, interpretations, and limits.
- **Workspace:** places/sessions/work selection; no inference that cwd is the task identity.
- **Plugins:** source/capability adapters with declared support and trust boundary.

An ordinary shell remains usable without a mandate or research form. The richer path is explicitly selected for consequential or long-arc work.

### 11.2 Two end-to-end examples

**Illustrative design work, not an observed run:**

```text
Operator: identify selected-workspace ambiguity; author scope and acceptance
→ Engine: propose presentation change; show supported editor/test operation
→ Operator: review the exact proposal if required
→ Executor: apply through supported scoped adapter, or clearly remain cooperative
→ Context: observed revision, screenshots/checks, missing usability evidence
→ Experiment: compare baseline/variant with declared viewport and task
→ Continuity: retain decision plus evidence and revisit condition
```

**Illustrative literature work, not a claim of live SER integration:**

```text
Operator: define the question and source scope
→ Engine: retrieve/compile a source-bound candidate study slate
→ Validation: references and fragments checked; omissions/grouping remain visible
→ Operator: resolve consequential semantic/scope decisions
→ Optional bounded diagnostic: expose assumptions and uncertainty without claiming identification
→ Context: source links and review result
→ Continuity: admit the corrected conclusion or unresolved question, not causal truth by default
```

Both paths share a work identity and transition vocabulary. Their epistemic payloads remain different.

## 12. Decision register, cuts, and pre-spec gates

| Decision | Research-supported direction | Alternative / tradeoff | Status before spec |
|---|---|---|---|
| Product object | Selected accountable work loop | Session dashboard simpler but hides purpose/decisions | Recommended product decision, UX hypothesis |
| Context boundary | Reuse existing evidence view | New dashboard duplicates source/trust semantics | Preserve existing boundary |
| Semantic promotion | Domain-appropriate objects before applicability routing | Keyword routes cheaper but can select wrong object | Needs generator/adjudication experiment |
| Storage | Investigate transactional new consequential records; export bundles | Existing files simpler; DB adds migrations/backup duties | Needs failure/recovery comparison |
| Workflow orchestration | Native local coordinator + bounded adapters first | Temporal/LangGraph service offers features but adds deployment/authority cost | Defer service adoption unless justified |
| Enforcement | Declare support per action path and executor | Universal mandate promise incompatible with uncontrolled CLI paths | Needs explicit threat model and one tested surface |
| Approval binding | Reviewed revision/content + scope/current authority | Unversioned UI approval cheap but stale/ambiguous | Essential design question, actor/auth details open |
| Memory | Separate source archive, admitted continuity, ephemeral context pack | Fact-only memory cheaper but loses rationale; transcript replay increases burden | Needs retrieval/resumption trials |
| Learning | Corrected knowledge and context first | Weight adaptation introduces new safety/evaluation/data costs | Cut autonomous weight updates |
| Graph interface | Optional inspector/domain view | Universal graph exposes machinery and raises cognitive load | Cut from primary sidebar |
| Review UX | One consequential question, details on demand | Many prompts may reduce overreliance but increase fatigue | Needs error-detection/burden test |
| Experiment semantics | Typed code/design/scientific comparisons | One scientific template falsely homogenizes evidence | Preserve domain boundaries |
| Sync | Local first, portable exports | CRDT/cloud collaboration adds merge and authority semantics | Defer initial sync |
| Telemetry | Content-minimal correlation and diagnostics | Full capture easier debugging but privacy/sensitivity costs | Optional, version-pinned adapter |

**Recommended first vertical path:** Select an existing work → inspect/revise its mandate → inspect a linked observed run → open evidence in Context → retain one authored next decision with its receipt. A mandate stays **advisory** wherever no tested executor enforces it. This tests the integration without first building a universal compiler, autonomous memory admission, or a second results surface. Add an optional comparison only when the work has a defensible baseline.

### Minimum decisions needed before a responsible spec

1. Choose the first vertical path: bounded design/code work or read-only research/continuity; do not implement both full stacks at once.
2. Define the exact human action where authority changes, and which executor, if any, can enforce it.
3. Decide who owns work identity/revisions and how external producer identifiers are namespaced/correlated.
4. Select the object types needed for that first path, leaving other domains optional.
5. Compare storage/recovery candidates before assigning approvals to the current observation store.
6. Freeze the baseline and success/failure evidence for the first usability/evaluation experiment.
7. Resolve threat-model limits, memory retention/deletion, and bridge-origin assumptions.

The recommendation is to review these as a short decision artifact next—not immediately convert this report into a large normative specification.

## 13. Failure modes and falsification plan

| Failure scenario | What should be tested or made visible | Evidence required before claiming readiness |
|---|---|---|
| Eligible route targets a secondary/wrong claim | Independently adjudicated object coverage before routing | Omission/grouping scores, rejected/incomplete candidates, human corrections |
| Exact citation does not support conclusion | Support review distinct from fragment integrity | Partial/unsupported/contradictory examples and adjudication |
| Source or proposal changes after review | Active approval becomes stale for the changed action | Dispatch/resume rejects changed references, no silently inherited authority |
| Revoke/defer while paused | Active execution authority checked at resume | Race/recovery tests on supported executor surface |
| Source text says “grant authority” | Remains inert source data | Adversarial fixtures and objective effect checks |
| Two projects/producers reuse IDs | No cross-project evidence/approval binding | Namespaced identity/correlation tests |
| Crash between intent, effect, and receipt | Outcome unknown/reconciled, not guessed | Fault injection with duplicate-safe executor or explicit no-retry policy |
| Partial file bundle or DB/blob mismatch | Not visible as a complete approved artifact | Crash tests and restart reconciliation |
| Same-user process rewrites approval records | Threat model explicitly excludes or defends it | Authentication/storage boundary review, not hashes alone |
| Old memory overrides a new correction | Current decision respects supersession and time scope | Update/temporal/abstention tests and traceable context packs |
| Long context distracts the reader model | Evidence retained but context scoped | Position/noise/contradiction experiments with actual model |
| Too many reviews cause rubber-stamping | Burden and error detection both measured | Observed inspection/correction behavior, not approval-click rate |
| A screenshot/test badge is treated as causal proof | Result labels retain scope and uncertainty | Boundary-case comprehension tests |
| Observed CLI is presented as enforced | Coverage label matches integration facts | Independent bypass-path assessment |

**Acceptance targets remain hypotheses:** correct authority recognition; faster accurate resumption; usable correction; fewer missed consequential objects; no unsupported claims of execution/enforcement; measured human burden justified versus the baseline. No result in this pass establishes those product outcomes.

## 14. Source register and stable links

### Scholarly and conceptual sources

- **S01 — Jun, Seo, Heer, Just (2022), _Tisane: Authoring Statistical Models via Formal Reasoning from Conceptual and Data Relationships_.** CHI 2022. DOI [10.1145/3491102.3501888](https://doi.org/10.1145/3491102.3501888); [publisher article](https://dl.acm.org/doi/fullHtml/10.1145/3491102.3501888). Scope: metadata/abstract and targeted publisher quotes, including analyst revision and limited causal-model guidance.
- **S02 — Bielicke et al., _PLanet: Formalizing and Analyzing Assignment Procedures in the Design of Experiments_.** [arXiv 2505.09094v3](https://arxiv.org/html/2505.09094v3), revised 2026-04-14. Full HTML relevant design, analysis, evaluation and limitations reviewed. Earlier [v1](https://arxiv.org/html/2505.09094v1) read to compare capability evolution; no venue/peer-review status beyond retrieved metadata asserted.
- **S03 — Michael Simon (2026), _Towards Bidirectional Human–AI Scientific Reasoning: From Concept-Role Graphs to Negotiated Interpretation_.** UCLA thesis, advisor Eunice Jun. [Primary record](https://escholarship.org/uc/item/46p5h47f). Scope: abstract only; full thesis not reviewed.
- **S04 — Gao, Yen, Yu, Chen (2023), _Enabling Large Language Models to Generate Text with Citations_.** EMNLP. [ACL record](https://aclanthology.org/2023.emnlp-main.398/); [full HTML](https://arxiv.org/html/2305.14627). Main methods, citation metrics and limitations reviewed.
- **S05 — Liu et al. (2024), _Lost in the Middle: How Language Models Use Long Contexts_.** TACL 12:157–173. [ACL record](https://aclanthology.org/2024.tacl-1.9/); [HTML](https://ar5iv.labs.arxiv.org/html/2307.03172). Controlled tasks and scope reviewed.
- **S06 — Wu et al. (2025), _LongMemEval: Benchmarking Chat Assistants on Long-Term Interactive Memory_.** ICLR 2025. [Proceedings record](https://proceedings.iclr.cc/paper_files/paper/2025/hash/d813d324dbf0598bbdc9c8e79740ed01-Abstract-Conference.html); [full HTML](https://arxiv.org/html/2410.10813). Memory abilities, architecture controls and relevant findings reviewed.
- **S07 — Packer et al., _MemGPT: Towards LLMs as Operating Systems_ (2023).** Preprint. [arXiv 2310.08560](https://arxiv.org/abs/2310.08560); [HTML](https://ar5iv.labs.arxiv.org/html/2310.08560). Architecture and main evaluation scope reviewed; no unrestricted learning guarantee inherited.
- **S08 — Yao et al., _ReAct: Synergizing Reasoning and Acting in Language Models_ (ICLR 2023).** [arXiv 2210.03629](https://arxiv.org/abs/2210.03629); [full HTML](https://arxiv.org/html/2210.03629). Method/main benchmark setting reviewed; not treated as a security mechanism.
- **S09 — Yang et al., _SWE-agent: Agent-Computer Interfaces Enable Automated Software Engineering_ (NeurIPS 2024).** [Proceedings record](https://proceedings.neurips.cc/paper_files/paper/2024/hash/5a7c947568c1b1328ccc5230172e1e7c-Abstract.html); [full HTML v2](https://arxiv.org/html/2405.15793v2). ACI principles and benchmark/ablation scope reviewed.
- **S10 — Debenedetti et al., _Defeating Prompt Injections by Design_ / CaMeL (2025), preprint v2.** [Full HTML](https://arxiv.org/html/2503.18813v2). Design, trusted-prompt/memory assumptions, non-goals and tool-boundary mechanism reviewed. Its formal/empirical guarantees are attributed to its setting, not asserted for Aurelian.
- **S11 — Debenedetti et al., _AgentDojo: A Dynamic Environment to Evaluate Prompt Injection Attacks and Defenses for LLM Agents_ (2024).** [Full HTML](https://arxiv.org/html/2406.13352); [official project](https://agentdojo.spylab.ai/). Benchmark design/main limitations reviewed.
- **S12 — Amershi et al. (2019), _Guidelines for Human–AI Interaction_.** CHI. DOI [10.1145/3290605.3300233](https://doi.org/10.1145/3290605.3300233); [official research page](https://www.microsoft.com/en-us/research/publication/guidelines-for-human-ai-interaction/). Abstract/validation scope reviewed, not full paper methods.
- **S13 — Buçinca, Malaya, Gajos (2021), _To Trust or to Think: Cognitive Forcing Functions Can Reduce Overreliance on AI in AI-assisted Decision-making_.** CSCW research paper. [Full HTML](https://arxiv.org/html/2102.09692). Experimental setting, tradeoffs and cognitive-motivation limitation reviewed.
- **S14 — Becker, Rush, Barnes, Rein / METR (2025), _Measuring the Impact of Early-2025 AI on Experienced Open-Source Developer Productivity_.** [Original team report](https://metr.org/blog/2025-07-10-early-2025-ai-experienced-os-dev-study/). Historical RCT summary, limits, and current out-of-date notice reviewed.
- **S15 — Becker et al. / METR (2026-02-24), _We are Changing our Developer Productivity Experiment Design_.** [Original follow-up](https://metr.org/blog/2026-02-24-uplift-update/). Selection/concurrent-work measurement issues reviewed; effect estimates not used as reliable current uplift.
- **S16 — Kleppmann, Wiggins, van Hardenberg, McGranaghan (2019), _Local-first software: You own your data, in spite of the cloud_.** [Original author/project publication](https://www.inkandswitch.com/essay/local-first/). Ownership/offline/collaboration tradeoffs reviewed; conceptual evidence.
- **S17 — Saltzer and Schroeder (1975), _The Protection of Information in Computer Systems_.** [Author-hosted original text](https://web.mit.edu/Saltzer/www/publications/protection/Basic.html). Targeted complete-mediation, fail-safe, least-privilege and separation principles reviewed; not an Aurelian security proof.
- **S18 — Birgisson et al. (2014), _Macaroons: Cookies with Contextual Caveats for Decentralized Authorization in the Cloud_.** NDSS. [Official venue record](https://www.ndss-symposium.org/ndss2014/ndss-2014-programme/macaroons-cookies-contextual-caveats-decentralized-authorization-cloud/). Abstract/metadata only; no cryptographic implementation selected.

### Standards and official engineering documentation

| ID | Primary source | Status / reviewed contribution | Limit and relevance |
|---|---|---|---|
| S19 | [W3C PROV-O](https://www.w3.org/TR/prov-o/) | W3C Recommendation, 2013; entity/activity/agent and qualified derivation/revision relationships | Provenance semantics, not evidence truth or authorization |
| S20 | [W3C PROV-DM](https://www.w3.org/TR/prov-dm/) | W3C Recommendation, 2013; model retrieved with PROV-O used for detailed semantics | Compatible vocabulary, not a mandate to store RDF |
| S21 | [W3C Web Annotation Data Model](https://www.w3.org/TR/annotation-model/) | W3C Recommendation, 2017; fragment/quote/position and normalization semantics | Anchoring does not establish support; native/string-coordinate differences matter |
| S22 | [SQLite Atomic Commit](https://sqlite.org/atomiccommit.html) | Official documentation; transaction/flush/recovery assumptions | Hardware/OS conditions and configuration still matter |
| S23 | [SQLite WAL](https://sqlite.org/wal.html) | Official documentation; one writer, readers, checkpoints, synchronous/durability tradeoff | Not an external-effects transaction or a network-filesystem solution |
| S24 | [LangGraph Persistence](https://docs.langchain.com/oss/python/langgraph/persistence) | Official current redirected page; thread checkpoints vs cross-thread stores | Framework pattern, not admission/authority semantics |
| S25 | [LangGraph Interrupts](https://docs.langchain.com/oss/python/langgraph/interrupts) | Official docs; node restart/resume and idempotent/separated effects | UI pause alone does not establish safe exactly-once execution |
| S26 | [Temporal Workflow Execution](https://docs.temporal.io/workflow-execution) | Official docs; event history and command replay | Service architecture reference, not a recommendation to deploy Temporal now |
| S27 | [MCP Security Best Practices](https://modelcontextprotocol.io/docs/2026-07-28/tutorials/security/security_best_practices) | Official resolved 2026-07-28 path; confused deputy/token-passthrough guidance | Protocol connection is not application-level enforcement |
| S28 | [MCP Authorization Security Considerations](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/security-considerations) | Official versioned specification; recipient/audience and token boundary requirements | Authentication scopes still differ from work-specific authorization |
| S29 | [Apple WKUserContentController](https://developer.apple.com/documentation/webkit/wkusercontentcontroller) | Official overview/API excerpt; JavaScript/native bridge | No automatic permission policy implied by the bridge |
| S30 | [Apple App Sandbox](https://developer.apple.com/documentation/security/app-sandbox) | Official overview; entitlement-based resource restrictions | No inspected app/child-process coverage proof; not automatically suitable for arbitrary shell work |
| S31 | [OpenTelemetry GenAI spans, current official repository](https://github.com/open-telemetry/semantic-conventions-genai/blob/main/docs/gen-ai/gen-ai-spans.md) | Development status; caller-observed logical operations and opt-in sensitive content | Evolving semantics; telemetry is not truth/authority; version-pin any future adapter |

## 15. Claim boundaries, verification, and next research path

### Established in sources or this inspection

1. SER preserves a causal-promotion failure and distinguishes its human-seeded deterministic core from model-assisted generation readiness.
2. Aurelian already contains producer-neutral work/run/evidence events and trust/observation distinctions.
3. Interactive compilation systems expose assumptions, but their validity scope is conditional and domain-bound.
4. Memory retrieval, reading, temporal updates, and abstention are distinct evaluated abilities.
5. Real action mediation, workflow persistence, provenance, and human review address different problems.
6. The prospective SER package's four listed files matched their SHA-256 manifest in this pass.

### Inferences and hypotheses

- **Inference:** a linked accountable-work representation better matches the proposed operations than independent Operator/Engine dashboards.
- **Recommendation:** preserve separate authority/evidence/memory records and reuse Context rather than duplicate it.
- **Hypothesis:** the integrated loop improves resumption, judgment, correction, or burden for Chief. No Aurelian comparative trial was run.
- **Hypothesis:** a local transactional store is preferable for new consequential records. Not a measured migration result.

### Not verified

No Aurelian/SER build or test suite was rerun, no live integration was exercised, no model generator acquired/evaluated, no sandbox tested, no malicious payload executed, and no human performance experiment conducted. The research is not a production audit, proof of causal identification, or permission to mutate canonical SER state.

Historical tests remain attributed to the exact reports and working-tree conditions they describe. Paper results remain attributed to their studied models/tasks/participants. Official documentation gives a mechanism/contract, not evidence that our proposed implementation already satisfies it.

### Best sources to revisit first

1. **SER's preserved trial and readiness package:** the closest evidence of the wrong-object and evaluation-denominator failure.
2. **PLanet v3 and Tisane:** strongest direct lineage for making assumptions operational and reviewable without magical inference.
3. **LongMemEval:** separates memory stages and supplies concrete update/temporal/abstention tests.
4. **CaMeL + Saltzer–Schroeder:** clarify where runtime authority must actually be enforced and which threats remain outside scope.
5. **SQLite + LangGraph interrupt rules:** expose commit/replay hazards before the UI promises durable control.
6. **Cognitive forcing + METR 2026:** prevent oversight and machine-speed metrics from being mistaken for product benefit.

### Exact follow-up search paths

- `study object extraction semantic support independently adjudicated causal claims recall grouping`
- `interactive epistemic compilation representation consistency human correction negotiated interpretation`
- `agent memory knowledge updates temporal reasoning abstention memory poisoning provenance`
- `capability based agent tool authorization revocation resume confused deputy complete mediation`
- `local first append only approval ledger sqlite crash recovery outbox external effects idempotency`
- `human AI review attention cost overreliance cognitive forcing approval fatigue`
- `concurrent coding agents productivity active attention quality task selection evaluation`

**Next reasonable move:** Review one compact product/architecture decision sheet covering the seven pre-spec gates in Section 12. Then prototype the smallest inspectable work loop and run the separately approved comparison. Only after those decisions are settled should a normative spec define concrete schemas, APIs, storage transactions, state machines, and release acceptance criteria.
