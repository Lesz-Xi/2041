# Sumi's agent host

Phase 2 of `docs/plans/2026-12-15-chat-mode.md`. The host drives Twin-Sparrow and Claude, and speaks one event model to the app (`src/events.ts`). It has no UI yet; the chat page arrives in Phase 3.

## How the app talks to it

`node src/main.ts` (Node 22.18 or later, which runs TypeScript as is). The app starts one host per window and ends it by closing stdin.

- **Commands** arrive on stdin, one JSON object per line: `session.start`, `prompt`, `abort`, `permission.answer`, `tool.output`, `session.stop`.
- **Events** go out on stdout, one per line: `session.started`, `turn.started`, `text.delta`, `thinking.delta`, `thinking.done`, `tool.started`, `tool.updated`, `tool.finished`, `permission.requested`, `agent.spawned`, `turn.finished`, `tool.output`, `session.ended`, `error`.
- **Diagnostics** go to stderr. They are never shown as chat.

A tool's full output stays in the host. Events carry a preview of 12 lines or 2,000 characters, and the page asks for the rest with `tool.output`.

## The agents

- **Twin-Sparrow:**
  - started as `tws --mode rpc` (`SUMI_TWIN_SPARROW` overrides), the launcher the TUI uses, so its credentials stay with it;
  - the host speaks Twin-Sparrow's documented RPC lines and imports nothing from Twin-Sparrow.
- **Claude:**
  - run through the Claude Agent SDK on the `claude` you installed and signed in to (`SUMI_CLAUDE` overrides);
  - the SDK's bundled build is never installed (`.npmrc`: `omit=optional`);
  - the permission mode is `default`, so every question reaches you;
  - "Always allow in this project" returns Claude's own suggested rules.

Neither agent inherits the markers of an agent session the host was started from (`src/sessions/environment.ts`).

## Permissions in Twin-Sparrow

Twin-Sparrow runs its tools without asking. The host loads `twin-sparrow/sumi-permissions.ts`, which asks before every command and file change; reading and searching never ask.
- The question carries the command or the path, never a file's contents.
- A cancelled question counts as no.
- `SUMI_PERMISSIONS=auto` turns it off.
- Twin-Sparrow keeps no allow-list, so "Always allow in this project" is answered as once (`canRemember: false`).

## Tests and fixtures

- `node --test tests/aurelian_agent_host_test.mjs` from the repository root, in CI too. It replays the recorded turns, checks the event model and the host's routing, and drives the real host process against `test-support/fake-twin-sparrow.mjs`. Nothing needs installing, and no agent starts.
- `npm ci && npm run typecheck`, in CI too.
- `SUMI_LIVE=1 npm run record [twin-sparrow] [claude]` records one live turn per agent into `fixtures/`. It runs in a scratch folder, isolated from your extensions, settings and hooks, and grants only `ls`, `pwd` and writes inside that folder. It uses each agent's default model; `SUMI_RECORD_MODEL` picks another. It spends a turn of your usage, so it never runs in CI.

| Fixture | Recorded | Shows |
| --- | --- | --- |
| `claude` | live, `claude-opus-5-5` | Text, thinking, two shell steps, a permission (a write), and a finished turn with its receipt |
| `twin-sparrow-usage-limit` | live, `openai-codex/gpt-6.3-astra` | The gate's question, a shell step and its output, and a turn that failed on the provider's usage limit |
| `twin-sparrow-prompt-refused` | live, `github-copilot` | A prompt refused for want of a key |

Twin-Sparrow's text and thinking are tested from its documented stream events, not a recording. To add the recording once a provider is available, run `SUMI_LIVE=1 npm run record twin-sparrow`.
