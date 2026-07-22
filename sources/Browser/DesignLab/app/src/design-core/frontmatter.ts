/**
 * Minimal YAML-frontmatter splitter. This is a browser-safe copy of
 * `packages/coding-agent/src/utils/frontmatter.ts` — copied rather than imported so
 * `design-core` stays free of the terminal package's dependency tree. Behavior is
 * identical; keep the two in sync if either changes.
 */

import { parse } from "yaml";

export interface ParsedFrontmatter<T extends Record<string, unknown>> {
	frontmatter: T;
	body: string;
}

const normalizeNewlines = (value: string): string =>
	value.replace(/\r\n/g, "\n").replace(/\r/g, "\n");

const extractFrontmatter = (
	content: string,
): { yamlString: string | null; body: string } => {
	const normalized = normalizeNewlines(content);

	if (!normalized.startsWith("---")) {
		return { yamlString: null, body: normalized };
	}

	const endIndex = normalized.indexOf("\n---", 3);
	if (endIndex === -1) {
		return { yamlString: null, body: normalized };
	}

	return {
		yamlString: normalized.slice(4, endIndex),
		body: normalized.slice(endIndex + 4).trim(),
	};
};

export const parseFrontmatter = <
	T extends Record<string, unknown> = Record<string, unknown>,
>(
	content: string,
): ParsedFrontmatter<T> => {
	const { yamlString, body } = extractFrontmatter(content);
	if (!yamlString) {
		return { frontmatter: {} as T, body };
	}
	const parsed = parse(yamlString);
	return { frontmatter: (parsed ?? {}) as T, body };
};

export const stripFrontmatter = (content: string): string =>
	parseFrontmatter(content).body;
