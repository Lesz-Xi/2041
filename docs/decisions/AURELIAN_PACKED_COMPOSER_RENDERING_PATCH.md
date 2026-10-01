# Packed-cell composer rendering patch

## Status

Source implementation and headless verification complete. **The subsequently authorized Development app build and controlled native composer-fixture visual check at 96% workspace zoom are complete.** The original running 2041 process was not restarted, overwritten, or reconfigured. The test used a separate app identity and preference suite; its temporary tab-style preference was changed during acceptance and its test process has been stopped. No production renderer preference, font, TUI palette, or tab-style control implementation was changed. The build/live check preceded the separately authorized scoped source publication described below.

This is controlled native fixture acceptance, not a rollout into the existing workspace or a full fresh interactive Twin-Sparrow acceptance run.

## Scoped source publication

Publication branch: `fix/packed-composer-rendering`, based on already-published native foundations commit `d3dfaf067eb6abc2b5b35ba4b19a1c924074ee58` (`origin/feat/operator-engine-native-foundations`). Only the six implementation, regression, runner, and report paths belong to the new commit; unrelated staged/unstaged work in the originating checkout is excluded. This branch is not a merge into `main` or activation of the rebuilt application.

Verification in the isolated publication worktree: **16 enabled + 16 disabled + 2 existing packed-helper parity tests passed; all 28 Rust workspace tests passed offline; shell syntax and staged/unstaged diff checks passed.** The implementation and test/runner bytes match the verified original workspace. This report alone receives publication-status metadata. The original workspace branch, HEAD, index, and dirty files remain unchanged; its local report retains the pre-publication snapshot.

## Established defects and scope

The packed-cell glyph conversion hard-coded `boxDrawing = NO`. The packed Metal frame path resolved per-cell backgrounds but submitted a single background run using the first cell's color and default-background flag. For a centered composer, that first cell is a default-background flank, not the filled interior.

The screenshots and isolated diagnostic agree with these defects. The explanation that the transient good frame uses a legacy/CPU path before steady-state packed Metal takes over remains an inference, not a captured live transition.

This patch preserves hybrid engine routing. It does not address the misleading tab-style setting for a workspace that hides the legacy tab bar, or unrelated packed-renderer limitations.

## Implementation

- `sources/RustCore/AurelianCellConversion.h` and `.m`: retain the existing four-argument glyph-fill API, delegating to an option-aware entry point. Classification uses the same cached `iTermBoxDrawingBezierCurveFactory` character set as the legacy renderer. The Metal call site passes its existing native-powerline configuration. Custom-drawing disable behavior is retained. Ordinary text, codes, empty/continuation cells, supplementary-plane replacement, and typeface bits remain unchanged.
- The same native conversion module exposes a small testable background-run builder. It groups adjacent resolved RGBA values **and** default-background semantics after inversion. Explicit indexed/RGB backgrounds are not treated as default backgrounds. Existing color resolution, inversion, foreground opacity, and transparency calculations in the frame loop are byte-for-byte unchanged.
- `sources/MetalRenderer/Glue/iTermMetalPerFrameState.m`: uses both production helpers. Background runs cover the filled span only; an unfilled row tail is not read or painted. Run output is bounded by destination capacity. Sixteen-bit origin/count boundaries are guarded, and a 65,536-cell uniform span splits instead of overflowing its run count field.
- The helpers are linear in cell count and introduce no row/frame allocation or persistent frame state. Classification reuses the factory's existing dispatch-once character sets. The Rust packed-cell ABI, parser, colors, font geometry, and engine selection are unchanged.

## Regression coverage

`ModernTests/AurelianPackedRenderingTests.m` adds 16 tests:

- Composer horizontal/vertical/rounded border glyphs; ordinary, empty, continuation, and unsupported characters; preserved typeface flag bits.
- Exhaustive BMP classification against the legacy factory, with powerline excluded/included.
- Default/explicit/default centered fill, uniform and alternating colors, alpha differences, equal RGBA with differing default semantics, and inverse/default backgrounds.
- Partial spans, insufficient output capacity, null/empty/invalid inputs, and the 16-bit run-field boundary.
- Combined three-row centered boxes at widths 1, 2, 3, 4, 8, 20, 80, and 160, with 30 repeated repaints per width.

The ModernTests target already uses a filesystem-synchronized folder, so no project-file edit is required.

## Verification results and evidence ceiling

1. `tools/test_packed_rendering.sh`: **16 tests passed with custom box drawing enabled; 16 passed in a fresh process with it disabled; two existing packed-helper parity tests passed.**
   - Compiles the complete production `AurelianCellConversion.m` translation unit, not an extracted/reimplemented conversion algorithm.
   - Projects the drawing factory's exact character-set methods into a headless fixture. Only advanced-settings reads are stubbed; no preferences are written. This does not test the factory's GPU/bitmap drawing methods.
   - Executes the unchanged bodies of `testGlyphKeysFromPackedCellsSkipScreenChar` and `testPackedCellAttributesClearStaleUnderlineAndAnnotationState`. Other app-host `RustCoreParityTests` and the full ModernTests suite are not claimed run.
   - The unchanged Swift parity body produces one existing `var cells`-never-mutated warning. Native test compilation uses warnings-as-errors, with incomplete factory implementation warnings disabled for the headless projection.
2. Headless native AddressSanitizer + UndefinedBehaviorSanitizer run: **16 + 16 tests passed**, with halt-on-UB enabled. Leak detection was disabled; leak checking is not claimed.
3. Scratch-copy mutation checks: restoring hard-coded `boxDrawing = NO` fails the suite; restoring the original first-cell/single-row background block also fails it. Repository production source was not mutated during these checks.
4. Complete `iTermMetalPerFrameState.m` syntax check passed using the existing project header/generated-header configuration and matching Xcode SDK, with a separate temporary module cache. **All 249 existing header nullability warnings match the pre-patch baseline; no new task diagnostics.** This is not an app build or link test.
5. Rust workspace: `cargo test --workspace --offline` — **28 tests passed** (2 blocks, 8 core, 9 grid, 9 parser); doc-test groups contain no tests.
6. `bash -n tools/test_packed_rendering.sh` and task diff checks passed. Unrelated dirty file hashes and original staged changes were preserved. New task files are staged according to the repository guide; pre-existing task source files remain unstaged.

Temporary detailed logs are under `/tmp/aurelian-packed-{native-tests,rust-tests,sanitizers,metal-syntax,metal-baseline-syntax,box-mutation,background-mutation}.log`. They are local evidence, not release artifacts.

## Authorized application build

- Built the current local checkout with Xcode 26.6 / Swift 6.3.3 and the selected macOS 26.5 SDK, ad-hoc signing enabled, native arm64 architecture, and isolated `SYMROOT` / `OBJROOT`. The existing app bundle was not a build destination. The checkout includes existing unrelated local work; this is not an isolated patch-only release build.
- The first `make Development` attempt failed because `iTerm2SharedARC` was scheduled before its imported local `WebExtensionsFramework` module existed. Building `iTermSwiftPackages` first, then retrying the unchanged Development recipe, succeeded. No project, package, or Makefile change was made. Xcode still reports the existing missing dependency declarations.
- Both patched production translation units compiled. `nm` confirms `AurelianFillGlyphKeysFromCellsWithNativePowerline` and `AurelianBuildMetalBackgroundRLEs` in the linked application.
- The repository integrity guard passed: the application executable was approximately **86 MB, not a stub**. Deep/strict code-signature verification passed. After testing, the temporary bundle identity was restored to `com.aurelian.terminal`, re-signed, and verified again.
- Post-build headless regressions passed again: **16 enabled + 16 disabled + 2 existing packed-helper parity tests**. The full app-host ModernTests suite is still not claimed run.

## Controlled native visual result

The normal app remained PID `16800`. Test app PID `26328` used bundle identity `com.aurelian.packedcheck.f8xspv1c`, preference suite `com.aurelian.packedcheck.f8xspv1c.prefs`, hybrid Rust engine value **2**, **96%** workspace chrome zoom, the existing White main-view / SF Mono workspace choices, and a synthetic ANSI composer fixture. Separate bundle identity was necessary because engine and workspace appearance code also access `NSUserDefaults.standardUserDefaults`, outside the custom-suite helper.

Observed acceptance invariants:

- Rounded and square composer border strokes remained connected across cells; junction strokes also remained connected.
- Centered explicit background fill remained visible between default-background flanks after repeated redraws.
- Effective terminal geometry changed from **110×42 → 70×32**, then to **70×29** after the tab-style refresh, and back to **110×42**. The initially inactive session's resize required its scoped **Allow Once** action; no persistent resize-permission preference was changed.
- The test-only **Minimal (5) → Regular (4)** menu change reached the persisted suite preference and recreated native windows. Fresh UI roots confirmed the retained border/fill after that refresh. Compact and a full three-style cycle were not tested.
- The fixture completed **801 redraw writes**. These are terminal redraw submissions, not a count of separately captured GPU frames. Visual inspection sampled steady-state, narrow-resize, post-style-refresh, and restored-width stages. The true first startup paint and the previously inferred transient legacy/Metal handoff were not captured.

Computer-use viewport observations include state IDs `f623c0ec-043a-48fe-b878-2204d267fe14`, `e0142bc3-d3e6-4010-aea4-190eb1b46e38`, `c01c48c0-95cc-4230-adba-3dfbc4a2d2f4`, and `ff5cb282-e7b1-449c-bcdc-a4f99a37b76b`. Direct shell window capture was unavailable (`could not create image from window`); it was not treated as a successful saved screenshot or worked around by granting additional privacy permissions.

### GPU capture and comparison limitation

The built app's existing `-compare-rendering` mode produced an actual Metal frame capture with connected rounded/square borders and sampled interior RGBA **(222, 222, 216, 255)**. It also produced a legacy-renderer capture.

**The built-in comparator reported `RESULT: FAIL`; pixel-identical parity is not claimed.** Its images have different heights: legacy **1140×488**, GPU **1140×552**. Its size guard reports `PIXELS_TOTAL: 0`, so this was not a successful pixel comparison. The legacy PNG also uses a Generic RGB ICC profile while the GPU PNG is tagged sRGB; raw RGB equality is not an appropriate parity test without color normalization. The captures support the two visual invariants, not full CPU/GPU equivalence. No comparator source was changed.

## Evidence, preservation, and remaining boundary

Local build/capture evidence is in:

`/var/folders/fg/41nnqq515td4lj4c4b26m6580000gn/T/aurelian-packed-live-f8xspv1c`

The current-run pointer is `/tmp/aurelian-packed-live-current`. Key artifacts are `baseline.json`, `package-build.log`, `host-build.log`, their result JSON files, `gpu-compare.log`, `iterm2-compare-{legacy,gpu}.png`, `observed-*-state.json`, `post-build-native-tests.log`, `normal-preferences-verified.json`, `cleanup-result.json`, and `prepared-build-result.json`. These are local evidence, not published release artifacts.

Before updating this report, the original index hash, all **54** pre-existing dirty-path hashes, and generated source plist bytes matched their pre-build snapshots. The normal engine, zoom, font, main-view theme, and tab-style values were unchanged. The test fixture exited; only the identified test app was terminated. Its unique preference domains were removed and the original running app's Launch Services registration was restored. The prepared rebuilt app is retained at `Build/Products/Development/2O41.app` within the evidence directory.

**Controlled native composer-fixture acceptance passed for the two reported losses. The main workspace still uses its original executable.** Activation into that workspace must preserve or deliberately hand off its existing sessions. Fresh interactive Twin-Sparrow composer/tool-reading acceptance, 100% zoom comparison, full app-host tests, and investigation of the original transient frame remain unverified; they are not prerequisites retroactively claimed complete by these fixtures.
