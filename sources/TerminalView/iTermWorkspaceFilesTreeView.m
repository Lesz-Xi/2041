//
//  iTermWorkspaceFilesTreeView.m
//  iTerm2
//

#import "iTermWorkspaceFilesTreeView.h"

#import "NSAppearance+iTerm.h"
#import "NSImage+iTerm.h"
#import "iTermWorkspaceChromeMetrics.h"
#import "iTermWorkspaceFilesTreeModel.h"
#import "iTermWorkspacePairedTheme.h"

static NSString *const iTermWorkspaceChromeThemePreferenceKey = @"NoSyncWorkspaceChromeTheme";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";

static NSAppearance *iTermFilesTreeChromeAppearance(void) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    if ([theme isEqualToString:@"dark"] || [theme isEqualToString:@"material-dark"] ||
        iTermWorkspaceThemeIsPaired(theme)) {
        return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    if ([theme isEqualToString:@"light"] || [theme isEqualToString:@"material-light"]) {
        return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    }
    return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
}

static BOOL iTermFilesTreeUsesLightTheme(NSView *view) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    if ([theme isEqualToString:@"dark"] || [theme isEqualToString:@"material-dark"] ||
        iTermWorkspaceThemeIsPaired(theme)) {
        return NO;
    }
    if ([theme isEqualToString:@"light"] || [theme isEqualToString:@"material-light"]) {
        return YES;
    }
    return !(view.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
}

// The panel is workspace chrome: Settings > Transparency thins it exactly as it
// thins the sidebar (base 0.98 light, 1.0 dark), so at 100% the desktop shows
// through both instead of through the sidebar beside an opaque slab.
static NSColor *iTermFilesTreeBackground(NSView *view) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    const BOOL light = iTermFilesTreeUsesLightTheme(view);
    const CGFloat alpha = iTermWorkspaceChromeAlphaForWindow(light ? 0.98 : 1.0, view.window);
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeRailColor(theme, alpha);
    }
    if ([theme isEqualToString:@"material-light"]) {
        return [NSColor colorWithCalibratedRed:232.0 / 255.0 green:232.0 / 255.0 blue:228.0 / 255.0 alpha:alpha];
    }
    if ([theme isEqualToString:@"material-dark"]) {
        return [NSColor colorWithCalibratedRed:24.0 / 255.0 green:24.0 / 255.0 blue:23.0 / 255.0 alpha:alpha];
    }
    return [NSColor colorWithCalibratedWhite:(light ? 0.94 : 0.09) alpha:alpha];
}

static NSColor *iTermFilesTreeHairline(NSView *view) {
    const BOOL light = iTermFilesTreeUsesLightTheme(view);
    return [NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:(light ? 0.10 : 0.12)];
}

static NSColor *iTermFilesTreeInk(NSView *view) {
    const BOOL light = iTermFilesTreeUsesLightTheme(view);
    return [NSColor colorWithCalibratedWhite:(light ? 0.10 : 0.92) alpha:1];
}

static NSImage *iTermFilesTreeFolderImage(BOOL open) {
    NSString *name = open ? @"FolderOpen" : @"FolderSimple";
    NSImage *base = [NSImage it_imageNamed:name forClass:[iTermWorkspaceFilesTreeView class]];
    if (!base) {
        NSString *symbol = open ? @"folder.fill" : @"folder";
        return [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:open ? @"Open folder" : @"Folder"];
    }
    NSImage *image = [base copy];
    image.template = YES;
    image.accessibilityDescription = open ? @"Open folder" : @"Folder";
    return image;
}

static NSColor *iTermFilesTreeDim(NSView *view) {
    const BOOL light = iTermFilesTreeUsesLightTheme(view);
    return [NSColor colorWithCalibratedWhite:(light ? 0.28 : 0.62) alpha:(light ? 0.88 : 0.72)];
}

@interface iTermWorkspaceFilesMicroScroller : NSScroller
@end

@implementation iTermWorkspaceFilesMicroScroller

+ (BOOL)isCompatibleWithOverlayScrollers {
    return YES;
}

+ (CGFloat)scrollerWidthForControlSize:(NSControlSize)controlSize scrollerStyle:(NSScrollerStyle)scrollerStyle {
    (void)controlSize;
    (void)scrollerStyle;
    return 6;
}

- (NSScrollerStyle)scrollerStyle {
    return NSScrollerStyleOverlay;
}

- (void)drawKnobSlotInRect:(NSRect)slotRect highlight:(BOOL)flag {
    (void)slotRect;
    (void)flag;
}

- (void)drawKnob {
    NSRect knob = [self rectForPart:NSScrollerKnob];
    if (NSIsEmptyRect(knob)) {
        return;
    }
    NSRect thin = NSInsetRect(knob, 1.5, 3);
    if (NSWidth(thin) < 2) {
        thin.size.width = 2;
        thin.origin.x = NSMinX(knob) + MAX(0, (NSWidth(knob) - 2) / 2.0);
    }
    const BOOL light = iTermFilesTreeUsesLightTheme(self);
    [[NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:0.28] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:thin
                                     xRadius:NSWidth(thin) / 2.0
                                     yRadius:NSWidth(thin) / 2.0] fill];
}

@end

static void iTermFilesTreeDrawRowCard(NSView *view) {
    const BOOL light = iTermFilesTreeUsesLightTheme(view);
    const CGFloat inset = MAX(4, iTermWorkspaceChromeSize(6));
    const CGFloat radius = MAX(4, iTermWorkspaceChromeSize(6));
    NSRect pill = NSInsetRect(view.bounds, inset, 1);
    if (light) {
        [[NSColor colorWithCalibratedWhite:0 alpha:0.08] setFill];
    } else {
        [[NSColor colorWithCalibratedWhite:1 alpha:0.11] setFill];
    }
    [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:radius yRadius:radius] fill];
}

static NSImage *iTermFilesTreeApplicationIcon(NSString *bundleID, NSString *path) {
    NSURL *url = nil;
    if (bundleID.length) {
        url = [[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bundleID];
    }
    if (!url && path.length && [NSFileManager.defaultManager fileExistsAtPath:path]) {
        url = [NSURL fileURLWithPath:path];
    }
    if (!url.path.length) {
        return nil;
    }
    NSImage *icon = [[[NSWorkspace sharedWorkspace] iconForFile:url.path] copy];
    icon.size = NSMakeSize(16, 16);
    return icon;
}

static BOOL iTermFilesTreeApplicationExists(NSString *bundleID, NSString *path) {
    return iTermFilesTreeApplicationIcon(bundleID, path) != nil
        || (path.length && [NSFileManager.defaultManager fileExistsAtPath:path]);
}

@interface iTermWorkspaceFilesRowView : NSTableRowView
@property(nonatomic) BOOL hovered;
@end

@implementation iTermWorkspaceFilesRowView

- (NSBackgroundStyle)interiorBackgroundStyle {
    return NSBackgroundStyleNormal;
}

- (NSBackgroundStyle)interiorBackgroundStyleForView:(NSView *)view {
    (void)view;
    return NSBackgroundStyleNormal;
}

- (void)setHovered:(BOOL)hovered {
    if (_hovered == hovered) {
        return;
    }
    _hovered = hovered;
    [self setNeedsDisplay:YES];
}

- (void)drawSelectionInRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    iTermFilesTreeDrawRowCard(self);
}

- (void)drawBackgroundInRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if (!self.selected && self.hovered) {
        iTermFilesTreeDrawRowCard(self);
    }
}

@end

@interface iTermWorkspaceFilesCellView : NSTableCellView
@property(nonatomic, strong) NSButton *menuButton;
@property(nonatomic) BOOL showsMenuButton;
@end

@implementation iTermWorkspaceFilesCellView

- (void)setShowsMenuButton:(BOOL)showsMenuButton {
    if (_showsMenuButton == showsMenuButton) {
        return;
    }
    _showsMenuButton = showsMenuButton;
    self.menuButton.hidden = !showsMenuButton;
    [self setNeedsLayout:YES];
}

- (void)layout {
    [super layout];
    const CGFloat icon = MAX(12, iTermWorkspaceChromeSize(16));
    const CGFloat labelH = MAX(14, iTermWorkspaceChromeSize(16));
    const CGFloat chevronS = MAX(14, iTermWorkspaceChromeSize(16));
    const CGFloat height = NSHeight(self.bounds);
    const CGFloat chevron = self.showsMenuButton ? chevronS + 2 : 0;
    self.imageView.frame = NSMakeRect(0, floor((height - icon) / 2.0), icon, icon);
    const CGFloat textX = icon + 4;
    self.textField.frame = NSMakeRect(textX,
                                      floor((height - labelH) / 2.0),
                                      MAX(20, NSWidth(self.bounds) - textX - 2 - chevron),
                                      labelH);
    self.menuButton.frame = NSMakeRect(NSWidth(self.bounds) - chevronS - 2,
                                       floor((height - chevronS) / 2.0),
                                       chevronS,
                                       chevronS);
}

@end

@interface iTermWorkspaceFilesOutlineView : NSOutlineView
@property(nonatomic, weak) iTermWorkspaceFilesTreeView *filesTree;
@end

@implementation iTermWorkspaceFilesOutlineView

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    if (menuItem.action == @selector(paste:) || menuItem.action == @selector(delete:)) {
        return [self.filesTree validateMenuItem:menuItem];
    }
    return [super validateMenuItem:menuItem];
}

- (IBAction)paste:(id)sender {
    [self.filesTree paste:sender];
}

- (IBAction)delete:(id)sender {
    [self.filesTree delete:sender];
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 51 || event.keyCode == 117) {
        [self.filesTree delete:self];
        return;
    }
    [super keyDown:event];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    const NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    if (mods == NSEventModifierFlagCommand &&
        [event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"v"] &&
        [iTermWorkspaceFilesTreeModel pasteboardHasPasteableContent:NSPasteboard.generalPasteboard]) {
        [self.filesTree paste:self];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

@end

@interface iTermWorkspaceFilesTreeView () <NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuDelegate, iTermWorkspaceFilesTreeModelDelegate>
@end

@implementation iTermWorkspaceFilesTreeView {
    NSTextField *_titleLabel;
    NSButton *_allTab;
    NSButton *_changesTab;
    NSScrollView *_scrollView;
    NSOutlineView *_outline;
    iTermWorkspaceFilesTreeModel *_model;
    iTermWorkspaceFilesNode *_dropTarget;
    iTermWorkspaceFilesNode *_actionNode;
    NSInteger _hoveredRow;
    BOOL _rowMenuVisible;
    BOOL _restoringOutline;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawDuringViewResize;
        _model = [[iTermWorkspaceFilesTreeModel alloc] init];
        _model.delegate = self;

        _titleLabel = [[NSTextField alloc] initWithFrame:NSZeroRect];
        _titleLabel.bezeled = NO;
        _titleLabel.editable = NO;
        _titleLabel.drawsBackground = NO;
        _titleLabel.font = [NSFont monospacedSystemFontOfSize:9 weight:NSFontWeightMedium];
        _titleLabel.stringValue = @"FILES";
        [self addSubview:_titleLabel];

        _allTab = [self newTabButton:@"All files" action:@selector(showAllFiles:)];
        _changesTab = [self newTabButton:@"Changes" action:@selector(showChanges:)];
        [self addSubview:_allTab];
        [self addSubview:_changesTab];

        iTermWorkspaceFilesOutlineView *outline = [[iTermWorkspaceFilesOutlineView alloc] initWithFrame:NSZeroRect];
        outline.filesTree = self;
        _outline = outline;
        _outline.headerView = nil;
        _outline.allowsMultipleSelection = NO;
        _outline.rowHeight = iTermWorkspaceChromeSize(24);
        _outline.indentationPerLevel = iTermWorkspaceChromeSize(12);
        _outline.backgroundColor = NSColor.clearColor;
        _outline.columnAutoresizingStyle = NSTableViewLastColumnOnlyAutoresizingStyle;
        _outline.autoresizingMask = NSViewWidthSizable;
        NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"name"];
        column.resizingMask = NSTableColumnAutoresizingMask;
        column.minWidth = 60;
        [_outline addTableColumn:column];
        _outline.outlineTableColumn = column;
        _outline.dataSource = self;
        _outline.delegate = self;
        _outline.target = self;
        _outline.action = @selector(outlineClicked:);
        _outline.doubleAction = @selector(outlineDoubleClicked:);
        _outline.menu = [[NSMenu alloc] init];
        _outline.menu.delegate = (id<NSMenuDelegate>)self;
        _outline.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
        _hoveredRow = -1;

        _scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _scrollView.drawsBackground = NO;
        _scrollView.hasVerticalScroller = YES;
        _scrollView.hasHorizontalScroller = NO;
        _scrollView.autohidesScrollers = YES;
        _scrollView.verticalScroller = [[iTermWorkspaceFilesMicroScroller alloc] initWithFrame:NSZeroRect];
        _scrollView.scrollerStyle = NSScrollerStyleOverlay;
        _scrollView.scrollerKnobStyle = NSScrollerKnobStyleDefault;
        _scrollView.documentView = _outline;
        [self addSubview:_scrollView];

        _outline.refusesFirstResponder = NO;
        [self applyChromeAppearance];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(chromeThemeDidChange:)
                                                     name:iTermWorkspaceChromeThemeDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(chromeThemeDidChange:)
                                                     name:iTermWorkspaceTransparencyDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(chromeZoomDidChange:)
                                                     name:iTermWorkspaceChromeZoomDidChangeNotification
                                                   object:nil];
        [self registerForDraggedTypes:@[ NSPasteboardTypeFileURL ]];
        _scrollView.contentView.postsBoundsChangedNotifications = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(clipViewBoundsDidChange:)
                                                     name:NSViewBoundsDidChangeNotification
                                                   object:_scrollView.contentView];
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                            options:(NSTrackingMouseEnteredAndExited |
                                                                     NSTrackingMouseMoved |
                                                                     NSTrackingActiveInKeyWindow |
                                                                     NSTrackingInVisibleRect)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder {
    return YES;
}

- (void)makeTreeFirstResponder {
    NSWindow *window = self.window;
    if (!window) {
        return;
    }
    [window makeFirstResponder:_outline ?: self];
}

- (void)applyChromeAppearance {
    NSAppearance *appearance = iTermFilesTreeChromeAppearance();
    self.appearance = appearance;
    _scrollView.appearance = appearance;
    _outline.appearance = appearance;
    [self setNeedsDisplay:YES];
    [_outline reloadData];
    [self restoreOutlineState];
}

- (void)chromeThemeDidChange:(NSNotification *)notification {
    (void)notification;
    [self applyChromeAppearance];
}

- (void)chromeZoomDidChange:(NSNotification *)notification {
    (void)notification;
    [self applyChromeZoom];
}

- (void)applyChromeZoom {
    _outline.rowHeight = iTermWorkspaceChromeSize(24);
    _outline.indentationPerLevel = iTermWorkspaceChromeSize(12);
    [_outline reloadData];
    [self restoreOutlineState];
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self setNeedsDisplay:YES];
    [_outline reloadData];
    [self restoreOutlineState];
}

- (void)setContentTopInset:(CGFloat)contentTopInset {
    _contentTopInset = contentTopInset;
    [self setNeedsLayout:YES];
}

- (NSButton *)newTabButton:(NSString *)title action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.target = self;
    button.action = action;
    button.title = title.uppercaseString;
    return button;
}

- (void)styleTab:(NSButton *)button selected:(BOOL)selected {
    NSDictionary *attrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:iTermWorkspaceChromeSize(9) weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: selected ? iTermFilesTreeInk(self) : iTermFilesTreeDim(self),
        NSKernAttributeName: @0.8,
    };
    button.attributedTitle = [[NSAttributedString alloc] initWithString:button.title ?: @"" attributes:attrs];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    // The panel paints its own background and edge in -drawRect:; a resize
    // that did not repaint left the old width's pixels and a bare band.
    [self setNeedsDisplay:YES];
    [self setNeedsLayout:YES];
    [self layoutSubtreeIfNeeded];
}

- (void)layout {
    [super layout];
    const CGFloat top = _contentTopInset + iTermWorkspaceChromeSize(8);
    const CGFloat titleH = iTermWorkspaceChromeSize(12);
    const CGFloat tabH = iTermWorkspaceChromeSize(16);
    _titleLabel.frame = NSMakeRect(12, top, MAX(40, NSWidth(self.bounds) - 24), titleH);
    _titleLabel.font = [NSFont monospacedSystemFontOfSize:iTermWorkspaceChromeSize(9) weight:NSFontWeightMedium];
    _titleLabel.textColor = iTermFilesTreeDim(self);
    _allTab.frame = NSMakeRect(12, top + titleH + 6, iTermWorkspaceChromeSize(72), tabH);
    _changesTab.frame = NSMakeRect(12 + iTermWorkspaceChromeSize(76), top + titleH + 6, iTermWorkspaceChromeSize(72), tabH);
    [self styleTab:_allTab selected:_model.tab == iTermWorkspaceFilesTreeTabAll];
    [self styleTab:_changesTab selected:_model.tab == iTermWorkspaceFilesTreeTabChanges];
    const CGFloat scrollY = top + titleH + 6 + tabH + 8;
    _scrollView.frame = NSMakeRect(0, scrollY, NSWidth(self.bounds), MAX(0, NSHeight(self.bounds) - scrollY));
    const CGFloat clipW = MAX(60, NSWidth(_scrollView.contentView.bounds));
    NSRect outlineFrame = _outline.frame;
    outlineFrame.size.width = clipW;
    _outline.frame = outlineFrame;
    NSTableColumn *column = _outline.tableColumns.firstObject;
    column.width = MAX(60, clipW - 4);
    [_outline sizeLastColumnToFit];
    [_outline setNeedsLayout:YES];
    const NSInteger rows = _outline.numberOfRows;
    for (NSInteger row = 0; row < rows; row++) {
        NSTableRowView *rowView = [_outline rowViewAtRow:row makeIfNecessary:NO];
        for (NSView *view in rowView.subviews) {
            [view setNeedsLayout:YES];
        }
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    [iTermFilesTreeBackground(self) setFill];
    NSRectFill(self.bounds);
    if (!iTermWorkspaceChromeShowsHairlines()) {
        return;
    }
    [iTermFilesTreeHairline(self) setStroke];
    NSBezierPath *edge = [NSBezierPath bezierPath];
    [edge moveToPoint:NSMakePoint(NSWidth(self.bounds) - 0.5, 0)];
    [edge lineToPoint:NSMakePoint(NSWidth(self.bounds) - 0.5, NSHeight(self.bounds))];
    edge.lineWidth = 1;
    [edge stroke];
}

- (void)setRootPath:(NSString *)rootPath {
    _model.watching = !self.isHiddenOrHasHiddenAncestor;
    [_model setRootPath:rootPath];
    NSString *name = rootPath.lastPathComponent.length ? rootPath.lastPathComponent : @"Files";
    _titleLabel.stringValue = name.uppercaseString;
    _titleLabel.textColor = iTermFilesTreeDim(self);
}

// A hidden tree stops watching its folder: agents writing there must not keep
// reloading a tree nobody sees.
- (void)viewDidHide {
    [super viewDidHide];
    _model.watching = NO;
}

- (void)viewDidUnhide {
    [super viewDidUnhide];
    _model.watching = YES;
}

- (void)reload {
    [_outline reloadData];
    [self restoreOutlineState];
    [self refreshHoverFromMouse];
}

- (void)restoreOutlineState {
    if (_restoringOutline) {
        return;
    }
    _restoringOutline = YES;
    if (_model.tab == iTermWorkspaceFilesTreeTabAll && _model.rootNode) {
        NSArray<NSString *> *paths = [_model.expandedPaths sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            NSUInteger ac = a.pathComponents.count;
            NSUInteger bc = b.pathComponents.count;
            if (ac < bc) {
                return NSOrderedAscending;
            }
            if (ac > bc) {
                return NSOrderedDescending;
            }
            return [a compare:b];
        }];
        for (NSString *path in paths) {
            iTermWorkspaceFilesNode *node = [_model nodeForPath:path];
            if (node.directory) {
                [_outline expandItem:node];
            }
        }
        if (_model.selectedPath.length) {
            iTermWorkspaceFilesNode *selected = [_model nodeForPath:_model.selectedPath];
            if (selected) {
                const NSInteger row = [_outline rowForItem:selected];
                if (row >= 0) {
                    [_outline selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
                    [_outline scrollRowToVisible:row];
                }
            }
        }
        if (_model.scrollOffset > 0) {
            NSPoint origin = _scrollView.contentView.bounds.origin;
            origin.y = _model.scrollOffset;
            [_scrollView.contentView scrollToPoint:origin];
            [_scrollView reflectScrolledClipView:_scrollView.contentView];
        }
    }
    _restoringOutline = NO;
}

- (void)refreshFolderIconForItem:(id)item {
    const NSInteger row = [_outline rowForItem:item];
    if (row < 0) {
        return;
    }
    NSTableCellView *cell = [_outline viewAtColumn:0 row:row makeIfNecessary:NO];
    if (![cell isKindOfClass:[NSTableCellView class]]) {
        return;
    }
    iTermWorkspaceFilesNode *node = (iTermWorkspaceFilesNode *)item;
    if (!node.directory) {
        return;
    }
    cell.imageView.image = iTermFilesTreeFolderImage([_outline isItemExpanded:item]);
    cell.imageView.contentTintColor = iTermFilesTreeDim(self);
}

- (void)outlineViewItemDidExpand:(NSNotification *)notification {
    iTermWorkspaceFilesNode *node = notification.userInfo[@"NSObject"];
    if ([node isKindOfClass:[iTermWorkspaceFilesNode class]]) {
        if (!_restoringOutline) {
            [_model markPathExpanded:node.path];
        }
        [self refreshFolderIconForItem:node];
    }
}

- (void)outlineViewItemDidCollapse:(NSNotification *)notification {
    iTermWorkspaceFilesNode *node = notification.userInfo[@"NSObject"];
    if ([node isKindOfClass:[iTermWorkspaceFilesNode class]]) {
        if (!_restoringOutline) {
            [_model markPathCollapsed:node.path];
        }
        [self refreshFolderIconForItem:node];
    }
}

- (void)mouseMoved:(NSEvent *)event {
    [self updateHoveredRowWithEvent:event];
}

- (void)mouseEntered:(NSEvent *)event {
    [self updateHoveredRowWithEvent:event];
}

- (void)mouseExited:(NSEvent *)event {
    (void)event;
    if (!_rowMenuVisible) {
        [self setHoveredRow:-1];
    }
}

- (void)clipViewBoundsDidChange:(NSNotification *)notification {
    (void)notification;
    if (!_restoringOutline) {
        _model.scrollOffset = _scrollView.contentView.bounds.origin.y;
    }
    [self refreshHoverFromMouse];
}

- (void)refreshHoverFromMouse {
    NSPoint windowPoint = [self.window mouseLocationOutsideOfEventStream];
    NSEvent *event = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                        location:windowPoint
                                   modifierFlags:0
                                       timestamp:NSProcessInfo.processInfo.systemUptime
                                    windowNumber:self.window.windowNumber
                                         context:nil
                                     eventNumber:0
                                      clickCount:0
                                        pressure:0];
    [self updateHoveredRowWithEvent:event];
}

- (void)updateHoveredRowWithEvent:(NSEvent *)event {
    if (_rowMenuVisible) {
        return;
    }
    if (!self.window) {
        [self setHoveredRow:-1];
        return;
    }
    NSPoint point = [_outline convertPoint:event.locationInWindow fromView:nil];
    if (!NSPointInRect(point, _outline.visibleRect)) {
        [self setHoveredRow:-1];
        return;
    }
    [self setHoveredRow:[_outline rowAtPoint:point]];
}

- (void)setHoveredRow:(NSInteger)row {
    if (row == _hoveredRow) {
        return;
    }
    const NSInteger previous = _hoveredRow;
    _hoveredRow = row;
    [self updateHoverChromeForRow:previous];
    [self updateHoverChromeForRow:row];
}

- (void)updateHoverChromeForRow:(NSInteger)row {
    if (row < 0 || row >= _outline.numberOfRows) {
        return;
    }
    iTermWorkspaceFilesRowView *rowView = (iTermWorkspaceFilesRowView *)[_outline rowViewAtRow:row makeIfNecessary:NO];
    iTermWorkspaceFilesCellView *cell = [rowView viewAtColumn:0];
    const BOOL active = (row == _hoveredRow) || (_rowMenuVisible && row == _hoveredRow);
    if ([rowView isKindOfClass:[iTermWorkspaceFilesRowView class]]) {
        rowView.hovered = active;
    }
    if ([cell isKindOfClass:[iTermWorkspaceFilesCellView class]]) {
        cell.showsMenuButton = active;
        cell.menuButton.contentTintColor = iTermFilesTreeDim(self);
    }
}

- (void)showAllFiles:(id)sender {
    (void)sender;
    _model.tab = iTermWorkspaceFilesTreeTabAll;
    [_model persistUIState];
    [self reload];
    [self setNeedsLayout:YES];
}

- (void)showChanges:(id)sender {
    (void)sender;
    _model.tab = iTermWorkspaceFilesTreeTabChanges;
    [_model persistUIState];
    [self reload];
    [self setNeedsLayout:YES];
}

#pragma mark - Outline

- (NSArray<iTermWorkspaceFilesNode *> *)visibleRoots {
    if (_model.tab == iTermWorkspaceFilesTreeTabChanges) {
        return _model.changeNodes;
    }
    return _model.rootNode ? @[ _model.rootNode ] : @[];
}

- (NSInteger)outlineView:(NSOutlineView *)outlineView numberOfChildrenOfItem:(id)item {
    (void)outlineView;
    if (!item) {
        return (NSInteger)[self visibleRoots].count;
    }
    iTermWorkspaceFilesNode *node = (iTermWorkspaceFilesNode *)item;
    if (_model.tab == iTermWorkspaceFilesTreeTabChanges) {
        return 0;
    }
    if (node.directory && !node.childrenLoaded) {
        [_model loadChildrenOfNode:node];
    }
    return (NSInteger)node.children.count;
}

- (id)outlineView:(NSOutlineView *)outlineView child:(NSInteger)index ofItem:(id)item {
    (void)outlineView;
    NSArray<iTermWorkspaceFilesNode *> *list = item ? ((iTermWorkspaceFilesNode *)item).children : [self visibleRoots];
    if (index < 0 || index >= (NSInteger)list.count) {
        return nil;
    }
    return list[(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outlineView isItemExpandable:(id)item {
    (void)outlineView;
    if (_model.tab == iTermWorkspaceFilesTreeTabChanges) {
        return NO;
    }
    return ((iTermWorkspaceFilesNode *)item).directory;
}

- (NSTableRowView *)outlineView:(NSOutlineView *)outlineView rowViewForItem:(id)item {
    iTermWorkspaceFilesRowView *row = [[iTermWorkspaceFilesRowView alloc] initWithFrame:NSZeroRect];
    const NSInteger index = [outlineView rowForItem:item];
    row.hovered = (index >= 0 && index == _hoveredRow);
    return row;
}

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
    (void)notification;
    iTermWorkspaceFilesNode *node = [_outline itemAtRow:_outline.selectedRow];
    _model.selectedPath = node.path;
    [_outline enumerateAvailableRowViewsUsingBlock:^(NSTableRowView *rowView, NSInteger row) {
        (void)row;
        NSTableCellView *cell = [rowView viewAtColumn:0];
        const BOOL selected = rowView.selected;
        NSColor *ink = iTermFilesTreeInk(self);
        NSColor *dim = iTermFilesTreeDim(self);
        cell.textField.textColor = ink;
        cell.imageView.contentTintColor = selected ? ink : dim;
    }];
}

- (NSView *)outlineView:(NSOutlineView *)outlineView viewForTableColumn:(NSTableColumn *)tableColumn item:(id)item {
    (void)tableColumn;
    NSTableCellView *cell = [outlineView makeViewWithIdentifier:@"files-cell" owner:self];
    if (!cell) {
        cell = [[iTermWorkspaceFilesCellView alloc] initWithFrame:NSMakeRect(0, 0, 180, 20)];
        cell.identifier = @"files-cell";
        NSImageView *icon = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 3, 14, 14)];
        icon.imageScaling = NSImageScaleProportionallyDown;
        cell.imageView = icon;
        [cell addSubview:icon];
        NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(18, 2, 160, 16)];
        label.bezeled = NO;
        label.editable = NO;
        label.drawsBackground = NO;
        label.selectable = NO;
        label.usesSingleLineMode = YES;
        label.cell.lineBreakMode = NSLineBreakByTruncatingMiddle;
        label.lineBreakMode = NSLineBreakByTruncatingMiddle;
        label.font = [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular];
        cell.textField = label;
        [cell addSubview:label];
        NSButton *chevron = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 16, 16)];
        chevron.bordered = NO;
        chevron.imagePosition = NSImageOnly;
        chevron.refusesFirstResponder = YES;
        chevron.hidden = YES;
        chevron.target = self;
        chevron.action = @selector(rowChevronClicked:);
        chevron.toolTip = @"Open";
        NSImage *chevronImage = [NSImage imageWithSystemSymbolName:@"chevron.down"
                                          accessibilityDescription:@"Open"];
        NSImageSymbolConfiguration *chevronConfig =
            [NSImageSymbolConfiguration configurationWithPointSize:iTermWorkspaceChromeSize(9)
                                                            weight:NSFontWeightMedium
                                                             scale:NSImageSymbolScaleSmall];
        chevron.image = [chevronImage imageWithSymbolConfiguration:chevronConfig] ?: chevronImage;
        chevron.contentTintColor = iTermFilesTreeDim(self);
        ((iTermWorkspaceFilesCellView *)cell).menuButton = chevron;
        [cell addSubview:chevron];
    }
    iTermWorkspaceFilesNode *node = (iTermWorkspaceFilesNode *)item;
    cell.textField.stringValue = node.name ?: @"";
    cell.textField.textColor = iTermFilesTreeInk(self);
    cell.textField.font = [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular];
    NSImage *image = nil;
    if (node.directory) {
        const BOOL open = [_outline isItemExpanded:item];
        image = iTermFilesTreeFolderImage(open);
    } else {
        NSString *symbol = @"doc";
        NSString *ext = node.path.pathExtension.lowercaseString;
        if ([ext isEqualToString:@"png"] || [ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"] ||
            [ext isEqualToString:@"gif"] || [ext isEqualToString:@"webp"] || [ext isEqualToString:@"svg"]) {
            symbol = @"photo";
        } else if ([ext isEqualToString:@"md"] || [ext isEqualToString:@"txt"]) {
            symbol = @"doc.text";
        }
        NSImage *symbolImage = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
        NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:iTermWorkspaceChromeSize(12)
                                                                                             weight:NSFontWeightRegular
                                                                                              scale:NSImageSymbolScaleSmall];
        image = [symbolImage imageWithSymbolConfiguration:config] ?: symbolImage;
    }
    cell.imageView.image = image;
    cell.imageView.contentTintColor = iTermFilesTreeDim(self);
    if ([cell isKindOfClass:[iTermWorkspaceFilesCellView class]]) {
        const NSInteger row = [_outline rowForItem:item];
        iTermWorkspaceFilesCellView *filesCell = (iTermWorkspaceFilesCellView *)cell;
        filesCell.showsMenuButton = (row == _hoveredRow);
        filesCell.menuButton.contentTintColor = iTermFilesTreeDim(self);
        NSImage *chevronImage = [NSImage imageWithSystemSymbolName:@"chevron.down"
                                          accessibilityDescription:@"Open"];
        NSImageSymbolConfiguration *chevronConfig =
            [NSImageSymbolConfiguration configurationWithPointSize:iTermWorkspaceChromeSize(9)
                                                            weight:NSFontWeightMedium
                                                             scale:NSImageSymbolScaleSmall];
        filesCell.menuButton.image = [chevronImage imageWithSymbolConfiguration:chevronConfig] ?: chevronImage;
    }
    return cell;
}

- (void)outlineClicked:(id)sender {
    (void)sender;
    [self makeTreeFirstResponder];
    if ([self eventIsOnRowMenuButton:NSApp.currentEvent]) {
        return;
    }
    iTermWorkspaceFilesNode *node = [_outline itemAtRow:_outline.clickedRow];
    if (!node) {
        node = [_outline itemAtRow:_outline.selectedRow];
    }
    if (!node) {
        return;
    }
    _model.selectedPath = node.path;
    [_model persistUIState];
    [self.delegate filesTreeView:self didSelectNode:node];
    if (node.directory) {
        if ([_outline isItemExpanded:node]) {
            [_outline collapseItem:node];
        } else {
            [_outline expandItem:node];
        }
        return;
    }
    [self.delegate filesTreeView:self didOpenNode:node];
}

- (void)outlineDoubleClicked:(id)sender {
    (void)sender;
}

#pragma mark - Menu

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    iTermWorkspaceFilesNode *node = [_outline itemAtRow:_outline.clickedRow];
    if (!node) {
        return;
    }
    _model.selectedPath = node.path;
    [self makeTreeFirstResponder];
    if (node.directory) {
        [self addPasteItemToMenu:menu];
        [menu addItem:[NSMenuItem separatorItem]];
        [menu addItemWithTitle:@"Copy Path" action:@selector(copyPath:) keyEquivalent:@""];
        [menu addItemWithTitle:@"Copy Relative Path" action:@selector(copyRelativePath:) keyEquivalent:@""];
        NSMenuItem *openIn = [[NSMenuItem alloc] initWithTitle:@"Open in" action:nil keyEquivalent:@""];
        NSMenu *submenu = [[NSMenu alloc] init];
        [submenu addItemWithTitle:@"Finder" action:@selector(openInFinder:) keyEquivalent:@""];
        if ([[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:@"com.apple.dt.Xcode"]) {
            [submenu addItemWithTitle:@"Xcode" action:@selector(openInXcode:) keyEquivalent:@""];
        }
        if ([NSFileManager.defaultManager fileExistsAtPath:@"/Applications/Warp.app"]) {
            [submenu addItemWithTitle:@"Warp" action:@selector(openInWarp:) keyEquivalent:@""];
        }
        [submenu addItemWithTitle:@"Terminal" action:@selector(openInTerminal:) keyEquivalent:@""];
        openIn.submenu = submenu;
        [menu addItem:openIn];
        [menu addItem:[NSMenuItem separatorItem]];
        [self addDeleteItemToMenu:menu];
    } else {
        [menu addItemWithTitle:@"View" action:@selector(viewNode:) keyEquivalent:@""];
        [menu addItemWithTitle:@"Attach in Chat" action:@selector(attachNode:) keyEquivalent:@""];
        [menu addItem:[NSMenuItem separatorItem]];
        [self addPasteItemToMenu:menu];
        [menu addItem:[NSMenuItem separatorItem]];
        [menu addItemWithTitle:@"Copy Path" action:@selector(copyPath:) keyEquivalent:@""];
        [menu addItemWithTitle:@"Copy Relative Path" action:@selector(copyRelativePath:) keyEquivalent:@""];
        NSMenuItem *openIn = [[NSMenuItem alloc] initWithTitle:@"Open in" action:nil keyEquivalent:@""];
        NSMenu *submenu = [[NSMenu alloc] init];
        NSString *ext = node.path.pathExtension.lowercaseString;
        if ([ext isEqualToString:@"html"] || [ext isEqualToString:@"htm"]) {
            NSMenuItem *sidecarItem = [submenu addItemWithTitle:@"Sidecar"
                                                         action:@selector(openInSidecar:)
                                                  keyEquivalent:@""];
            sidecarItem.representedObject = node.path;
        }
        [submenu addItemWithTitle:@"Finder" action:@selector(openInFinder:) keyEquivalent:@""];
        if ([[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:@"com.apple.dt.Xcode"]) {
            [submenu addItemWithTitle:@"Xcode" action:@selector(openInXcode:) keyEquivalent:@""];
        }
        [submenu addItemWithTitle:@"Default App" action:@selector(openInDefault:) keyEquivalent:@""];
        openIn.submenu = submenu;
        [menu addItem:openIn];
        [menu addItem:[NSMenuItem separatorItem]];
        [self addDeleteItemToMenu:menu];
    }
    for (NSMenuItem *item in menu.itemArray) {
        item.target = self;
        for (NSMenuItem *sub in item.submenu.itemArray) {
            sub.target = self;
        }
    }
}

- (iTermWorkspaceFilesNode *)menuNode {
    if (_actionNode) {
        return _actionNode;
    }
    iTermWorkspaceFilesNode *node = [_outline itemAtRow:_outline.clickedRow];
    return node ?: [_outline itemAtRow:_outline.selectedRow];
}

- (BOOL)eventIsOnRowMenuButton:(NSEvent *)event {
    if (!event) {
        return NO;
    }
    NSPoint point = [_outline convertPoint:event.locationInWindow fromView:nil];
    const NSInteger row = [_outline rowAtPoint:point];
    if (row < 0) {
        return NO;
    }
    iTermWorkspaceFilesCellView *cell = [_outline viewAtColumn:0 row:row makeIfNecessary:NO];
    if (![cell isKindOfClass:[iTermWorkspaceFilesCellView class]] || cell.menuButton.hidden) {
        return NO;
    }
    NSPoint inCell = [cell convertPoint:point fromView:_outline];
    return NSPointInRect(inCell, NSInsetRect(cell.menuButton.frame, -2, -2));
}

- (void)addPasteItemToMenu:(NSMenu *)menu {
    NSMenuItem *item = [menu addItemWithTitle:@"Paste"
                                       action:@selector(paste:)
                                keyEquivalent:@""];
    item.target = self;
    item.enabled = [iTermWorkspaceFilesTreeModel pasteboardHasPasteableContent:NSPasteboard.generalPasteboard];
    NSImage *image = [NSImage imageWithSystemSymbolName:@"doc.on.clipboard"
                               accessibilityDescription:@"Paste"];
    NSImageSymbolConfiguration *config =
        [NSImageSymbolConfiguration configurationWithPointSize:12
                                                        weight:NSFontWeightRegular
                                                         scale:NSImageSymbolScaleMedium];
    item.image = [image imageWithSymbolConfiguration:config] ?: image;
}

- (void)addDeleteItemToMenu:(NSMenu *)menu {
    NSMenuItem *item = [menu addItemWithTitle:@"Move to Trash"
                                       action:@selector(delete:)
                                keyEquivalent:@""];
    item.target = self;
    iTermWorkspaceFilesNode *node = [self menuNode];
    item.enabled = [_model canMovePathToTrash:node.path];
    NSImage *image = [NSImage imageWithSystemSymbolName:@"trash"
                               accessibilityDescription:@"Move to Trash"];
    NSImageSymbolConfiguration *config =
        [NSImageSymbolConfiguration configurationWithPointSize:12
                                                        weight:NSFontWeightRegular
                                                         scale:NSImageSymbolScaleMedium];
    item.image = [image imageWithSymbolConfiguration:config] ?: image;
}

- (IBAction)delete:(id)sender {
    (void)sender;
    iTermWorkspaceFilesNode *node = [self menuNode];
    if (![_model canMovePathToTrash:node.path]) {
        return;
    }
    if (![self confirmMoveNodeToTrash:node]) {
        return;
    }
    [_model movePathToTrash:node.path error:nil];
}

- (BOOL)confirmMoveNodeToTrash:(iTermWorkspaceFilesNode *)node {
    if (!node.path.length) {
        return NO;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    NSString *name = node.name.length ? node.name : node.path.lastPathComponent;
    if (node.directory) {
        alert.messageText = [NSString stringWithFormat:@"Move “%@” to the Trash?", name];
        alert.informativeText = @"This folder and everything inside it will be moved to the Trash. You can restore it from there.";
    } else {
        alert.messageText = [NSString stringWithFormat:@"Move “%@” to the Trash?", name];
        alert.informativeText = @"This file will be moved to the Trash. You can restore it from there.";
    }
    [alert addButtonWithTitle:@"Cancel"];
    NSButton *trash = [alert addButtonWithTitle:@"Move to Trash"];
    trash.hasDestructiveAction = YES;
    const NSModalResponse response = [alert runModal];
    return response == NSAlertSecondButtonReturn;
}

- (void)rowChevronClicked:(NSButton *)sender {
    [self makeTreeFirstResponder];
    NSInteger row = [_outline rowForView:sender];
    if (row < 0) {
        NSView *view = sender.superview;
        while (view && row < 0) {
            row = [_outline rowForView:view];
            view = view.superview;
        }
    }
    iTermWorkspaceFilesNode *node = row >= 0 ? [_outline itemAtRow:row] : nil;
    if (!node) {
        return;
    }
    _actionNode = node;
    _rowMenuVisible = YES;
    [self setHoveredRow:row];
    [self updateHoverChromeForRow:row];
    NSMenu *menu = [self hoverCardMenuForNode:node];
    const NSPoint location = NSMakePoint(NSMinX(sender.frame), NSMaxY(sender.frame) + 2);
    [menu popUpMenuPositioningItem:nil atLocation:location inView:sender.superview];
    _rowMenuVisible = NO;
    _actionNode = nil;
    [self refreshHoverFromMouse];
}

- (NSMenu *)hoverCardMenuForNode:(iTermWorkspaceFilesNode *)node {
    (void)node;
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    menu.autoenablesItems = NO;
    [self addHoverMenuItem:menu
                     title:@"Finder"
                    bundle:@"com.apple.finder"
                      path:@"/System/Library/CoreServices/Finder.app"
                    action:@selector(openInFinder:)];
    if (iTermFilesTreeApplicationExists(@"com.apple.dt.Xcode", @"/Applications/Xcode.app")) {
        [self addHoverMenuItem:menu
                         title:@"Xcode"
                        bundle:@"com.apple.dt.Xcode"
                          path:@"/Applications/Xcode.app"
                        action:@selector(openInXcode:)];
    }
    if (iTermFilesTreeApplicationExists(@"dev.warp.Warp-Stable", @"/Applications/Warp.app") ||
        iTermFilesTreeApplicationExists(@"dev.warp.Warp", @"/Applications/Warp.app")) {
        [self addHoverMenuItem:menu
                         title:@"Warp"
                        bundle:@"dev.warp.Warp-Stable"
                          path:@"/Applications/Warp.app"
                        action:@selector(openInWarp:)];
    }
    [self addHoverMenuItem:menu
                     title:@"Terminal"
                    bundle:@"com.apple.Terminal"
                      path:@"/Applications/Utilities/Terminal.app"
                    action:@selector(openInTerminal:)];
    NSMenuItem *copy = [menu addItemWithTitle:@"Copy path"
                                       action:@selector(copyPath:)
                                keyEquivalent:@""];
    copy.target = self;
    NSImage *copyImage = [NSImage imageWithSystemSymbolName:@"doc.on.doc"
                                   accessibilityDescription:@"Copy path"];
    NSImageSymbolConfiguration *copyConfig =
        [NSImageSymbolConfiguration configurationWithPointSize:12
                                                        weight:NSFontWeightRegular
                                                         scale:NSImageSymbolScaleMedium];
    copy.image = [copyImage imageWithSymbolConfiguration:copyConfig] ?: copyImage;
    [menu addItem:[NSMenuItem separatorItem]];
    [self addPasteItemToMenu:menu];
    [menu addItem:[NSMenuItem separatorItem]];
    [self addDeleteItemToMenu:menu];
    return menu;
}

- (void)addHoverMenuItem:(NSMenu *)menu
                   title:(NSString *)title
                  bundle:(NSString *)bundle
                    path:(NSString *)path
                  action:(SEL)action {
    NSMenuItem *item = [menu addItemWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    NSImage *icon = iTermFilesTreeApplicationIcon(bundle, path);
    if (!icon && [title isEqualToString:@"Warp"]) {
        icon = iTermFilesTreeApplicationIcon(@"dev.warp.Warp", path);
    }
    item.image = icon;
}

- (void)copyPath:(id)sender {
    (void)sender;
    NSString *path = [self menuNode].path;
    if (!path.length) {
        return;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    [pb setString:path forType:NSPasteboardTypeString];
}

- (void)copyRelativePath:(id)sender {
    (void)sender;
    NSString *path = [self menuNode].path;
    if (!path.length) {
        return;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    [pb setString:[_model relativePathForPath:path] forType:NSPasteboardTypeString];
}

- (void)viewNode:(id)sender {
    (void)sender;
    iTermWorkspaceFilesNode *node = [self menuNode];
    if (node) {
        [self.delegate filesTreeView:self didRequestViewNode:node];
    }
}

- (void)attachNode:(id)sender {
    (void)sender;
    iTermWorkspaceFilesNode *node = [self menuNode];
    if (node) {
        [self.delegate filesTreeView:self didRequestAttachNode:node];
    }
}

- (void)openInFinder:(id)sender {
    (void)sender;
    [self.delegate filesTreeView:self didRequestOpenNode:[self menuNode] inTarget:@"finder"];
}

- (void)openInXcode:(id)sender {
    (void)sender;
    [self.delegate filesTreeView:self didRequestOpenNode:[self menuNode] inTarget:@"xcode"];
}

- (void)openInWarp:(id)sender {
    (void)sender;
    [self.delegate filesTreeView:self didRequestOpenNode:[self menuNode] inTarget:@"warp"];
}

- (void)openInTerminal:(id)sender {
    (void)sender;
    [self.delegate filesTreeView:self didRequestOpenNode:[self menuNode] inTarget:@"terminal"];
}

- (void)openInDefault:(id)sender {
    (void)sender;
    [self.delegate filesTreeView:self didRequestOpenNode:[self menuNode] inTarget:@"default"];
}

- (void)openInSidecar:(id)sender {
    NSString *path = nil;
    if ([sender isKindOfClass:[NSMenuItem class]]) {
        path = [(NSMenuItem *)sender representedObject];
    }
    iTermWorkspaceFilesNode *node = [self menuNode];
    if (!path.length) {
        path = node.path;
    }
    if (!path.length) {
        return;
    }
    if (![node.path isEqualToString:path]) {
        node = [[iTermWorkspaceFilesNode alloc] initWithPath:path
                                                        name:path.lastPathComponent
                                                   directory:NO];
    }
    [self.delegate filesTreeView:self didRequestOpenNode:node inTarget:@"sidecar"];
}

#pragma mark - Paste / drop

- (IBAction)paste:(id)sender {
    [self performPaste:sender];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    if (menuItem.action == @selector(paste:) || menuItem.action == @selector(performPaste:)) {
        return [iTermWorkspaceFilesTreeModel pasteboardHasPasteableContent:NSPasteboard.generalPasteboard];
    }
    if (menuItem.action == @selector(delete:)) {
        return [_model canMovePathToTrash:[self menuNode].path];
    }
    return YES;
}

- (BOOL)performPaste:(id)sender {
    (void)sender;
    NSString *path = [self menuNode].path ?: _model.selectedPath;
    NSString *directory = [_model pasteDestinationDirectoryForPath:path];
    if (!directory.length) {
        return NO;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    NSArray<NSURL *> *URLs = [pb readObjectsForClasses:@[ NSURL.class ] options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
    if (URLs.count) {
        return [_model pasteURLs:URLs intoDirectory:directory error:nil];
    }
    if ([pb availableTypeFromArray:@[ NSPasteboardTypePNG, NSPasteboardTypeTIFF ]]) {
        NSImage *typed = [[NSImage alloc] initWithPasteboard:pb];
        if (typed) {
            return [_model pasteImage:typed intoDirectory:directory error:nil];
        }
    }
    NSImage *image = [[NSImage alloc] initWithPasteboard:pb];
    if (image) {
        return [_model pasteImage:image intoDirectory:directory error:nil];
    }
    return NO;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    return [self draggingUpdated:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    NSPoint point = [_outline convertPoint:sender.draggingLocation fromView:nil];
    NSInteger row = [_outline rowAtPoint:point];
    iTermWorkspaceFilesNode *node = row >= 0 ? [_outline itemAtRow:row] : _model.rootNode;
    if (node && !node.directory) {
        node = node.parent ?: _model.rootNode;
    }
    _dropTarget = node;
    [_outline setNeedsDisplay:YES];
    return node ? NSDragOperationCopy : NSDragOperationNone;
}

- (void)draggingExited:(id<NSDraggingInfo>)sender {
    (void)sender;
    _dropTarget = nil;
}

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
    (void)sender;
    return YES;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    iTermWorkspaceFilesNode *target = _dropTarget ?: _model.rootNode;
    _dropTarget = nil;
    if (!target.directory) {
        return NO;
    }
    NSArray<NSURL *> *URLs = [sender.draggingPasteboard readObjectsForClasses:@[ NSURL.class ]
                                                                      options:@{ NSPasteboardURLReadingFileURLsOnlyKey: @YES }];
    if (!URLs.count) {
        return NO;
    }
    return [_model pasteURLs:URLs intoDirectory:target.path error:nil];
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) { // esc
        [self.delegate filesTreeViewDidRequestCloseViewer:self];
        return;
    }
    const NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    if (mods == NSEventModifierFlagCommand &&
        [event.charactersIgnoringModifiers.lowercaseString isEqualToString:@"v"]) {
        [self paste:self];
        return;
    }
    if (event.keyCode == 51 || event.keyCode == 117) { // delete / forward delete
        [self delete:self];
        return;
    }
    [super keyDown:event];
}

#pragma mark - Model

- (void)filesTreeModelDidReload:(id)model {
    (void)model;
    [self reload];
}

- (void)filesTreeModel:(id)model didFailWithMessage:(NSString *)message {
    (void)model;
    if (!message.length) {
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Files";
    alert.informativeText = message;
    [alert runModal];
}

@end
