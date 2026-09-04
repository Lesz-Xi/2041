//
//  iTermTitlebarOverlayView.h
//  iTerm2SharedARC
//
//  CMUX-style floating titlebar for the workspace-rail compact window: a slim
//  full-width strip pinned to the window top that hosts the fake window chrome
//  (stoplights, title, window number, proxy icon). It reserves NO layout space:
//  content is laid out to the window top and this view floats above it. At rest
//  it is alpha 0 and click-through; hovering into its zone fades it in.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@protocol iTermTitlebarOverlayViewDelegate<NSObject>
// Background fill for the strip (same source as the legacy titlebar band).
- (NSColor *)titlebarOverlayBackgroundColor;
// Policy gate consulted on mouse-enter (e.g., suppress while ⌘ is held or
// while a hotbox-suppressing first responder overlaps the strip).
- (BOOL)titlebarOverlayShouldReveal;
// Whether clicking the strip background may drag the window.
- (BOOL)titlebarOverlayCanDragWindow;
// Left/right insets of workspace chrome (rail + files, sidecar) that the
// overlay must not paint or reveal over. Values are in overlay-local points.
- (NSEdgeInsets)titlebarOverlayContentInsets;
@end

@interface iTermTitlebarOverlayView : NSView

@property (nonatomic, weak, nullable) id<iTermTitlebarOverlayViewDelegate> delegate;
// YES from the moment a reveal starts until a conceal starts. Gates hitTest.
@property (nonatomic, readonly) BOOL revealed;

// Re-pulls the delegate color and repaints. Call on theme/appearance changes.
- (void)updateBackgroundColor;
// Snap to hidden with no animation (mode transitions, fullscreen entry).
- (void)concealImmediately;

@end

NS_ASSUME_NONNULL_END
