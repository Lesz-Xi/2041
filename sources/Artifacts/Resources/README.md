# Artifacts control glyphs

These are the exact **Light** variants from `@phosphor-icons/core` 2.1.1, inspected in Chief's local `phosphor-icons-homepage` reference:

- `folder-simple-plus-light.svg` → `ArtifactsFolderPlusLight.pdf`: New folder action.
- `caret-left-light.svg` → `ArtifactsCaretLeftLight.pdf`: the same Back action in a folder and a file preview, drawn at 14 points inside its 32-point hit target.
- `list-plus-light.svg` → `ArtifactsListPlusLight.pdf`: Add paths to prompt, drawn at 16 points. A list-plus means explicit text/path insertion, not a send arrow or a rich attachment claim.
- `folder-open-light.svg` → `ArtifactsFolderOpenLight.pdf`: Reveal in Finder, drawn at 16 points.
- `eye-light.svg` → `ArtifactsEyeLight.pdf`: switch from Source to readable Preview, drawn at 16 points.
- `code-light.svg` → `ArtifactsCodeLight.pdf`: return to read-only Source, drawn at 16 points.
- `download-simple-light.svg` → `ArtifactsDownloadLight.pdf`: export the displayed saved PDF revision, drawn at 16 points.
- `files-light.svg` → `ArtifactsFilesLight.pdf`: paper source-set menu, drawn at 16 points in a minimum 32-point target; menu contents, tooltip and accessible name remain explicit.

The preview footer actions are icon-only, with explanatory tooltips and accessible names. Their hit targets are at least 32 points and grow with chrome zoom; the labels remain in the context menu.

Source: https://github.com/phosphor-icons/phosphor-core

Copyright (c) 2023 Phosphor Icons. MIT license: `PhosphorIcons-LICENSE.txt` (also included in the app bundle).

Original SVG SHA-256:

- Folder: `e2a0588677597308438fdfd2ae2d40823b4f31faa9f3e5343e8c489a1c259942`.
- Caret: `bb62f6e4bbe3839b94d03f02c6fc82ae9e87bfb2f4ed76530fc51172a2c00709`.
- List plus: `6af41639e1872ef35ff79d54b06cbb194fe0655a43d66ed4c7d222241b0e6744`.
- Folder open: `2aa614fd18fe12dc376950bfae276264f1d073942c1eb05224589065a9d5fb4f`.
- Eye: `d7caa325711784ed9cda49b32da9ee49705fce80825b40c0ba43b82e14d216cf`.
- Code: `7e1eafad649a79f5bf381ef23ab697557f8fe44529e4517aea10a3cc589e7bf5`.
- Download: `dea5e244ee9cc9f78a9832b690f124d86cf71bc33b7a3ec809d53ecc3ba6b4a2`.
- Files: `3da349e1c67718766fc466e1182a180403e4f36a8d1e5fc9668351853afbc7e7`.

The PDFs keep vector geometry and load through AppKit on the application's deployment targets, without a runtime SVG parser or dependency. They are tinted as template images. To regenerate with the existing local librsvg utility:

```bash
rsvg-convert --format=pdf --output=ArtifactsFolderPlusLight.pdf folder-simple-plus-light.svg
rsvg-convert --format=pdf --output=ArtifactsCaretLeftLight.pdf caret-left-light.svg
rsvg-convert --format=pdf --output=ArtifactsListPlusLight.pdf list-plus-light.svg
rsvg-convert --format=pdf --output=ArtifactsFolderOpenLight.pdf folder-open-light.svg
rsvg-convert --format=pdf --output=ArtifactsEyeLight.pdf eye-light.svg
rsvg-convert --format=pdf --output=ArtifactsCodeLight.pdf code-light.svg
rsvg-convert --format=pdf --output=ArtifactsDownloadLight.pdf download-simple-light.svg
rsvg-convert --format=pdf --output=ArtifactsFilesLight.pdf files-light.svg
```
