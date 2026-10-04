# Operator + Engine — isolated native host contract

Task date: 2026-10-03. Contract frozen before implementation.

## Scope and authorization

Implement and test an isolated native host boundary. No PseudoTerminal/Sidebar wiring, runtime enablement, migration, external execution, model acquisition, human experiment, or commit/push. Existing staged and unstaged work is protected. P0/P1 remain partial; all six release gates remain pending.

## Object and cut

The object is one native app/store owner with opaque window handles, not a scheduler per window or a generic agent-state container. The factory reuses one host for its opened store/root. Independent fixture factories remain possible; this is not a process-wide prohibition against arbitrary native object construction.

Cut: no callback-delivered pages or UI-wait API. Consumers poll bounded ticket metadata and pull the window's one read slot. Host-created selections are private: legacy synchronous selection APIs must not be mixed with host use.

Tradeoff: a bounded command lane and the existing bounded read lane share one owner/store but use two serial workers. Defaults are eight active+queued commands and eight active+queued reads, combined maximum sixteen, not eight globally. Each configured lane has a hard maximum sixteen. Native registration defaults to at most 32 windows (hard maximum 64); this is a defensive object-count bound, not live-session capacity proof. Store serialization may delay one lane behind the other. Admission/metadata never takes the store/backend lock.

## Required contract

1. `ContextAuthoredWorkServices.openHost` is background-only, reuses its one host, and rejects incompatible roots through the incumbent factory. It remains unused by the running app and does not add an observation admission provider.
2. Handles bind exact host identity and native selection identity. Foreign, removed, or closed handles fail closed. Reopening a window ID creates a new handle; an old handle cannot address it.
3. Selection/open-editor/reconciliation/finish-editor validation runs off-main. The store lock may cover a short final native metadata update, but a window lock never spans backend I/O on this path. Snapshot, read-slot pull, dirty marking, registration, close, and admission are metadata-only.
4. Selection commands capture expected context. Pending selections for the same window coalesce; active older selections are denied before final application. Final ticket eligibility is locked through the short selection/editor update. Invalid targets, stale context, and dirty editors leave the existing target/editor intact.
5. Save captures an immutable editor binding and reserves it before calling the store. All exact kind/head/workVersion/request-ID checks remain mandatory; the store owns persisted CAS and receipt/replay semantics. A save past its native commit reservation cannot be reported canceled merely because pressure/close/stop arrives. Its ticket reports the actual committed/rejected/unknown result. Reservations prevent editor retarget/discard/dirty mutation while that save is active.
6. Close invalidates read publication immediately, cancels that window's pending work and suppressible active work, preserves an original dirty editor for explicit recovery on a retained handle, and removes registration. Close never waits for blocked I/O. No draft bodies are owned by the host.
7. Pressure cancels suppressible commands/reads, clears every registered completed read slot, and schedules cache purge. Stop also rejects future admission. Neither promises syscall preemption, instant quiescence, secure erasure, consumer-copy release, or RSS recovery.
8. One draining Dispatch block per command lane; no unbounded callback backlog. Request tickets retain one bounded outcome, not closures/pages. Native save input must fit the existing authored record-body bound before retention in the queue. Expiry is checked before read/validation and final metadata application; once write reservation begins, actual store outcome wins over expiry/cancellation.
9. Lock order for new command publication: store -> window -> command ticket -> read slot. Metadata/lifecycle uses host -> window/read scheduler -> ticket/slot, without store I/O. No new store -> host edge. Legacy window -> store methods are not exposed by host handles.

## Acceptance tests (both backend candidates)

- Shared factory identity/root denial and no main-thread factory I/O.
- Main-thread metadata/selection admission/close/pressure stay responsive while native validation or save I/O is blocked; active tickets do not falsely complete.
- Two windows keep independent work/editor bindings; rapid accepted selections coalesce and only latest eligible target applies.
- Active+queued command saturation is explicit; queued cancellation reclaims capacity.
- Dirty editor survives selection rejection, pressure, membership loss, and closure; old/foreign handles cannot retarget it.
- Exact two-window conflicting saves produce one committed result and one conflict. Unknown acknowledgment can reconcile by exact request replay; altered-body replay is rejected.
- Closure and late cancellation/deadline inside blocked validation suppress metadata application. Saves already reserved return the real result even after stop/closure.
- Completed read slots are cleared by pressure/close; canceled active reads cannot publish later; owned caches purge after draining.

## Verification boundary

Run standalone native regressions before and after; register new production source in the native target and standalone harness; run selected hosted regressions if the matching existing toolchain can build safely. Use temporary owned stores only. Test logs and source hashes accompany evidence. Do not claim main-thread app responsiveness, C12, production backup/retention, or a phase/release exit from these fixtures.

## Implementation refinement discovered during verification

A receipt can be exact yet refer to an older draft than the editor now contains. Host dirty marking therefore rotates a separate draft generation; only a confirmed/reconciled save of that generation permits finish-editor cleanup. A new dirty mark during blocked receipt validation rejects cleanup and preserves the editor binding. Native editor integration must mark every draft change; the host does not inspect or persist caller-owned editor bodies.

Queued saves are limited to 131072 encoded mutation bytes (slightly stricter than the record-body-only limit); supplied editor-head references are limited to 16384 encoded bytes. Save/finish admission also requires the exact current native editor binding. Encoding is CPU work outside the host lock, not a constant-time UI-latency guarantee for arbitrarily oversized native inputs. These are input-retention limits, not decoded-heap/RSS bounds.

Final concurrency review also identified pre-lock timestamp sampling as an avoidable decision gap. Command application/write reservation and existing read publication now sample their trusted bounded/non-reentrant native clock inside the ticket decision lock. A paired owned-clock/cancellation fixture and two disposable early-sampling controls verify this ordering. Earlier completed evidence is retained under `native-host-pre-clock-review-*` names; final verification records the tightened sources.

The implementation and evidence are summarized in the [native host checkpoint](AURELIAN_OPERATOR_ENGINE_NATIVE_HOST_CHECKPOINT_2026-10-03.md).
