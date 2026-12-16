//
//  iTermWorkspacePairedTheme.m
//  iTerm2
//

#import "iTermWorkspacePairedTheme.h"

#import "DebugLogging.h"
#import "iTermUserDefaults.h"

NSString *const iTermWorkspacePairedThemeGraphite = @"graphite";
NSString *const iTermWorkspacePairedThemeCarbon = @"carbon";
NSString *const iTermWorkspaceMainViewThemeMatchAppearance = @"match";
NSString *const iTermWorkspaceThemeSumi = @"sumi";
NSString *const iTermWorkspaceMainViewThemePaper = @"paper";

typedef struct {
    uint32_t ground;
    uint32_t rail;
    uint32_t card;
    uint32_t secondaryInk;
    uint32_t ink;
} iTermWorkspacePairedThemeRamp;

// ground, secondaryInk and ink are the Paper swatches verbatim. Graphite's rail
// is measured from its mockup, whose second swatch (#42413C) is the selection
// plate, too light for a ground; its card lifts the rail toward that swatch,
// the way Material Dark's popover plate sits one step above its rail. Carbon's
// rail and card follow Conductor's sidebar (see below).
static const iTermWorkspacePairedThemeRamp iTermWorkspacePairedThemeGraphiteRamp = {
    .ground = 0x23231F,
    .rail = 0x272725,
    .card = 0x30302D,
    .secondaryInk = 0xAAA69D,
    .ink = 0xDDDCDA,
};

// Carbon's chrome (sidebar, Files, sidecar) follows Conductor's sidebar,
// measured from its window: a warm #23211E rail and #2E2B28 plates. The
// terminal ground stays the Paper swatch.
static const iTermWorkspacePairedThemeRamp iTermWorkspacePairedThemeCarbonRamp = {
    .ground = 0x161410,
    .rail = 0x23211E,
    .card = 0x2E2B28,
    .secondaryInk = 0xAAA59C,
    .ink = 0xDCDBDA,
};

NSArray<NSString *> *iTermWorkspacePairedThemeNames(void) {
    return @[ iTermWorkspacePairedThemeGraphite, iTermWorkspacePairedThemeCarbon ];
}

BOOL iTermWorkspaceThemeIsPaired(NSString *theme) {
    return [theme isEqualToString:iTermWorkspacePairedThemeGraphite] ||
           [theme isEqualToString:iTermWorkspacePairedThemeCarbon];
}

NSString *iTermWorkspacePairedThemeTitle(NSString *theme) {
    return [theme isEqualToString:iTermWorkspacePairedThemeCarbon] ? @"Carbon" : @"Graphite";
}

static iTermWorkspacePairedThemeRamp iTermWorkspacePairedThemeRampForTheme(NSString *theme) {
    ITAssertWithMessage(iTermWorkspaceThemeIsPaired(theme), @"Not a paired theme: %@", theme);
    return [theme isEqualToString:iTermWorkspacePairedThemeCarbon] ? iTermWorkspacePairedThemeCarbonRamp
                                                                  : iTermWorkspacePairedThemeGraphiteRamp;
}

// Paper's swatches are sRGB hex, so build sRGB colors rather than the
// calibrated-RGB values the older themes use; the window shows the designed hex.
static NSColor *iTermWorkspacePairedThemeColor(uint32_t rgb, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xFF) / 255.0
                               green:((rgb >> 8) & 0xFF) / 255.0
                                blue:(rgb & 0xFF) / 255.0
                               alpha:alpha];
}

NSColor *iTermWorkspacePairedThemeGroundColor(NSString *theme, CGFloat alpha) {
    return iTermWorkspacePairedThemeColor(iTermWorkspacePairedThemeRampForTheme(theme).ground, alpha);
}

NSColor *iTermWorkspacePairedThemeRailColor(NSString *theme, CGFloat alpha) {
    return iTermWorkspacePairedThemeColor(iTermWorkspacePairedThemeRampForTheme(theme).rail, alpha);
}

NSColor *iTermWorkspacePairedThemeCardColor(NSString *theme) {
    return iTermWorkspacePairedThemeColor(iTermWorkspacePairedThemeRampForTheme(theme).card, 1.0);
}

NSColor *iTermWorkspacePairedThemeInkColor(NSString *theme) {
    return iTermWorkspacePairedThemeColor(iTermWorkspacePairedThemeRampForTheme(theme).ink, 1.0);
}

NSColor *iTermWorkspacePairedThemeSecondaryInkColor(NSString *theme) {
    return iTermWorkspacePairedThemeColor(iTermWorkspacePairedThemeRampForTheme(theme).secondaryInk, 1.0);
}

NSColor *iTermWorkspacePairedThemeAccentColor(NSString *theme) {
    return iTermWorkspacePairedThemeColor(0xF0883E, 1.0);
}

#pragma mark - Sumi

BOOL iTermWorkspaceThemeIsSumi(NSString *theme) {
    return [theme isEqualToString:iTermWorkspaceThemeSumi];
}

// The study's Ground, Paper and Hairline (#F0F0F0, #FFFFFF, #D9D9D9).
NSColor *iTermWorkspaceSumiRailColor(CGFloat alpha) {
    return iTermWorkspacePairedThemeColor(0xF0F0F0, alpha);
}

NSColor *iTermWorkspaceSumiPaperColor(CGFloat alpha) {
    return iTermWorkspacePairedThemeColor(0xFFFFFF, alpha);
}

NSColor *iTermWorkspaceSumiHairlineColor(void) {
    return iTermWorkspacePairedThemeColor(0xD9D9D9, 1.0);
}

NSString *iTermWorkspacePageThemeToken(NSString *chromeTheme, BOOL light) {
    if (iTermWorkspaceThemeIsPaired(chromeTheme)) {
        return chromeTheme;
    }
    if (iTermWorkspaceThemeIsSumi(chromeTheme)) {
        return iTermWorkspaceThemeSumi;
    }
    return light ? @"light" : @"dark";
}

NSString *iTermWorkspaceThemeNameForEnvironment(NSString *theme) {
    if (iTermWorkspaceThemeIsSumi(theme)) {
        return @"light";
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemePaper]) {
        return @"white";
    }
    return theme;
}

#pragma mark - The main view matches the Appearance

static NSString *const iTermWorkspaceMainViewThemeKey = @"NoSyncWorkspaceMainViewTheme";
static NSString *const iTermWorkspaceAppearanceThemeKey = @"NoSyncWorkspaceChromeTheme";

static BOOL iTermWorkspaceMainViewThemeIsExplicit(NSString * _Nullable theme) {
    static NSSet<NSString *> *themes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        themes = [NSSet setWithArray:@[ @"paper", @"white", @"porcelain", @"mercury", @"silver", @"tungsten", @"black" ]];
    });
    return theme != nil && ([themes containsObject:theme] || iTermWorkspaceThemeIsPaired(theme));
}

NSString *iTermWorkspaceMainViewThemeForAppearance(NSString * _Nullable appearance, BOOL systemIsDark) {
    if (iTermWorkspaceThemeIsPaired(appearance)) {
        return appearance;
    }
    if ([appearance isEqualToString:@"material-light"] || [appearance isEqualToString:@"light"]) {
        return @"white";
    }
    if ([appearance isEqualToString:@"material-dark"] || [appearance isEqualToString:@"dark"]) {
        return @"black";
    }
    if ([appearance isEqualToString:@"auto"]) {
        return systemIsDark ? @"black" : @"white";
    }
    // Sumi's work sits on white paper. Unset or unknown, the Appearance is
    // Sumi, the default (as iTermWorkspaceChromeCurrentTheme reads it).
    return iTermWorkspaceMainViewThemePaper;
}

NSString *iTermWorkspaceMainViewThemeChoice(void) {
    NSString *stored = [[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceMainViewThemeKey];
    return iTermWorkspaceMainViewThemeIsExplicit(stored) ? stored : iTermWorkspaceMainViewThemeMatchAppearance;
}

NSString *iTermWorkspaceMainViewResolvedTheme(void) {
    NSString *choice = iTermWorkspaceMainViewThemeChoice();
    if (![choice isEqualToString:iTermWorkspaceMainViewThemeMatchAppearance]) {
        return choice;
    }
    NSAppearanceName look = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua,
                                                                                            NSAppearanceNameDarkAqua ]];
    return iTermWorkspaceMainViewThemeForAppearance([[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceAppearanceThemeKey],
                                                    [look isEqualToString:NSAppearanceNameDarkAqua]);
}
