//
//  iTermWorkspaceMainHeaderView.h
//  iTerm2
//
//  The strip across the top of the terminal column, closed by a hairline
//  (after Conductor's main view). It carries the "Open in" split button and,
//  as its trailing accessory, the sidecar toggle. The leading end stays empty
//  so the window's own buttons have a quiet corner to appear in.
//

#import <Cocoa/Cocoa.h>

#import "iTermWorkspaceOpenTarget.h"

NS_ASSUME_NONNULL_BEGIN

@protocol iTermWorkspaceMainHeaderViewDelegate<NSObject>
- (NSColor *)workspaceMainHeaderBackgroundColor;
- (BOOL)workspaceMainHeaderIsDark;
// The line that closes the strip; the sidebar's edge uses the same one.
- (NSColor *)workspaceMainHeaderHairlineColor;
// The raised surface the "Open in" menu hangs on, and the ink drawn on it.
- (NSColor *)workspaceMainHeaderMenuSurfaceColor;
- (NSColor *)workspaceMainHeaderMenuInkColor;
- (NSColor *)workspaceMainHeaderMenuSecondaryInkColor;
@end

@interface iTermWorkspaceMainHeaderView : NSView

@property(nonatomic, weak, nullable) id<iTermWorkspaceMainHeaderViewDelegate> delegate;
@property(nonatomic, weak, nullable) id<iTermWorkspaceOpenTargetHost> host;
// Laid out at the trailing edge while it is visible (the sidecar toggle).
@property(nonatomic, strong, nullable) NSView *trailingAccessoryView;

// Re-reads colors and the current open target.
- (void)refresh;

@end

NS_ASSUME_NONNULL_END
