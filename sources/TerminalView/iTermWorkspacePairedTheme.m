//
//  iTermWorkspacePairedTheme.m
//  iTerm2
//

#import "iTermWorkspacePairedTheme.h"

#import "DebugLogging.h"

NSString *const iTermWorkspacePairedThemeGraphite = @"graphite";
NSString *const iTermWorkspacePairedThemeCarbon = @"carbon";
NSString *const iTermWorkspaceMainViewThemeMatchAppearance = @"match";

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

#pragma mark - The main view matches the Appearance

static NSString *const iTermWorkspaceMainViewThemeKey = @"NoSyncWorkspaceMainViewTheme";
static NSString *const iTermWorkspaceAppearanceThemeKey = @"NoSyncWorkspaceChromeTheme";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";

static BOOL iTermWorkspaceMainViewThemeIsExplicit(NSString * _Nullable theme) {
    static NSSet<NSString *> *themes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        themes = [NSSet setWithArray:@[ @"white", @"porcelain", @"mercury", @"silver", @"tungsten", @"black" ]];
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
    return systemIsDark ? @"black" : @"white";
}

NSString *iTermWorkspaceMainViewThemeChoice(void) {
    NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceMainViewThemeKey];
    return iTermWorkspaceMainViewThemeIsExplicit(stored) ? stored : iTermWorkspaceMainViewThemeMatchAppearance;
}

NSString *iTermWorkspaceMainViewResolvedTheme(void) {
    NSString *choice = iTermWorkspaceMainViewThemeChoice();
    if (![choice isEqualToString:iTermWorkspaceMainViewThemeMatchAppearance]) {
        return choice;
    }
    NSAppearanceName look = [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua,
                                                                                            NSAppearanceNameDarkAqua ]];
    return iTermWorkspaceMainViewThemeForAppearance([NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceAppearanceThemeKey],
                                                    [look isEqualToString:NSAppearanceNameDarkAqua]);
}

#pragma mark - Following the system's look

BOOL iTermWorkspaceAppearanceFollowsSystem(NSString * _Nullable appearance) {
    return !(iTermWorkspaceThemeIsPaired(appearance) ||
             [appearance isEqualToString:@"material-light"] || [appearance isEqualToString:@"light"] ||
             [appearance isEqualToString:@"material-dark"] || [appearance isEqualToString:@"dark"]);
}

static NSAppearanceName iTermWorkspaceSystemLook(void) {
    return [NSApp.effectiveAppearance bestMatchFromAppearancesWithNames:@[ NSAppearanceNameAqua, NSAppearanceNameDarkAqua ]];
}

static void *iTermWorkspaceSystemAppearanceContext = &iTermWorkspaceSystemAppearanceContext;

@interface iTermWorkspaceSystemAppearanceObserver : NSObject
@end

@implementation iTermWorkspaceSystemAppearanceObserver {
    NSAppearanceName _look;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _look = [iTermWorkspaceSystemLook() copy];
        [NSApp addObserver:self forKeyPath:@"effectiveAppearance" options:0 context:iTermWorkspaceSystemAppearanceContext];
    }
    return self;
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
    if (context != iTermWorkspaceSystemAppearanceContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    // Later, on the main queue: KVO can arrive in the middle of an
    // appearance change, and the theme change reloads every session.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self systemLookMayHaveChanged];
    });
}

- (void)systemLookMayHaveChanged {
    NSAppearanceName look = iTermWorkspaceSystemLook();
    if (look == _look || [look isEqualToString:_look]) {
        return;
    }
    _look = [look copy];
    if (!iTermWorkspaceAppearanceFollowsSystem([NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceAppearanceThemeKey])) {
        return;
    }
    DLog(@"System look changed to %@; the Appearance follows it", look);
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

@end

// Held for the app's lifetime: KVO does not retain its observer.
static iTermWorkspaceSystemAppearanceObserver *iTermWorkspaceSharedSystemAppearanceObserver;

void iTermWorkspaceFollowSystemAppearance(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        iTermWorkspaceSharedSystemAppearanceObserver = [[iTermWorkspaceSystemAppearanceObserver alloc] init];
    });
}
