//
//  iTermWorkspaceRailView.m
//  iTerm2
//

#import "iTermWorkspaceRailView.h"

#import "NSAppearance+iTerm.h"
#import "iTerm2SharedARC-Swift.h"
#import "iTermPreferences.h"
#import "iTermWorkspace.h"
#import "PreferencePanel.h"

static const CGFloat iTermWorkspaceRailPreferredWidth = 184;
static const CGFloat iTermWorkspaceRailRowHeight = 40;
static const CGFloat iTermWorkspaceBranchRowHeight = 40;
static const CGFloat iTermWorkspaceRailSectionHeight = 40;
static const CGFloat iTermWorkspaceRailHorizontalPadding = 12;
static const CGFloat iTermWorkspaceRailSettingsButtonHeight = 28;
static const CGFloat iTermWorkspaceRailSettingsButtonBottomMargin = 12;
static const CGFloat iTermWorkspaceRailSettingsButtonHorizontalMargin = 8;

static NSString *const iTermWorkspaceChromeThemePreferenceKey = @"NoSyncWorkspaceChromeTheme";
static NSString *const iTermWorkspaceMainViewThemePreferenceKey = @"NoSyncWorkspaceMainViewTheme";
static NSString *const iTermWorkspaceChromeThemeAuto = @"auto";
static NSString *const iTermWorkspaceChromeThemeLight = @"light";
static NSString *const iTermWorkspaceChromeThemeDark = @"dark";
static NSString *const iTermWorkspaceChromeThemeMaterialLight = @"material-light";
static NSString *const iTermWorkspaceChromeThemeMaterialDark = @"material-dark";
static NSString *const iTermWorkspaceMainViewThemeWhite = @"white";
static NSString *const iTermWorkspaceMainViewThemePorcelain = @"porcelain";
static NSString *const iTermWorkspaceMainViewThemeMercury = @"mercury";
static NSString *const iTermWorkspaceMainViewThemeSilver = @"silver";
static NSString *const iTermWorkspaceMainViewThemeTungsten = @"tungsten";
static NSString *const iTermWorkspaceMainViewThemeBlack = @"black";
static NSString *const iTermWorkspaceTransparencyPreferenceKey = @"NoSyncWorkspaceTransparency";
static NSString *const iTermWorkspaceAutoHideTopTabRailPreferenceKey = @"NoSyncWorkspaceAutoHideTopTabRail";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";

static BOOL iTermWorkspaceChromeThemeIsValid(NSString *theme) {
    return [theme isEqualToString:iTermWorkspaceChromeThemeAuto] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark];
}

static NSString *iTermWorkspaceChromeCurrentTheme(void) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    if (iTermWorkspaceChromeThemeIsValid(theme)) {
        return theme;
    }
    return iTermWorkspaceChromeThemeLight;
}

static BOOL iTermWorkspaceMainViewThemeIsValid(NSString *theme) {
    return [theme isEqualToString:iTermWorkspaceMainViewThemeWhite] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemePorcelain] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeMercury] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeSilver] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeBlack];
}

static NSString *iTermWorkspaceMainViewCurrentTheme(void) {
    NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceMainViewThemePreferenceKey];
    if (iTermWorkspaceMainViewThemeIsValid(theme)) {
        return theme;
    }
    NSString *legacyTheme = [NSUserDefaults.standardUserDefaults stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    if (iTermWorkspaceMainViewThemeIsValid(legacyTheme)) {
        return legacyTheme;
    }
    return iTermWorkspaceMainViewThemeMercury;
}

static void iTermWorkspaceMainViewSetCurrentTheme(NSString *theme) {
    NSString *validTheme = iTermWorkspaceMainViewThemeIsValid(theme) ? theme : iTermWorkspaceMainViewThemeMercury;
    [NSUserDefaults.standardUserDefaults setObject:validTheme forKey:iTermWorkspaceMainViewThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

static double iTermWorkspaceTransparencyPercent(void) {
    double value = [NSUserDefaults.standardUserDefaults doubleForKey:iTermWorkspaceTransparencyPreferenceKey];
    return MIN(40.0, MAX(0.0, value));
}

static void iTermWorkspaceSetTransparencyPercent(double value) {
    double clamped = MIN(40.0, MAX(0.0, value));
    [NSUserDefaults.standardUserDefaults setDouble:clamped forKey:iTermWorkspaceTransparencyPreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

static CGFloat iTermWorkspaceAlphaForBaseAlpha(CGFloat baseAlpha) {
    return MAX(0.0, MIN(1.0, baseAlpha * (1.0 - (CGFloat)iTermWorkspaceTransparencyPercent() / 100.0)));
}

static void iTermWorkspaceChromeSetCurrentTheme(NSString *theme) {
    NSString *validTheme = iTermWorkspaceChromeThemeIsValid(theme) ? theme : iTermWorkspaceChromeThemeLight;
    [NSUserDefaults.standardUserDefaults setObject:validTheme forKey:iTermWorkspaceChromeThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

static iTermPreferencesTabStyle iTermWorkspaceCurrentTerminalTabStyle(void) {
    iTermPreferencesTabStyle style = (iTermPreferencesTabStyle)[iTermPreferences intForKey:kPreferenceKeyTabStyle];
    if (style == TAB_STYLE_MINIMAL || style == TAB_STYLE_COMPACT) {
        return style;
    }
    return TAB_STYLE_AUTOMATIC;
}

static void iTermWorkspaceSetTerminalTabStyle(iTermPreferencesTabStyle style) {
    [iTermPreferences setInt:style forKey:kPreferenceKeyTabStyle];
}

static int iTermWorkspaceCurrentTerminalTabPosition(void) {
    int position = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    if (position == TAB_POSITION_TOP || position == TAB_POSITION_LEFT) {
        return position;
    }
    return TAB_POSITION_LEFT;
}

static void iTermWorkspaceSetTerminalTabPosition(int position) {
    if (position != TAB_POSITION_TOP && position != TAB_POSITION_LEFT) {
        return;
    }
    [iTermPreferences setInt:position forKey:kPreferenceKeyTabPosition];
    [NSNotificationCenter.defaultCenter postNotificationName:kRefreshTerminalNotification object:nil];
}

static BOOL iTermWorkspaceAutoHideTopTabRailEnabled(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:iTermWorkspaceAutoHideTopTabRailPreferenceKey];
}

static void iTermWorkspaceSetAutoHideTopTabRailEnabled(BOOL enabled) {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:iTermWorkspaceAutoHideTopTabRailPreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:kRefreshTerminalNotification object:nil];
}

static NSAppearance *iTermWorkspaceChromeAppearanceForCurrentTheme(void) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    }
    return nil;
}

static BOOL iTermWorkspaceChromeUsesLightThemeForView(NSView *view) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        return NO;
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        return YES;
    }
    return !(view.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
}

static NSColor *iTermWorkspaceChromeBackgroundColorForView(NSView *view, CGFloat alpha) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        return [NSColor colorWithCalibratedRed:232.0 / 255.0
                                         green:232.0 / 255.0
                                          blue:228.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        return [NSColor colorWithCalibratedRed:24.0 / 255.0
                                         green:24.0 / 255.0
                                          blue:23.0 / 255.0
                                         alpha:alpha];
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(view);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.94 : 0.09)
                                       alpha:alpha];
}


@implementation iTermWorkspaceBranchItem
@end

#pragma mark - New-branch popover

@interface iTermWorkspaceNewMenuView : NSView
- (instancetype)initWithLightTheme:(BOOL)lightTheme;
@property(nonatomic, copy) void (^onPick)(iTermWorkspaceBranchKind kind);
@end

@implementation iTermWorkspaceNewMenuView {
    BOOL _lightTheme;
    NSInteger _hoverIndex;
}

- (instancetype)initWithLightTheme:(BOOL)lightTheme {
    self = [super initWithFrame:NSMakeRect(0, 0, 140, 148)];
    if (self) {
        _lightTheme = lightTheme;
        _hoverIndex = -1;
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                            options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (NSArray<NSDictionary *> *)menuItems {
    return @[ @{ @"symbol": @"terminal",    @"label": @"Shell",   @"kind": @(iTermWorkspaceBranchKindShell) },
              @{ @"symbol": @"hexagon",      @"label": @"Agent",   @"kind": @(iTermWorkspaceBranchKindAgent) },
              @{ @"symbol": @"globe",        @"label": @"Browser", @"kind": @(iTermWorkspaceBranchKindBrowser) },
              @{ @"symbol": @"square.stack", @"label": @"Canvas",  @"kind": @(iTermWorkspaceBranchKindCanvas) } ];
}

- (NSInteger)rowIndexAtPoint:(NSPoint)point {
    if (point.y < 24) {
        return -1;
    }
    const NSInteger index = (NSInteger)floor((point.y - 24) / 30.0);
    if (index < 0 || index >= (NSInteger)self.menuItems.count) {
        return -1;
    }
    return index;
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL light = _lightTheme;
    NSColor *cardBG = light ? [NSColor colorWithCalibratedWhite:0.97 alpha:1.0]
                            : [NSColor colorWithCalibratedRed:31.0 / 255.0 green:29.0 / 255.0 blue:23.0 / 255.0 alpha:1.0];
    NSColor *borderColor = light ? [NSColor colorWithCalibratedWhite:0 alpha:0.12]
                                 : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.11];
    NSColor *ink = light ? [NSColor colorWithCalibratedWhite:0.12 alpha:0.90]
                         : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.88];
    NSColor *stone = light ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.72]
                           : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.72];
    NSColor *hover = light ? [NSColor colorWithCalibratedWhite:0 alpha:0.05]
                           : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.05];

    NSRect card = NSInsetRect(self.bounds, 0.5, 0.5);
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:card xRadius:7 yRadius:7];
    [cardBG setFill];
    [cardPath fill];
    [borderColor setStroke];
    cardPath.lineWidth = 1.0 / MAX(1, self.window.backingScaleFactor);
    [cardPath stroke];

    NSDictionary *headerAttributes = @{ NSForegroundColorAttributeName: [stone colorWithAlphaComponent:0.55],
                                        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:7.5 weight:NSFontWeightMedium],
                                        NSKernAttributeName: @1.4 };
    [@"NEW" drawInRect:NSMakeRect(13, 7, 100, 10) withAttributes:headerAttributes];

    NSArray<NSDictionary *> *items = [self menuItems];
    for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
        NSRect rowFrame = NSMakeRect(4, 24 + i * 30, NSWidth(self.bounds) - 8, 30);
        if (i == _hoverIndex) {
            [hover setFill];
            [[NSBezierPath bezierPathWithRoundedRect:rowFrame xRadius:4 yRadius:4] fill];
        }
        NSDictionary *item = items[i];
        NSImage *glyph = [NSImage imageWithSystemSymbolName:item[@"symbol"] accessibilityDescription:nil];
        NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:11
                                                                                                    weight:NSFontWeightRegular
                                                                                                     scale:NSImageSymbolScaleSmall];
        glyph = [glyph imageWithSymbolConfiguration:configuration] ?: glyph;
        NSRect glyphFrame = NSMakeRect(NSMinX(rowFrame) + 9, NSMidY(rowFrame) - 7, 14, 14);
        if (glyph) {
            iTermTintedImage *tinted = [[iTermTintedImage alloc] initWithImage:glyph];
            [[tinted imageTintedWithColor:stone size:glyphFrame.size] drawInRect:glyphFrame
                                                                        fromRect:NSZeroRect
                                                                       operation:NSCompositingOperationSourceOver
                                                                        fraction:1
                                                                  respectFlipped:YES
                                                                           hints:nil];
        }
        NSDictionary *labelAttributes = @{ NSForegroundColorAttributeName: ink,
                                           NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightRegular] };
        [item[@"label"] drawInRect:NSMakeRect(NSMaxX(glyphFrame) + 10, NSMidY(rowFrame) - 8, NSWidth(rowFrame) - 44, 16)
                    withAttributes:labelAttributes];
    }
}

- (void)mouseMoved:(NSEvent *)event {
    const NSInteger index = [self rowIndexAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if (index != _hoverIndex) {
        _hoverIndex = index;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseExited:(NSEvent *)event {
    if (_hoverIndex != -1) {
        _hoverIndex = -1;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseDown:(NSEvent *)event {
    const NSInteger index = [self rowIndexAtPoint:[self convertPoint:event.locationInWindow fromView:nil]];
    if (index < 0) {
        return;
    }
    const iTermWorkspaceBranchKind kind = (iTermWorkspaceBranchKind)[self.menuItems[index][@"kind"] integerValue];
    if (self.onPick) {
        self.onPick(kind);
    }
}

@end

@interface iTermWorkspaceRailView ()
@property(nonatomic, strong) NSWindow *menuHostWindow;
@property(nonatomic, strong) id menuDismissMonitor;
@end

@implementation iTermWorkspaceRailView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _workspaces = [@[] copy];
        _branches = [@[] copy];
        self.wantsLayer = YES;
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceChromeThemeDidChangeNotification
                                                 object:nil];
        [self updateWorkspaceChromeTheme];
    }
    return self;
}

- (void)dealloc {
    [self dismissNewMenu];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (BOOL)isFlipped {
    return YES;
}

- (CGFloat)preferredWidth {
    return iTermWorkspaceRailPreferredWidth;
}

- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceChromeTheme];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self setNeedsDisplay:YES];
}

- (void)updateWorkspaceChromeTheme {
    self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
    [self setNeedsDisplay:YES];
}

- (void)reloadData {
    [self setNeedsDisplay:YES];
}

- (void)setWorkspaces:(NSArray<iTermWorkspace *> *)workspaces {
    if (_workspaces == workspaces) {
        return;
    }
    _workspaces = [workspaces copy] ?: [@[] copy];
    [self setNeedsDisplay:YES];
}

- (void)setSelectedWorkspaceIdentifier:(NSString *)selectedWorkspaceIdentifier {
    if (_selectedWorkspaceIdentifier == selectedWorkspaceIdentifier ||
        [_selectedWorkspaceIdentifier isEqualToString:selectedWorkspaceIdentifier]) {
        return;
    }
    _selectedWorkspaceIdentifier = [selectedWorkspaceIdentifier copy];
    [self setNeedsDisplay:YES];
}

- (void)setBranches:(NSArray<iTermWorkspaceBranchItem *> *)branches {
    if (_branches == branches) {
        return;
    }
    _branches = [branches copy] ?: [@[] copy];
    [self setNeedsDisplay:YES];
}

- (void)setSelectedBranchIdentifier:(NSString *)selectedBranchIdentifier {
    if (_selectedBranchIdentifier == selectedBranchIdentifier ||
        [_selectedBranchIdentifier isEqualToString:selectedBranchIdentifier]) {
        return;
    }
    _selectedBranchIdentifier = [selectedBranchIdentifier copy];
    [self setNeedsDisplay:YES];
}

- (void)setContentTopInset:(CGFloat)contentTopInset {
    if (_contentTopInset == contentTopInset) {
        return;
    }
    _contentTopInset = contentTopInset;
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    [iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(lightTheme ? 0.98 : 1.0)) setFill];
    NSRectFill(self.bounds);

    const CGFloat scale = MAX(1, self.window.backingScaleFactor);
    const CGFloat hairlineWidth = 1.0 / scale;
    NSColor *seamColor = lightTheme ? [NSColor colorWithCalibratedWhite:0 alpha:0.060] : [NSColor colorWithCalibratedRed:54.0 / 255.0 green:52.0 / 255.0 blue:47.0 / 255.0 alpha:0.46];
    [seamColor setFill];
    NSRectFill(NSMakeRect(NSMaxX(self.bounds) - hairlineWidth, 0, hairlineWidth, NSHeight(self.bounds)));

    NSUInteger index = 0;
    for (iTermWorkspace *workspace in self.workspaces) {
        NSRect rowFrame = [self workspaceRowFrameAtIndex:index];
        if (NSIntersectsRect(rowFrame, dirtyRect)) {
            const BOOL selected = [workspace.identifier isEqualToString:self.selectedWorkspaceIdentifier];
            [self drawWorkspace:workspace inFrame:rowFrame selected:selected lightTheme:lightTheme];
        }
        index++;
    }

    NSRect branchSectionFrame = [self branchSectionFrame];
    if (NSIntersectsRect(branchSectionFrame, dirtyRect)) {
        [@"CANVAS" drawInRect:NSMakeRect(iTermWorkspaceRailHorizontalPadding,
                                          NSMinY(branchSectionFrame) + 15,
                                          NSWidth(branchSectionFrame) - iTermWorkspaceRailHorizontalPadding * 2,
                                          12)
                  withAttributes:[self sectionTextAttributes]];
        [self drawNewMenuButtonLightTheme:lightTheme];
    }
    if (self.branches.count == 0) {
        NSRect emptyFrame = [self branchRowFrameAtIndex:0];
        if (NSMaxY(emptyFrame) <= NSMinY([self settingsButtonFrame]) - 6 && NSIntersectsRect(emptyFrame, dirtyRect)) {
            [@"Promote a Sidecar source to Canvas." drawInRect:NSMakeRect(iTermWorkspaceRailHorizontalPadding,
                                                                          NSMinY(emptyFrame) + 9,
                                                                          NSWidth(emptyFrame) - iTermWorkspaceRailHorizontalPadding * 2,
                                                                          28)
                                                   withAttributes:[self sectionDetailTextAttributes]];
        }
    }
    for (NSUInteger branchIndex = 0; branchIndex < self.branches.count; branchIndex++) {
        NSRect rowFrame = [self branchRowFrameAtIndex:branchIndex];
        if (NSMaxY(rowFrame) > NSMinY([self settingsButtonFrame]) - 6) {
            break;
        }
        if (NSIntersectsRect(rowFrame, dirtyRect)) {
            [self drawBranch:self.branches[branchIndex] inFrame:rowFrame lightTheme:lightTheme];
        }
    }

    [self drawSettingsButton];
}

- (NSRect)workspaceRowFrameAtIndex:(NSUInteger)index {
    return NSMakeRect(0,
                      self.contentTopInset + index * iTermWorkspaceRailRowHeight,
                      NSWidth(self.bounds),
                      iTermWorkspaceRailRowHeight);
}

- (CGFloat)workspaceContentBaseY {
    return self.contentTopInset + self.workspaces.count * iTermWorkspaceRailRowHeight + 12;
}

- (NSRect)workspaceCapsuleFrame {
    // Capsule retired in the minimal redesign; the branch list follows the
    // workspace rows directly. Kept returning empty so branchSectionY falls
    // back to workspaceContentBaseY.
    return NSZeroRect;
}

- (CGFloat)branchSectionY {
    NSRect capsuleFrame = [self workspaceCapsuleFrame];
    if (!NSIsEmptyRect(capsuleFrame)) {
        return NSMaxY(capsuleFrame) + 10;
    }
    return [self workspaceContentBaseY];
}

- (NSRect)branchSectionFrame {
    return NSMakeRect(0,
                      [self branchSectionY],
                      NSWidth(self.bounds),
                      iTermWorkspaceRailSectionHeight);
}

- (NSRect)branchRowFrameAtIndex:(NSUInteger)index {
    return NSMakeRect(0,
                      NSMaxY([self branchSectionFrame]) + index * iTermWorkspaceBranchRowHeight,
                      NSWidth(self.bounds),
                      iTermWorkspaceBranchRowHeight);
}

- (BOOL)workspaceNameIsGeneric:(NSString *)name {
    NSString *normalized = [[name ?: @"" lowercaseString] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return normalized.length == 0 ||
           [normalized isEqualToString:@"workspace"] ||
           [normalized hasPrefix:@"workspace "];
}

- (NSString *)projectCandidateFromString:(NSString *)string allowHome:(BOOL)allowHome {
    NSString *trimmed = [string ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length == 0) {
        return @"";
    }
    if ([trimmed isEqualToString:@"~"]) {
        return allowHome ? @"Home" : @"";
    }
    NSString *candidate = trimmed.lastPathComponent.length ? trimmed.lastPathComponent : trimmed;
    NSString *userName = NSUserName();
    if ([candidate isEqualToString:userName]) {
        return allowHome ? @"Home" : @"";
    }
    return candidate;
}

- (iTermWorkspaceBranchItem *)selectedBranch {
    for (iTermWorkspaceBranchItem *branch in self.branches) {
        if (branch.selected || [branch.identifier isEqualToString:self.selectedBranchIdentifier]) {
            return branch;
        }
    }
    return nil;
}

- (iTermWorkspace *)selectedWorkspace {
    for (iTermWorkspace *workspace in self.workspaces) {
        if ([workspace.identifier isEqualToString:self.selectedWorkspaceIdentifier]) {
            return workspace;
        }
    }
    return self.workspaces.firstObject;
}

- (NSString *)projectTitleForWorkspace:(iTermWorkspace *)workspace {
    NSString *name = [workspace.name ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (name.length) {
        return name;
    }
    return @"Workspace";
}

- (NSString *)projectSubtitleForWorkspace:(iTermWorkspace *)workspace {
    iTermWorkspaceBranchItem *selectedBranch = [self selectedBranch];
    NSString *subtitle = [selectedBranch.subtitle ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (subtitle.length) {
        return subtitle;
    }
    if (self.branches.count == 1) {
        return @"1 Canvas artifact";
    }
    return [NSString stringWithFormat:@"%ld Canvas artifacts", (long)self.branches.count];
}

- (void)drawWorkspace:(iTermWorkspace *)workspace inFrame:(NSRect)rowFrame selected:(BOOL)selected lightTheme:(BOOL)lightTheme {
    if (selected) {
        NSString *title = [self projectTitleForWorkspace:workspace];
        NSString *subtitle = [self projectSubtitleForWorkspace:workspace];
        NSColor *titleColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.96] : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.98];
        NSColor *subtitleColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.26 alpha:0.58] : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.76];
        NSDictionary *titleAttributes = @{ NSForegroundColorAttributeName: titleColor,
                                           NSFontAttributeName: [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold] };
        NSDictionary *subtitleAttributes = @{ NSForegroundColorAttributeName: subtitleColor,
                                              NSFontAttributeName: [NSFont systemFontOfSize:9.5 weight:NSFontWeightMedium] };
        [title drawInRect:NSMakeRect(iTermWorkspaceRailHorizontalPadding,
                                     NSMinY(rowFrame) + 2,
                                     NSWidth(rowFrame) - iTermWorkspaceRailHorizontalPadding * 2,
                                     18)
           withAttributes:titleAttributes];
        [subtitle drawInRect:NSMakeRect(iTermWorkspaceRailHorizontalPadding,
                                        NSMinY(rowFrame) + 23,
                                        NSWidth(rowFrame) - iTermWorkspaceRailHorizontalPadding * 2,
                                        13)
              withAttributes:subtitleAttributes];
        return;
    }

    NSColor *mutedColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.28 alpha:0.46] : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.58];
    NSDictionary *attributes = @{ NSForegroundColorAttributeName: mutedColor,
                                  NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium] };
    NSString *label = workspace.name ?: @"Workspace";
    [label drawInRect:NSMakeRect(iTermWorkspaceRailHorizontalPadding,
                                 NSMinY(rowFrame) + 12,
                                 NSWidth(rowFrame) - iTermWorkspaceRailHorizontalPadding * 2,
                                 15)
       withAttributes:attributes];
}

- (NSString *)capsuleValue:(NSString *)value placeholder:(NSString *)placeholder {
    NSString *trimmed = [value ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length ? trimmed : placeholder;
}

- (NSDictionary *)capsuleLabelAttributesWithLightTheme:(BOOL)lightTheme {
    NSColor *color = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.42] : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.58];
    return @{ NSForegroundColorAttributeName: color,
              NSFontAttributeName: [NSFont systemFontOfSize:8.5 weight:NSFontWeightMedium] };
}

- (NSDictionary *)capsuleValueAttributesWithLightTheme:(BOOL)lightTheme placeholder:(BOOL)placeholder {
    NSColor *color = lightTheme ? [NSColor colorWithCalibratedWhite:0.13 alpha:(placeholder ? 0.38 : 0.82)] : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:(placeholder ? 0.40 : 0.84)];
    return @{ NSForegroundColorAttributeName: color,
              NSFontAttributeName: [NSFont systemFontOfSize:10 weight:(placeholder ? NSFontWeightRegular : NSFontWeightMedium)] };
}

- (NSDictionary *)capsuleSourceAttributesWithLightTheme:(BOOL)lightTheme {
    NSColor *color = lightTheme ?
            [NSColor colorWithCalibratedWhite:0.30 alpha:0.30] :
            [NSColor colorWithCalibratedRed:143.0 / 255.0
                                      green:138.0 / 255.0
                                       blue:130.0 / 255.0
                                      alpha:0.42];
    return @{ NSForegroundColorAttributeName: color,
              NSFontAttributeName: [NSFont systemFontOfSize:7.5 weight:NSFontWeightRegular] };
}

- (void)drawCapsuleSectionTitle:(NSString *)title y:(CGFloat)y inFrame:(NSRect)frame {
    [title drawInRect:NSMakeRect(NSMinX(frame) + 10,
                                 y,
                                 NSWidth(frame) - 20,
                                 12)
       withAttributes:[self sectionTextAttributes]];
}

- (void)drawCapsuleRowWithLabel:(NSString *)label
                         source:(NSString *)source
                          value:(NSString *)value
                    placeholder:(NSString *)placeholder
                              y:(CGFloat)y
                        inFrame:(NSRect)frame
                     lightTheme:(BOOL)lightTheme {
    const BOOL usingPlaceholder = (value.length == 0);
    NSString *displayValue = [self capsuleValue:value placeholder:placeholder];
    [label drawInRect:NSMakeRect(NSMinX(frame) + 12,
                                 y,
                                 44,
                                 10)
       withAttributes:[self capsuleLabelAttributesWithLightTheme:lightTheme]];
    [source drawInRect:NSMakeRect(NSMinX(frame) + 12,
                                  y + 9,
                                  44,
                                  9)
        withAttributes:[self capsuleSourceAttributesWithLightTheme:lightTheme]];
    [displayValue drawInRect:NSMakeRect(NSMinX(frame) + 58,
                                        y,
                                        NSWidth(frame) - 70,
                                        14)
          withAttributes:[self capsuleValueAttributesWithLightTheme:lightTheme placeholder:usingPlaceholder]];
}

- (void)drawCapsuleForWorkspace:(iTermWorkspace *)workspace inFrame:(NSRect)frame lightTheme:(BOOL)lightTheme {
    NSColor *fillColor = lightTheme ? [NSColor colorWithCalibratedWhite:0 alpha:0.024] : [NSColor colorWithCalibratedRed:36.0 / 255.0 green:35.0 / 255.0 blue:32.0 / 255.0 alpha:0.34];
    NSColor *strokeColor = lightTheme ? [NSColor colorWithCalibratedWhite:0 alpha:0.034] : [NSColor colorWithCalibratedRed:58.0 / 255.0 green:56.0 / 255.0 blue:51.0 / 255.0 alpha:0.38];
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:frame xRadius:7 yRadius:7];
    [fillColor setFill];
    [path fill];
    [strokeColor setStroke];
    path.lineWidth = 1.0 / MAX(1, self.window.backingScaleFactor);
    [path stroke];

    CGFloat y = NSMinY(frame) + 13;
    [self drawCapsuleSectionTitle:@"NOW" y:y inFrame:frame];
    y += 17;
    [self drawCapsuleRowWithLabel:@"Goal"
                           source:@"workspace"
                            value:workspace.goalSummary
                      placeholder:@"No goal captured"
                                y:y
                          inFrame:frame
                       lightTheme:lightTheme];
    y += 18;
    [self drawCapsuleRowWithLabel:@"Next"
                           source:@"session"
                            value:workspace.nextMoveSummary
                      placeholder:@"No next move"
                                y:y
                          inFrame:frame
                       lightTheme:lightTheme];
    y += 24;
    [self drawCapsuleSectionTitle:@"CONTEXT" y:y inFrame:frame];
    y += 17;
    [self drawCapsuleRowWithLabel:@"Path"
                           source:@"active cwd"
                            value:workspace.contextSummary
                      placeholder:@"No admitted context"
                                y:y
                          inFrame:frame
                       lightTheme:lightTheme];
    y += 24;
    [self drawCapsuleSectionTitle:@"OUTPUTS" y:y inFrame:frame];
    y += 17;
    [self drawCapsuleRowWithLabel:@"Work"
                           source:@"process"
                            value:workspace.outputsSummary
                      placeholder:@"No outputs yet"
                                y:y
                          inFrame:frame
                       lightTheme:lightTheme];
}

- (NSDictionary *)sectionTextAttributes {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *color = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.44] : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.54];
    return @{ NSForegroundColorAttributeName: color,
              NSFontAttributeName: [NSFont systemFontOfSize:8.5 weight:NSFontWeightSemibold],
              NSKernAttributeName: @1.45 };
}

- (NSDictionary *)sectionDetailTextAttributes {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *color = lightTheme ? [NSColor colorWithCalibratedWhite:0.36 alpha:0.40] : [NSColor colorWithCalibratedRed:103.0 / 255.0 green:99.0 / 255.0 blue:93.0 / 255.0 alpha:0.70];
    return @{ NSForegroundColorAttributeName: color,
              NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightRegular] };
}

- (NSColor *)branchIdentityColorForBranch:(iTermWorkspaceBranchItem *)branch lightTheme:(BOOL)lightTheme {
    if (branch.color) {
        return branch.color;
    }
    if (branch.kind == iTermWorkspaceBranchKindCanvas) {
        return [NSColor colorWithCalibratedRed:190.0 / 255.0 green:142.0 / 255.0 blue:72.0 / 255.0 alpha:1];
    }
    if (branch.state == iTermWorkspaceBranchStateNeedsAttention) {
        return [NSColor colorWithCalibratedRed:214.0 / 255.0 green:168.0 / 255.0 blue:90.0 / 255.0 alpha:1];
    }
    return lightTheme ? [NSColor colorWithCalibratedWhite:0.34 alpha:1] : [NSColor colorWithCalibratedRed:103.0 / 255.0 green:99.0 / 255.0 blue:93.0 / 255.0 alpha:1];
}

- (NSString *)statusLabelForBranch:(iTermWorkspaceBranchItem *)branch {
    switch (branch.state) {
        case iTermWorkspaceBranchStateRunning:
            return @"run";
        case iTermWorkspaceBranchStateNeedsAttention:
            return @"new";
        case iTermWorkspaceBranchStateEnded:
            return @"end";
        case iTermWorkspaceBranchStateActive:
        case iTermWorkspaceBranchStateIdle:
            return @"";
    }
}

- (NSString *)symbolNameForBranchKind:(iTermWorkspaceBranchKind)kind {
    switch (kind) {
        case iTermWorkspaceBranchKindShell:
            return @"terminal";
        case iTermWorkspaceBranchKindNode:
            return @"shippingbox";
        case iTermWorkspaceBranchKindAgent:
            return @"hexagon";
        case iTermWorkspaceBranchKindBrowser:
            return @"globe";
        case iTermWorkspaceBranchKindPreview:
            return @"eye";
        case iTermWorkspaceBranchKindCanvas:
            return @"square.stack";
    }
    return @"circle";
}

- (NSString *)stateSubtitleForBranch:(iTermWorkspaceBranchItem *)branch {
    if (branch.subtitle.length) {
        return branch.subtitle;
    }
    switch (branch.state) {
        case iTermWorkspaceBranchStateRunning:
            return @"running";
        case iTermWorkspaceBranchStateNeedsAttention:
            return @"needs review";
        case iTermWorkspaceBranchStateEnded:
            return @"ended";
        case iTermWorkspaceBranchStateActive:
        case iTermWorkspaceBranchStateIdle:
            return @"";
    }
    return @"";
}

- (void)drawBranch:(iTermWorkspaceBranchItem *)branch inFrame:(NSRect)rowFrame lightTheme:(BOOL)lightTheme {
    const BOOL selected = branch.selected || [branch.identifier isEqualToString:self.selectedBranchIdentifier];
    const BOOL attention = (branch.state == iTermWorkspaceBranchStateNeedsAttention);
    NSColor *identityColor = [self branchIdentityColorForBranch:branch lightTheme:lightTheme];
    NSRect laneFrame = NSInsetRect(rowFrame, 8, 3);

    // Selection: a quiet rounded brass-tint highlight — no accent bar, no pill.
    if (selected) {
        NSColor *selectedFill = [NSColor colorWithCalibratedRed:190.0 / 255.0
                                                          green:142.0 / 255.0
                                                           blue:72.0 / 255.0
                                                          alpha:0.12];
        [selectedFill setFill];
        [[NSBezierPath bezierPathWithRoundedRect:laneFrame xRadius:5 yRadius:5] fill];
    }

    // Leading kind glyph — minimal, stone-quiet; brass on canvas/selected rows.
    NSColor *glyphColor;
    if (branch.kind == iTermWorkspaceBranchKindCanvas || selected) {
        glyphColor = [identityColor colorWithAlphaComponent:(selected ? 0.90 : 0.80)];
    } else {
        glyphColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.60]
                                : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.60];
    }
    const CGFloat glyphSize = 15;
    NSRect glyphFrame = NSMakeRect(NSMinX(laneFrame) + 8, NSMidY(laneFrame) - glyphSize / 2.0, glyphSize, glyphSize);
    NSImage *glyph = [NSImage imageWithSystemSymbolName:[self symbolNameForBranchKind:branch.kind] accessibilityDescription:nil];
    NSImageSymbolConfiguration *glyphConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:12
                                                                                                    weight:NSFontWeightRegular
                                                                                                     scale:NSImageSymbolScaleSmall];
    glyph = [glyph imageWithSymbolConfiguration:glyphConfiguration] ?: glyph;
    if (glyph) {
        iTermTintedImage *tintedGlyph = [[iTermTintedImage alloc] initWithImage:glyph];
        [[tintedGlyph imageTintedWithColor:glyphColor size:glyphFrame.size] drawInRect:glyphFrame
                                                                               fromRect:NSZeroRect
                                                                              operation:NSCompositingOperationSourceOver
                                                                               fraction:1
                                                                         respectFlipped:YES
                                                                                  hints:nil];
    }

    const CGFloat textLeft = NSMaxX(glyphFrame) + 10;
    const CGFloat textRight = NSMaxX(laneFrame) - 10;
    const CGFloat textWidth = MAX(0, textRight - textLeft);

    // Title: needs-attention takes the bright brass; everything else quiet ink.
    NSColor *titleColor;
    if (attention) {
        titleColor = [NSColor colorWithCalibratedRed:214.0 / 255.0 green:168.0 / 255.0 blue:90.0 / 255.0 alpha:0.94];
    } else if (lightTheme) {
        titleColor = selected ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.96] : [NSColor colorWithCalibratedWhite:0.16 alpha:0.80];
    } else {
        titleColor = selected ? [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.98]
                              : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.74];
    }
    NSDictionary *titleAttributes = @{ NSForegroundColorAttributeName: titleColor,
                                       NSFontAttributeName: [NSFont systemFontOfSize:13 weight:(selected ? NSFontWeightSemibold : NSFontWeightMedium)] };

    NSString *subtitle = [self stateSubtitleForBranch:branch];
    const BOOL hasSubtitle = subtitle.length > 0;
    NSRect titleFrame = NSMakeRect(textLeft, NSMinY(laneFrame) + (hasSubtitle ? 4 : 9), textWidth, 16);
    [(branch.title.length ? branch.title : @"session") drawInRect:titleFrame withAttributes:titleAttributes];

    if (hasSubtitle) {
        NSColor *subtitleColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.55]
                                            : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.55];
        NSDictionary *subtitleAttributes = @{ NSForegroundColorAttributeName: subtitleColor,
                                              NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightRegular] };
        [subtitle drawInRect:NSMakeRect(textLeft, NSMaxY(titleFrame), textWidth, 13) withAttributes:subtitleAttributes];
    }
}

- (NSRect)settingsButtonFrame {
    return NSMakeRect(iTermWorkspaceRailSettingsButtonHorizontalMargin,
                      NSHeight(self.bounds) - iTermWorkspaceRailSettingsButtonBottomMargin - iTermWorkspaceRailSettingsButtonHeight,
                      NSWidth(self.bounds) - iTermWorkspaceRailSettingsButtonHorizontalMargin * 2,
                      iTermWorkspaceRailSettingsButtonHeight);
}

- (void)drawSettingsButton {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSRect buttonFrame = [self settingsButtonFrame];
    NSRect pillFrame = NSInsetRect(buttonFrame, 1, 1);
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:(lightTheme ? 0.040 : 0.055)] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:pillFrame xRadius:7 yRadius:7] fill];

    NSImage *image = [NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:@"Workspace Settings"];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:12
                                                                                                weight:NSFontWeightLight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    NSColor *contentColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.24 alpha:0.68] : [NSColor colorWithCalibratedWhite:1 alpha:0.58];
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSRect iconFrame = NSMakeRect(NSMinX(buttonFrame) + 10, NSMidY(buttonFrame) - 6, 12, 12);
    [[tintedImage imageTintedWithColor:contentColor size:iconFrame.size] drawInRect:iconFrame
                                                                           fromRect:NSZeroRect
                                                                          operation:NSCompositingOperationSourceOver
                                                                           fraction:1
                                                                     respectFlipped:YES
                                                                              hints:nil];

    NSDictionary *attributes = @{ NSForegroundColorAttributeName: contentColor,
                                  NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightRegular] };
    NSRect textFrame = NSMakeRect(NSMaxX(iconFrame) + 7,
                                  NSMinY(buttonFrame) + 7,
                                  NSWidth(buttonFrame) - NSMaxX(iconFrame) - 14,
                                  14);
    [@"Settings" drawInRect:textFrame withAttributes:attributes];
}

- (NSRect)newMenuButtonFrame {
    NSRect section = [self branchSectionFrame];
    const CGFloat size = 18;
    return NSMakeRect(NSWidth(self.bounds) - iTermWorkspaceRailHorizontalPadding - size,
                      NSMinY(section) + 12,
                      size,
                      size);
}

- (void)drawNewMenuButtonLightTheme:(BOOL)lightTheme {
    NSRect frame = [self newMenuButtonFrame];
    NSColor *brass = [NSColor colorWithCalibratedRed:190.0 / 255.0 green:142.0 / 255.0 blue:72.0 / 255.0 alpha:0.16];
    [brass setFill];
    [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:4 yRadius:4] fill];

    NSImage *image = [NSImage imageWithSystemSymbolName:@"plus" accessibilityDescription:@"New"];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:11
                                                                                                weight:NSFontWeightMedium
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    NSColor *plusColor = [NSColor colorWithCalibratedRed:214.0 / 255.0 green:168.0 / 255.0 blue:90.0 / 255.0 alpha:0.95];
    NSRect iconFrame = NSMakeRect(NSMidX(frame) - 6, NSMidY(frame) - 6, 12, 12);
    if (image) {
        iTermTintedImage *tinted = [[iTermTintedImage alloc] initWithImage:image];
        [[tinted imageTintedWithColor:plusColor size:iconFrame.size] drawInRect:iconFrame
                                                                        fromRect:NSZeroRect
                                                                       operation:NSCompositingOperationSourceOver
                                                                        fraction:1
                                                                  respectFlipped:YES
                                                                           hints:nil];
    }
}

- (void)toggleNewMenu {
    if (self.menuHostWindow) {
        [self dismissNewMenu];
    } else {
        [self presentNewMenu];
    }
}

- (void)presentNewMenu {
    [self dismissNewMenu];
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    iTermWorkspaceNewMenuView *menuView = [[iTermWorkspaceNewMenuView alloc] initWithLightTheme:lightTheme];
    __weak __typeof(self) weakSelf = self;
    menuView.onPick = ^(iTermWorkspaceBranchKind kind) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf dismissNewMenu];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailView:didRequestNewBranchOfKind:)]) {
            [strongSelf.delegate workspaceRailView:strongSelf didRequestNewBranchOfKind:kind];
        }
    };

    const NSSize size = menuView.frame.size;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                                   styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.opaque = NO;
    window.backgroundColor = [NSColor clearColor];
    window.hasShadow = YES;
    window.contentView = menuView;

    NSRect buttonInWindow = [self convertRect:[self newMenuButtonFrame] toView:nil];
    NSRect buttonInScreen = [self.window convertRectToScreen:buttonInWindow];
    [window setFrameOrigin:NSMakePoint(NSMaxX(buttonInScreen) - size.width,
                                       NSMinY(buttonInScreen) - size.height - 4)];
    [self.window addChildWindow:window ordered:NSWindowAbove];
    self.menuHostWindow = window;

    self.menuDismissMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown)
                                                                handler:^NSEvent *(NSEvent *innerEvent) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && innerEvent.window != strongSelf.menuHostWindow) {
            [strongSelf dismissNewMenu];
        }
        return innerEvent;
    }];
    [self setNeedsDisplay:YES];
}

- (void)dismissNewMenu {
    if (self.menuDismissMonitor) {
        [NSEvent removeMonitor:self.menuDismissMonitor];
        self.menuDismissMonitor = nil;
    }
    if (self.menuHostWindow) {
        [self.window removeChildWindow:self.menuHostWindow];
        [self.menuHostWindow orderOut:nil];
        self.menuHostWindow = nil;
    }
    [self setNeedsDisplay:YES];
}

- (iTermWorkspaceBranchItem *)branchAtPoint:(NSPoint)point {
    NSInteger branchIndex = floor((point.y - NSMaxY([self branchSectionFrame])) / iTermWorkspaceBranchRowHeight);
    if (branchIndex < 0 || branchIndex >= (NSInteger)self.branches.count) {
        return nil;
    }
    NSRect rowFrame = [self branchRowFrameAtIndex:(NSUInteger)branchIndex];
    if (NSMaxY(rowFrame) > NSMinY([self settingsButtonFrame]) - 6 || !NSPointInRect(point, rowFrame)) {
        return nil;
    }
    return [self.branches objectAtIndex:(NSUInteger)branchIndex];
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(point, [self settingsButtonFrame])) {
        [self popUpWorkspaceSettingsMenuWithEvent:event];
        return;
    }
    if (NSPointInRect(point, [self newMenuButtonFrame])) {
        [self toggleNewMenu];
        return;
    }

    NSInteger index = floor((point.y - self.contentTopInset) / iTermWorkspaceRailRowHeight);
    if (index >= 0 && index < (NSInteger)self.workspaces.count) {
        iTermWorkspace *workspace = self.workspaces[index];
        self.selectedWorkspaceIdentifier = workspace.identifier;
        [self.delegate workspaceRailView:self didSelectWorkspaceWithIdentifier:workspace.identifier];
        return;
    }

    iTermWorkspaceBranchItem *branch = [self branchAtPoint:point];
    if (!branch) {
        return;
    }
    self.selectedBranchIdentifier = branch.identifier;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didSelectBranchWithIdentifier:)]) {
        [self.delegate workspaceRailView:self didSelectBranchWithIdentifier:branch.identifier];
    }
}

- (void)removeCanvasArtifactBranchFromMenu:(NSMenuItem *)sender {
    if (![sender.representedObject isKindOfClass:[NSString class]]) {
        return;
    }
    NSString *identifier = sender.representedObject;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestDeleteBranchWithIdentifier:)]) {
        [self.delegate workspaceRailView:self didRequestDeleteBranchWithIdentifier:identifier];
    }
}

- (NSMenuItem *)workspaceChromeThemeMenuItemWithTitle:(NSString *)title theme:(NSString *)theme {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(workspaceChromeThemeMenuItemDidClick:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = theme;
    item.state = [iTermWorkspaceChromeCurrentTheme() isEqualToString:theme] ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}

- (void)workspaceChromeThemeMenuItemDidClick:(NSMenuItem *)sender {
    if (![sender.representedObject isKindOfClass:NSString.class]) {
        return;
    }
    iTermWorkspaceChromeSetCurrentTheme(sender.representedObject);
}

- (NSMenuItem *)workspaceMainViewThemeMenuItemWithTitle:(NSString *)title theme:(NSString *)theme {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(workspaceMainViewThemeMenuItemDidClick:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = theme;
    item.state = [iTermWorkspaceMainViewCurrentTheme() isEqualToString:theme] ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}

- (void)workspaceMainViewThemeMenuItemDidClick:(NSMenuItem *)sender {
    if (![sender.representedObject isKindOfClass:NSString.class]) {
        return;
    }
    iTermWorkspaceMainViewSetCurrentTheme(sender.representedObject);
}

- (NSMenuItem *)workspaceTerminalTabStyleMenuItemWithTitle:(NSString *)title style:(iTermPreferencesTabStyle)style {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(workspaceTerminalTabStyleMenuItemDidClick:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = @(style);
    item.state = (iTermWorkspaceCurrentTerminalTabStyle() == style) ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}

- (void)workspaceTerminalTabStyleMenuItemDidClick:(NSMenuItem *)sender {
    if (![sender.representedObject isKindOfClass:NSNumber.class]) {
        return;
    }
    iTermWorkspaceSetTerminalTabStyle((iTermPreferencesTabStyle)[sender.representedObject intValue]);
}

- (NSMenuItem *)workspaceTerminalTabPositionMenuItemWithTitle:(NSString *)title position:(int)position {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:@selector(workspaceTerminalTabPositionMenuItemDidClick:) keyEquivalent:@""];
    item.target = self;
    item.representedObject = @(position);
    item.state = (iTermWorkspaceCurrentTerminalTabPosition() == position) ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}

- (void)workspaceTerminalTabPositionMenuItemDidClick:(NSMenuItem *)sender {
    if (![sender.representedObject isKindOfClass:NSNumber.class]) {
        return;
    }
    iTermWorkspaceSetTerminalTabPosition([sender.representedObject intValue]);
}

- (NSMenuItem *)workspaceAutoHideTopTabRailMenuItem {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Auto-hide Top Tab Rail"
                                                  action:@selector(workspaceAutoHideTopTabRailMenuItemDidClick:)
                                           keyEquivalent:@""];
    item.target = self;
    item.state = iTermWorkspaceAutoHideTopTabRailEnabled() ? NSControlStateValueOn : NSControlStateValueOff;
    item.toolTip = @"When Terminal Tab Location is Top, hide the tab rail until the pointer reaches the top edge.";
    return item;
}

- (void)workspaceAutoHideTopTabRailMenuItemDidClick:(NSMenuItem *)sender {
    iTermWorkspaceSetAutoHideTopTabRailEnabled(!iTermWorkspaceAutoHideTopTabRailEnabled());
}

- (NSMenuItem *)workspaceTransparencyMenuItem {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 260, 54)];

    NSTextField *label = [NSTextField newLabelStyledTextField];
    label.frame = NSMakeRect(14, 31, 154, 17);
    label.stringValue = @"Transparency";
    label.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    [view addSubview:label];

    NSTextField *valueLabel = [NSTextField newLabelStyledTextField];
    valueLabel.frame = NSMakeRect(206, 31, 42, 17);
    valueLabel.alignment = NSTextAlignmentRight;
    valueLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", iTermWorkspaceTransparencyPercent()];
    valueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    valueLabel.textColor = NSColor.secondaryLabelColor;
    valueLabel.tag = 1;
    [view addSubview:valueLabel];

    NSSlider *slider = [[NSSlider alloc] initWithFrame:NSMakeRect(12, 7, 236, 22)];
    slider.minValue = 0;
    slider.maxValue = 40;
    slider.doubleValue = iTermWorkspaceTransparencyPercent();
    slider.continuous = YES;
    slider.target = self;
    slider.action = @selector(workspaceTransparencySliderDidChange:);
    [view addSubview:slider];

    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"Transparency" action:nil keyEquivalent:@""];
    item.view = view;
    return item;
}

- (void)workspaceTransparencySliderDidChange:(NSSlider *)sender {
    iTermWorkspaceSetTransparencyPercent(sender.doubleValue);
    for (NSView *subview in sender.superview.subviews) {
        if ([subview isKindOfClass:NSTextField.class] && subview.tag == 1) {
            ((NSTextField *)subview).stringValue = [NSString stringWithFormat:@"%.0f%%", iTermWorkspaceTransparencyPercent()];
            break;
        }
    }
}

- (NSMenuItem *)workspaceSettingsSectionItemWithTitle:(NSString *)title {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
    item.enabled = NO;
    return item;
}

- (NSMenu *)workspaceSettingsMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Workspace Settings"];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Profile"]];

    NSMenuItem *profilePlaceholderItem = [[NSMenuItem alloc] initWithTitle:@"Profile settings coming soon" action:nil keyEquivalent:@""];
    profilePlaceholderItem.enabled = NO;
    [menu addItem:profilePlaceholderItem];

    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Appearance"]];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Sidebar Theme"]];
    [menu addItem:[self workspaceChromeThemeMenuItemWithTitle:@"Auto" theme:iTermWorkspaceChromeThemeAuto]];
    [menu addItem:[self workspaceChromeThemeMenuItemWithTitle:@"Light" theme:iTermWorkspaceChromeThemeLight]];
    [menu addItem:[self workspaceChromeThemeMenuItemWithTitle:@"Dark" theme:iTermWorkspaceChromeThemeDark]];
    [menu addItem:[self workspaceChromeThemeMenuItemWithTitle:@"Material Light" theme:iTermWorkspaceChromeThemeMaterialLight]];
    [menu addItem:[self workspaceChromeThemeMenuItemWithTitle:@"Material Dark" theme:iTermWorkspaceChromeThemeMaterialDark]];
    [menu addItem:[self workspaceTransparencyMenuItem]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Terminal Main View"]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"White" theme:iTermWorkspaceMainViewThemeWhite]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"Porcelain" theme:iTermWorkspaceMainViewThemePorcelain]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"Mercury" theme:iTermWorkspaceMainViewThemeMercury]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"Silver" theme:iTermWorkspaceMainViewThemeSilver]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"Tungsten" theme:iTermWorkspaceMainViewThemeTungsten]];
    [menu addItem:[self workspaceMainViewThemeMenuItemWithTitle:@"Black" theme:iTermWorkspaceMainViewThemeBlack]];

    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Terminal Tab Location"]];
    [menu addItem:[self workspaceTerminalTabPositionMenuItemWithTitle:@"Left" position:TAB_POSITION_LEFT]];
    [menu addItem:[self workspaceTerminalTabPositionMenuItemWithTitle:@"Top" position:TAB_POSITION_TOP]];
    [menu addItem:[self workspaceAutoHideTopTabRailMenuItem]];

    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Terminal Tab Style"]];
    [menu addItem:[self workspaceTerminalTabStyleMenuItemWithTitle:@"Minimal" style:TAB_STYLE_MINIMAL]];
    [menu addItem:[self workspaceTerminalTabStyleMenuItemWithTitle:@"Regular" style:TAB_STYLE_AUTOMATIC]];
    [menu addItem:[self workspaceTerminalTabStyleMenuItemWithTitle:@"Compact" style:TAB_STYLE_COMPACT]];
    return menu;
}

- (void)popUpWorkspaceSettingsMenuWithEvent:(NSEvent *)event {
    [NSMenu popUpContextMenu:[self workspaceSettingsMenu] withEvent:event forView:self];
}

- (void)showWorkspaceSettingsMenu {
    NSRect buttonFrame = [self settingsButtonFrame];
    NSPoint menuOrigin = NSMakePoint(NSMinX(buttonFrame), NSMinY(buttonFrame));
    [[self workspaceSettingsMenu] popUpMenuPositioningItem:nil
                                                atLocation:menuOrigin
                                                    inView:self];
}

- (void)rightMouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(point, [self settingsButtonFrame])) {
        [self popUpWorkspaceSettingsMenuWithEvent:event];
        return;
    }

    iTermWorkspaceBranchItem *branch = [self branchAtPoint:point];
    if (branch && branch.kind == iTermWorkspaceBranchKindCanvas) {
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Canvas Artifact"];
        NSMenuItem *removeItem = [[NSMenuItem alloc] initWithTitle:@"Remove Canvas Artifact"
                                                            action:@selector(removeCanvasArtifactBranchFromMenu:)
                                                     keyEquivalent:@""];
        removeItem.target = self;
        removeItem.representedObject = branch.identifier;
        [menu addItem:removeItem];
        [NSMenu popUpContextMenu:menu withEvent:event forView:self];
        return;
    }

    NSInteger index = floor((point.y - self.contentTopInset) / iTermWorkspaceRailRowHeight);
    iTermWorkspace *workspace = nil;
    if (index >= 0 && index < (NSInteger)self.workspaces.count) {
        workspace = self.workspaces[index];
    }

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    NSMenuItem *newWorkspaceItem = [[NSMenuItem alloc] initWithTitle:@"New Workspace from Current Tab"
                                                              action:@selector(newWorkspaceFromMenu:)
                                                       keyEquivalent:@""];
    newWorkspaceItem.target = self;
    [menu addItem:newWorkspaceItem];

    if (workspace) {
        NSMenuItem *moveItem = [[NSMenuItem alloc] initWithTitle:@"Move Current Tab Here"
                                                          action:@selector(moveCurrentTabHereFromMenu:)
                                                   keyEquivalent:@""];
        moveItem.target = self;
        moveItem.representedObject = workspace.identifier;
        [menu addItem:moveItem];

        NSMenuItem *renameItem = [[NSMenuItem alloc] initWithTitle:@"Rename Workspace…"
                                                            action:@selector(renameWorkspaceFromMenu:)
                                                     keyEquivalent:@""];
        renameItem.target = self;
        renameItem.representedObject = workspace.identifier;
        [menu addItem:renameItem];

        NSMenuItem *deleteItem = [[NSMenuItem alloc] initWithTitle:@"Delete Workspace"
                                                            action:@selector(deleteWorkspaceFromMenu:)
                                                     keyEquivalent:@""];
        deleteItem.target = self;
        deleteItem.representedObject = workspace.identifier;
        [menu addItem:deleteItem];
    }

    [NSMenu popUpContextMenu:menu withEvent:event forView:self];
}

- (void)newWorkspaceFromMenu:(id)sender {
    if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewWorkspace:)]) {
        [self.delegate workspaceRailViewDidRequestNewWorkspace:self];
    }
}

- (void)moveCurrentTabHereFromMenu:(NSMenuItem *)sender {
    NSString *identifier = sender.representedObject;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestMoveCurrentTabToWorkspaceWithIdentifier:)]) {
        [self.delegate workspaceRailView:self didRequestMoveCurrentTabToWorkspaceWithIdentifier:identifier];
    }
}

- (void)renameWorkspaceFromMenu:(NSMenuItem *)sender {
    NSString *identifier = sender.representedObject;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestRenameWorkspaceWithIdentifier:)]) {
        [self.delegate workspaceRailView:self didRequestRenameWorkspaceWithIdentifier:identifier];
    }
}

- (void)deleteWorkspaceFromMenu:(NSMenuItem *)sender {
    NSString *identifier = sender.representedObject;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestDeleteWorkspaceWithIdentifier:)]) {
        [self.delegate workspaceRailView:self didRequestDeleteWorkspaceWithIdentifier:identifier];
    }
}

- (NSDictionary *)textAttributesSelected:(BOOL)selected {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *color = nil;
    if (lightTheme) {
        color = selected ? [NSColor colorWithCalibratedWhite:0.12 alpha:0.96] : [NSColor colorWithCalibratedWhite:0.24 alpha:0.68];
    } else {
        color = selected ? [NSColor colorWithCalibratedWhite:1 alpha:0.96] : [NSColor colorWithCalibratedWhite:1 alpha:0.62];
    }
    NSFont *font = selected ? [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold] : [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
    return @{
        NSForegroundColorAttributeName: color,
        NSFontAttributeName: font
    };
}

@end
