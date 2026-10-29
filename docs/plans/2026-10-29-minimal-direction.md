# Plan: 2041 Minimal, one sheet with optional hairlines

**Date:** 2026-10-29
**Status:** Phases 0–3 built and verified, uncommitted, on `fix/2041-drop-regular-tab-style`. The well is on by default (Chief, 2026-10-29). Phases 4–5 not started.
**Owner:** Chief decides. Claude plans and builds on approval.
**Prototype:** Paper "2041 Design", page "Tab Stye Design": "Minimal · hairlines off (default)" and "Minimal · hairlines on".

## The decision

- **Inherited representation.** "Terminal tab style" was an iTerm2 setting that reskinned a tab bar. 2041's sidebar replaced the tabs, so the setting had stopped describing anything you could see. Regular, Minimal and Compact were three skins of the same boxed window.
- **What changes for Chief.** The window reads as one connected place. The sidebar, header and sidecar sit on one sheet, and the terminal is a rounded well set into it. How things relate is shown by shared lines and space, not by rules. The only choice left is one switch: hairlines on or off.
- **Real object of design.** The window's spatial grammar: how the three regions relate to each other.
- **Representation.** One sheet plus a terminal well. Shared lanes:
  - a 46 pt title lane that the traffic lights, header and sidecar modes all sit in;
  - one content top line, where the first nav row, the well and the sidecar title start;
  - one text edge shared by the terminal text and the repo line.
- **Product soul.** 2041 is one sheet where agents work: space shows how things relate, and lines appear only when asked for.
- **Cuts.**
  - The Regular and Compact styles, and the "Terminal tab style" setting.
  - The Settings › Appearance Theme row.
  - Boxed `>_` project tiles.
  - The full-height edge lines between regions.
  - Separators between sidebar and sidecar sections.
- **Integration.** The header joins the sheet, sharing the traffic lights' lane, instead of being its own strip closed off by a rule. That removes one band of chrome and one line.
- **Tradeoff.**
  - The well's margins cost about 24 pt of terminal width and a little sidebar density. Two-line rows show fewer sessions without scrolling.
  - Separating by tone depends on a visible step between sheet and well. Every theme, the light ones especially, needs that step checked.
  - The hairlines switch is a second visual state that every surface has to honour.
- **Evidence.**
  - [Fact] Chief chose this direction from the Paper prototypes.
  - [Fact] A search of the default artboard finds only corner radii, no strokes.
  - [Fact] Toggling hairlines on the Paper pair moves no label (checked by position).
  - [Hypothesis] The rounded well can be drawn without slowing the GPU terminal renderer. Phase 2 starts with a spike to test this.

## Rules every phase keeps

1. **Hairlines never move anything.** With hairlines off nothing changes position; with them on, each rule sits inside a gap that already exists. Frames are identical in both states.
2. **One home for the geometry.**
   - Native lanes and insets live in `iTermWorkspaceChromeMetrics`.
   - Web lanes are CSS custom properties fed from the same numbers.
   - No magic numbers repeated across views.
3. **Responsiveness is a contract, not a hope.**
   - The main thread never waits (`tests/aurelian_main_thread_test.mjs`).
   - Nothing new runs per frame.
   - Shapes are layer properties (corner radius, border), never `NSRectFill(dirtyRect)` in new views.
   - Live resize and scrolling are measured before and after phase 2.
4. **Every theme, every time.** Light, Dark, Graphite, Carbon and the Material themes each get sheet and well tokens, with a checked tonal step. Transparency keeps applying to the sheet.
5. **One change, one branch from `main`, one PR,** each with a guard test shown failing on the old code.

## Phase 0: one style (built, uncommitted)

Branch `fix/2041-drop-regular-tab-style`.

- **Workspace settings menu:** the "Terminal tab style" section and its now-unused helpers are gone.
- **Settings › Appearance:** the Theme row (Regular, Light, Dark, both High Contrast forms, Compact) is hidden. Nothing defines it as a control any more.
- **Stored preference:** whatever value is stored reads as Minimal (`+[iTermPreferences computedTabStyle]`). All three places that watch the setting read back through that function, so an old value, even one written by a script, cannot bring a classic tab bar back.
- **Not deleted:** iTerm2's classic tab-bar drawing code is now unreachable but left in place. Deleting it would touch about 340 references across 20 files and make upstream merges harder. It's Chief's call.
- **Verification:**
  - `tests/aurelian_tab_style_test.mjs` fails 3/3 on the two-style code and passes after;
  - the Settings nib compiles;
  - node 96/96 on the branch, 81/81 in the run checkout.

## Phase 0b: the header counts who needs you (built, uncommitted)

Branch `feat/2041-attention-queue`.

- **Found:** the header pill counted only *waiting* sessions, while ⌃⌘J visits waiting, failed and done. A TUI turn that finishes while you are elsewhere is *done*, so prompting two TUIs showed no pill even though the jump would have gone to them.
- **Fix:** the count is `needsYouCountForSessionIDs:`, built on the jump's own ranking, so the pill and the key cannot disagree again. The waiting-only count is removed.
- **Verification:**
  - XCTest 12/12 (the count now covers done and failed);
  - the attention node test fails on the waiting-only code and passes after;
  - merged into the run checkout.

## Phase 1: the hairlines switch (built, uncommitted)

**Built 2026-10-29:**

- **Preference:** `NoSyncWorkspaceHairlines`, off by default, read by `iTermWorkspaceChromeShowsHairlines()` in `iTermWorkspaceChromeMetrics`. The setter posts the chrome theme notification, on which every surface already redraws.
- **Switch:** a "Hairlines" `NSSwitch` (VoiceOver label "Hairlines") at the end of the workspace settings menu, where the tab styles were.
- **Gated lines:**
  - the rail's edge and the line above Settings;
  - the collapsed rail strip's edge;
  - the sidebar's full-height edge view;
  - the header's closing line;
  - the Files tree's edge;
  - the sidecar's leading edge (drawn by its resize handle);
  - the sidebar's three section rules, which draw in `--sb-rule`: clear unless `html[data-hairlines="on"]`, keeping their space either way.
- **Not gated:** control outlines (buttons, the URL field, focus rings) are not structural lines and stay.
- **Verification:**
  - `tests/aurelian_hairlines_test.mjs` fails 5/5 on the code without Phase 1 and passes after;
  - node 101/101 on the branch; 81/81 plus 8/8 and 9/9 in the run checkout;
  - strict tsc passes and `sidebar.js` is identical to CI's emit;
  - every changed Objective-C file passes a clang syntax check with Xcode's own flags, with no new warnings.
  - The live build runs when Chief quits 2O41.
- **Moved to Phase 2:** the sheet and well colour tokens. Nothing uses them until the well exists, so defining them now would be dead code.

**As planned:**


- **Tokens:**
  - `--sheet` is the midpoint of each theme's ground and raised swatches (Carbon `#1D1C1A`);
  - `--well` is the ground (Carbon `#161410`);
  - `--selection` is one step above the sheet;
  - light themes are computed the same way and contrast-checked (sheet against well ≥ 1.15:1 luminance step; text ≥ 4.5:1).
- **Preference:** `NoSyncAurelianWorkspaceHairlines` (BOOL, default off), read through a single `iTermWorkspaceChromeShowsHairlines()` with a change notification, as Transparency does.
- **Switch:** a "Hairlines" row with a real `NSSwitch` in the workspace settings menu, where "Terminal tab style" was. One control, labelled for VoiceOver.
- **Web:** the sidebar state carries `hairlines`. `sidebar.css` draws rules only under `html[data-hairlines="on"]`.
- **Route every current hairline through the switch:**
  - sidebar web: `.rail-rule`, `.section.loose`, `.script-section`;
  - native rail: right edge, settings-footer separator;
  - root: `iTermWorkspaceEdgeHairlineView`;
  - header: the strip's closing line;
  - Files tree: its rule;
  - sidecar: its edge.
- **Tests:**
  - a node test that the switch, notification and CSS selectors exist;
  - a check that no rule draws when the preference is off;
  - frame snapshots of the sidebar equal in both states.

## Phase 2: the main view becomes a well

- **Spike result (code reading, 2026-10-29):**
  - [Fact] Every workspace terminal frame passes through `-frameByApplyingWorkspaceChromeToTerminalFrame:` in `iTermRootTerminalView.m`, so the well's margins are one change there.
  - [Fact] `SessionView` hosts the terminal in a Metal view. Nothing in the terminal stack rounds or masks it today; the only corner radius in `SessionView` belongs to a small overlay.
  - [Fact] `PTYSession` exposes `processedBackgroundColor` and reloads its colours on the chrome theme notification.
  - **Decision: never mask the Metal layer.** Draw the well as one rounded layer behind the terminal, filled with the current session's `processedBackgroundColor`, and inset the terminal at least 0.3 × the radius from the well's edge (about 5 pt for radius 14; the design's 12 pt padding clears it). The square terminal then never shows past the rounded corners. The cost is one static layer and no per-frame work.
  - **Still open, for the prototype:**
    - a session with transparency or a background image, where an underlay would add opacity behind a see-through terminal (fallback: no underlay, the terminal fills the well);
    - split panes with different backgrounds;
    - full screen.
  - **Not yet measured:** live resize, scroll and typing latency with the underlay. Measured in the Phase 2 prototype behind a flag, before it becomes the default.
- **Prototype built behind the flag (2026-10-29, uncommitted):** `defaults write com.aurelian.terminal NoSyncWorkspaceTerminalWell -bool YES`, then relaunch.
  - **Geometry** lives in `iTermWorkspaceChromeMetrics`: radius 14, margin 10, padding 8, all scaled by App zoom. The insets are margin plus padding on the sides and bottom, and half a margin plus padding on top. Off when the window is smaller than 640 × 360.
  - **The root view:**
    - insets the terminal frame in its one frame function;
    - reserves the well's width when sizing the sidecar, so the terminal keeps its minimum width;
    - measures the live-resize reservation and the sidebar's aligned top from the terminal's space, not its inset frame, so they don't move;
    - draws the well as a rounded underlay below the terminal, following it through a frame notification;
    - turns the backing around the well into the sidebar's colour (one sheet), including when a tab colour is set.
  - **Unmasked terminal:** the terminal layer is never masked.
  - **See-through cases:** the well goes clear with Transparency or a background image.
  - **Hairlines:** with hairlines on, the well gets a 1 px edge.
  - **Verification:**
    - `ModernTests/iTermWorkspaceTerminalWellTests.m` passes 5/5 (off, insets, corner clearance at every zoom, zoom, small window);
    - `tests/aurelian_terminal_well_test.mjs` fails 5/5 without the well and passes after;
    - node 106/106 on the branch;
    - the run checkout merge passes 81/81 plus 13/13 and 9/9, and compiles clean.
- **Made the default (Chief, 2026-10-29).** Unset means on; `NoSyncWorkspaceTerminalWell` NO turns it off. The A/B resize recording was not like for like: the well-on run began six seconds after launch, with a 2.27 s launch hitch and about 54% more main-thread work. The deciding evidence was the profile:
  - the well's own code is 0.04% of main-thread samples, against 0.03% with it off;
  - neither run had an offscreen render pass.

  A scripted rerun was abandoned. The only window was 864 × 337, below the well's 360 pt minimum height, so the comparison would have been empty.
- **Chief on the rounded main view:** "kinda unique and I like it". It is the well.
- **Measurement protocol (kept for future layout work):**
  - Use the same window and session, with the flag off and then on.
  - Run `xcrun xctrace record --template "Animation Hitches" --attach 2O41 --time-limit 20s` while dragging a window edge for 10 s, then scrolling long output (`seq 1 20000`) for 10 s.
  - Compare the hitch count and total hitch time, and the health probe's main-thread round trip.
  - Accept if the well adds nothing beyond run-to-run noise.
- **Geometry (as designed):**
  - radius 14;
  - 12 pt sheet margin on the right and bottom;
  - top aligned with the first nav row;
  - the header joins the sheet;
  - the repo line starts on the terminal text's left edge.
- **With hairlines on,** the well gets a 1 px edge and nothing else.
- **Measure:** live resize, scroll and typing latency before and after, using the health probe and an Instruments time profile. No regression is allowed.
- **Open for Chief:** split panes inside the well. The option is a gap of sheet colour between panes (two wells) rather than a ruled divider.

## Phase 3: the sidebar on the sheet

**Built 2026-10-29:**

- **On the sheet already:** the sidebar's colour is the sheet's. The rail and the backing around the well both use `iTermWorkspaceChromeBackgroundColorForView` at the same base alpha, and the header already did. Its edge and footer lines follow the Hairlines switch (Phase 1).
- **Project glyph:** the `>_` sits on the sheet with no tile.
- **Section spacing:** the rail rule's gap is 9 + 11 pt; Recents and script sections get 13 + 13 and 13 + 11 pt. The rule keeps its gap whether drawn or clear, so the switch still moves nothing.
- **Kept on purpose:** the grid mark on session rows. It carries the tab colour, live and active state, not just a drag affordance.
- **Verification:** `tests/aurelian_minimal_sidebar_test.mjs` fails 2/3 on the code without Phase 3 (the colour check was already true) and passes after. Node 109/109 on the branch; the run checkout passes 81/81 plus 16/16.

**As planned:**

- **Surface:** no rail background of its own. Rows sit on the sheet.
- **Rows:**
  - project glyph without a tile;
  - two-line session rows (name, then path or the agent's reason);
  - the selected row as a soft pill;
  - sections separated by 26–30 pt of space;
  - footer icons with no separator.
- **Native rail:** draws no edge or footer rule unless hairlines are on.
- **Marks** (seal, the monochrome Tell) are unchanged.

## The terminal matches the Appearance (built 2026-10-29, Chief chose the pairs)

- **Rule:** each Appearance has its own terminal, one tonal step from its sheet: brighter on a light Appearance, deeper on a dark one.
- **Pairs:**

  | Appearance (sheet) | Terminal | Contrast ratio |
  |---|---|---|
  | Material Light `#E8E8E4` | White `#FAFAF8` | 1.20 |
  | Material Dark `#181817` | Black `#0F0F0F` | 1.08 |
  | Graphite | itself | 1.05 |
  | Carbon | itself | 1.15 |

  Light and Dark take White and Black; Auto follows the system's look.
- **Default:** "Terminal main view" starts with **Match Appearance**, also what an unset or unknown value means. Choosing a terminal theme overrides it; that's how a light sheet keeps a dark well. A whole-window Theme item leaves the main view matching.
- **One rule in one place:** `iTermWorkspaceMainViewResolvedTheme()` in `iTermWorkspacePairedTheme`. The four copies that each fell back to Mercury (`PTYSession.m`, `iTermSessionFactory.m`, the root view, the rail) now call it, and the TUI is told the resolved name.
- **Verification:**
  - `ModernTests/iTermWorkspaceThemeMatchTests.m` passes 5/5;
  - `tests/aurelian_theme_match_test.mjs` fails 3/3 without the change and passes after (it computes each pair's contrast ratio from the source colours);
  - node 112/112 on the branch; the run checkout passes 81/81 plus 19/19, and the five changed files compile.
- Chief's setting was switched to Match Appearance. With Carbon it resolves to Carbon, so nothing visible changed.

## Phase 4: the sidecar on the sheet

- **Layout:**
  - mode switcher as a soft pill in the shared title lane;
  - title level with the terminal's first line;
  - sections by space;
  - drawer tabs with no rule.
- **Edge:** the sidecar's edge line goes. With hairlines on, the well's edge is the only boundary.

**Built (uncommitted; in the run checkout, awaiting a build):**

- **Which lines follow the switch.** Structural lines do: edges, the drawer divider, and card and slot outlines. A control's outline (the URL field, buttons, the script editor, the Frame pill) is part of the control and stays.
- **Soft pill.** `iTermWorkspaceSoftSegmentedCell` draws a tonal track with the chosen segment raised on it, and strokes nothing. The control fills its segments equally (`NSSegmentDistributionFillEqually`), so the segments drawn are the ones that track the mouse. The pill is as wide as its three segments.
- **Title lane.** The root tells the sidecar the header's height, how far down the terminal's first line is, and whether the well is on (`setWorkspaceTitleLaneHeight:terminalTopInset:wellActive:`).
  - The mode row centres in the header's lane: y 4 instead of 12 at 100%.
  - The content starts at the terminal's first line: 46 with the well, as before; 33 without it.
  - Without a header (sidecar expanded, header off, or a tab strip above the panel) the old rhythm stays.
- **Sidecar edge.** It draws only with hairlines on and the well off.
- **Context panel** (`iTermContextWorkView.swift`):
  - the drawer divider is space; its line shows only while it is pointed at, dragged or focused, so the splitter can still be found;
  - cards are fill only, and running work keeps its brass edge, which is a state;
  - the empty script slot is a recessed tonal well instead of a dashed outline.
- **Toggle reaches it.** The switch posts the chrome-theme notification. The sidecar's handler now also calls `refreshChrome` on the Context view, which until now redrew only on an appearance change.
- **Frames.** No layout pass reads the switch.
- **Checks:**
  - `tests/aurelian_minimal_sidecar_test.mjs` fails 6/6 on the code before Phase 4 and passes 6/6 after, in the worktree and the run checkout;
  - the Phase 1 test now allows the well condition after the switch on the sidecar edge;
  - root view syntax-checked with Xcode's clang command; the only error is `refreshChrome`, which is missing from the stale generated Swift header until the build regenerates it;
  - Swift file parse-checked. Type-checking it needs the build.
- **Seen in the running app (light theme, Web mode):** the pill draws as designed, a tonal track with the chosen mode on a white knob and no outline. It sits on the header's line.
- **Found in that check, and fixed:**
  - **Symptom:** on a light theme the well's margin was near-black.
  - **Cause:** old iTerm2 code in `PseudoTerminal` sets the backing on every tab switch, by the sessions' brightness, writing `_contentView.color` directly. With the system in Dark mode, `windowBackgroundColor` is near-black.
  - **Fix:** that write is skipped while the well is active. `-setWorkspaceBackingColor:` keeps the sheet there, and the root header now exposes `workspaceTerminalWellIsActive`.
  - **Check:** `tests/aurelian_terminal_well_test.mjs` has a guard test that fails on the code before the fix.

## Audit before Phase 5 (2026-10-29)

A deep audit of the Minimal and popup commits (`eeebeb6`, `debbd73`) and the attention follow-up (`05aa77c`). It combined an independent read of the root view, the Context view and `PseudoTerminal`, then verified each finding against the code. No crash path or layout loop was found.

**Fixed (uncommitted; in the run checkout, awaiting a build):**

- **[High] The window shrank 36×31 pt on every fit:** a theme change, closing a tab or a preference refresh. Window sizing adds decoration to the terminal's size, but the decoration left out the well's insets. The insets now count in `workspaceChromeReservedWidth/HeightForWindowSizing`.
  - Evidence: two screenshots taken across a theme switch differ by exactly 36×31 pt.
- **[Medium] Context: a theme notification wiped an unsaved script.**
  - Cause: `refreshChrome` rebuilt the view, which reloaded the stored script into the editor. That ran for Hairlines, the font and every Transparency slider tick.
  - Fix: it now restyles the cards, the empty slot and the divider in place. Each card carries its running state, so a running card keeps its brass edge.
- **[Low] Hairlines left the sidebar's edge line stale until the next resize.** The theme handler now lays the edge out.

**Queued for Phase 5:**

- **[Medium] Match Appearance on Auto does not follow a macOS light/dark flip.** Nothing re-resolves the theme or posts the notification when the system appearance changes.
- **[Medium] Transparency with the well:** the backing stays a sheet plate at the slider's alpha behind the see-through terminal. The old rule cleared it.
- **[Medium] Sign-in popups from tabs opened with "+" lose `window.opener`.** The adapter returns nil and opens a plain tab. `iTermBrowserManager` can build from WebKit's configuration.
- **[Medium] Test infrastructure:**
  - the well, theme-match and attention XCTests are not in the Xcode project, so CI never runs them;
  - nothing tests fitting the window twice.
- **[Low] Remaining items:**
  - a shared background image's see-through state goes stale on a tab switch;
  - the cached `normalBackgroundColor` can hold the sheet colour;
  - App zoom does not re-lay out the well;
  - a closed popup returns to the last tab, not its opener;
  - the well widens an existing overlap with a very wide sidecar;
  - the Hairlines switch is not keyboard-reachable in its menu;
  - the pill's blink timer has no `dealloc` backstop.
- **[Hypothesis] Unconfirmed:**
  - the soft pill's click areas versus its drawn segments;
  - a gap left by the hidden tab-style row in Settings.

## Transparency architecture (2026-10-29)

**Symptom:** with Transparency on, an expanded sidecar showed the terminal's text through itself (Context, Browser and Design alike), most of all in full screen.

**Representation:** Transparency means seeing the desktop through 2041. Applied as each surface's own alpha, it let 2041 show through itself wherever surfaces stack. Three rules:

1. **Transparency belongs to the window.** One rule, `iTermWorkspaceTransparencyPercentForWindow(window)`, used by every surface: the terminal (`PTYTextView`), the chrome alpha (`iTermWorkspaceChromeAlphaForWindow`), the backing, the well and the sidecar panel.
   - **Full screen:** 0, since there is no desktop to show. A child panel answers for its host window.
   - **Before:** only the terminal knew about full screen; the chrome stayed see-through over black.
   - **Transitions:** entering or leaving full screen reposts the transparency notification.
2. **What covers, replaces.** An expanded sidecar replaces everything right of the rail: the terminal, its well, the Files panel and the edge line are drawn at alpha 0.
   - Alpha, not hidden: hiding the terminal would move keyboard focus and relayout.
   - It matches opaque mode, where the panel already hid the terminal.
   - **Built (uncommitted; in the run checkout, awaiting a build):** rules 1 and 2.
3. **One translucent layer per point.** Built (uncommitted; in the run checkout, awaiting a build).
   - **Problem:** see-through, the backing painted the sheet under the rail, header, Files and the terminal. Stacked fills were denser than the slider said and the terminal was tinted (the audit's sheet-plate finding).
   - **See-through now:** every point gets one fill:
     - the backing paints nothing round the well;
     - the rail, header and Files paint their own fills;
     - a margin view paints the sheet round the well (the terminal's space minus the rounded well, an even-odd shape);
     - the well paints only its ring round the terminal, in the terminal's colour at the terminal's alpha;
     - the terminal paints itself;
     - the sidecar panel's window no longer paints a second fill under its view.
   - **Opaque:** rendering is unchanged, since stacking is invisible there. The shapes are rebuilt only while see-through, with actions disabled. The terminal is never masked.
   - **Not yet measured:** live-resize cost while see-through. Opaque mode keeps the Phase 2 measurement.

## Phase 5: themes, transparency and acceptance

- **Every theme:**
  - light, dark and transparent;
  - full screen;
  - split panes;
  - the Files panel.
- **Acceptance:**
  1. With hairlines off, a scan of the chrome finds no 1 px rule outside text and icons.
  2. Toggling hairlines changes no view frame.
  3. A stranger names the selected, waiting and working sessions in ≤ 2 s.
  4. Live resize and scrolling show no regression against the phase 2 baseline; the main-thread guard passes.

## Order

Phase 0 and 0b ship first; each is its own PR. Then:

1. Phase 1 (switch and tokens).
2. The Phase 2 spike.
3. Phase 2.
4. Phases 3 and 4.
5. Phase 5.

The next move is Phase 1 together with the Phase 2 spike: the spike retires the riskiest assumption before any layout code depends on it.
