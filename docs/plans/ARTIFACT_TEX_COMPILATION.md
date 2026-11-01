# Artifacts: explicit source-set → compiled PDF

## Status and decision

This source checkpoint records the implementation and focused acceptance; publication and whole-application rebuild receipts are separate. **Latest source extension:** successful outputs are now published durably by `ArtifactStore` with explicit format-4 consent, saved-PDF reopening and an icon-only export action. See [the generated-PDF contract](ARTIFACT_GENERATED_PDF.md); this extension has not been built/installed as an application in this task. The original compiler/deployment receipts below remain historical. The previously installed app recorded under implementation `6ef2070` predates this compiler. Chief subsequently authorized commit/push followed by **rebuild only**: no app installation, launch, compiler-resource downloads or private-paper compilation is authorized by that rebuild request.

Chief clarified the requirement with an Overleaf screenshot: import `.tex` and `.bib`, explicitly compile/recompile, then read a genuine typeset PDF. Existing math rendering and literal bibliography-name checks could not perform that operation.

**Preserve:** workspace-local storage, original managed paths/bytes, source associations, Files Rail, Markdown/KaTeX reading, imported PDF viewing, clipboard and no-send prompt references. Compilation alone does not change storage format; first durable PDF publication now requires explicit consent to format 4.

**Change:** the main TeX artifact plus its selected companions form an immutable build snapshot. Original stored filenames, identities, digests and byte counts define the build fingerprint; shelf labels do not. Independent verified copies place the files beside each other. A separate worker owns execution and temporary output. PDFKit displays a saved result; changed source selection or a failed latest attempt is identified as a previous result, not a current successful build.

**Cut:** user-facing TeX-expression preview, automatic compilation, cloud compilation/upload, automatic engine/package installation, document-provided shell commands, and a full Overleaf editor/project clone. The WK renderer remains the Markdown/math reader.

**Tradeoff:** local compilation adds a dependency and execution boundary. Tectonic is smaller than a general TeX Live/latexmk toolchain, but does not promise identical Overleaf results, LuaLaTeX, Biber, arbitrary external tools, subdirectory remapping or every package/version. Explicit source selection remains necessary. Flat source sets preserve original filenames; they do not synthesize missing directories or guess versions.

## User path

1. Import the main `.tex`, bibliography and any required `.sty`, `.bst`, images or supplementary files.
2. Open the main artifact. A saved PDF reopens without execution; otherwise Source opens read-only.
3. Sources → Choose companion files → Save.
4. Preview PDF explicitly requests first-use format-4 storage consent, stages and compiles the selected set, then publishes the verified output beside the main artifact. The compiler's own TeX/BibTeX rerun logic produces the PDF; filename checks remain separate, non-authoritative diagnostics.
5. Read the saved PDF. Recompile creates a fresh job; Source releases the PDFKit document, and returning to saved Preview does not compile. Cancel/back/workspace change stops an uncommitted job; failure preserves the last successful saved revision. Once publication wins its ordering point, cancellation does not undo that commit. Sources → Compilation log exposes bounded local diagnostics; Download PDF exports the displayed revision without executing the compiler.
6. Missing resources/errors remain failures. Warnings remain available through Sources / Compilation log, including the Sources tooltip. The two redundant success captions are hidden; stale/failed-attempt warnings are not hidden. A PDF with unresolved citations is not evidence of valid references; engine exit 0 is insufficient when BibTeX reports errors.

## Component ownership

- `ArtifactTeXInputs`: validated flat materialization plan and structured source-set fingerprint. Reuses `ArtifactMaterializer` streaming hash/size verification, O_NOFOLLOW and independent copies.
- `ArtifactTeXCompiler`: worker-side orchestration, minimal explicit environment, private scratch ownership, aggregate output/log monitoring, cancellation, result validation and cleanup. No shell interpolation, HTTP client, prompt insertion or clipboard operation.
- `ArtifactTeXWorker.c`: a small standalone trusted monitor, built by `tools/build_artifact_tex_worker.sh` beside the application executable in `Contents/MacOS` (not the document resource directory). Forks a compiler child, sets hard CPU/file-size/FD/core limits, then uses the system sandbox launcher. The monitor does not parse source text. It waits/reaps, stops if its host exits, enforces a wall deadline and monitors RSS.
- `ArtifactTeX.sb`: deny-default Seatbelt profile. Allows read-only runtime/fonts, explicitly selected snapshot and existing engine cache, and writes only to the per-job output. Allows narrowly named runtime IPC including configd (Reqwest initializes proxy metadata even with `--only-cached`). No network, arbitrary executable or process-fork grants. No broad `/System` subpath, because Data-volume aliases must not become a route to user files. Runtime policy is deprecated/platform-dependent and fails closed if unavailable; it is not a certified sandbox.
- `ArtifactStore`: durable PDF validation, provenance, source-identity comparison under the workspace lease, immutable revision preparation, atomic metadata/live-view publication, retention budgets and byte-exact explicit export.
- `iTermArtifactsView`: native Preview PDF/Recompile/Cancel controls and PDFKit, first-use storage consent, generation/preview/job identity guards, cancellation on mutation/reload/leave, saved-result reopening, explicit diagnostics and a single download icon. PDFKit retains native input/navigation while its vertical scrollers reuse the micro paint treatment. `.tex` never goes through WK math rendering in the user path.

## Execution and resource contract

- Production discovers only the installed Tectonic at `/opt/homebrew/bin/tectonic` or `/usr/local/bin/tectonic`, not document-provided commands or PATH search. Engine is not bundled or installed here. Qualified local engine: **Tectonic 0.16.9**.
- Arguments include `--untrusted --only-cached --color never --keep-logs --outdir …`. OS containment is additional; those flags alone are not isolation.
- Child environment is explicitly HOME, PATH, TMPDIR, LANG and TECTONIC_UNTRUSTED_MODE. Provider keys and other inherited environment values are not forwarded. HOME identifies the normal cache location; policy does not grant general home-directory reads.
- Existing `~/Library/Caches/Tectonic` is read-only. No package fetch, cache warmup or user's paper upload occurs. Here, the cache lacked `plainnat.bst`; the failure was detected even though Tectonic returned exit 0. The bibliography success fixture supplies its own test-owned `.bst`, not a downloaded substitute.
- Up to the existing 64 companions, 32 MiB total source data; original filename collision/traversal/control validation is reused.
- Child hard limits: CPU 30 seconds, each file 32 MiB, 64 open FDs, no core dump. Trusted monitor: 45-second wall deadline and 512 MiB RSS monitored termination. **RSS is not a hard allocation quota.**
- Parent monitors 256 output entries, 64 MiB aggregate output and 256 KiB console log, with a 50-second backstop. These aggregate/disk thresholds are monitored termination, not filesystem quotas; a running process can overshoot between polls. Bounded additional TeX/BibTeX log reads, PDF ≤32 MiB and 500 pages in UI. Private scratch cleanup is best-effort and not secure deletion.
- Each view owns at most one job; there is no application-wide compile pool or global memory quota. Multiple windows can independently consume their bounded per-job budgets.
- The compiler itself writes only its private job directory and leaves source/manifest bytes unchanged. The separate, explicit store publication step now persists one generated output and bounded provenance/logs after validation and consent. See the generated-PDF contract for format migration, retention and export; no downloaded copy is kept synchronized.

## Research evidence

Two public-documentation TinyFish searches and four selected page reads; no private project URL, title or paper text sent. Current account contract reported Search 0/query and Fetch 0/URL. Individual responses did not report actual cost receipts. Reader-converted originals and source index: `/tmp/2041-tex-compile.kSboCp`, pointer `/tmp/2041-tex-compile-location`. Retrieval 2026-11-01; rolling Tectonic docs are not a pinned engine-version specification.

1. [Overleaf: Recompiling your project](https://docs.overleaf.com/getting-started/recompiling-your-project) — sources (`.tex`, `.bib`, images, etc.) become PDF; Recompile invokes compilation; errors appear in logs.
2. [Overleaf: Bibliography management with BibTeX](https://www.overleaf.com/learn/latex/Bibliography_management_with_bibtex) — latexmk manages the required repeated engine/bibliography/reference passes; one initial TeX pass may leave question marks.
3. [Overleaf: The main document](https://docs.overleaf.com/getting-started/recompiling-your-project/the-main-document) — explicit root/main entry point incorporates dependencies; root placement matters to compilation steps.
4. [Tectonic: standalone compile/security](https://tectonic-typesetting.github.io/book/latest/v2cli/compile.html) — standalone PDF compilation, cache/bundle flags and the bounded meaning of `--untrusted`. Its documentation does not establish OS isolation.

## Verification and remaining gates

`bash tools/test_artifact_tex.sh` uses owned synthetic documents only. It performs genuine offline TeX/BibTeX compilation and extracts PDF text, checking typeset bibliography and resolved citations, preserved originals/managed bytes, filename collisions, errors (including ignored BibTeX errors), changed/removed companions, pre-start and running cancellation. A compiled synthetic probe tests denied outside-job read/write, loopback connection, fork and shell exec, plus absence of an inherited synthetic environment marker. The Data-volume alias fixture is explicitly skipped when that alias is not present; no runtime alias-denial claim follows from that skip.

An offscreen native fixture verifies explicit Preview PDF (not automatic on open), genuine PDFKit output, Recompile with a fresh PDF object, Source, unchanged managed content, 32-point narrow-width target and suppression/cancellation after workspace change. Historical compiler checkpoint results were **23 compiler/containment checks + 9 native UI checks**, plus **195 prior storage/source-set/live-folder/clipboard checks** and **18 focused JS/source/asset checks**, all passing on this machine. Current generated-output checks and verification limits are recorded in the generated-PDF contract. It is not installed-application, oldest-OS or VoiceOver acceptance.

`bash tools/test_artifacts.sh --live-folders-only` preserves storage/source-set/live-folder/private-pasteboard regressions and existing JS/asset checks. Its cleanup now restores directory access only inside the owned mktemp tree without following symlinks, so intentionally read-only live generations do not turn successful tests into an EXIT-cleanup failure.

Required before a ready-to-use app claim: review the boundary; prepare any missing compiler resources under explicit authorization; whole-app build/bundle/signing verification and installation under applicable authorization; real installed UI acceptance. Biber/external tools, resource-download UX, full project directory mappings, independent security review, hostile-PDF/parser hardening, oldest-OS runtime and application-wide quotas remain outside this change.
