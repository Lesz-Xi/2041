# Operator + Engine — observation retention and restore-preflight checkpoint

Task date: 2026-10-03. Verification observed on the local 2026-10-04 clock.

**Result: bounded native namespace deletion and a conservative read-only stale-restore preflight pass isolated tests for both checkpoint candidates.** This is not a live restore implementation, complete retention policy, independent rollback-proof privacy ledger or release gate.

See the [frozen contract](AURELIAN_OPERATOR_ENGINE_RETENTION_FENCE_CONTRACT_2026-10-03.md), [retention characterization](../evidence/operator-engine-foundations/retention-fence-characterization.json), [current-source backup characterization](../evidence/operator-engine-foundations/retention-fence-backup-characterization.json), and [verification](../evidence/operator-engine-foundations/retention-fence-verification.json). Earlier backup/host/legacy evidence remains immutable history.

## What changed

`ContextDurableObservationAdmission.deleteSourcePayloads(id:projectID:)` is background-only, native-only and namespace-wide. One observation-ledger CAS revokes the native-fresh namespace and removes all of its histories/envelopes. A bounded content-free namespace record remains: native UUIDs, adapter/origin, revocation, optional deletion marker and any bounded quarantine reason. Legacy sources are rejected, not rewritten or relabeled. Other sources and the separate authored ledger are not changed.

The additive optional `payloadsDeleted` field is absent in incumbent v1 records and omitted when nil. Old records remain readable. Ledger validation requires marked namespaces to be revoked/native-fresh and forbids any retained histories for them. Same-ID registration and old-handle capture remain denied after reopen. Tombstones still consume the incumbent 256-source capacity; there is no identity recycling or automatic tombstone collection.

Exact deletion retry performs no write. Before-commit failure leaves prior durable payloads/eligibility intact. Independent append between read and CAS produces a conflict; retry reads the latest state before removing all target histories. Unknown acknowledgment remains unknown until same-namespace retry/readback reconciles it. Background attempts clear owned validated-read reuse. The actual persisted outcome governs admission.

`ContextCheckpointBackupSnapshot` now accepts retained historical authored aliases whose matching source is a validated payload-deleted tombstone. Unexplained missing history still fails closure. A marked namespace cannot retain bodies. Capture, publication and load preserve the tombstone; inspection reports its count. Authored aliases/receipts retain historical identity/publication meaning, not current source eligibility. Authored content and raw alias metadata remain separately retained and can be sensitive.

`ContextCheckpointBackupSources.assessRestore(_:registeredProjectIDs:)` recaptures the current trusted native pair, compares ordered physical source bindings and both exact byte payloads, and checks every authored/namespace project against independently supplied native registration. It returns only a non-Codable diagnostic. Missing registration denies; invalid/missing/rebound current sources throw rather than falling back to the backup. Any byte difference denies, including harmless observation appends. Main-thread calls reject.

**A positive diagnostic is not a restore permit or continued lease.** State and registration can change after assessment. No restore executor, target overwrite, selective merge or authority-recovery path is exposed. Future consequential restore must revalidate current authority at its own atomic action boundary. Current-authority loss therefore remains unavailable, not implicitly recoverable from historical metadata.

## Evidence

| Check | Result | Claim boundary |
|---|---:|---|
| Actual new native XCTest | 16 tests, both candidates where applicable | Standalone owned stores; not app-hosted |
| Final optimized repeats | 10 runs / 160 executions, zero failures | Not live capacity or global-resource evidence |
| Stale-byte comparison removal | 2 expected assertion failures | Older authored body incorrectly matches without the check |
| Physical source-binding removal | 2 expected assertion failures | Identical copied bytes at different roots incorrectly match |
| Project-registration removal | 8 expected assertion failures | Missing registrations, including namespace-only/authored-only projects, incorrectly match |
| Tombstone-history validation removal | 2 expected assertion failures | A deleted marker with retained histories is incorrectly accepted |
| Incumbent standalone regressions | 15 backup + 95 authored + 3 identity, zero failures | No full hosted suite/app launch |
| Current-source backup repeats | 150 executions, zero failures | Existing 15-test suite, not added to retention count |
| Current-source backup writer/death controls | 12 independent-writer + 24 SIGKILL/replay cases + 4 sensitivity variants pass | Incumbent backup contract; not a new deletion-specific power-loss proof |
| Target/syntax/hash/link/scope | Pass | Existing native files already registered; new tests use synchronized ModernTests group |

The new suite covers multiple target histories; preservation of another source with matching original bytes; unchanged authored state; scoped export; cache invalidation; independent reopen/retry; wrong-project/missing/legacy denial; old-record decoding; invalid markers; quarantine preservation; before/after-commit fault outcomes; independent-write CAS conflict; a held independent persisted admission reservation blocking deletion until release; retired-alias backup publication/readback and owned rebuild denial; stale authored deletion/revocation/quarantine; current-authority corruption/schema/missing-file rejection; copied-root rejection; independent project membership; and read-only/non-continuing diagnostics.

API-red preceded implementation and recorded missing `deleteSourcePayloads`/`assessRestore` APIs. This is compile/API red, not behavioral sensitivity. After the first passing run, review expanded retired-pair repository readback and project membership coverage to include namespace-only and authored-only projects. The earlier 160-execution/four-control result is preserved as [pre-membership-review evidence](../evidence/operator-engine-foundations/retention-fence-pre-membership-review-characterization.json); its test/harness hashes are historical, not current-source proof. Final membership-removal sensitivity rose from four to eight expected assertions without changing production semantics.

## Cuts, tradeoffs and residual uncertainty

**Cut:** live restore, arbitrary event deletion, full-project erasure, selective/partial rollback, automatic timers, tombstone recycling and a separate monotonic privacy ledger. **Tradeoff:** exact-current preflight denies harmless changes and cannot recover after loss of current authority. That is deliberately less available than a reviewed selective recovery protocol, not a claim of complete disaster recovery.

Deletion removes current logical observation payloads, not SQLite free pages/WAL, filesystem snapshots, old backups/exports, retained consumer copies, authored bodies/aliases or external evidence. No secure erasure is claimed. Native root inputs remain trusted; inode checks/hashes are not hostile same-user authentication. Existing whole-checkpoint size-dependent decode/validation/encoding and admission bounds remain; this slice establishes no query scheduling, global RSS/fairness or UI-latency budget. Independent-backend deletion tests are same-process fixtures, not independent-process deletion crash proof. SIGKILL backup tests are not power-loss proof.

No running-app owner, host/lifecycle/Sidebar call site, production-store access, migration, ordinary-user enablement, external execution or commit/push was added. All prior index entries and unrelated staged/unstaged work remain preserved; new task files alone are staged, while existing source/document changes remain unstaged relative to the previous index. This is still a partial index, not a commit-ready selection.

## Next move

Define production backup ownership/scheduling/expiration and the recovery-authority contract, especially how current deletion/revocation authority survives loss of the live stores without being overwritten by the snapshot being evaluated. Only then design a consequential restore executor or finalize the production schema. App integration, live ingress/restoration/C12/accessibility, global resources and human benefit remain separate work. **P0/P1 remain partial; P2–P5 and all six release gates remain pending.**
