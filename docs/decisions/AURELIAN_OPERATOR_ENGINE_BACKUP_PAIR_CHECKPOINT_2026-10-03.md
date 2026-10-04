# Operator + Engine — concurrent checkpoint pair checkpoint

Task date: 2026-10-03. Tests observed on the local 2026-10-04 clock.

**Result: a bounded native capture/publication primitive now passes independent-process reservation, process-death/replay, integrity and owned-rebuild controls for both checkpoint candidates.** This closes the isolated paired-checkpoint consistency proof, not a production backup/restore policy or a release gate. App wiring, live restore, stale-backup approval and deletion-safe retention remain excluded.

See the [frozen contract](AURELIAN_OPERATOR_ENGINE_BACKUP_PAIR_CONTRACT_2026-10-03.md), [characterization](../evidence/operator-engine-foundations/backup-pair-characterization.json), [verification](../evidence/operator-engine-foundations/backup-pair-verification.json) and [storage decision](AURELIAN_OPERATOR_ENGINE_STORAGE_READ_PATH_DECISION_2026-09-29.md).

## What changed

`sources/ContextWorkflow/ContextCheckpointBackup.swift` adds four distinct native objects:

1. **Sources:** explicit existing authored/observation roots and candidate. Local filesystem roots and checkpoint files must be owned, distinct and non-overlapping. Same-root, symlink/case identity and hard-linked checkpoint aliases are rejected before nested reservations. Missing roots/files are not created as empty source ledgers. No cwd/title/raw producer ID is used to establish a store role.
2. **Snapshot:** an opaque non-Codable native value carrying exact checkpoint bytes, member hashes, an operation ID, ordered content-free physical root bindings and historical inspection counts. Arbitrary JSON inspection returns counts, not this value or an admission/restore handle. Current project registration and execution authority are not inferred from the snapshot.
3. **Repository:** one separately rooted native backup document, published through existing checkpoint CAS. An initialized empty repository is explicitly not a recoverable backup. Exact ID/content replay acknowledges prior publication; changed same-ID content or another source binding is rejected. Ordinary conflicts and unknown publication acknowledgment retain the incumbent error distinctions. Load revalidates both members, hashes, schemas and linkage. Missing/rebound repository roots/files fail closed.
4. **Portable archive:** a separate schema, never a loadable native backup or observation-admission ledger. Hashes detect byte mismatch, not hostile filesystem provenance or producer authentication.

A retained SQLite handle can read an unlinked old database after its pathname is replaced. Source capture and repository read/publication now compare the SQLite file identities to their opened identities and reject replacement. Bundle checkpoints intentionally replace their file inode during normal publication, so their check remains root identity, ownership, regular-file presence and role separation. These are native trusted-root checks, not a race-free defense against hostile same-user filesystem replacement. A dedicated SQLite-rebinding regression passes; the earlier passing 14-test result is preserved as [pre-review evidence](../evidence/operator-engine-foundations/backup-pair-pre-file-identity-review-characterization.json).

The source is registered in the native framework target. `ModernTests` uses its existing synchronized source group for the new test file. No service factory, host, Sidebar, native editor, lifecycle hook or running-app call site was changed. Existing authored/observation persistence and admission semantics remain untouched.

## Capture and relationship invariant

Capture reserves **observation backend → authored backend**, the existing association-publication backend order, and copies the two Data payloads while both reservations coexist. It never acquires store/admission/window metadata locks from inside those reservations. The native fault/gate seam is synchronous, owned-only, bounded and non-reentrant; no runtime caller supplies it.

After releasing both source reservations, capture validates the ledgers and cross-links, computes hashes and forms the immutable snapshot. Source locks do not cover codec work, destination I/O or owned restore. The point-in-time snapshot is not a continued lease: independent corrections, appends, revocation and deletion can proceed afterward.

Every retained authored alias must resolve to the corresponding captured native-fresh namespace, project, adapter and nonempty observation history. A skewed pair with missing source history is rejected. Extra unassociated observations are valid because capture and association are separate transactions. Revoked/quarantined histories remain valid historical links, but their persisted failure/revocation flags are not cleared or converted to fresh eligibility. Existing native admission still rejects them after owned rebuild.

Exact authored revisions, heads, receipts and invalidation bookkeeping are copied—not regenerated. Tests preserve deleted-record tombstones, invalidated exact replay, withdrawn continuity, original event bytes, namespace qualification and old-handle rejection on a new native owner.

## Evidence

| Check | Result | Boundary |
|---|---:|---|
| Actual native backup XCTest | 15 tests, zero failures | Standalone, both candidate cases where applicable; not app-hosted |
| Repeated optimized native suite | 10 runs / 150 test executions, zero failures | Same SDK/source snapshot; not live stress/capacity |
| Independent-process writer cases | 12 passed | Two candidates × two reservation boundaries × three repetitions |
| Owned SIGKILL/restart cases | 24 passed | Two capture boundaries and before/after destination publication, both candidates × three repetitions |
| Reservation-removal controls | Two variants, two candidate cases each | Independent writer completes early when the corresponding reservation is removed |
| Member-hash removal | Two intended assertion failures | Structurally valid changed authored bytes are detected with the hash intact |
| Alias-closure removal | Two intended assertion failures | Otherwise-valid individually decoded but skewed members are detected with closure intact |
| Existing authored/identity regressions | 95 + 3 standalone tests, zero failures | Existing host/store/admission graph unchanged; no hosted/full-suite rerun |
| Project/source evidence | Plist, syntax, exact hashes, links, diff/scope checks pass | Target registration, not a new app build/release claim |

At the observation reservation boundary, an independent source+association writer announces its attempt but cannot finish until capture resumes. At the both-reserved boundary, an unrelated authored-only writer likewise cannot finish. Both writers complete after release. Capture returns the reserved seed state while later live source changes remain independent.

**Controls distinguish the claims:** removing the observation reservation permits the writer to add a new authored alias after the captured observation bytes were read; linkage validation rejects that skew and preserves the prior backup. Removing the authored reservation permits an authored writer to finish during the held capture gate, but the current atomic single-BLOB read can still yield a valid earlier pair. That control proves lost exclusion, not that every weaker algorithm produces torn data.

Before destination publication, death leaves the prior complete pair. After publication, death leaves the target complete pair. Both paths reconcile the same pending native snapshot ID twice without another effect. The harness's pending repository is a second owned native fixture artifact to freeze retry identity—not a production staging/retention design. Fresh restore fixtures verify exact checkpoint bytes, the saved receipt and original qualified events. SIGKILL is not power-loss/torn-write durability proof.

## Bounds and residual risk

All new backup I/O/construction is background-only. Combined raw payloads are limited to **40 MiB** and encoded documents to **64 MiB**; oversized pairs fail rather than truncate. A pair can exceed this limit even though each source ledger individually satisfies its own 64 MiB bound. These are admission bounds, not constant-time UI latency, a worker queue, a global memory ceiling, fair lock acquisition or sustained contention proof. Whole-payload validation/encoding still costs time and transient allocation proportional to size.

The filesystem arguments are trusted native app-owned inputs. Physical directory bindings distinguish local store roles; they are not an authenticated, machine-independent project registry or a defense against an attacker replacing same-user files. No app project registry, window/bookmark state, editor recovery or external evidence files are included in this pair. Future indexed schemas and broader disaster recovery need their own capture/backup contracts.

A historical backup can contain bodies or live namespaces that were subsequently deleted/revoked. Loading a backup is inspection, not approval to overwrite a live store or revive that eligibility. This slice exposes **no production restore API**. SQLite journal/old backups/consumer copies are not claimed securely erased, and copying a quiet fixture remains insufficient for a production retention policy.

**Cut:** raw SQLite/WAL copying and live restore. **Tradeoff:** ordered reservations simplify a defensible coexistence point but temporarily block writers; whole-checkpoint storage keeps size-dependent cost. Existing preferred SQLite substrate remains unchanged; no whole-ledger production schema is finalized.

## Scope and next move

All prior index entries, unrelated dirty contents/status and HEAD `d3dfaf0` remain intact. Only explicit new task files are staged; the shared Xcode project/document updates remain unstaged relative to the prior index. API-red evidence preceded implementation; two first compile errors were fixture attempts to mutate an immutable title, corrected to changing the existing mutable archived flag. No production type was relaxed to satisfy a test.

No app launch/wiring, production-store access, foreign archive admission, feature enablement, migration, live restore, external execution or commit/push occurred. Prior host and legacy evidence remains immutable history.

**Next:** define observation retention/deletion and stale-backup restore-admission fences. Preserve deletion/revocation across any future approved restore instead of treating snapshot integrity as renewed authority. Production backup ownership/scheduling/disaster-recovery policy, sustained/global resources, live integration/restoration/C12/accessibility and human benefit remain separate pending work. **P0/P1 remain partial; P2–P5 and all six release gates remain pending.**
