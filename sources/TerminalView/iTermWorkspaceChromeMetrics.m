//
//  iTermWorkspaceChromeMetrics.m
//  iTerm2
//

#import "iTermWorkspaceChromeMetrics.h"
#import "iTermUserDefaults.h"

static NSString *const iTermWorkspaceChromeZoomPercentKey = @"NoSyncWorkspaceChromeZoomPercent";
static NSString *const iTermWorkspaceChromeTransparencyKey = @"NoSyncWorkspaceTransparency";
static NSString *const iTermWorkspaceChromeHairlinesKey = @"NoSyncWorkspaceHairlines";
static NSString *const iTermWorkspaceChromeTerminalWellKey = @"NoSyncWorkspaceTerminalWell";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";
NSString *const iTermWorkspaceChromeZoomDidChangeNotification = @"iTermWorkspaceChromeZoomDidChangeNotification";
NSString *const iTermWorkspaceTransparencyDidChangeNotification = @"iTermWorkspaceTransparencyDidChangeNotification";
NSString *const iTermWorkspaceTransparencyCrossedZeroKey = @"crossedZero";

static const CGFloat kMinPercent = 80;
static const CGFloat kMaxPercent = 140;
static const CGFloat kDefaultPercent = 100;

static const CGFloat kTerminalWellRadius = 14;
static const CGFloat kTerminalWellMargin = 10;
static const CGFloat kTerminalWellPadding = 8;
static const CGFloat kTerminalWellMinimumWindowWidth = 640;
static const CGFloat kTerminalWellMinimumWindowHeight = 360;

static CGFloat iTermWorkspaceChromeClampedPercent(CGFloat percent) {
    if (!isfinite(percent)) {
        return kDefaultPercent;
    }
    return MIN(kMaxPercent, MAX(kMinPercent, round(percent)));
}

CGFloat iTermWorkspaceChromeZoomPercent(void) {
    NSNumber *value = [[iTermUserDefaults userDefaults] objectForKey:iTermWorkspaceChromeZoomPercentKey];
    if (![value isKindOfClass:NSNumber.class]) {
        return kDefaultPercent;
    }
    return iTermWorkspaceChromeClampedPercent(value.doubleValue);
}

CGFloat iTermWorkspaceChromeScale(void) {
    return iTermWorkspaceChromeZoomPercent() / 100.0;
}

CGFloat iTermWorkspaceChromeSize(CGFloat base) {
    return round(base * iTermWorkspaceChromeScale());
}

void iTermWorkspaceSetChromeZoomPercent(CGFloat percent) {
    const CGFloat clamped = iTermWorkspaceChromeClampedPercent(percent);
    if (fabs(clamped - iTermWorkspaceChromeZoomPercent()) < 0.5) {
        return;
    }
    [[iTermUserDefaults userDefaults] setObject:@(clamped) forKey:iTermWorkspaceChromeZoomPercentKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:iTermWorkspaceChromeZoomDidChangeNotification
                                                        object:nil];
}

void iTermWorkspaceAdjustChromeZoomByPercent(CGFloat delta) {
    iTermWorkspaceSetChromeZoomPercent(iTermWorkspaceChromeZoomPercent() + delta);
}

double iTermWorkspaceChromeTransparencyPercent(void) {
    const double value = [[iTermUserDefaults userDefaults] doubleForKey:iTermWorkspaceChromeTransparencyKey];
    return isfinite(value) ? MIN(100.0, MAX(0.0, value)) : 0;
}

static NSWindow *iTermWorkspaceHostWindow(NSWindow *window) {
    while (window.parentWindow) {
        window = window.parentWindow;
    }
    return window;
}

double iTermWorkspaceTransparencyPercentForWindow(NSWindow *window) {
    if (iTermWorkspaceHostWindow(window).styleMask & NSWindowStyleMaskFullScreen) {
        return 0;
    }
    return iTermWorkspaceChromeTransparencyPercent();
}

CGFloat iTermWorkspaceChromeAlphaForWindow(CGFloat baseAlpha, NSWindow *window) {
    return MAX(0.0, MIN(1.0, baseAlpha * (1.0 - (CGFloat)iTermWorkspaceTransparencyPercentForWindow(window) / 100.0)));
}

void iTermWorkspaceObserveFullScreenTransparency(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSNotificationName name in @[ NSWindowDidEnterFullScreenNotification, NSWindowDidExitFullScreenNotification ]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name
                                                            object:nil
                                                             queue:nil
                                                        usingBlock:^(NSNotification *notification) {
                if (iTermWorkspaceChromeTransparencyPercent() <= 0) {
                    return;
                }
                [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceTransparencyDidChangeNotification
                                                                  object:nil
                                                                userInfo:@{ iTermWorkspaceTransparencyCrossedZeroKey: @YES }];
            }];
        }
    });
}

void iTermWorkspaceSetChromeTransparencyPercent(double percent) {
    static BOOL postScheduled;
    static BOOL crossedZero;
    const double before = iTermWorkspaceChromeTransparencyPercent();
    const double after = isfinite(percent) ? MIN(100.0, MAX(0.0, percent)) : before;
    if (after == before) {
        return;
    }
    [[iTermUserDefaults userDefaults] setDouble:after forKey:iTermWorkspaceChromeTransparencyKey];
    crossedZero = crossedZero || ((before > 0) != (after > 0));
    if (postScheduled) {
        return;
    }
    // One post per run-loop turn, however many ticks a drag delivers. The
    // main queue drains in common modes, so this runs during menu tracking.
    postScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDictionary *userInfo = @{ iTermWorkspaceTransparencyCrossedZeroKey: @(crossedZero) };
        postScheduled = NO;
        crossedZero = NO;
        [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceTransparencyDidChangeNotification
                                                          object:nil
                                                        userInfo:userInfo];
    });
}

BOOL iTermWorkspaceChromeShowsHairlines(void) {
    return [[iTermUserDefaults userDefaults] boolForKey:iTermWorkspaceChromeHairlinesKey];
}

void iTermWorkspaceSetChromeShowsHairlines(BOOL show) {
    if (show == iTermWorkspaceChromeShowsHairlines()) {
        return;
    }
    [[iTermUserDefaults userDefaults] setBool:show forKey:iTermWorkspaceChromeHairlinesKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

BOOL iTermWorkspaceChromeShowsTerminalWell(void) {
    NSNumber *value = [[iTermUserDefaults userDefaults] objectForKey:iTermWorkspaceChromeTerminalWellKey];
    return [value isKindOfClass:NSNumber.class] ? value.boolValue : YES;
}

CGFloat iTermWorkspaceTerminalWellRadius(void) {
    return iTermWorkspaceChromeSize(kTerminalWellRadius);
}

CGFloat iTermWorkspaceTerminalWellPadding(void) {
    return iTermWorkspaceChromeSize(kTerminalWellPadding);
}

NSEdgeInsets iTermWorkspaceTerminalWellInsets(NSSize windowSize) {
    if (!iTermWorkspaceChromeShowsTerminalWell() ||
        windowSize.width < kTerminalWellMinimumWindowWidth ||
        windowSize.height < kTerminalWellMinimumWindowHeight) {
        return NSEdgeInsetsZero;
    }
    const CGFloat margin = iTermWorkspaceChromeSize(kTerminalWellMargin);
    const CGFloat padding = iTermWorkspaceTerminalWellPadding();
    return NSEdgeInsetsMake(round(margin / 2) + padding, margin + padding, margin + padding, margin + padding);
}
