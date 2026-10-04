# Operator + Engine — concurrent checkpoint pair contract

Task date: 2026-10-03. Authorized isolated native backup-consistency slice. No running-app wiring, live restore, migration, enablement, external execution or commit/push.

## Object and scope

The object is one immutable pair of exact native authored and observation checkpoints, not a filesystem folder copy. The current backends store one logical checkpoint payload; capture uses their persisted reservation APIs, not raw SQLite/WAL copying. This is a bounded whole-checkpoint prototype, not a final indexed-schema backup policy or a complete app disaster-recovery system.

Create a native-only source pair from explicit existing, distinct, non-overlapping local roots and a candidate (bundle or SQLite). Reject aliased roots/checkpoint files before taking nested locks. Open existing stores only; never create an absent source as empty. All construction/capture/publication/load I/O is background-only. Root arguments are trusted native app-owned inputs, not producer/Web/archive paths; this slice supplies no external restore surface or authentication against hostile filesystem replacement.

## Capture invariant

Reserve observation backend first, authored backend second. Copy both immutable Data values while both reservations coexist. Do not call store/admission/editor/lifecycle APIs from inside these backend reservations. Release source reservations before decoding, cross-link validation, serialization or destination I/O. Existing association publication already reserves observations before authored backend publication; backup does not acquire store/admission/window metadata locks.

Capture must reject missing payloads, malformed/unsupported schemas, individual/combined byte overflow, invalid receipts/revisions/envelopes or unresolved authored aliases. For each authored alias, the captured observation ledger must have its matching project/namespace/adapter, native-fresh origin and nonempty history. Revoked or quarantined sources are valid historical states: preserve them, but never relabel them live or admit them during backup. Extra unassociated observations are allowed because capture and association are separate transactions.

The snapshot is an opaque native value, not Codable/producer-mintable. It retains exact original checkpoint bytes, hashes, an ID and content-free physical root bindings. Its inspection reports historical counts, not present project membership/admission or execution authority. The snapshot is not a lock lease after capture; later source writes can revoke/delete/correct independently.

## Bounded publication and inspection

Use a single native backup document in a separate owned checkpoint backend. Its schema differs from authored/observation ledgers and portable archives. An empty initialized backup repository is explicitly not a recoverable backup. Publish the complete pair through incumbent CAS/atomic-publication behavior; no partial member publication, no source writes, no replacement of live stores.

Bound combined raw checkpoint bytes to 40 MiB and the encoded document to 64 MiB; fail explicitly if exceeded. This deliberately cannot back up every pair allowed by the individual 64 MiB ledger limits. Base64/serialization/validation and concurrent calls still have size-dependent cost; these limits do not establish global RSS or queue bounds.

An exact retry of the same snapshot ID/bytes acknowledges prior publication; changed content or a different source binding is rejected. Concurrent independent destination publishers use CAS; conflicts are explicit. A lost acknowledgment reports unknown commit, not rejection. Readback validates schema, hashes, both ledgers, scope binding and cross-links again. Portable export uses a distinct non-admitting archive schema and cannot be loaded as a native backup. Hashes detect accidental byte mismatch, not provenance/authentication.

## Tests and adversarial controls

1. Actual native XCTest: both candidates; exact receipts, checkpoint/event bytes and qualified keys; empty/missing/corrupt/unsupported/skewed pairs; same/aliased/overlapping roots; bounded input; portable/native schema separation; inactive namespace preservation; delete/withdraw/invalidation state; main-thread rejection and released reservations after throwing hooks.
2. Independent process writers: pause capture after observation reservation and after both reservations. A source+association writer cannot finish while observations are reserved; an unrelated authored-only writer cannot finish while both are reserved. Resume and require usable capture/readback plus writer progress. Deadlines/timeouts bound owned harness execution, not preemption of backend calls.
3. Disposable controls remove each reservation, pair-digest checks and alias closure checks; targeted regressions must detect the removal. Removing the authored reservation may weaken exclusion without corrupting a currently atomic single-BLOB read; do not mislabel that control as proof that every weaker algorithm yields an inconsistent pair.
4. SIGKILL capture/publication at owned readiness boundaries: before publication keep the prior complete pair; after publication recover the target complete pair; exact retry does not create another effect. Throwing after publication distinguishes unknown acknowledgment. No power-loss/torn-write claim.
5. Restore into new owned test fixtures only, with explicit fixture project registration. Verify exact captured bytes, receipts, deletion invalidation, original envelopes and inactive-source admission rejection. No production restore API, rollback-to-old eligibility or foreign archive admission is implemented.

## Cuts, tradeoffs and remaining gates

Cut raw file-copy backups and live restore from this slice. Ordered reservations simplify a defensible coexistence point, but temporarily block writers and must retain lock order. Whole-payload encoding adds bounded transient allocation and size-dependent validation. A future indexed schema needs its own capture/backup proof.

The pair omits the app project registry, windows/bookmarks, editor bodies/recovery and external evidence files. Backup does not establish current registration, stale-backup approval or deletion-safe long-term retention. A historical snapshot can contain content later deleted; restoring it must not silently revive that content or old namespace eligibility. Those policies remain separate G-RETENTION/G-IDENTITY work. P0/P1, P2–P5 and all six release gates remain pending. Preserve all prior staged blobs/unrelated work/HEAD and record reproducible source hashes, commands, outcomes and claim boundaries.
