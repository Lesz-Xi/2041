# Claude's Agent SDK, staged for the app

`make Development` (and `make Deployment`) runs `tools/stage-agent-sdk`, which
copies the four files the agent host loads from
`agent-host/node_modules/@anthropic-ai/claude-agent-sdk` into
`claude-agent-sdk/` here. The app's "Copy Claude's Agent SDK" phase then puts
this folder in `Resources/agent-host/node_modules`, where Node finds it.

The SDK is Anthropic's, all rights reserved, so it is never committed: npm
installs it (`cd agent-host && npm ci`) and git ignores the staged copy. This
file only keeps the folder, so a build without the SDK (CI, a fresh checkout)
still has something to copy and simply has no Claude chats.
