# Operator + Engine — observation retention and restore-preflight contract

Task date: 2026-10-03. Authorized isolated follow-up to the [backup pair checkpoint](AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CHECKPOINT_2026-10-03.md). No app wiring, production-store access, live restore, migration, enablement, external execution or commit/push.

## Object and representation decision

The raw problem is that deleting or revoking current content must not be undone by treating an intact historical backup as current authority. The existing pair represents exact historical bytes and linkage; it makes inspection/replay cheap but deliberately exposes no restore permission.

| Representation | Operations / invariant | Cost and loss |
|---|---|---|
| Existing historical pair (information-preserving for the captured ledgers) | Exact-byte capture, historical inspection and publication; coherence at capture | Does not contain subsequent deletion, revocation or current project registration |
| Separate monotonic privacy ledger plus selective reconciliation | Could permit useful older recovery while carrying independent denials; content and authority remain separate | Adds another persistent authority, lifecycle/rollback protection, cross-ledger ordering and a merge protocol; not implemented here |
| Exact-current-state preflight (conservative lossy decision over exact inputs) | Compare trusted live roots, exact current bytes and independently supplied native registration; any changed pair is denied | Also denies harmless changes and cannot recover when current authority is lost; no selective/partial restore |

Choose the third representation for this bounded slice. It reduces search to explicit equality/scope checks instead of guessing which differences are harmless. Preserve the first as historical inspection. Revisit the second only under a separate recovery/authority contract. **Cut:** live restore, selective rollback/merge, automatic retention timers and tombstone garbage collection. **Tradeoff:** conservative denial limits recovery availability while keeping eligibility separate from archive integrity.

## Namespace-level deletion

Add a background-only native `deleteSourcePayloads(id:projectID:)` operation to durable observation admission. IDs and the registered project come from native ownership, not producer/Web/archive data. The operation retires one native-fresh namespace, not an arbitrary individual event, raw work ID, project or legacy file.

In one incumbent observation-checkpoint CAS:

1. Validate the current ledger and current native project registration, namespace/project identity and native-fresh origin.
2. Mark the namespace revoked and payloads deleted.
3. Remove every history/envelope belonging to that namespace, including original event bytes, event digests and observation-ledger history/event keys.
4. Validate and publish the complete changed observation ledger atomically.

Keep a content-free namespace tombstone: native namespace/project UUIDs, adapter, original origin, revocation, the deletion marker and any existing bounded failure enum. Do not retain event text, digests, producer IDs, external work/run/event IDs or locators in that tombstone. Tombstones continue to count against the existing 256-source admission limit; do not recycle their identities or silently garbage-collect them.

The optional deletion marker is absent in incumbent v1 namespace records. Absence means not deleted; encoding an untouched old record remains unchanged. A marked namespace must be native-fresh, revoked and have no histories. This is an additive native prototype field, not a production migration or permission to let older software restore stale ledgers. Existing revocation also keeps older admission readers fail-closed for newly retired records.

Same namespace/project retry after successful publication is a no-write acknowledgment. Before-commit failure leaves prior payloads and eligibility intact. CAS conflict does not lose an independent append: retry reads the new checkpoint and removes all then-current histories. Unknown acknowledgment preserves the incumbent unknown-commit error; reconcile by reading/retrying the same native namespace/project, never by minting another identity. Clear owned validated-read reuse on every deletion attempt.

After committed deletion, old handles, exact capture replay, same-ID registration, source resolution, admitted alias lookup and event reads remain unavailable, including after independent reopen. Revocation alone still retains historical bytes; deletion is a separate explicit operation and preserves any quarantine reason. Legacy namespaces/files are not rewritten or requalified.

This operation does not mutate authored records, receipts or aliases in another transaction. Historical authored aliases may remain identity/provenance references to a retired source; they are not current admission. Authored text and raw alias metadata can remain sensitive and require their own retention policy. An authored exact receipt remains acknowledgment of prior publication, not renewed source eligibility.

## Backup closure after deletion

A retained authored alias may close against a matching native-fresh namespace with either:

- its existing nonempty history, or
- a validated revoked/payload-deleted tombstone with no namespace histories.

Never accept unexplained missing history or a live/deleted contradiction. Capture and repository readback validate this rule. Inspection may report deleted namespace counts. Historical backups taken before deletion remain loadable for inspection and can still contain the old bytes. Loading is not restore approval.

## Read-only restore preflight

Add a background-only `assessRestore(_:registeredProjectIDs:)` operation on explicit current native `ContextCheckpointBackupSources`. Return a non-Codable diagnostic enum: matching current native state, or a bounded denial reason. It is not a restore permit, execution handle, continued lease or authorization token.

Requirements for the positive diagnostic:

1. Current native project registration was supplied independently of the backup. Missing registration denies; empty registration can match only a pair containing no projects.
2. Capture/validate the existing current pair under the incumbent observation→authored reservations. Missing, rebound, corrupt, unsupported or oversized current state throws/denies; never initialize absent current sources or consult the historical backup as replacement authority.
3. The backup's ordered physical native source bindings equal those current sources. Matching bytes at another root do not substitute for ownership.
4. Both exact checkpoint byte payloads equal the current captured payloads. Any authored correction/deletion/withdrawal, observation append/revocation/quarantine/deletion or other byte change denies the older snapshot.
5. Every project represented in the pair's authored works or namespace records is in current native registration. Archive metadata, cwd, producer labels and matching work IDs do not establish this membership.

Assessment has no source/destination writes beyond incumbent backend maintenance and does not publish or rebuild data. The current pair/registration can change immediately afterward. Any future consequential restore needs its own native authorization and must revalidate current authority atomically at its action boundary. This slice does not supply that boundary, nor does it solve catastrophic loss of the current authority stores.

## Verification requirements

Before implementation, compile the actual new XCTest against missing APIs and record API-red. Then, for bundle and SQLite:

- Remove multiple histories for only the target namespace; retain unrelated source bytes and authored state; inspect/export the tombstone.
- Reopen, exact retry, old-handle replay and same-ID registration cannot renew eligibility; quarantine remains recorded.
- Reject wrong project, missing/legacy source, malformed tombstones and tombstones retaining envelopes without mutation.
- Preserve before-commit failure, unknown acknowledgment and independent-write CAS conflict distinctions.
- Hold an independent persisted observation admission reservation; deletion cannot finish before release, and admission afterward denies.
- Capture/load a pair with retired aliases; keep earlier backups inspectable but deny their preflight after observation deletion, revocation/quarantine or authored deletion.
- Positive exact-current diagnostic; deny absent/unregistered native projects, another physical scope with identical bytes, missing/corrupt/unsupported current stores and main-thread calls.
- Prove assessment is read-only and its prior diagnostic does not become continued authority.
- Disposable guard-removal controls must detect stale-byte, scope, registration and tombstone-history validation removal. Rerun incumbent backup/authored/identity tests. Record exact source hashes, logs, scope and limits; preserve historical evidence.

## Unproved policies

No secure erasure of SQLite pages/WAL, filesystem snapshots, old backups, exports, retained consumer copies or external evidence is claimed. No automatic backup expiration, retention duration, legal hold, full-project erasure, independent privacy ledger, hostile same-user filesystem defense, power-loss durability, queue/global-memory bound, production disaster recovery or live multi-session proof is supplied. Keep P0/P1 partial; P2–P5 and all six release gates pending.
