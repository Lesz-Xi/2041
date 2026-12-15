/**
 * Sumi's permission gate for Twin-Sparrow (docs/plans/2026-12-15-chat-mode.md,
 * Phase 2). Twin-Sparrow runs its tools without asking; Sumi's chat asks
 * before edits. The agent host loads this file with `-e`, and in RPC mode its
 * question reaches the host as a confirm dialog titled "sumi.permission",
 * whose message is JSON the host reads (src/normalize/twin-sparrow.ts).
 *
 * Commands and file changes ask; reading and searching never do. A dialog
 * that is cancelled or times out counts as no, so the gate fails closed.
 * SUMI_PERMISSIONS=auto turns it off.
 *
 * Loaded by Twin-Sparrow's own loader, so it uses no imports, only the shape
 * of the extension API it needs.
 */

const TITLE = "sumi.permission";

interface ToolCallEvent {
  toolName: string;
  toolCallId: string;
  input: { [key: string]: unknown };
}

interface ExtensionContext {
  ui: { confirm(title: string, message: string): Promise<boolean> };
}

interface ExtensionAPI {
  on(
    event: "tool_call",
    handler: (event: ToolCallEvent, ctx: ExtensionContext) => Promise<{ block: boolean; reason: string } | undefined>,
  ): void;
}

/** What the question shows: the command or the path, never a file's contents. */
function question(event: ToolCallEvent): { [key: string]: unknown } | null {
  const input = event.input ?? {};
  switch (event.toolName) {
    case "bash":
      return { command: typeof input.command === "string" ? input.command : "" };
    case "edit":
    case "write":
      return { path: typeof input.path === "string" ? input.path : "" };
    default:
      return null;
  }
}

export default function sumiPermissions(pi: ExtensionAPI): void {
  if (process.env.SUMI_PERMISSIONS === "auto") {
    return;
  }
  pi.on("tool_call", async (event, ctx) => {
    const input = question(event);
    if (!input) {
      return undefined;
    }
    const message = JSON.stringify({ tool: event.toolName, toolCallId: event.toolCallId, input });
    const allowed = await ctx.ui.confirm(TITLE, message);
    return allowed ? undefined : { block: true, reason: "The user didn't allow this. Ask them what to do instead." };
  });
}
