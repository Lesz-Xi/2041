//
//  iTermWorkspaceMainHeaderView.m
//  iTerm2
//

#import "iTermWorkspaceMainHeaderView.h"

#import <QuartzCore/QuartzCore.h>

// Measured from Conductor: a 48 x 22pt sunken split button (two 24pt
// segments) a few points in from the trailing edge.
static const CGFloat kSegmentWidth = 24;
static const CGFloat kSplitHeight = 22;
static const CGFloat kTrailingMargin = 8;
static const CGFloat kAccessorySpacing = 6;

#pragma mark - "Open in" menu

// A thin dropdown in the window's own material rather than a system menu: the
// theme's raised surface, a hairline edge, 26pt rows with real app icons, and
// one ink dot marking the app that ⌘-click and the button use.
static const CGFloat kMenuInset = 4;
static const CGFloat kMenuRowHeight = 26;
static const CGFloat kMenuRowRadius = 5;
static const CGFloat kMenuContentInset = 8;
static const CGFloat kMenuIconSize = 14;
static const CGFloat kMenuIconGap = 7;
static const CGFloat kMenuDotSize = 4;
static const CGFloat kMenuDotGap = 16;
static const CGFloat kMenuDividerSpace = 9;
static const CGFloat kMenuCornerRadius = 8;
static const CGFloat kMenuMinimumWidth = 160;
static const CGFloat kMenuGap = 4;

// An app to open with, or (target == nil) the Copy Path action.
@interface iTermWorkspaceOpenMenuItem : NSObject
@property(nonatomic, copy, nullable) iTermWorkspaceOpenTarget target;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, strong) NSImage *icon;
@property(nonatomic) BOOL enabled;
@property(nonatomic) BOOL current;
@end

@implementation iTermWorkspaceOpenMenuItem
@end

@class iTermWorkspaceOpenMenuView;

@protocol iTermWorkspaceOpenMenuViewDelegate<NSObject>
- (void)openMenuView:(iTermWorkspaceOpenMenuView *)view didChooseItem:(iTermWorkspaceOpenMenuItem *)item;
@end

@interface iTermWorkspaceOpenMenuAccessibilityItem : NSAccessibilityElement
@property(nonatomic, weak) iTermWorkspaceOpenMenuView *menuView;
@property(nonatomic) NSInteger index;
@end

@interface iTermWorkspaceOpenMenuView : NSView
@property(nonatomic, weak, nullable) id<iTermWorkspaceOpenMenuViewDelegate> delegate;
@property(nonatomic, copy) NSArray<iTermWorkspaceOpenMenuItem *> *items;
@property(nonatomic, strong) NSColor *surfaceColor;
@property(nonatomic, strong) NSColor *inkColor;
@property(nonatomic, strong) NSColor *secondaryInkColor;
@property(nonatomic) BOOL dark;
@property(nonatomic) NSInteger highlightedIndex;
- (NSSize)fittingMenuSize;
- (NSRect)rectForRowAtIndex:(NSInteger)index;
- (void)moveHighlightBy:(NSInteger)delta;
- (void)chooseItemAtIndex:(NSInteger)index;
@end

@implementation iTermWorkspaceOpenMenuAccessibilityItem

- (NSRect)accessibilityFrameInParentSpace {
    return [self.menuView rectForRowAtIndex:self.index];
}

- (BOOL)accessibilityPerformPress {
    [self.menuView chooseItemAtIndex:self.index];
    return YES;
}

@end

@implementation iTermWorkspaceOpenMenuView {
    NSTrackingArea *_trackingArea;
    NSArray<iTermWorkspaceOpenMenuAccessibilityItem *> *_accessibilityItems;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _highlightedIndex = -1;
        self.wantsLayer = YES;
        if (@available(macOS 14, *)) {
            self.clipsToBounds = YES;
        }
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (NSInteger)dividerIndex {
    // Copy Path sits apart from the apps.
    NSInteger index = 0;
    for (iTermWorkspaceOpenMenuItem *item in self.items) {
        if (!item.target) {
            return index;
        }
        index++;
    }
    return NSNotFound;
}

- (NSRect)rectForRowAtIndex:(NSInteger)index {
    CGFloat y = kMenuInset + index * kMenuRowHeight;
    if (index >= [self dividerIndex]) {
        y += kMenuDividerSpace;
    }
    return NSMakeRect(kMenuInset, y, NSWidth(self.bounds) - 2 * kMenuInset, kMenuRowHeight);
}

- (NSDictionary *)titleAttributesWithColor:(NSColor *)color {
    return @{ NSFontAttributeName: [NSFont systemFontOfSize:12],
              NSForegroundColorAttributeName: color };
}

- (NSSize)fittingMenuSize {
    CGFloat titleWidth = 0;
    for (iTermWorkspaceOpenMenuItem *item in self.items) {
        titleWidth = MAX(titleWidth, [item.title sizeWithAttributes:[self titleAttributesWithColor:self.inkColor]].width);
    }
    const CGFloat width = 2 * kMenuInset + 2 * kMenuContentInset + kMenuIconSize + kMenuIconGap + titleWidth + kMenuDotGap + kMenuDotSize;
    CGFloat height = 2 * kMenuInset + self.items.count * kMenuRowHeight;
    if ([self dividerIndex] != NSNotFound) {
        height += kMenuDividerSpace;
    }
    return NSMakeSize(ceil(MAX(kMenuMinimumWidth, width)), height);
}

// The surface and its hairline edge live on the layer, so the rounded corners
// clip the row highlights too.
- (void)applyLayerStyle {
    CALayer *layer = self.layer;
    layer.cornerRadius = kMenuCornerRadius;
    layer.masksToBounds = YES;
    layer.backgroundColor = self.surfaceColor.CGColor;
    layer.borderColor = (self.dark ? [NSColor colorWithWhite:1 alpha:0.09] : [NSColor colorWithWhite:0 alpha:0.10]).CGColor;
    layer.borderWidth = 1.0 / MAX(1, self.window.backingScaleFactor);
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self applyLayerStyle];
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    [self applyLayerStyle];
}

- (void)drawRect:(NSRect)dirtyRect {
    const CGFloat pixel = 1.0 / MAX(1, self.window.backingScaleFactor);
    NSColor *highlight = self.dark ? [NSColor colorWithWhite:1 alpha:0.06] : [NSColor colorWithWhite:0 alpha:0.05];
    const NSInteger dividerIndex = [self dividerIndex];
    if (dividerIndex != NSNotFound) {
        const NSRect row = [self rectForRowAtIndex:dividerIndex];
        [(self.dark ? [NSColor colorWithWhite:1 alpha:0.08] : [NSColor colorWithWhite:0 alpha:0.08]) set];
        NSRectFillUsingOperation(NSMakeRect(NSMinX(row) + kMenuContentInset,
                                            NSMinY(row) - floor(kMenuDividerSpace / 2),
                                            NSWidth(row) - 2 * kMenuContentInset,
                                            pixel),
                                 NSCompositingOperationSourceOver);
    }
    [self.items enumerateObjectsUsingBlock:^(iTermWorkspaceOpenMenuItem *item, NSUInteger index, BOOL *stop) {
        const NSRect row = [self rectForRowAtIndex:index];
        if (!NSIntersectsRect(row, dirtyRect)) {
            return;
        }
        const BOOL highlighted = ((NSInteger)index == self.highlightedIndex) && item.enabled;
        if (highlighted) {
            [highlight setFill];
            [[NSBezierPath bezierPathWithRoundedRect:row xRadius:kMenuRowRadius yRadius:kMenuRowRadius] fill];
        }
        const CGFloat fraction = item.enabled ? 1 : 0.35;
        // The action reads quieter than the choices until it is pointed at.
        NSColor *ink = (item.target || highlighted) ? self.inkColor : self.secondaryInkColor;
        const NSRect iconRect = NSMakeRect(NSMinX(row) + kMenuContentInset,
                                           NSMidY(row) - kMenuIconSize / 2,
                                           kMenuIconSize,
                                           kMenuIconSize);
        if (item.target) {
            [item.icon drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:fraction respectFlipped:YES hints:nil];
        } else {
            NSImageSymbolConfiguration *config = [[NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightLight]
                                                  configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithHierarchicalColor:ink]];
            NSImage *symbol = [item.icon imageWithSymbolConfiguration:config];
            const NSSize size = symbol.size;
            [symbol drawInRect:NSMakeRect(NSMidX(iconRect) - size.width / 2, NSMidY(iconRect) - size.height / 2, size.width, size.height)
                      fromRect:NSZeroRect
                     operation:NSCompositingOperationSourceOver
                      fraction:fraction
                respectFlipped:YES
                         hints:nil];
        }
        NSDictionary *attributes = [self titleAttributesWithColor:[ink colorWithAlphaComponent:ink.alphaComponent * fraction]];
        const NSSize titleSize = [item.title sizeWithAttributes:attributes];
        [item.title drawAtPoint:NSMakePoint(NSMaxX(iconRect) + kMenuIconGap, round(NSMidY(row) - titleSize.height / 2))
                 withAttributes:attributes];
        if (item.current) {
            [self.inkColor setFill];
            [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMaxX(row) - kMenuContentInset - kMenuDotSize,
                                                               NSMidY(row) - kMenuDotSize / 2,
                                                               kMenuDotSize,
                                                               kMenuDotSize)] fill];
        }
    }];
}

#pragma mark Pointer

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                 options:(NSTrackingMouseMoved |
                                                          NSTrackingMouseEnteredAndExited |
                                                          NSTrackingActiveAlways |
                                                          NSTrackingInVisibleRect)
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (NSInteger)indexAtPoint:(NSPoint)point {
    for (NSInteger index = 0; index < (NSInteger)self.items.count; index++) {
        if (NSPointInRect(point, [self rectForRowAtIndex:index])) {
            return self.items[index].enabled ? index : -1;
        }
    }
    return -1;
}

- (void)setHighlightedIndex:(NSInteger)highlightedIndex {
    if (_highlightedIndex == highlightedIndex) {
        return;
    }
    _highlightedIndex = highlightedIndex;
    [self setNeedsDisplay:YES];
}

- (void)mouseMoved:(NSEvent *)event {
    self.highlightedIndex = [self indexAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
}

- (void)mouseEntered:(NSEvent *)event {
    [self mouseMoved:event];
}

- (void)mouseExited:(NSEvent *)event {
    self.highlightedIndex = -1;
}

- (void)mouseDown:(NSEvent *)event {
    [self mouseMoved:event];
}

- (void)mouseUp:(NSEvent *)event {
    const NSInteger index = [self indexAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if (index >= 0) {
        [self chooseItemAtIndex:index];
    }
}

#pragma mark Keyboard (driven by the header's event monitor)

- (void)moveHighlightBy:(NSInteger)delta {
    const NSInteger count = self.items.count;
    NSInteger index = self.highlightedIndex;
    if (index < 0) {
        index = delta > 0 ? -1 : count;
    }
    for (NSInteger next = index + delta; next >= 0 && next < count; next += delta) {
        if (self.items[next].enabled) {
            self.highlightedIndex = next;
            return;
        }
    }
}

- (void)chooseItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.items.count || !self.items[index].enabled) {
        return;
    }
    [self.delegate openMenuView:self didChooseItem:self.items[index]];
}

#pragma mark Accessibility

- (BOOL)isAccessibilityElement {
    return YES;
}

- (NSAccessibilityRole)accessibilityRole {
    return NSAccessibilityMenuRole;
}

- (NSString *)accessibilityLabel {
    return @"Open in";
}

- (NSArray *)accessibilityChildren {
    if (_accessibilityItems.count != self.items.count) {
        NSMutableArray<iTermWorkspaceOpenMenuAccessibilityItem *> *elements = [NSMutableArray array];
        [self.items enumerateObjectsUsingBlock:^(iTermWorkspaceOpenMenuItem *item, NSUInteger index, BOOL *stop) {
            iTermWorkspaceOpenMenuAccessibilityItem *element = [[iTermWorkspaceOpenMenuAccessibilityItem alloc] init];
            element.menuView = self;
            element.index = index;
            element.accessibilityParent = self;
            element.accessibilityRole = NSAccessibilityMenuItemRole;
            element.accessibilityLabel = item.title;
            element.accessibilityEnabled = item.enabled;
            element.accessibilitySelected = item.current;
            [elements addObject:element];
        }];
        _accessibilityItems = elements;
    }
    return _accessibilityItems;
}

@end

// Borderless and never key: the terminal keeps focus while the menu is up,
// and the header's event monitor drives the keyboard.
@interface iTermWorkspaceOpenMenuPanel : NSPanel
@end

@implementation iTermWorkspaceOpenMenuPanel

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

@end

@interface iTermWorkspaceMainHeaderView ()<iTermWorkspaceOpenMenuViewDelegate>
@end

@implementation iTermWorkspaceMainHeaderView {
    NSButton *_openButton;
    NSButton *_menuButton;
    iTermWorkspaceOpenMenuPanel *_menuPanel;
    iTermWorkspaceOpenMenuView *_menuView;
    id _menuEventMonitor;
    NSArray<id> *_menuObservers;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        // Everything this view draws belongs inside the strip.
        if (@available(macOS 14, *)) {
            self.clipsToBounds = YES;
        }
        _openButton = [self segmentButtonWithAction:@selector(openInCurrentTarget:)];
        _menuButton = [self segmentButtonWithAction:@selector(showTargetMenu:)];
        _menuButton.toolTip = @"Choose where to open";
        _menuButton.accessibilityLabel = @"Choose where to open";
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(openTargetDidChange:)
                                                   name:iTermWorkspaceOpenTargetDidChangeNotification
                                                 object:nil];
        [self refresh];
    }
    return self;
}

- (void)dealloc {
    [self closeTargetMenu];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) {
        [self closeTargetMenu];
    }
}

- (void)viewDidHide {
    [super viewDidHide];
    [self closeTargetMenu];
}

- (NSButton *)segmentButtonWithAction:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.title = @"";
    button.imagePosition = NSImageOnly;
    button.imageScaling = NSImageScaleProportionallyDown;
    button.refusesFirstResponder = YES;
    button.target = self;
    button.action = action;
    [[button cell] setHighlightsBy:NSContentsCellMask];
    [self addSubview:button];
    return button;
}

- (BOOL)isFlipped {
    return NO;
}

- (void)setTrailingAccessoryView:(NSView *)trailingAccessoryView {
    if (_trailingAccessoryView == trailingAccessoryView) {
        return;
    }
    if (_trailingAccessoryView.superview == self) {
        [_trailingAccessoryView removeFromSuperview];
    }
    _trailingAccessoryView = trailingAccessoryView;
    if (trailingAccessoryView) {
        [self addSubview:trailingAccessoryView];
    }
    [self layoutContents];
}

- (void)openTargetDidChange:(NSNotification *)notification {
    [self refresh];
}

#pragma mark - Appearance

- (BOOL)isDark {
    return [self.delegate workspaceMainHeaderIsDark];
}

- (NSColor *)inkColor {
    return self.isDark ? [NSColor colorWithSRGBRed:0.84 green:0.83 blue:0.81 alpha:1]
                       : [NSColor colorWithWhite:0 alpha:0.62];
}

- (void)refresh {
    const iTermWorkspaceOpenTarget target = iTermWorkspaceOpenTargetCurrent();
    NSString *title = iTermWorkspaceOpenTargetTitle(target);
    _openButton.image = iTermWorkspaceOpenTargetIcon(target);
    _openButton.toolTip = [NSString stringWithFormat:@"Open in %@", title];
    _openButton.accessibilityLabel = [NSString stringWithFormat:@"Open in %@", title];

    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:10
                                                                                        weight:NSFontWeightSemibold];
    NSImage *chevron = [[NSImage imageWithSystemSymbolName:@"chevron.down"
                                  accessibilityDescription:@"Choose where to open"] imageWithSymbolConfiguration:config];
    _menuButton.image = chevron;
    _menuButton.contentTintColor = [self inkColor];
    [self layoutContents];
    [self setNeedsDisplay:YES];
}

#pragma mark - Layout

- (NSRect)splitButtonFrame {
    CGFloat trailing = NSWidth(self.bounds) - kTrailingMargin;
    if (_trailingAccessoryView && !_trailingAccessoryView.isHidden) {
        trailing = NSMinX(_trailingAccessoryView.frame) - kAccessorySpacing;
    }
    return NSMakeRect(floor(trailing - 2 * kSegmentWidth),
                      floor((NSHeight(self.bounds) - kSplitHeight) / 2),
                      2 * kSegmentWidth,
                      kSplitHeight);
}

- (void)layoutContents {
    if (_trailingAccessoryView && !_trailingAccessoryView.isHidden) {
        const NSSize size = _trailingAccessoryView.frame.size;
        _trailingAccessoryView.frame = NSMakeRect(floor(NSWidth(self.bounds) - kTrailingMargin - size.width),
                                                  floor((NSHeight(self.bounds) - size.height) / 2),
                                                  size.width,
                                                  size.height);
    }
    const NSRect split = [self splitButtonFrame];
    _openButton.frame = NSMakeRect(NSMinX(split), NSMinY(split), kSegmentWidth, NSHeight(split));
    _menuButton.frame = NSMakeRect(NSMinX(split) + kSegmentWidth, NSMinY(split), kSegmentWidth, NSHeight(split));
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutContents];
}

- (void)layout {
    [super layout];
    [self layoutContents];
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect {
    NSColor *background = [self.delegate workspaceMainHeaderBackgroundColor];
    if (background) {
        [background set];
        // Never fill the raw dirty rect: views no longer clip to their bounds
        // by default, and AppKit can hand this view a dirty rect larger than
        // the strip. Filling it painted the whole window over the terminal
        // and the sidebar.
        NSRectFill(NSIntersectionRect(dirtyRect, self.bounds));
    }
    const BOOL dark = self.isDark;
    const CGFloat pixel = 1.0 / MAX(1, self.window.backingScaleFactor);

    // The hairline that closes the strip off from the terminal below.
    [[self.delegate workspaceMainHeaderHairlineColor] set];
    NSRectFillUsingOperation(NSMakeRect(0, 0, NSWidth(self.bounds), pixel), NSCompositingOperationSourceOver);

    // The split button reads as a sunken plate: darker fill, faint edge and a
    // divider between its two halves.
    const NSRect split = NSInsetRect([self splitButtonFrame], pixel / 2, pixel / 2);
    NSBezierPath *plate = [NSBezierPath bezierPathWithRoundedRect:split xRadius:6 yRadius:6];
    [(dark ? [NSColor colorWithWhite:0 alpha:0.14] : [NSColor colorWithWhite:0 alpha:0.04]) setFill];
    [plate fill];
    NSColor *edge = dark ? [NSColor colorWithWhite:1 alpha:0.12] : [NSColor colorWithWhite:0 alpha:0.12];
    [edge setStroke];
    plate.lineWidth = pixel;
    [plate stroke];
    [edge set];
    NSRectFillUsingOperation(NSMakeRect(NSMinX(split) + kSegmentWidth, NSMinY(split) + 4, pixel, NSHeight(split) - 8),
                             NSCompositingOperationSourceOver);
}

#pragma mark - Actions

- (nullable NSString *)currentDirectory {
    NSString *directory = [self.host workspaceOpenTargetCurrentDirectory];
    return directory.length ? directory : nil;
}

- (void)openInCurrentTarget:(id)sender {
    NSString *directory = [self currentDirectory];
    if (!directory || !iTermWorkspaceOpenTargetOpenPath(iTermWorkspaceOpenTargetCurrent(), directory, self.host)) {
        NSBeep();
    }
}

- (void)showTargetMenu:(id)sender {
    if (_menuPanel) {
        [self closeTargetMenu];
        return;
    }
    if (!self.window) {
        return;
    }
    const iTermWorkspaceOpenTarget current = iTermWorkspaceOpenTargetCurrent();
    NSMutableArray<iTermWorkspaceOpenMenuItem *> *items = [NSMutableArray array];
    for (iTermWorkspaceOpenTarget target in iTermWorkspaceOpenTargetAll()) {
        iTermWorkspaceOpenMenuItem *item = [[iTermWorkspaceOpenMenuItem alloc] init];
        item.target = target;
        item.title = iTermWorkspaceOpenTargetTitle(target);
        item.icon = iTermWorkspaceOpenTargetIcon(target);
        item.enabled = iTermWorkspaceOpenTargetIsAvailable(target);
        item.current = [target isEqualToString:current];
        [items addObject:item];
    }
    iTermWorkspaceOpenMenuItem *copyPath = [[iTermWorkspaceOpenMenuItem alloc] init];
    copyPath.title = @"Copy Path";
    copyPath.icon = [NSImage imageWithSystemSymbolName:@"doc.on.doc" accessibilityDescription:@"Copy Path"];
    copyPath.enabled = [self currentDirectory] != nil;
    [items addObject:copyPath];

    _menuView = [[iTermWorkspaceOpenMenuView alloc] initWithFrame:NSZeroRect];
    _menuView.delegate = self;
    _menuView.items = items;
    _menuView.dark = self.isDark;
    _menuView.inkColor = [self.delegate workspaceMainHeaderMenuInkColor];
    _menuView.secondaryInkColor = [self.delegate workspaceMainHeaderMenuSecondaryInkColor];
    _menuView.surfaceColor = [self.delegate workspaceMainHeaderMenuSurfaceColor];
    // Open on the app in use, so Return alone confirms it.
    _menuView.highlightedIndex = [items indexOfObjectPassingTest:^BOOL(iTermWorkspaceOpenMenuItem *item, NSUInteger index, BOOL *stop) {
        return item.current && item.enabled;
    }];
    if (_menuView.highlightedIndex == (NSInteger)NSNotFound) {
        _menuView.highlightedIndex = -1;
    }
    const NSSize size = [_menuView fittingMenuSize];
    _menuView.frame = NSMakeRect(0, 0, size.width, size.height);

    _menuPanel = [[iTermWorkspaceOpenMenuPanel alloc] initWithContentRect:[self menuPanelFrameForSize:size]
                                                                styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                                  backing:NSBackingStoreBuffered
                                                                    defer:YES];
    _menuPanel.opaque = NO;
    _menuPanel.backgroundColor = NSColor.clearColor;
    _menuPanel.hasShadow = YES;
    _menuPanel.releasedWhenClosed = NO;
    _menuPanel.appearance = self.effectiveAppearance;
    _menuPanel.contentView = _menuView;

    const BOOL animate = !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    _menuPanel.alphaValue = animate ? 0 : 1;
    [self.window addChildWindow:_menuPanel ordered:NSWindowAbove];
    // The shadow follows the rounded surface once it has drawn.
    [_menuPanel displayIfNeeded];
    [_menuPanel invalidateShadow];
    if (animate) {
        iTermWorkspaceOpenMenuPanel *panel = _menuPanel;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.12;
            context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            panel.animator.alphaValue = 1;
        }];
    }
    [self installTargetMenuMonitors];
    NSAccessibilityPostNotification(_menuView, NSAccessibilityCreatedNotification);
}

// Hangs just under the split button, its trailing edge on the button's, kept
// on screen.
- (NSRect)menuPanelFrameForSize:(NSSize)size {
    const NSRect split = [self.window convertRectToScreen:[self convertRect:[self splitButtonFrame] toView:nil]];
    NSRect frame = NSMakeRect(NSMaxX(split) - size.width, NSMinY(split) - kMenuGap - size.height, size.width, size.height);
    const NSRect visible = self.window.screen.visibleFrame;
    if (!NSIsEmptyRect(visible)) {
        frame.origin.x = MAX(NSMinX(visible) + kMenuGap, MIN(NSMinX(frame), NSMaxX(visible) - size.width - kMenuGap));
        frame.origin.y = MAX(NSMinY(visible) + kMenuGap, NSMinY(frame));
    }
    return frame;
}

- (void)installTargetMenuMonitors {
    __weak __typeof(self) weakSelf = self;
    const NSEventMask mask = (NSEventMaskKeyDown |
                              NSEventMaskLeftMouseDown |
                              NSEventMaskRightMouseDown |
                              NSEventMaskOtherMouseDown);
    _menuEventMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *event) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        return strongSelf ? [strongSelf handleTargetMenuEvent:event] : event;
    }];
    void (^close)(NSNotification *) = ^(NSNotification *notification) {
        [weakSelf closeTargetMenu];
    };
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    _menuObservers = @[
        [center addObserverForName:NSWindowDidResignKeyNotification object:self.window queue:nil usingBlock:close],
        [center addObserverForName:NSWindowWillCloseNotification object:self.window queue:nil usingBlock:close],
        [center addObserverForName:NSApplicationDidResignActiveNotification object:nil queue:nil usingBlock:close],
    ];
}

// While the menu is up: arrows move, Return or Space chooses, Escape closes.
// A click anywhere else closes it and is consumed, as a system menu would.
- (nullable NSEvent *)handleTargetMenuEvent:(NSEvent *)event {
    if (!_menuPanel) {
        return event;
    }
    if (event.type == NSEventTypeKeyDown) {
        switch (event.keyCode) {
            case 125:  // Down
                [_menuView moveHighlightBy:1];
                return nil;
            case 126:  // Up
                [_menuView moveHighlightBy:-1];
                return nil;
            case 36:  // Return
            case 76:  // Enter
            case 49:  // Space
                [_menuView chooseItemAtIndex:_menuView.highlightedIndex];
                return nil;
            case 53:  // Escape
                [self closeTargetMenu];
                return nil;
            default:
                [self closeTargetMenu];
                return event;
        }
    }
    if (event.window == _menuPanel) {
        return event;
    }
    [self closeTargetMenu];
    return nil;
}

- (void)closeTargetMenu {
    if (_menuEventMonitor) {
        [NSEvent removeMonitor:_menuEventMonitor];
        _menuEventMonitor = nil;
    }
    for (id observer in _menuObservers) {
        [NSNotificationCenter.defaultCenter removeObserver:observer];
    }
    _menuObservers = nil;
    if (_menuPanel) {
        [_menuPanel.parentWindow removeChildWindow:_menuPanel];
        [_menuPanel orderOut:nil];
        _menuPanel = nil;
    }
    _menuView.delegate = nil;
    _menuView = nil;
}

- (void)openMenuView:(iTermWorkspaceOpenMenuView *)view didChooseItem:(iTermWorkspaceOpenMenuItem *)item {
    [self closeTargetMenu];
    if (item.target) {
        [self chooseTarget:item.target];
    } else {
        [self copyCurrentDirectory:nil];
    }
}

// Choosing an app only selects it, for this button and for ⌘-click. Nothing
// opens until the button is clicked or a path is ⌘-clicked, so picking an app
// never launches or re-activates it.
- (void)chooseTarget:(iTermWorkspaceOpenTarget)target {
    if (!iTermWorkspaceOpenTargetIsKnown(target)) {
        return;
    }
    iTermWorkspaceOpenTargetSetCurrent(target);
}

- (void)copyCurrentDirectory:(id)sender {
    NSString *directory = [self currentDirectory];
    if (!directory) {
        return;
    }
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:directory forType:NSPasteboardTypeString];
}

@end
