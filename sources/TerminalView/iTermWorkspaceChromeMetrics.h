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

NS_ASSUME_NONNULL_END
