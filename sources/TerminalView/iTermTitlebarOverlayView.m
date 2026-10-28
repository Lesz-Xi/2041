//
//  iTermTitlebarOverlayView.m
//  iTerm2SharedARC
//

#import "iTermTitlebarOverlayView.h"

#import "NSView+iTerm.h"
#import "NSWindow+iTerm.h"

@implementation iTermTitlebarOverlayView {
    NSTrackingArea *_trackingArea;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        // Alpha-hidden, never `hidden`: hidden views stop receiving tracking
        // callbacks, and the tracking area is the only thing awake at rest.
        self.alphaValue = 0;
        self.wantsLayer = YES;
    }
    return self;
}

- (BOOL)isFlipped {
    return NO;
}

- (NSEdgeInsets)contentInsets {
    if ([self.delegate respondsToSelector:@selector(titlebarOverlayContentInsets)]) {
        return [self.delegate titlebarOverlayContentInsets];
    }
    return NSEdgeInsetsZero;
}

- (NSRect)contentFillRect {
    const NSEdgeInsets insets = [self contentInsets];
    NSRect fill = self.bounds;
    fill.origin.x += insets.left;
    fill.size.width -= insets.left + insets.right;
    if ([self.delegate respondsToSelector:@selector(titlebarOverlayCornerWidth)]) {
        const CGFloat cornerWidth = [self.delegate titlebarOverlayCornerWidth];
        if (cornerWidth > 0) {
            fill.size.width = MIN(fill.size.width, cornerWidth);
        }
    }
    return fill;
}

- (BOOL)pointIsInContentStrip:(NSPoint)point {
    return NSPointInRect(point, [self contentFillRect]);
}

- (void)drawRect:(NSRect)dirtyRect {
    // drawRect (vs. a cached layer color) so the fill re-resolves under the
    // current effective appearance on theme flips. Paint only the terminal
    // band so light Files / sidebar chrome is never covered.
    (void)dirtyRect;
    NSColor *color = [self.delegate titlebarOverlayBackgroundColor];
    if (!color) {
        return;
    }
    const NSRect fill = [self contentFillRect];
    if (fill.size.width <= 0 || fill.size.height <= 0) {
        return;
    }
    [color set];
    NSRectFill(fill);
}

- (void)updateBackgroundColor {
    [self setNeedsDisplay:YES];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateBackgroundColor];
}

#pragma mark - Reveal / conceal

- (void)revealAnimated {
    if (_revealed) {
        return;
    }
    _revealed = YES;
    [self setNeedsDisplay:YES];
    [NSView animateWithDuration:0.25
                     animations:^{
                         self.animator.alphaValue = 1;
                     }
                     completion:nil];
}

- (void)setAlwaysRevealed:(BOOL)alwaysRevealed {
    if (_alwaysRevealed == alwaysRevealed) {
        return;
    }
    if (!alwaysRevealed) {
        [self concealImmediately];
        return;
    }
    _alwaysRevealed = YES;
    _revealed = YES;
    self.alphaValue = 1;
    [self setNeedsDisplay:YES];
}

- (void)concealAnimated {
    if (!_revealed || _alwaysRevealed) {
        return;
    }
    _revealed = NO;
    [NSView animateWithDuration:0.25
                     animations:^{
                         self.animator.alphaValue = 0;
                     }
                     completion:nil];
}

- (void)concealImmediately {
    _alwaysRevealed = NO;
    _revealed = NO;
    self.alphaValue = 0;
}

#pragma mark - Tracking

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea != nil) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                 options:(NSTrackingMouseEnteredAndExited |
                                                          NSTrackingMouseMoved |
                                                          NSTrackingActiveAlways |
                                                          NSTrackingCursorUpdate)
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)cursorUpdate:(NSEvent *)event {
    if (_revealed) {
        [[NSCursor arrowCursor] set];
    }
}

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    [self updateRevealForEvent:event];
}

- (void)mouseMoved:(NSEvent *)event {
    [super mouseMoved:event];
    [self updateRevealForEvent:event];
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    if ([NSEvent pressedMouseButtons]) {
        // Mid-drag (window move started from the strip); the drag ends with
        // the cursor either inside (no exit) or a real exit follows on the
        // next move without buttons. Don't yank the chrome away under it.
        return;
    }
    [self concealAnimated];
}

- (void)updateRevealForEvent:(NSEvent *)event {
    if (_alwaysRevealed || [NSEvent pressedMouseButtons]) {
        return;
    }
    const NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (![self pointIsInContentStrip:point]) {
        [self concealAnimated];
        return;
    }
    if (![self.delegate titlebarOverlayShouldReveal]) {
        return;
    }
    [self revealAnimated];
}

#pragma mark - Interaction

- (BOOL)mouseDownCanMoveWindow {
    return NO;
}

- (NSRect)_opaqueRectForWindowMoveWhenInTitlebar {
    return self.bounds;
}

- (NSView *)hitTest:(NSPoint)point {
    if (!_revealed) {
        // Click-through at rest: the terminal/sidebar under the strip owns
        // clicks. The tracking area still fires (tracking is geometric and
        // independent of hitTest).
        return nil;
    }
    // Outside the painted zone the strip stays click-through even while
    // revealed, so it never sits on top of a pane's own title bar controls.
    if (![self pointIsInContentStrip:[self convertPoint:point fromView:self.superview]]) {
        return nil;
    }
    NSView *view = [super hitTest:point];
    // The title/window-number labels are inert text; treat them as strip
    // background so the window can be dragged from anywhere that isn't a
    // control (matches native titlebar feel).
    if ([view isKindOfClass:[NSTextField class]]) {
        return self;
    }
    return view;
}

- (void)mouseDown:(NSEvent *)event {
    // hitTest already routed stoplight-button clicks to the buttons; a
    // mouseDown that reaches us is on the strip background (or a label).
    if ([self.delegate titlebarOverlayCanDragWindow]) {
        [self.window performWindowDragWithEvent:event];
        return;
    }
    [super mouseDown:event];
}

- (void)mouseUp:(NSEvent *)event {
    if (event.clickCount == 2) {
        [self.window it_titleBarDoubleClick];
        return;
    }
    [super mouseUp:event];
}

@end
