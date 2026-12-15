# Phase 4: agent control, design note (for Chief's approval)

2026-12-15. Follows `2026-12-15-create-rooms-settings.md` §4 (Agent control) and §7 (Phase 4). **Approved by Chief, 2026-12-15, with the decisions in §9.**

## 1. What it is for

An agent working in a 2041 tab can ask 2041 for a room, a copy of its project to work in apart, and read the finding a room writes. It goes through the app, never raw `git worktree`, so every room is:
- registered in `rooms.json`;
- shown in the sidebar;
- archived the safe way (§7.4 of the plan).

Chief keeps everything with consequences beyond that:
- archiving and deleting rooms;
- rooms in another project;
- whether agents may ask at all.

## 2. Decision: a narrow socket of 2041's own, not iTerm2's API

| | A. iTerm2's API (exists) | **B. A narrow socket for rooms (recommended)** |
|---|---|---|
| Transport | WebSocket and protobuf on `<App Support>/private/socket` | One JSON line per request on `<App Support>/agent/socket` |
| What a caller can do | Everything: send text to any session, read any screen, run scripts | Four room verbs, in one project |
| State today | Off by default (`kPreferenceKeyEnableAPIServer`); needs `api.proto` and client changes | New, about 400 lines of Swift |
| Fit | Turning it on so agents can make rooms hands them the whole terminal | Least privilege: the capability is the verbs |

**B** reuses what A already proved: the folder at 0700, the socket at 0600, and the peer's user id checked on every accepted connection. *As built (step 1):* in about 170 lines of Swift of its own (`iTermRoomAgentSocket.swift`, Darwin sockets and `getpeereid`), not `iTermSocket`. In place of a lock file, a socket left at the path is replaced only when nothing answers on it, so a second 2041 never takes over the first one's.

## 3. The socket

1. **Path.** `<App Support>/agent/socket`. The folder is 0700 and the socket 0600, made the same way `iTermAPIServer` makes its own. At startup, a path longer than the 104-byte socket limit refuses to start, and Settings says why.
2. **Peer.** A connection whose user id isn't the app's own is closed before anything is read.
3. **Framing.** One request per connection: one JSON object on one line, at most 64 KiB, read within 5 s. One reply, then the connection closes. No session state is kept on the socket.
   - *As built:* the 5 s is a deadline for the whole request, so a peer sending a byte at a time can't hold a connection. At most 8 connections are served at once; a ninth is answered `rate_limited` and closed. A reply is at most 7 MiB (a 1 MiB file whose every byte JSON writes as six).
   - A peer that has already closed is closed unanswered: writing to it would raise SIGPIPE.
4. **Request.** `{"v":1, "id":"<uuid>", "token":"…", "op":"create_room", "args":{…}}`
   - An unknown `v` or `op` is refused.
   - Unknown keys in `args` are refused, so a mistyped argument fails loudly.
5. **Reply.** `{"v":1, "id":"<same>", "ok":true, "result":{…}}`, or `{"ok":false, "error":{"code":"…", "message":"…"}}`.
6. **Error codes.** `unauthorized`, `out_of_scope`, `invalid`, `rate_limited`, `unavailable` (the folder can't be a room), `failed`. Messages are plain sentences and never contain a token.
7. **Off by default.** Settings › Agents gets a switch, "Let agents make rooms". While it's off, the socket isn't listening and no tokens are issued (decision 1).
   - *As built:* the switch is kept in iTerm2's own defaults (`iTermUserDefaults`), which honour `-suite`. A dev copy run with `make run` therefore never turns on the installed app's switch. Without `-suite` these are the standard defaults.

## 4. Tokens

1. **Issued** when 2041 starts a session that belongs to a project: a brief, a room's tab, a launch from the rail or a project's header, or a new tab in a project.
   - Each token is 32 bytes from the system's secure generator (`SystemRandomNumberGenerator`, which is `arc4random_buf` on macOS), encoded base64url.
   - *As built:* both of the rail's launch paths issue one: `workspaceRailLaunchInDirectory:command:agentIdentifier:` (the rail, a brief, a room's tab, a project's header) and the new tab beside a project's tab. A tab gets a token only if its folder is in a pinned project, or in a room (then the room's project). ⌘T through iTerm2's own new-session path gets none.
   - It reaches the session as `AURELIAN_ROOM_TOKEN`, with `AURELIAN_ROOM_SOCKET` beside it, through the environment the launcher already uses (since `ea7ccec`).
2. **Scope.** Each token is bound to its project's folder (symlinks resolved) when it's issued, and to the session's GUID once the tab exists. Moving a tab to another project doesn't move its token's scope. A project id the launch passes counts only if the folder is inside that project, so a stale id never widens a token.
3. **Kept in memory only.** The registry is keyed by the token's SHA-256 and never written to disk.
   - Arrangements save a session's environment (`SESSION_ARRANGEMENT_ENVIRONMENT`). So the token is put in the job's environment at launch and removed from the session's saved copy, so it never lands in saved state.
   - *As built:* `PTYSession`'s arrangement drops `AURELIAN_ROOM_TOKEN`, `AURELIAN_ROOM_SOCKET` and `AURELIAN_ROOM_TOOL` from its copy of the environment. A contract test holds the encoder to that single filtered write; no test round-trips a real arrangement yet.
4. **Revoked** when the session ends (`iTermSessionWillTerminateNotification`), when the switch is turned off, and when the app quits.
   - A restored session has no token until it's relaunched. That's the safe failure.
5. **What a token is, plainly.**
   - On macOS any process of the same user can read another's environment. A token is therefore no defence against malware running as Chief.
   - The line it draws is between agents. An agent in project A can't see or touch project B's rooms, and nothing outside 2041's own tabs can act at all.
   - The socket's 0600 mode and the peer check keep other users out.

## 5. Verbs (v1)

| Verb | Does | Limits |
|---|---|---|
| `create_room {requestId, title, template, folder?, brief?}` | Makes a room from the token's project, or from a folder inside it, exactly as Create's Room does. The brief, if given, is written to `.context/brief.md`. Returns `{id, path, workPath, contextPath, branch}`. | `requestId` (a UUID) makes it idempotent for 24 h: a retry returns the same room and makes no second folder. At most 10 rooms per tab over its life, and 30 open agent-made rooms per project (decision 3). |
| `list_rooms {}` | Returns the rooms of the token's project: id, title, state, whether its finding is in, and path. | Only that project. |
| `read_room_context {id, file}` | Returns one file from that room's `.context`. | Inside `.context` only: no `..`, no links that leave it, UTF-8 text, at most 1 MiB. |
| `finish_room {id}` | Marks the room finished. Chief can undo it from the room's menu. | Only that project's rooms. |

**Not exposed:**
- archive, delete or rename;
- anything in another project;
- writing anywhere outside a new room's `.context`;
- starting an agent (decision 2).

**Provenance.** A room an agent made records `madeBy`: what runs in the tab and its project, for example "claude in Aurelian". Its sidebar row says "by an agent" and its menu "Made by …", so Chief can always tell who made it.

## 6. The pieces

1. **`iTermRoomAgentServer` (Swift, in the app).**
   - It runs the socket on a queue of its own, keeps the token registry, and checks every request.
   - It hands room work to the existing factory and store on the rooms queue, and touches UI only on the main queue.
   - *As built:* the rules are `iTermRoomAgentService` (no AppKit, tested on its own); requests run one at a time on its queue, git runs there, and the store is touched only on the main thread. `iTermRoomAgentServer` decides when and for which project, and keeps the switch.
2. **`2041-room` (a Swift helper in `Contents/MacOS`).** A separate target, found the way `ShellLauncher` is.
   - Commands: `2041-room new|list|read|finish [--json]`.
   - It reads `AURELIAN_ROOM_SOCKET` and `AURELIAN_ROOM_TOKEN` from its environment. Its own path is in `AURELIAN_ROOM_TOOL`.
   - Exit status: 0 done, 2 usage, 3 not in a 2041 tab, 4 refused by 2041, 5 2041 not reachable.
   - Outside a 2041 tab it says so and exits with a non-zero status.
3. **MCP (step 2).** The same binary, run as `2041-room mcp`, serves MCP over stdio.
   - Tools: `create_room`, `list_rooms`, `read_room_context`, `finish_room`.
   - The agent's CLI starts it from inside the tab, so it inherits the token.
   - Settings › Agents shows the configuration to copy. 2041 doesn't edit an agent's own config files.
   - *As built (step 2):* "inherits the token" holds only where the agent passes its environment to the MCP servers it starts. Checked against the agents on this Mac:

     | Agent | Passes the tab's variables to an MCP server | Setup |
     |---|---|---|
     | Claude Code 2.1.347 | Yes: a probe server started by `claude mcp list` saw both | Settings copies `claude mcp add --scope user 2041-rooms -- '<tool>' mcp`. `claude mcp list` connects to it. |
     | Codex 0.177.4 | Only a short list, plus those its config's `env_vars` names | Settings copies a `[mcp_servers."2041-rooms"]` block with `env_vars = ["AURELIAN_ROOM_TOKEN", "AURELIAN_ROOM_SOCKET"]`. `codex mcp get` reads both, but no Codex session has run it yet. |
     | Twin-Sparrow | No: its MCP client starts servers with the SDK's default environment (HOME, LOGNAME, PATH, SHELL, TERM, USER) | Needs a change in Twin-Sparrow to pass the two variables. Until then, its agents use `$AURELIAN_ROOM_TOOL`. |

     Without the token, each tool answers with an error that says how to get one, rather than leaving a broken server. No setup writes the token anywhere: only the variables' names.

## 7. Observability

- **Log.** Each request leaves one line: the verb, the project, the session, and the outcome. The token never appears.
- **Settings › Agents** shows:
  - the switch;
  - the socket's state (listening, off, or failed, and why);
  - how many tokens are live.

## 8. Acceptance tests

1. **Scope.**
   - A token for project A is refused for project B's folder or rooms (`out_of_scope`).
   - An unknown, revoked or old token is refused (`unauthorized`).
   - With the switch off, nothing is listening.
2. **The socket.**
   - The folder is 0700 and the socket 0600.
   - A peer of another user is closed unread (a unit test of the check).
   - Oversized, malformed, slow and unknown-key requests are refused.
3. **Idempotency.** Two `create_room` calls with one `requestId` give one room and one folder. A different id gives a second room.
4. **Limits.** A tab's 11th create is refused (`rate_limited`), and so is a 31st open agent-made room in a project; nothing is made.
5. **`read_room_context`** refuses `..`, a link out of `.context`, another project's room, and a file over 1 MiB.
6. **No archive or delete verb exists.**
7. **The token** never appears in a saved arrangement, a log line or an error message.
8. **MCP.** `tools/list` returns exactly the four tools, and a create through MCP equals a create through the CLI.

## 9. Decisions (Chief, 2026-12-15)

1. **Default:** off, behind the Settings switch "Let agents make rooms".
2. **Starting agents:** `create_room` makes the room and starts no agent in v1.
3. **Limits:** 10 rooms per tab, over the tab's whole life (a token lives as long as its tab), and 30 open agent-made rooms per project.
4. **Order:** two PRs. Step 1 is the server, the tokens, the CLI and their tests; step 2 is MCP.

## 10. Step 1, as built (2026-12-15)

**Files.**
- `sources/Aurelian/Agents/`: `iTermRoomAgentWire.swift` (the protocol, shared by the app and the tool), `iTermRoomAgentService.swift` (tokens, checks, the four verbs), `iTermRoomAgentSocket.swift`, `iTermRoomAgentRoomsBackend.swift` (the factory and the store), `iTermRoomAgentServer.swift` (the switch, tokens per tab, Settings' state line).
- `sources/Aurelian/Agents/RoomTool/main.swift`: the `2041-room` tool, its own target, copied into `Contents/MacOS` beside `ShellLauncher`.
- Changed: `PseudoTerminal.m` (tokens at both launch paths, the rooms' sidebar redraws on any change, "Made by …" in a room's menu), `PTYSession.m` (the arrangement filter), `iTermRoomsStore.swift` (`madeBy`, a change notification), Settings › Agents (the switch and a line on how an agent asks).

**Tests.**
- `tests/aurelian_room_agent_native.swift`: 146 checks.
  - The request's shape, tokens, scope across projects, making a room, idempotency, both limits, `read_room_context`'s refusals.
  - Real worktree rooms through the real factory and store.
  - The socket: modes, peers, sizes, deadlines, the connection cap, peers that leave at once, a second 2041, stale and foreign files.
  - The `2041-room` tool end to end against a live socket.
- `tests/aurelian_room_agent_test.mjs`: 9 contract tests on the app's wiring.

**Not verified yet.** 2041 hasn't been run with the switch on: the token reaching a real tab, Settings' switch and the "Made by" menu were checked by build and contract tests only.

**Acceptance (§8).**
- 1–6: covered by the native test.
- 7: covered as follows. Log lines and error messages are tested. Arrangements are covered by the contract test only (see §4.3).
- 8: covered by the native test (step 2).

## 11. Step 2, as built (2026-12-15)

**Files.**
- `sources/Aurelian/Agents/RoomTool/RoomToolMCP.swift`: `2041-room mcp`.
  - JSON-RPC 2.0 over stdio, one message per line.
  - `initialize` answers protocol versions 2025-11-25, 2025-06-18, 2025-03-26 and 2024-11-05. A client asking for any other version gets the newest.
  - `tools/list` gives the four tools. Each tool's schema is its verb's arguments, with `additionalProperties: false`.
  - `tools/call`: 2041's refusals come back as tool errors (`isError`) with their reason. An unknown tool or method is a JSON-RPC error.
  - A file read returns its text as it is. From 2025-06-18 on, a result also comes as `structuredContent`.
- `sources/Aurelian/Agents/RoomTool/RoomToolCore.swift`: shared by the command line and MCP. It builds `create_room`'s arguments (a relative folder is read from where the tool runs) and sends each request with the tab's token. A room made through either way is therefore made by the same request.
- Settings › Agents: "MCP in Claude Code" and "MCP in Codex", each copying its setup (§6.3). They are shown only when the build has the tool.

**Tests.**
- `tests/aurelian_room_agent_native.swift`, 30 more checks (176 in all):
  - The handshake, and the four tools exactly.
  - Each schema equals its verb's arguments.
  - The same request id through the command line and then MCP gives one room, made once. A deliberate break of this failed 5 checks.
  - Refusals come back as tool errors, and there is no archive tool.
  - Without the token, a tool error says how to get one.
  - The built binary run over stdio: replies in order, a parse error for a line that isn't JSON, nothing else on stdout.
- `tests/aurelian_room_agent_test.mjs`: 2 more (11 in all).
- Claude Code's own client connects to `2041-room mcp` (`claude mcp list`, run with a temporary config).
