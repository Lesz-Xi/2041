/**
 * Sumi's one Markdown renderer: Document tabs now, chat answers later
 * (docs/plans/2026-12-15-chat-mode.md, §2.7 and Phase 1).
 *
 * markdown-it (vendored beside this file, markdown-it-LICENSE.txt) does the
 * parsing, with raw HTML off: whatever a file contains is shown as text, never
 * run. On top of it:
 *  - headings get ids, so in-page links can find them;
 *  - "- [ ]" and "- [x]" list items become square task boxes;
 *  - tables sit in a wrapper that scrolls sideways when wide;
 *  - fenced code carries its language as a label;
 *  - remote images become links (nothing is fetched); local images are left
 *    empty for the host to fill, and their sources are listed in the result.
 *
 * Loaded as a classic script after markdown-it.min.js; exposes SumiMarkdown.
 */

interface SumiMdToken {
  type: string;
  tag: string;
  content: string;
  info: string;
  nesting: number;
  children: SumiMdToken[] | null;
  attrGet(name: string): string | null;
  attrSet(name: string, value: string): void;
  attrJoin(name: string, value: string): void;
}

interface SumiMdEnv {
  images: string[];
}

interface SumiMdRenderer {
  rules: { [name: string]: SumiMdRule | undefined };
  renderInlineAsText(tokens: SumiMdToken[], options: unknown, env: SumiMdEnv): string;
}

type SumiMdRule = (
  tokens: SumiMdToken[],
  index: number,
  options: unknown,
  env: SumiMdEnv,
  renderer: SumiMdRenderer,
) => string;

interface SumiMdCoreState {
  tokens: SumiMdToken[];
  Token: new (type: string, tag: string, nesting: number) => SumiMdToken;
}

interface SumiMarkdownIt {
  render(source: string, env: SumiMdEnv): string;
  renderer: SumiMdRenderer;
  core: { ruler: { push(name: string, rule: (state: SumiMdCoreState) => void): void } };
  utils: { escapeHtml(text: string): string };
}

declare function markdownit(options: {
  html: boolean;
  linkify: boolean;
  typographer: boolean;
  breaks: boolean;
}): SumiMarkdownIt;

interface SumiMarkdownResult {
  html: string;
  /** Local image sources, as written in the file (normalized by markdown-it). */
  images: string[];
}

const SumiMarkdown = (() => {
  const md = markdownit({ html: false, linkify: true, typographer: false, breaks: false });
  const escape = (text: string): string => md.utils.escapeHtml(text);

  /** GitHub-like: lower case, letters, digits, spaces and hyphens; spaces become hyphens. */
  function slugify(text: string): string {
    const slug = text
      .toLowerCase()
      .trim()
      .replace(/[^\p{L}\p{N}\s-]/gu, "")
      .replace(/\s+/g, "-");
    return slug || "section";
  }

  function inlineText(token: SumiMdToken): string {
    return (token.children ?? [])
      .filter((child) => child.type === "text" || child.type === "code_inline")
      .map((child) => child.content)
      .join("");
  }

  md.core.ruler.push("sumi_heading_ids", (state) => {
    const seen = new Map<string, number>();
    const { tokens } = state;
    for (let i = 0; i < tokens.length - 1; i++) {
      if (tokens[i].type !== "heading_open") {
        continue;
      }
      const base = slugify(inlineText(tokens[i + 1]));
      const count = seen.get(base) ?? 0;
      seen.set(base, count + 1);
      tokens[i].attrSet("id", count === 0 ? base : `${base}-${count + 1}`);
    }
  });

  const TASK = /^\[([ xX])\][ \t]+/;
  md.core.ruler.push("sumi_task_lists", (state) => {
    const { tokens } = state;
    for (let i = 2; i < tokens.length; i++) {
      const inline = tokens[i];
      if (
        inline.type !== "inline" ||
        tokens[i - 1].type !== "paragraph_open" ||
        tokens[i - 2].type !== "list_item_open"
      ) {
        continue;
      }
      const first = inline.children?.[0];
      const match = first && first.type === "text" ? TASK.exec(first.content) : null;
      if (!first || !match) {
        continue;
      }
      const checked = match[1] !== " ";
      first.content = first.content.slice(match[0].length);
      tokens[i - 2].attrJoin("class", "task");
      const box = new state.Token("html_inline", "", 0);
      box.content =
        `<span class="task-box" data-checked="${checked ? "true" : "false"}" ` +
        `role="img" aria-label="${checked ? "Done" : "Not done"}"></span>`;
      inline.children!.unshift(box);
    }
  });

  md.renderer.rules.table_open = () => '<div class="table-wrap"><table>\n';
  md.renderer.rules.table_close = () => "</table></div>\n";

  function codeBlock(text: string, language: string): string {
    const label = language ? `<div class="code-lang">${escape(language)}</div>` : "";
    return `<div class="code">${label}<pre><code>${escape(text)}</code></pre></div>\n`;
  }

  md.renderer.rules.fence = (tokens, index) => {
    const token = tokens[index];
    const language = token.info.trim().split(/\s+/)[0] ?? "";
    return codeBlock(token.content, language);
  };
  md.renderer.rules.code_block = (tokens, index) => codeBlock(tokens[index].content, "");

  const REMOTE = /^(https?:)?\/\//i;
  const DATA_IMAGE = /^data:image\/(png|jpe?g|gif|webp);/i;

  md.renderer.rules.image = (tokens, index, options, env, renderer) => {
    const token = tokens[index];
    const source = token.attrGet("src") ?? "";
    const alt = renderer.renderInlineAsText(token.children ?? [], options, env);
    if (REMOTE.test(source)) {
      return `<a class="image-link" href="${escape(source)}">${escape(alt || source)}</a>`;
    }
    if (DATA_IMAGE.test(source)) {
      return `<img src="${escape(source)}" alt="${escape(alt)}">`;
    }
    if (!source || /^[a-z][a-z0-9+.-]*:/i.test(source)) {
      return escape(alt);
    }
    env.images.push(source);
    return `<img class="local" data-src="${escape(source)}" alt="${escape(alt)}">`;
  };

  function render(source: string): SumiMarkdownResult {
    const env: SumiMdEnv = { images: [] };
    const html = md.render(source, env);
    return { html, images: Array.from(new Set(env.images)) };
  }

  return { render, slugify };
})();
