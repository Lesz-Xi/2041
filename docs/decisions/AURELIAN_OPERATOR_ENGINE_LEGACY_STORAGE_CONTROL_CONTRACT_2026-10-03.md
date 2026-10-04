# Operator + Engine — legacy storage control contract

Task date: 2026-10-03. This is an isolated characterization slice, not permission to change legacy persistence semantics or connect the native host to the app.

## Question and scope

Establish the missing current JSONL/manifest control against the bundle and SQLite native observation candidates. The operation is persistence and recovery of synthetic observation events, not authored mandate writes. Reuse the bounded owned-process harness; never open the app's store, migrate history, enable a feature, or commit/push.

Use the same deterministic workflow events across candidates: three project identities, 12/48/192 globally unique work IDs, four events per work, fixed dates and a 1024-byte synthetic label. Compare capture/append operation distributions, persisted file-size sums, reopen plus full inventory verification, and twenty warm selected-history queries. Verify a common input fingerprint and exact decoded event equality after independent reopen. Native original-byte envelopes must additionally equal the supplied bytes.

Native registration is measured separately. Native candidates validate native project/namespace membership, original-byte digests and a whole ledger; legacy caches per-work decoded events and has no equivalent qualification/integrity checks. Warm queries and inventory loops are operational comparisons, not equivalent security guarantees. Do not compare these observations directly with historical authored-write timings or claim statistical superiority from two fresh runs. No native observation read-cache optimization is introduced by this slice.

## Fault and behavior controls

1. Add only `CONTEXT_LEGACY_STORAGE_PROBE`-guarded hooks at three existing legacy boundaries: before JSONL publication (after cache update), after JSONL publication (before manifest update), and after manifest publication. A normal build has no hook API or calls.
2. SIGSTOP/READY then SIGKILL only the harness-owned child at each boundary; reopen in independent processes. Preserve a prior work, inspect a new target by its known ID and via the manifest, then replay the same event twice. This characterizes the split publication; it does not establish power-loss durability or a receipt contract.
3. Run corresponding before/after-commit native observation cases on identical seed/target events, checking namespace eligibility and original bytes. Native registration precedes capture and is not part of the capture transaction.
4. Inject a throwing hook at each legacy boundary to compare failed-call cache, disk and manifest visibility; retry once on the same instance. Record append counts and notification behavior, without repairing the implementation.
5. Characterize ordinary current-source cache-before-failure, corrupt-manifest fallback, malformed-line quarantine/trailing handling, and warm-cache staleness using regression tests. These tests pin limitations; a pass does not make the behavior desirable.
6. Demonstrate hook sensitivity with disposable source copies removing each boundary call: the associated process must exit normally without READY, rather than satisfy the requested stopped-writer control. Verify the macro-off source compiles and existing tests pass.

## Acceptance and claim boundary

All synthetic event fingerprints agree across candidates/profiles. Independent reopen checks match the intended event inventory; native envelopes preserve original bytes. Fault expectations are asserted rather than counted as a persistence failure incident. Prior staged blobs, unrelated work and HEAD remain unchanged; only explicit new task files are added to the index. Record source and harness hashes, compiler/SDK, counts, measurements and limits in inspectable evidence. Preserve all earlier checkpoint evidence.

**Cut:** no replacement legacy implementation or migration adapter. **Tradeoff:** the control intentionally exposes weaker legacy semantics; matching event input does not make the storage contracts equivalent. SQLite remains a preferred substrate, not a finalized whole-BLOB production schema. Concurrent backup, observation retention/deletion, sustained/global resource behavior, live host/UI integration, P0/P1 exits and all six release gates remain pending.
