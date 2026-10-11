# Native managed export/backup boundaries — owned-fixture checkpoint

## Scope and outcome

The already-authorized Section 11 support-table increment adds **explicit project-scoped authored and observation previews** plus a **count-only managed backup diagnostic**. Fourteen new tests extend the prior 32-test native suite to 46. These read routes are background-only, closed/non-Codable and synchronous under the shared gate.

This establishes the **MC18 scoped-preview subset and MC19 non-grant diagnostic/legacy-rejection subset**, not complete MC18/MC19 or MC01–MC28 acceptance. There is no managed eligible-backup publisher, certificate request, restore grant/activation, destination selection, derived-context delivery, consumer callback or app wiring. S1, full matching native/hosted verification and independent review remain open. P0/P1 stay partial; P2–P5 and all six release gates stay pending.

References: [coordinator contract, Section 11.8](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md), [prior selected-read checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_FINAL_PUBLICATION_CHECKPOINT.md), [current verification](../evidence/operator-engine-foundations/native-export-backup-verification.json), [master TODO](../plans/AURELIAN_OPERATOR_ENGINE_TODO.md).

## Source continuity and authorization

- Merged reviewed base remains `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c` in `Lesz-Xi/2041`.
- The prior isolated worktree's complete 21-path staged increment was copied from tree `e82da89b689f6cb5835347e5cfb8b7a48dab8aea`, after verifying that it had no unstaged changes. No source was recovered by guessing from prose.
- Current isolated checkout: `/Users/lesz/Developer/Aurelian_worktrees/native-export-backup.u6scrzda/checkout`, branch `feat/operator-engine-native-export-backup-u6scrzda`.
- Evidence/log root: `/Users/lesz/Developer/Aurelian_worktrees/native-export-backup.u6scrzda`. Raw compiler/test logs and fixture-correction attempts remain there; they are local provenance, not guaranteed durable archive or a published commit.
- Final verification compares the primary repository's HEAD, branch, index bytes, porcelain status and previously dirty tracked content against `primary-before.json`. It also compares prior worktree index/source bytes and unchanged historical checkpoint/evidence files.
- No commit, push, app launch/enablement, migration, production/live-root operation, provider enrollment/transmission, human trial or Twin child runner was performed. The small child process in one XCTest is a joined read-only lock probe against synthetic fixture files, not agent delegation.

## Decision and implementation

1. **Keep saved authorship separate from denied observations.** `.authoredExportPreview(projectID:)` retains the scoped authored ledger, receipts and historical aliases, never observation event bodies. Pending/rejected namespace cleanup does not rewrite saved authorship or re-admit the retained alias.
2. **Apply authority denial before observation preview return.** `.observationExportPreview(projectID:)` refuses still-present histories in a denied namespace even when cleanup is rejected. After proved purge, it can return scoped tombstones and unaffected original envelope bytes. Another registered project's unaffected preview remains available; unknown projects fail. Namespace records in the archive are historical source metadata, not current admission decisions.
3. **Use a distinct wrapper, not a reopenable native checkpoint.** `NativeManagedExportPreview` carries project, authored/observations kind and explicit preview bytes with schema `aurelian.fixture-managed-export-preview.v1`. The whole wrapper is rejected by incumbent authored/admission/backup decoders. It is not a destination, backup, continuing admission or automatic import capability. Previously returned bytes remain historical copies; they cannot be recalled.
4. **Capture privately and expose only counts.** `.backupDiagnostic` refuses unresolved intent, including a denied empty namespace with no event body, and refuses denied payload after rejected cleanup. It copies physical observation → authored bytes under simultaneous reservations; then releases both before managed identity/current-pair/closure validation, encoding-independent inspection and trusted hooks. Only `ContextCheckpointBackupInspection` escapes in `NativeManagedBackupDiagnostic`; no raw pair or native snapshot is returned.
5. **Retain the shared gate through synchronous return.** Independent supported denial contends until final preview/diagnostic publication finishes. No authority/store/admission/editor/window lifecycle or encoding is placed in the raw capture callbacks. A valid purge receipt before outcome publication can support a historical observation preview but not an all-root backup diagnostic; exact reconciliation is required to close the intent first.

Chosen approach: reuse the incumbent pure pair inspection internally, discarding the snapshot/body representation at the type boundary. Alternative: expose `ContextCheckpointBackupSnapshot` to callers and add a later publication/certification check. That would create a new grant-capable surface before its authority/certification protocol is selected, so it is cut. **Tradeoff:** diagnostics cannot be used to publish/recover anything, and these previews still reconstruct bounded whole ledgers rather than a production indexed projection. Native destination selection, consent/disclosure, eligible publication and restore remain separate obligations.

Bounds retain 40 MiB decoded pair and 64 MiB physical pair/encoded preview checks, plus existing managed-envelope limits. These are allocation/content boundaries, not global RSS, UI latency, fairness, deadline preemption or secure erasure proof. Participating native writers must obey the gate; hashes/identity/locks do not authenticate a privileged writer ignoring the protocol.

## Actual red, green and negative evidence

| Evidence | Observed result | Boundary |
|---|---|---|
| Actual API-red | Incumbent graph compiles; added tests fail at missing `authoredExportPreview` and `backupDiagnostic` | `observationExportPreview` was not independently diagnosed in that chained expression; no invented missing-member result |
| Current expanded native suite | 46 unique tests, zero failures/skips | 32 retained + 14 new, owned bundle/SQLite fixtures |
| Ten strengthened current suite runs | 460 executions / 880 explicit backend completions | Same current binary, fresh synthetic roots each run; preliminary runs not added |
| Five E controls | All compile and fail intended assertions, with bundle/SQLite completions | Denied payload, unresolved empty namespace, export gate, diagnostic gate, reservation-release placement |
| Five type guards | Positive baseline compiles; each negative fails at the intended type boundary | Diagnostic/preview → backup publication, diagnostic → restore assessment, both → Codable encoding; not runtime production certification |
| Current retained mutation/publication controls | Four S2/S4/S5/S6 + four S3 variants compile and fail intended assertions | Thirteen total variants with the five E controls are not thirteen groups or six-of-six acceptance; S1 remains unexecuted |
| Existing current-source SIGKILL/reopen harness | Ten cases pass | Existing deletion boundaries only; not new async delivery death, power loss or app disaster recovery |
| Authored/native identity, pair backup, retention, authority | 95 + 3 / 15 / 16 / 27 pass | Standalone model/store regressions |
| Selected scheduler controls | Five intact cases plus five intended-failure variants | Existing unmanaged scheduler contract, no new app scheduling claim |
| Node source regressions | 24 pass, zero failures/skips/cancellations | Three explicitly named source-test files; not hosted/app CI |
| Final provenance/shape checks | Source/harness/log hashes, primary/prior preservation, TODO IDs/links, Python AST, whitespace and PBX syntax checked | Not matching full native build, independent review or release acceptance |

### Preserved failures and harness corrections

- `export-api-red` retains the exact red test and coordinator bytes, baseline compiler log and actual missing-member report.
- `export-first-green` compiled but failed because the test decoder incorrectly used ISO-8601 for the authored codec's numeric dates. Only the test decoder was corrected; incumbent codec semantics were not changed.
- `export-expanded-first` / `export-expanded-second` retain test-only compilation failures from incorrect incumbent helper/member names and then an omitted `try`/local redeclaration. They are not implementation regressions or green evidence.
- The initial E5 control detected SQLite reservation placement but a same-process bundle writer did not adequately test that boundary. That report remains in `export-controls`. The strengthened current test adds a read-only independent-process bundle lock probe, joined and bounded by a two-second child alarm, in addition to the owned physical writer check. `export-strong-controls` now detects the misplaced hook on both candidates. No incumbent backend lock implementation was silently changed.
- `export-expanded-green`, `export-final-native` and `export-repeat` are preliminary/historical local runs. The current claim binds only `export-strong-native`, `export-strong-repeat`, current controls/type guards and their captured source/helper hashes.
- `export-final-verifier-first-failure.log` retains a documentation-verifier failure: its numeric-ID regex counted 129 checkbox bullets but omitted 48 requirement/18 test table rows. The corrected verifier checks all 195 unique rows, exact R01–R48/T01–T18 coverage and six still-open release gates. This correction changes no implementation/test evidence.

## Review and remaining work

No additional material native implementation defect was found in the scoped review after strengthening reservation sensitivity and ensuring the project fixture has actual authored work/receipt/alias content in both projects. The final expert review found and corrected a low-severity verifier provenance gap: control summaries now rehydrate/hash-check nested reports, disposable variant sources and compiler/test logs; compiler type-refusal diagnostics and sources are also checked directly. Earlier verification reports remain retained at the evidence root. This is a scoped self-review, **not independent implementation approval**.

The complete typed unknown/unavailable/lifecycle delivery surface remains partial. Executed cases cover rejected/pending cleanup, unexplained inconsistent drift, missing gate/foreign owner, and a proved purge whose authority outcome publication fails. They do not turn the coordinator's entire unknown enum surface into a demonstrated pass.

The next bounded move is **S1 and the remaining MC coverage/acceptance delta**, followed by matching full native/hosted checks and independent review. Do not add eligible backup/certification, general writers, abort/lifecycle transitions or app wiring merely to turn a pending row green. Publication approval and production recovery selections remain separate gates.
