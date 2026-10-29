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

#pragma mark - The main view matches the Appearance

// Unless a terminal theme is chosen explicitly, the terminal main view takes
// the Appearance's own: the stored value Match Appearance, also what an unset
// or unknown NoSyncWorkspaceMainViewTheme means. Every reader of the main
// view's theme resolves it here.
extern NSString *const iTermWorkspaceMainViewThemeMatchAppearance;

// The Appearance's own terminal sits one tonal step from its sheet: brighter
// on a light Appearance, deeper on a dark one. Material Light and Light take
// White, Material Dark and Dark take Black, a paired theme takes itself, and
// Auto (or anything unknown) follows the system's look.
NSString *iTermWorkspaceMainViewThemeForAppearance(NSString * _Nullable appearance, BOOL systemIsDark);

// The stored choice: an explicit terminal theme, or Match Appearance.
NSString *iTermWorkspaceMainViewThemeChoice(void);

// The theme the main view paints: the choice, with Match Appearance resolved.
NSString *iTermWorkspaceMainViewResolvedTheme(void);

#pragma mark - Following the system's look

// An Appearance that names no look of its own (Auto, or anything unknown)
// follows the system's light or dark; the named ones (Light, Dark, the
// Material pair and the paired themes) do not.
BOOL iTermWorkspaceAppearanceFollowsSystem(NSString * _Nullable appearance);

// While the Appearance follows the system, a macOS light/dark flip changes
// what the chrome and a matching main view wear, but nothing re-resolved them.
// This watches the system's look and posts the chrome theme change once per
// flip, and only then: a named Appearance does not change. Idempotent.
void iTermWorkspaceFollowSystemAppearance(void);

NS_ASSUME_NONNULL_END
