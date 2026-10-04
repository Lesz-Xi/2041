# Operator + Engine — backup ownership and recovery-authority contract

Task date: 2026-10-03. **Status: source-grounded target contract and acceptance requirements; no runtime implementation or production-provider approval.**

- **Task Type:** Architecture / Analysis. **Mode:** Strict.
- **Goal:** Define who owns backup scheduling/expiration and what independent authority a future recovery must preserve after live-store loss.
- **Relevant Context:** [Retention checkpoint](AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CHECKPOINT_2026-10-03.md), [retention contract](AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CONTRACT_2026-10-03.md), [backup contract](AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CONTRACT_2026-10-03.md), [integration plan](../plans/AURELIAN_OPERATOR_ENGINE_INTEGRATION_PLAN.md).
- **Constraints:** No app wiring, production-store access, restore executor, provider connection, migration, enablement, external data transmission, commit or push. Preserve all prior index blobs and unrelated work.
- **Expected Artifact:** Ownership/lifecycle rules, authority protocol, parameter/provider gates and an [acceptance inventory](../evidence/operator-engine-foundations/backup-recovery-authority-acceptance.json).
- **Claim Boundary:** Existing source/evidence facts, design inferences and unimplemented target requirements are distinct. Specification verification is not behavior, survival or release proof.

## 1. Established facts and assumptions

[Fact] `ContextCheckpointBackupSources.capture` reserves observations then authored data, copies a coherent pair, and releases source reservations before validation/publication. Source bindings are local physical identities, not portable authentication. `ContextCheckpointBackupRepository` holds one document, not a multi-snapshot retention catalog.

[Fact] `assessRestore` is a read-only exact-current comparison. It needs existing valid current sources and independently supplied project registration. It exposes no restore permit and cannot recover after current-authority loss.

[Fact] `deleteSourcePayloads` atomically retires one native namespace and removes logical observation payloads. Authored deletion, receipts and aliases remain separate. Neither API writes an independent recovery-authority ledger. `ContextAuthoredWorkServices` provides an isolated owner/host, but the app does not call it or supply authored observation admission.

| Assumption | Classification | Consequence |
|---|---|---|
| Native app owns roots, registry, operation IDs and consequential actions | Supported as the existing contract; integrated enforcement unproved | No producer/Web/archive path, label or ID establishes ownership |
| A surviving historical backup proves current privacy state | Unsupported; rejected | Backup metadata cannot bootstrap recovery authority |
| A second local file or Keychain item is inherently rollback-proof / survives host loss | Unknown; not accepted | A declared failure-domain and freshness proof are required |
| An authenticated provider can recover current authority and attest freshness independently of the evaluated backup | Proposed dependency; provider unselected | Production recovery is blocked until selected and tested |
| All production mutation paths can join one fenced owner protocol | Proposed; not implemented | No production enablement while direct incumbent paths can bypass it |
| Cadence, retention duration, storage budget and metadata-disclosure policy are appropriate for Chief | Unselected | No hidden numerical defaults or provider transmission |

## 2. Representation decision

Raw problem: retain recoverable work without allowing an older retained copy to undo later deletion, revocation, correction or project removal.

| Encoding | Operations made natural | Invariants exposed / hidden | Cost and lost capability |
|---|---|---|---|
| Current exact-current diagnostic (lossy decision over exact bytes) | Reject any difference | Exposes equality/scope; needs live authority | Safe baseline, but no lost-store recovery |
| Co-located sidecar denial ledger (retains denial identities, discards bodies) | Recover from isolated data-root loss if the sidecar survives | Exposes denials; hides shared failure/rollback | Cannot claim machine-loss or whole-directory rollback protection |
| Recoverable authority state plus independent freshness witness (body-free authority model and separate exact content) | Identify current denials, owner lineage and protected recovery point without trusting the candidate | Exposes authority/body/freshness distinctions | Additional durable protocol, provider/privacy/availability dependencies; unimplemented |

[Recommendation] Use the third as the production target; retain the first as the only implemented preflight. A local fixture may model the third's interfaces but must not claim actual independent durability. Search reduces to authenticated current authority, exact protected-pair identity and explicit denial states, rather than attempting to infer which old bytes are safe.

**Cut:** arbitrary historical merging, automatic destructive rollback, recovery from an authority copy bundled with the candidate, multi-device concurrent editing, production cryptographic/provider improvisation, and a live restore executor in this slice. **Tradeoff:** missing freshness, unresolved mutations or unprotected newer commits make recovery unavailable. Integrity must not be purchased by pretending an older point is current.

## 3. Four objects, not one backup boolean

1. **Native backup owner:** one app-wide background owner for the registered store lineage. Windows request bounded actions and inspect bounded status; they do not own independent timers/writers. Existing host command/read capacities are separate, not a backup admission budget.
2. **Body repository and catalog:** immutable complete-pair artifacts, typed catalog entries and cleanup intents. Historical bytes never carry current membership or execution authority. The incumbent single-document repository is a prototype substrate, not this catalog.
3. **Recovery-authority state:** independently recoverable body-free state recording lineage, owner incarnation, native project registration, irreversible denial identities, pending mutations, current committed checkpoint digests and the protected pair/certificate reference. This metadata is sensitive even without bodies.
4. **Freshness witness:** authenticated current-head evidence that the supplied authority state is latest for this lineage, not merely correctly hashed/signed old state. It may share a service with authority replication if that service's durability/authentication/anti-rollback contract meets the declared failure envelope; logical roles remain distinct.

A saved body, a witnessed authority mutation, a published pair, a certified recovery point and a human-authorized restore are different outcomes. No persisted `eligible = true` is a continued right: eligibility is recomputed from fresh authority.

## 4. Native ownership and lifecycle

The target owner is minted from native registration, explicit trusted roots and a current owner incarnation. Do not derive lineage from cwd, display names, producer UUIDs, backup sourceRoots or matching work IDs. Logical lineage/recovery identity must be native-authenticated independently of v1 physical inode bindings.

One active capture and at most one coalesced pending request are the **proposed initial scheduling representation**, not tested capacity. Saturation and supersession must produce bounded status-only outcomes, not unbounded callback/body queues. Explicit requests retain native request IDs and replay meaning; coalescing must not acknowledge an unperformed request as a saved backup. No backpressure drops accepted authored work.

All filesystem/provider work is off-main. No source/backend/window metadata lock is held across provider/network calls. Capture retains observation→authored reservation order; destination work stays after source release. A future authority coordinator must define and test its own ordering; merely adding an authority lock to current callbacks is prohibited.

A target lifecycle is: requested → admitted → capturing → published-but-uncertified → certified-at-authority-head, with explicit rejected/canceled/superseded/unknown-ack outcomes. Separate catalog retirement is: inaccessible-for-recovery → cleanup-pending → logically-removed, or cleanup-failed. Neither `certified-at` nor readback is a restore permit.

Owner stop rejects new work and suppresses eligible pending jobs. Cancellation before a publication reservation may prevent work; after an actual commit/unknown acknowledgment, reconcile that outcome rather than relabeling it canceled. Window close does not destroy the app-owned backup owner. Recovery activation needs an exclusive native barrier: stop admission, drain reserved effects/reconcile unknowns, invalidate old handles/cursors/editors, and fence old owner incarnations before any target becomes authoritative. Disabling a feature is not a rollback of persisted data.

## 5. Scheduling and retention policy gate

Automatic scheduling remains disabled until a native policy profile is reviewed and validated. The profile must specify:

- Allowed triggers: explicit native request, dirty-state periodic/idle trigger, post-privacy-change replacement capture, and lifecycle catch-up. No source-idle observation is treated as atomicity.
- Minimum spacing, periodic cadence, admission/start/publication deadlines and retry backoff; deadlines are cooperative boundaries, not I/O preemption.
- Maximum retained pair count, maximum logical encoded bytes, staging reservation and measured physical-space safety margin. The existing 40 MiB raw / 64 MiB document bounds remain prototype per-pair limits, not physical disk ceilings or RSS budgets.
- Maximum payload retention age and the trusted time source/reboot/backward-clock policy. Local wall-clock arithmetic does not prove authority freshness. Uncertain age never extends recovery eligibility; it must not trigger destructive age-based cleanup on untrusted timestamps.
- Cleanup retry/backoff, orphan handling, native diagnostic bounds and user-visible degraded states.
- Declared durability scope, authority provider identity/key custody, metadata retention/disclosure, explicit consent and what losses are not covered.

No numerical cadence/age/disk defaults are selected here. The one-active/one-pending proposal must be validated or replaced before implementation/enablement. A policy tuple with missing/invalid fields blocks automatic scheduling. Runtime policy changes cannot silently erase existing data or authorize old snapshots.

On count/quota pressure, retire obsolete candidates according to reviewed policy. If protecting a new complete pair cannot fit without deleting the last otherwise usable protected pair, reject/degrade and preserve that pair; do not silently claim a new protected state. A privacy change may independently make every old pair unusable. Never keep an unsafe pair eligible solely to preserve availability. Unknown space/maintenance results do not produce false protection acknowledgments.

Privacy invalidation changes recovery eligibility immediately at its authority boundary; physical blob removal is asynchronous, separately tracked and retryable. Once retired, managed body access must be denied through the production owner. Any exceptional historical/forensic access requires a separate explicit policy, not the ordinary recovery path. The current prototype's inspection API is not a production privacy enforcement surface.

## 6. Authority state and freshness

Required body-free authority fields: schema/protocol version; native lineage and owner incarnation; canonical monotonic authority revision and a separate data/privacy coverage epoch; prior/current checkpoint identity; native request IDs and exact request digests; project registration/removal state; qualified retired namespace and deleted authored-record identities; pending mutation/outcome state; exact current authored/observation checkpoint digests; protected pair ID/member digests/format; and policy identity. Include corrections/withdrawals/other committed changes in current-head accounting so recovery cannot silently discard later work.

Keep the two counters distinct: every authority transition advances the authority revision used for freshness/CAS. A recovery-relevant intent advances the coverage epoch before the local effect; certification records which unchanged coverage epoch and exact pair it protects. Installing a certificate advances the authority revision without changing that covered epoch. Otherwise a certificate would invalidate itself merely by being recorded. Eligibility checks fresh current authority, its current protected-pair reference, the matching coverage epoch/member digests and no unresolved intents; a historical certificate alone never establishes eligibility. Policy/project/owner changes that invalidate coverage advance the coverage epoch too.

A digest-only counter is insufficient: if only sequence 12 survives but the denial state at 12 is lost, the system cannot reconstruct which bodies are forbidden. Authority replication must retain/recover the exact state referenced by the fresh witness. Tombstone compaction, deletion of authority history and sequence overflow require separate contracts; no reset/recycling is allowed.

A freshness response must be authenticated by an approved native provider and bind a caller challenge, lineage, current authority revision/digest, current owner fencing state and protocol-defined validity/action boundary. A saved response or valid old signature is not fresh. Hashes alone authenticate nothing. Provider identity, key enrollment/rotation/recovery and replay defense remain implementation blockers, not design-proven capabilities.

Recovery fails closed when the witness is unavailable, authenticity is unresolved, the response is replayed/wrong-lineage, authority state is older/newer than the attested digest, replicas disagree, pending mutations exist, or a newer unprotected committed head is known. Do not ask the candidate to resolve any of those unknowns. A new request ID, clock adjustment or higher number embedded in an archive cannot clear the block.

### Failure envelope

- **Loss of live authored/observation roots:** target recovery is possible only if exact current authority state/freshness and an admissible protected body pair independently survive.
- **Loss of local authority mirror:** recover that mirror from the approved independent authority source, verify against a fresh witness, then evaluate content. Never enroll a missing mirror as empty.
- **Loss/rollback of all authority state or witness:** no authoritative recovery. Candidate inspection/export remains a separately authorized historical operation, not fresh qualification.
- **Whole-host loss:** requires a provider/failure domain and identity/key recovery outside that host. Another directory, filesystem snapshot or unspecified Keychain item does not establish this.
- **Authority-service compromise or undeclared correlated failure:** outside an eventual provider's proven envelope; no blanket hostile-filesystem/disaster claim.

Concrete reasoning counterexample: backup and local authority at sequence 5 coexist; a deletion advances authority to 6; both local files are rolled back to 5. Their hashes and old signatures can agree. Only a trustworthy independently fresh head at 6 exposes the rollback. If it is unavailable, deny rather than infer that 5 is latest.

## 7. Mutation and certification protocol requirements

These are **future integration requirements**. Incumbent APIs currently do not implement them; enabling a provider around only the backup code is insufficient.

1. Before any recovery-relevant native effect, publish/reconcile an exact native intent under current authority CAS/fencing. Unresolved intent blocks recovery/certification. No local effect is started when intent acknowledgment is unknown until exact request reconciliation establishes its status. If the provider cannot record the intent, reject the effect without a local commit through this future path.
2. A privacy intent records an irreversible denial before payload removal. Native admission/read projections must enforce that denial even if physical purge later fails. Do not retract it to make a failed purge look like ordinary live content. Logical denial and physical cleanup have separate statuses. This intentionally differs from today's isolated before-commit deletion semantics and needs a new coordinator/gate, not silent changes to the incumbent API.
3. Perform the incumbent native local transaction under tested ownership/fencing. Preserve committed/rejected/unknown local outcomes. Once local publication is reserved, its actual result wins over cancellation/close/expiry. Do not claim distributed atomicity across authority and source ledgers.
4. Reconcile the exact outcome and current pair digests to authority. Privacy denial persists on local failure; unresolved or unprotected newer state blocks recovery. A committed authored result still means saved locally, not protected for recovery. Unknown remote acknowledgment is queried under the same request ID/content, never retried as a new effect.
5. For capture, acquire an authority-consistent owner/barrier, use existing ordered native capture, release source reservations and publish the complete pair to a separate owned artifact. CAS-certify its exact ID/member digests against unchanged authority head/owner and no pending intents. A mutation between capture and certification rejects the certification; the published blob remains uncertified cleanup work.
6. Only the approved authority protocol can record the protected pair reference. Exact certificate/publication replay acknowledges a prior effect, not current eligibility. New privacy or data state supersedes that reference according to current-head rules. An intact but stale pair is not automatically sanitized/resealed.

All direct production mutations, including authored deletion/correction/withdrawal, namespace revocation/quarantine/deletion, project removal and capture, must participate or be unavailable in authority-enabled mode. A bypassing writer makes the provider's freshness irrelevant. Cross-process/owner fencing and the native action boundary are mandatory proof obligations. Do not hold backend locks while obtaining a remote witness.

## 8. Recovery evaluation and eventual action boundary

1. Freeze a native recovery request binding lineage, candidate ID/member digests, intended target incarnation and native human authorization. Registration comes from recovered verified current authority, not the candidate.
2. Recover/verify exact current authority and obtain fresh authenticated witness evidence. Deny unresolved intents, old owner fencing, policy/provider uncertainty, lost authority or newer unprotected commits.
3. Validate the candidate's complete pair, schemas/linkage, certified ID/member digests, exact current-head coverage and denial/project state. A candidate containing currently deleted bodies or live flags for revoked namespaces is denied, not revived. No selective merger is specified here.
4. Re-evaluate expiration/quota policy and native authorization. Human approval is necessary for a consequential action, but cannot override missing freshness or mint native eligibility from old archive metadata.
5. Any future executor must stage into new owned roots, independently verify readback, fence/drain the old owner and validate authority at an atomic activation boundary. A standalone witness query followed by an unfenced filesystem rename is not that boundary. Its transactional/fencing mechanism remains separately unimplemented and must be reviewed/tested before live restore. A recovery reservation must CAS-bind the exact evaluated authority head, covered pair/epoch and prospective target incarnation before action. It blocks competing mutations/recoveries and pins that previously evaluated coverage; it is not an ordinary data mutation that immediately invalidates its own candidate. Normal assessment denies any pending reservation. Only the exact native holder may reconcile its own reservation under the future action protocol; it may not ignore unrelated pending work. Owner/coverage transition occurs on reconciled activation, not by pretending the pending reservation is already a completed restore.
6. Activate a new native incarnation, not old handles. Preserve original receipt/history meaning, enforce current denials and reopen membership explicitly. Never expose a producer/Web API that mints or forwards a Codable restore permit.

V1 backup physical source bindings cannot supply portable lineage authenticity. V1 pairs/portable archives remain inspection-only for lost-source recovery; no retroactive certification is inferred from them. A future certified format/native enrollment must preserve compatibility without treating an archive as native ingress. Enrollment of existing live stores requires explicit native validation of current state and a new enrollment boundary; pre-enrollment lost history is not magically covered.

## 9. Required acceptance and sensitivity proof

The [acceptance inventory](../evidence/operator-engine-foundations/backup-recovery-authority-acceptance.json) is a specification, **not executed test evidence**. It includes positive protected-pair evaluation, live/mirror/whole-authority loss, old valid signatures, witness replay, sequence/digest mismatch, registration/denial changes, newer commits, intent/purge/certification races, unknown acknowledgments, owner fencing, policy/clock/quota/cleanup failures and v1/archive rejection.

An isolated native state-machine prototype should precede any provider or executor. Fixtures must independently control authority state, witness freshness and body storage; use exact native request IDs, unknown-ack seams and deterministic barriers. Sensitivity variants must detect removal of freshness, state-digest, denial-before-effect, certification-CAS and owner-fence checks. Same-process fixture roots do not prove independent durability or provider authenticity. A production provider needs its own failure/replay/key/replica/consent tests. A restore executor needs separate death/activation/fencing evidence and human authorization.

## 10. Unresolved production gates and next increment

Blocking production dependencies: authority provider and proven failure envelope; identity/key recovery and anti-rollback mechanism; consent/metadata disclosure; native policy profile values; durable authority storage/schema/compaction; integration of every mutation/read path with denial/owner fencing; sustainable latency/resource budgets; certified format enrollment; and a reviewed atomic activation protocol. None is silently defaulted by this document.

**Next isolated increment:** native authority/intent/certification state machine with a deterministic fixture witness, bounded status-only outputs, and acceptance/sensitivity tests. No provider connection, timers, app wiring, production stores or restore executor. Fixture proof must remain separate from production independence/availability claims.

Existing retention/backup evidence remains unchanged. This contract does not finalize a whole-ledger production schema or close phase/release gates. **P0/P1 remain partial; P2–P5 and G-IDENTITY, G-STORAGE, G-BRIDGE, G-RETENTION, G-COMPAT and applicable G-UX remain pending.**
