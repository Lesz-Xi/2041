/**
 * The model card (Chief, 2026-12-16): a chat's own agent's models, Claude's
 * and ChatGPT's (the subscriptions Chief uses), with the efforts each takes.
 * Each agent says what it can run; these turn its answer into one shape.
 *
 * - Claude: the Agent SDK's supportedModels() (Claude's own list).
 * - Codex: its app-server's model/list (ChatGPT's models).
 * - Twin-Sparrow: its get_available_models, kept to the providers Chief signs
 *   in to: anthropic and claude-code (Claude), openai-codex (ChatGPT).
 */

/** One model the card offers: `id` is what model.set and session.start take. */
export interface ModelChoice {
  id: string;
  name: string;
  /** Whose subscription runs it, as the card groups it. */
  provider: "Claude" | "ChatGPT";
  description: string;
  /** The efforts it takes, lowest first; empty when it takes none. */
  efforts: string[];
  defaultEffort: string | null;
}

/** Every effort an agent may name, lowest first. */
export const EFFORTS: readonly string[] = ["off", "minimal", "low", "medium", "high", "xhigh", "max"];

function text(value: unknown, max = 200): string {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

/** Efforts as an agent names them, held to the known ones, lowest first, each once. */
function efforts(values: unknown[]): string[] {
  const named = new Set(values.map((value) => text(value).toLowerCase()));
  return EFFORTS.filter((effort) => named.has(effort));
}

/** An id a session can take: a model's name as agents write them. */
export function isModelId(id: string): boolean {
  return /^[A-Za-z0-9][A-Za-z0-9._:/@-]{0,159}$/.test(id);
}

function choice(id: string, name: string, provider: ModelChoice["provider"], description: string, takes: string[], fallback: unknown): ModelChoice | null {
  if (!isModelId(id)) {
    return null;
  }
  const defaultEffort = takes.includes(text(fallback).toLowerCase()) ? text(fallback).toLowerCase() : null;
  return { id, name: name || id, provider, description, efforts: takes, defaultEffort };
}

/** What Claude's supportedModels() gives. */
export function claudeModelChoices(models: unknown): ModelChoice[] {
  if (!Array.isArray(models)) {
    return [];
  }
  return models
    .map((m) => {
      const model = m && typeof m === "object" ? (m as { [key: string]: unknown }) : {};
      const takes = Array.isArray(model.supportedEffortLevels) ? efforts(model.supportedEffortLevels) : [];
      return choice(text(model.value), text(model.displayName), "Claude", text(model.description, 400), takes, null);
    })
    .filter((c): c is ModelChoice => c !== null);
}

/** What Codex's model/list gives: hidden models aren't offered. */
export function codexModelChoices(response: unknown): ModelChoice[] {
  const data = response && typeof response === "object" ? (response as { data?: unknown }).data : null;
  if (!Array.isArray(data)) {
    return [];
  }
  return data
    .map((m) => {
      const model = m && typeof m === "object" ? (m as { [key: string]: unknown }) : {};
      if (model.hidden === true) {
        return null;
      }
      const options = Array.isArray(model.supportedReasoningEfforts) ? model.supportedReasoningEfforts : [];
      const takes = efforts(options.map((o) => (o && typeof o === "object" ? (o as { reasoningEffort?: unknown }).reasoningEffort : o)));
      return choice(text(model.model) || text(model.id), text(model.displayName), "ChatGPT", text(model.description, 400), takes, model.defaultReasoningEffort);
    })
    .filter((c): c is ModelChoice => c !== null);
}

/** Twin-Sparrow's providers for Chief's subscriptions, and whose they are. */
const TWIN_SPARROW_PROVIDERS: { [provider: string]: ModelChoice["provider"] } = {
  anthropic: "Claude",
  "claude-code": "Claude",
  "openai-codex": "ChatGPT",
};

/** Twin-Sparrow's thinking levels, for a model that reasons. */
const TWIN_SPARROW_LEVELS = ["off", "minimal", "low", "medium", "high", "xhigh"];

/** A model id's version ("claude-opus-5-5" 5.5, "gpt-6.3-astra" 6.3, "claude-3-haiku-20240307" 3): 0 when it has none. */
export function modelVersion(id: string): number {
  const name = id.slice(id.indexOf("/") + 1).replace(/-\d{8}$/, "");
  const match = /(?:^|[^0-9])(\d{1,2})(?:[.-](\d{1,2}))?(?=$|[^0-9])/.exec(name);
  return match ? Number(match[1]) + (match[2] ? Number(match[2]) / 100 : 0) : 0;
}

/** What Twin-Sparrow's get_available_models gives, kept to Claude's and ChatGPT's providers.
 *  It lists them by id, oldest first; the card wants the newest first. */
export function twinSparrowModelChoices(models: unknown): ModelChoice[] {
  if (!Array.isArray(models)) {
    return [];
  }
  return models
    .map((m) => {
      const model = m && typeof m === "object" ? (m as { [key: string]: unknown }) : {};
      const provider = TWIN_SPARROW_PROVIDERS[text(model.provider)];
      const id = text(model.id);
      if (!provider || !id) {
        return null;
      }
      const takes = model.reasoning === true ? TWIN_SPARROW_LEVELS : [];
      return choice(`${text(model.provider)}/${id}`, text(model.name) || id, provider, "", takes, null);
    })
    .filter((c): c is ModelChoice => c !== null)
    .sort((a, b) => modelVersion(b.id) - modelVersion(a.id));
}
