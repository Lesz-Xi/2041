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
// The theme's accent, for the few marks that should read before the text.
- (NSColor *)workspaceMainHeaderAccentColor;
// The colour for commits to push or pull (the repository line's arrows).
- (NSColor *)workspaceMainHeaderSyncColor;
@end

@interface iTermWorkspaceMainHeaderView : NSView

@property(nonatomic, weak, nullable) id<iTermWorkspaceMainHeaderViewDelegate> delegate;
@property(nonatomic, weak, nullable) id<iTermWorkspaceOpenTargetHost> host;
// Laid out at the trailing edge while it is visible (the sidecar toggle).
@property(nonatomic, strong, nullable) NSView *trailingAccessoryView;
// Where the leading content (the repository line) starts. Larger while the
// window buttons and the sidebar toggle sit over the header's leading end.
@property(nonatomic) CGFloat leadingInset;

// How many of this window's sessions are waiting for you. Zero hides the
// count; going from none to some is announced to VoiceOver.
@property(nonatomic) NSUInteger needsYouCount;
// The key that jumps to the next one, as the menu shows it ("⌃⌘J").
@property(nonatomic, copy) NSString *needsYouKeyHint;

// Re-reads colors and the current open target.
- (void)refresh;

@end

NS_ASSUME_NONNULL_END
