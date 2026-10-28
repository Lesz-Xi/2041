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
// The accent both themes share: the 2041 gold from the Paper board.
NSColor *iTermWorkspacePairedThemeAccentColor(NSString *theme);

NS_ASSUME_NONNULL_END
