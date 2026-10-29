//
//  iTermWorkspaceChromeMetrics.m
//  iTerm2
//

#import "iTermWorkspaceChromeMetrics.h"

static NSString *const iTermWorkspaceChromeZoomPercentKey = @"NoSyncWorkspaceChromeZoomPercent";
static NSString *const iTermWorkspaceChromeTransparencyKey = @"NoSyncWorkspaceTransparency";
NSString *const iTermWorkspaceChromeZoomDidChangeNotification = @"iTermWorkspaceChromeZoomDidChangeNotification";

static const CGFloat kMinPercent = 80;
static const CGFloat kMaxPercent = 140;
static const CGFloat kDefaultPercent = 100;

static CGFloat iTermWorkspaceChromeClampedPercent(CGFloat percent) {
    if (!isfinite(percent)) {
        return kDefaultPercent;
    }
    return MIN(kMaxPercent, MAX(kMinPercent, round(percent)));
}

CGFloat iTermWorkspaceChromeZoomPercent(void) {
    NSNumber *value = [NSUserDefaults.standardUserDefaults objectForKey:iTermWorkspaceChromeZoomPercentKey];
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
    [NSUserDefaults.standardUserDefaults setObject:@(clamped) forKey:iTermWorkspaceChromeZoomPercentKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:iTermWorkspaceChromeZoomDidChangeNotification
                                                        object:nil];
}

void iTermWorkspaceAdjustChromeZoomByPercent(CGFloat delta) {
    iTermWorkspaceSetChromeZoomPercent(iTermWorkspaceChromeZoomPercent() + delta);
}

double iTermWorkspaceChromeTransparencyPercent(void) {
    const double value = [NSUserDefaults.standardUserDefaults doubleForKey:iTermWorkspaceChromeTransparencyKey];
    return isfinite(value) ? MIN(100.0, MAX(0.0, value)) : 0;
}

CGFloat iTermWorkspaceChromeAlpha(CGFloat baseAlpha) {
    return MAX(0.0, MIN(1.0, baseAlpha * (1.0 - (CGFloat)iTermWorkspaceChromeTransparencyPercent() / 100.0)));
}
