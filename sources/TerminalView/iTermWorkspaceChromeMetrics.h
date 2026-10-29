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
// Transparency shows the desktop through a window, so it belongs to the
// window: none in full screen, where there is no desktop to show, and a child
// panel (the sidecar) takes its host window's. Every surface reads it here:
// the terminal, the chrome, the backing and the sidecar panel. A nil window
// reads the setting.
double iTermWorkspaceTransparencyPercentForWindow(NSWindow * _Nullable window);
CGFloat iTermWorkspaceChromeAlphaForWindow(CGFloat baseAlpha, NSWindow * _Nullable window);
// Entering or leaving full screen changes a window's transparency without the
// setting changing; this reposts the transparency notification then. Idempotent.
void iTermWorkspaceObserveFullScreenTransparency(void);

// Transparency is an alpha that the terminal renderer and the chrome read when
// they draw, not a theme. Changing it posts this, never the chrome theme
// notification, whose listeners reload every session's colours and jiggle
// every terminal (a SIGWINCH redraw in each). While a slider drags it is
// posted at most once per run-loop turn. userInfo's
// iTermWorkspaceTransparencyCrossedZeroKey is @YES when the value moved
// between zero and non-zero since the last post, which turns window
// transparency on or off.
extern NSString *const iTermWorkspaceTransparencyDidChangeNotification;
extern NSString *const iTermWorkspaceTransparencyCrossedZeroKey;
void iTermWorkspaceSetChromeTransparencyPercent(double percent);

// Hairlines. Minimal separates the sidebar, main view and sidecar by space and
// tone; this switch (off by default) draws their structural lines back: region
// edges and section rules, never control outlines. A line only appears or
// disappears; nothing moves. Changing it posts the chrome theme notification,
// on which every workspace surface already redraws.
BOOL iTermWorkspaceChromeShowsHairlines(void);
void iTermWorkspaceSetChromeShowsHairlines(BOOL show);

// The terminal well (Minimal, phase 2), on unless NoSyncWorkspaceTerminalWell
// is set to NO. The terminal sits in a rounded well of its own
// background colour, set into the window's sheet (the sidebar's colour). The
// margin is sheet showing around the well; the padding is well showing around
// the terminal, at least 0.3 x the radius so the square terminal never shows
// past the rounded corners. Sizes follow App zoom.
BOOL iTermWorkspaceChromeShowsTerminalWell(void);
CGFloat iTermWorkspaceTerminalWellRadius(void);
CGFloat iTermWorkspaceTerminalWellPadding(void);
// How far the terminal sits in from the space reserved for it (between the
// sidebar and the sidecar, under the header): margin plus padding on each
// side, half a margin on top, where the header already separates. Zero when
// the well is off or the window is too small to give the space up.
NSEdgeInsets iTermWorkspaceTerminalWellInsets(NSSize windowSize);

NS_ASSUME_NONNULL_END
