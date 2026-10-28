//
//  SessionTitleView.m
//  iTerm
//
//  Created by George Nachman on 10/21/11.
//  Copyright 2011 George Nachman. All rights reserved.
//

#import "SessionTitleView.h"
#import "iTermAdvancedSettingsModel.h"
#import "PSMCachedTitle.h"
#import "iTermHamburgerButton.h"
#import "iTermPreferences.h"
#import "iTermStatusBarViewController.h"
#import "NSAppearance+iTerm.h"
#import "NSColor+iTerm.h"
#import "NSImage+iTerm.h"
#import "NSStringITerm.h"
#import "PSMMinimalTabStyle.h"
#import "PSMTabBarControl.h"
#import "PTYWindow.h"
#import "SFSymbolEnum.h"

const double kBottomMargin = 0;
static const CGFloat kButtonSize = 17;

@interface NoFirstResponderButton : NSButton
@end

@implementation NoFirstResponderButton

// Sometimes the button becomes the first responder for some weird reason.
// Prevent that from happening. Bug 1924. This is just an experiment to see if it works (4/16/13)
- (BOOL)acceptsFirstResponder {
    return NO;
}

@end

@implementation SessionTitleView {
    NSTextField *label_;
    NSButton *closeButton_;
    NSButton *lockButton_;
    iTermHamburgerButton *menuButton_;
    // 2041: close and menu sit at the trailing edge and stay quiet until the
    // pointer is over this header. Alpha, not `hidden`, so VoiceOver can still
    // reach and press them at rest.
    NSTrackingArea *_hoverTrackingArea;
    BOOL _controlsRevealed;
}

@synthesize title = title_;
@synthesize delegate = delegate_;
@synthesize dimmingAmount = dimmingAmount_;
@synthesize statusBarViewController = _statusBarViewController;

static const double kMargin = 5;
static const CGFloat kLockButtonSize = 14;

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        NSImage *closeImage = [NSImage it_imageNamed:@"closebutton" forClass:self.class];
        closeButton_ = [[NoFirstResponderButton alloc] initWithFrame:NSMakeRect(0, 0, kButtonSize, kButtonSize)];
        [closeButton_ setButtonType:NSButtonTypeMomentaryPushIn];
        [closeButton_ setImage:closeImage];
        [closeButton_ setTarget:self];
        [closeButton_ setAction:@selector(close:)];
        [closeButton_ setBordered:NO];
        [closeButton_ setTitle:@""];
        [[closeButton_ cell] setHighlightsBy:NSContentsCellMask];
        [closeButton_ setAccessibilityLabel:@"Close pane"];
        [closeButton_ setToolTip:@"Close pane"];
        [self addSubview:closeButton_];

        __weak __typeof(self) weakSelf = self;
        menuButton_ = [[iTermHamburgerButton alloc] initWithMenuProvider:^NSMenu * _Nonnull {
            return [weakSelf menu];
        }];
        [menuButton_ setAccessibilityLabel:@"Pane menu"];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(modifierShortcutDidChange:)
                                                     name:kPSMModifierChangedNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(advancedSettingsDidChange:)
                                                     name:iTermAdvancedSettingsDidChange
                                                   object:nil];

        // Menu button - positioned at right edge
        [self addSubview:menuButton_];

        // Create lock button - positioned to the left of menu button, hidden by default
        NSImage *lockImage = [NSImage imageWithSystemSymbolName:SFSymbolGetString(SFSymbolLockFill)
                                         accessibilityDescription:@"Pane is locked"];
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightMedium];
        lockImage = [lockImage imageWithSymbolConfiguration:config];

        lockButton_ = [[NoFirstResponderButton alloc] initWithFrame:NSMakeRect(0, 0, kLockButtonSize, kLockButtonSize)];
        [lockButton_ setButtonType:NSButtonTypeMomentaryPushIn];
        [lockButton_ setImage:lockImage];
        [lockButton_ setTarget:self];
        [lockButton_ setAction:@selector(toggleLock:)];
        [lockButton_ setBordered:NO];
        [lockButton_ setTitle:@""];
        [lockButton_ setToolTip:@"This pane is locked. It cannot be moved, swapped, or dragged, and closing it requires confirmation. Right-click to unlock."];
        [[lockButton_ cell] setHighlightsBy:NSContentsCellMask];
        [lockButton_ setHidden:YES]; // Hidden by default until delegate says it's locked
        [self addSubview:lockButton_];

        label_ = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 100, frame.size.height)];
        label_.lineBreakMode = NSLineBreakByTruncatingTail;
        [label_ setStringValue:@""];
        [label_ setBezeled:NO];
        [label_ setDrawsBackground:NO];
        [label_ setEditable:NO];
        [label_ setSelectable:NO];
        [label_ setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
        [label_ sizeToFit];

        [self addSubview:label_];

        closeButton_.alphaValue = 0;
        menuButton_.alphaValue = 0;
        [self layoutSubviews];
        [menuButton_ setAutoresizingMask:NSViewMinXMargin];
        [closeButton_ setAutoresizingMask:NSViewMinXMargin];
        [lockButton_ setAutoresizingMask:NSViewMinXMargin]; // Stay at right side
        [label_ setAutoresizingMask:NSViewMaxYMargin | NSViewWidthSizable];
        [self addCursorRect:NSMakeRect(0, 0, frame.size.width, frame.size.height)
                     cursor:[NSCursor arrowCursor]];

        _hoverTrackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                          options:(NSTrackingMouseEnteredAndExited |
                                                                   NSTrackingActiveInActiveApp |
                                                                   NSTrackingInVisibleRect)
                                                            owner:self
                                                         userInfo:nil];
        [self addTrackingArea:_hoverTrackingArea];

        [self updateTextColor];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

// 2041 layout, trailing edge inward: menu, close, then the lock badge when the
// pane is locked. The leading corner stays free of controls, so the window's
// own buttons can never cover a pane's close button there.
- (void)layoutSubviews {
    const NSRect frame = self.frame;
    menuButton_.frame = NSMakeRect(frame.size.width - menuButton_.image.size.width - 6,
                                   (frame.size.height - menuButton_.image.size.height) / 2,
                                   menuButton_.image.size.width,
                                   menuButton_.image.size.height);
    closeButton_.frame = NSMakeRect(NSMinX(menuButton_.frame) - kMargin - kButtonSize,
                                    (frame.size.height - kButtonSize) / 2,
                                    kButtonSize,
                                    kButtonSize);
    lockButton_.frame = NSMakeRect(NSMinX(closeButton_.frame) - kMargin - kLockButtonSize,
                                   (frame.size.height - kLockButtonSize) / 2,
                                   kLockButtonSize,
                                   kLockButtonSize);
    [label_ sizeToFit];
    NSRect lframe = label_.frame;
    const CGFloat x = kMargin + 3;
    lframe.origin.x = x;
    lframe.origin.y = (frame.size.height - lframe.size.height) / 2 + kBottomMargin;
    // The title keeps the same width whether or not the controls are showing,
    // so hovering never reflows it.
    lframe.size.width = MAX(0, [self minXOfTrailingControls] - x - kMargin);
    label_.frame = lframe;
}

- (CGFloat)minXOfTrailingControls {
    return lockButton_.isHidden ? NSMinX(closeButton_.frame) : NSMinX(lockButton_.frame);
}

- (void)scrollWheel:(NSEvent *)event {
    DLog(@"%@", event);
    [super scrollWheel:event];
}

- (NSMenu *)menu {
    return delegate_.menu;
}

- (void)setStatusBarViewController:(iTermStatusBarViewController *)statusBarViewController {
    [_statusBarViewController.view removeFromSuperview];
    _statusBarViewController = statusBarViewController;
    if (statusBarViewController) {
        [self addSubview:statusBarViewController.view];
    }
    [self layoutStatusBar];
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [super resizeSubviewsWithOldSize:oldSize];
    [self layoutStatusBar];
}

- (void)layoutStatusBar {
    if (_statusBarViewController) {
        const CGFloat margin = 5;
        const CGFloat minX = margin;
        _statusBarViewController.view.frame = NSMakeRect(minX,
                                                         1,
                                                         MAX(0, [self minXOfTrailingControls] - margin - minX),
                                                         self.frame.size.height);
        label_.hidden = YES;
    } else {
        // You can have either a label or a status bar but not both.
        label_.hidden = NO;
    }
}

- (void)close:(id)sender
{
    [delegate_ close];
}

- (void)toggleLock:(id)sender {
    [delegate_ sessionTitleViewToggleLock];
    [self updateLockButton];
}

- (void)updateLockButton {
    BOOL locked = [delegate_ sessionTitleViewIsLocked];
    [lockButton_ setHidden:!locked];
    [self layoutSubviews];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)insaneRect {
    const NSRect dirtyRect = NSIntersectionRect(insaneRect, self.bounds);
    NSColor *color = [self.delegate sessionTitleViewBackgroundColor];
    [color set];
    NSRectFill(dirtyRect);

    if (!self.window.ptyWindow.it_terminalWindowUseMinimalStyle) {
        if ([color perceivedBrightness] > 0.5) {
            [[[NSColor blackColor] colorWithAlphaComponent:0.25] set];
        } else {
            [[[NSColor whiteColor] colorWithAlphaComponent:0.25] set];
        }
        NSRectFillUsingOperation(NSMakeRect(dirtyRect.origin.x, 0, dirtyRect.size.width, 1), NSCompositingOperationSourceOver);
    }

    [super drawRect:insaneRect];
}

- (void)setDelegate:(id<SessionTitleViewDelegate>)delegate {
    delegate_ = delegate;
    [self updateBackgroundColor];
}

- (void)updateBackgroundColor {
    if (@available(macOS 10.16, *)) {
        return;
    }
    label_.backgroundColor = [self.delegate sessionTitleViewBackgroundColor];
    label_.drawsBackground = YES;
    [self setNeedsDisplay:YES];
}

- (void)setTitle:(NSString *)title {
    if ([title isEqualToString:title_]) {
        return;
    }
    title_ = [title copy];
    [self updateTitle];
    [self setNeedsDisplay:YES];
}

- (NSString *)titleString {
    if (_ordinal == 0) {
        return title_;
    }
    NSString *prefix = @"";
    switch ([iTermPreferences intForKey:kPreferenceKeySwitchPaneModifier]) {
        case kPreferenceModifierTagNone:
            return title_;
            break;

        case kPreferencesModifierTagEitherCommand:
            prefix = [NSString stringForModifiersWithMask:NSEventModifierFlagCommand];
            break;

        case kPreferencesModifierTagEitherOption:
            prefix = [NSString stringForModifiersWithMask:NSEventModifierFlagOption];
            break;

        case kPreferencesModifierTagCommandAndOption:
            prefix = [NSString stringForModifiersWithMask:(NSEventModifierFlagCommand | NSEventModifierFlagOption)];
            break;

        case kPreferencesModifierTagLegacyRightControl:
            prefix = [NSString stringForModifiersWithMask:NSEventModifierFlagControl];
            break;
    }
    return [NSString stringWithFormat:@"%@%@   %@", prefix, @(_ordinal), title_];
}

- (void)updateTitle {
    NSString *titleString = [self titleString];
    if (_puaFontProvider) {
        NSFont *font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
        NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
        paragraphStyle.lineBreakMode = NSLineBreakByTruncatingTail;
        NSAttributedString *plain = [[NSAttributedString alloc] initWithString:titleString
                                                                    attributes:@{NSFontAttributeName: font,
                                                                                 NSParagraphStyleAttributeName: paragraphStyle}];
        NSAttributedString *withPUAFonts = PSMApplyPUAFonts(plain,
                                                             _puaFontProvider,
                                                             [NSFont smallSystemFontSize]);
        [label_ setAttributedStringValue:withPUAFonts];
    } else {
        [label_ setStringValue:titleString];
    }
    [self setNeedsDisplay:YES];
}

- (void)invalidateTitleFont {
    [self updateTitle];
}

- (void)setDimmingAmount:(double)value
{
    dimmingAmount_ = value;
    [self updateTextColor];
    [_statusBarViewController.view setNeedsDisplay:YES];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateTextColor];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self updateTextColor];
}

- (void)updateTextColor {
    NSString *customText = [iTermAdvancedSettingsModel paneTitleBarTextColor];
    if ([customText hasPrefix:@"#"]) {
        NSColor *custom = [NSColor colorFromHexString:customText];
        if (custom) {
            label_.textColor = custom;
            menuButton_.contentTintColor = custom;
            [self setNeedsDisplay:YES];
            return;
        }
    }
    CGFloat whiteLevel = 0;
    iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    if (self.window.ptyWindow.it_terminalWindowUseMinimalStyle) {
        label_.textColor = [self.window.ptyWindow it_terminalWindowDecorationTextColorForBackgroundColor:[delegate_ sessionTitleViewBackgroundColor]];
        menuButton_.contentTintColor = [NSColor secondaryLabelColor];
        [self setNeedsDisplay:YES];
        return;
    }
    switch ([self.effectiveAppearance it_tabStyle:preferredStyle]) {
        case TAB_STYLE_AUTOMATIC:
        case TAB_STYLE_COMPACT:
        case TAB_STYLE_MINIMAL:
            assert(NO);
            
        case TAB_STYLE_LIGHT:
            if (dimmingAmount_ > 0) {
                // Not selected
                whiteLevel = 0.3;
            } else {
                // selected
                whiteLevel = 0.2;
            }
            break;

        case TAB_STYLE_LIGHT_HIGH_CONTRAST:
            whiteLevel = 0;
            break;

        case TAB_STYLE_DARK:
            if (dimmingAmount_ > 0) {
                // Not selected
                whiteLevel = 0.6;
            } else {
                // selected
                whiteLevel = 0.8;
            }
            break;

        case TAB_STYLE_DARK_HIGH_CONTRAST:
            whiteLevel = 1;
            break;
    }
    [label_ setTextColor:[NSColor colorWithCalibratedWhite:whiteLevel alpha:1]];
    menuButton_.contentTintColor = [NSColor secondaryLabelColor];
    [self setNeedsDisplay:YES];
}

#pragma mark - Hover reveal

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    [self setControlsRevealed:YES];
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    [self setControlsRevealed:NO];
}

- (void)setControlsRevealed:(BOOL)revealed {
    if (_controlsRevealed == revealed) {
        return;
    }
    _controlsRevealed = revealed;
    const CGFloat alpha = revealed ? 1 : 0;
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) {
        closeButton_.alphaValue = alpha;
        menuButton_.alphaValue = alpha;
        return;
    }
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = revealed ? 0.12 : 0.18;
        self->closeButton_.animator.alphaValue = alpha;
        self->menuButton_.animator.alphaValue = alpha;
    }];
}

- (void)mouseDragged:(NSEvent *)theEvent {
    if ([iTermAdvancedSettingsModel requireOptionToDragSplitPaneTitleBar]) {
        if ((NSApp.currentEvent.modifierFlags & NSEventModifierFlagOption) == 0) {
            return;
        }
    }
    [delegate_ beginDrag];
}

- (void)mouseUp:(NSEvent *)theEvent {
    if (theEvent.clickCount == 2) {
        [self.delegate doubleClickOnTitleView];
    } else {
        if (self.window.firstResponder == self) {
            [self.delegate sessionTitleViewBecomeFirstResponder];
        }
        [super mouseUp:theEvent];
    }
}

- (void)setOrdinal:(int)ordinal {
    _ordinal = ordinal;
    [self updateTitle];
}

- (void)modifierShortcutDidChange:(NSNotification *)notification {
    [self updateTitle];
}

- (void)advancedSettingsDidChange:(NSNotification *)notification {
    [self updateTextColor];
    [self setNeedsDisplay:YES];
}

@end
