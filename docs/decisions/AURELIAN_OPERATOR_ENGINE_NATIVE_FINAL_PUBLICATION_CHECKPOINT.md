# Native managed final-publication — owned-fixture checkpoint

## Scope and outcome

The already-authorized Section 11 fixture increment now implements a **prepare → final native slot publication** seam for managed selected authored pages. Twelve new native tests exercise it on bundle and SQLite. S3 has four compiling negative variants with intended assertion failures on both backends.

This is **MC16 selected-read publication subset evidence**, not complete MC16/MC01–MC28 acceptance, production privacy readiness or a release pass. Managed async observation delivery, export/backup surface closure, S1, full matching Xcode/hosted verification, independent review and app-host wiring remain open. P0/P1 stay partial; P2–P5 and all six release gates stay pending.

References: [coordinator contract](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_COORDINATOR_CONTRACT.md), [prior synchronous checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_MUTATION_VERTICAL_SLICE_CHECKPOINT.md), [current verification](../evidence/operator-engine-foundations/native-final-publication-verification.json), [master TODO](../plans/AURELIAN_OPERATOR_ENGINE_TODO.md).

## Source continuity and authorization

- Reviewed merged base: `451c2a88ef5c3fe042681ac7d7d311fd3a4fb00c` in `Lesz-Xi/2041`.
- The prior temporary source directory no longer exists. Its staged Git objects survived. Fifteen explicitly enumerated task paths were reconstructed at tree `f9a1bb39bd946c6380c30ed97949ec34adf9562d`; this recovers the staged synchronous checkpoint, not missing unstaged changes.
- Current isolated checkout: `/Users/lesz/Developer/Aurelian_worktrees/native-publication.QmXJQHl3/checkout`, branch `feat/operator-engine-native-final-publication`. No new commit or push.
- `primary-before.json` and the final verifier prove the primary repository's HEAD, branch, index bytes, porcelain status and previously dirty tracked content unchanged. Its HEAD remains `a540849a910d49051dd54ee917705786bdfbe54f`; unrelated rendering/Sidebar work was not staged, reset or edited.
- Prior synchronous checkpoint, codec report and 200-execution verification JSON remain byte-identical to the recovered tree. Their S3-unexecuted statements are historical/local-harness coverage, not the current combined result.

Evidence/log root is `/Users/lesz/Developer/Aurelian_worktrees/native-publication.QmXJQHl3`. The machine-readable report records exact source/harness hashes, artifact locations/digests and the recovery tree. These are fixture provenance records, not hostile-filesystem authentication or a published commit.

## What changed and why

1. **Opaque native metadata and fixed slots.** `NativeManagedSelectedReadSlot`, binding, request and candidate types are client-bound/non-Codable. A coordinator admits at most 32 live slots; selection replacement/discard/cancellation remain pure metadata. A snapshot is an already-published authored copy, not observation admission or an erasure guarantee.
2. **Separate preparation and publication.** `beginSelectedRead` binds selection, latest ticket and a trusted monotonic deadline; `prepareSelectedRead` captures bounded page, exact physical pair and authority digest under the existing shared gate. The two calls are synchronous/background-only; their separation permits pending work without inventing a queue, scheduler or delivery callback.
3. **Final publication owns the fence.** `publishSelectedRead` reacquires the same independent-instance file gate, validates native owner/client/request, exact authority and physical source stamps, then retains the gate through the incumbent authored reservation → ticket → fixed slot publication. No host/window/consumer callback runs inside the backend reservation.
4. **Cancellation and expiry are sampled at the real boundary.** Reuse the existing ticket/slot final-clock and selection checks. Changed captured stamps produce stale refusal. A previous published result remains historical; replay does not mint a new result or renew eligibility.
5. **No authoring/effect semantics were replaced.** Namespace denial still precedes cleanup; same-ID reconciliation does not resume effects. Authored bodies and old receipts remain independent historical material. Unmanaged read/scheduler/storage regressions remain supported.

Chosen approach: reuse the existing fixed ticket/slot rather than create a parallel consumer-delivery API. The alternative arbitrary callback could introduce lifecycle re-entry under a retained gate/reservation and violate Section 11. Tradeoff: fixed pull publication is less flexible and is not yet attached to the app-owned scheduler/host. This increment does not expose another writer or choose a production schema.

Slot deadlines are 1–5000 ms, default 1000 ms; overflow rejects. Selected pages retain the incumbent maximum 32 records and 524288 body bytes. These bounds and 32 slots per coordinator are **not** global memory, fairness, throughput, main-thread latency or deadline-preemption guarantees. Filesystem/SQLite calls are not preempted.

## Actual red, green and negative evidence

| Evidence | Observed result | Boundary |
|---|---|---|
| Incumbent baseline graph | Compiles with matching Xcode toolchain/SDK | Not API-red by itself |
| Added two actual API XCTests before implementation | Fails at missing `makeSelectedReadSlot` | Downstream missing members were not independently diagnosed |
| Expanded current native suite | 32 unique tests / zero failures and skips | 20 retained tests + 12 new tests |
| Ten current suite runs | 320 executions / 600 explicit backend fixture completions | Fresh owned roots each run; same compiled binary |
| Four S3 variants | Compile, fail intended assertions on bundle + SQLite | Final authority stamps: 6 assertions; observation physical stamp: 4; shared final gate: 2; request ticket identity: 4 |
| Current S2/S4/S5/S6 harness | Four compiling intended-failure variants, both backends | S1 remains unexecuted; this harness itself does not contain S3 |
| Existing SIGKILL/reopen harness | Ten cases pass with current sources | Five deletion interruption boundaries × two backends; not async death/power-loss proof |
| Authored + native identity | 95 + 3 pass | Existing standalone regressions |
| Authority / retention / pair backup | 27 / 16 / 15 pass | Owned model/store regressions, not certified recovery |
| Existing selected scheduler controls | Five intact cases and five compiling intended-failure variants | Late cancel, deadline, checkpoint, reservation and selection |
| Selected Node source regressions | 22 pass / zero failed, skipped or canceled | Two explicitly selected files, not the historical full 24-test CI source run |
| Final provenance/shape checks | Pass | Current source hashes, historical preservation, primary preservation, Python AST, working/staged whitespace, PBX plist syntax |

The initial API-red verifier incorrectly demanded diagnostics for all four missing methods. Swift stopped the chain at its missing factory. The failure log was kept unchanged; the corrected verification records only the actual missing member. The exact initial test source was recovered and verified against its captured SHA-256, not inferred from a later green compile.

The earlier 22-test first-green run is retained separately and not added to the 320 current executions. Sensitivity runs are negative controls, not passing test totals. SIGKILL is not power loss; independent gate fixture instances are not live-window/C12 performance or hostile storage proof.

## New test obligations demonstrated

- Captured page fails after persisted namespace denial even while target payload remains physically present; a freshly prepared authored page preserves historical authorship without renewing admission.
- Captured page fails after committed purge, after cache warming, and after changed observation physical bytes even with unchanged authority revision/logical history.
- The shared final-publication gate excludes an independent supported denial until slot publication completes; failed contention does not accept an intent.
- Reopened/foreign clients, borrowed tickets, superseded slots, changed selections, discard and late cancel/expiry cannot publish a pending page.
- A trusted publication-boundary clock change is observed by the existing locked publication check; post-publication cancellation does not rewrite the completed result.
- Slot-capacity and lifetime bounds reject invalid requests; releasing dead slots permits fresh admission without a global-capacity claim.

## Remaining work / review status

No additional material defect was found in the scoped final-publication review. This is not an independent approval. M08–M14 remain partial/open, with MC16's managed selected-read subset and S3 now supported by the linked evidence.

The next bounded move is to close the **MC18/MC19 current export/backup boundary** in the accepted managed fixture support table: prove denial while cleanup is rejected/unknown, preserve permitted historical provenance after purge, and keep preview/diagnostic APIs distinct from eligible backup publication/certification. Do not add a managed backup grant, general writer, abort transition or consumer callback without a contract amendment.

Then finish S1/full MC coverage, matching Xcode/hosted checks and independent review. Commit/push, app enablement, production/live-root conversion, provider enrollment, human trials and Twin child execution are not authorized by this checkpoint.
