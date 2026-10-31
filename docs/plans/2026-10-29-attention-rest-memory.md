# Plan: who needs me, sessions that rest, and what changed since I looked

**Date:** 2026-10-29
**Status:** Idea 1 built: phases 1–4 are verified and committed, on branches `feat/2041-attention-queue` (2041) and `feat/tui-tab-status` (Twin-Sparrow). Ideas 2 and 3 are not started.
**Owner:** Chief decides. Claude plans and builds on approval.
**Prerequisite:** PRs #12–#16 merged (handoff: `docs/handoffs/2026-10-29-pr-12-16-review.md`), because idea 3 builds on #14's git-status cache.

## Why these three, and the one sentence that filters them

This arc showed four things:
- 2041 holds about 37 live sessions that are never closed.
- Agents work in many of them at once.
- Their busyness was invisible until it froze the app.
- 17,002 leftover files arrived in `~/Developer` unseen.

The object of design is **Chief's attention across many long-running agents**, not terminals.

> **2041 is a workspace where many agents work and one person stays oriented. It shows who needs you and what changed, and it is as quick in week three as on day one.**

The sentence rejects:
- a chat panel inside 2041 (the TUI owns conversation);
- a dashboard per agent;
- a notification for every line of output;
- any feature that does main-thread work proportional to file system, git or session count.

## Rules every phase keeps

1. **The main thread never waits on git or on anything that grows** (`tests/aurelian_main_thread_test.mjs`). New work goes through the bounded off-main runner and cache from #14.
2. **One change, one branch from `main`, one PR**, with a guard test shown failing on the old code. If the git rule is adopted, try it live through `run/2041`.
3. **Measure before and after.** The health probe (`~/Library/Logs/2O41-health.csv`) is the baseline for main-thread round-trip, sessions and saved-state size.
4. **One vocabulary across the app:** the repo line's tokens (orange = attention, green = done/sync). No new colour system.

---

## Idea 1 — The attention queue: "who needs me?"

**Transformation:** Chief knows, at a glance, which sessions are waiting for them and why, and gets to the next one with one key. Chief no longer finds out by visiting.

### What exists (verified in code)

- **OSC 21337 tab status** (`sources/VT100/iTermSessionTabStatus.swift`, `VT100Terminal.m` `-executeSetTabStatus:`). Per session it carries an indicator colour, status text, a status colour and a detail line, each settable or clearable.
- **The Claude Code hook (`cc-status`)** reports working / waiting / idle (`sources/ClaudeCode/ClaudeCodeOnboarding.swift`). It is surfaced today only in the Toolbelt "Session Status" tool (`sources/Toolbelt/ToolStatus.swift`).
- **Tab status changes already reach `PseudoTerminal`** and the sidebar push path. #14 coalesced that path, so status updates are cheap now.

### Decision

A thin **meaning layer** over the existing transport, plus a **placement**, the sidebar and header. No new protocol.

| State | Meaning | Mark (sidebar row) | Clears when |
|---|---|---|---|
| `waiting` | the agent is blocked on Chief | orange dot + one-line reason ("approve: push PR #14") | the agent changes state |
| `done` | finished since Chief last looked | green dot + short result ("4 files changed") | Chief focuses the session |
| `failed` | stopped with an error | red-ish dot + the error's first line | Chief focuses the session |
| `working` / `idle` | nothing for Chief | no mark (at most a quiet activity hint) | — |

- **Producers:**
  - The Twin-Sparrow TUI emits OSC 21337 with `status=waiting|done|failed|working` and `detail=<reason>`.
  - The `cc-status` hook maps onto the same states.
  - Any other program falls back to working/idle from output activity. It is never marked "waiting" by guesswork.
- **Header:** a count, "2 need you", appears only when non-zero. It names the jump key.
- **Jump:** go to the oldest `waiting`, then `failed`, then `done`. ⌘J is taken (Jump to Selection) and so is ⌥⌘J (Script Console), per `MainMenu.xib`. The proposal is ⇧⌘J, which is free in the main menu. Check profile key mappings before binding.
- **Accessibility:** each row's VoiceOver label includes the state and the reason. The count is announced when it changes from 0.

### Decided by Chief (2026-10-29), after three rounds on Paper and in HTML

- **Marks are icons, Phosphor Light, 14 pt, one colour each.** Dots, rules, tinted tiles and words were tried and cut.

  | State | Icon | Motion |
  |---|---|---|
  | Waiting | `seal-question` | pops in, then the question mark tilts every 2.4 s until the agent moves on |
  | Done | `seal-check` | stamps in once, the check lands after |
  | Failed | `seal-warning` | one small shake on arrival |
  | Working | the Design Lab's Tell, thinking (12 dots) | a brightness wave runs clockwise round the ring and each dot swells and leans as it passes; the Lab's pose eased 14% a frame, 909 ms a turn. Monochrome (`--sb-working`): grey up to snow white on the dark themes, up to near-black on light; the brightness is stretched so the brightest dot is the full ink. Replaced the `spinner-gap` comet, then the gold, on 2026-10-29 at Chief's request |
  | Resting | `coffee` | steam rises, muted (for idea 2; native does not send it yet) |

  Colours: waiting `#C2570C`, done `#2E8A44`, failed `#B4382F` (lighter in the dark themes); working is monochrome (its brightest dot snow white on the dark themes) and resting stays muted. Reduced motion shows every end state at once (working holds the Lab's still pose). A mark only plays its arrival when its state changes, and looping marks share one clock.
- **The header keeps the dot pill:** "● 2 need you ⌃⌘J" (Paper: "Icons · Needs you").
- **Header pill, revised 2026-10-29 (Chief chose B, Frame):** monochrome. The orange meant only "waiting", and the count now covers failed and done too. A rectangle drawn by a hairline, the key in a key cap, and a 4 pt square mark in the working ink (snow white on dark). The mark blinks like the terminal's cursor: a hard on/off at 530 ms for about 8 s after the count rises, then steady; steady from the start under reduced motion. Paper: page "Needs you · pill".
- **Header pill, revised 2026-10-31 (Chief):** the mark takes the sidebar's needs-you orange (`--sb-waiting`: `#E0823A` on dark, Graphite and Carbon, `#C2570C` on light); the words and frame stay in ink. The words read "1 to check" / "2 to check", one form for any count and true of waiting, failed and done alike; VoiceOver says "1 session to check".
- **Jump key: ⌃⌘J** (changed from ⇧⌘J during phase 3; Chief kept it after using it). ⌘J is Jump to Selection, ⌥⌘J is the Script Console, and ⇧⌘J is Jump to Mark.
- **Rows never reorder.** A mark appears where the session already is. A collapsed project shows its most urgent session's mark.
- References: Paper file "2041 Design" (artboards "Phosphor A · Seal", "Phosphor Light · three sets"); HTML prototypes `docs/prototypes/2026-10-29-attention-icons-{a-seal,b-bell,c-hand}.html` (kept local, not committed).

### Build status

- **Phases 1–2 (built, verified, uncommitted)** on `feat/2041-attention-queue`:
  - `iTermWorkspaceAttention` reads each session's reported status by word.
  - Working that turns idle while you are elsewhere becomes done.
  - Done and failed clear when you look; waiting clears only when the agent moves on.
  - The sidebar shows the mark and the agent's reason line.
  - Verification: node 99/99 (the new `tests/aurelian_attention_test.mjs` fails 6/6 on main), XCTest 8/8 (`ModernTests/iTermWorkspaceAttentionTests.m`), strict tsc clean, `PseudoTerminal.m` syntax-clean with warnings unchanged.
- **Phase 4, the TUI reports its state (built, verified, uncommitted)** on Twin-Sparrow branch `feat/tui-tab-status`:
  - Inside 2041 only, the TUI sends OSC 21337: working when a turn starts; waiting, with the question, while an extension asks you something; idle or failed (with the error's first line) when the turn ends; cleared when the TUI stops.
  - Verification: vitest 13/13 (`test/aurelian-tab-status.test.ts`), the full coding-agent suite 1163/1165 (the 2 failures belong to other uncommitted work and fail without this change), tsgo clean, biome adds nothing new.
  - Merged into the run checkout and built into `packages/coding-agent/dist`, which `twin-sparrow` runs. TUI sessions started before the rebuild keep the old code until restarted.
- **Deep audit (2026-10-29), all fixed except two accepted risks:**
  - Only an explicit "idle" turns work into done; a cleared status (a crash, a kill, a new prompt) never does.
  - Focusing a split pane clears its mark.
  - A re-render resumes an interrupted arrival instead of cutting it short.
  - Nested TUI dialogs keep the session waiting.
  - Reasons are capped at 200 characters (160 in the TUI) without splitting a character.
  - Gone sessions leave the sidebar's bookkeeping.
  - Accepted: a TUI killed without a following shell prompt can leave a stale "working". Spoofing by any terminal output is inherent to OSC 21337; the text is never rendered as HTML.
- **Phase 3 (built, verified, uncommitted):**
  - The header pill ("● N need you ⌃⌘J") counts this window's sessions that need you, exactly what the jump visits (waiting, failed, done), and jumps when pressed. It first counted only waiting sessions, so a TUI turn that finished while you were elsewhere showed no pill; fixed 2026-10-29.
  - View › Jump to Session That Needs You visits waiting, then failed, then done, each oldest first, through the sidebar's own row path. It is disabled when nothing needs you.
  - VoiceOver announces when the count goes from none to some.
  - Verification: node 101/101 (the attention test fails 8/8 on main), XCTest 12/12, ibtool compiles the nib, syntax clean.
- **Jump key changed to ⌃⌘J, and kept:** ⇧⌘J is already Jump to Mark. ⌃⌘J is free in the menu, both key-mapping presets and Chief's saved key map. The pill reads the key from the menu, so a rebinding shows automatically.
- **Working mark (built, verified):** the Design Lab's Tell, thinking, in monochrome (see the table above). Verification: node 102/102 (the Tell test recomputes the Lab's pose and fails on the comet and on the gold), WebKit and Chromium renders agree dot for dot, and the bundled `sidebar.css` in the built app matches the source.
- **Found while building: nothing on this machine reported status before phase 4.** The cc-status hook is not installed and the Twin-Sparrow TUI does not emit OSC 21337. Marks appear only once a session reports. Phase 4 is therefore the step that makes the feature visible in daily use.
- **Try it by hand** in any 2041 session: `printf '\e]21337;status=waiting;detail=approve: push PR #14\a'`, then switch to another session. `status=working`, then `status=idle` while you are elsewhere, gives done.

### Phases

1. **Model.** Derive a per-session attention state from tab status. A unit test covers each transition, and that focusing clears `done`/`failed`.
2. **Sidebar.** Mark plus reason line on the row (`sidebar.ts` with the native row builder), within #14's coalesced push. A node test covers rendering per state.
3. **Header and jump.** The count with its jump key, and a menu item under View. Test: the order is oldest-waiting-first.
4. **Producer.** The Twin-Sparrow TUI emits the states (in the Twin-Sparrow repo, its own PR). Map `cc-status`.

**Cuts:** window-title spinners as status (title churn was a main-thread load); the Toolbelt detour for this purpose.

**Tradeoff:** exact marks only from agents that report. Everything else is working/idle at best, and that's said honestly.

**Acceptance:**
- Chief can name the sessions waiting for them in **≤2 s without opening any session** (stopwatch, with 3 agents in mixed states).
- Finding a blocked agent takes **≤1 visit**.
- The probe's main-thread round-trip doesn't rise with 30+ sessions changing status.

**Prototype:** three UI states on Paper (Quiet · Needs you · In focus). See "Paper prototype" below.

---

## Idea 2 — Sessions that rest: a workspace that breathes

**Transformation:** 2041 stays as quick in week three as on day one, however many sessions Chief has opened. A session not in use costs almost nothing, and comes back in an instant.

### Evidence

- Saved state grew 10 → 21 MB in October and 21.8 → 27.4 MB on 2026-10-29 as sessions grew to 37 (probe CSV).
- Sessions are never closed.

### What exists

**iTerm2's buried sessions** (`sources/BuriedSessions/iTermBuriedSessions.{h,m}`): a session can leave every window and keep running, and be brought back.

### Decision (with one choice that is Chief's)

- **Idle rule:** no foreground job other than the shell, no output for N hours (start N = 4), not the focused session, and not marked `working`/`waiting` by idea 1.
- **Resting:** the row dims ("resting"); the view and its renderer resources are released. One click, or the jump, wakes it with its last screen.
- **Chief's choice:**
  - **(a) Soft rest:** keep the shell process alive (bury). It keeps environment and history but holds memory.
  - **(b) Deep rest:** end the shell and keep a restoration record (cwd and last screen). Cheapest, but shell state is lost.

  The default proposal is (a), with (b) as a per-project option.

### Phases

1. **Measure first.** Record each session's footprint and the saved-state share per session. No behaviour change.
2. **Mark only.** The sidebar shows "idle 5h" on idle rows. Check that the idle rule never marks a working session.
3. **Rest and wake** (behind a setting, off by default).
4. Default on if the acceptance test holds.

**Cuts:** unbounded live sessions; Recents as an ever-growing list of live shells.

**Tradeoff:** waking costs a moment. Soft rest saves less; deep rest loses shell state.

**Acceptance:**
- Over 3 weeks, the probe's main-thread round-trip and saved-state size **stay flat** while the session count grows.
- A woken session shows its last screen in **<200 ms**.
- No session with an active job ever rests (log check).

---

## Idea 3 — "Since you last looked": the repo line gets a memory

**Transformation:** before trusting what agents did in a project, Chief sees it in one place: commits, changed files, new branches or worktrees, and leftover growth, attributed to sessions. Accumulation stops being invisible.

### What exists

- #14's **`iTermWorkspaceGitStatusCache`**, which is off-main, bounded, spaced by cost and filter-safe.
- The **repo monitor** behind the header's repo line.
- The **project grouping** in the sidebar.

### Decision

- **Snapshot per project** when Chief last looked, meaning when Chief last focused a session in it: HEAD, status counts, worktree list and untracked count, kept in defaults (small) or app support.
- **On hover of the repo line, or on opening a project,** compute the difference off-main: commits since, files changed, worktrees/branches added, untracked growth.
- **Attribution:** by each session's cwd and activity time window. When two sessions share a repo it says "likely" ([Inference] by design).
- **Leftover warning:** a quiet mark on the project when untracked entries grow past a threshold (start: +1,000 since last look) or a new top-level folder exceeds it. This is the October failure, caught.

### Phases

1. **Snapshot and diff in the cache layer** (pure functions, harness-tested on real repos).
2. **Hover card on the repo line.**
3. **Project mark in the sidebar, and the leftover warning.**

**Cuts:** reconstructing an agent's afternoon from `git log` and `ls`; the "surprise 26,000 files" class of failure.

**Tradeoff:** attribution is approximate; background git runs cost CPU (kept spaced by cost). A snapshot store is one more thing to keep small.

**Acceptance:**
- An agent creating a worktree folder or 1,000+ untracked files is surfaced **within one refresh**, naming the likely session.
- Chief reviews a project's changes since the last visit **in one place**.
- The main-thread guard test still passes.

---

## Order and ownership

1. Merge #12–#16 (handoff).
2. Chief's calls:
   - the git rule (`run/2041`);
   - soft or deep rest (idea 2);
   - the jump key (settled: ⌃⌘J).
3. **Idea 1:** phases 1–3 (2041), phase 4 (Twin-Sparrow TUI). Prototype first on Paper.
4. **Idea 3:** builds on #14.
5. **Idea 2:** after a week of footprint measurements.

## Paper prototype — the attention queue, three states

File: `https://app.paper.design/file/01M638NZDW7N3F98JKKTAFD7JN/p-1-0`

1. **Quiet:** nothing needs Chief. No marks, no count, the chrome exactly as today. *Proves the feature costs nothing when there is nothing to say.*
2. **Needs you:** two sessions waiting, one done, one failed. Orange, green and red marks with reason lines on their rows. The header reads "2 need you · ⇧⌘J".
3. **In focus:** Chief jumped to the first waiting session. Its row is selected, the reason is echoed above the composer, the count reads "1 more", and the next item is named.

Each state matches the shipped chrome (light theme, thin header, repo line tokens) so it can be judged as the real app, not a concept.
