# Operator + Engine — isolated recovery-authority core checkpoint

Task date: 2026-10-03. Tests observed on local/UTC 2026-10-04. **Status: implemented and verified owned-fixture metadata model; not production recovery readiness.** Chief authorized this isolated increment with “Perfect. Authorized. Proceed thoroughly.”

## What exists

- [Native core](../../sources/ContextWorkflow/ContextRecoveryAuthority.swift) on incumbent bundle/SQLite CAS: explicit fixture enrollment; validated enrolled→committed digest chain; qualified namespace/payload/record denials; native registry; one pending intent; canonical revision and separate coverage epoch; current protected certificate reference.
- Frozen intent IDs/content with reconciled committed/rejected/unknown outcome slots. Privacy intent publishes denial before modeled reservation; a rejected local purge does not clear it. New intent invalidates protection. Unknown outcomes block certification/assessment.
- Non-Codable client/incarnation-bound owner, modeled reservation and prepared-certificate bindings. Independent contenders arbitrate through exact persisted-byte CAS. No actual local source mutation is performed. Read-only `reconciliationBinding`/`certificateReceipt` support process loss without another modeled reservation, certificate write or renewed eligibility.
- Exact certificate replay and immutable pair identity. Certification advances authority revision, not the covered epoch. Fresh challenge, exact witness revision/digest/incarnation, post-witness authority readback and current certificate/denial checks yield only `fixtureAdmissibleDiagnostic`.
- Bounded metadata: 64 projects/intent entries/certificate receipts, 256 namespace denials/record denials and candidate identities per list, 1,024 UTF-8 bytes per work ID, 256 KiB encoded authority. No eviction/compaction. Incumbent reads can allocate up to their separate 64 MiB ceiling before metadata rejection; no global RSS/fairness/UI-latency claim.
- Shared native target compile registration only. No app call site, bridge, host lifecycle or Sidebar connection.

The [frozen implementation contract](AURELIAN_OPERATOR_ENGINE_RECOVERY_AUTHORITY_STATE_MACHINE_CONTRACT_2026-10-03.md) states behavior and remaining gates. The [production target contract](AURELIAN_OPERATOR_ENGINE_BACKUP_OWNERSHIP_RECOVERY_AUTHORITY_CONTRACT_2026-10-03.md) remains the earlier requirements artifact, not a runtime/provider approval.

## Verification

1. [27 actual native tests](../../ModernTests/ContextRecoveryAuthorityTests.swift), ten optimized repeats: **270 test executions, zero failures/skips**, with **520 explicit completed backend fixtures**. Only the main-thread rejection test does not run both backend fixtures.
2. [Five disposable guard-removal controls](../evidence/operator-engine-foundations/recovery-authority-characterization.json): challenge removal **2** assertion failures; state-digest removal **2**; denial-before-effect removal **1** explicit unexpected-fixture failure; prepared-state certification fence removal **2**; owner fence removal **4**. All compile and fail the intended test; source copies leave the real core unchanged.
3. [32 process-death cases](../evidence/operator-engine-foundations/recovery-authority-process-characterization.json): two candidates × intent/reservation/outcome/certificate transitions × before/after actual backend commit × two repeats. Prior state survives before-commit death; committed state survives after-commit death. Exact reopen reconciliation/replay changes no authority bytes. SIGKILL is not power loss.
4. Independent fixture witness catches rollback of valid old authority/pair. Explicit exact-replica mirror recovery is distinct from empty enrollment. Controlled body files can disappear separately from metadata/witness; these plain synthetic files are not validated native paired-ledger recovery artifacts or a proven independent failure domain.
5. Regressions: **15 backup + 95 authored-work + 3 native identity** standalone tests pass; **16 retention × 3 = 48 executions** and four existing retention controls pass. These incumbent suites retain their own runners; enhanced fixture-completion checks were added only to the new authority suite.
6. [Final scope/index/hash/link/project verification](../evidence/operator-engine-foundations/recovery-authority-verification.json) checks current measured source hashes, immutable historical JSON evidence, all prior index entries and isolated source membership. No full hosted suite/app launch or live workload was rerun.

### Verification correction preserved

An initial standalone run reported zero XCTest failures without proving every Swift fixture completed. The denial guard-removal variant exposed that an escaping Swift test error could be omitted from standalone failure accounting. The new helper now records unexpected errors explicitly and the runner requires both completion markers. Earlier local provisional reports are superseded by the completion-checked final evidence; no historical repository evidence was rewritten.

## Acceptance coverage and limits

The original [38-case specification](../evidence/operator-engine-foundations/backup-recovery-authority-acceptance.json) remains unchanged. The separate [coverage map](../evidence/operator-engine-foundations/recovery-authority-acceptance-coverage.json) records **14 modeled, 14 partial, 10 deferred** cases. “Modeled” is not a production acceptance pass. No authentication, actual body schema/closure validation, provider replication/key recovery, production policy/consent, scheduler/catalog expiration/cleanup, local-effect coordinator, cross-process production owner lease or recovery reservation/activation executor was implemented.

No production roots, external metadata transmission, migration, enablement, commit or push. Existing exact-current restore preflight and all incumbent mutation semantics stay unchanged. Pair descriptors can describe bodies but do not prove their contents, availability or portable authenticity. A fixture witness can reenter synchronously and is trusted/bounded by contract; no remote timeout/authentication mechanism exists.

P0/P1 remain partial; P2–P5 and all six release gates remain pending. This is specification implementation plus isolated fixture verification, not publication/app integration/disaster recovery.

## Next bounded increment

Review an isolated native mutation coordinator joining authority intent/denial, incumbent authored/observation effects and exact outcome reconciliation under owned fixtures. It must enforce the denial overlay for reads/admission and demonstrate that direct paths cannot bypass it before any production enablement. Keep provider selection, actual certified-pair enrollment, scheduling and live restore separately gated. Do not treat this checkpoint as authorization for that next increment.

## Reproduce

Use fresh evidence paths; both tools refuse to overwrite evidence. Full Xcode is required. No install/build/app-launch target is used.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer PYTHONDONTWRITEBYTECODE=1 python3 tools/test_recovery_authority.py --output /tmp/new-authority-unit.json --repetitions 10 --controls
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer PYTHONDONTWRITEBYTECODE=1 python3 tools/characterize_recovery_authority.py --output /tmp/new-authority-process.json --repetitions 2
```
