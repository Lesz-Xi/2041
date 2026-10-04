# Operator + Engine — isolated recovery-authority state-machine contract

Task date: 2026-10-03. Authorized implementation of the core in the [ownership/recovery-authority target contract](AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md). Strict mode. No app/provider/production-store connection, scheduler, migration, restore reservation/activation executor or commit/push.

## Representation and cut

Implement a body-free authority checkpoint on the incumbent bundle/SQLite CAS interface, with a separately controlled deterministic witness fixture and separately supplied bounded pair metadata. Do not add a persistence engine, cloud authentication or a body repository. The exact-current preflight and incumbent mutation APIs stay unchanged and unconnected.

A fixture-only diagnostic can establish model compatibility, not production eligibility. Pair descriptors contain hashes and qualified native identities, not actual bodies or authenticated portable lineage. Witness adapters are trusted fixture seams, not cryptographic proof. No Codable restore/effect capability is exported. The prototype permits no actual local effect: its opaque effect binding records a modeled reservation and constrains outcome reconciliation only.

## Native API and state

- Explicit initial checkpoint bytes for owned fixture enrollment; ordinary open requires a present, valid authority checkpoint and never silently initializes missing state.
- Native lineage, persisted owner incarnation and ephemeral client-bound non-Codable owner handles. Independently reopened machines cannot reuse one another's handles.
- Separate canonical UInt64 authority revision and coverage epoch, using incumbent decimal-string version encoding. Intent and owner invalidation advance both; effect reservation/outcome/certification advance only revision. Overflow fails without publication.
- Enrolled/current pair-member digests, native project registry, qualified namespace/record denials, one unresolved intent, bounded frozen-intent journal with reconciled outcome slots, bounded immutable certificate acknowledgment journal and current protected certificate reference. Intermediate unknown outcomes are reconciled in place; this is not a full append-only transition/audit history. Reopen validation checks the enrolled→committed checkpoint chain, qualified denials and recorded revision uniqueness/order.
- Implemented prototype characterization bounds: 64 native projects, 64 mutation entries, 64 certificate receipts, 256 namespace denials, 256 authored-record denials, 256 candidate live-namespace/payload-namespace/record identities per list, 1,024 UTF-8 bytes per qualified work ID, and 256 KiB encoded authority metadata. Overflow rejects atomically; no tombstone/journal eviction or compaction.
- Policy has only unconfigured or fixture-approved states. It does not enable a production provider or automatic scheduling.
- The encoded metadata bound does not establish a global RSS/read-allocation ceiling: incumbent backend reads still have their own 64 MiB ceiling before authority decode rejects overlarge metadata. No tombstone compaction, fairness or UI-latency proof follows.
- All authority construction/read/mutation/assessment I/O is background-only. Existing backend CAS serializes independent instances. Witness calls occur outside machine and backend reservations; no callback is invoked under those locks.

## Intent and outcome transitions

Native requests bind a frozen UUID, project and typed mutation: ordinary data change, namespace retirement, qualified authored-record deletion or project removal. IDs are native fixture inputs, never interpreted from producer/archive bytes.

Before recording an intent, validate owner, exact request replay, expected revision, registered project and bounds. Permit only one unresolved intent. Recording privacy intent immediately installs its denial/removes project registration and clears protected coverage before any modeled effect reservation. Exact intent replay returns its current bounded status without another write; changed-body ID reuse rejects. Incumbent before/after-commit faults preserve unavailable/unknown distinctions.

An opaque effect binding is minted only after a durable intent read and successful exact revision CAS reserves it. A lost acknowledgment returns no binding; callers reconcile by the exact request, then obtain the binding without reserving another effect. `reconciliationBinding` is a read-only native reconstruction of an existing reserved identity after client/process loss, including an unknown/finalized outcome; it may only supply outcome reconciliation in this model. `reserveEffect` itself rejects unknown/finalized outcomes. Neither binding guarantees exactly-once real local execution; no effect executor exists here. This binding is metadata-only, not authority to run production work.

A reserved effect can report committed with new member digests, rejected with unchanged starting digests, or unknown. Unknown keeps the intent unresolved and blocks certification/assessment. Exact outcome reconciliation can move unknown to committed/rejected; finalized changed-outcome replay rejects. Privacy denials survive a rejected local effect. Actual local body persistence is not performed or inferred by this machine. Caller-supplied committed digests are modeled evidence, not independent verification.

Owner invalidation is permitted only with no unresolved intent, advances incarnation/revision/coverage and invalidates prior handles/bindings/certification. It is not a recovery activation operation or a cross-process production lease.

## Certification and assessment

Prepare an opaque native certificate binding to exact current authority bytes/revision/coverage/owner and a valid fixture pair descriptor. Require no unresolved intent, fixture-approved policy, exact current member digests, current project registration and no candidate live namespace, retained namespace payload or authored body record conflicting with denials. Reject v1/portable formats for modeled certified recovery.

Certify through exact captured-checkpoint CAS. A mutation between prepare and certify rejects; no stale pair becomes protected. Store an immutable receipt binding request, candidate and coverage, update the current protected reference, and advance authority revision only. Exact receipt replay acknowledges prior certification even after it becomes stale; assessment must independently reevaluate current state. Changed same-request-ID reuse rejects; changed pair content under an already certified pair ID also rejects. A reopened client may query `certificateReceipt` with the exact frozen pair/request without another write or a renewed eligibility claim. A newly prepared binding is not a recreation of an old certificate operation.

Assessment generates a fresh native challenge, obtains a witness response outside authority locks, checks challenge/lineage/owner, exact current revision/state digest, and re-reads authority bytes to detect change during the query. Missing witness/current state, replay, wrong lineage, digest mismatch, unresolved intent, policy/format/registration/denial mismatch, stale current data or absent/currently different certificate all deny. A positive result is named fixture-admissible diagnostic and is not a lease or restore permit. Witness authenticity/failure-domain survival is deliberately not claimed.

## Acceptance scope

Use the [38-case specification](../evidence/operator-engine-foundations/backup-recovery-authority-acceptance.json) as the coverage index. The core models freshness, exact authority state, denials, intent/outcome/idempotency, certificate CAS/self-consistency, owner invalidation, bounded metadata and unsupported-format/policy denial. Loss of modeled local body/authority fixture is not proof of real independent survival.

Scheduler/coalescing, clock-age/quota/catalog expiration and physical cleanup, production bypass/consent/authentication enforcement, protected-pair publication unknowns and recovery reservation/activation are deferred. Mark acceptance coverage as modeled/partial/deferred explicitly; do not rewrite the original specification into passing runtime evidence.

Required sensitivity variants remove freshness challenge, authority digest, denial-before-effect, certification CAS and owner fence guards. The standalone test harness explicitly records escaping fixture errors and checks both backend completion markers for every intact fixture test; execution counts alone are insufficient. Native tests must detect each removal at the intended test, not merely fail compilation. Include actual backend before/after-commit faults, independent-instance conflicts, reopen/readback, corruption/schema/bounds/overflow and a witness that changes authority during assessment. Keep historical evidence immutable and preserve all prior index blobs.

## Remaining gates

No independent production authority provider, persistence schema finalization/compaction, body-content validation/authentication, integrated local mutation coordinator/read denial overlay, remote key/consent protocol, global resource/latency guarantee or atomic restore activation. P0/P1 remain partial; all six release gates pending. The next boundary after this core is the isolated coordinator connecting intent/reservation/outcome to incumbent mutations under owned fixtures, before any production provider or live restore.
