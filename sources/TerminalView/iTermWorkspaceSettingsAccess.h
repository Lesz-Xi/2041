//
//  iTermWorkspaceSettingsAccess.h
//  2041
//
//  The Settings page's way to 2041's own settings (plan 2026-12-15, Phase 3).
//  Each value keeps its one owner: these forward to the functions the rail's
//  menu has always used (iTermWorkspaceRailView.m), so the page adds no second
//  store and no second set of rules. Transparency, App zoom and Hairlines are
//  public already (iTermWorkspaceChromeMetrics.h).
//
//  Every setter validates as its owner does: an unknown value falls back to
//  the owner's default and never reaches NSUserDefaults as given.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// The sidebar's own theme, in the menu's order: auto, light, dark,
// material-light, material-dark, then the paired themes (graphite, carbon).
NSArray<NSString *> *iTermWorkspaceSettingsAppearanceThemes(void);
NSString *iTermWorkspaceSettingsAppearanceTheme(void);
void iTermWorkspaceSettingsSetAppearanceTheme(NSString *theme);

// The whole window at once: sumi (the default: Sumi's chrome and its Paper
// well), light (Material Light and its own White well), graphite or carbon. The current look is "" while the sidebar and the
// terminal are set apart.
NSArray<NSString *> *iTermWorkspaceSettingsWindowLooks(void);
// What a Sumi page's data-theme says now: sumi, a paired theme, or light or
// dark as the chrome is drawn (iTermWorkspacePageThemeToken).
NSString *iTermWorkspaceSettingsPageTheme(void);
NSString *iTermWorkspaceSettingsWindowLook(void);
void iTermWorkspaceSettingsSetWindowLook(NSString *look);

// The terminal main view: "match" (Match Appearance), then white, porcelain,
// mercury, silver, tungsten, black and the paired themes. The value is the
// choice, not what Match Appearance resolves to.
NSArray<NSString *> *iTermWorkspaceSettingsMainViewThemes(void);
NSString *iTermWorkspaceSettingsMainViewTheme(void);
void iTermWorkspaceSettingsSetMainViewTheme(NSString *theme);

// The terminal font: the installed choices only.
NSArray<NSString *> *iTermWorkspaceSettingsTerminalFonts(void);
NSString *iTermWorkspaceSettingsTerminalFont(void);
void iTermWorkspaceSettingsSetTerminalFont(NSString *name);

// bar, block or underline.
NSString *iTermWorkspaceSettingsCursorStyle(void);
void iTermWorkspaceSettingsSetCursorStyle(NSString *style);

// Lines per scroll step, 1 to 10.
NSInteger iTermWorkspaceSettingsScrollLines(void);
void iTermWorkspaceSettingsSetScrollLines(NSInteger lines);

NS_ASSUME_NONNULL_END
