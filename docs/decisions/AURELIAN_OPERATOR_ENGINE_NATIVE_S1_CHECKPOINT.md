# Native S1 denial-before-effect — owned-fixture proof checkpoint

## Scope and result

The authorized next increment supplies the previously missing **S1 compiling sensitivity control** and three narrowly scoped native fixtures. It does not change canonical coordinator/backend/authority/scheduler implementation bytes, the accepted native API or the original contract. No new API-red is claimed: the accepted incumbent surface already supports these tests.

Current evidence: **49 native tests × 10 runs = 490 executions**, zero failures/skips; **940 explicit bundle/SQLite fixture completions**. One new S1 variant plus four retained S2/S4/S5/S6, four S3 and five E variants compile and detect intended failures. **All six named S groups now have fixture sensitivity evidence across fourteen variants**, not fourteen groups or complete coordinator acceptance. The [MC01–MC28 coverage delta](../evidence/operator-engine-foundations/native-s1-mc-coverage-delta.json) explicitly separates each observed subset from its remaining obligation; M08–M14 remain partial/open.

References: [verification](../evidence/operator-engine-foundations/native-s1-verification.json), [unchanged coordinator contract](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md), [historical export/backup checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_EXPORT_BACKUP_CHECKPOINT.md), [master TODO](../plans/AURELIAN_OPERATOR_ENGINE_TODO.md).

## Continuity and preservation

- Reviewed merged base remains `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c` in `Lesz-Xi/2041`.
- The preceding export worktree's exact 27 staged paths were copied from tree `3497f7e8e44a14ea15bd41463a0066375583a13f`, after checking no unstaged changes. Current baseline records their exact hashes and prior repository state.
- Current task checkout: `/Users/lesz/Developer/Aurelian_worktrees/native-s1-4bln_m_l/checkout`, branch `feat/operator-engine-native-s1-4bln_m_l`.
- Evidence root: `/Users/lesz/Developer/Aurelian_worktrees/native-s1-4bln_m_l`. Compiler/runtime logs, disposable variants, baseline/primary snapshots and preliminary/corrected attempts remain local provenance, not guaranteed durable archive or a published commit. Task date follows conversation context; local test logs retain their actual machine timestamps without normalization.
- The primary repository's HEAD, branch, index, porcelain status and dirty tracked contents are compared with `primary-before.json`; prior export worktree state/source bytes are compared with `baseline.json`. The accepted contract, prior native checkpoints and reports, original authority acceptance specifications, PBX and canonical native implementation remain unchanged.
- No commit/push, app launch/enablement, live-data migration, production-root operation, provider enrollment/transmission, human trial or Twin child runner occurred. Synthetic subprocess lock/death probes are test fixtures, not agent delegation.

## What S1 actually measures

1. `testS1PersistedDenialPrecedesPhysicalDeletion` independently reads the physical authority checkpoint at `afterIntent`, `afterReservation`, `beforeDeletion` and `afterDeletion`. It verifies its payload digest and decodes the persisted authority snapshot, not the coordinator's cached machine. Durable qualified denial exists before reservation/effect; the effect ID is absent at intent and present at reservation. Observation bytes remain exact before deletion. After cleanup, target history is removed, unaffected envelope history and authored bytes are preserved, the outcome is committed and a separate coordinator reopen reconciles committed.
2. `testS1AuthorityCommitRefusalNeverStartsLocalEffect` refuses authority publication before its commit. The result is `notRecorded`/`notAccepted`, no effect boundary is entered, all three physical ledgers remain byte-identical, no intent/denial exists on physical readback, and independent reopen grants the still-live target admission.
3. `testS1LostIntentAcknowledgmentDoesNotReserveOrDelete` throws after durable authority publication. Physical readback shows intent denial with no effect ID. It returns `pendingUnreserved`/`accepted`, enters no effect boundary, preserves both content ledgers, and reopened admission remains denied without automatic resume.

The test observer uses raw physical fixture reads at trusted hooks **outside backend capture reservations**. It does not re-enter the managed gate, call host/window APIs, mint authority or spawn an unjoined effect. Hook and observer behavior is bounded/trusted; this does not authenticate a hostile filesystem.

### Disposable control and alternative rejected

`tools/test_native_s1_control.py` first runs an intact positive baseline. Its disposable clone changes only the physical authority adapter's publication timing: valid intent/reservation envelopes are acknowledged to the local machine and retained privately, then physically flushed **after the real observation deletion CAS**. Existing command scope, validation and same-CAS receipt guards remain. The independent physical observer sees `denied=false` at `beforeDeletion` on both backends and fails the exact `S1_DURABLE_DENIAL_BEFORE_EFFECT` assertion twice. Both fixtures nevertheless reach `S1_EFFECT_COMPLETED`, then independently reopen/reconcile committed.

Alternative: remove intent creation outright or fabricate an in-memory denial flag. Those can stop at missing-intent/receipt guards, or test the local cache rather than persistence, so they do not isolate denial-before-effect ordering. **Cut:** no new public fault mode, backend implementation or runtime authority shortcut. **Tradeoff:** the test-only mutant must temporarily cache valid authority bytes to retain other guards long enough to exercise actual cleanup; it exists only in disposable evidence and never canonical implementation.

## Actual verification

| Evidence | Observed result | Limit |
|---|---|---|
| Three new intact fixtures | Both bundle and SQLite complete, zero failures/skips | Initial selected run is not added to the ten-run total |
| Current full native compile/run | 49 unique tests, 94 backend completions | Standalone owned fixtures, not matching full app build |
| Ten current binary runs | 490 executions / 940 explicit backend completions, zero failures/skips | One exact hash-bound binary, fresh roots each run; additional preliminary run excluded |
| S1 delayed physical publication | Intact baseline passes; mutant compiles, exact before-effect assertion fails on both; both actual effects complete | Single ordering violation, receipt/scope guards retained; not an implemented runtime mode |
| Retained mutation/publication/export controls | 4 + 4 + 5 variants compile and fail intended tests on both candidates | Combined with S1: fourteen variants representing six S groups; not full matrix acceptance |
| Type refusals | Five intended compiler refusals with positive baseline | Non-grant/encoding boundaries, not production certification |
| Existing SIGKILL/reopen harness | Ten cases pass on current source | Existing deletion boundaries, not new async-death, power-loss or app recovery |
| Fresh standalone regressions | Authored 95 + native identity 3; backup 15; retention 16; authority 27 | Model/store fixtures, not complete host/app regression closure |
| Scheduler sensitivity | Five intact selected tests and five intended-failure variants | Incumbent scheduler scope; original runner retains hashes but not individual raw logs |
| Node source checks | 24 pass, zero failures/skips/cancellations | Exactly three named source files, not hosted CI |
| Provenance/shape | Nested reports/sources/log hashes, variant hashes, binary/repeat manifest, TODO IDs/links, AST, whitespace, PBX and repository preservation | Hashes/local archives are not authenticity, independent review or release approval |

Commands and source/log hashes are retained under the evidence root. The Node files are `tests/aurelian_sidebar_rename_test.mjs`, `tests/aurelian_build_ci_contract_test.mjs`, `tests/aurelian_workspace_restoration_test.mjs`. Current shell regression logs retain native test results; the incumbent retention/scheduler runners summarize execution and source/log hashes but discard individual raw native logs. That limitation is explicit, not repaired by inventing rehydratable evidence.

### Preserved attempts and corrections

`s1-first-intact` is the initial three-test green; `s1-control-first` contains the intact/mutant S1 proof; `s1-full-native` is the current full compile/run; `s1-repeat` is the sole ten-run total. The first death-harness invocation omitted required `--compile-manifest`, exited at argument parsing and ran no case. `s1-death-regression-driver.log` preserves that error; the corrected command uses the exact current compile manifest and records ten completed cases. Nothing is overwritten or counted from the failed invocation. Earlier export/selected-read/vertical-slice API-red, failures, harness corrections and 200/320/460-run evidence remain unchanged.

## Scoped review and next boundary

Combined expert review checked correctness, data integrity, trust boundaries, structure, type safety, error/observability, test coverage and smallest-change direction. No material native implementation defect was found in this test/control increment. Provenance review strengthened the consolidated inventory to include generated Swift runners/baseline probes, disposable variant sources and current regression-source hashes; the first verifier report remains retained separately. The conservative choice is to leave runtime bytes untouched. This is **scoped self-review, not independent implementation approval**.

Next bounded current-API work: **MC25 two independent same-effect clients with physical commit accounting**, then MC26 different-ID repeated namespace attribution, MC11 outcome acknowledgment loss, MC06 reservation acknowledgment loss and MC14/MC20/MC01/MC24 typed-unknown/unavailable/bounds gaps. Native mutation lifecycle/abort/cancel/close semantics require an explicit reviewed contract amendment; selected-read cancellation is not mutation cancellation. Do not add eligible backup/certification, general writers or app wiring to make a pending row green.

Matching full native/app/hosted verification, independent review, production schema/policy/authority/provider/key/consent selections and publication approval remain separate gates. Logical deletion is not secure erasure. SIGKILL is not power loss. Historical acknowledgment is not renewed admission or a restore grant. P0/P1 remain partial; P2–P5 and all six release gates remain pending.
