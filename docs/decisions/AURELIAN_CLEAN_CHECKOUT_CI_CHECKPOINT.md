# Clean-checkout build and CI repair

## Scope and decision

Repair the manually audited merged source at `fd7d3df135030844f9c0cd9d2d51debc245f3490`. This is build/test infrastructure maintenance, not an Operator/Engine increment, provider connection, live-session handoff or recovery activation. Implementation is staged on local branch `fix/clean-checkout-ci` in an isolated worktree. No commit, push, new PR, remote workflow execution or merge is claimed by this checkpoint.

### Build inputs

The Xcode project required four local-only SVGs that were not tracked: `grok.svg`, `codex.svg`, `clude.svg` and `cherries-light.svg`. The native Agent menu already attempts an optional resource load and uses its catalog's SF Symbol when no SVG is available.

Remove these four file references, their group and their twelve resource-phase entries from the three affected targets. Do not import private/untracked logo files or invent licensing provenance. Agent labels, identifiers, launch commands and native fallback code remain unchanged. The tradeoff is native symbol icons instead of vendor logos in clean builds. Shipping licensed brand artwork later is a separate, explicit resource change.

### CI path

- Run pushes to `main`, retaining `master`/`ci-test` compatibility. Run pull requests without a base-branch filter so stacked PRs are covered. Support manual dispatch.
- Use read-only repository permissions and disable persisted checkout credentials. Cancel only superseded runs for the same workflow/ref.
- Add fast source-contract/Sidebar/restoration tests and strict TypeScript with byte-identical generated JavaScript. Pin the compiler to the verified 5.9.2 version.
- Select the standard Apple Silicon `macos-26` runner with Xcode 26.6 (`17F113`), matching `last-xcode-version` and the checked-in arm64 Swift frameworks. Keep architecture/toolchain validation; do not bypass the dependency stamp or run the invasive dependency setup.
- Use ad-hoc signing for the native test build, consistent with the repository's framework/linking requirement. Keep the ModernTests test plan's ASan and allocator debugging.
- Preserve each native attempt's log/result bundle. Retry only identified asset-tool failures, not arbitrary test assertions. Bound the job and individual test execution times.
- Preserve the Python API test/type-check job. Its dependency installation and execution belong to the hosted workflow; this local maintenance pass did not install or run that Python environment.

Official runner references checked for this decision:
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
- https://github.com/actions/runner-images/blob/releases/macos-26-arm64/20260824/images/macos/macos-26-arm64-Readme.md

These establish the advertised label/toolchain, not that a hosted run has completed.

### Test-harness corrections

`iTermGitClientTests` now drains stdout and stderr separately while the child runs. Only stdout is parsed as a Git ref; failure diagnostics retain both streams. This removes allocator diagnostic contamination and avoids waiting on a child whose pipe is full. Add actual subprocess regressions for stderr contamination and stderr beyond pipe capacity.

`PathTests` now checks the active custom suite's directory component (including native dot-directory fallback forms), rather than requiring the literal text `iterm2` somewhere in the path. No production path implementation changes.

## Verification

The isolated source contains no `agent_icon/` directory and received no local resource or framework supplements. A fresh DerivedData directory was required for the native build.

- Cold native `build-for-testing`: exit 0 using Xcode 26.6/arm64, ad-hoc signing and tracked build inputs.
- Full ModernTests: **2,598 reported tests, 72 skipped, zero failures**, exit 0. No test skip list or production source workaround. ASan, NSZombie and stock allocator variables remained enabled. Only fixture HOME/preferences isolation and the allocator log destination were changed. The unique suite was `dev.aurelian.ci.*`, deliberately without `iterm2`.
- The two extracted verbatim subprocess regressions pass with ASan and allocator stack logging. A disposable variant that recombines stderr into the returned stdout fails both intended assertions. This is sensitivity evidence for the harness, not production capability proof.
- Source-contract/Sidebar/restoration Node tests: **24 passed**.
- Strict TypeScript/no-emit, generated-JavaScript byte equality, Xcode project plist syntax, workflow YAML parse and embedded Bash syntax pass.
- Tested implementation bytes match the recorded candidate hashes. See [verification evidence](../evidence/build-ci/verification.json).
- Original checkout HEAD, staged blob entries and working status are preserved. No changes were applied to its dirty source tree; no running app was installed over or restarted.

## Remaining boundaries

The local result is a cold tracked-input build on a provisioned macOS/Xcode machine, not an end-to-end installation/setup proof, separate legacy iTerm2XCTests run, hosted GitHub Actions result or release certification. The 72 existing skips remain visible; they are not counted as passing coverage.

The workflow is not active until publication. GitHub's branch-protection API reports that the current private-repository plan cannot enable branch protection without upgrading the plan or making the repository public. Neither account/repository policy was changed. Therefore mandatory merge checks are not claimed. Keep maintainer review/manual gating until hosted CI has passed and protection can be configured.

Next boundary: authorize publication of this seven-file maintenance patch, observe the first hosted PR run and resolve any runner-only failures before accepting it. The native mutation coordinator remains a separately scoped implementation.
