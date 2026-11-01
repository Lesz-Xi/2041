# Artifacts — durable generated PDFs and explicit export

## Status / approval boundary

Source implementation and local acceptance only. Chief approved one saved generated PDF beside a paper's sources, an icon-only download action, micro PDF scrolling and removal of the two redundant success captions. This task does not authorize app build/install/launch, commit/push, source editing, private-paper compilation, engine/resource downloads or changes to the compiler sandbox. Earlier installation receipts do not qualify these changes.

## One paper, one current output

```text
Artifacts / Manuscript / main.tex
                     / references.bib
                     / main.pdf       # one generated shelf identity, latest successful revision
```

This is the logical shelf hierarchy, not the original working tree or Downloads. `ArtifactPDFRevision.mainID` binds the output to the main UUID, never its display name. First publication uses the main's stored filename stem plus `.pdf`. A conflicting imported artifact is rejected, not replaced or silently suffixed. Subsequent publication reuses the generated entry UUID and its shelf label. Moving a main moves its active output in the same transaction; moving an output alone is rejected. Removing a main removes its generated entry in the same reversible batch. Removing only an output is reversible; an explicit later successful compilation can republish that same generated identity.

`ArtifactStore` owns durable publication. `ArtifactTeXCompiler` still owns only explicit offline compilation and private scratch cleanup. The view invokes store publication only after a successful compile; it does not import a PDF per build or write directly into a live projection.

## Storage and provenance

- Imported payload paths remain `objects/<entry-UUID>/<original-name>` with existing immutable snapshot semantics.
- Generated payloads are `generated-pdfs/<revision-UUID>/<stored-PDF-name>`, plus `revision.json`. Files are independently created, flushed, made 0400 and read back/digest-verified before publication. Parent directories are owned/private 0700; these permissions are not same-account tamper protection.
- The latest revision is embedded on the stable shelf entry. Each immutable revision records main/source UUIDs, selected-source fingerprint, PDF SHA-256 and byte count, compiler-result timestamp, warnings and at most 256 KiB of UTF-8 diagnostics. Older revision metadata/payloads are retained, not separate shelf cards.
- The fingerprint records selected stored names, IDs, digests and sizes. It does not establish complete engine/font/cache identity or build reproducibility. Freshness means matching selected-source identity, not detection of arbitrary out-of-band source tampering.
- Saved-PDF reads verify size and SHA-256 before returning bytes. External PDF modification fails closed. If a main's saved PDF is damaged, the view still opens the valid TeX source and enables explicit recompilation; a new successful revision repairs the derived result without modifying source bytes. The view decodes through PDFKit; the existing 32 MiB / 500-page acceptance limit remains.

## Publication and concurrency

1. Hold the existing recursive process mutex plus advisory workspace-directory lease; reload current metadata.
2. Recompute selected-source identity. Reject obsolete output, missing sources, name collisions and invalid PDFs.
3. Enforce retention bounds and prepare a fresh immutable revision. No existing payload is overwritten.
4. Prepare updated metadata and all requested live-folder copies before the commit.
5. Enter the job's short cancellation/publication ordering guard. Only final pointer/marker swaps run under it; expensive preparation never holds that job lock. Cancellation that wins prevents publication; publication that wins is not subsequently reported as cancelled or undone.
6. Commit the manifest or live generation through the existing atomic publication path. Format-marker failure compensates by restoring the prior pointer. Failed preparation removes only its new revision; uncertain rollback retains potentially referenced bytes rather than create a dangling path.
7. Notify other views. A per-view origin suppresses only the publishing view's own notification so its completion is not cancelled by its own save. Other changes retain normal reload/lifetime guards.

The two-process fixture exercises concurrent publication of one paper through the workspace lease; it is not broad process/crash stress. Atomic publication is not a power-loss durability certification. If rollback itself fails, storage can fail closed and retain the uncertain generation; automatic repair is not supplied.

## Explicit compatibility gate

First successful PDF publication upgrades to **format 4**, never merely adds fields an old reader could drop. Before compilation, the native sheet explains the upgrade, tells the user to quit older instances and offers Cancel. Cancel performs no compilation or upgrade. The store independently requires an explicit migration grant unless already at format 4.

- Without live folders: root `manifest.json` holds format-4 entries.
- With live folders: root is an empty format-4 `live-folders-v2` marker; `live-folders/current/manifest.json` holds authoritative format-4 entries and requested folder IDs.
- Existing format-3 live handles advance with PDF publication. Turning live folders on after format 4 preserves format 4. Ordinary later mutations cannot downgrade it, even after output removal.
- Older readers refuse format 4; no downgrade tool is provided. Back up the **entire** workspace store, including imported/generated payloads, authoritative generations and links. `live-folders` is not disposable cache.

## Retention / resource contract

A workspace retains at most **1024 generated revisions** and **256 MiB** of generated PDF plus revision-metadata bytes. Removed, superseded and uncertain orphan revisions count. Limits stop new publication and preserve the prior output; there is no automatic pruning, secure deletion, history browser or purge UI. Reaching a limit requires an explicit future recovery/retention operation, not manual deletion of paths the application has promised to keep. This cost is deliberate: old file paths must not silently stop working.

These retention bounds are separate from the existing live-folder copy budget and compiler output/RSS monitoring. They are not an OS filesystem quota against same-account external modification. Multiple views can retain decoded PDFs and run their existing per-job budgets; no global memory/compile quota is added.

## View and download

- Opening a main with a saved output, or opening its generated PDF entry, reads the saved revision without compiling. TeX Source/Preview switching reuses saved bytes; Recompile remains explicit.
- The download control is a bundled 16-point Phosphor Light vector in the existing at-least-32-point target; no extra text button or export menu is added. Its accessible name is **Download PDF**. It is available only while a saved generated PDF is displayed and not compiling/busy/saving.
- A native `NSSavePanel` restricts output to PDF and suggests the generated label. Cancel writes nothing. Save freezes the displayed revision and copies its exact bytes on the worker queue; it never compiles, re-queries the latest revision, uploads, inserts a prompt or changes the shelf. Destinations inside managed Artifacts storage (including ordinary symlink aliases) are rejected. This UI guard is not adversarial filesystem containment.
- A workspace/preview/revision change before Save confirmation suppresses the old request. After Save is accepted, later navigation cannot retarget the accepted write. Exported copies do not synchronize with recompilation.
- Current successful PDF previews omit `TEX · size · Read only` and `Compiled PDF · …`, reclaiming their status-row space. Warnings/logs remain under Sources and its tooltip. Changed selection and failed latest attempts show an explicit previous-PDF warning; Source/Preview toggling cannot erase it.
- PDFKit retains document/navigation/input ownership. Public NSScrollView traversal replaces vertical thumb painting with the shared 3-point micro thumb in a 12-point interaction lane. A half-point dark contour keeps a light thumb visible against white PDF pages in dark chrome. No private class names, method swizzling or global scrollbar preferences are used.

## Local verification

- `bash tools/test_artifact_tex.sh`: 23 real offline compiler/containment checks, 46 generated-PDF storage checks and 31 offscreen native UI checks. Includes migration consent, marker-write rollback, retained paths, rejected obsolete output, stale warnings, frozen byte-exact export, failed/cancelled jobs, damaged-result recovery, two-process publication and both retention limits. Data-volume alias containment probe remains skipped when that alias is not mounted.
- `bash tools/test_artifacts.sh`: 57 storage + 61 source-set + 61 live-folder + 16 private-pasteboard checks; native view and Markdown renderer regressions report zero failures; 26 retained record-model XCTest cases pass.
- Focused source/asset checks: 20 pass. Tracked adjacent source tests: 41 pass (overlap with the focused count, not additive).
- Swift 5 warnings-as-errors with arm64 macOS 12.4 target; project plist, shell syntax and whitespace validation. This is API/source compatibility, not oldest-OS runtime testing.
- The unchanged HEAD storage reader was separately compiled against a synthetic format-4 index and refused it, confirming fail-closed compatibility at that source checkpoint.
- Two bounded offscreen inspection passes cover dark/light and 320-point width at 1.35 chrome zoom. Captions, vector controls and native micro-thumb wiring/painting were inspected. PDFKit's first dark offscreen capture did not paint page text; PDF text extraction and the light/narrow captures worked. Full dark-content painting, real Save-sheet interaction, actual thumb dragging/focus/VoiceOver and installed-app behavior remain app-level gates.

Temporary evidence: `/tmp/2041-pdf-controls.ngzN5r` (pointer `/tmp/2041-pdf-controls-location`). No changes to the user's paper/cache or deployed application were made. The pre-existing staged patch remains unchanged. The review here was implementation self-review, not independent release or security review.
