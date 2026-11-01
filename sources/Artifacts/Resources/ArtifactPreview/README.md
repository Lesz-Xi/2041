# Offline Artifacts reading surface

This resource directory is copied intact into the application's Resources as `ArtifactPreview`. The native view loads only `preview.html` with read access limited to this directory. Imported document text is supplied as JSON to the trusted renderer; it is never a script, HTML document, or base URL.

## Pinned dependencies

- markdown-it **14.3.3**, official npm browser distribution. The 14.x line is used instead of adopting the v15 migration without checking the older WebKit target.
- KaTeX **0.19.1**, official npm browser JS/CSS and **20 WOFF2 font files**.
- Archives were acquired with `npm pack --ignore-scripts` outside the repository; SHA-512 integrity matched both registry metadata and pack output. No package lifecycle scripts or global installation were used.
- `manifest.json` records archive integrity and SHA-256 for every shipped asset/notice. It is a build/review check, not a claim of independent upstream authentication.
- A temporary npm lockfile/advisory check of these pinned package versions reported zero advisories when integrated. That is not a complete audit of the browser bundles or their dependencies.

Source projects: https://github.com/markdown-it/markdown-it and https://github.com/KaTeX/KaTeX . Reproduce acquisition with `npm pack markdown-it@14.3.3 --ignore-scripts --json` and `npm pack katex@0.19.1 --ignore-scripts --json`; verify the returned integrity against `manifest.json` before copying assets. No Node runtime is required by the application.

## Licenses

`licenses/` retains the Markdown-it and KaTeX MIT notices plus notices for the browser dependency families entities, linkify-it, mdurl, punycode.js and uc.micro. Node command-line dependencies are not shipped as application code.

**Fonts have their own license.** The font metadata declares SIL Open Font License 1.1, not merely the KaTeX code MIT license. `Font-Copyrights-and-Reserved-Names.txt` preserves copyright, license and reserved-font-name metadata extracted with CoreText from the corresponding distribution fonts. `SIL-Open-Font-License-1.1.md` contains the official English license body, retrieved from https://openfontlicense.org/open-font-license-official-text/; the page's example copyright header was excluded because actual font notices are supplied separately. Fonts are redistributed unchanged. These retained notices do not constitute a dependency-wide legal review.

## Behavior and limits

- Markdown (`.md`/`.markdown`, identified by its preserved stored extension) opens in readable Preview. The eye/code control switches the same managed document between Source and Preview without modifying its bytes. Other text starts in Source; TeX compilation stays explicit.
- Markdown uses the real Markdown-it block/inline parser. Small token rules recognize `$…$`, `$$…$$` and standalone `$$` blocks without interpreting fenced/indented code as math.
- KaTeX renders math with an always-deny trust callback, strict errors, 250 expansions, maximum size 20 and per-expression length limit 8192. Unsupported/trust-requiring math retains escaped source instead of producing active links or HTML extensions. At most 128 expressions are typeset per render.
- Input is limited to 512 KiB by the native source reader and 524288 characters by JS. Markdown nesting is capped at 32; the post-parse token limit is 20000. A native 10-second fallback timer protects the interaction, but is **not** a hard CPU/process execution quota.
- The host routes Markdown to this WK renderer. `.tex` now uses the separate explicit `ArtifactTeXCompiler` → PDFKit path, not this math-expression renderer. The JS expression-only mode remains an internal regression fixture; it is not a full-document preview or compiler. No TeX process is started by this resource directory, import or ordinary file opening.
- Shelf teasers skip standalone Markdown metadata-comment lines, including comments truncated by their bounded 512-byte glance; fenced/indented examples remain source. This is not a full Markdown renderer, and never changes the managed file.
- Raw HTML is disabled. Complete HTML comments (including machine markers such as `<!-- impeccable:product-schema 1 -->`) are omitted by block/inline parser rules in rendered prose. Escaped examples and fenced, indented or inline code remain literal; incomplete comments remain visible instead of silently discarding the rest of a document. Source bytes are never filtered or rewritten. Images are shown as omitted labels; links remain non-navigating text. Document scripts, remote resources, frames and forms are not granted capabilities.
- CSP restricts scripts/styles/fonts to bundled resources and denies connections/images/frames/objects/forms. Separately installed WKContentRuleList rules block HTTP(S), WebSocket and FTP schemes; rule compilation failure is fail-closed.
- The WebKit data store is non-persistent, there are no native script-message handlers, and navigation is limited to initial loading of the exact entry file. Returning to Source/back releases the reader.

## Verification ceiling

Behavior tests use the exact browser bundles, plus real offscreen WKWebView checks for rendering, source-toggle integration, active-content rejection and CSP blocking. Swift compiles against the macOS 12.4 target. These checks are not an oldest-supported-OS runtime test, running-2041 acceptance, full accessibility audit, performance benchmark, or independent security audit.
