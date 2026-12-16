//
//  iTermWorkspaceMainHeaderView.m
//  iTerm2
//

#import "iTermWorkspaceMainHeaderView.h"

#import "iTermWorkspaceChromeMetrics.h"
#import "iTermWorkspaceRepoStatus.h"
#import "iTermWorkspacePairedTheme.h"
#import "iTermWorkspaceSettingsAccess.h"

#import <QuartzCore/QuartzCore.h>

// Measured from Conductor: a 56 x 24pt split button (two near-square 28pt
// segments, a 14pt app icon) a few points in from the trailing edge.
static const CGFloat kSegmentWidth = 28;
static const CGFloat kSplitHeight = 24;
static const CGFloat kSplitIconSize = 14;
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

// The repository's mark: its host's logo, or a branch for anything else.
// Phosphor Icons duotone, v2.1.1 (MIT, Copyright (c) 2020 Phosphor Icons,
// phosphoricons.com): github-logo, gitlab-logo-simple, git-branch.
static NSString *const kRepoMarkGitHubSVG = @"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M208,104v8a48,48,0,0,1-48,48H136a32,32,0,0,1,32,32v40H104V192a32,32,0,0,1,32-32H112a48,48,0,0,1-48-48v-8a49.28,49.28,0,0,1,8.51-27.3A51.92,51.92,0,0,1,76,32a52,52,0,0,1,43.83,24h32.34A52,52,0,0,1,196,32a51.92,51.92,0,0,1,3.49,44.7A49.28,49.28,0,0,1,208,104Z\" opacity=\"0.2\"/><path d=\"M208.3,75.68A59.74,59.74,0,0,0,202.93,28,8,8,0,0,0,196,24a59.75,59.75,0,0,0-48,24H124A59.75,59.75,0,0,0,76,24a8,8,0,0,0-6.93,4,59.78,59.78,0,0,0-5.38,47.68A58.14,58.14,0,0,0,56,104v8a56.06,56.06,0,0,0,48.44,55.47A39.8,39.8,0,0,0,96,192v8H72a24,24,0,0,1-24-24A40,40,0,0,0,8,136a8,8,0,0,0,0,16,24,24,0,0,1,24,24,40,40,0,0,0,40,40H96v16a8,8,0,0,0,16,0V192a24,24,0,0,1,48,0v40a8,8,0,0,0,16,0V192a39.8,39.8,0,0,0-8.44-24.53A56.06,56.06,0,0,0,216,112v-8A58,58,0,0,0,208.3,75.68ZM200,112a40,40,0,0,1-40,40H112a40,40,0,0,1-40-40v-8a41.74,41.74,0,0,1,6.9-22.48A8,8,0,0,0,80,73.83a43.81,43.81,0,0,1,.79-33.58,43.88,43.88,0,0,1,32.32,20.06A8,8,0,0,0,119.82,64h32.35a8,8,0,0,0,6.74-3.69,43.87,43.87,0,0,1,32.32-20.06A43.81,43.81,0,0,1,192,73.83a8.09,8.09,0,0,0,1,7.65A41.76,41.76,0,0,1,200,104Z\"/></svg>";
static NSString *const kRepoMarkGitLabSVG = @"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M203.52,171.52l-73.26,51.76a3.91,3.91,0,0,1-4.52,0L52.48,171.52a49,49,0,0,1-18.87-52.4L53.5,43A3.93,3.93,0,0,1,61,42.62L80.65,96h94.7L195,42.62a3.93,3.93,0,0,1,7.53.38l19.89,76.12A49,49,0,0,1,203.52,171.52Z\" opacity=\"0.2\"/><path d=\"M230.15,117.1,210.25,41a11.94,11.94,0,0,0-22.79-1.11L169.78,88H86.22L68.54,39.87A11.94,11.94,0,0,0,45.75,41L25.85,117.1a57.19,57.19,0,0,0,22,61l73.27,51.76a11.91,11.91,0,0,0,13.74,0l73.27-51.76A57.19,57.19,0,0,0,230.15,117.1ZM198.91,165,128,215.09,57.09,165a41.1,41.1,0,0,1-15.75-43.84L58,57.5,73.13,98.76A8,8,0,0,0,80.64,104h94.72a8,8,0,0,0,7.51-5.24L198,57.5l16.63,63.65A41.1,41.1,0,0,1,198.91,165Z\"/></svg>";
static NSString *const kRepoMarkGitSVG = @"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M224,64a24,24,0,1,1-24-24A24,24,0,0,1,224,64Z\" opacity=\"0.2\"/><path d=\"M232,64a32,32,0,1,0-40,31v17a8,8,0,0,1-8,8H96a23.84,23.84,0,0,0-8,1.38V95a32,32,0,1,0-16,0v66a32,32,0,1,0,16,0V144a8,8,0,0,1,8-8h88a24,24,0,0,0,24-24V95A32.06,32.06,0,0,0,232,64ZM64,64A16,16,0,1,1,80,80,16,16,0,0,1,64,64ZM96,192a16,16,0,1,1-16-16A16,16,0,0,1,96,192ZM200,80a16,16,0,1,1,16-16A16,16,0,0,1,200,80Z\"/></svg>";
static const CGFloat kRepoMarkSize = 15;

// Parsed once per mark. SVG images need macOS 13; before that, an SF Symbol.
static NSImage *iTermWorkspaceRepoMarkSource(NSString *hostName) {
    static NSMutableDictionary<NSString *, NSImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSMutableDictionary dictionary];
    });
    NSString *key = hostName ?: @"git";
    NSImage *image = cache[key];
    if (!image) {
        NSString *svg = ([key isEqualToString:@"GitHub"] ? kRepoMarkGitHubSVG :
                         [key isEqualToString:@"GitLab"] ? kRepoMarkGitLabSVG : kRepoMarkGitSVG);
        image = [[NSImage alloc] initWithData:[svg dataUsingEncoding:NSUTF8StringEncoding]];
        if (!image.isValid) {
            image = [NSImage imageWithSystemSymbolName:@"arrow.triangle.branch" accessibilityDescription:nil];
        }
        if (image) {
            cache[key] = image;
        }
    }
    return image;
}

// The mark in one ink; the duotone's two layers keep their own opacities.
static NSImage *iTermWorkspaceRepoMark(NSString *hostName, NSColor *color) {
    NSImage *source = iTermWorkspaceRepoMarkSource(hostName);
    if (!source) {
        return nil;
    }
    return [NSImage imageWithSize:NSMakeSize(kRepoMarkSize, kRepoMarkSize) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [source drawInRect:rect];
        [color set];
        NSRectFillUsingOperation(rect, NSCompositingOperationSourceAtop);
        return YES;
    }];
}

// Where the shell is standing, in the header's leading space: the repository,
// its branch, then only the facts that are not quiet (changed paths, commits
// ahead or behind, conflicts). Clean and in sync shows just the name and
// branch. Pressing it opens the repository menu.
@interface iTermWorkspaceRepoLineView : NSView
@property(nonatomic, strong, nullable) iTermWorkspaceRepoStatus *status;
@property(nonatomic, strong) NSColor *inkColor;
@property(nonatomic, strong) NSColor *secondaryInkColor;
// The theme accent, on the changed-files dot and the conflict mark.
@property(nonatomic, strong) NSColor *accentColor;
// Green, on the ahead and behind arrows.
@property(nonatomic, strong) NSColor *syncColor;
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
    self.toolTip = status ? [NSString stringWithFormat:@"%@ \u00B7 %@", status.name,
                             status.branch ?: [@"@" stringByAppendingString:status.headShort ?: @"?"]] : nil;
    [self setNeedsDisplay:YES];
}

- (NSAttributedString *)attributedLine {
    iTermWorkspaceRepoStatus *status = self.status;
    NSMutableAttributedString *line = [[NSMutableAttributedString alloc] init];
    if (!status) {
        return line;
    }
    NSColor *secondary = self.secondaryInkColor ?: NSColor.secondaryLabelColor;
    NSFont *font = [NSFont systemFontOfSize:12];
    NSFont *digits = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    void (^append)(NSString *, NSFont *, NSColor *) = ^(NSString *text, NSFont *textFont, NSColor *color) {
        [line appendAttributedString:[[NSAttributedString alloc] initWithString:text
                                                                     attributes:@{ NSFontAttributeName: textFont,
                                                                                   NSForegroundColorAttributeName: color }]];
    };
    // The host's mark stands for the repository; its name and branch are in
    // the tooltip, the menu and the accessibility label, so the line keeps
    // only what changes.
    NSImage *mark = iTermWorkspaceRepoMark(iTermWorkspaceRepoHostName(status), secondary);
    if (mark) {
        NSTextAttachment *attachment = [[NSTextAttachment alloc] init];
        attachment.image = mark;
        attachment.bounds = NSMakeRect(0, round((font.capHeight - kRepoMarkSize) / 2), kRepoMarkSize, kRepoMarkSize);
        [line appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
    } else {
        append(status.name, font, secondary);
    }
    // The glyph carries the colour and says which kind of change it is (the
    // accent for local changes and conflicts, green for commits to push or
    // pull); the number sits in the quiet secondary ink beside it, so the
    // mark is seen first and the count still reads.
    NSColor *accent = self.accentColor ?: secondary;
    NSColor *sync = self.syncColor ?: secondary;
    void (^token)(NSString *, CGFloat, NSInteger, NSColor *) = ^(NSString *symbol, CGFloat pointSize, NSInteger count, NSColor *color) {
        append(@"  ", digits, color);
        NSImageSymbolConfiguration *tokenConfig = [[NSImageSymbolConfiguration configurationWithPointSize:pointSize weight:NSFontWeightRegular]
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
        append([NSString stringWithFormat:@"%ld", (long)count], digits, secondary);
    };
    if (status.conflictedCount > 0) {
        token(@"exclamationmark.triangle", 10, status.conflictedCount, accent);
    }
    if (status.changedCount > 0) {
        token(@"circle.fill", 4, status.changedCount, accent);
    }
    if (status.ahead > 0) {
        token(@"arrow.up", 10, status.ahead, sync);
    }
    if (status.behind > 0) {
        token(@"arrow.down", 10, status.behind, sync);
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

// "▪ 2 to check ⌃⌘J": how many of this window's sessions need you (waiting,
// failed or done), and the key that jumps to the next one; pressing it jumps
// too. The words in ink, a frame drawn by a hairline, the key in a key cap.
// Its 4 pt mark, in the sidebar's needs-you orange, blinks like the
// terminal's cursor, the sign for "waiting for your input": a hard on/off at
// 530 ms for 8 s after the count rises, then steady, and steady from the start
// under reduced motion (docs/plans/2026-10-29-attention-rest-memory.md).
@interface iTermWorkspaceNeedsYouView : NSView
@property(nonatomic) NSUInteger count;
@property(nonatomic) BOOL dark;
@property(nonatomic, copy) NSString *keyHint;
@property(nonatomic, strong) NSColor *inkColor;
@property(nonatomic, strong) NSColor *secondaryInkColor;
@property(nonatomic, copy, nullable) void (^action)(void);
- (CGFloat)fittingWidth;
// The count rose: the mark blinks for a while.
- (void)blink;
@end

// Between the count and the split button.
static const CGFloat kNeedsYouSpacing = 8;
static const CGFloat kNeedsYouLeading = 9;
static const CGFloat kNeedsYouTrailing = 4;
static const CGFloat kNeedsYouMarkSize = 4;
static const CGFloat kNeedsYouGap = 7;
static const CGFloat kNeedsYouKeyCapHeight = 16;
static const CGFloat kNeedsYouKeyCapPadding = 5;
static const NSTimeInterval kNeedsYouBlinkHalfPeriod = 0.53;
// Sixteen halves: about 8.5 s, ending on.
static const NSInteger kNeedsYouBlinkToggles = 16;

@implementation iTermWorkspaceNeedsYouView {
    NSTrackingArea *_trackingArea;
    BOOL _hovered;
    BOOL _markHidden;
    NSTimer *_blinkTimer;
    NSInteger _blinkTogglesLeft;
}

- (BOOL)isFlipped {
    return NO;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    return YES;
}

- (NSColor *)ink {
    return self.inkColor ?: NSColor.labelColor;
}

// The mark's ink: the sidebar's needs-you orange (--sb-waiting in tokens.css),
// on the shared dark, Graphite and Carbon, and a deeper cut on light.
- (NSColor *)markColor {
    // Sumi's one orange (tokens.css: --sb-waiting there), the ember in the
    // sidebar and on the card; the other themes keep their own.
    if (!self.dark && iTermWorkspaceThemeIsSumi(iTermWorkspaceSettingsAppearanceTheme())) {
        return [NSColor colorWithSRGBRed:0xE0 / 255.0 green:0x76 / 255.0 blue:0x2D / 255.0 alpha:1];
    }
    return self.dark ? [NSColor colorWithSRGBRed:0xE0 / 255.0 green:0x82 / 255.0 blue:0x3A / 255.0 alpha:1]
                     : [NSColor colorWithSRGBRed:0xC2 / 255.0 green:0x57 / 255.0 blue:0x0C / 255.0 alpha:1];
}

- (NSString *)countText {
    return [NSString stringWithFormat:@"%lu to check", (unsigned long)self.count];
}

- (NSAttributedString *)countLine {
    return [[NSAttributedString alloc] initWithString:[self countText]
                                           attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [self ink]
    }];
}

- (nullable NSAttributedString *)keyLine {
    if (!self.keyHint.length) {
        return nil;
    }
    return [[NSAttributedString alloc] initWithString:self.keyHint
                                           attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5],
        NSForegroundColorAttributeName: self.secondaryInkColor ?: NSColor.secondaryLabelColor
    }];
}

- (CGFloat)fittingWidth {
    CGFloat width = kNeedsYouLeading + kNeedsYouMarkSize + kNeedsYouGap + [self countLine].size.width;
    NSAttributedString *key = [self keyLine];
    width += key ? kNeedsYouGap + key.size.width + 2 * kNeedsYouKeyCapPadding + kNeedsYouTrailing : kNeedsYouLeading;
    return ceil(width);
}

- (void)setCount:(NSUInteger)count {
    _count = count;
    if (count == 0) {
        [self stopBlinking];
    }
    [self setNeedsDisplay:YES];
}

- (NSRect)markRect {
    return NSMakeRect(kNeedsYouLeading,
                      round(NSMidY(self.bounds) - kNeedsYouMarkSize / 2),
                      kNeedsYouMarkSize,
                      kNeedsYouMarkSize);
}

- (void)blink {
    if (NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion) {
        return;
    }
    _blinkTogglesLeft = kNeedsYouBlinkToggles;
    if (_blinkTimer) {
        return;
    }
    __weak __typeof(self) weakSelf = self;
    _blinkTimer = [NSTimer timerWithTimeInterval:kNeedsYouBlinkHalfPeriod repeats:YES block:^(NSTimer *timer) {
        [weakSelf blinkStep];
    }];
    // Common modes, so it keeps time while a window is being dragged too.
    [NSRunLoop.mainRunLoop addTimer:_blinkTimer forMode:NSRunLoopCommonModes];
}

- (void)blinkStep {
    _markHidden = !_markHidden;
    _blinkTogglesLeft -= 1;
    if (_blinkTogglesLeft <= 0) {
        [self stopBlinking];
    }
    [self setNeedsDisplayInRect:NSInsetRect([self markRect], -1, -1)];
}

- (void)stopBlinking {
    [_blinkTimer invalidate];
    _blinkTimer = nil;
    _blinkTogglesLeft = 0;
    _markHidden = NO;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) {
        [self stopBlinking];
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    const CGFloat pixel = 1.0 / MAX(1, self.window.backingScaleFactor);
    NSColor *ink = [self ink];
    NSBezierPath *frame = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, pixel / 2, pixel / 2)
                                                          xRadius:4
                                                          yRadius:4];
    if (_hovered) {
        [[ink colorWithAlphaComponent:0.06] setFill];
        [frame fill];
    }
    [[ink colorWithAlphaComponent:0.18] setStroke];
    frame.lineWidth = pixel;
    [frame stroke];

    if (!_markHidden) {
        [[self markColor] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:[self markRect] xRadius:0.5 yRadius:0.5] fill];
    }

    const CGFloat midY = NSMidY(self.bounds);
    NSAttributedString *count = [self countLine];
    CGFloat x = kNeedsYouLeading + kNeedsYouMarkSize + kNeedsYouGap;
    [count drawAtPoint:NSMakePoint(x, round(midY - count.size.height / 2))];
    NSAttributedString *key = [self keyLine];
    if (key) {
        x += count.size.width + kNeedsYouGap;
        const NSRect cap = NSMakeRect(round(x),
                                      round(midY - kNeedsYouKeyCapHeight / 2),
                                      ceil(key.size.width + 2 * kNeedsYouKeyCapPadding),
                                      kNeedsYouKeyCapHeight);
        [[ink colorWithAlphaComponent:0.08] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:cap xRadius:3 yRadius:3] fill];
        [key drawAtPoint:NSMakePoint(NSMinX(cap) + kNeedsYouKeyCapPadding, round(midY - key.size.height / 2))];
    }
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
    return [NSString stringWithFormat:@"%lu %@ to check", (unsigned long)self.count,
            self.count == 1 ? @"session" : @"sessions"];
}

- (NSString *)accessibilityHelp {
    return self.keyHint.length ? [NSString stringWithFormat:@"Jumps to the next one (%@)", self.keyHint]
                               : @"Jumps to the next one";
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
    iTermWorkspaceNeedsYouView *_needsYou;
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
        _needsYou = [[iTermWorkspaceNeedsYouView alloc] initWithFrame:NSZeroRect];
        _needsYou.hidden = YES;
        _needsYou.action = ^{
            // The window that shows the count is the one that jumps.
            [NSApp sendAction:NSSelectorFromString(@"jumpToSessionNeedingYou:") to:nil from:weakSelf];
        };
        [self addSubview:_needsYou];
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

#pragma mark - Who needs you

- (void)setNeedsYouKeyHint:(NSString *)needsYouKeyHint {
    _needsYouKeyHint = [needsYouKeyHint copy] ?: @"";
    _needsYou.keyHint = _needsYouKeyHint;
    [self layoutContents];
    [_needsYou setNeedsDisplay:YES];
}

- (void)setNeedsYouCount:(NSUInteger)needsYouCount {
    if (_needsYouCount == needsYouCount) {
        return;
    }
    const NSUInteger before = _needsYouCount;
    _needsYouCount = needsYouCount;
    _needsYou.count = needsYouCount;
    if (needsYouCount > before) {
        [_needsYou blink];
    }
    [self layoutContents];
    if (before == 0 && needsYouCount > 0 && self.window.isKeyWindow) {
        NSAccessibilityPostNotificationWithUserInfo(self.window,
                                                    NSAccessibilityAnnouncementRequestedNotification,
                                                    @{ NSAccessibilityAnnouncementKey: _needsYou.accessibilityLabel,
                                                       NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh) });
    }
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
    NSImage *icon = [iTermWorkspaceOpenTargetIcon(target) copy];
    icon.size = NSMakeSize(kSplitIconSize, kSplitIconSize);
    _openButton.image = icon;
    _openButton.toolTip = [NSString stringWithFormat:@"Open in %@", title];
    _openButton.accessibilityLabel = [NSString stringWithFormat:@"Open in %@", title];

    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:9
                                                                                        weight:NSFontWeightRegular];
    NSImage *chevron = [[NSImage imageWithSystemSymbolName:@"chevron.down"
                                  accessibilityDescription:@"Choose where to open"] imageWithSymbolConfiguration:config];
    _menuButton.image = chevron;
    _menuButton.contentTintColor = [self inkColor];
    _repoLine.inkColor = [self.delegate workspaceMainHeaderMenuInkColor];
    _repoLine.secondaryInkColor = [self.delegate workspaceMainHeaderMenuSecondaryInkColor];
    _repoLine.accentColor = [self.delegate workspaceMainHeaderAccentColor];
    _repoLine.syncColor = [self.delegate workspaceMainHeaderSyncColor];
    _repoLine.dark = self.isDark;
    [_repoLine setNeedsDisplay:YES];
    _needsYou.dark = self.isDark;
    _needsYou.inkColor = [self.delegate workspaceMainHeaderMenuInkColor];
    _needsYou.secondaryInkColor = [self.delegate workspaceMainHeaderMenuSecondaryInkColor];
    [_needsYou setNeedsDisplay:YES];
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
    // The count of sessions that need you sits just before the split button.
    CGFloat trailingEdge = NSMinX(split);
    _needsYou.hidden = (_needsYouCount == 0);
    if (!_needsYou.hidden) {
        const CGFloat pillWidth = [_needsYou fittingWidth];
        _needsYou.frame = NSMakeRect(floor(NSMinX(split) - kNeedsYouSpacing - pillWidth),
                                     NSMinY(split),
                                     pillWidth,
                                     NSHeight(split));
        trailingEdge = NSMinX(_needsYou.frame);
    }
    // The repository line takes what is left between the leading inset and
    // the count or the split button, and gives way entirely rather than squeeze.
    const CGFloat x = MAX(kRepoLinePadding, self.leadingInset - kRepoLinePadding);
    const CGFloat width = MIN([_repoLine fittingWidth], trailingEdge - 12 - x);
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

    // With hairlines on, a line closes the strip off from the terminal below.
    if (iTermWorkspaceChromeShowsHairlines()) {
        [[self.delegate workspaceMainHeaderHairlineColor] set];
        NSRectFillUsingOperation(NSMakeRect(0, 0, NSWidth(self.bounds), pixel), NSCompositingOperationSourceOver);
    }

    // The split button is drawn thin: a faint hairline outline on the bare
    // chrome, no plate, and one hairline wall between the halves that runs
    // edge to edge, so it reads as two cells rather than a pill.
    const NSRect split = NSInsetRect([self splitButtonFrame], pixel / 2, pixel / 2);
    NSBezierPath *plate = [NSBezierPath bezierPathWithRoundedRect:split xRadius:6 yRadius:6];
    NSColor *edge = dark ? [NSColor colorWithWhite:1 alpha:0.11] : [NSColor colorWithWhite:0 alpha:0.09];
    [edge setStroke];
    plate.lineWidth = pixel;
    [plate stroke];
    [edge set];
    NSRectFillUsingOperation(NSMakeRect(NSMinX(split) + kSegmentWidth - pixel / 2,
                                        NSMinY(split) + pixel / 2,
                                        pixel,
                                        NSHeight(split) - pixel),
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
