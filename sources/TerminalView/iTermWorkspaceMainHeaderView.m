//
//  iTermWorkspaceMainHeaderView.m
//  iTerm2
//

#import "iTermWorkspaceMainHeaderView.h"

#import "iTermWorkspaceRepoStatus.h"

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

// One row: an app to open with (target set, drawn with its app icon) or an
// action (a symbol icon and a handler).
@interface iTermWorkspaceOpenMenuItem : NSObject
@property(nonatomic, copy, nullable) iTermWorkspaceOpenTarget target;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, strong) NSImage *icon;
@property(nonatomic) BOOL enabled;
@property(nonatomic) BOOL current;
// A hairline separates this row from the ones above it.
@property(nonatomic) BOOL separatedAbove;
// Secondary ink until pointed at (an aside, like Copy Path).
@property(nonatomic) BOOL quiet;
@property(nonatomic, copy, nullable) void (^handler)(void);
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
    NSInteger index = 0;
    for (iTermWorkspaceOpenMenuItem *item in self.items) {
        if (item.separatedAbove && index > 0) {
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
        // An aside reads quieter than the choices until it is pointed at.
        NSColor *ink = (!item.quiet || highlighted) ? self.inkColor : self.secondaryInkColor;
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

#pragma mark - Repository line

static const CGFloat kRepoLineHeight = 22;
static const CGFloat kRepoLinePadding = 6;
static const CGFloat kRepoLineMinimumWidth = 48;
static const NSTimeInterval kRepoDirectoryPollInterval = 1.0;

typedef NS_ENUM(NSInteger, iTermWorkspaceRepoToken) {
    iTermWorkspaceRepoTokenChanged,
    iTermWorkspaceRepoTokenAhead,
    iTermWorkspaceRepoTokenBehind,
    iTermWorkspaceRepoTokenConflicted,
};

// Muted, so the line stays chrome rather than a status bar: amber for changes
// (the 2041 gold family), sage for commits to push, blue for commits to pull,
// coral for conflicts. Each has a darker cut for light chrome so it keeps its
// contrast there.
static NSColor *iTermWorkspaceRepoTokenColor(iTermWorkspaceRepoToken token, BOOL dark) {
    switch (token) {
        case iTermWorkspaceRepoTokenChanged:
            return dark ? [NSColor colorWithSRGBRed:0.85 green:0.72 blue:0.45 alpha:1]
                        : [NSColor colorWithSRGBRed:0.60 green:0.45 blue:0.14 alpha:1];
        case iTermWorkspaceRepoTokenAhead:
            return dark ? [NSColor colorWithSRGBRed:0.56 green:0.78 blue:0.57 alpha:1]
                        : [NSColor colorWithSRGBRed:0.20 green:0.49 blue:0.27 alpha:1];
        case iTermWorkspaceRepoTokenBehind:
            return dark ? [NSColor colorWithSRGBRed:0.55 green:0.71 blue:0.92 alpha:1]
                        : [NSColor colorWithSRGBRed:0.18 green:0.40 blue:0.68 alpha:1];
        case iTermWorkspaceRepoTokenConflicted:
            return dark ? [NSColor colorWithSRGBRed:0.92 green:0.56 blue:0.49 alpha:1]
                        : [NSColor colorWithSRGBRed:0.71 green:0.25 blue:0.20 alpha:1];
    }
    return NSColor.secondaryLabelColor;
}

// Where the shell is standing, in the header's leading space: the repository,
// its branch, then only the facts that are not quiet (changed paths, commits
// ahead or behind, conflicts). Clean and in sync shows just the name and
// branch. Pressing it opens the repository menu.
@interface iTermWorkspaceRepoLineView : NSView
@property(nonatomic, strong, nullable) iTermWorkspaceRepoStatus *status;
@property(nonatomic, strong) NSColor *inkColor;
@property(nonatomic, strong) NSColor *secondaryInkColor;
@property(nonatomic) BOOL dark;
@property(nonatomic, copy, nullable) void (^action)(void);
- (CGFloat)fittingWidth;
@end

@implementation iTermWorkspaceRepoLineView {
    NSTrackingArea *_trackingArea;
    BOOL _hovered;
}

- (BOOL)isFlipped {
    return NO;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (void)setStatus:(iTermWorkspaceRepoStatus *)status {
    _status = status;
    [self setNeedsDisplay:YES];
}

- (NSAttributedString *)attributedLine {
    iTermWorkspaceRepoStatus *status = self.status;
    NSMutableAttributedString *line = [[NSMutableAttributedString alloc] init];
    if (!status) {
        return line;
    }
    NSColor *ink = self.inkColor ?: NSColor.labelColor;
    NSColor *secondary = self.secondaryInkColor ?: NSColor.secondaryLabelColor;
    NSFont *font = [NSFont systemFontOfSize:12];
    NSFont *digits = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    void (^append)(NSString *, NSFont *, NSColor *) = ^(NSString *text, NSFont *textFont, NSColor *color) {
        [line appendAttributedString:[[NSAttributedString alloc] initWithString:text
                                                                     attributes:@{ NSFontAttributeName: textFont,
                                                                                   NSForegroundColorAttributeName: color }]];
    };
    append(status.name, font, secondary);
    append(@"  ", font, secondary);
    NSImageSymbolConfiguration *config = [[NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightLight]
                                          configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithHierarchicalColor:secondary]];
    NSImage *branchGlyph = [[NSImage imageWithSystemSymbolName:@"arrow.triangle.branch" accessibilityDescription:nil]
                            imageWithSymbolConfiguration:config];
    if (branchGlyph) {
        NSTextAttachment *attachment = [[NSTextAttachment alloc] init];
        attachment.image = branchGlyph;
        attachment.bounds = NSMakeRect(0, -1, branchGlyph.size.width, branchGlyph.size.height);
        [line appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
        append(@" ", font, secondary);
    }
    append(status.branch ?: [@"@" stringByAppendingString:status.headShort ?: @"?"], font, ink);
    // Each fact in its own quiet colour, glyph and number together, so the
    // kind of change reads before the count does.
    void (^token)(NSString *, CGFloat, NSInteger, NSColor *) = ^(NSString *symbol, CGFloat pointSize, NSInteger count, NSColor *color) {
        append(@"   ", digits, color);
        NSImageSymbolConfiguration *tokenConfig = [[NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:NSFontWeightThin]
                                                   configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithHierarchicalColor:color]];
        NSImage *glyph = [[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil] imageWithSymbolConfiguration:tokenConfig];
        if (glyph) {
            NSTextAttachment *attachment = [[NSTextAttachment alloc] init];
            attachment.image = glyph;
            attachment.bounds = NSMakeRect(0,
                                           round((digits.capHeight - glyph.size.height) / 2),
                                           glyph.size.width,
                                           glyph.size.height);
            [line appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
            append(@"\u2009", digits, color);
        }
        append([NSString stringWithFormat:@"%ld", (long)count], digits, color);
    };
    if (status.conflictedCount > 0) {
        token(@"exclamationmark.triangle", 10, status.conflictedCount, iTermWorkspaceRepoTokenColor(iTermWorkspaceRepoTokenConflicted, self.dark));
    }
    if (status.changedCount > 0) {
        token(@"circle.fill", 5, status.changedCount, iTermWorkspaceRepoTokenColor(iTermWorkspaceRepoTokenChanged, self.dark));
    }
    if (status.ahead > 0) {
        token(@"arrow.up", 10, status.ahead, iTermWorkspaceRepoTokenColor(iTermWorkspaceRepoTokenAhead, self.dark));
    }
    if (status.behind > 0) {
        token(@"arrow.down", 10, status.behind, iTermWorkspaceRepoTokenColor(iTermWorkspaceRepoTokenBehind, self.dark));
    }
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    [line addAttribute:NSParagraphStyleAttributeName value:paragraph range:NSMakeRange(0, line.length)];
    return line;
}

- (CGFloat)fittingWidth {
    if (!self.status) {
        return 0;
    }
    return ceil([self attributedLine].size.width) + 2 * kRepoLinePadding;
}

- (void)drawRect:(NSRect)dirtyRect {
    if (!self.status) {
        return;
    }
    if (_hovered) {
        [(self.dark ? [NSColor colorWithWhite:1 alpha:0.06] : [NSColor colorWithWhite:0 alpha:0.05]) setFill];
        [[NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:6 yRadius:6] fill];
    }
    NSAttributedString *line = [self attributedLine];
    const CGFloat height = ceil(line.size.height);
    [line drawWithRect:NSMakeRect(kRepoLinePadding,
                                  floor((NSHeight(self.bounds) - height) / 2),
                                  MAX(0, NSWidth(self.bounds) - 2 * kRepoLinePadding),
                                  height)
               options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine)];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                 options:(NSTrackingMouseEnteredAndExited |
                                                          NSTrackingActiveInKeyWindow |
                                                          NSTrackingInVisibleRect)
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)mouseEntered:(NSEvent *)event {
    _hovered = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseExited:(NSEvent *)event {
    _hovered = NO;
    [self setNeedsDisplay:YES];
}

- (void)mouseDown:(NSEvent *)event {
    // Taken here so the header's background does not start a window drag.
}

- (void)mouseUp:(NSEvent *)event {
    if (NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds) && self.action) {
        self.action();
    }
}

- (BOOL)isAccessibilityElement {
    return YES;
}

- (NSAccessibilityRole)accessibilityRole {
    return NSAccessibilityButtonRole;
}

- (NSString *)accessibilityLabel {
    iTermWorkspaceRepoStatus *status = self.status;
    if (!status) {
        return nil;
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"Repository %@", status.name]];
    [parts addObject:status.branch ? [NSString stringWithFormat:@"branch %@", status.branch]
                                   : [NSString stringWithFormat:@"detached at %@", status.headShort ?: @"unknown commit"]];
    if (status.conflictedCount > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld conflicted", (long)status.conflictedCount]];
    }
    if (status.changedCount > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld changed", (long)status.changedCount]];
    }
    if (status.ahead > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld ahead", (long)status.ahead]];
    }
    if (status.behind > 0) {
        [parts addObject:[NSString stringWithFormat:@"%ld behind", (long)status.behind]];
    }
    return [parts componentsJoinedByString:@", "];
}

- (BOOL)accessibilityPerformPress {
    if (self.action) {
        self.action();
    }
    return YES;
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
    iTermWorkspaceRepoLineView *_repoLine;
    iTermWorkspaceRepoMonitor *_repoMonitor;
    NSTimer *_directoryTimer;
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
        _repoLine = [[iTermWorkspaceRepoLineView alloc] initWithFrame:NSZeroRect];
        _repoLine.hidden = YES;
        __weak __typeof(self) weakSelf = self;
        _repoLine.action = ^{
            [weakSelf showRepositoryMenu];
        };
        [self addSubview:_repoLine];
        _repoMonitor = [[iTermWorkspaceRepoMonitor alloc] init];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(repositoryStatusDidChange:)
                                                   name:iTermWorkspaceRepoMonitorDidChangeNotification
                                                 object:_repoMonitor];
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
    [_directoryTimer invalidate];
    [_repoMonitor stop];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) {
        [self closeTargetMenu];
        [_directoryTimer invalidate];
        _directoryTimer = nil;
        [_repoMonitor stop];
        return;
    }
    if (!_directoryTimer) {
        // The shell's directory has no change notification; a light tick reads
        // it, and git only runs when it lands in another repository.
        __weak __typeof(self) weakSelf = self;
        _directoryTimer = [NSTimer scheduledTimerWithTimeInterval:kRepoDirectoryPollInterval
                                                          repeats:YES
                                                            block:^(NSTimer *timer) {
            [weakSelf followCurrentDirectory];
        }];
        _directoryTimer.tolerance = 0.3;
    }
    [self followCurrentDirectory];
}

#pragma mark - Repository

- (void)followCurrentDirectory {
    if (!self.window || self.isHiddenOrHasHiddenAncestor) {
        return;
    }
    [_repoMonitor followDirectory:[self currentDirectory]];
}

- (void)repositoryStatusDidChange:(NSNotification *)notification {
    _repoLine.status = _repoMonitor.status;
    [self layoutContents];
}

- (void)setLeadingInset:(CGFloat)leadingInset {
    if (_leadingInset == leadingInset) {
        return;
    }
    _leadingInset = leadingInset;
    [self layoutContents];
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
    _repoLine.inkColor = [self.delegate workspaceMainHeaderMenuInkColor];
    _repoLine.secondaryInkColor = [self.delegate workspaceMainHeaderMenuSecondaryInkColor];
    _repoLine.dark = self.isDark;
    [_repoLine setNeedsDisplay:YES];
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
    // The repository line takes what is left between the leading inset and
    // the split button, and gives way entirely rather than squeeze.
    const CGFloat x = MAX(kRepoLinePadding, self.leadingInset - kRepoLinePadding);
    const CGFloat width = MIN([_repoLine fittingWidth], NSMinX(split) - 12 - x);
    _repoLine.hidden = (_repoLine.status == nil || width < kRepoLineMinimumWidth);
    _repoLine.frame = NSMakeRect(x,
                                 floor((NSHeight(self.bounds) - kRepoLineHeight) / 2),
                                 MAX(0, width),
                                 kRepoLineHeight);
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
    copyPath.separatedAbove = YES;
    copyPath.quiet = YES;
    __weak __typeof(self) weakSelf = self;
    copyPath.handler = ^{
        [weakSelf copyCurrentDirectory:nil];
    };
    [items addObject:copyPath];
    [self presentMenuWithItems:items anchorRect:[self splitButtonFrame] alignTrailing:YES];
}

// The repository line's menu: the repository's and branch's web pages when the
// remote is a known host, and the two things worth copying.
- (void)showRepositoryMenu {
    if (_menuPanel) {
        [self closeTargetMenu];
        return;
    }
    iTermWorkspaceRepoStatus *status = _repoMonitor.status;
    if (!status || !self.window) {
        return;
    }
    NSMutableArray<iTermWorkspaceOpenMenuItem *> *items = [NSMutableArray array];
    iTermWorkspaceOpenMenuItem *(^action)(NSString *, NSString *, void (^)(void)) = ^(NSString *title, NSString *symbol, void (^handler)(void)) {
        iTermWorkspaceOpenMenuItem *item = [[iTermWorkspaceOpenMenuItem alloc] init];
        item.title = title;
        item.icon = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:title];
        item.enabled = YES;
        item.handler = handler;
        return item;
    };
    NSString *host = iTermWorkspaceRepoHostName(status);
    NSURL *repositoryURL = status.webURL;
    if (repositoryURL) {
        NSString *title = host ? [NSString stringWithFormat:@"Open Repository on %@", host] : @"Open Repository Page";
        [items addObject:action(title, @"arrow.up.right", ^{
            [NSWorkspace.sharedWorkspace openURL:repositoryURL];
        })];
    }
    NSURL *branchURL = iTermWorkspaceRepoWebURLForBranch(status);
    if (branchURL) {
        [items addObject:action([NSString stringWithFormat:@"Open Branch on %@", host], @"arrow.triangle.branch", ^{
            [NSWorkspace.sharedWorkspace openURL:branchURL];
        })];
    }
    NSString *branch = status.branch;
    if (branch.length) {
        iTermWorkspaceOpenMenuItem *copyBranch = action(@"Copy Branch Name", @"doc.on.doc", ^{
            [NSPasteboard.generalPasteboard clearContents];
            [NSPasteboard.generalPasteboard setString:branch forType:NSPasteboardTypeString];
        });
        copyBranch.separatedAbove = YES;
        [items addObject:copyBranch];
    }
    NSString *root = status.rootPath;
    iTermWorkspaceOpenMenuItem *copyRoot = action(@"Copy Repository Path", @"folder", ^{
        [NSPasteboard.generalPasteboard clearContents];
        [NSPasteboard.generalPasteboard setString:root forType:NSPasteboardTypeString];
    });
    copyRoot.separatedAbove = !branch.length;
    [items addObject:copyRoot];
    [self presentMenuWithItems:items anchorRect:_repoLine.frame alignTrailing:NO];
}

- (void)presentMenuWithItems:(NSArray<iTermWorkspaceOpenMenuItem *> *)items
                  anchorRect:(NSRect)anchorRect
               alignTrailing:(BOOL)alignTrailing {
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

    _menuPanel = [[iTermWorkspaceOpenMenuPanel alloc] initWithContentRect:[self menuPanelFrameForSize:size
                                                                                         anchorRect:anchorRect
                                                                                      alignTrailing:alignTrailing]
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

// Hangs just under its anchor, edge-aligned with it (trailing for the split
// button, leading for the repository line), kept on screen.
- (NSRect)menuPanelFrameForSize:(NSSize)size anchorRect:(NSRect)anchorRect alignTrailing:(BOOL)alignTrailing {
    const NSRect anchor = [self.window convertRectToScreen:[self convertRect:anchorRect toView:nil]];
    NSRect frame = NSMakeRect(alignTrailing ? NSMaxX(anchor) - size.width : NSMinX(anchor),
                              NSMinY(anchor) - kMenuGap - size.height,
                              size.width,
                              size.height);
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
    if (item.handler) {
        item.handler();
    } else if (item.target) {
        [self chooseTarget:item.target];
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
