//
//  iTermWorkspaceChromeMetrics.h
//  iTerm2
//
//  One App-zoom scale for workspace chrome: rail, Files, sidecar, sidebar.
//  Terminal profile fonts are not included.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const iTermWorkspaceChromeZoomDidChangeNotification;

CGFloat iTermWorkspaceChromeZoomPercent(void);
CGFloat iTermWorkspaceChromeScale(void);
CGFloat iTermWorkspaceChromeSize(CGFloat base);
void iTermWorkspaceSetChromeZoomPercent(CGFloat percent);
void iTermWorkspaceAdjustChromeZoomByPercent(CGFloat delta);

// One Transparency rule for workspace chrome (sidebar, Files, sidecar,
// header): the Settings > Transparency percent (0-100), and a surface's alpha
// for it. `baseAlpha` is the surface's opacity at 0%; 100% makes it clear.
double iTermWorkspaceChromeTransparencyPercent(void);
CGFloat iTermWorkspaceChromeAlpha(CGFloat baseAlpha);

NS_ASSUME_NONNULL_END
