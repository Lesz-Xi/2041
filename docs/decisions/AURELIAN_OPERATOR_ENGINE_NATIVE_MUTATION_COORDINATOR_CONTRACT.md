# Operator + Engine — native mutation coordinator contract

## 1. Status, authority and source baseline

**Status: fixture-v1 candidate accepted for isolated implementation; synchronous vertical slice PARTIAL, complete runtime acceptance pending.** Chief authorized “Contract first,” the whole-workstream TODO and B01–B05 review, then accepted M06 and authorized actual API-red/isolated implementation with “Authorized. Proceed thoroughly.” Section 11 records the selected design/scope; the [implementation checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md) records the actual synchronous subset and remaining async/export/lifecycle/proof gaps. The preceding four-codec-check review remains historical; it was not coordinator acceptance. Publication and production enablement retain separate gates.

Baseline: remote `Lesz-Xi/2041` main at `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c`, tree `8344eda03db6a108ded679af74a84123545252cc`. [PR #7](https://github.com/Lesz-Xi/2041/pull/7) and its [main push run](https://github.com/Lesz-Xi/2041/actions/runs/37246120942) establish a matching hosted build/test gate, not this proposed capability. The original dirty checkout is excluded. The [master TODO](../plans/AURELIAN_OPERATOR_ENGINE_TODO.md) owns current sequencing; the [integration plan](../plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md) and [specification](../specs/AURELIAN_OPERATOR_ENGINE_SPEC.md) retain their accepted product boundaries.

This increment remains an isolated, background-only native fixture protocol. No ordinary app roots, source content, credentials, live windows or active sessions are test targets.

## 2. Existing facts and the missing join

| Source | Established behavior | Not established |
|---|---|---|
| `ContextRecoveryAuthority.swift`, `recordIntent`, `reserveEffect`, `recordOutcome` | Durable metadata CAS; denial before modeled reservation; bounded unresolved intent; modeled committed/rejected/unknown outcomes | Effect execution authorization, actual body mutation or independently verified effect evidence |
| `ContextDurableObservationAdmission.swift`, `deleteSourcePayloads` | One observation-ledger CAS revokes a native-fresh namespace and removes its histories; deleted marker supports no-write retry | An operation-bound receipt identifying which coordinator command committed the change |
| Same file, `source`, `capture`, `withAdmittedObservation`, `envelopes`, `export` | Native membership/namespace checks; original-byte capture; scoped export | An integrated check against recovery-authority denials while cleanup has not completed |
| `ContextAuthoredWorkStore.swift`, `submit`, `associatedWork`, selected reads/export | Exact authored receipts, optimistic conflicts, observation admission and bounded selected publication | Integrated recovery-authority fencing across direct/replayed/cached/exported paths |
| `ContextCheckpointBackup.swift`, `capture`, `assessRestore` | Observation→authored pair reservations; historical closure; exact-current diagnostic | Restore permission or current eligibility of a historical pair |

The [authority checkpoint](AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CHECKPOINT_2026-10-03.md) names this coordinator/read-overlay boundary explicitly. These deliberate prototype limits are not a claim that production is currently protected by this protocol.

## 3. Representation decision

**Raw situation:** a privacy decision must stop eligible use before physical cleanup, and a restart must distinguish an operation that committed from one that did not or cannot be proved.

**Current encoding:** separate authority statuses plus independent store state. This is a lossy model of actual execution: two effects can produce identical final bytes, and `payloadsDeleted` does not identify the actor/request that caused deletion.

| Encoding / type | Cheap operation / exposed invariant | Hidden distinction / cost |
|---|---|---|
| Wrapper that checks authority, then calls deletion — homomorphic status summary | Small patch; convenient happy path | Check/use and publication races; direct/export paths bypass it; changed hashes cannot attribute an effect |
| **Linked native effect identity, same-CAS receipt and publication fences** — exact task-relevant evidence plus a homomorphic bounded result | Exact replay and outcome lookup; denied scope remains denied independently of cleanup | More persistent metadata, cross-store reconciliation and lock-order proof; not one atomic multi-store commit or a full-history isomorphism |
| Unified authority+content transaction — information-preserving for selected committed fields, not all external effects | Potentially one commit boundary | New schema/backend coupling, migration and lock model; abandons the bounded incumbent-store experiment; filesystem/provider effects still would not become atomic |

| Pearl criterion | Wrapper/current summary | Linked evidence protocol | Unified transaction |
|---|---|---|---|
| Distinctions preserved | Intent status, not operation attribution | Intent, denial, effect identity, receipt and unknown remain separate | Selected fields commit together; external effects still separate |
| Invariant visible | Only last observed status | Denial precedes effect; only exact receipt justifies attribution | Atomic selected state if backend design proves it |
| Processor fit | Easy caller code, weak persisted boundary | Fits incumbent exact-CAS/readback operations | Requires a different schema/transaction owner |
| Search reduced | Must infer cause from changed state | Exact effect/receipt lookup instead of hash guessing | Lookup is simple after costly conversion |
| Irrelevant detail omitted | Also loses necessary cause evidence | Body text excluded from receipt, retained only in content semantics | Avoid excessive authority/content coupling |
| Factorization / conversion cost | Low conversion; failure states entangled | Privacy denial and cleanup outcomes separated; versioned managed envelopes/fences | High migration cost; prototype boundaries reopened |

**Recommendation:** use the linked receipt protocol for the fixture slice. Preserve exact operation/scope/receipt distinctions, while reducing the public result to bounded states. Avoid inferring causation from a status or digest. Search becomes an exact receipt lookup and postcondition validation, not a guess about why data changed. Reject the wrapper-only alternative; defer a unified schema to production storage review.

**Cut:** general executor, multiple mutation kinds, live app wiring, production authority provider, restore activation and migrations. **Tradeoff:** conservative unavailability and additional metadata instead of a false Saved/Deleted/Protected acknowledgment. Switch representation only if measured reconciliation/locking complexity justifies a separately reviewed schema change. Verify through MC01–MC28 below, not through the elegance of this table.

## 4. First operation and identity

Proposed v1 operation: **delete all payloads for exactly one native-fresh observation namespace**. Revoke-only, authored-record deletion, project removal and general data changes are unsupported operation kinds in this slice. A `.retireNamespace` authority intent is not, by itself, a choice between revocation and payload deletion.

A trusted native command binds a versioned operation kind, native lineage/owner incarnation, request ID, authority intent ID, stable reserved effect ID, registered project ID, namespace ID, exact command fingerprint and starting authored/observation checkpoint identities. Backend selection and roots come from the native fixture owner, never Web/producer/archive fields. Command bodies contain no observation text, producer work/run IDs, file locators or arbitrary executable callbacks.

Freeze and hash canonical command bytes once. Same request ID and exact bytes means reconciliation/replay; changed kind, scope, owner or content under that ID rejects. No UUID/title/cwd equality imports lineage. Existing opaque metadata bindings remain metadata-only. Any future executable permit must be a distinct, file-private native capability with an explicit issuer, consumer and one-operation scope; ordinary reopen does not turn an old binding into fresh permission.

Proposed receipt evidence in a separately versioned managed envelope is bounded to **64 entries and 256 KiB encoded receipt metadata**, with no eviction or identity recycling. The incumbent total-ledger limit remains separate. Capacity is validated before accepting an intent; insufficient metadata capacity must not be reported as an accepted privacy decision. These are fixture limits, not production policy, global memory bounds or fairness guarantees.

## 5. Required effect evidence

**Design requirement, not existing API:** publish a content-free, typed operation receipt in the **same observation-ledger CAS** that installs the namespace tombstone and removes every target envelope/history. Reuse the incumbent checkpoint backend; do not create a second body repository.

The receipt binds command fingerprint, request/intent/effect IDs, native lineage/incarnation, project/namespace, exact starting observation digest and the validated deletion postcondition. Do not embed a digest of the final enclosing ledger inside itself: compute that checkpoint digest externally from persisted readback. Link the computed pair digests to the exact receipt when reporting an outcome to authority.

Receipt presence requires a valid native-fresh revoked/payload-deleted tombstone and zero target histories. Preserve other namespaces, original bytes, authored records, receipts and historical aliases. Corrupt or mismatched receipt/tombstone combinations reject. A matching atomic receipt establishes this operation's committed mutation; the deletion marker alone establishes only final state, not attribution.

An already-deleted namespace without this receipt is an explicitly **already-deleted/unattributed** precondition or inconsistent evidence, not permission to mint a backdated success receipt. Never “repair” evidence by reinitializing authority or recapturing old content. B01 now selects a separately versioned managed envelope, not an unknown additive field in incumbent v1; Section 11 fixes compatibility, bounds and validation obligations before implementation. Old tools must not silently erase new receipts or reopen a managed root as an unfenced production client.

## 6. Ordering and result semantics

1. Open existing valid authority and incumbent content stores using independently supplied native registration and trusted, distinct fixture roots. Explicit fixture initialization is separate from ordinary reopen.
2. Validate command, owner, capacity, scope, namespace origin, starting pair and receipt absence/replay. No effect on missing/corrupt authority, invalid namespace, legacy origin or changed ID reuse.
3. Durably record the exact privacy intent/denial. Verify current persisted authority after lost acknowledgment before proceeding. Accepted denial becomes authoritative for affected eligible use before effect reservation or cleanup.
4. Obtain the metadata reservation. Lost acknowledgment yields reconciliation, not a second reservation or an executable grant.
5. Under the reviewed native effect protocol, publish deletion plus receipt by incumbent exact CAS. On conflict, preserve the independent writer; never overwrite a newer ledger merely to force cleanup.
6. Read and validate persisted receipt, tombstone and current source pair. Only operation-bound proof permits a committed outcome. Unknown stays unknown. Finalized outcomes cannot change on replay.
7. Record the supported authority outcome and expose a content-free result. Lost outcome acknowledgment is reconciled by exact intent/effect/receipt identity.

| Evidence | Coordinator result obligation |
|---|---|
| Matching receipt + validated postcondition/readback | Reconcile committed; do not invoke deletion again |
| No receipt + exact starting state before any durable intent | Reject without a local commit; no accepted denial is claimed |
| Durable intent but no effect reservation | Reconciliation reports pending-unreserved; current core cannot finalize it without a new transition. Do not mint a reservation merely to clear it |
| Reserved effect, no receipt, exact starting state after reopen | Reconciliation may record rejected-with-no-local-commit under the shared gate. Preserve denial; same-ID replay never executes. A later fresh deletion command needs explicit native confirmation |
| Changed bytes without matching receipt; wrong lineage; unexplained tombstone | Unknown/inconsistent; deny affected use and block certification |
| Unrelated writer changed the pair | Preserve that data. If existing `rejected(startingCheckpoint)` cannot truthfully represent the result, leave unresolved; do not fabricate unchanged digests or advance authority over unmanaged changes |
| Missing/unavailable authority or receipt evidence | Fail closed; do not reconstruct permission from a historical backup |

A cleanup failure never retracts an already persisted denial. Cancellation/close/deadline before admission may deny work; after a store write is reserved, the actual committed/rejected/unknown store outcome wins over cancellation. No thread cancellation claims to preempt SQLite/filesystem calls. No automatic scheduling or unbounded retry loop is introduced.

## 7. Denial overlay and route inventory

All **supported current-use routes** into managed fixture roots must participate; a coordinator facade alone is insufficient. Ordinary independently reopened store objects must either join the same persisted authority/fence or be rejected for managed roots. Raw backend inspection is a trusted maintenance/test capability, not an ordinary payload API; this is not protection against a hostile process with filesystem access.

| Route to inventory/test | Obligation after accepted namespace denial |
|---|---|
| Source handle resolution, capture, exact capture replay, old/reopened handles | No eligible target payload publication or new capture |
| `envelopes`, cache reuse, copied results awaiting publication | No new target payload publication linearizes after denial; overlapping reads may have published before it. Owned pending slots invalidated; previously delivered copies cannot be recalled |
| `withAdmittedObservation`, new authored association, `associatedWork` | No renewed current admission; association outcome distinguishes unavailable evidence from historical authorship |
| Authored exact receipt replay, selected pages, asynchronous slot publication | A prior authored receipt is historical acknowledgment only; no refreshed source eligibility. Preserve independently authored bodies/history; namespace deletion is not authored deletion |
| Current observation export and derived current context | Deny export containing target bytes until a validated permitted projection exists; do not serialize an unfenced old cache |
| Current backup publication/certification and restore preflight | Denied payload cannot become a newly eligible recovery point. Private readback for reconciliation is non-publishing. Historical inspection is not certification or activation |
| Direct calls, independent instances, same-root reopen | No alternate ordinary API bypass; missing authority cannot select the old unfenced path |

Previously published backups/exports, consumer copies and authored copies may retain sensitive content. No secure erasure, remote deletion or retroactive recall is claimed. Historical inspection remains explicitly diagnostic and separately controlled; it cannot issue an admission token or ordinary current projection.

**Publication requirement:** define the denial's linearization point and hold an enforceable persisted fence through final payload/association publication. A check→read→check sequence with a gap before publication is not sufficient. Independent-instance races must prove the fence, not just local cache invalidation. Already delivered copies cannot be recalled.

## 8. Concurrency, lifecycle and privacy limits

Reuse the authority core's one-unresolved-intent bound. No global throughput guarantee follows. Native reads, hashing and writes remain background-only. Trusted synchronous clock/fault seams stay bounded and non-reentrant; witness/provider callbacks and destination I/O stay outside backend reservations.

Preserve observation→authored order for pair capture. Preserve existing store→window metadata ordering and never hold window metadata locks across I/O. Do not call high-level store/admission/editor/window lifecycle APIs inside backend reservations to manufacture atomicity. Section 11.2 supplies the candidate lock/reservation/publication map and conditional no-cycle argument. Measured holds, actual cross-process fencing and no-cycle/race execution remain prerequisites to runtime acceptance, not accomplishments of this document.

Unrelated reads should remain available where the proved fence permits them. New writes during an unresolved effect need a declared admission policy; this draft does not silently adopt production scheduling. Managed-root bypass, root aliases/rebinding, receipt loss and independently detected rollback fail closed. Physical identity and hashes do not authenticate hostile filesystem changes or portable lineage. Diagnostics contain bounded states/IDs only, never source bodies, event digests used as tracking identifiers, raw locators or secrets.

## 9. Acceptance matrix — planned, not executed

Each applicable case must run against **bundle and SQLite**, with fresh owned roots and explicit fixture completion accounting. MC numbers are contract-local and do not renumber specification T01–T18. Maps chiefly to T04, T07, T12–T15, T17 and R20–R24, R26–R29, R32–R42, R47.

| ID | Required proof |
|---|---|
| MC01 | Exact native command schema/fingerprint, Unicode/size/bounds, unsupported operation rejection |
| MC02 | Foreign project/namespace/owner/lineage and unqualified legacy namespace reject without effect |
| MC03 | Same-ID exact replay read-only; changed-body/kind/scope reuse rejects |
| MC04 | Durable intent denial visible before reservation; interruption before intent commit grants nothing |
| MC05 | Intent committed then process death before cleanup: reopened source/capture/envelope/admission routes deny |
| MC06 | Reservation before/after commit and lost acknowledgment: no second reservation or implicit executable permit |
| MC07 | Target-only deletion and same-CAS operation receipt; unrelated/authored state unchanged |
| MC08 | Fault before effect CAS: no receipt or deletion; accepted denial survives |
| MC09 | Effect CAS committed with lost acknowledgment: matching readback reconciles committed without another deletion publication |
| MC10 | Death after effect before authority outcome: exact receipt reconciles on independent reopen |
| MC11 | Outcome CAS lost acknowledgment: exact final replay read-only; changed final result rejects |
| MC12 | Independent writers conflict without lost data; unexplained changed pair stays unresolved, never false rejection/success |
| MC13 | Receipt removed/mismatched or tombstone unexplained: no attribution from final hash/marker |
| MC14 | Missing/corrupt/unsupported/rebound authority/content/receipt evidence fails closed; no empty reenrollment |
| MC15 | Old handles, direct ordinary store calls and independent same-root reopen cannot bypass denial |
| MC16 | Warm cached envelopes and pending async publications race with denial; final publication fence wins |
| MC17 | Managed association lookup/admission diagnostics race with denial, with unaffected positive controls; exact old authored receipt cannot renew admission. Effectful new association writes are unsupported in managed v1, not demonstrated as integrated |
| MC18 | Current exports/derived context cannot disclose denied observations while cleanup is rejected/unknown |
| MC19 | Current backup publication/certification rejects denied payload; current preflight is not activation |
| MC20 | Rejected cleanup leaves denial; unknown blocks certification and conflicting new intent |
| MC21 | Old backups/authored copies remain explicitly historical; no secure-erasure or automatic-copy deletion claim |
| MC22 | Main-thread rejection and bounded metadata/queue behavior; diagnostics content-free |
| MC23 | Cancellation/close/deadline before vs after reserved effect: actual store outcome preserved |
| MC24 | Receipt/intent counter overflow and capacity rejection before publication; no silent eviction/recycling |
| MC25 | Two independent coordinator clients for one exact effect: at most one new receipt/deletion commit, conflicts/replays explicit |
| MC26 | Repeat namespace deletion with another command ID cannot backdate attribution or revive a source |
| MC27 | Lock-order/publication-race proof, bounded holds and reentrancy rejection; no high-level calls under backend reservations |
| MC28 | Regression: incumbent authored/admission/host/selected-read/backup/retention/authority suites and final hosted build/source parity |

Required compiling sensitivity variants independently remove: (S1) denial-before-effect, (S2) direct-path authority fence, (S3) final publication fence, (S4) same-CAS receipt binding, (S5) proof-required outcome reconciliation, (S6) native owner/scope validation. Each must fail its intended assertion, not merely fail to compile or hang. Record failed runs and harness corrections. SIGKILL tests are process-interruption evidence, not power-loss certification.

The B01–B05 document-review checkpoint planned API-red and executed no coordinator case or guard variant. Subsequently authorized initial XCTest API-red and the synchronous fixture subset are now recorded in the [implementation checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md). Async final-publication API/proof, the complete MC matrix and S1/S3 remain pending; do not backdate this evidence into the earlier review.

## 10. Reviewed decisions and delivery gate

- **B01 — Receipt schema:** SELECTED at design level: separate managed envelopes, canonical command/receipt fields and full physical-byte CAS; old v1 decoders must reject managed roots. No final-ledger digest inside its own receipt.
- **B02 — Publication and lock protocol:** SELECTED candidate: shared outer gate acquired before store locks, explicit lexical native access context, no backend re-entry and a fixed publication point. Its implementation, full route coverage and runtime no-cycle/race proof remain MC15–MC17/MC27 obligations.
- **B03 — Resume policy:** SELECTED: no automatic or same-ID resumed execution. Matching evidence reconciles; reserved/no-receipt/exact-start can finalize rejected; unreserved intent remains explicitly pending because the incumbent core has no safe abort transition.
- **B04 — Concurrent drift:** SELECTED: unknown/inconsistent on unexplained drift, including a matching receipt with changed non-target state. Preserve source data and current core semantics; no general merge/rebase amendment.
- **B05 — Route ownership:** SELECTED with explicit scope amendment: managed v1 executes deletion and supports gated reads/admission diagnostics; other writers, app-host wiring and certification are unsupported. Full integration stays in the master TODO, not checked off by refusal alone.

These are reviewed design selections, not independent human review or runtime acceptance. Candidate API v1 is fixed in Section 11 so future red tests have an exact target; changes require an explicit contract amendment. M06 scope/API acceptance and isolated implementation authorization have since been granted; M08–M14 remain partial/open. A green codec probe or synchronous fixture subset does not close the complete MC matrix or production gates.

Delivery sequence: Section 11 candidate acceptance → actual API-red XCTest → isolated one-operation implementation → both-backend fault/reopen/conflict/sensitivity evidence → complete current-use publication surface/regressions/hosted CI → independent reviewed checkpoint/coverage delta. The synchronous subset and selected-read final-publication fixture increment are delivered (see the [final-publication checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md)); current export/backup completion, complete MC acceptance and matching hosted verification remain open. Preserve the original 38-case authority specification/historical evidence. P0/P1 remain partial and all six release gates remain pending.

## 11. Fixture-v1 candidate freeze — selected design, not executable code

### 11.1 B01: managed envelopes and exact proof fields

Choose three distinct outer schemas: `aurelian.fixture-managed-authored.v1`, `aurelian.fixture-managed-observation.v1`, and `aurelian.fixture-managed-authority.v1`. Reuse incumbent bundle/SQLite checkpoint files and durability/CAS, but store an envelope containing the exact incumbent inner payload bytes. New managed adapters explicitly unwrap/validate; ordinary v1 codecs reject the outer schema instead of dropping receipt fields. No existing live/unmanaged root is converted. Fixture construction is explicit and returns an owner only after all three roots/gate/registration/bindings validate; reopen never initializes missing members.

The [codec characterization](../evidence/operator-engine-foundations/mutation-contract-codec-review.json) compiled unchanged native source. Four checks establish that both actual v1 codecs drop an unknown receipt field on round-trip and reject a changed same-shape schema. This motivates versioning; it does not test a new envelope/adaptor implementation. A verification recompile first hit an Xcode-compiler/CommandLineTools-SDK mismatch; its failure was retained, then the probe compiled and ran with the matching Xcode SDK. Neither compile attempt is API-red.

Envelope fields are fixed: schema/domain, lineage, owner incarnation, root-set fingerprint, canonical decimal UInt64 envelope sequence, inner payload bytes/digest, and the domain's bounded metadata map. All fields are allowlisted; managed decoding requires exact canonical encoding and cross-field validation, not synthesized unknown-field tolerance. Sequence/size overflow rejects before publication. Bound each decoded inner payload to 32 MiB and each physical checkpoint to the incumbent 64 MiB; retain existing backup raw/encoded ceilings separately. Base64/validation copies and backend allocation mean these are not global peak-memory guarantees.

Authority metadata stores exact command bytes/fingerprint keyed by request ID. The command record and corresponding core intent/denial must publish in one physical authority CAS. It is not an independently written command journal. Core owner/incarnation, intent kind/scope, effect ID and status must agree with that record. Preserve the existing authority model's revision/coverage semantics; envelope sequence is a distinct physical-format counter, not a renamed authority revision.

Canonical command fields: schema `aurelian.fixture-namespace-deletion.command.v1`, kind `deleteObservationNamespacePayloads`, request ID (= intent ID), native lineage/incarnation, project/namespace UUIDs, root-set fingerprint, expected authority revision and exact starting physical authored/observation digests. Stable UUID strings and decimal versions use the existing native encoders. Ephemeral client identity and a not-yet-reserved effect ID are excluded from the durable command fingerprint. The reservation later binds its one effect ID to this command; no new fingerprint is minted on replay.

Observation receipt fields: receipt schema, command fingerprint, request/intent/effect IDs, lineage/incarnation, project/namespace, root-set fingerprint, starting physical pair digests, before/after observation envelope sequence and `preservedProjectionDigest`. Deletion plus this receipt is one observation CAS; existing receipts are never silently evicted. Limits remain 64 entries/256 KiB encoded receipt metadata. No original bodies, event IDs or locators belong in the receipt.

`preservedProjectionDigest` hashes the canonical non-target observation state, prior receipt map, fixed root metadata and target namespace metadata other than the two allowed deletion flags. It excludes target histories and the newly added receipt, avoiding a self-reference. Readback requires exactly the allowed flag change, zero target histories, one new matching receipt, sequence advanced once, unchanged authored physical bytes, and an equal preservation digest. The final observation physical digest is computed externally for the authority outcome. This is a trusted native operation proof, not authentication against a hostile disk writer.

Managed adapters must preserve whole-envelope CAS: an inner digest alone cannot be remapped to a newer physical envelope. A lexical read stamp binds inner and physical bytes; CAS consumes that exact physical stamp or conflicts. Pure existing reducers/validators may be reused, but a facade that unwraps arbitrary bytes and calls ordinary methods without access-context enforcement is forbidden.

### 11.2 B02: outer gate, acquisition order and publication

One stable `native-mutation.lock` in the native-owned authority root governs the exact three-root fixture set. Explicit fixture creation uses an exclusive new file with mode 0600. Open validates root ownership/type, distinct/non-overlapping roots, backend selection and root/gate physical bindings. Gate handles use close-on-exec/no-follow semantics; missing/rebound/aliased gate files deny rather than creating a replacement or following an archive-supplied path. Bundle checkpoint inode replacement remains normal backend publication; SQLite retained-file rebinding retains its stricter checks. These checks are native ownership diagnostics, not hostile-filesystem authentication.

All managed entries are background-only. Acquire an exclusive nonblocking file gate **before** local store/admission/host-validation locks. Busy returns a content-free result without accepting an intent; there is no implicit retry/queue or new fairness claim. A private lexical `NativeManagedAccessContext` binds owner/client/thread, active gate identity and native roots. Never expose, serialize, retain past release or reacquire it from a nested store callback.

Candidate acquisition map:

| Path | Allowed order |
|---|---|
| Authority read/intent/reservation/outcome | Gate → authority backend operation → release backend; no content reservation held |
| Observation current read | Gate → observation mutex → observation backend read/reservation → release backend → fixed publication |
| Authored current read/association lookup | Gate → authored mutex → observation mutex when needed → observation backend → authored backend when nested → release backend reservations |
| Selected page publication | Gate → validate captured authority/root/source stamps → authored mutex/backend reservation → ticket → slot; no window lock or consumer callback |
| Diagnostic pair capture | Gate → observation backend reservation → authored backend reservation; copy raw bytes only, release both before validation/encoding |
| Namespace effect | Gate → observation mutex/backend CAS → release backend → pair readback → authority outcome CAS; no authority backend reservation held over a content API |
| Pure window/draft/pressure metadata | Metadata-only; no gate/backend acquisition under window/host locks |

The source-backed no-cycle argument is conditional on implementing this map: every data/authority participant takes the same outer gate first; lower-layer order never returns to that gate; observation→authored backend nesting is unchanged; legacy window→store callbacks are not exposed on the managed path. Ordinary direct/reopened store objects must either use the managed owner entry or reject the managed format. Putting gate acquisition inside `backend.read()` after a store lock violates the map. Keeping a separate per-process gate or merely checking a flag violates independent-instance fencing.

Denial linearizes at its durable authority publication under the gate, including a lost acknowledgment. Publication linearizes when a synchronous return-value record or a fixed native ticket/slot receives its immutable result under that same gate. Overlapping reads may linearize before denial and return later; there is no claim to recall previously published copies. Async work outside the gate may compute only a bounded candidate, never invoke a delivery callback. Reacquire the gate at final publication and reject any changed authority/root/source/selection stamp before committing the result. Do not call authority/store/editor lifecycle APIs inside backend snapshot callbacks; validate authority before entering content reservations while the outer gate keeps participating authority writers excluded.

Gate failure or unavailable authority denies payload publication. After effect reservation, keep the gate through the synchronous effect and evidence decision; cancellation/expiry cannot convert a committed or unknown result into no-commit rejection. Fault hooks are trusted/bounded/non-reentrant and may not acquire the gate, call host/window APIs or spawn unjoined effects. This is not proof against privileged raw I/O that ignores the protocol; MC tests must distinguish ordinary supported participants from raw fault injection.

### 11.3 B03/B04: no blind resume and conservative reconciliation

`submit` may execute only a freshly prepared command that has no durable command/intent record. Once a record exists, same-ID `prepare`/`submit` become read-only reconciliation entry, even at `intentRecorded` or `effectReserved`. Reconstructed metadata bindings never start cleanup. No `resume` method is exposed in fixture v1.

Under the exclusive gate, reconciliation selects:

| Persisted condition | v1 action |
|---|---|
| Matching receipt, exact command/effect binding, unchanged authored bytes, validated deletion and non-target projection | Record/replay committed using exact physical pair digests; do not run deletion |
| Reserved/unknown effect, no receipt, exact starting physical pair | Record/replay rejected-with-no-local-commit; denial remains. A later attempt requires a newly confirmed native command, not an automatic loop |
| Intent recorded, no reservation/receipt, exact starting pair | Report `pendingUnreserved`; leave intent unresolved. Current core has no abort-before-reservation transition; do not reserve merely to clear it |
| No durable intent/command and no receipt | Report notRecorded; no accepted privacy decision |
| Any changed non-target state, receipt mismatch, unexplained tombstone, rollback evidence or missing member | Report unknown/inconsistent/unavailable; leave unresolved and certification blocked |

No new core abort/merge/rebase transition is smuggled into this slice. The availability cost is explicit: an interrupted unreserved intent may need a separately specified maintenance/abort protocol. A caller may not erase the journal, change the namespace/request ID or initialize a new owner to evade it. A finalized rejected command stays rejected on exact replay; a fresh native attempt may target still-present payloads only after pending-state/registration/owner checks. Already-deleted content cannot receive a new backdated receipt.

Matching receipt plus later foreign drift proves only historical attribution, not current complete checkpoint coverage. Do not advance authority to those new bytes. Ordinary general content writers are unsupported in this managed fixture version; privileged independent-writer fault tests must preserve their changes and expose inconsistency, not overwrite or silently certify them.

### 11.4 B05: closed support table and source ownership

**Explicit scope amendment:** fixture-managed v1 is deletion plus gated read/inspection/admission diagnostics. It is not a complete integration of all incumbent writers. Unmanaged v1 fixture regressions remain supported unchanged. Accept this amendment at M06 before implementation; if broader writer support is required, reopen B02/B04 and specify its receipts/current-head protocol rather than silently adding operations.

| Route / source owner | Managed-v1 behavior / proof obligation |
|---|---|
| New native coordinator/root factory (`ContextWorkflow`, proposed module) | Own root/gate/context, canonical commands and fixed result publication. No raw store/backend handles or arbitrary callback/method dispatch exported |
| Authority transitions (`ContextRecoveryAuthority.swift`) | Pure/native transition bridge under gate; descriptor+core state same CAS. Ordinary unwrapped model rejects managed authority; no managed certify/assess/provider method in v1 |
| Observation source/envelopes (`ContextDurableObservationAdmission.swift`) | Managed read helpers validate namespace/project/owner/authority under context; unaffected valid source reads must pass positive controls |
| Capture/register/revoke/project-update/general authored submit | Unsupported managed write, before any effect. Negative tests must report this honestly; refusal alone is not proof of integrated capture/authoring safety |
| Association lookup/admission diagnostics (`ContextAuthoredWorkStore.swift` + observation helper) | Fixed read-only native lookup, positive unaffected scopes and denied retired scopes. No arbitrary user callback; new authored association execution remains future work |
| Authored reads/history/receipt/export preview (`ContextAuthoredWorkStore.swift`) | Preserve independent authored content/receipt meaning and project scope; do not renew observation eligibility. Explicit preview is not a write/restore grant |
| Selected-read candidate/final slot (`ContextSelectedWorkReadScheduler.swift`, authored store) | Candidate stamp is native and opaque; final gate + persisted source/authority stamps + ticket/slot fence. No raw body-delivery callback |
| Window/editor/host (`ContextAuthoredWindowSelection.swift`, `ContextAuthoredWorkHost.swift`) | No app-host managed wiring in v1. Existing unmanaged regressions remain; legacy window→store methods cannot consume managed contexts |
| Current observation export | Deny target-containing export while denied payload remains; after proved purge, emit permitted scoped historical provenance/tombstones without renewed admission |
| Backup (`ContextCheckpointBackup.swift`) | Explicit managed diagnostic capture/readback adapter only; no eligible backup publication/certification/activation API. Old pair inspector rejects managed envelope. Copy source bytes under observation→authored reservations and release before encoding |
| Direct/new instance reopen | Independently supplied native roots/registration and the same physical gate required. Old codecs reject managed schema; new APIs do not offer an unfenced compatibility fallback |

MC15–MC18 must contain positive unaffected read/admission controls, real direct/reopen rejection, and final-publication races. MC17 cannot be reported as an executed new-association write test when that operation is unsupported. Production current-writer integration remains S03/P2 and G-RETENTION/G-BRIDGE work. Historical authored copies/archives and external copies are not deleted by namespace cleanup.

### 11.5 Candidate API v1 and change discipline

Names below are proposed, fixed red-test targets, not existing symbols. All calls are synchronous/background-only except pure ticket/slot metadata. Input types are native/non-Codable and constructors validate scope; no TypeScript/Web command creates them.

| Entry point | Typed contract |
|---|---|
| `createOwnedFixture(roots:seed:)` | Explicit new empty owned roots + trusted synthetic seed only; returns coordinator after complete validation; no migration or ordinary reopen repair |
| `openExistingFixture(roots:registeredProjectIDs:)` | Existing managed roots + independent registration only; no silent initialization |
| `ownerHandle()` | Ephemeral client-bound `NativeMutationOwner`, linked to durable lineage/incarnation |
| `prepareNamespaceDeletion(requestID:projectID:namespaceID:owner:)` | Returns `NativeNamespaceDeletionCommand` with frozen bytes, scope/start stamps and fresh-vs-existing mode; not itself an execution permit |
| `submit(_:owner:)` | `NativeMutationResult`; fresh command requires unchanged starting stamps and owner; recorded command reconciles only |
| `reconcile(requestID:owner:)` | `NativeMutationResult`; exact owner/native command lookup and evidence rules in 11.3; no resume |
| `read(_:owner:)` | Closed `NativeManagedRead` enum: source, envelopes, associated-work/admission diagnostic, authored work/receipt, bounded selected page, scoped export preview or pair diagnostic. Payload pages require opaque owner/root/authority/source-stamped cursors, at most 32 records and 524288 body bytes (requested body budget 262144–524288 so one maximum observation event fits); count/status pair diagnostic exposes no raw checkpoint/snapshot/archive capability. Closed typed result; no arbitrary closures/locators |
| `publishSelectedRead(_:binding:ticket:owner:)` | Final gate and stamp validation through fixed slot publication; candidate alone is not publishable |

`NativeMutationResult` distinguishes notRecorded, committed, rejectedNoLocalCommit, pendingUnreserved, unknown/inconsistent, unavailable, busy, expiredBeforeEffect and rejectedScope/command. Keep accepted-denial and cleanup outcome independently represented in its content-free status. No public field lets a caller supply a result digest as proof. Exact parameter/result enums, constructors and error cases must appear in actual XCTest API-red before implementing them. If implementation needs another writer, public callback, abort transition or fallback decoder, stop for an amendment.

At the original B01–B05 review, no source implementation, API-red, MC/S execution, hosted rerun, commit or push had occurred; the four unchanged-codec checks were its only new native characterization. Subsequent authorized implementation/evidence is recorded separately in the [vertical-slice checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md). Independent review, complete coordinator acceptance and all six release gates remain pending.

### 11.6 Implementation clarification: finalized historical acknowledgment

B03/B04 separate unresolved effect reconstruction from an immutable finalized outcome. A prior finalized committed command may acknowledge its prior publication when its retained command/effect receipt is valid and the current pair exactly matches the authority's already-recognized native checkpoint, including a later tracked namespace deletion. This is read-only, grants no renewed admission and never adopts/rebases foreign bytes. Unresolved effects still require the unchanged non-target projection proof; unexplained drift remains inconsistent. The two-successive-native-deletion replay and foreign-drift tests exercise this distinction. No core abort/merge/certification transition is added.

### 11.7 Selected-read fixture publication clarification

The accepted final-publication target is implemented through the existing fixed ticket/slot rather than an arbitrary consumer callback. The [increment checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md) records actual factory API-red, twelve new tests and S3 sensitivity evidence. The original 11.5 table is the historical freeze; these supporting signatures specify the native metadata/preparation surface without adding a writer, callback, scheduler, host or backup grant:

| Supporting entry | Fixture contract |
|---|---|
| `makeSelectedReadSlot(selection:owner:)` | Client-bound fixed native slot, at most 32 live slots per coordinator; requires registered authored work |
| `beginSelectedRead(slot:selection:lifetimeMilliseconds:owner:)` | Opaque binding plus latest ticket; trusted monotonic deadline 1–5000 ms, default 1000 ms, overflow rejects |
| `prepareSelectedRead(_:after:maximumRecords:maximumBodyBytes:owner:)` | Opaque bounded selected authored page with exact physical pair/authority stamp; not publication or admission |
| `publishSelectedRead(_:binding:ticket:owner:)` | Shared gate → exact stamp validation → incumbent authored reservation → final ticket/slot fence; no consumer/window lifecycle calls under backend reservations |

Factories additionally accept a trusted bounded/non-reentrant synchronous clock for characterization. All four calls remain background-only; pure slot replacement/discard/snapshot and ticket cancellation are metadata-only. Separation of preparation from publication enables pending work without claiming a new async executor or scheduling lanes. Snapshots/repeated published ticket outcomes acknowledge existing authored copies and cannot renew current observation eligibility. Changed authority/source/selection, stale clients/requests, cancellation and expiry refuse pending publication.

This is the managed selected-read MC16 subset and four S3 variants, not full MC16/MC01–MC28 acceptance. Global memory/fairness, full matching native/hosted checks, S1, export/backup boundary closure, independent review and app wiring remain pending.

### 11.8 Export/backup read-only fixture API targets

The next already-authorized support-table increment freezes these supporting enum cases before actual XCTest API-red. They add no writer, public callback, restore/certification grant, host or default export action:

| Read request | Fixed result / scope |
|---|---|
| `.authoredExportPreview(projectID:)` | `.exportPreview(NativeManagedExportPreview)`; explicit registered project, independent authored history/receipts/aliases only |
| `.observationExportPreview(projectID:)` | Same non-Codable preview type, distinct `.observations` kind; refuse still-present payload in an authority-denied namespace; after proved purge preserve scoped historical tombstones and unaffected original envelopes |
| `.backupDiagnostic` | `.backupDiagnostic(NativeManagedBackupDiagnostic)`; count-only `ContextCheckpointBackupInspection`, never a `ContextCheckpointBackupSnapshot`; refuse unresolved authority intent or denied payload |

`NativeManagedExportPreview` exposes native `projectID`, `.authored`/`.observations` kind and explicitly selected preview `bytes`. Bytes use a distinct `aurelian.fixture-managed-export-preview.v1` wrapper containing either scoped authored ledger or the incumbent non-admitting observation archive. Ordinary native ledger/admission/backup decoders must reject that whole wrapper. The native type is not Codable, and bytes are neither a continuing admission capability nor an export destination or backup grant. Previously returned copies cannot be recalled.

Private diagnostic capture copies exact physical observation → authored bytes under simultaneous reservations, releases both, then decodes/validates managed identity, current physical pair and cross-ledger historical closure. Preserve the incumbent 40 MiB decoded pair / 64 MiB physical pair or preview limits; these do not establish global peak memory. No authority/store/admission/editor/window lifecycle or encoding work is permitted inside capture callbacks. Synchronous final preview/diagnostic return stays under the shared gate; arbitrary delivery callbacks and eligible backup publication remain unsupported.

Scoped observation export may remain available for an unaffected registered project; the all-root diagnostic conservatively denies any unresolved intent. Authored-only preview never includes observation event bodies or re-admits a retained alias. Managed general writers and production retention/recovery policy remain unselected. MC18 scoped-preview and MC19 non-grant diagnostic/legacy-rejection evidence must not be relabeled as a working eligible backup or certification path.
