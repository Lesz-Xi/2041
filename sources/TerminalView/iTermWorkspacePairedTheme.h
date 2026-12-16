//
//  iTermWorkspacePairedTheme.h
//  iTerm2
//
//  2041's whole-window themes, Graphite and Carbon. Each is one neutral ramp
//  (Paper: "Brand Exhibition" → "2041 Theme") that the sidebar, the terminal
//  main view and the Twin-Sparrow TUI theme of the same name all paint from.
//  A paired theme's name is a valid value for both NoSyncWorkspaceChromeTheme
//  and NoSyncWorkspaceMainViewTheme, and every paired theme is dark. The older
//  themes keep their per-view values in the files that draw them.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const iTermWorkspacePairedThemeGraphite;
extern NSString *const iTermWorkspacePairedThemeCarbon;

// Menu order.
NSArray<NSString *> *iTermWorkspacePairedThemeNames(void);
BOOL iTermWorkspaceThemeIsPaired(NSString * _Nullable theme);
NSString *iTermWorkspacePairedThemeTitle(NSString *theme);

// sRGB ramp colors. Passing a name for which iTermWorkspaceThemeIsPaired() is
// NO is a programmer error.
// Terminal main-view ground (ramp step 1).
NSColor *iTermWorkspacePairedThemeGroundColor(NSString *theme, CGFloat alpha);
// Sidebar, Files and Sidecar chrome.
NSColor *iTermWorkspacePairedThemeRailColor(NSString *theme, CGFloat alpha);
// Popover plates lifted off the rail.
NSColor *iTermWorkspacePairedThemeCardColor(NSString *theme);
// Terminal text and cursor (ramp step 6).
NSColor *iTermWorkspacePairedThemeInkColor(NSString *theme);
// Underline and secondary text (ramp step 5).
NSColor *iTermWorkspacePairedThemeSecondaryInkColor(NSString *theme);
// The accent both themes share: a warm orange.
NSColor *iTermWorkspacePairedThemeAccentColor(NSString *theme);

#pragma mark - Sumi, the house theme

// Sumi: 2041's default theme, after Chief's study of Polestar's system (the
// Canvas, untitled canvas p36, n925c9e), in our own ink: the rail on a pale
// ground (#F0F0F0), the work on white paper (#FFFFFF), black for what matters
// and grey for what can wait, and one orange (#E0762D) that only points. It is
// a light theme: wherever native code asks whether the chrome is light, Sumi is.
extern NSString *const iTermWorkspaceThemeSumi;
BOOL iTermWorkspaceThemeIsSumi(NSString * _Nullable theme);
// Sumi's grounds and its hairline, sRGB.
NSColor *iTermWorkspaceSumiRailColor(CGFloat alpha);
NSColor *iTermWorkspaceSumiPaperColor(CGFloat alpha);
NSColor *iTermWorkspaceSumiHairlineColor(void);

// The terminal ground Sumi matches: white paper.
extern NSString *const iTermWorkspaceMainViewThemePaper;

// What a page's data-theme says for a chrome theme: a paired theme or Sumi by
// name, otherwise "light" or "dark" as the chrome is drawn.
NSString *iTermWorkspacePageThemeToken(NSString * _Nullable chromeTheme, BOOL light);

// The theme name a terminal program is told (AURELIAN_WORKSPACE_CHROME_THEME,
// AURELIAN_TERMINAL_MAIN_VIEW_THEME): Sumi and Paper as the light and white
// they extend, so programs that predate them keep their contract.
NSString *iTermWorkspaceThemeNameForEnvironment(NSString *theme);

#pragma mark - The main view matches the Appearance

// Unless a terminal theme is chosen explicitly, the terminal main view takes
// the Appearance's own: the stored value Match Appearance, also what an unset
// or unknown NoSyncWorkspaceMainViewTheme means. Every reader of the main
// view's theme resolves it here.
extern NSString *const iTermWorkspaceMainViewThemeMatchAppearance;

// The Appearance's own terminal sits one tonal step from its sheet: brighter
// on a light Appearance, deeper on a dark one. Material Light and Light take
// White, Material Dark and Dark take Black, a paired theme takes itself, and
// Auto follows the system's look. Unset or unknown, the Appearance is Sumi,
// the default, which takes Paper.
NSString *iTermWorkspaceMainViewThemeForAppearance(NSString * _Nullable appearance, BOOL systemIsDark);

// The stored choice: an explicit terminal theme, or Match Appearance.
NSString *iTermWorkspaceMainViewThemeChoice(void);

// The theme the main view paints: the choice, with Match Appearance resolved.
NSString *iTermWorkspaceMainViewResolvedTheme(void);

NS_ASSUME_NONNULL_END
