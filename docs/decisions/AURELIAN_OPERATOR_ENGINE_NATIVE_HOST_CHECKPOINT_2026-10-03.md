# Operator + Engine — isolated native host checkpoint

Task date: 2026-10-03. Tests observed on the machine's local 2026-10-04 clock.

**Decision: establish a reusable native owner and its async validation/lifecycle boundary in isolated fixtures. No running-app/Sidebar wiring or phase/release exit.** The [frozen contract](AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CONTRACT_2026-10-03.md) was written before implementation; its draft-generation refinement is disclosed separately. All six release gates remain pending.

## What changed

- `ContextAuthoredWorkHost.swift` owns one existing bounded read scheduler and one bounded command worker. The native factory's background-only `openHost` reuses one host/store/root; opaque handles bind exact host/window identity. Closing and re-registering a window ID creates a new handle that cannot be addressed with the old one.
- Selection, editor opening, membership reconciliation, and editor completion validate off-main. Store validation completes its I/O before taking the short window metadata lock. Snapshot/read-slot pull, registration, admission, dirty marking, close, pressure, and stop do not acquire the store/backend lock. Legacy synchronous window APIs are not exposed by host handles; mixing those APIs with the host would violate its lock-order contract.
- Pending same-window selections coalesce; older active selections are denied before final application. Exact expected selection, dirty-editor state, and ticket eligibility are checked through the final metadata update. Command queue age and lifetime are monotonic. Final clock sampling now occurs inside the ticket decision lock for command application, write reservation, and existing read publication; clocks are trusted bounded/non-reentrant native providers, not UI delivery callbacks.
- Saves reserve their exact editor binding before calling the incumbent store without the window lock. The store still owns workVersion/head/CAS, exact replay, changed-request rejection, and unknown-commit reconciliation. A reserved write reports its actual store outcome after close/pressure/stop/deadline; cancellation cannot replace a committed/unknown result with a false canceled acknowledgment.
- A separate draft generation prevents a confirmed old receipt from clearing newly edited content. Unknown acknowledgments must reconcile before finish-editor cleanup. Draft bodies remain caller-owned; the future native editor must mark every change and provide explicit recovery on closure.
- Close cancels that window's pending/suppressible active commands and reads, invalidates publication, preserves the original editor binding on a retained handle, removes registration, and queues cache purge. Pressure clears all registered completed read slots and queues cleanup. Stop rejects new work and invalidates registered selections. No syscall preemption, instant quiescence, secure erasure, consumer-copy release, or RSS guarantee is added.
- New source is registered in the native target and standalone harness. All four existing storage/read/namespace/scheduler probe source lists compile with the new dependency. No schemas, default read policy, bridge messages, project migration, or terminal/Rust behavior changed.

## Bounds and tradeoff

The host defaults to **8 active+queued commands plus 8 active+queued reads**, a combined maximum of 16, not eight globally. Each lane has a hard configured maximum of 16. Registration defaults to 32 windows, hard maximum 64. A save's encoded mutation is capped at 131072 bytes; supplied editor-head metadata at 16384 bytes. Tickets retain outcomes, not arbitrary completion closures/pages.

**Cut:** no UI callback backlog, per-window service factory, app enablement, or external execution control.

**Tradeoff:** two bounded serial lanes share a store lock. Either can wait behind cold validation or a writer; fairness and sustained load are not proved. CPU encoding rejects oversized input outside the host lock but is not constant-time for arbitrarily oversized native input. Count/encoded-body bounds are not global resident-memory guarantees across arbitrary independently constructed native services.

New lock order: store -> window -> command ticket -> slot for short validated metadata application; store/backend I/O does not hold the window lock. Existing read publication remains store -> persisted checkpoint -> read ticket -> slot. Host metadata/lifecycle acquires no store lock; there is no new store -> host edge.

## Verification

- Prior baseline: **81 standalone authored-work + 3 ObjC identity tests**, zero failures.
- Current standalone: **95 authored-work + 3 identity tests**, zero failures.
- **161 selected hosted tests**, zero failures/skips, exit 0; actual ModernTests/native framework test build. This is not the complete ModernTests/clean-checkout CI suite. The existing test plan uses `-suite iterm2-tests`; it is not complete credential/production-data isolation proof.
- **14 new host regressions** cover blocked validation and responsive metadata/lifecycle, factory reuse/root denial/main-thread factory refusal, command and read capacity across windows, coalescing, queue expiry, late cancellation/deadline, dirty editor and membership loss, conflicting saves, exact/altered replay, unknown acknowledgment, reserved writes after closure/stop, newer drafts during receipt validation, pressure cleanup, old/foreign handles and window/input bounds. Both backend candidates are exercised except the specifically SQLite factory-wiring test.
- Ten repeated native-host runs pass **140 test executions**, no failures. These are isolated native objects, not live C12 sessions or a sustained performance/RSS experiment.
- Seven disposable host-control variants run five target tests each. Intact: zero failures. Removing final ticket eligibility: **8 expected assertions**; reserved-write outcome preservation: **2**; newer-draft cleanup guard: **2**; factory reuse: **2**. Moving command-clock sampling before its decision lock causes **4** expected assertions, and moving read-publication sampling before its lock causes **4**. An owned slow-clock fixture establishes sampling/cancellation lock order; it is not a production clock/latency benchmark. Failures are confined to their intended target tests, and original sources remain unchanged. The earlier passing 94/160/130-test verification and controls are retained as `native-host-pre-clock-review-*` history, not rewritten.
- Existing publication controls pass their sensitivity expectations: intact zero; late cancel **4**, late deadline **4**, checkpoint identity **6**, persisted publication lock **2**, selection/latest slot **4**. Existing selected-read controls: intact zero; fingerprint removal **9**, namespace lock removal **2**.
- Existing Sidebar harness: **19 passed**; strict TypeScript regeneration agrees byte-for-byte with current JS. Hosted Sidebar JS/HTML/CSS resource identity is recorded separately in evidence.
- Xcode project plist, Python harness syntax, and diff checks pass. Every pre-task staged blob remains unchanged; additions are explicit new task files. No commit/push was made and HEAD remains `d3dfaf0`.

The hosted run reports macOS `linkd.autoShortcut` connection warnings and a sandbox-extension warning, but the final result bundle records 161 passed, zero failed/skipped. These warnings are not silently treated as feature failures or fixed through unrelated app changes.

See [verification](../evidence/operator-engine-foundations/native-host-verification.json), [host controls](../evidence/operator-engine-foundations/native-host-controls.json), and [evidence index](../evidence/operator-engine-foundations/README.md) for source/log hashes, commands, scope and preserved prior index identity. Raw result bundles/logs remain at the recorded temporary paths and are not permanent archives.

## Remaining boundary and next move

This closes the **isolated native host-contract dependency**, not its real-app call sites. The running app still does not invoke this factory, attach an observation admission provider, wire native editor bodies/recovery, dispatch native pressure/window-close events, or publish the new projections. Legacy synchronous APIs remain unsafe to assume main-thread-safe. Global sustained memory/fairness, actual selection-to-visible publication, native restoration, live qualified ingress and C12 remain unproved.

Next, complete comparable legacy JSONL/manifest storage controls, concurrent backup consistency, and observation retention/deletion evidence so the production backend/schema decision has a defensible basis. Do not skip remaining P0/P1 exits to wire the Sidebar. P2–P5 and G-IDENTITY/G-STORAGE/G-BRIDGE/G-RETENTION/G-UX/G-COMPAT remain pending.

Reproduce native host controls with a new output path:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer python3 tools/test_native_host_controls.py --output /tmp/new-native-host-controls.json
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash tools/test_authored_work.sh
```
