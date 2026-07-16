//
//  iTermRootTerminalView.m
//  iTerm2
//
//  Created by George Nachman on 7/3/15.
//
//

#import "iTermRootTerminalView.h"

#import "DebugLogging.h"
#import "iTermLayoutCalculator.h"

#import "NSAppearance+iTerm.h"
#import "NSColor+iTerm.h"
#import "NSEvent+iTerm.h"
#import "NSObject+iTerm.h"
#import "NSTextField+iTerm.h"
#import "NSView+RecursiveDescription.h"
#import "NSView+iTerm.h"
#import "NSWindow+iTerm.h"
#import "PTYTabView.h"
#import "PTYTabView.h"
#import "PTYWindow.h"
#import "iTermAdvancedSettingsModel.h"
#import "iTerm2SharedARC-Swift.h"
#import "iTermApplication.h"
#import "iTermDragHandleView.h"
#import "iTermFakeWindowTitleLabel.h"
#import "iTermGenericStatusBarContainer.h"
#import "iTermImageView.h"
#import "iTermPreferences.h"
#import "iTermStandardWindowButtonsView.h"
#import "iTermStatusBarViewController.h"
#import "iTermStoplightHotbox.h"
#import "iTermTitlebarOverlayView.h"
#import "iTermTabBarControlView.h"
#import "iTermToolbeltView.h"
#import "iTermUserDefaults.h"
#import "iTermWindowShortcutLabelTitlebarAccessoryViewController.h"
#import "iTermWindowSizeView.h"
#import "iTermWorkspaceRailView.h"

#import <QuartzCore/QuartzCore.h>
#import <WebKit/WebKit.h>

static const CGFloat iTermWindowBorderRadius = 12;

const CGFloat iTermStandardButtonsViewHeight = 25;
const CGFloat iTermStandardButtonsViewWidth = 69;
const CGFloat iTermStoplightHotboxWidth = iTermStandardButtonsViewWidth + 28 + 24;
const CGFloat iTermStoplightHotboxHeight = iTermStandardButtonsViewHeight + 8;
const CGFloat kDivisionViewHeight = 1;

const NSInteger iTermRootTerminalViewWindowNumberLabelMargin = 6;
const NSInteger iTermRootTerminalViewWindowNumberLabelWidth = 40;

static const CGFloat kMinimumToolbeltSizeInPoints = 100;
static const CGFloat kMinimumToolbeltSizeAsFractionOfWindow = 0.05;
static const CGFloat kMaximumToolbeltSizeAsFractionOfWindow = 0.5;
static const CGFloat kWorkspaceRailDefaultWidth = 220;
static const CGFloat kWorkspaceRailMinimumWidth = 180;
static const CGFloat kWorkspaceRailMaximumWidth = 360;
static const CGFloat kWorkspaceRailResizeHandleWidth = 10;
static const CGFloat kWorkspaceRailWindowButtonPadding = 4;
static const CGFloat kWorkspaceSidecarDefaultWidth = 286;
static const CGFloat kWorkspaceSidecarMinimumWidth = 240;
static const CGFloat kWorkspaceSidecarMaximumWidth = 720;
static const CGFloat kWorkspaceSidecarMaximumWidthAsFractionOfWindow = 0.46;
static const CGFloat kWorkspaceBrowserSidecarDefaultWidth = 680;
static const CGFloat kWorkspaceBrowserSidecarMinimumWidth = 520;
static const CGFloat kWorkspaceBrowserSidecarMaximumWidth = 1600;
static const CGFloat kWorkspaceBrowserSidecarMaximumWidthAsFractionOfWindow = 0.82;
static const CGFloat kWorkspaceMinimumTerminalLayoutWidth = 160;
static const CGFloat kWorkspaceSidecarInset = 12;
static const CGFloat kWorkspaceSidecarFileRowHeight = 24;
static const CGFloat kWorkspaceSidecarAppleTVButtonWidth = 40;
static NSString *const iTermWorkspaceSidecarAppleTVButtonTitle = @" tv";
static NSString *const iTermWorkspaceDesignLabMessageHandlerName = @"aurelianDesignLab";

static BOOL iTermWorkspaceSidecarPathIsHTMLFile(NSString *path) {
    NSString *extension = path.pathExtension.lowercaseString;
    return [extension isEqualToString:@"html"] || [extension isEqualToString:@"htm"];
}

static BOOL iTermWorkspaceSidecarPathIsActiveCanvasArtifact(NSString *path) {
    if (!path.length || ![path.pathExtension.lowercaseString isEqualToString:@"md"]) {
        return NO;
    }
    if ([path rangeOfString:@"/.aurelian/canvas/deleted/"].location != NSNotFound) {
        return NO;
    }
    return [path rangeOfString:@"/.aurelian/canvas/"].location != NSNotFound;
}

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
static NSString *const iTermWorkspaceRailWidthPreferenceKey = @"NoSyncWorkspaceRailWidth";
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

static double iTermWorkspaceTransparencyPercent(void) {
    double value = [NSUserDefaults.standardUserDefaults doubleForKey:iTermWorkspaceTransparencyPreferenceKey];
    return MIN(40.0, MAX(0.0, value));
}

static CGFloat iTermWorkspaceAlphaForBaseAlpha(CGFloat baseAlpha) {
    return MAX(0.0, MIN(1.0, baseAlpha * (1.0 - (CGFloat)iTermWorkspaceTransparencyPercent() / 100.0)));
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

static NSAppearance *iTermWorkspaceMainViewAppearanceForCurrentTheme(void) {
    NSString *theme = iTermWorkspaceMainViewCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
        [theme isEqualToString:iTermWorkspaceMainViewThemeBlack]) {
        return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
}

static BOOL iTermWorkspaceMainViewUsesLightThemeForView(NSView *view) {
    NSString *theme = iTermWorkspaceMainViewCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
        [theme isEqualToString:iTermWorkspaceMainViewThemeBlack]) {
        return NO;
    }
    if (iTermWorkspaceMainViewThemeIsValid(theme)) {
        return YES;
    }
    return !(view.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
}

// Material Dark/Light tokens must stay in lockstep with the Files rail copy
// (iTermWorkspaceRailView.m) so left and right chrome share one material plane.
static NSColor *iTermWorkspaceChromeBackgroundColorForView(NSView *view, CGFloat alpha) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        return [NSColor colorWithCalibratedRed:232.0 / 255.0
                                         green:232.0 / 255.0
                                          blue:228.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        // Match Files rail depth (was 42/42/40 — lifted relative to the rail).
        return [NSColor colorWithCalibratedRed:24.0 / 255.0
                                         green:24.0 / 255.0
                                          blue:23.0 / 255.0
                                         alpha:alpha];
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(view);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.94 : 0.09)
                                       alpha:alpha];
}

// Shared base alpha before transparency: light 0.98 · dark 1.0 (Files rail).
static CGFloat iTermWorkspaceChromeBaseAlphaForView(NSView *view) {
    return iTermWorkspaceChromeUsesLightThemeForView(view) ? 0.98 : 1.0;
}

static NSColor *iTermWorkspaceMainViewBackgroundColorForView(NSView *view, CGFloat alpha) {
    NSString *theme = iTermWorkspaceMainViewCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeWhite]) {
        return [NSColor colorWithCalibratedRed:250.0 / 255.0
                                         green:250.0 / 255.0
                                          blue:248.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemePorcelain]) {
        return [NSColor colorWithCalibratedRed:246.0 / 255.0
                                         green:246.0 / 255.0
                                          blue:248.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeMercury]) {
        return [NSColor colorWithCalibratedRed:232.0 / 255.0
                                         green:232.0 / 255.0
                                          blue:228.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeSilver]) {
        return [NSColor colorWithCalibratedRed:203.0 / 255.0
                                         green:203.0 / 255.0
                                          blue:198.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeTungsten]) {
        return [NSColor colorWithCalibratedRed:42.0 / 255.0
                                         green:42.0 / 255.0
                                          blue:40.0 / 255.0
                                         alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeBlack]) {
        return [NSColor colorWithCalibratedRed:15.0 / 255.0
                                         green:15.0 / 255.0
                                          blue:15.0 / 255.0
                                         alpha:alpha];
    }
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(view);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.94 : 0.09)
                                       alpha:alpha];
}

static NSColor *iTermWorkspaceChromePreviewBackgroundColorForView(NSView *view) {
    return iTermWorkspaceMainViewBackgroundColorForView(view, iTermWorkspaceAlphaForBaseAlpha(iTermWorkspaceMainViewUsesLightThemeForView(view) ? 0.985 : 0.97));
}

static const CGFloat iTermCompactProxyIconSize = 16;
static const CGFloat iTermCompactProxyIconLeftMargin = 4;
static const CGFloat iTermCompactProxyIconRightMargin = 2;

typedef struct {
    CGFloat top;
    CGFloat bottom;
} iTermDecorationHeights;

@class iTermWorkspaceSidecarView;
@class iTermWorkspaceMarkdownPreviewView;

@protocol iTermWorkspaceSidecarViewDelegate<NSObject>
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
        didClickFileWithPath:(NSString *)path
                 isDirectory:(BOOL)isDirectory;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
      didRequestMenuAction:(NSString *)action
                      path:(NSString *)path
               isDirectory:(BOOL)isDirectory;
- (void)workspaceSidecarViewDidRequestToggle:(iTermWorkspaceSidecarView *)sidecarView;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
 didRequestResizeByDeltaX:(CGFloat)deltaX;
- (void)workspaceSidecarViewDidFinishResize:(iTermWorkspaceSidecarView *)sidecarView;
- (void)workspaceSidecarViewDidChangeMode:(iTermWorkspaceSidecarView *)sidecarView;
- (void)workspaceSidecarViewDidRequestToggleExpanded:(iTermWorkspaceSidecarView *)sidecarView;
@end

@protocol iTermWorkspaceMarkdownPreviewViewDelegate<NSObject>
- (void)workspaceMarkdownPreviewViewDidRequestClose:(iTermWorkspaceMarkdownPreviewView *)previewView;
- (void)workspaceMarkdownPreviewViewDidRequestToggleFullscreen:(iTermWorkspaceMarkdownPreviewView *)previewView;
- (void)workspaceMarkdownPreviewView:(iTermWorkspaceMarkdownPreviewView *)previewView
               didRequestSaveContents:(NSString *)contents
                                toPath:(NSString *)path;
@end

@interface iTermRootTerminalView()<
    iTermTabBarControlViewDelegate,
    iTermDragHandleViewDelegate,
    iTermGenericStatusBarContainer,
    iTermStoplightHotboxDelegate,
    iTermTitlebarOverlayViewDelegate,
    iTermWorkspaceSidecarViewDelegate,
    iTermWorkspaceMarkdownPreviewViewDelegate>

@property(nonatomic, strong) PTYTabView *tabView;
@property(nonatomic, strong) iTermTabBarControlView *tabBarControl;
@property(nonatomic, strong) SolidColorView *divisionView;
@property(nonatomic, strong) iTermToolbeltView *toolbelt;
@property(nonatomic, strong) iTermWorkspaceRailView *workspaceRailView;
@property(nonatomic) CGFloat workspaceRailPreferredWidth;
@property(nonatomic, strong) iTermWorkspaceSidecarView *workspaceSidecarView;
@property(nonatomic, strong) iTermWorkspaceMarkdownPreviewView *workspaceMarkdownPreviewView;
@property(nonatomic, strong) NSButton *workspaceSidecarToggleButton;
// Floating glyph shown top-left of the main view when the left rail is
// collapsed, so the sidebar is never unreachable (Claude-style affordance).
@property(nonatomic, strong) NSButton *workspaceRailRevealButton;
@property(nonatomic) CGFloat workspaceSidecarPreferredWidth;
@property(nonatomic) CGFloat workspaceSidecarRestoreWidth;
@property(nonatomic) BOOL workspaceSidecarExpanded;
@property(nonatomic) BOOL workspaceSidecarWidthWasAutoAdjustedForBrowserMode;
@property(nonatomic, strong) iTermDragHandleView *verticalTabBarDragHandle;

- (void)synchronizeWorkspaceRailGeometry;

@end

NS_CLASS_AVAILABLE_MAC(10_14)
@interface iTermTabBarBacking : NSView<iTermTabBarControlViewContainer>
@property (nonatomic) BOOL hidesWhenTabBarHidden;
@property (nonatomic, readonly) NSVisualEffectView *visualEffectView;
@end

@implementation iTermTabBarBacking

- (instancetype)init {
    self = [super initWithFrame:NSMakeRect(0, 0, 100, 100)];
    if (self) {
        [self addWindowColorView];

        _visualEffectView = [[NSVisualEffectView alloc] initWithFrame:self.bounds];
        _visualEffectView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        NSVisualEffectState state = NSVisualEffectStateActive;
        if (![iTermAdvancedSettingsModel allowTabbarInTitlebarAccessoryBigSur]) {
            if (@available(macOS 10.16, *)) {
                state = NSVisualEffectStateFollowsWindowActiveState;
            }
        }
        _visualEffectView.state = state;

        _visualEffectView.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        _visualEffectView.material = NSVisualEffectMaterialTitlebar;
        [self addSubview:_visualEffectView];

        self.autoresizesSubviews = YES;
    }
    return self;
}

- (void)addWindowColorView {
    if (![iTermAdvancedSettingsModel allowTabbarInTitlebarAccessoryBigSur]) {
        if (@available(macOS 10.16, *)) {
            return;
        }
    }
    NSView *windowColorView = [[NSView alloc] initWithFrame:self.bounds];
    windowColorView.wantsLayer = YES;
    windowColorView.layer = [[CALayer alloc] init];
    windowColorView.layer.backgroundColor = [[NSColor windowBackgroundColor] CGColor];
    windowColorView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self addSubview:windowColorView];
}

- (void)tabBarControlViewWillHide:(BOOL)hidden {
    if (_hidesWhenTabBarHidden || !hidden) {
        [self setHidden:hidden];
    }
}

@end

static NSString *const iTermWorkspaceSidecarFileItemNameKey = @"name";
static NSString *const iTermWorkspaceSidecarFileItemPathKey = @"path";
static NSString *const iTermWorkspaceSidecarFileItemIsDirectoryKey = @"isDirectory";
static NSString *const iTermWorkspaceSidecarFileItemDepthKey = @"depth";
static NSString *const iTermWorkspaceSidecarFileItemExpandedKey = @"expanded";
static NSString *const iTermWorkspaceSidecarFileItemInertKey = @"inert";
static NSString *const iTermWorkspaceSidecarFileItemRootKey = @"root";
static NSString *const iTermWorkspaceSidecarFileItemContextSourceKindKey = @"contextSourceKind";
static NSString *const iTermWorkspaceSidecarFileItemContextSourceOriginKey = @"contextSourceOrigin";
static NSString *const iTermWorkspaceSidecarFileItemContextSourceLocatorKey = @"contextSourceLocator";
static NSString *const iTermWorkspaceSidecarFileItemContextSourceStateKey = @"contextSourceState";
static NSString *const iTermWorkspaceSidecarFileItemContextSourceAdmittedKey = @"contextSourceAdmitted";
static NSString *const iTermWorkspaceSidecarFileItemSectionHeaderKey = @"sectionHeader";
static NSString *const iTermWorkspaceSidecarFileItemGitStatusKey = @"gitStatus";
static NSString *const iTermWorkspaceSidecarMenuActionInsertPath = @"insertPath";
static NSString *const iTermWorkspaceSidecarMenuActionInsertRelativePath = @"insertRelativePath";
static NSString *const iTermWorkspaceSidecarMenuActionNewPlanArtifact = @"newPlanArtifact";
static NSString *const iTermWorkspaceSidecarMenuActionNewCanvasArtifact = @"newCanvasArtifact";
static NSString *const iTermWorkspaceSidecarMenuActionOpenSourceFolder = @"openSourceFolder";
static NSString *const iTermWorkspaceSidecarMenuActionRemoveCanvasArtifact = @"removeCanvasArtifact";

@interface iTermWorkspaceSidecarFileRow : NSControl
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *path;
@property(nonatomic) BOOL directory;
@property(nonatomic) BOOL expanded;
@property(nonatomic) BOOL inert;
@property(nonatomic) BOOL root;
@property(nonatomic, copy) NSString *contextSourceKind;
@property(nonatomic, copy) NSString *contextSourceOrigin;
@property(nonatomic, copy) NSString *contextSourceLocator;
@property(nonatomic, copy) NSString *contextSourceState;
@property(nonatomic) BOOL contextSourceAdmitted;
@property(nonatomic) NSInteger depth;
@property(nonatomic) BOOL fileSelected;
@property(nonatomic) BOOL hoverSuppressed;
@property(nonatomic) BOOL activatedByDoubleClick;
// Working-set row kinds. A section header renders a quiet uppercase eyebrow
// ("CHANGES", "BROWSE") instead of a file glyph. A git status ("modified",
// "added", "untracked", "deleted") renders a tinted change marker.
@property(nonatomic) BOOL sectionHeader;
@property(nonatomic, copy) NSString *gitStatus;
@end

@protocol iTermWorkspaceSidecarFileRowMenuProvider<NSObject>
- (NSMenu *)workspaceSidecarFileRow:(iTermWorkspaceSidecarFileRow *)row menuForEvent:(NSEvent *)event;
@end

@implementation iTermWorkspaceSidecarFileRow {
    BOOL _pressed;
    BOOL _hovered;
    BOOL _hoverSuppressed;
    NSTrackingArea *_trackingArea;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _title = @"";
        _path = @"";
        _contextSourceKind = @"";
        _contextSourceOrigin = @"";
        _contextSourceLocator = @"";
        _contextSourceState = @"";
        _gitStatus = @"";
        self.wantsLayer = YES;
        // During a sidecar width-drag each row's width changes every tick. Left-
        // anchor and stretch the cached layer instead of re-running -drawRect,
        // so Files resizes as smoothly as Context/Browser. The row content is
        // left-aligned, so stretching the (empty) right edge is invisible; a
        // crisp redraw happens on the next -setNeedsDisplay after the drag.
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
        self.layerContentsPlacement = NSViewLayerContentsPlacementLeft;
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (NSString *)contextSourceSummary {
    NSMutableArray<NSString *> *components = [NSMutableArray array];
    if (self.contextSourceKind.length) {
        [components addObject:self.contextSourceKind];
    }
    if (self.contextSourceOrigin.length) {
        [components addObject:self.contextSourceOrigin];
    }
    if (self.contextSourceState.length) {
        [components addObject:self.contextSourceState];
    }
    [components addObject:self.contextSourceAdmitted ? @"admitted" : @"not admitted"];
    return [components componentsJoinedByString:@" · "];
}

- (NSString *)contextSourceTooltip {
    NSString *locator = self.contextSourceLocator.length ? self.contextSourceLocator : self.path;
    NSString *summary = self.contextSourceSummary;
    if (locator.length && summary.length) {
        return [NSString stringWithFormat:@"%@\nContextSource: %@\nLocator: %@", self.title ?: @"", summary, locator];
    }
    return locator.length ? locator : self.title;
}

- (void)updateToolTip {
    self.toolTip = [self contextSourceTooltip];
}

- (void)setTitle:(NSString *)title {
    _title = [title ?: @"" copy];
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setPath:(NSString *)path {
    _path = [path ?: @"" copy];
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setContextSourceKind:(NSString *)contextSourceKind {
    _contextSourceKind = [contextSourceKind ?: @"" copy];
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setContextSourceOrigin:(NSString *)contextSourceOrigin {
    _contextSourceOrigin = [contextSourceOrigin ?: @"" copy];
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setContextSourceLocator:(NSString *)contextSourceLocator {
    _contextSourceLocator = [contextSourceLocator ?: @"" copy];
    [self updateToolTip];
}

- (void)setContextSourceState:(NSString *)contextSourceState {
    _contextSourceState = [contextSourceState ?: @"" copy];
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setContextSourceAdmitted:(BOOL)contextSourceAdmitted {
    _contextSourceAdmitted = contextSourceAdmitted;
    [self updateToolTip];
    [self setNeedsDisplay:YES];
}

- (void)setInert:(BOOL)inert {
    _inert = inert;
    [self setNeedsDisplay:YES];
}

- (void)setFileSelected:(BOOL)fileSelected {
    _fileSelected = fileSelected;
    [self setNeedsDisplay:YES];
}

- (void)setHoverSuppressed:(BOOL)hoverSuppressed {
    if (_hoverSuppressed == hoverSuppressed) {
        return;
    }
    _hoverSuppressed = hoverSuppressed;
    if (hoverSuppressed) {
        _hovered = NO;
        _pressed = NO;
    }
    [self setNeedsDisplay:YES];
}

- (BOOL)acceptsFirstResponder {
    return !self.inert;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                 options:(NSTrackingMouseEnteredAndExited |
                                                          NSTrackingActiveInKeyWindow |
                                                          NSTrackingInVisibleRect)
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)mouseEntered:(NSEvent *)event {
    if (self.inert || self.hoverSuppressed) {
        return;
    }
    _hovered = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseExited:(NSEvent *)event {
    _hovered = NO;
    _pressed = NO;
    [self setNeedsDisplay:YES];
}

- (void)mouseDown:(NSEvent *)event {
    if (self.inert) {
        return;
    }
    _pressed = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    if (self.inert) {
        return;
    }
    const BOOL shouldSendAction = _pressed && NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds);
    _pressed = NO;
    [self setNeedsDisplay:YES];
    if (shouldSendAction) {
        self.activatedByDoubleClick = (event.clickCount >= 2);
        [NSApp sendAction:self.action to:self.target from:self];
        self.activatedByDoubleClick = NO;
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    if (self.inert || !self.path.length) {
        return;
    }
    SEL selector = @selector(workspaceSidecarFileRow:menuForEvent:);
    if (![self.target respondsToSelector:selector]) {
        return;
    }
    NSMenu *menu = [(id<iTermWorkspaceSidecarFileRowMenuProvider>)self.target workspaceSidecarFileRow:self menuForEvent:event];
    if (menu) {
        [NSMenu popUpContextMenu:menu withEvent:event forView:self];
    }
}

- (BOOL)mouseIsCurrentlyInside {
    if (self.inert || self.hidden || !self.window || self.hoverSuppressed) {
        return NO;
    }
    NSPoint point = [self convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil];
    return NSPointInRect(point, self.bounds);
}

// Aurelian brass accent used for row selection — matches the Workspace Rail.
static NSColor *iTermSidecarFileRowBrass(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = [NSColor colorWithCalibratedRed:201.0 / 255.0
                                          green:163.0 / 255.0
                                           blue:90.0 / 255.0
                                          alpha:1.0];
    });
    return color;
}

// Kind-aware SF Symbol for a file row. Falls back to `doc` for unknown kinds
// so the grid stays visually consistent instead of empty.
static NSString *iTermSidecarFileGlyphForPath(NSString *path, NSString *kind) {
    if ([kind isEqualToString:@"canvas-artifact"]) return @"square.stack";
    if ([kind isEqualToString:@"design-model"]) return @"hexagon";
    if ([kind isEqualToString:@"plan"]) return @"list.bullet.rectangle";
    NSString *ext = path.pathExtension.lowercaseString;
    if ([ext isEqualToString:@"html"] || [ext isEqualToString:@"htm"]) return @"globe";
    if ([ext isEqualToString:@"json"] || [ext isEqualToString:@"yaml"] || [ext isEqualToString:@"yml"]) return @"curlybraces";
    if ([ext isEqualToString:@"md"] || [ext isEqualToString:@"markdown"] || [ext isEqualToString:@"txt"]) return @"doc.text";
    if ([ext isEqualToString:@"png"] || [ext isEqualToString:@"jpg"] || [ext isEqualToString:@"jpeg"] ||
        [ext isEqualToString:@"gif"] || [ext isEqualToString:@"webp"] || [ext isEqualToString:@"svg"] ||
        [ext isEqualToString:@"heic"] || [ext isEqualToString:@"tiff"]) return @"photo";
    if ([ext isEqualToString:@"swift"] || [ext isEqualToString:@"m"] || [ext isEqualToString:@"h"] ||
        [ext isEqualToString:@"c"] || [ext isEqualToString:@"cpp"] || [ext isEqualToString:@"py"] ||
        [ext isEqualToString:@"js"] || [ext isEqualToString:@"ts"]) return @"chevron.left.forwardslash.chevron.right";
    if ([ext isEqualToString:@"pdf"]) return @"doc.richtext";
    if ([ext isEqualToString:@"zip"] || [ext isEqualToString:@"tar"] || [ext isEqualToString:@"gz"]) return @"shippingbox";
    return @"doc";
}

- (void)drawRect:(NSRect)dirtyRect {
    // Static-cached paragraph style + fonts. These don't depend on theme, so
    // hoisting them out of the hot path saves the per-frame allocation churn
    // that made the Files pane feel less responsive than Context on resize.
    static NSParagraphStyle *truncStyle;
    static NSFont *titleFont;
    static NSFont *titleFontRoot;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.lineBreakMode = NSLineBreakByTruncatingTail;
        truncStyle = [ps copy];
        titleFont = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        titleFontRoot = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    });

    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const BOOL hovered = [self mouseIsCurrentlyInside];
    const BOOL pressed = _pressed && hovered;
    const BOOL selected = self.fileSelected && !self.inert;
    const BOOL emphasized = selected || pressed || hovered;

    // Section header ("Changes · N", "Open editors"): the shared eyebrow recipe
    // (mono, sentence case, no kern) dividing the working set. No glyph, no wash.
    if (self.sectionHeader) {
        static NSParagraphStyle *headerStyle;
        static NSFont *headerFont;
        static dispatch_once_t headerOnce;
        dispatch_once(&headerOnce, ^{
            NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
            ps.lineBreakMode = NSLineBreakByTruncatingTail;
            headerStyle = [ps copy];
            headerFont = [NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightMedium];
        });
        NSColor *headerColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.62]
                                          : [NSColor colorWithCalibratedWhite:1.0 alpha:0.42];
        NSDictionary *headerAttrs = @{
            NSForegroundColorAttributeName: headerColor,
            NSFontAttributeName: headerFont,
            NSParagraphStyleAttributeName: headerStyle,
        };
        const CGFloat headerRowH = NSHeight(self.bounds);
        NSRect headerFrame = NSMakeRect(10,
                                        floor((headerRowH - 12) / 2.0) + 1,
                                        MAX(0, NSWidth(self.bounds) - 18),
                                        12);
        [self.title drawInRect:headerFrame withAttributes:headerAttrs];
        return;
    }

    // Selection + hover wash: monochrome (neutral white/black), not brass. The
    // selected state simply reads a touch stronger than hover.
    if (emphasized && !self.inert) {
        NSRect backgroundFrame = NSInsetRect(self.bounds, 0, 2);
        CGFloat alpha;
        if (selected) {
            alpha = pressed ? 0.20 : (hovered ? 0.16 : 0.13);
        } else {
            alpha = pressed ? 0.12 : 0.06;
        }
        NSColor *backgroundColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:alpha];
        [backgroundColor setFill];
        [[NSBezierPath bezierPathWithRoundedRect:backgroundFrame xRadius:4 yRadius:4] fill];
    }

    // Working-set change row: a tinted status dot + path + right-aligned status
    // word. Renders instead of the tree glyph/hairlines, so it reads as the
    // session's changed surface rather than another branch of the file tree.
    if (self.gitStatus.length) {
        const CGFloat changeRowH = NSHeight(self.bounds);
        const CGFloat changeIndent = 2 + MAX(0, self.depth) * 12;
        NSColor *statusColor;
        NSString *statusWord;
        if ([self.gitStatus isEqualToString:@"added"]) {
            statusColor = lightTheme ? [NSColor colorWithCalibratedRed:0.24 green:0.52 blue:0.30 alpha:1.0]
                                     : [NSColor colorWithCalibratedRed:0.52 green:0.78 blue:0.55 alpha:1.0];
            statusWord = @"added";
        } else if ([self.gitStatus isEqualToString:@"untracked"]) {
            statusColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.42 alpha:0.85]
                                     : [NSColor colorWithCalibratedWhite:0.72 alpha:0.85];
            statusWord = @"untracked";
        } else if ([self.gitStatus isEqualToString:@"deleted"]) {
            statusColor = lightTheme ? [NSColor colorWithCalibratedRed:0.66 green:0.28 blue:0.24 alpha:1.0]
                                     : [NSColor colorWithCalibratedRed:0.84 green:0.46 blue:0.42 alpha:1.0];
            statusWord = @"deleted";
        } else {
            statusColor = iTermSidecarFileRowBrass();
            statusWord = @"modified";
        }

        const CGFloat dotSize = 6;
        NSRect dotRect = NSMakeRect(changeIndent + 2,
                                    floor((changeRowH - dotSize) / 2.0),
                                    dotSize,
                                    dotSize);
        [statusColor setFill];
        [[NSBezierPath bezierPathWithOvalInRect:dotRect] fill];

        static NSParagraphStyle *wordStyle;
        static NSParagraphStyle *nameStyle;
        static NSFont *wordFont;
        static dispatch_once_t changeOnce;
        dispatch_once(&changeOnce, ^{
            NSMutableParagraphStyle *rightClipStyle = [[NSMutableParagraphStyle alloc] init];
            rightClipStyle.alignment = NSTextAlignmentRight;
            rightClipStyle.lineBreakMode = NSLineBreakByClipping;
            wordStyle = [rightClipStyle copy];

            NSMutableParagraphStyle *middleStyle = [[NSMutableParagraphStyle alloc] init];
            middleStyle.lineBreakMode = NSLineBreakByTruncatingMiddle;
            nameStyle = [middleStyle copy];
            wordFont = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        });
        NSDictionary *wordAttrs = @{
            NSForegroundColorAttributeName: [statusColor colorWithAlphaComponent:0.9],
            NSFontAttributeName: wordFont,
            NSParagraphStyleAttributeName: wordStyle,
        };
        const CGFloat wordWidth = ceil([statusWord sizeWithAttributes:wordAttrs].width) + 2;
        NSRect wordFrame = NSMakeRect(MAX(0, NSWidth(self.bounds) - 8 - wordWidth),
                                      floor((changeRowH - 13) / 2.0),
                                      wordWidth,
                                      13);
        [statusWord drawInRect:wordFrame withAttributes:wordAttrs];

        NSColor *changeNameColor;
        if (selected) {
            changeNameColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98]
                                         : [NSColor colorWithCalibratedWhite:0.95 alpha:0.98];
        } else {
            changeNameColor = NSColor.labelColor;
        }
        NSDictionary *nameAttrs = @{
            NSForegroundColorAttributeName: changeNameColor,
            NSFontAttributeName: titleFont,
            NSParagraphStyleAttributeName: nameStyle,
        };
        const CGFloat nameX = changeIndent + 16;
        NSRect nameFrame = NSMakeRect(nameX,
                                      floor((changeRowH - 14) / 2.0),
                                      MAX(0, NSMinX(wordFrame) - nameX - 6),
                                      14);
        [self.title drawInRect:nameFrame withAttributes:nameAttrs];
        return;
    }

    NSColor *iconColor = nil;
    if (lightTheme) {
        iconColor = self.inert ? [NSColor colorWithCalibratedWhite:0.34 alpha:0.48] : [NSColor colorWithCalibratedWhite:0.22 alpha:0.68];
    } else {
        iconColor = self.inert ? NSColor.tertiaryLabelColor : NSColor.secondaryLabelColor;
    }
    NSColor *textColor = self.inert ? NSColor.tertiaryLabelColor : NSColor.labelColor;
    if ((hovered || selected) && !self.inert) {
        if (selected) {
            iconColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98] : NSColor.labelColor;
            textColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98]
                                   : [NSColor colorWithCalibratedWhite:0.96 alpha:0.98];
        } else {
            iconColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.16 alpha:0.86] : NSColor.labelColor;
        }
    }

    // Thin/micro single-line rows (Claude-Code concept): tighter indent step,
    // one glyph, one label. No right-hand badge, no second provenance line —
    // provenance now lives in the Console, not the file tree.
    const CGFloat indent = 2 + MAX(0, self.depth) * 12;
    const CGFloat chevronX = indent + 2;
    const CGFloat iconX = indent + 16;
    const CGFloat textX = indent + 37;
    const CGFloat rowH = NSHeight(self.bounds);
    const CGFloat iconSize = 15;

    if (self.directory) {
        if (!self.root) {
            [self drawDisclosureInRect:NSMakeRect(chevronX, floor((rowH - 9) / 2.0), 9, 9) color:iconColor expanded:self.expanded];
        }
        [self drawFolderIconInRect:NSMakeRect(iconX, floor((rowH - iconSize) / 2.0), iconSize, iconSize) color:iconColor];
    } else {
        NSString *symbol = iTermSidecarFileGlyphForPath(self.path, self.contextSourceKind);
        [self drawFileGlyphNamed:symbol inRect:NSMakeRect(iconX, floor((rowH - iconSize) / 2.0), iconSize, iconSize) color:iconColor];
    }

    NSDictionary *titleAttrs = @{
        NSForegroundColorAttributeName: textColor,
        NSFontAttributeName: self.root ? titleFontRoot : titleFont,
        NSParagraphStyleAttributeName: truncStyle,
    };
    NSRect textFrame = NSMakeRect(textX,
                                  floor((rowH - 14) / 2.0),
                                  MAX(0, NSWidth(self.bounds) - textX - 8),
                                  14);
    [self.title drawInRect:textFrame withAttributes:titleAttrs];
}

- (void)drawDisclosureInRect:(NSRect)rect color:(NSColor *)color expanded:(BOOL)expanded {
    if (self.inert) {
        return;
    }
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *transform = [NSAffineTransform transform];
    [transform translateXBy:NSMidX(rect) yBy:NSMidY(rect)];
    if (expanded) {
        [transform rotateByDegrees:90];
    }
    [transform translateXBy:-NSMidX(rect) yBy:-NSMidY(rect)];
    [transform concat];
    [self drawSymbolNamed:@"chevron.forward"
                   inRect:rect
                    color:color
                pointSize:10
                   weight:NSFontWeightMedium];
    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawFolderIconInRect:(NSRect)rect color:(NSColor *)color {
    [self drawSymbolNamed:@"folder.fill"
                   inRect:rect
                    color:color
                pointSize:15
                   weight:NSFontWeightRegular];
}

- (void)drawFileGlyphNamed:(NSString *)symbolName inRect:(NSRect)rect color:(NSColor *)color {
    [self drawSymbolNamed:symbolName
                   inRect:rect
                    color:color
                pointSize:14
                   weight:NSFontWeightRegular];
}

- (void)drawFileIconInRect:(NSRect)rect color:(NSColor *)color {
    // Kept for source compatibility with any legacy caller; new code uses
    // -drawFileGlyphNamed:inRect:color: with a kind-aware symbol.
    [self drawFileGlyphNamed:@"doc" inRect:rect color:color];
}

- (NSString *)cacheKeyForSymbolNamed:(NSString *)symbolName
                                size:(NSSize)size
                               color:(NSColor *)color
                           pointSize:(CGFloat)pointSize
                              weight:(NSFontWeight)weight {
    NSColor *resolvedColor = color ?: NSColor.labelColor;
    NSColor *rgbColor = [resolvedColor colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: resolvedColor;
    NSString *colorKey = rgbColor.description ?: @"color";
    @try {
        CGFloat red = 0;
        CGFloat green = 0;
        CGFloat blue = 0;
        CGFloat alpha = 1;
        [rgbColor getRed:&red green:&green blue:&blue alpha:&alpha];
        colorKey = [NSString stringWithFormat:@"%.4f,%.4f,%.4f,%.4f", red, green, blue, alpha];
    } @catch (NSException *exception) {
        colorKey = rgbColor.description ?: @"color";
    }
    return [NSString stringWithFormat:@"%@|%.1fx%.1f|%.1f|%.3f|%@",
                                      symbolName ?: @"",
                                      size.width,
                                      size.height,
                                      pointSize,
                                      weight,
                                      colorKey];
}

- (void)drawSymbolNamed:(NSString *)symbolName
                 inRect:(NSRect)rect
                  color:(NSColor *)color
              pointSize:(CGFloat)pointSize
                 weight:(NSFontWeight)weight {
    static NSMutableDictionary<NSString *, NSImage *> *symbolCache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        symbolCache = [[NSMutableDictionary alloc] init];
    });

    NSString *cacheKey = [self cacheKeyForSymbolNamed:symbolName
                                                size:rect.size
                                               color:color
                                           pointSize:pointSize
                                              weight:weight];
    NSImage *tinted = symbolCache[cacheKey];
    if (!tinted) {
        NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
        NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                                    weight:weight
                                                                                                     scale:NSImageSymbolScaleSmall];
        image = [image imageWithSymbolConfiguration:configuration] ?: image;
        iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
        tinted = [tintedImage imageTintedWithColor:color size:rect.size];
        if (tinted) {
            if (symbolCache.count > 256) {
                [symbolCache removeAllObjects];
            }
            symbolCache[cacheKey] = tinted;
        }
    }
    [tinted drawInRect:rect
              fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver
              fraction:1
        respectFlipped:YES
                 hints:nil];
}

@end

@interface iTermWorkspaceFloatingSidecarToggleButton : NSButton
@end

@implementation iTermWorkspaceFloatingSidecarToggleButton

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.bordered = NO;
    }
    return self;
}

// These buttons float directly over arbitrary terminal content — the reveal
// button sits at the top-left, exactly where a shell prompt begins once the
// rail is collapsed and the overlay conversion stopped reserving that space.
// A bare image-only NSButton has no backing, so its glyph visually merges
// with whatever text happens to be underneath. Paint an opaque chip first so
// the icon always reads as a floating control, never as a mark on the prompt.
- (void)drawRect:(NSRect)dirtyRect {
    NSBezierPath *chip = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:7 yRadius:7];
    [iTermWorkspaceMainViewBackgroundColorForView(self, iTermWorkspaceChromeBaseAlphaForView(self)) setFill];
    [chip fill];
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:(lightTheme ? 0.10 : 0.14)] setStroke];
    chip.lineWidth = 0.8;
    [chip stroke];
    [super drawRect:dirtyRect];
}

@end

@interface iTermWorkspaceSidecarEmptyEmblemView : NSView
@end

@implementation iTermWorkspaceSidecarEmptyEmblemView

- (BOOL)isFlipped {
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];

    const CGFloat width = NSWidth(self.bounds);
    const CGFloat centerX = floor(width / 2.0);
    const CGFloat layerWidth = MIN(58, width - 8);
    const CGFloat layerHeight = 25;
    const CGFloat layerX = floor(centerX - layerWidth / 2.0);

    [self drawWorkspaceLayerInRect:NSMakeRect(layerX, 29, layerWidth, layerHeight)
                             color:[NSColor colorWithCalibratedRed:0.33 green:0.52 blue:0.85 alpha:0.16]
                       strokeAlpha:0.24];
    [self drawWorkspaceLayerInRect:NSMakeRect(layerX, 20, layerWidth, layerHeight)
                             color:[NSColor colorWithCalibratedRed:0.34 green:0.78 blue:0.58 alpha:0.20]
                       strokeAlpha:0.26];
    [self drawWorkspaceLayerInRect:NSMakeRect(layerX, 11, layerWidth, layerHeight)
                             color:[NSColor colorWithCalibratedRed:0.38 green:0.58 blue:0.96 alpha:0.22]
                       strokeAlpha:0.30];
}

- (void)drawWorkspaceLayerInRect:(NSRect)rect color:(NSColor *)color strokeAlpha:(CGFloat)strokeAlpha {
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:8 yRadius:8];
    [color setFill];
    [path fill];

    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:(lightTheme ? strokeAlpha * 0.55 : strokeAlpha)] setStroke];
    path.lineWidth = 0.8;
    [path stroke];
}

@end

@interface iTermWorkspaceSidecarBrowserEmblemView : NSView
@end

@implementation iTermWorkspaceSidecarBrowserEmblemView

- (BOOL)isFlipped {
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];

    const CGFloat diameter = MAX(0, MIN(58, MIN(NSWidth(self.bounds), NSHeight(self.bounds)) - 8));
    const CGFloat x = floor((NSWidth(self.bounds) - diameter) / 2.0);
    const CGFloat y = floor((NSHeight(self.bounds) - diameter) / 2.0);
    NSRect globeRect = NSMakeRect(x, y, diameter, diameter);
    NSColor *strokeColor = [NSColor.secondaryLabelColor colorWithAlphaComponent:0.72];
    [strokeColor setStroke];

    NSBezierPath *outer = [NSBezierPath bezierPathWithOvalInRect:globeRect];
    outer.lineWidth = 3.0;
    [outer stroke];

    NSBezierPath *vertical = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(globeRect, diameter * 0.28, 0)];
    vertical.lineWidth = 2.2;
    [vertical stroke];

    NSBezierPath *equator = [NSBezierPath bezierPath];
    [equator moveToPoint:NSMakePoint(NSMinX(globeRect) + 4, NSMidY(globeRect))];
    [equator lineToPoint:NSMakePoint(NSMaxX(globeRect) - 4, NSMidY(globeRect))];
    equator.lineWidth = 2.2;
    [equator stroke];

    NSBezierPath *upper = [NSBezierPath bezierPath];
    [upper moveToPoint:NSMakePoint(NSMinX(globeRect) + 10, NSMidY(globeRect) - diameter * 0.20)];
    [upper curveToPoint:NSMakePoint(NSMaxX(globeRect) - 10, NSMidY(globeRect) - diameter * 0.20)
          controlPoint1:NSMakePoint(NSMidX(globeRect) - 12, NSMidY(globeRect) - diameter * 0.30)
          controlPoint2:NSMakePoint(NSMidX(globeRect) + 12, NSMidY(globeRect) - diameter * 0.30)];
    upper.lineWidth = 1.6;
    [upper stroke];

    NSBezierPath *lower = [NSBezierPath bezierPath];
    [lower moveToPoint:NSMakePoint(NSMinX(globeRect) + 10, NSMidY(globeRect) + diameter * 0.20)];
    [lower curveToPoint:NSMakePoint(NSMaxX(globeRect) - 10, NSMidY(globeRect) + diameter * 0.20)
          controlPoint1:NSMakePoint(NSMidX(globeRect) - 12, NSMidY(globeRect) + diameter * 0.30)
          controlPoint2:NSMakePoint(NSMidX(globeRect) + 12, NSMidY(globeRect) + diameter * 0.30)];
    lower.lineWidth = 1.6;
    [lower stroke];
}

@end

@interface iTermWorkspaceSidecarURLFieldCell : NSTextFieldCell
@end

@implementation iTermWorkspaceSidecarURLFieldCell

- (NSRect)centeredTextRectForBounds:(NSRect)rect {
    NSRect insetRect = NSInsetRect(rect, 12, 0);
    NSRect textRect = [super drawingRectForBounds:insetRect];
    NSSize textSize = [self cellSizeForBounds:insetRect];
    textRect.origin.y = NSMinY(insetRect) + floor((NSHeight(insetRect) - textSize.height) / 2.0);
    textRect.size.height = MIN(NSHeight(insetRect), ceil(textSize.height));
    return textRect;
}

- (NSRect)drawingRectForBounds:(NSRect)rect {
    return [self centeredTextRectForBounds:rect];
}

- (NSRect)editingRectForBounds:(NSRect)rect {
    return [self centeredTextRectForBounds:rect];
}

- (void)selectWithFrame:(NSRect)rect
                 inView:(NSView *)controlView
                 editor:(NSText *)textObj
               delegate:(id)delegate
                  start:(NSInteger)selStart
                 length:(NSInteger)selLength {
    [super selectWithFrame:[self centeredTextRectForBounds:rect]
                    inView:controlView
                    editor:textObj
                  delegate:delegate
                     start:selStart
                    length:selLength];
}

@end

@interface iTermWorkspaceSidecarBrowserTabButton : NSButton
@property(nonatomic) BOOL activeBrowserTab;
@property(nonatomic) SEL closeAction;
@end

@implementation iTermWorkspaceSidecarBrowserTabButton {
    BOOL _hovered;
    NSTrackingArea *_trackingArea;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.bordered = NO;
        self.refusesFirstResponder = YES;
    }
    return self;
}

- (void)setActiveBrowserTab:(BOOL)activeBrowserTab {
    _activeBrowserTab = activeBrowserTab;
    [self setNeedsDisplay:YES];
}

- (NSRect)browserTabIconRect {
    const CGFloat iconSize = 12;
    const CGFloat iconX = 10;
    const CGFloat iconY = floor((NSHeight(self.bounds) - iconSize) / 2.0);
    return NSMakeRect(iconX, iconY, iconSize, iconSize);
}

- (NSRect)browserTabCloseSymbolRect {
    NSRect iconRect = [self browserTabIconRect];
    const CGFloat closeSize = 7;
    return NSMakeRect(NSMidX(iconRect) - closeSize / 2.0,
                      NSMidY(iconRect) - closeSize / 2.0,
                      closeSize,
                      closeSize);
}

- (NSRect)browserTabCloseHitRect {
    return NSInsetRect([self browserTabIconRect], -6, -6);
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) {
        [self removeTrackingArea:_trackingArea];
    }
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                 options:(NSTrackingMouseEnteredAndExited |
                                                          NSTrackingActiveAlways |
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
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (self.closeAction && NSPointInRect(point, [self browserTabCloseHitRect])) {
        [NSApp sendAction:self.closeAction to:self.target from:self];
        return;
    }
    [super mouseDown:event];
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const CGFloat alpha = self.cell.isHighlighted ? 0.095 : (self.activeBrowserTab ? 0.075 : 0.030);
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5)
                                                         xRadius:7
                                                         yRadius:7];
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:alpha] setFill];
    [path fill];

    const CGFloat contentAlpha = _hovered ? (lightTheme ? 0.62 : 0.72) : (self.activeBrowserTab ? (lightTheme ? 0.78 : 0.88) : (lightTheme ? 0.46 : 0.52));
    NSString *symbolName = _hovered ? @"xmark" : @"globe";
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    const CGFloat symbolPointSize = _hovered ? 7 : 10;
    NSFontWeight symbolWeight = _hovered ? NSFontWeightUltraLight : NSFontWeightLight;
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:symbolPointSize
                                                                                                weight:symbolWeight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSSize symbolSize = _hovered ? NSMakeSize(7, 7) : NSMakeSize(12, 12);
    NSColor *contentColor = lightTheme ? NSColor.labelColor : NSColor.whiteColor;
    NSImage *tinted = [tintedImage imageTintedWithColor:[contentColor colorWithAlphaComponent:contentAlpha]
                                                   size:symbolSize];
    [tinted drawInRect:(_hovered ? [self browserTabCloseSymbolRect] : [self browserTabIconRect])
              fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver
              fraction:1
        respectFlipped:YES
                 hints:nil];

    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{ NSForegroundColorAttributeName: [contentColor colorWithAlphaComponent:(self.activeBrowserTab ? (lightTheme ? 0.86 : 0.92) : (lightTheme ? 0.52 : 0.58))],
                                  NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightLight],
                                  NSParagraphStyleAttributeName: style };
    NSString *title = self.title.length ? self.title : @"New tab";
    NSSize titleSize = [title sizeWithAttributes:attributes];
    NSRect iconRect = [self browserTabIconRect];
    const CGFloat titleX = NSMaxX(iconRect) + 6;
    const CGFloat titleY = floor((NSHeight(self.bounds) - titleSize.height) / 2.0) - 0.5;
    NSRect titleRect = NSMakeRect(titleX,
                                  titleY,
                                  MAX(0, NSWidth(self.bounds) - titleX - 8),
                                  ceil(titleSize.height));
    [title drawWithRect:titleRect
                options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine)
             attributes:attributes];
}

@end

@class iTermWorkspaceSidecarResizeHandleView;

@interface iTermWorkspaceSidecarFileListView : NSView
@end

@implementation iTermWorkspaceSidecarFileListView

- (BOOL)isFlipped {
    return YES;
}

// GPU-composite the file list so scroll and sidecar-resize match the
// smoothness of the Context and Browser panes. The parent view refreshes
// `layer.backgroundColor` from -updateWorkspaceChromeTheme whenever the
// theme changes; drawRect: is intentionally NOT overridden so AppKit skips
// the CPU redraw path on every scroll/resize tick.

@end

@interface iTermWorkspaceSidecarContextCardView : NSView
@end

@implementation iTermWorkspaceSidecarContextCardView

- (BOOL)isFlipped {
    return YES;
}

@end

@interface iTermWorkspaceSidecarWeakScriptMessageHandler : NSObject<WKScriptMessageHandler>
- (instancetype)initWithDelegate:(id<WKScriptMessageHandler>)delegate;
@end

@implementation iTermWorkspaceSidecarWeakScriptMessageHandler {
    __weak id<WKScriptMessageHandler> _delegate;
}

- (instancetype)initWithDelegate:(id<WKScriptMessageHandler>)delegate {
    self = [super init];
    if (self) {
        _delegate = delegate;
    }
    return self;
}

- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    [_delegate userContentController:userContentController didReceiveScriptMessage:message];
}

@end

#pragma mark - Shared markdown renderer

// Stateless-per-call markdown → attributed-string renderer. This is the
// hand-rolled parser that previously lived only on the floating preview view,
// lifted into a small class so the Sidecar Console and the preview panel render
// identically. Theme colors are injected so it matches whichever surface hosts
// it. Supported subset: ATX headings (#/##/###), - / * bullets, > blockquotes,
// ``` fenced code, inline **bold**/*italic*/`code`/[^footnote], and GFM task
// checkboxes (- [ ] / - [x]) normalized to ☐ / ☑ glyphs. Tables, nested and
// numbered lists, and links-as-links are not supported (rendered as text).
@interface iTermConsoleMarkdownRenderer : NSObject
- (instancetype)initWithLightTheme:(BOOL)lightTheme
                      primaryColor:(NSColor *)primaryColor
                    secondaryColor:(NSColor *)secondaryColor;
- (NSAttributedString *)attributedStringFromMarkdown:(NSString *)contents
                                    stripFrontmatter:(BOOL)stripFrontmatter;
@end

@implementation iTermConsoleMarkdownRenderer {
    BOOL _lightTheme;
    NSColor *_primaryColor;
    NSColor *_secondaryColor;
}

- (instancetype)initWithLightTheme:(BOOL)lightTheme
                      primaryColor:(NSColor *)primaryColor
                    secondaryColor:(NSColor *)secondaryColor {
    self = [super init];
    if (self) {
        _lightTheme = lightTheme;
        _primaryColor = primaryColor ?: NSColor.labelColor;
        _secondaryColor = secondaryColor ?: NSColor.secondaryLabelColor;
    }
    return self;
}

- (NSAttributedString *)attributedStringFromMarkdown:(NSString *)contents
                                    stripFrontmatter:(BOOL)stripFrontmatter {
    NSString *body = contents ?: @"";
    if (stripFrontmatter) {
        body = [self bodyByStrippingFrontmatter:body];
    }
    body = [self bodyByNormalizingCheckboxes:body];
    return [self attributedStringFromBody:body];
}

- (NSString *)bodyByStrippingFrontmatter:(NSString *)string {
    NSArray<NSString *> *lines = [string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    if (lines.count == 0 || ![lines.firstObject isEqualToString:@"---"]) {
        return string;
    }
    NSInteger closingIndex = -1;
    for (NSUInteger index = 1; index < lines.count; index++) {
        if ([lines[index] isEqualToString:@"---"]) {
            closingIndex = (NSInteger)index;
            break;
        }
    }
    if (closingIndex < 0 || closingIndex + 1 >= (NSInteger)lines.count) {
        return string;
    }
    NSUInteger bodyStartIndex = (NSUInteger)closingIndex + 1;
    while (bodyStartIndex < lines.count && [lines[bodyStartIndex] length] == 0) {
        bodyStartIndex++;
    }
    if (bodyStartIndex >= lines.count) {
        return @"";
    }
    NSArray<NSString *> *bodyLines = [lines subarrayWithRange:NSMakeRange(bodyStartIndex, lines.count - bodyStartIndex)];
    return [bodyLines componentsJoinedByString:@"\n"];
}

// Convert GFM task-list markers to checkbox glyphs the line parser renders as
// plain body text (- [ ] would otherwise show literal brackets).
- (NSString *)bodyByNormalizingCheckboxes:(NSString *)string {
    NSArray<NSString *> *lines = [string componentsSeparatedByString:@"\n"];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:lines.count];
    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *replacement = line;
        const BOOL unchecked = [trimmed hasPrefix:@"- [ ] "];
        const BOOL checked = [trimmed hasPrefix:@"- [x] "] || [trimmed hasPrefix:@"- [X] "];
        if (unchecked || checked) {
            NSRange leadRange = [line rangeOfString:@"- ["];
            NSString *lead = leadRange.location != NSNotFound ? [line substringToIndex:leadRange.location] : @"";
            NSString *rest = [trimmed substringFromIndex:6];
            replacement = [NSString stringWithFormat:@"%@%@ %@", lead, checked ? @"☑" : @"☐", rest];
        }
        [out addObject:replacement];
    }
    return [out componentsJoinedByString:@"\n"];
}

- (NSAttributedString *)attributedStringFromBody:(NSString *)contents {
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] init];
    NSArray<NSString *> *lines = [contents componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    BOOL inCodeBlock = NO;
    for (NSString *line in lines) {
        NSString *renderedLine = line ?: @"";
        NSDictionary<NSAttributedStringKey, id> *attributes = [self bodyAttributesWithIndent:0];
        NSString *trimmed = [renderedLine stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([trimmed hasPrefix:@"```"]) {
            inCodeBlock = !inCodeBlock;
            continue;
        }
        if (inCodeBlock) {
            attributes = [self codeAttributesWithBlock:YES];
        } else if ([renderedLine hasPrefix:@"### "]) {
            renderedLine = [renderedLine substringFromIndex:4];
            attributes = [self headingAttributesWithSize:16 weight:NSFontWeightSemibold spacingBefore:12];
        } else if ([renderedLine hasPrefix:@"## "]) {
            renderedLine = [renderedLine substringFromIndex:3];
            attributes = [self headingAttributesWithSize:20 weight:NSFontWeightSemibold spacingBefore:16];
        } else if ([renderedLine hasPrefix:@"# "]) {
            renderedLine = [renderedLine substringFromIndex:2];
            attributes = [self headingAttributesWithSize:26 weight:NSFontWeightBold spacingBefore:18];
        } else if ([trimmed hasPrefix:@"- "] || [trimmed hasPrefix:@"* "]) {
            const NSRange markerRange = [renderedLine rangeOfString:[trimmed substringToIndex:2]];
            if (markerRange.location != NSNotFound) {
                renderedLine = [renderedLine stringByReplacingCharactersInRange:markerRange withString:@"• "];
            }
            attributes = [self bodyAttributesWithIndent:22];
        } else if ([trimmed hasPrefix:@"> "]) {
            const NSRange markerRange = [renderedLine rangeOfString:[trimmed substringToIndex:2]];
            if (markerRange.location != NSNotFound) {
                renderedLine = [renderedLine stringByReplacingCharactersInRange:markerRange withString:@""];
            }
            attributes = [self quoteAttributes];
        }
        NSMutableAttributedString *lineString = [[NSMutableAttributedString alloc] initWithString:[renderedLine stringByAppendingString:@"\n"]
                                                                                      attributes:attributes];
        if (!inCodeBlock) {
            [self applyInlineAttributesToAttributedString:lineString];
        }
        [result appendAttributedString:lineString];
    }
    return result;
}

- (NSDictionary<NSAttributedStringKey, id> *)headingAttributesWithSize:(CGFloat)size
                                                               weight:(NSFontWeight)weight
                                                        spacingBefore:(CGFloat)spacingBefore {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.paragraphSpacingBefore = spacingBefore;
    style.paragraphSpacing = 8;
    style.lineSpacing = 2;
    return @{
        NSForegroundColorAttributeName: _primaryColor,
        NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight],
        NSParagraphStyleAttributeName: style
    };
}

- (NSDictionary<NSAttributedStringKey, id> *)bodyAttributesWithIndent:(CGFloat)indent {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.firstLineHeadIndent = indent;
    style.headIndent = indent;
    style.paragraphSpacing = 7;
    style.lineSpacing = 3;
    return @{
        NSForegroundColorAttributeName: _primaryColor,
        NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightRegular],
        NSParagraphStyleAttributeName: style
    };
}

- (NSDictionary<NSAttributedStringKey, id> *)quoteAttributes {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.firstLineHeadIndent = 16;
    style.headIndent = 16;
    style.paragraphSpacing = 8;
    style.lineSpacing = 3;
    return @{
        NSForegroundColorAttributeName: _secondaryColor,
        NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightRegular],
        NSParagraphStyleAttributeName: style
    };
}

- (NSDictionary<NSAttributedStringKey, id> *)codeAttributesWithBlock:(BOOL)block {
    NSMutableParagraphStyle *style = [[NSMutableParagraphStyle alloc] init];
    style.firstLineHeadIndent = block ? 12 : 0;
    style.headIndent = block ? 12 : 0;
    style.paragraphSpacing = block ? 3 : 0;
    return @{
        NSForegroundColorAttributeName: _lightTheme ? [NSColor colorWithCalibratedRed:0.55 green:0.31 blue:0.22 alpha:1] : [NSColor colorWithCalibratedRed:0.83 green:0.58 blue:0.50 alpha:1],
        NSBackgroundColorAttributeName: [NSColor colorWithCalibratedWhite:(_lightTheme ? 0 : 1) alpha:(_lightTheme ? 0.055 : 0.10)],
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular],
        NSParagraphStyleAttributeName: style
    };
}

- (void)applyInlineAttributesToAttributedString:(NSMutableAttributedString *)attributedString {
    [self applyFootnoteReferenceAttributesToAttributedString:attributedString];
    [self applyInlineFontTrait:NSBoldFontMask
                       pattern:@"\\*\\*([^*\\n]+)\\*\\*"
            toAttributedString:attributedString
        openingDelimiterLength:2
        closingDelimiterLength:2];
    [self applyInlineFontTrait:NSItalicFontMask
                       pattern:@"(?<!\\*)\\*([^*\\n]+)\\*(?!\\*)"
            toAttributedString:attributedString
        openingDelimiterLength:1
        closingDelimiterLength:1];
    [self applyInlineCodeAttributesToAttributedString:attributedString];
}

- (void)applyFootnoteReferenceAttributesToAttributedString:(NSMutableAttributedString *)attributedString {
    NSString *string = attributedString.string ?: @"";
    NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:@"\\[\\^([^\\]]+)\\]"
                                                                                 options:0
                                                                                   error:nil];
    NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:string
                                                                   options:0
                                                                     range:NSMakeRange(0, string.length)];
    NSDictionary<NSAttributedStringKey, id> *attributes = @{
        NSForegroundColorAttributeName: _secondaryColor,
        NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightMedium],
        NSBaselineOffsetAttributeName: @3
    };
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        if (match.range.location == NSNotFound || NSMaxRange(match.range) > attributedString.length) {
            continue;
        }
        NSRange identifierRange = [match rangeAtIndex:1];
        if (identifierRange.location == NSNotFound || NSMaxRange(identifierRange) > attributedString.length) {
            continue;
        }
        NSString *identifier = [attributedString.string substringWithRange:identifierRange] ?: @"";
        NSString *replacement = [NSString stringWithFormat:@"[%@]", identifier];
        [attributedString replaceCharactersInRange:match.range withString:replacement];
        [attributedString addAttributes:attributes range:NSMakeRange(match.range.location, replacement.length)];
    }
}

- (void)applyInlineFontTrait:(NSFontTraitMask)fontTrait
                     pattern:(NSString *)pattern
          toAttributedString:(NSMutableAttributedString *)attributedString
      openingDelimiterLength:(NSUInteger)openingDelimiterLength
      closingDelimiterLength:(NSUInteger)closingDelimiterLength {
    NSString *string = attributedString.string ?: @"";
    NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                                 options:0
                                                                                   error:nil];
    NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:string
                                                                   options:0
                                                                     range:NSMakeRange(0, string.length)];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        if (match.range.location == NSNotFound || NSMaxRange(match.range) > attributedString.length) {
            continue;
        }
        NSRange contentRange = [match rangeAtIndex:1];
        if (contentRange.location == NSNotFound || NSMaxRange(contentRange) > attributedString.length) {
            continue;
        }
        NSFont *font = [attributedString attribute:NSFontAttributeName
                                           atIndex:contentRange.location
                                    effectiveRange:nil];
        NSFont *convertedFont = font ? [NSFontManager.sharedFontManager convertFont:font toHaveTrait:fontTrait] : nil;
        if (!convertedFont) {
            convertedFont = [NSFont systemFontOfSize:13 weight:(fontTrait == NSBoldFontMask ? NSFontWeightSemibold : NSFontWeightRegular)];
        }
        [attributedString deleteCharactersInRange:NSMakeRange(NSMaxRange(contentRange), closingDelimiterLength)];
        [attributedString deleteCharactersInRange:NSMakeRange(match.range.location, openingDelimiterLength)];
        [attributedString addAttribute:NSFontAttributeName
                                 value:convertedFont
                                 range:NSMakeRange(match.range.location, contentRange.length)];
    }
}

- (void)applyInlineCodeAttributesToAttributedString:(NSMutableAttributedString *)attributedString {
    NSString *string = attributedString.string ?: @"";
    NSRegularExpression *expression = [NSRegularExpression regularExpressionWithPattern:@"`([^`\\n]+)`"
                                                                                 options:0
                                                                                   error:nil];
    NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:string
                                                                   options:0
                                                                     range:NSMakeRange(0, string.length)];
    NSDictionary<NSAttributedStringKey, id> *attributes = [self codeAttributesWithBlock:NO];
    for (NSTextCheckingResult *match in matches.reverseObjectEnumerator) {
        if (match.range.location == NSNotFound || NSMaxRange(match.range) > attributedString.length) {
            continue;
        }
        NSRange contentRange = [match rangeAtIndex:1];
        if (contentRange.location == NSNotFound || NSMaxRange(contentRange) > attributedString.length) {
            continue;
        }
        [attributedString deleteCharactersInRange:NSMakeRange(NSMaxRange(contentRange), 1)];
        [attributedString deleteCharactersInRange:NSMakeRange(match.range.location, 1)];
        [attributedString addAttributes:attributes range:NSMakeRange(match.range.location, contentRange.length)];
    }
}

@end

#pragma mark - Console lens descriptors

// The Console renders one document model through four work-mode "lenses" keyed
// by the artifact's `artifact_type` frontmatter. The lens only changes header
// chrome — eyebrow text, SF-symbol glyph, and accent color. Unknown types get a
// generic "CONSOLE" lens so an artifact always renders (never falls back to the
// provenance empty state). Adding a lens is one entry here.
typedef struct {
    NSString *eyebrow;
    NSString *glyph;   // SF Symbol name
    NSColor *accent;
} iTermConsoleLensDescriptor;

static iTermConsoleLensDescriptor iTermConsoleLensDescriptorForArtifactType(NSString *artifactType) {
    NSString *type = artifactType.length ? artifactType : @"";
    if ([type isEqualToString:@"PlanArtifact"]) {
        return (iTermConsoleLensDescriptor){ @"Plan", @"checklist",
            [NSColor colorWithCalibratedRed:201.0 / 255.0 green:163.0 / 255.0 blue:90.0 / 255.0 alpha:1.0] };
    }
    if ([type isEqualToString:@"DebugArtifact"]) {
        return (iTermConsoleLensDescriptor){ @"Debug", @"ladybug",
            [NSColor colorWithCalibratedRed:206.0 / 255.0 green:112.0 / 255.0 blue:92.0 / 255.0 alpha:1.0] };
    }
    if ([type isEqualToString:@"LearnArtifact"]) {
        return (iTermConsoleLensDescriptor){ @"Learn", @"book",
            [NSColor colorWithCalibratedRed:120.0 / 255.0 green:170.0 / 255.0 blue:110.0 / 255.0 alpha:1.0] };
    }
    if ([type isEqualToString:@"ResearchArtifact"]) {
        return (iTermConsoleLensDescriptor){ @"Research", @"magnifyingglass",
            [NSColor colorWithCalibratedRed:110.0 / 255.0 green:150.0 / 255.0 blue:210.0 / 255.0 alpha:1.0] };
    }
    // Generic Console lens for any other artifact_type (still renders).
    return (iTermConsoleLensDescriptor){ @"Console", @"text.alignleft",
        [NSColor colorWithCalibratedRed:201.0 / 255.0 green:163.0 / 255.0 blue:90.0 / 255.0 alpha:1.0] };
}

@interface iTermWorkspaceSidecarView : NSView<NSTextFieldDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, NSMenuDelegate, iTermSidecarBrowserAdapterDelegate>
@property(nonatomic, assign, nullable) id<iTermWorkspaceSidecarViewDelegate> delegate;
@property(nonatomic, copy) NSString *workspaceName;
@property(nonatomic, copy) NSString *directory;
@property(nonatomic, copy) NSArray<NSDictionary *> *fileItems;
@property(nonatomic, copy) NSString *selectedFilePath;
@property(nonatomic) NSInteger selectedModeIndex;
@property(nonatomic) BOOL panelExpanded;
// Push the active work-mode artifact into the Console (mode 0). Pass a nil path
// to clear it and fall back to the provenance empty state.
- (void)setActiveArtifactPath:(NSString *)path
                     contents:(NSString *)contents
                         type:(NSString *)type
                       status:(NSString *)status
                        title:(NSString *)title;
- (void)scrollFileListToTopAfterNextLayout;
- (void)openHTMLFileInBrowserAtPath:(NSString *)path;
- (void)openDesignLabApplicationInSidecar;
- (NSImage *)sidecarPanelImageExpanded:(BOOL)expanded description:(NSString *)description;
- (void)resizeHandleDidDragByDeltaX:(CGFloat)deltaX;
- (void)resizeHandleDidFinishDragging;
@end

@interface iTermWorkspaceSidecarResizeHandleView : NSView
@property(nonatomic, assign) iTermWorkspaceSidecarView *sidecarView;
@end

@implementation iTermWorkspaceSidecarResizeHandleView {
    CGFloat _lastDragLocationX;
    BOOL _dragging;
}

- (void)resetCursorRects {
    [super resetCursorRects];
    [self addCursorRect:self.bounds cursor:[NSCursor resizeLeftRightCursor]];
}

- (void)mouseDown:(NSEvent *)event {
    _dragging = YES;
    _lastDragLocationX = [NSEvent mouseLocation].x;
    [[NSCursor resizeLeftRightCursor] set];
    [self setNeedsDisplay:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_dragging) {
        return;
    }
    const CGFloat x = [NSEvent mouseLocation].x;
    const CGFloat deltaX = x - _lastDragLocationX;
    _lastDragLocationX = x;
    [self.sidecarView resizeHandleDidDragByDeltaX:deltaX];
}

- (void)mouseUp:(NSEvent *)event {
    _dragging = NO;
    [self.sidecarView resizeHandleDidFinishDragging];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];

    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const CGFloat height = NSHeight(self.bounds);
    const CGFloat scale = MAX(1, self.window.backingScaleFactor);
    const CGFloat hairlineWidth = 1.0 / scale;
    [[NSColor.separatorColor colorWithAlphaComponent:(lightTheme ? 0.075 : 0.12)] setFill];
    NSRectFill(NSMakeRect(0, 0, hairlineWidth, height));
}

@end

@implementation iTermWorkspaceSidecarView {
    NSTextField *_titleLabel;
    NSTextField *_subtitleLabel;
    NSTextField *_directoryLabel;
    NSButton *_expandButton;
    NSButton *_toggleButton;
    NSButton *_sourceOpenFolderButton;
    NSSegmentedControl *_modeControl;
    iTermWorkspaceSidecarResizeHandleView *_resizeHandleView;
    iTermWorkspaceSidecarEmptyEmblemView *_emptyEmblemView;
    iTermWorkspaceSidecarBrowserEmblemView *_browserEmblemView;
    NSTextField *_emptyTitleLabel;
    NSTextField *_emptyDetailLabel;
    iTermWorkspaceSidecarContextCardView *_contextCardView;
    NSTextField *_contextEyebrowLabel;
    NSTextField *_contextSourceTitleLabel;
    NSTextField *_contextSourcePathLabel;
    NSTextField *_contextOriginLabel;
    NSTextField *_contextAdmissionLabel;
    NSTextField *_contextBoundaryLabel;
    // Console (mode 0 when a work-mode artifact is active): a scrollable rendered
    // Plan/Debug/Learn/Research document. The _context* labels above remain the
    // provenance empty state shown when no artifact is present.
    NSScrollView *_consoleScrollView;
    NSTextView *_consoleTextView;
    NSTextField *_consoleEyebrowLabel;
    NSTextField *_consoleTitleLabel;
    NSTextField *_consoleStatusLabel;
    NSString *_activeArtifactPath;
    NSString *_activeArtifactContents;
    NSString *_activeArtifactType;
    NSString *_activeArtifactStatus;
    NSString *_activeArtifactTitle;
    NSButton *_browserTabButton;
    NSButton *_browserAddTabButton;
    NSButton *_browserBackButton;
    NSButton *_browserForwardButton;
    NSButton *_browserReloadButton;
    NSButton *_browserMenuButton;
    NSTextField *_browserURLField;
    NSTextField *_browserServersTitleLabel;
    NSTextField *_browserServersDetailLabel;
    NSButton *_browserShowAllButton;
    WKWebView *_browserWebView;
    BOOL _browserHasLoadedRequest;
    NSMutableArray<WKWebView *> *_browserWebViews;
    NSMutableArray<NSButton *> *_browserTabButtons;
    NSMutableArray<NSNumber *> *_browserTabHasLoadedRequests;
    NSInteger _activeBrowserTabIndex;
    // Aurelian sidecar browser adapter: wraps each browser tab's WKWebView
    // with an iTermBrowserManager instance, giving the sidecar the same
    // iterm2-about: scheme routing (bookmarks / history / settings) that the
    // retired main-view browser used.
    iTermSidecarBrowserAdapter *_browserAdapter;
    NSScrollView *_fileScrollView;
    NSView *_fileListView;
    NSMutableArray<iTermWorkspaceSidecarFileRow *> *_fileRows;
    BOOL _fileListHoverSuppressed;
    BOOL _shouldScrollFileListToTopAfterLayout;
    NSMutableArray<NSDictionary<NSString *, id> *> *_browserFavorites;
    NSMutableArray<NSButton *> *_browserFavoriteButtons;
    NSButton *_browserAddFavoriteButton;
    NSButton *_browserFavoritesMenuButton;
    NSButton *_browserAppleTVButton;
    WKWebView *_designLabSidecarWebView;
    WKWebView *_designLabExtractionWebView;
    iTermWorkspaceSidecarWeakScriptMessageHandler *_designLabScriptMessageHandler;
    NSURL *_designLabExtractionSourceURL;
    NSString *_designLabExtractionScript;
    BOOL _designLabSidecarWebViewLoaded;
}

- (NSAttributedString *)browserChromeTitle:(NSString *)title
                                     alpha:(CGFloat)alpha
                                    weight:(NSFontWeight)weight
                                      size:(CGFloat)size {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *textColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0.10 : 1)
                                                     alpha:alpha];
    return [[NSAttributedString alloc] initWithString:title ?: @""
                                           attributes:@{ NSForegroundColorAttributeName: textColor,
                                                         NSFontAttributeName: [NSFont systemFontOfSize:size weight:weight] }];
}

- (NSImage *)browserChromeSymbolNamed:(NSString *)symbolName
                            pointSize:(CGFloat)pointSize
                               weight:(NSFontWeight)weight
                                color:(NSColor *)color {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                                weight:weight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    return [tintedImage imageTintedWithColor:color size:NSMakeSize(14, 14)];
}

- (NSImage *)sidecarModeSymbolNamed:(NSString *)symbolName description:(NSString *)description {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:description];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:12
                                                                                                weight:NSFontWeightLight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    image.template = YES;
    return image;
}

- (NSColor *)sidecarPanelGlyphColor {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.12 : 1)
                                       alpha:(lightTheme ? 0.64 : 0.70)];
}

- (NSImage *)sidecarPanelImageExpanded:(BOOL)expanded description:(NSString *)description {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(14, 14)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    NSColor *ink = [self sidecarPanelGlyphColor];
    NSColor *fill = [ink colorWithAlphaComponent:0.16];
    NSRect outlineRect = NSMakeRect(2.5, 2.5, 9, 9);
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect
                                                            xRadius:1.8
                                                            yRadius:1.8];
    outline.lineWidth = 1.15;
    [ink setStroke];
    [outline stroke];

    const CGFloat dividerX = expanded ? 5.5 : 8.5;
    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(dividerX, 3.4)];
    [divider lineToPoint:NSMakePoint(dividerX, 10.6)];
    divider.lineWidth = 1.05;
    [divider stroke];

    NSRect panelRect = expanded ? NSMakeRect(5.9, 3.7, 4.2, 6.6) : NSMakeRect(8.9, 3.7, 1.2, 6.6);
    [fill setFill];
    NSRectFillUsingOperation(panelRect, NSCompositingOperationSourceOver);

    [image unlockFocus];
    return image;
}

- (NSImage *)sidecarPanelArrowImageExpanded:(BOOL)expanded description:(NSString *)description {
    NSString *symbolName = expanded ? @"arrow.down.right.and.arrow.up.left" : @"arrow.up.left.and.arrow.down.right";
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:description];
    if (!image) {
        return nil;
    }
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:13
                                                                                                weight:NSFontWeightRegular
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSImage *result = [tintedImage imageTintedWithColor:[self sidecarPanelGlyphColor]
                                                   size:NSMakeSize(14, 14)];
    result.template = NO;
    result.accessibilityDescription = description;
    return result;
}

- (void)updateExpandButton {
    NSString *description = self.panelExpanded ? @"Restore panel width" : @"Expand panel";
    _expandButton.toolTip = description;
    NSImage *image = [self sidecarPanelArrowImageExpanded:self.panelExpanded description:description];
    if (image) {
        _expandButton.image = image;
        _expandButton.imagePosition = NSImageOnly;
        _expandButton.title = @"";
    } else {
        _expandButton.image = nil;
        _expandButton.imagePosition = NSNoImage;
        _expandButton.title = self.panelExpanded ? @"⇱" : @"⇲";
    }
}

- (void)updateToggleButtonIcon {
    NSString *description = @"Hide Workspace Sidecar";
    _toggleButton.toolTip = description;
    _toggleButton.image = [self sidecarPanelImageExpanded:NO description:description];
    _toggleButton.imagePosition = NSImageOnly;
    _toggleButton.title = @"";
}

- (NSColor *)sourceOpenFolderGlyphColor {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    return lightTheme ?
            [NSColor colorWithCalibratedRed:0.58 green:0.45 blue:0.16 alpha:0.86] :
            [NSColor colorWithCalibratedRed:0.78 green:0.70 blue:0.44 alpha:0.92];
}

- (void)updateSourceOpenFolderButtonIcon {
    NSString *description = @"Open Folder";
    NSImage *image = [self browserChromeSymbolNamed:@"folder.badge.plus"
                                          pointSize:12
                                             weight:NSFontWeightRegular
                                              color:[self sourceOpenFolderGlyphColor]];
    if (!image) {
        image = [self browserChromeSymbolNamed:@"folder"
                                     pointSize:12
                                        weight:NSFontWeightRegular
                                         color:[self sourceOpenFolderGlyphColor]];
    }
    image.accessibilityDescription = description;
    _sourceOpenFolderButton.image = image;
    _sourceOpenFolderButton.imagePosition = NSImageLeft;
}

- (void)configureBrowserWebViewConfiguration:(WKWebViewConfiguration *)browserConfiguration {
    if (!browserConfiguration.websiteDataStore) {
        browserConfiguration.websiteDataStore = [WKWebsiteDataStore defaultDataStore];
    }
    if (!browserConfiguration.preferences) {
        browserConfiguration.preferences = [[WKPreferences alloc] init];
    }
    browserConfiguration.preferences.javaScriptCanOpenWindowsAutomatically = YES;
    browserConfiguration.allowsAirPlayForMediaPlayback = YES;
    if (@available(macOS 10.12, *)) {
        browserConfiguration.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    }

    @try {
        [browserConfiguration.preferences setValue:@YES forKey:@"fullScreenEnabled"];
    } @catch (NSException *exception) {
        // Some WebKit builds do not expose this preference. The rest of the
        // browser should remain functional even if native fullscreen cannot be
        // enabled on that runtime.
    }
}

- (WKWebViewConfiguration *)newBrowserWebViewConfiguration {
    WKWebViewConfiguration *browserConfiguration = [[WKWebViewConfiguration alloc] init];
    [self configureBrowserWebViewConfiguration:browserConfiguration];
    return browserConfiguration;
}

- (NSString *)browserCustomUserAgent {
    NSString *safariVersion = nil;
    NSBundle *safariBundle = [NSBundle bundleWithPath:@"/Applications/Safari.app"];
    id bundleVersion = safariBundle.infoDictionary[@"CFBundleShortVersionString"];
    if ([bundleVersion isKindOfClass:NSString.class]) {
        safariVersion = bundleVersion;
    }
    if (!safariVersion.length) {
        safariVersion = @"16.4";
    }
    return [NSString stringWithFormat:@"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/%@ Safari/605.1.15", safariVersion];
}

- (WKWebView *)newBrowserWebViewWithConfiguration:(WKWebViewConfiguration *)configuration {
    WKWebViewConfiguration *browserConfiguration = configuration ?: [self newBrowserWebViewConfiguration];
    [self configureBrowserWebViewConfiguration:browserConfiguration];
    WKWebView *webView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:browserConfiguration];
    webView.customUserAgent = [self browserCustomUserAgent];
    webView.navigationDelegate = self;
    webView.UIDelegate = self;
    webView.hidden = YES;
    return webView;
}

- (WKWebView *)newBrowserWebView {
    return [self newBrowserWebViewWithConfiguration:nil];
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceChromeThemeDidChangeNotification
                                                 object:nil];
        self.layer.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(iTermWorkspaceChromeBaseAlphaForView(self))).CGColor;

        _titleLabel = [NSTextField newLabelStyledTextField];
        _titleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _titleLabel.textColor = NSColor.labelColor;
        [self addSubview:_titleLabel];

        _subtitleLabel = [NSTextField newLabelStyledTextField];
        _subtitleLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        _subtitleLabel.textColor = NSColor.secondaryLabelColor;
        [self addSubview:_subtitleLabel];

        _directoryLabel = [NSTextField newLabelStyledTextField];
        _directoryLabel.font = [NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular];
        _directoryLabel.textColor = NSColor.tertiaryLabelColor;
        _directoryLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self addSubview:_directoryLabel];

        _expandButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _expandButton.bezelStyle = NSBezelStyleTexturedRounded;
        _expandButton.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        _expandButton.refusesFirstResponder = YES;
        _expandButton.target = self;
        _expandButton.action = @selector(expandButtonDidClick:);
        [self updateExpandButton];
        [self addSubview:_expandButton];

        _toggleButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _toggleButton.bezelStyle = NSBezelStyleTexturedRounded;
        _toggleButton.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        _toggleButton.refusesFirstResponder = YES;
        _toggleButton.target = self;
        _toggleButton.action = @selector(toggleButtonDidClick:);
        [self updateToggleButtonIcon];
        [self addSubview:_toggleButton];

        _sourceOpenFolderButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _sourceOpenFolderButton.title = @"Open…";
        _sourceOpenFolderButton.bezelStyle = NSBezelStyleTexturedRounded;
        _sourceOpenFolderButton.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
        _sourceOpenFolderButton.refusesFirstResponder = YES;
        _sourceOpenFolderButton.target = self;
        _sourceOpenFolderButton.action = @selector(sourceOpenFolderButtonDidClick:);
        _sourceOpenFolderButton.toolTip = @"Open Sidecar source folder";
        [self updateSourceOpenFolderButtonIcon];
        [self addSubview:_sourceOpenFolderButton];


        // Sidecar modes: Context · Web · Design. Files lives on the left rail.
        _modeControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        _modeControl.segmentCount = 3;
        [_modeControl setLabel:@"" forSegment:0];
        [_modeControl setLabel:@"" forSegment:1];
        [_modeControl setLabel:@"" forSegment:2];
        [_modeControl setImage:[self sidecarModeSymbolNamed:@"text.alignleft" description:@"Context"] forSegment:0];
        [_modeControl setImage:[self sidecarModeSymbolNamed:@"globe" description:@"Web"] forSegment:1];
        [_modeControl setImage:[self sidecarModeSymbolNamed:@"paintpalette" description:@"Design"] forSegment:2];
        [_modeControl setToolTip:@"Context" forSegment:0];
        [_modeControl setToolTip:@"Web" forSegment:1];
        [_modeControl setToolTip:@"Design" forSegment:2];
        [_modeControl setWidth:42 forSegment:0];
        [_modeControl setWidth:42 forSegment:1];
        [_modeControl setWidth:42 forSegment:2];
        _modeControl.controlSize = NSControlSizeSmall;
        _modeControl.selectedSegment = 0;
        _modeControl.refusesFirstResponder = YES;
        _modeControl.target = self;
        _modeControl.action = @selector(modeControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _modeControl.segmentStyle = NSSegmentStyleRounded;
        }
        [self addSubview:_modeControl];

        _resizeHandleView = [[iTermWorkspaceSidecarResizeHandleView alloc] initWithFrame:NSZeroRect];
        _resizeHandleView.sidecarView = self;
        [self addSubview:_resizeHandleView];

        _emptyEmblemView = [[iTermWorkspaceSidecarEmptyEmblemView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_emptyEmblemView];

        _browserEmblemView = [[iTermWorkspaceSidecarBrowserEmblemView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_browserEmblemView];

        _emptyTitleLabel = [NSTextField newLabelStyledTextField];
        _emptyTitleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _emptyTitleLabel.textColor = NSColor.labelColor;
        _emptyTitleLabel.alignment = NSTextAlignmentCenter;
        [self addSubview:_emptyTitleLabel];

        _emptyDetailLabel = [NSTextField newLabelStyledTextField];
        _emptyDetailLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
        _emptyDetailLabel.textColor = NSColor.secondaryLabelColor;
        _emptyDetailLabel.alignment = NSTextAlignmentCenter;
        _emptyDetailLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _emptyDetailLabel.usesSingleLineMode = NO;
        [self addSubview:_emptyDetailLabel];

        _contextCardView = [[iTermWorkspaceSidecarContextCardView alloc] initWithFrame:NSZeroRect];
        _contextCardView.wantsLayer = YES;
        _contextCardView.layer.cornerRadius = 9;
        [self addSubview:_contextCardView];

        _contextEyebrowLabel = [NSTextField newLabelStyledTextField];
        // One eyebrow recipe (sidebar + sidecar): mono 10 Medium, sentence case.
        _contextEyebrowLabel.font = [NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightMedium];
        [_contextCardView addSubview:_contextEyebrowLabel];

        _contextSourceTitleLabel = [NSTextField newLabelStyledTextField];
        _contextSourceTitleLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        [_contextCardView addSubview:_contextSourceTitleLabel];

        _contextSourcePathLabel = [NSTextField newLabelStyledTextField];
        _contextSourcePathLabel.font = [NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular];
        _contextSourcePathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_contextCardView addSubview:_contextSourcePathLabel];

        _contextOriginLabel = [NSTextField newLabelStyledTextField];
        _contextOriginLabel.font = [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightRegular];
        [_contextCardView addSubview:_contextOriginLabel];

        _contextAdmissionLabel = [NSTextField newLabelStyledTextField];
        _contextAdmissionLabel.font = [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightRegular];
        [_contextCardView addSubview:_contextAdmissionLabel];

        _contextBoundaryLabel = [NSTextField newLabelStyledTextField];
        _contextBoundaryLabel.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightRegular];
        _contextBoundaryLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _contextBoundaryLabel.usesSingleLineMode = NO;
        [_contextCardView addSubview:_contextBoundaryLabel];

        // Console (mode 0 with an active artifact): lens eyebrow + title + status
        // pill above a scrollable rendered document.
        _consoleEyebrowLabel = [NSTextField newLabelStyledTextField];
        _consoleEyebrowLabel.font = [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightMedium];
        [self addSubview:_consoleEyebrowLabel];

        _consoleTitleLabel = [NSTextField newLabelStyledTextField];
        _consoleTitleLabel.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
        _consoleTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_consoleTitleLabel];

        _consoleStatusLabel = [NSTextField newLabelStyledTextField];
        _consoleStatusLabel.font = [NSFont monospacedSystemFontOfSize:8.5 weight:NSFontWeightSemibold];
        _consoleStatusLabel.alignment = NSTextAlignmentRight;
        [self addSubview:_consoleStatusLabel];

        _consoleTextView = [[NSTextView alloc] initWithFrame:NSZeroRect];
        _consoleTextView.editable = NO;
        _consoleTextView.selectable = YES;
        _consoleTextView.richText = YES;
        _consoleTextView.drawsBackground = NO;
        _consoleTextView.textContainerInset = NSMakeSize(0, 4);
        _consoleTextView.verticallyResizable = YES;
        _consoleTextView.horizontallyResizable = NO;
        _consoleTextView.autoresizingMask = NSViewWidthSizable;
        _consoleTextView.textContainer.widthTracksTextView = YES;

        _consoleScrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _consoleScrollView.drawsBackground = NO;
        _consoleScrollView.contentView.drawsBackground = NO;
        _consoleScrollView.hasVerticalScroller = YES;
        _consoleScrollView.autohidesScrollers = YES;
        _consoleScrollView.scrollerStyle = NSScrollerStyleOverlay;
        _consoleScrollView.borderType = NSNoBorder;
        _consoleScrollView.documentView = _consoleTextView;
        [self addSubview:_consoleScrollView];

        _browserWebViews = [NSMutableArray array];
        _browserTabButtons = [NSMutableArray array];
        _browserTabHasLoadedRequests = [NSMutableArray array];
        _activeBrowserTabIndex = 0;
        _browserAdapter = [[iTermSidecarBrowserAdapter alloc] init];
        _browserAdapter.delegate = self;

        _browserTabButton = [[iTermWorkspaceSidecarBrowserTabButton alloc] initWithFrame:NSZeroRect];
        _browserTabButton.title = @"New tab";
        _browserTabButton.tag = 0;
        ((iTermWorkspaceSidecarBrowserTabButton *)_browserTabButton).activeBrowserTab = YES;
        ((iTermWorkspaceSidecarBrowserTabButton *)_browserTabButton).closeAction = @selector(browserCloseTabButtonDidClick:);
        _browserTabButton.target = self;
        _browserTabButton.action = @selector(browserTabButtonDidClick:);
        [self addSubview:_browserTabButton];
        [_browserTabButtons addObject:_browserTabButton];

        _browserAddTabButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserAddTabButton.title = @"+";
        _browserAddTabButton.bordered = NO;
        _browserAddTabButton.attributedTitle = [self browserChromeTitle:@"+" alpha:0.46 weight:NSFontWeightUltraLight size:21];
        _browserAddTabButton.refusesFirstResponder = YES;
        _browserAddTabButton.target = self;
        _browserAddTabButton.action = @selector(browserAddTabButtonDidClick:);
        _browserAddTabButton.menu = [self browserAddTabMenu];
        [self addSubview:_browserAddTabButton];

        _browserBackButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserBackButton.title = @"←";
        _browserBackButton.bordered = NO;
        _browserBackButton.font = [NSFont systemFontOfSize:15 weight:NSFontWeightRegular];
        _browserBackButton.refusesFirstResponder = YES;
        _browserBackButton.target = self;
        _browserBackButton.action = @selector(browserBackButtonDidClick:);
        [self addSubview:_browserBackButton];

        _browserForwardButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserForwardButton.title = @"→";
        _browserForwardButton.bordered = NO;
        _browserForwardButton.font = [NSFont systemFontOfSize:15 weight:NSFontWeightRegular];
        _browserForwardButton.refusesFirstResponder = YES;
        _browserForwardButton.target = self;
        _browserForwardButton.action = @selector(browserForwardButtonDidClick:);
        [self addSubview:_browserForwardButton];

        _browserReloadButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserReloadButton.title = @"↻";
        _browserReloadButton.bordered = NO;
        _browserReloadButton.font = [NSFont systemFontOfSize:14 weight:NSFontWeightRegular];
        _browserReloadButton.refusesFirstResponder = YES;
        _browserReloadButton.target = self;
        _browserReloadButton.action = @selector(browserReloadButtonDidClick:);
        [self addSubview:_browserReloadButton];

        _browserMenuButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserMenuButton.title = @"⋮";
        _browserMenuButton.bordered = NO;
        _browserMenuButton.attributedTitle = [self browserChromeTitle:@"⋮" alpha:0.50 weight:NSFontWeightRegular size:18];
        _browserMenuButton.refusesFirstResponder = YES;
        _browserMenuButton.target = self;
        _browserMenuButton.action = @selector(browserMenuButtonDidClick:);
        _browserMenuButton.menu = [self browserMenu];
        [self addSubview:_browserMenuButton];

        _browserURLField = [[NSTextField alloc] initWithFrame:NSZeroRect];
        _browserURLField.cell = [[iTermWorkspaceSidecarURLFieldCell alloc] initTextCell:@""];
        _browserURLField.stringValue = @"";
        _browserURLField.placeholderString = @"Search or enter address";
        _browserURLField.placeholderAttributedString = [[NSAttributedString alloc] initWithString:@"Search or enter address"
                                                                                       attributes:@{ NSForegroundColorAttributeName: [NSColor.secondaryLabelColor colorWithAlphaComponent:0.58],
                                                                                                     NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightRegular] }];
        _browserURLField.editable = YES;
        _browserURLField.selectable = YES;
        _browserURLField.bezeled = NO;
        _browserURLField.drawsBackground = NO;
        _browserURLField.textColor = [NSColor.labelColor colorWithAlphaComponent:0.92];
        _browserURLField.font = [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
        _browserURLField.alignment = NSTextAlignmentLeft;
        _browserURLField.focusRingType = NSFocusRingTypeNone;
        _browserURLField.wantsLayer = YES;
        _browserURLField.layer.cornerRadius = 8;
        _browserURLField.layer.backgroundColor = [NSColor colorWithCalibratedWhite:1 alpha:0.72].CGColor;
        _browserURLField.layer.borderColor = [NSColor colorWithCalibratedWhite:0 alpha:0.10].CGColor;
        _browserURLField.layer.borderWidth = 0.8;
        _browserURLField.delegate = self;
        _browserURLField.target = self;
        _browserURLField.action = @selector(browserURLFieldDidSubmit:);
        [self addSubview:_browserURLField];

        _browserAppleTVButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserAppleTVButton.title = @"";
        _browserAppleTVButton.bordered = NO;
        _browserAppleTVButton.attributedTitle = [self browserChromeTitle:iTermWorkspaceSidecarAppleTVButtonTitle alpha:0.68 weight:NSFontWeightSemibold size:11];
        _browserAppleTVButton.refusesFirstResponder = YES;
        _browserAppleTVButton.target = self;
        _browserAppleTVButton.action = @selector(browserAppleTVButtonDidClick:);
        _browserAppleTVButton.toolTip = @"Open Apple TV";
        _browserAppleTVButton.wantsLayer = YES;
        _browserAppleTVButton.layer.cornerRadius = 4;
        const BOOL appleTVLight = iTermWorkspaceChromeUsesLightThemeForView(self);
        _browserAppleTVButton.layer.backgroundColor = [NSColor colorWithCalibratedWhite:(appleTVLight ? 0 : 1) alpha:0.06].CGColor;
        _browserAppleTVButton.layer.borderColor = [NSColor colorWithCalibratedWhite:(appleTVLight ? 0 : 1) alpha:0.08].CGColor;
        _browserAppleTVButton.layer.borderWidth = 0.5;
        [self addSubview:_browserAppleTVButton];

        _browserServersTitleLabel = [NSTextField newLabelStyledTextField];
        _browserServersTitleLabel.stringValue = @"No local online servers";
        _browserServersTitleLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        _browserServersTitleLabel.textColor = NSColor.labelColor;
        _browserServersTitleLabel.alignment = NSTextAlignmentCenter;
        [self addSubview:_browserServersTitleLabel];

        _browserServersDetailLabel = [NSTextField newLabelStyledTextField];
        _browserServersDetailLabel.stringValue = @"Local offline servers are hidden";
        _browserServersDetailLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        _browserServersDetailLabel.textColor = NSColor.secondaryLabelColor;
        _browserServersDetailLabel.alignment = NSTextAlignmentCenter;
        [self addSubview:_browserServersDetailLabel];

        _browserShowAllButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserShowAllButton.title = @"Show all";
        _browserShowAllButton.bezelStyle = NSBezelStyleTexturedRounded;
        _browserShowAllButton.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        _browserShowAllButton.refusesFirstResponder = YES;
        [self addSubview:_browserShowAllButton];

        _browserFavorites = [NSMutableArray array];
        _browserFavoriteButtons = [NSMutableArray array];
        // Migrate any legacy NSUserDefaults favorites into the shared Aurelian
        // BrowserDatabase, then populate the UI cache from the database.
        [self migrateLegacyBookmarksAndRefresh];

        _browserAddFavoriteButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserAddFavoriteButton.title = @"+";
        _browserAddFavoriteButton.bordered = NO;
        _browserAddFavoriteButton.attributedTitle = [self browserChromeTitle:@"+" alpha:0.44 weight:NSFontWeightLight size:18];
        _browserAddFavoriteButton.refusesFirstResponder = YES;
        _browserAddFavoriteButton.target = self;
        _browserAddFavoriteButton.action = @selector(browserAddFavoriteButtonDidClick:);
        _browserAddFavoriteButton.toolTip = @"Bookmark current page";
        [self addSubview:_browserAddFavoriteButton];

        _browserFavoritesMenuButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _browserFavoritesMenuButton.title = @"☆";
        _browserFavoritesMenuButton.bordered = NO;
        _browserFavoritesMenuButton.attributedTitle = [self browserChromeTitle:@"☆" alpha:0.42 weight:NSFontWeightLight size:14];
        _browserFavoritesMenuButton.refusesFirstResponder = YES;
        _browserFavoritesMenuButton.target = self;
        _browserFavoritesMenuButton.action = @selector(browserFavoritesMenuButtonDidClick:);
        _browserFavoritesMenuButton.toolTip = @"Bookmarks";
        [self addSubview:_browserFavoritesMenuButton];

        [self rebuildBrowserFavoriteButtons];

        _browserWebView = [self newBrowserWebView];
        [self addSubview:_browserWebView];
        [_browserWebViews addObject:_browserWebView];
        [_browserTabHasLoadedRequests addObject:@NO];

        WKWebViewConfiguration *designLabConfiguration = [[WKWebViewConfiguration alloc] init];
        [self configureBrowserWebViewConfiguration:designLabConfiguration];
        if (!designLabConfiguration.userContentController) {
            designLabConfiguration.userContentController = [[WKUserContentController alloc] init];
        }
        _designLabScriptMessageHandler = [[iTermWorkspaceSidecarWeakScriptMessageHandler alloc] initWithDelegate:self];
        [designLabConfiguration.userContentController addScriptMessageHandler:_designLabScriptMessageHandler
                                                                         name:iTermWorkspaceDesignLabMessageHandlerName];
        _designLabSidecarWebView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:designLabConfiguration];
        _designLabSidecarWebView.hidden = YES;
        _designLabSidecarWebView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _designLabSidecarWebView.customUserAgent = [self browserCustomUserAgent];
        [self addSubview:_designLabSidecarWebView];

        WKWebViewConfiguration *designLabExtractionConfiguration = [[WKWebViewConfiguration alloc] init];
        [self configureBrowserWebViewConfiguration:designLabExtractionConfiguration];
        _designLabExtractionWebView = [[WKWebView alloc] initWithFrame:NSMakeRect(-20000, -20000, 1440, 1600)
                                                          configuration:designLabExtractionConfiguration];
        _designLabExtractionWebView.navigationDelegate = self;
        _designLabExtractionWebView.hidden = YES;
        [self addSubview:_designLabExtractionWebView];

        // Files explorer lives on the left rail. Sidecar no longer hosts a
        // Session workbench: the working set (git Changes + Open editors) renders
        // as native rows in Context mode. Rows use the resurrected file-row class.
        _fileRows = [NSMutableArray array];
        _fileListView = [[iTermWorkspaceSidecarFileListView alloc] initWithFrame:NSZeroRect];
        _fileListView.autoresizingMask = NSViewWidthSizable;
        _fileListView.wantsLayer = YES;
        _fileListView.canDrawSubviewsIntoLayer = NO;
        _fileScrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _fileScrollView.wantsLayer = YES;
        _fileScrollView.drawsBackground = NO;
        _fileScrollView.contentView.drawsBackground = NO;
        _fileScrollView.contentView.wantsLayer = YES;
        _fileScrollView.contentView.copiesOnScroll = YES;
        _fileScrollView.hasVerticalScroller = YES;
        _fileScrollView.autohidesScrollers = YES;
        _fileScrollView.scrollerStyle = NSScrollerStyleOverlay;
        _fileScrollView.borderType = NSNoBorder;
        _fileScrollView.documentView = _fileListView;
        _fileScrollView.contentView.postsBoundsChangedNotifications = YES;
        _fileScrollView.hidden = YES;
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(fileListClipViewBoundsDidChange:)
                                                   name:NSViewBoundsDidChangeNotification
                                                 object:_fileScrollView.contentView];
        [self addSubview:_fileScrollView];

        self.workspaceName = @"Workspace";
        self.directory = @"";
        self.fileItems = @[];
        self.selectedModeIndex = 0;
        [self updateWorkspaceChromeTheme];
        [self updateCopy];
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (BOOL)isFlipped {
    return YES;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateWorkspaceChromeTheme];
}

- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceChromeTheme];
}

- (void)setFileListHoverSuppressed:(BOOL)suppressed {
    _fileListHoverSuppressed = suppressed;
}

- (void)fileListScrollDidSettle {
}

- (void)fileListClipViewBoundsDidChange:(NSNotification *)notification {
}

- (void)updateWorkspaceChromeTheme {
    self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(iTermWorkspaceChromeBaseAlphaForView(self)));
    self.layer.backgroundColor = backgroundColor.CGColor;
    self.window.appearance = self.appearance;
    self.window.opaque = (iTermWorkspaceTransparencyPercent() <= 0.0);
    self.window.backgroundColor = backgroundColor;
    _expandButton.appearance = self.appearance;
    _sourceOpenFolderButton.appearance = self.appearance;
    _browserAddTabButton.appearance = self.appearance;
    _browserMenuButton.appearance = self.appearance;
    _browserURLField.appearance = self.appearance;
    _emptyTitleLabel.textColor = NSColor.labelColor;
    _emptyDetailLabel.textColor = NSColor.secondaryLabelColor;
    // Card fill: blend the ACTUAL chrome background toward white/black so the
    // card shares the sidebar's theme language — Material themes keep their
    // warm channels instead of the old theme-agnostic white/black wash.
    NSColor *chromeBackground = [iTermWorkspaceChromeBackgroundColorForView(self, 1.0)
                                    colorUsingColorSpace:NSColorSpace.genericRGBColorSpace];
    NSColor *cardBlendTarget = lightTheme ? NSColor.whiteColor : NSColor.blackColor;
    NSColor *cardFill = [chromeBackground blendedColorWithFraction:(lightTheme ? 0.34 : 0.14)
                                                            ofColor:cardBlendTarget] ?: chromeBackground;
    _contextCardView.layer.backgroundColor = cardFill.CGColor;
    // Hairline tokens shared with the sidebar (--sb-hairline light/dark).
    NSColor *cardHairline = lightTheme
        ? [NSColor colorWithCalibratedWhite:0 alpha:0.09]
        : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.10];
    _contextCardView.layer.borderColor = cardHairline.CGColor;
    _contextCardView.layer.borderWidth = 0.7;
    _contextEyebrowLabel.textColor = [NSColor.secondaryLabelColor colorWithAlphaComponent:0.72];
    _contextSourceTitleLabel.textColor = NSColor.labelColor;
    _contextSourcePathLabel.textColor = NSColor.secondaryLabelColor;
    _contextOriginLabel.textColor = [NSColor.secondaryLabelColor colorWithAlphaComponent:0.76];
    _contextAdmissionLabel.textColor = [NSColor.secondaryLabelColor colorWithAlphaComponent:0.76];
    _contextBoundaryLabel.textColor = NSColor.secondaryLabelColor;
    _browserServersTitleLabel.textColor = NSColor.labelColor;
    _browserServersDetailLabel.textColor = NSColor.secondaryLabelColor;
    _browserAddTabButton.attributedTitle = [self browserChromeTitle:@"+" alpha:(lightTheme ? 0.70 : 0.56) weight:NSFontWeightUltraLight size:21];
    _browserMenuButton.attributedTitle = [self browserChromeTitle:@"⋮" alpha:(lightTheme ? 0.54 : 0.62) weight:NSFontWeightRegular size:18];
    NSColor *urlTextColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0.11 : 1)
                                                        alpha:(lightTheme ? 0.94 : 0.90)];
    NSColor *urlPlaceholderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0.34 : 1)
                                                               alpha:(lightTheme ? 0.62 : 0.62)];
    _browserURLField.placeholderAttributedString = [[NSAttributedString alloc] initWithString:@"Search or enter address"
                                                                                   attributes:@{ NSForegroundColorAttributeName: urlPlaceholderColor,
                                                                                                 NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightRegular] }];
    _browserURLField.textColor = urlTextColor;
    if ([_browserURLField.cell isKindOfClass:NSTextFieldCell.class]) {
        ((NSTextFieldCell *)_browserURLField.cell).textColor = urlTextColor;
    }
    _browserURLField.layer.backgroundColor = [NSColor colorWithCalibratedWhite:1 alpha:(lightTheme ? 0.72 : 0.045)].CGColor;
    _browserURLField.layer.borderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:(lightTheme ? 0.10 : 0.08)].CGColor;
    [self updateBrowserURLFieldEditorTextColor];

    _browserAppleTVButton.attributedTitle = [self browserChromeTitle:iTermWorkspaceSidecarAppleTVButtonTitle alpha:0.68 weight:NSFontWeightSemibold size:11];
    _browserAppleTVButton.layer.backgroundColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.06].CGColor;
    _browserAppleTVButton.layer.borderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.08].CGColor;

    for (NSButton *button in _browserFavoriteButtons) {
        button.layer.backgroundColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.06].CGColor;
        button.layer.borderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.08].CGColor;
    }

    for (NSButton *button in _browserTabButtons) {
        [button setNeedsDisplay:YES];
    }
    [_emptyEmblemView setNeedsDisplay:YES];
    [_browserEmblemView setNeedsDisplay:YES];
    [self updateExpandButton];
    [self updateToggleButtonIcon];
    [self updateSourceOpenFolderButtonIcon];
    [_expandButton setNeedsDisplay:YES];
    [_toggleButton setNeedsDisplay:YES];
    [_resizeHandleView setNeedsDisplay:YES];
    [self setNeedsDisplay:YES];
    [self setNeedsLayout:YES];
}

- (void)setWorkspaceName:(NSString *)workspaceName {
    _workspaceName = [workspaceName.length ? workspaceName : @"Workspace" copy];
    [self updateCopy];
}

- (void)setDirectory:(NSString *)directory {
    _directory = [directory ?: @"" copy];
    [self updateCopy];
}

- (void)setFileItems:(NSArray<NSDictionary *> *)fileItems {
    // Feeds both the Context provenance header (root item) and the workbench
    // working-set rows (git Changes + Open editors).
    _fileItems = [fileItems ?: @[] copy];
    [self rebuildFileLabels];
    [self updateCopy];
}

- (void)setActiveArtifactPath:(NSString *)path
                     contents:(NSString *)contents
                         type:(NSString *)type
                       status:(NSString *)status
                        title:(NSString *)title {
    const BOOL changed = !((_activeArtifactPath == path || [_activeArtifactPath isEqualToString:path]) &&
                           (_activeArtifactContents == contents || [_activeArtifactContents isEqualToString:contents]));
    _activeArtifactPath = [path copy];
    _activeArtifactContents = [contents copy];
    _activeArtifactType = [type copy];
    _activeArtifactStatus = [status copy];
    _activeArtifactTitle = [title copy];
    if (changed && _consoleTextView) {
        [self renderConsoleArtifact];
    }
    [self updateCopy];
    [self setNeedsLayout:YES];
}

- (void)renderConsoleArtifact {
    if (!_activeArtifactContents.length) {
        [_consoleTextView.textStorage setAttributedString:[[NSAttributedString alloc] initWithString:@""]];
        return;
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *primary = lightTheme ? [NSColor colorWithCalibratedWhite:0.12 alpha:1.0]
                                  : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.96];
    NSColor *secondary = lightTheme ? [NSColor colorWithCalibratedWhite:0.34 alpha:1.0]
                                    : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.90];
    iTermConsoleMarkdownRenderer *renderer =
        [[iTermConsoleMarkdownRenderer alloc] initWithLightTheme:lightTheme
                                                    primaryColor:primary
                                                  secondaryColor:secondary];
    [_consoleTextView.textStorage setAttributedString:[renderer attributedStringFromMarkdown:_activeArtifactContents
                                                                             stripFrontmatter:YES]];
    [_consoleTextView.layoutManager ensureLayoutForTextContainer:_consoleTextView.textContainer];
    [_consoleTextView scrollPoint:NSZeroPoint];
}

- (void)setSelectedModeIndex:(NSInteger)selectedModeIndex {
    // 0 Context · 1 Web · 2 Design
    _selectedModeIndex = MAX(0, MIN(2, selectedModeIndex));
    _modeControl.selectedSegment = _selectedModeIndex;
    [self updateCopy];
}

- (void)setPanelExpanded:(BOOL)panelExpanded {
    if (_panelExpanded == panelExpanded) {
        return;
    }
    _panelExpanded = panelExpanded;
    [self updateExpandButton];
    [self setNeedsLayout:YES];
}

- (void)setSelectedFilePath:(NSString *)selectedFilePath {
    _selectedFilePath = [selectedFilePath ?: @"" copy];
}

- (void)updateSelectedFileRow {
}

- (void)modeControlDidChange:(id)sender {
    self.selectedModeIndex = _modeControl.selectedSegment;
    [self.delegate workspaceSidecarViewDidChangeMode:self];
}

- (void)toggleButtonDidClick:(id)sender {
    [self.delegate workspaceSidecarViewDidRequestToggle:self];
}

- (void)expandButtonDidClick:(id)sender {
    [self.delegate workspaceSidecarViewDidRequestToggleExpanded:self];
}

- (void)sourceOpenFolderButtonDidClick:(id)sender {
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionOpenSourceFolder
                                   path:self.directory ?: @""
                            isDirectory:YES];
}


- (void)scrollFileListToTopAfterNextLayout {
    _shouldScrollFileListToTopAfterLayout = YES;
    [self setNeedsLayout:YES];
}

- (void)resizeHandleDidDragByDeltaX:(CGFloat)deltaX {
    [self.delegate workspaceSidecarView:self didRequestResizeByDeltaX:deltaX];
}

- (void)resizeHandleDidFinishDragging {
    [self.delegate workspaceSidecarViewDidFinishResize:self];
}

- (NSString *)trimmedBrowserLocationString:(NSString *)string {
    return [string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

- (NSURL *)browserURLForLocationString:(NSString *)locationString {
    NSString *trimmed = [self trimmedBrowserLocationString:locationString];
    if (!trimmed.length) {
        return nil;
    }

    NSURL *directURL = [NSURL URLWithString:trimmed];
    if (directURL.scheme.length && directURL.host.length) {
        return directURL;
    }

    NSString *lowercase = trimmed.lowercaseString;
    const BOOL looksLocal = [lowercase hasPrefix:@"localhost"] ||
                            [lowercase hasPrefix:@"127."] ||
                            [lowercase hasPrefix:@"0.0.0.0"] ||
                            [lowercase hasPrefix:@"[::1]"];
    if (looksLocal) {
        return [NSURL URLWithString:[@"http://" stringByAppendingString:trimmed]];
    }

    const BOOL looksLikeDomain = ([trimmed rangeOfString:@"."].location != NSNotFound &&
                                  [trimmed rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location == NSNotFound);
    if (looksLikeDomain) {
        return [NSURL URLWithString:[@"https://" stringByAppendingString:trimmed]];
    }

    NSString *encodedQuery = [trimmed stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    if (!encodedQuery.length) {
        return nil;
    }
    return [NSURL URLWithString:[@"https://www.google.com/search?q=" stringByAppendingString:encodedQuery]];
}

- (NSInteger)browserTabIndexForWebView:(WKWebView *)webView {
    NSUInteger index = [_browserWebViews indexOfObjectIdenticalTo:webView];
    return index == NSNotFound ? -1 : (NSInteger)index;
}

- (BOOL)browserTabHasLoadedRequestAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_browserTabHasLoadedRequests.count) {
        return NO;
    }
    return _browserTabHasLoadedRequests[index].boolValue;
}

- (void)setBrowserTabHasLoadedRequest:(BOOL)hasLoadedRequest atIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_browserTabHasLoadedRequests.count) {
        return;
    }
    _browserTabHasLoadedRequests[index] = @(hasLoadedRequest);
    if (index == _activeBrowserTabIndex) {
        _browserHasLoadedRequest = hasLoadedRequest;
    }
}

- (void)syncActiveBrowserTabState {
    if (_browserWebViews.count == 0) {
        return;
    }
    _activeBrowserTabIndex = MAX(0, MIN(_activeBrowserTabIndex, (NSInteger)_browserWebViews.count - 1));
    _browserWebView = _browserWebViews[_activeBrowserTabIndex];
    _browserHasLoadedRequest = [self browserTabHasLoadedRequestAtIndex:_activeBrowserTabIndex];
    _browserTabButton = _browserTabButtons.firstObject;
    _browserURLField.stringValue = _browserHasLoadedRequest ? (_browserWebView.URL.absoluteString ?: @"") : @"";
    _browserReloadButton.title = _browserWebView.loading ? @"×" : @"↻";
    [_browserTabButtons enumerateObjectsUsingBlock:^(NSButton *button, NSUInteger index, BOOL *stop) {
        button.tag = (NSInteger)index;
        ((iTermWorkspaceSidecarBrowserTabButton *)button).activeBrowserTab = ((NSInteger)index == _activeBrowserTabIndex);
    }];
    [self updateBrowserControls];
    [self setNeedsLayout:YES];
}

- (NSString *)browserTabTitleForURL:(NSURL *)url fallback:(NSString *)fallback {
    if (url.fileURL && url.lastPathComponent.length) {
        return url.lastPathComponent;
    }
    if (url.host.length) {
        return url.host;
    }
    return fallback.length ? fallback : @"New tab";
}

- (void)loadURL:(NSURL *)url inBrowserWebView:(WKWebView *)webView {
    if (!url || !webView) {
        return;
    }
    if (url.fileURL) {
        NSURL *readAccessURL = [NSURL fileURLWithPath:url.path.stringByDeletingLastPathComponent isDirectory:YES];
        [webView loadFileURL:url allowingReadAccessToURL:readAccessURL];
    } else {
        [webView loadRequest:[NSURLRequest requestWithURL:url]];
    }
}

- (NSButton *)newBrowserTabButtonWithTitle:(NSString *)title index:(NSInteger)index {
    iTermWorkspaceSidecarBrowserTabButton *button = [[iTermWorkspaceSidecarBrowserTabButton alloc] initWithFrame:NSZeroRect];
    button.title = title.length ? title : @"New tab";
    button.tag = index;
    button.target = self;
    button.action = @selector(browserTabButtonDidClick:);
    button.closeAction = @selector(browserCloseTabButtonDidClick:);
    [self addSubview:button];
    return button;
}

- (WKWebView *)createBrowserTabWithURL:(NSURL *)url
                         configuration:(WKWebViewConfiguration *)configuration
                             selecting:(BOOL)selecting {
    // The `configuration:` argument is ignored — the Aurelian browser adapter
    // vends WKWebViews with the full iterm2-about: scheme handler stack
    // wired up (bookmarks / history / settings pages). Any per-tab config
    // callers wanted to inject is now the adapter's responsibility.
    WKWebView *webView = [_browserAdapter createTabWebView] ?: [self newBrowserWebViewWithConfiguration:configuration];
    webView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    webView.hidden = YES;
    [self addSubview:webView];
    [_browserWebViews addObject:webView];
    [_browserTabHasLoadedRequests addObject:@(url != nil)];

    NSInteger index = (NSInteger)_browserWebViews.count - 1;
    NSButton *button = [self newBrowserTabButtonWithTitle:[self browserTabTitleForURL:url fallback:@"New tab"] index:index];
    [_browserTabButtons addObject:button];

    if (selecting) {
        _activeBrowserTabIndex = index;
    }
    [self syncActiveBrowserTabState];

    if (url && !configuration) {
        [self loadURL:url inBrowserWebView:webView];
    }
    return webView;
}

- (void)createBrowserTabWithURL:(NSURL *)url selecting:(BOOL)selecting {
    [self createBrowserTabWithURL:url configuration:nil selecting:selecting];
}

- (void)selectBrowserTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_browserWebViews.count) {
        return;
    }
    _activeBrowserTabIndex = index;
    [self syncActiveBrowserTabState];
}

- (BOOL)confirmCloseBrowserTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_browserWebViews.count) {
        return NO;
    }

    WKWebView *webView = _browserWebViews[index];
    NSButton *button = _browserTabButtons[index];
    NSString *pageName = button.title.length ? button.title : [self browserTabTitleForURL:webView.URL fallback:@"this page"];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = @"Close browser page?";
    alert.informativeText = [NSString stringWithFormat:@"Close %@? This removes it from the browser tab strip.", pageName];
    [alert addButtonWithTitle:@"Close Page"];
    [alert addButtonWithTitle:@"Cancel"];
    return [alert runModal] == NSAlertFirstButtonReturn;
}

- (void)closeBrowserTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_browserWebViews.count) {
        return;
    }

    WKWebView *webView = _browserWebViews[index];
    [webView stopLoading];
    // Nav/UI delegate is owned by iTermBrowserManager for adapter-vended tabs;
    // this destroy call also breaks that ownership cleanly.
    [_browserAdapter destroyTab:webView];
    webView.navigationDelegate = nil;
    webView.UIDelegate = nil;
    [webView removeFromSuperview];

    NSButton *button = _browserTabButtons[index];
    [button removeFromSuperview];

    [_browserWebViews removeObjectAtIndex:index];
    [_browserTabButtons removeObjectAtIndex:index];
    [_browserTabHasLoadedRequests removeObjectAtIndex:index];

    if (_browserWebViews.count == 0) {
        _activeBrowserTabIndex = 0;
        [self createBrowserTabWithURL:nil selecting:YES];
        return;
    }

    if (index == _activeBrowserTabIndex) {
        _activeBrowserTabIndex = MIN(index, (NSInteger)_browserWebViews.count - 1);
    } else if (index < _activeBrowserTabIndex) {
        _activeBrowserTabIndex -= 1;
    }
    [self syncActiveBrowserTabState];
}

- (NSMenu *)browserAddTabMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Browser Tab"];
    NSMenuItem *newTabItem = [[NSMenuItem alloc] initWithTitle:@"New Tab"
                                                        action:@selector(browserNewBlankTabMenuItemDidClick:)
                                                 keyEquivalent:@""];
    newTabItem.target = self;
    [menu addItem:newTabItem];

    NSMenuItem *duplicateItem = [[NSMenuItem alloc] initWithTitle:@"Duplicate Current Tab"
                                                           action:@selector(browserDuplicateCurrentTabMenuItemDidClick:)
                                                    keyEquivalent:@""];
    duplicateItem.target = self;
    [menu addItem:duplicateItem];
    return menu;
}

- (NSMenuItem *)browserMenuItemWithTitle:(NSString *)title action:(SEL)action keyEquivalent:(NSString *)keyEquivalent {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:keyEquivalent ?: @""];
    item.target = self;
    if (keyEquivalent.length) {
        item.keyEquivalentModifierMask = NSEventModifierFlagCommand;
    }
    return item;
}

- (NSMenu *)browserMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Browser Menu"];
    menu.delegate = self;
    // Aurelian bookmark / history / settings surfaces — folded in from the
    // retired main-view browser toolbar. All three route through the shared
    // BrowserDatabase via the iTermSidecarBrowserAdapter.
    [menu addItem:[self browserMenuItemWithTitle:@"Add Bookmark" action:@selector(browserAddBookmarkMenuItemDidClick:) keyEquivalent:@""]];
    [menu addItem:[self browserMenuItemWithTitle:@"Manage Bookmarks" action:@selector(browserManageBookmarksMenuItemDidClick:) keyEquivalent:@""]];
    [menu addItem:[self browserMenuItemWithTitle:@"History" action:@selector(browserHistoryMenuItemDidClick:) keyEquivalent:@""]];
    [menu addItem:[self browserMenuItemWithTitle:@"Settings" action:@selector(browserSettingsMenuItemDidClick:) keyEquivalent:@""]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self browserMenuItemWithTitle:@"Force Reload" action:@selector(browserForceReloadMenuItemDidClick:) keyEquivalent:@"r"]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self browserMenuItemWithTitle:@"Zoom Out" action:@selector(browserZoomOutMenuItemDidClick:) keyEquivalent:@"-"]];
    [menu addItem:[self browserMenuItemWithTitle:@"Actual Size" action:@selector(browserResetZoomMenuItemDidClick:) keyEquivalent:@"0"]];
    [menu addItem:[self browserMenuItemWithTitle:@"Zoom In" action:@selector(browserZoomInMenuItemDidClick:) keyEquivalent:@"="]];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self browserMenuItemWithTitle:@"Clear Cookies" action:@selector(browserClearCookiesMenuItemDidClick:) keyEquivalent:@""]];
    [menu addItem:[self browserMenuItemWithTitle:@"Clear Cache" action:@selector(browserClearCacheMenuItemDidClick:) keyEquivalent:@""]];
    return menu;
}

- (void)browserAddBookmarkMenuItemDidClick:(id)sender {
    if (!_browserWebView) { return; }
    [_browserAdapter presentAddBookmarkEditorFor:_browserWebView host:self.window];
}

- (void)browserManageBookmarksMenuItemDidClick:(id)sender {
    if (!_browserWebView) { return; }
    [_browserAdapter loadBookmarksPageIn:_browserWebView];
}

- (void)browserHistoryMenuItemDidClick:(id)sender {
    if (!_browserWebView) { return; }
    [_browserAdapter loadHistoryPageIn:_browserWebView];
}

- (void)browserSettingsMenuItemDidClick:(id)sender {
    if (!_browserWebView) { return; }
    [_browserAdapter loadSettingsPageIn:_browserWebView];
}

- (CGFloat)browserZoomLevel {
    return _browserWebView.pageZoom;
}

- (void)setBrowserZoomLevel:(CGFloat)zoomLevel {
    _browserWebView.pageZoom = MAX(0.25, MIN(3.0, zoomLevel));
}

- (void)adjustBrowserZoomByDelta:(CGFloat)delta {
    [self setBrowserZoomLevel:[self browserZoomLevel] + delta];
}

- (BOOL)workspaceSidecarPerformBrowserKeyEquivalent:(NSEvent *)event {
    if (self.selectedModeIndex != 1 || !(event.modifierFlags & NSEventModifierFlagCommand)) {
        return NO;
    }
    NSString *characters = event.charactersIgnoringModifiers ?: @"";
    if ([characters isEqualToString:@"+"] || [characters isEqualToString:@"="]) {
        [self adjustBrowserZoomByDelta:0.10];
        return YES;
    }
    if ([characters isEqualToString:@"-"] || [characters isEqualToString:@"_"]) {
        [self adjustBrowserZoomByDelta:-0.10];
        return YES;
    }
    if ([characters isEqualToString:@"0"]) {
        [self setBrowserZoomLevel:1.0];
        return YES;
    }
    return NO;
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    NSInteger zoomPercent = (NSInteger)lrint([self browserZoomLevel] * 100.0);
    for (NSMenuItem *item in menu.itemArray) {
        if (item.action == @selector(browserResetZoomMenuItemDidClick:)) {
            item.title = [NSString stringWithFormat:@"Actual Size (%ld%%)", (long)zoomPercent];
        }
    }
}

- (void)browserMenuButtonDidClick:(id)sender {
    NSMenu *menu = _browserMenuButton.menu ?: [self browserMenu];
    _browserMenuButton.menu = menu;
    [NSMenu popUpContextMenu:menu withEvent:NSApp.currentEvent forView:_browserMenuButton];
}

- (void)browserForceReloadMenuItemDidClick:(id)sender {
    if (_browserWebView.URL) {
        [_browserWebView reloadFromOrigin];
    } else {
        [self browserURLFieldDidSubmit:sender];
    }
}

- (void)browserZoomOutMenuItemDidClick:(id)sender {
    [self adjustBrowserZoomByDelta:-0.10];
}

- (void)browserResetZoomMenuItemDidClick:(id)sender {
    [self setBrowserZoomLevel:1.0];
}

- (void)browserZoomInMenuItemDidClick:(id)sender {
    [self adjustBrowserZoomByDelta:0.10];
}

- (void)browserClearCookiesMenuItemDidClick:(id)sender {
    NSSet<NSString *> *types = [NSSet setWithObject:WKWebsiteDataTypeCookies];
    [WKWebsiteDataStore.defaultDataStore removeDataOfTypes:types
                                              modifiedSince:[NSDate dateWithTimeIntervalSince1970:0]
                                          completionHandler:^{}];
}

- (void)browserClearCacheMenuItemDidClick:(id)sender {
    NSSet<NSString *> *types = [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, nil];
    [WKWebsiteDataStore.defaultDataStore removeDataOfTypes:types
                                              modifiedSince:[NSDate dateWithTimeIntervalSince1970:0]
                                          completionHandler:^{}];
}

- (void)loadBrowserURL:(NSURL *)url {
    if (!url) {
        return;
    }
    [self setBrowserTabHasLoadedRequest:YES atIndex:_activeBrowserTabIndex];
    _browserURLField.stringValue = url.absoluteString ?: @"";
    if (_activeBrowserTabIndex >= 0 && _activeBrowserTabIndex < (NSInteger)_browserTabButtons.count) {
        _browserTabButtons[_activeBrowserTabIndex].title = [self browserTabTitleForURL:url fallback:@"New tab"];
    }
    [self loadURL:url inBrowserWebView:_browserWebView];
    [self updateBrowserControls];
    [self setNeedsLayout:YES];
}

- (void)openBrowserURLPreservingCurrentTabWhenNeeded:(NSURL *)url {
    if (!url) {
        return;
    }
    self.selectedModeIndex = 1;
    [self.delegate workspaceSidecarViewDidChangeMode:self];
    if (![self browserTabHasLoadedRequestAtIndex:_activeBrowserTabIndex]) {
        [self loadBrowserURL:url];
    } else {
        [self createBrowserTabWithURL:url selecting:YES];
    }
}

- (void)openHTMLFileInBrowserAtPath:(NSString *)path {
    if (!iTermWorkspaceSidecarPathIsHTMLFile(path)) {
        return;
    }
    [self openBrowserURLPreservingCurrentTabWhenNeeded:[NSURL fileURLWithPath:path]];
}

- (NSString *)designLabCanvasRootPath {
    NSString *rootPath = self.directory.length ? self.directory : NSHomeDirectory();
    return [[rootPath stringByAppendingPathComponent:@".aurelian"] stringByAppendingPathComponent:@"canvas"];
}

- (NSString *)designLabTimestampString {
    return [NSString stringWithFormat:@"%lld", (long long)(NSDate.date.timeIntervalSince1970 * 1000.0)];
}

- (NSString *)designLabSlugForPackage:(NSDictionary *)package fallback:(NSString *)fallback {
    NSString *name = [package[@"name"] isKindOfClass:NSString.class] ? package[@"name"] : fallback;
    NSString *lowercaseName = (name.length ? name : @"design-package").lowercaseString;
    NSMutableString *slug = [NSMutableString string];
    NSCharacterSet *allowed = NSCharacterSet.alphanumericCharacterSet;
    BOOL previousDash = NO;
    for (NSUInteger i = 0; i < lowercaseName.length; i++) {
        unichar c = [lowercaseName characterAtIndex:i];
        if ([allowed characterIsMember:c]) {
            [slug appendFormat:@"%C", c];
            previousDash = NO;
        } else if (!previousDash && slug.length > 0) {
            [slug appendString:@"-"];
            previousDash = YES;
        }
    }
    while ([slug hasSuffix:@"-"]) {
        [slug deleteCharactersInRange:NSMakeRange(slug.length - 1, 1)];
    }
    return slug.length ? slug : @"design-package";
}

- (BOOL)writeDesignLabJSON:(id)object toPath:(NSString *)path error:(NSError **)error {
    if (![NSJSONSerialization isValidJSONObject:object]) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.iterm2.designlab"
                                         code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"Design Lab package is not valid JSON" }];
        }
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:object
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:error];
    if (!data) {
        return NO;
    }
    return [data writeToFile:path options:NSDataWritingAtomic error:error];
}

- (NSURL *)preferredDesignLabHTMLURLForImportURL:(NSURL *)url {
    NSNumber *directory = nil;
    if (![url getResourceValue:&directory forKey:NSURLIsDirectoryKey error:nil] || !directory.boolValue) {
        return iTermWorkspaceSidecarPathIsHTMLFile(url.path) ? url : nil;
    }
    NSArray<NSString *> *preferredNames = @[ @"index.html", @"index.htm" ];
    for (NSString *name in preferredNames) {
        NSURL *candidate = [url URLByAppendingPathComponent:name];
        if ([NSFileManager.defaultManager fileExistsAtPath:candidate.path]) {
            return candidate;
        }
    }
    NSArray<NSURL *> *children = [NSFileManager.defaultManager contentsOfDirectoryAtURL:url
                                                           includingPropertiesForKeys:nil
                                                                              options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                                error:nil];
    for (NSURL *child in children) {
        if (iTermWorkspaceSidecarPathIsHTMLFile(child.path)) {
            return child;
        }
    }
    return nil;
}

- (NSString *)designLabAttributeNamed:(NSString *)name inTag:(NSString *)tag {
    NSString *pattern = [NSString stringWithFormat:@"%@\\s*=\\s*(['\"])(.*?)\\1", name];
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                           options:NSRegularExpressionCaseInsensitive
                                                                             error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:tag options:0 range:NSMakeRange(0, tag.length)];
    if (!match || match.numberOfRanges < 3) {
        return @"";
    }
    return [tag substringWithRange:[match rangeAtIndex:2]] ?: @"";
}

- (NSURL *)designLabResolvedAssetURLForValue:(NSString *)value baseURL:(NSURL *)baseURL {
    if (!value.length || [value hasPrefix:@"#"] || [value hasPrefix:@"data:"]) {
        return nil;
    }
    NSURL *url = [NSURL URLWithString:value relativeToURL:baseURL].absoluteURL;
    return url.isFileURL ? url : nil;
}

- (NSString *)designLabMIMETypeForURL:(NSURL *)url {
    NSString *extension = url.pathExtension.lowercaseString;
    if ([extension isEqualToString:@"jpg"] || [extension isEqualToString:@"jpeg"]) {
        return @"image/jpeg";
    }
    if ([extension isEqualToString:@"png"]) {
        return @"image/png";
    }
    if ([extension isEqualToString:@"gif"]) {
        return @"image/gif";
    }
    if ([extension isEqualToString:@"svg"]) {
        return @"image/svg+xml";
    }
    if ([extension isEqualToString:@"webp"]) {
        return @"image/webp";
    }
    return @"application/octet-stream";
}

- (NSString *)designLabDataURIForAssetURL:(NSURL *)url {
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data.length || data.length > 5 * 1024 * 1024) {
        return @"";
    }
    return [NSString stringWithFormat:@"data:%@;base64,%@",
            [self designLabMIMETypeForURL:url],
            [data base64EncodedStringWithOptions:0]];
}

- (NSString *)designLabHTMLByInliningAssetsInHTML:(NSString *)html baseURL:(NSURL *)baseURL {
    NSMutableString *result = [html mutableCopy] ?: [NSMutableString string];
    NSRegularExpression *linkRegex = [NSRegularExpression regularExpressionWithPattern:@"<link[^>]+>"
                                                                                options:NSRegularExpressionCaseInsensitive
                                                                                  error:nil];
    NSArray<NSTextCheckingResult *> *linkMatches = [linkRegex matchesInString:result options:0 range:NSMakeRange(0, result.length)];
    for (NSTextCheckingResult *match in linkMatches.reverseObjectEnumerator) {
        NSString *tag = [result substringWithRange:match.range];
        NSString *rel = [self designLabAttributeNamed:@"rel" inTag:tag].lowercaseString;
        NSString *href = [self designLabAttributeNamed:@"href" inTag:tag];
        if (![rel containsString:@"stylesheet"] || !href.length) {
            continue;
        }
        NSURL *assetURL = [self designLabResolvedAssetURLForValue:href baseURL:baseURL];
        NSString *css = assetURL ? [NSString stringWithContentsOfURL:assetURL encoding:NSUTF8StringEncoding error:nil] : nil;
        if (!css.length) {
            continue;
        }
        css = [css stringByReplacingOccurrencesOfString:@"</style" withString:@"<\\/style" options:NSCaseInsensitiveSearch range:NSMakeRange(0, css.length)];
        NSString *replacement = [NSString stringWithFormat:@"<style data-aurelian-inlined-asset=\"%@\">%@</style>", href, css];
        [result replaceCharactersInRange:match.range withString:replacement];
    }

    NSRegularExpression *imageRegex = [NSRegularExpression regularExpressionWithPattern:@"<img[^>]+>"
                                                                                 options:NSRegularExpressionCaseInsensitive
                                                                                   error:nil];
    NSArray<NSTextCheckingResult *> *imageMatches = [imageRegex matchesInString:result options:0 range:NSMakeRange(0, result.length)];
    for (NSTextCheckingResult *match in imageMatches.reverseObjectEnumerator) {
        NSString *tag = [result substringWithRange:match.range];
        NSString *src = [self designLabAttributeNamed:@"src" inTag:tag];
        NSURL *assetURL = [self designLabResolvedAssetURLForValue:src baseURL:baseURL];
        NSString *dataURI = assetURL ? [self designLabDataURIForAssetURL:assetURL] : @"";
        if (!dataURI.length) {
            continue;
        }
        NSString *escapedSource = [NSRegularExpression escapedPatternForString:src];
        NSRegularExpression *srcRegex = [NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:@"src\\s*=\\s*(['\"])%@\\1", escapedSource]
                                                                                  options:NSRegularExpressionCaseInsensitive
                                                                                    error:nil];
        NSString *replacement = [NSString stringWithFormat:@"src=\"%@\"", dataURI];
        NSString *newTag = [srcRegex stringByReplacingMatchesInString:tag options:0 range:NSMakeRange(0, tag.length) withTemplate:replacement];
        [result replaceCharactersInRange:match.range withString:newTag];
    }
    return result;
}

- (NSString *)designLabSidecarExtractionScript {
    if (_designLabExtractionScript.length) {
        return _designLabExtractionScript;
    }
    NSString *path = [NSBundle.mainBundle pathForResource:@"design-lab-extract-evidence" ofType:@"js"];
    _designLabExtractionScript = [[NSString alloc] initWithContentsOfFile:path ?: @""
                                                                 encoding:NSUTF8StringEncoding
                                                                    error:nil];
    return _designLabExtractionScript ?: @"";
}

- (void)deliverDesignLabNativeExtractionResult:(NSDictionary *)result sourceURL:(NSURL *)sourceURL {
    if (!result || !_designLabSidecarWebView) {
        return;
    }
    NSDictionary *payload = @{
        @"sourcePath": sourceURL.path ?: @"",
        @"result": result
    };
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab extraction callback failed: %@", error.localizedDescription ?: @"could not serialize payload");
        [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"could not serialize extraction payload"];
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativeExtraction && window.aurelianDesignLabReceiveNativeExtraction(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:^(id callbackResult, NSError *callbackError) {
        if (callbackError) {
            NSLog(@"Design Lab extraction callback failed: %@", callbackError.localizedDescription ?: @"WebKit error");
        }
    }];
}

- (void)extractDesignLabEvidenceForImportedSourceURL:(NSURL *)sourceURL {
    NSString *script = [self designLabSidecarExtractionScript];
    if (!script.length || !sourceURL) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"Design Lab extraction script unavailable"];
        return;
    }
    [_designLabExtractionWebView evaluateJavaScript:script
                                  completionHandler:^(id result, NSError *error) {
        if (error) {
            NSLog(@"Design Lab extraction failed: %@", error.localizedDescription ?: @"WebKit error");
            [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction failed"];
            return;
        }
        if (![result isKindOfClass:NSDictionary.class]) {
            [self deliverDesignLabNativeStatus:@"error" detail:@"Extraction returned no evidence"];
            return;
        }
        [self deliverDesignLabNativeExtractionResult:(NSDictionary *)result sourceURL:sourceURL];
        NSArray *evidence = [result[@"evidence"] isKindOfClass:NSArray.class] ? result[@"evidence"] : @[];
        [self deliverDesignLabNativeStatus:@"extracted" detail:[NSString stringWithFormat:@"%@ observed evidence rows", @(evidence.count)]];
    }];
}

- (void)loadDesignLabSourceForExtractionAtURL:(NSURL *)sourceURL {
    if (!sourceURL) {
        return;
    }
    _designLabExtractionSourceURL = sourceURL;
    [_designLabExtractionWebView loadFileURL:sourceURL allowingReadAccessToURL:sourceURL.URLByDeletingLastPathComponent];
}

- (NSDictionary *)designLabNativeImportPayloadForURL:(NSURL *)url error:(NSError **)error {
    NSURL *htmlURL = [self preferredDesignLabHTMLURLForImportURL:url];
    if (!htmlURL) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.iterm2.designlab"
                                         code:2
                                     userInfo:@{ NSLocalizedDescriptionKey: @"Choose an HTML file or a folder containing index.html" }];
        }
        return nil;
    }
    NSString *html = [NSString stringWithContentsOfURL:htmlURL encoding:NSUTF8StringEncoding error:error];
    if (!html.length) {
        return nil;
    }
    NSString *inlinedHTML = [self designLabHTMLByInliningAssetsInHTML:html baseURL:htmlURL.URLByDeletingLastPathComponent];
    NSString *sourcesRootPath = [[self designLabCanvasRootPath] stringByAppendingPathComponent:@"sources"];
    NSString *slug = [self designLabSlugForPackage:@{ @"name": htmlURL.lastPathComponent ?: @"source" } fallback:@"source"];
    NSString *sourcePackagePath = [sourcesRootPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@", slug, [self designLabTimestampString]]];
    if (![NSFileManager.defaultManager createDirectoryAtPath:sourcePackagePath
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:error]) {
        return nil;
    }
    NSString *sourceHTMLPath = [sourcePackagePath stringByAppendingPathComponent:@"source.html"];
    if (![inlinedHTML writeToFile:sourceHTMLPath atomically:YES encoding:NSUTF8StringEncoding error:error]) {
        return nil;
    }
    NSDictionary *manifest = @{
        @"schemaVersion": @"aurelian.design-source.v1",
        @"originalPath": htmlURL.path ?: @"",
        @"sourcePath": sourceHTMLPath ?: @"",
        @"assetRoot": sourcePackagePath ?: @"",
        @"importedAt": @((long long)NSDate.date.timeIntervalSince1970)
    };
    [self writeDesignLabJSON:manifest toPath:[sourcePackagePath stringByAppendingPathComponent:@"source-manifest.json"] error:nil];
    return @{
        @"name": htmlURL.lastPathComponent ?: @"source.html",
        @"html": inlinedHTML ?: @"",
        @"sourcePath": sourceHTMLPath ?: @"",
        @"assetRoot": sourcePackagePath ?: @""
    };
}

- (void)deliverDesignLabNativeImportPayload:(NSDictionary *)payload {
    if (!payload || !_designLabSidecarWebView) {
        return;
    }
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab import callback failed: %@", error.localizedDescription ?: @"could not serialize payload");
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativeImport && window.aurelianDesignLabReceiveNativeImport(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:^(id result, NSError *callbackError) {
        if (callbackError) {
            NSLog(@"Design Lab import callback failed: %@", callbackError.localizedDescription ?: @"WebKit error");
        }
    }];
}

- (void)deliverDesignLabNativeStatus:(NSString *)status detail:(NSString *)detail {
    if (!_designLabSidecarWebView || !status.length) {
        return;
    }
    NSDictionary *payload = @{
        @"status": status ?: @"",
        @"detail": detail ?: @""
    };
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab status callback failed: %@", error.localizedDescription ?: @"could not serialize payload");
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativeStatus && window.aurelianDesignLabReceiveNativeStatus(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:^(id result, NSError *callbackError) {
        if (callbackError) {
            NSLog(@"Design Lab status callback failed: %@", callbackError.localizedDescription ?: @"WebKit error");
        }
    }];
}

- (void)deliverDesignLabNativePackages:(NSArray<NSDictionary *> *)packages modelsPath:(NSString *)modelsPath {
    NSDictionary *payload = @{
        @"packages": packages ?: @[],
        @"modelsPath": modelsPath ?: @""
    };
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab packages callback failed: %@", error.localizedDescription ?: @"could not serialize payload");
        [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"could not serialize package history"];
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativePackages && window.aurelianDesignLabReceiveNativePackages(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:^(id result, NSError *callbackError) {
        if (callbackError) {
            NSLog(@"Design Lab packages callback failed: %@", callbackError.localizedDescription ?: @"WebKit error");
        }
    }];
}

- (NSArray<NSDictionary *> *)designLabLoadedPackageHistoryFromModelsPath:(NSString *)modelsPath {
    NSArray<NSString *> *fileNames = [NSFileManager.defaultManager contentsOfDirectoryAtPath:modelsPath error:nil];
    if (!fileNames.count) {
        return @[];
    }
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray array];
    for (NSString *fileName in fileNames) {
        if (![fileName.pathExtension.lowercaseString isEqualToString:@"json"]) {
            continue;
        }
        NSString *path = [modelsPath stringByAppendingPathComponent:fileName];
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data.length) {
            continue;
        }
        id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![object isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSDictionary *package = (NSDictionary *)object;
        NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil] ?: @{};
        NSDate *modifiedDate = [attributes[NSFileModificationDate] isKindOfClass:NSDate.class] ? attributes[NSFileModificationDate] : NSDate.distantPast;
        NSDictionary *source = [package[@"source"] isKindOfClass:NSDictionary.class] ? package[@"source"] : @{};
        NSString *nativeSourcePath = [source[@"nativePath"] isKindOfClass:NSString.class] ? source[@"nativePath"] : @"";
        NSString *sourceHTML = nativeSourcePath.length ? ([NSString stringWithContentsOfFile:nativeSourcePath encoding:NSUTF8StringEncoding error:nil] ?: @"") : @"";
        if (!sourceHTML.length && [source[@"snapshotHtml"] isKindOfClass:NSString.class]) {
            sourceHTML = source[@"snapshotHtml"];
        }
        NSArray *components = [package[@"components"] isKindOfClass:NSArray.class] ? package[@"components"] : @[];
        NSDictionary *tokens = [package[@"tokens"] isKindOfClass:NSDictionary.class] ? package[@"tokens"] : @{};
        NSInteger tokenCount = 0;
        for (id value in tokens.allValues) {
            if ([value isKindOfClass:NSArray.class]) {
                tokenCount += [(NSArray *)value count];
            }
        }
        NSDictionary *evidence = [package[@"evidence"] isKindOfClass:NSDictionary.class] ? package[@"evidence"] : @{};
        NSNumber *observedRows = [evidence[@"observedEvidenceRows"] isKindOfClass:NSNumber.class] ? evidence[@"observedEvidenceRows"] : @0;
        NSMutableDictionary *row = [NSMutableDictionary dictionary];
        row[@"name"] = [package[@"name"] isKindOfClass:NSString.class] ? package[@"name"] : fileName.stringByDeletingPathExtension;
        row[@"ver"] = fileName.stringByDeletingPathExtension;
        row[@"meta"] = [NSString stringWithFormat:@"%@ components · %@ tokens · %@ observed · canvas model", @(components.count), @(tokenCount), observedRows];
        row[@"path"] = path ?: @"";
        row[@"modifiedAt"] = @((long long)(modifiedDate.timeIntervalSince1970 * 1000.0));
        row[@"package"] = package;
        if (sourceHTML.length) {
            row[@"sourceHtml"] = sourceHTML;
        }
        [rows addObject:row];
    }
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSNumber *left = [a[@"modifiedAt"] isKindOfClass:NSNumber.class] ? a[@"modifiedAt"] : @0;
        NSNumber *right = [b[@"modifiedAt"] isKindOfClass:NSNumber.class] ? b[@"modifiedAt"] : @0;
        return [right compare:left];
    }];
    if (rows.count > 12) {
        return [rows subarrayWithRange:NSMakeRange(0, 12)];
    }
    return rows;
}

- (void)handleDesignLabLoadPackagesRequest {
    NSString *modelsPath = [[self designLabCanvasRootPath] stringByAppendingPathComponent:@"models"];
    NSArray<NSDictionary *> *packages = [self designLabLoadedPackageHistoryFromModelsPath:modelsPath];
    [self deliverDesignLabNativePackages:packages modelsPath:modelsPath];
}

- (void)handleDesignLabImportRequest {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Choose Design Lab HTML Source";
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.allowedFileTypes = @[ @"html", @"htm" ];
    void (^completion)(NSModalResponse) = ^(NSModalResponse response) {
        if (response != NSModalResponseOK || !panel.URL) {
            return;
        }
        NSError *error = nil;
        NSDictionary *payload = [self designLabNativeImportPayloadForURL:panel.URL error:&error];
        if (!payload) {
            NSString *message = error.localizedDescription ?: @"could not import source";
            NSLog(@"Design Lab import failed: %@", message);
            [self deliverDesignLabNativeStatus:@"error" detail:message];
            return;
        }
        [self deliverDesignLabNativeImportPayload:payload];
        NSString *sourcePath = [payload[@"sourcePath"] isKindOfClass:NSString.class] ? payload[@"sourcePath"] : @"";
        if (sourcePath.length) {
            [self deliverDesignLabNativeStatus:@"extracting" detail:@"Rendering imported source for measured evidence…"];
            [self loadDesignLabSourceForExtractionAtURL:[NSURL fileURLWithPath:sourcePath]];
        }
    };
    if (self.window) {
        [panel beginSheetModalForWindow:self.window completionHandler:completion];
    } else {
        completion([panel runModal]);
    }
}

- (void)handleDesignLabSavePackage:(NSDictionary *)package {
    NSString *modelsPath = [[self designLabCanvasRootPath] stringByAppendingPathComponent:@"models"];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:modelsPath
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:&error]) {
        NSString *message = error.localizedDescription ?: @"could not create models directory";
        NSLog(@"Design Lab save failed: %@", message);
        [self deliverDesignLabNativeStatus:@"error" detail:message];
        return;
    }
    NSString *slug = [self designLabSlugForPackage:package fallback:@"design-package"];
    NSString *path = [modelsPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.json", slug, [self designLabTimestampString]]];
    if (![self writeDesignLabJSON:package toPath:path error:&error]) {
        NSString *message = error.localizedDescription ?: @"could not write model";
        NSLog(@"Design Lab save failed: %@", message);
        [self deliverDesignLabNativeStatus:@"error" detail:message];
        return;
    }
    [self deliverDesignLabNativeStatus:@"saved" detail:path ?: @""];
}

- (void)handleDesignLabExportPackage:(NSDictionary *)package {
    NSString *exportsRootPath = [[self designLabCanvasRootPath] stringByAppendingPathComponent:@"exports"];
    NSString *slug = [self designLabSlugForPackage:package fallback:@"design-package"];
    NSString *exportPath = [exportsRootPath stringByAppendingPathComponent:[NSString stringWithFormat:@"design-%@-%@", slug, [self designLabTimestampString]]];
    NSError *error = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:exportPath
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:&error]) {
        NSString *message = error.localizedDescription ?: @"could not create export directory";
        NSLog(@"Design Lab export failed: %@", message);
        [self deliverDesignLabNativeStatus:@"error" detail:message];
        return;
    }

    NSDictionary *tokens = [package[@"tokens"] isKindOfClass:NSDictionary.class] ? package[@"tokens"] : @{};
    NSArray *components = [package[@"components"] isKindOfClass:NSArray.class] ? package[@"components"] : @[];
    NSArray *regions = [package[@"regions"] isKindOfClass:NSArray.class] ? package[@"regions"] : @[];
    NSDictionary *source = [package[@"source"] isKindOfClass:NSDictionary.class] ? package[@"source"] : @{};
    NSDictionary *evidence = [package[@"evidence"] isKindOfClass:NSDictionary.class] ? package[@"evidence"] : @{};
    NSDictionary *layoutSchema = @{
        @"source": source,
        @"regions": regions
    };
    NSDictionary *sourceReport = @{
        @"source": source,
        @"evidence": evidence,
        @"regionCount": @(regions.count),
        @"componentCount": @(components.count)
    };
    NSDictionary<NSString *, id> *artifacts = @{
        @"design-tokens.json": tokens,
        @"component-manifest.json": components,
        @"layout-schema.json": layoutSchema,
        @"source-report.json": sourceReport,
        @"aurelian-design-package.json": package
    };
    for (NSString *fileName in artifacts) {
        NSString *artifactPath = [exportPath stringByAppendingPathComponent:fileName];
        if (![self writeDesignLabJSON:artifacts[fileName] toPath:artifactPath error:&error]) {
            NSString *message = [NSString stringWithFormat:@"%@: %@", fileName, error.localizedDescription ?: @"could not write artifact"];
            NSLog(@"Design Lab export failed for %@: %@", fileName, error.localizedDescription ?: @"could not write artifact");
            [self deliverDesignLabNativeStatus:@"error" detail:message];
            return;
        }
    }
    [self deliverDesignLabNativeStatus:@"exported" detail:exportPath ?: @""];
}

- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.name isEqualToString:iTermWorkspaceDesignLabMessageHandlerName] ||
        ![message.body isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary *body = (NSDictionary *)message.body;
    NSString *action = [body[@"action"] isKindOfClass:NSString.class] ? body[@"action"] : @"";
    if ([action isEqualToString:@"requestImport"]) {
        [self handleDesignLabImportRequest];
        return;
    }
    if ([action isEqualToString:@"loadPackages"]) {
        [self handleDesignLabLoadPackagesRequest];
        return;
    }
    NSDictionary *package = [body[@"package"] isKindOfClass:NSDictionary.class] ? body[@"package"] : @{};
    if (package.count == 0) {
        return;
    }
    if ([action isEqualToString:@"savePackage"]) {
        [self handleDesignLabSavePackage:package];
    } else if ([action isEqualToString:@"exportPackage"]) {
        [self handleDesignLabExportPackage:package];
    }
}

- (NSURL *)designLabApplicationURL {
    NSString *path = [NSBundle.mainBundle pathForResource:@"aurelian-design-lab" ofType:@"html"];
    return path.length ? [NSURL fileURLWithPath:path] : nil;
}

- (void)openDesignLabApplicationInSidecar {
    self.selectedModeIndex = 2;
    NSURL *appURL = [self designLabApplicationURL];
    if (appURL && !_designLabSidecarWebViewLoaded) {
        [_designLabSidecarWebView loadFileURL:appURL allowingReadAccessToURL:appURL.URLByDeletingLastPathComponent];
        _designLabSidecarWebViewLoaded = YES;
    }
    [self setNeedsLayout:YES];
    [self.window makeFirstResponder:_designLabSidecarWebView];
}

- (void)updateBrowserURLFieldEditorTextColor {
    NSText *editor = _browserURLField.currentEditor;
    if (!editor) {
        return;
    }
    NSColor *textColor = _browserURLField.textColor ?: NSColor.labelColor;
    editor.textColor = textColor;
    if ([editor isKindOfClass:NSTextView.class]) {
        NSTextView *textView = (NSTextView *)editor;
        textView.appearance = _browserURLField.appearance;
        textView.textColor = textColor;
        textView.insertionPointColor = textColor;
        NSMutableDictionary<NSAttributedStringKey, id> *typingAttributes = [textView.typingAttributes mutableCopy] ?: [NSMutableDictionary dictionary];
        typingAttributes[NSForegroundColorAttributeName] = textColor;
        typingAttributes[NSFontAttributeName] = _browserURLField.font ?: [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
        textView.typingAttributes = typingAttributes;
    }
}

- (void)controlTextDidBeginEditing:(NSNotification *)notification {
    if (notification.object == _browserURLField) {
        [self updateBrowserURLFieldEditorTextColor];
    }
}

- (void)controlTextDidChange:(NSNotification *)notification {
    if (notification.object == _browserURLField) {
        [self updateBrowserURLFieldEditorTextColor];
    }
}

- (void)browserURLFieldDidSubmit:(id)sender {
    [self loadBrowserURL:[self browserURLForLocationString:_browserURLField.stringValue]];
}

- (void)browserTabButtonDidClick:(NSButton *)sender {
    [self selectBrowserTabAtIndex:sender.tag];
}

- (void)browserCloseTabButtonDidClick:(NSButton *)sender {
    if ([self confirmCloseBrowserTabAtIndex:sender.tag]) {
        [self closeBrowserTabAtIndex:sender.tag];
    }
}

- (void)browserAddTabButtonDidClick:(id)sender {
    [self createBrowserTabWithURL:nil selecting:YES];
    [self.window makeFirstResponder:_browserURLField];
}

- (void)browserNewBlankTabMenuItemDidClick:(id)sender {
    [self createBrowserTabWithURL:nil selecting:YES];
    [self.window makeFirstResponder:_browserURLField];
}

- (void)browserDuplicateCurrentTabMenuItemDidClick:(id)sender {
    [self createBrowserTabWithURL:_browserWebView.URL selecting:YES];
    [self.window makeFirstResponder:_browserURLField];
}

- (void)browserBackButtonDidClick:(id)sender {
    [_browserWebView goBack];
    [self updateBrowserControls];
}

- (void)browserForwardButtonDidClick:(id)sender {
    [_browserWebView goForward];
    [self updateBrowserControls];
}

- (void)browserReloadButtonDidClick:(id)sender {
    if (_browserWebView.loading) {
        [_browserWebView stopLoading];
        _browserReloadButton.title = @"↻";
    } else if (_browserWebView.URL) {
        [_browserWebView reload];
    } else {
        [self browserURLFieldDidSubmit:sender];
    }
    [self updateBrowserControls];
}

- (void)updateBrowserControls {
    _browserBackButton.enabled = _browserHasLoadedRequest && _browserWebView.canGoBack;
    _browserForwardButton.enabled = _browserHasLoadedRequest && _browserWebView.canGoForward;
    _browserReloadButton.enabled = _browserHasLoadedRequest;
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0) {
        return;
    }
    [self setBrowserTabHasLoadedRequest:YES atIndex:index];
    if (index == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"×";
        [self updateBrowserControls];
    }
}

#pragma mark - iTermSidecarBrowserAdapterDelegate
// The adapter forwards iTermBrowserManager events. For adapter-vended tabs the
// manager owns navigationDelegate/UIDelegate directly, so the WK* methods
// above never fire — these delegate hooks replace them for those tabs.

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
                 didUpdateURL:(NSString *)url {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0) {
        return;
    }
    if (index == _activeBrowserTabIndex) {
        _browserURLField.stringValue = url ?: @"";
    }
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
               didUpdateTitle:(NSString *)title {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0 || index >= (NSInteger)_browserTabButtons.count) {
        return;
    }
    _browserTabButtons[index].title = [self browserTabTitleForURL:webView.URL fallback:title.length ? title : _browserTabButtons[index].title];
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
             didUpdateFavicon:(NSImage *)favicon {
    // Sidecar tab buttons show titles only; favicons aren't currently rendered.
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
            didUpdateCanGoBack:(BOOL)canGoBack
                  canGoForward:(BOOL)canGoForward {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0 || index != _activeBrowserTabIndex) {
        return;
    }
    [self updateBrowserControls];
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
           didStartNavigation:(BOOL)didStart {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0) {
        return;
    }
    [self setBrowserTabHasLoadedRequest:YES atIndex:index];
    if (index == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"×";
        [self updateBrowserControls];
    }
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
                      webView:(WKWebView *)webView
          didFinishNavigation:(BOOL)didFinish {
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0) {
        return;
    }
    [self setBrowserTabHasLoadedRequest:YES atIndex:index];
    if (index < (NSInteger)_browserTabButtons.count) {
        _browserTabButtons[index].title = [self browserTabTitleForURL:webView.URL fallback:_browserTabButtons[index].title];
    }
    if (index == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        _browserURLField.stringValue = webView.URL.absoluteString ?: _browserURLField.stringValue ?: @"";
        [self updateBrowserControls];
        [self writeSidecarContextFileWithURL:webView.URL title:webView.title];
    }
}

- (void)sidecarBrowserAdapter:(iTermSidecarBrowserAdapter *)adapter
            openNewTabForURL:(NSURL *)url {
    [self createBrowserTabWithURL:url selecting:YES];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView == _designLabExtractionWebView) {
        [self extractDesignLabEvidenceForImportedSourceURL:_designLabExtractionSourceURL];
        return;
    }
    NSInteger index = [self browserTabIndexForWebView:webView];
    if (index < 0) {
        return;
    }
    [self setBrowserTabHasLoadedRequest:YES atIndex:index];
    if (index < (NSInteger)_browserTabButtons.count) {
        _browserTabButtons[index].title = [self browserTabTitleForURL:webView.URL fallback:_browserTabButtons[index].title];
    }
    if (index == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        _browserURLField.stringValue = webView.URL.absoluteString ?: _browserURLField.stringValue ?: @"";
        [self updateBrowserControls];
        [self writeSidecarContextFileWithURL:webView.URL title:webView.title];
    }
}

- (void)writeSidecarContextFileWithURL:(NSURL *)url title:(NSString *)title {
    if (!url) {
        return;
    }
    NSString *agentDir = [NSHomeDirectory() stringByAppendingPathComponent:@".twin-sparrow/agent/sidecar"];
    NSError *error = nil;
    [[NSFileManager defaultManager] createDirectoryAtPath:agentDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:&error];
    if (error) {
        return;
    }
    NSString *path = [agentDir stringByAppendingPathComponent:@"current.json"];
    NSDictionary *payload = @{
        @"url": url.absoluteString ?: @"",
        @"title": title ?: @"",
        @"timestamp": @((long long)[NSDate.date timeIntervalSince1970]),
        @"contextSource": @{
            @"kind": @"browser-page",
            @"origin": @"browser",
            @"locator": url.absoluteString ?: @"",
            @"state": @"visible",
            @"admitted": @NO
        }
    };
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (jsonData) {
        [jsonData writeToFile:path atomically:YES];
    }
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView == _designLabExtractionWebView) {
        [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction page load failed"];
        return;
    }
    if ([self browserTabIndexForWebView:webView] == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        [self updateBrowserControls];
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView == _designLabExtractionWebView) {
        [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction page load failed"];
        return;
    }
    if ([self browserTabIndexForWebView:webView] == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        [self updateBrowserControls];
    }
}

- (WKWebView *)webView:(WKWebView *)webView
createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
   forNavigationAction:(WKNavigationAction *)navigationAction
        windowFeatures:(WKWindowFeatures *)windowFeatures {
    if ((navigationAction.targetFrame == nil || !navigationAction.targetFrame.isMainFrame) && navigationAction.request.URL) {
        return [self createBrowserTabWithURL:navigationAction.request.URL
                               configuration:configuration
                                   selecting:YES];
    }
    return nil;
}

- (void)rebuildFileLabels {
    for (iTermWorkspaceSidecarFileRow *row in _fileRows) {
        [row removeFromSuperview];
    }
    [_fileRows removeAllObjects];
    if (!_fileListView) {
        return;
    }

    const CGFloat rowWidth = MAX(0, NSWidth(_fileListView.bounds) - 8);
    NSUInteger rowIndex = 0;
    for (NSDictionary *fileItem in self.fileItems) {
        if (![fileItem isKindOfClass:NSDictionary.class]) {
            continue;
        }
        // The identity root item drives the Context header, not a workbench row.
        if ([fileItem[iTermWorkspaceSidecarFileItemRootKey] boolValue]) {
            continue;
        }
        iTermWorkspaceSidecarFileRow *row = [[iTermWorkspaceSidecarFileRow alloc]
            initWithFrame:NSMakeRect(0,
                                     rowIndex * kWorkspaceSidecarFileRowHeight,
                                     rowWidth,
                                     kWorkspaceSidecarFileRowHeight)];
        row.autoresizingMask = NSViewWidthSizable;
        row.title = [fileItem[iTermWorkspaceSidecarFileItemNameKey] isKindOfClass:NSString.class] ? fileItem[iTermWorkspaceSidecarFileItemNameKey] : @"";
        row.path = [fileItem[iTermWorkspaceSidecarFileItemPathKey] isKindOfClass:NSString.class] ? fileItem[iTermWorkspaceSidecarFileItemPathKey] : @"";
        row.directory = [fileItem[iTermWorkspaceSidecarFileItemIsDirectoryKey] boolValue];
        row.expanded = [fileItem[iTermWorkspaceSidecarFileItemExpandedKey] boolValue];
        row.inert = [fileItem[iTermWorkspaceSidecarFileItemInertKey] boolValue];
        row.sectionHeader = [fileItem[iTermWorkspaceSidecarFileItemSectionHeaderKey] boolValue];
        row.gitStatus = [fileItem[iTermWorkspaceSidecarFileItemGitStatusKey] isKindOfClass:NSString.class] ? fileItem[iTermWorkspaceSidecarFileItemGitStatusKey] : @"";
        row.contextSourceKind = [fileItem[iTermWorkspaceSidecarFileItemContextSourceKindKey] isKindOfClass:NSString.class] ? fileItem[iTermWorkspaceSidecarFileItemContextSourceKindKey] : @"";
        row.depth = [fileItem[iTermWorkspaceSidecarFileItemDepthKey] integerValue];
        row.fileSelected = row.path.length && [row.path isEqualToString:self.selectedFilePath ?: @""];
        row.hoverSuppressed = _fileListHoverSuppressed;
        row.target = self;
        row.action = @selector(fileRowDidClick:);
        [_fileListView addSubview:row];
        [_fileRows addObject:row];
        rowIndex++;
    }
    [self setNeedsLayout:YES];
}

- (void)fileRowDidClick:(iTermWorkspaceSidecarFileRow *)sender {
    if (sender.inert || !sender.path.length) {
        return;
    }
    self.selectedFilePath = sender.path;
    if (sender.directory) {
        if (sender.activatedByDoubleClick) {
            return;
        }
        [self.delegate workspaceSidecarView:self
                       didClickFileWithPath:sender.path
                                isDirectory:YES];
        return;
    }
    [self.delegate workspaceSidecarView:self
                   didClickFileWithPath:sender.path
                            isDirectory:NO];
}

// Small mono uppercase header row used to visually group the file-row menu.
// Same disabled-header pattern used by the workspace-settings menu on the rail.
- (NSMenuItem *)sidecarFileMenuSectionHeader:(NSString *)title {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
    NSFont *font = [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightSemibold];
    NSDictionary *attributes = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor],
        NSKernAttributeName: @1.6,
    };
    item.attributedTitle = [[NSAttributedString alloc] initWithString:title.uppercaseString
                                                           attributes:attributes];
    item.enabled = NO;
    return item;
}

- (NSMenu *)workspaceSidecarFileRow:(iTermWorkspaceSidecarFileRow *)row menuForEvent:(NSEvent *)event {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];

    // Section 1 — OPEN
    NSMutableArray<NSMenuItem *> *openItems = [NSMutableArray array];
    if (!row.directory) {
        NSMenuItem *openItem = [[NSMenuItem alloc] initWithTitle:@"Open"
                                                          action:@selector(openFileFromMenu:)
                                                   keyEquivalent:@""];
        openItem.target = self;
        openItem.representedObject = row.path;
        [openItems addObject:openItem];

        if (iTermWorkspaceSidecarPathIsHTMLFile(row.path)) {
            NSMenuItem *openInBrowserItem = [[NSMenuItem alloc] initWithTitle:@"Open in Browser"
                                                                       action:@selector(openHTMLFileInBrowserFromMenu:)
                                                                keyEquivalent:@""];
            openInBrowserItem.target = self;
            openInBrowserItem.representedObject = row.path;
            [openItems addObject:openInBrowserItem];
        }

        NSURL *warpURL = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"dev.warp.Warp-Stable"] ?: [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.warp.Warp"];
        NSMenuItem *openInWarpItem = [[NSMenuItem alloc] initWithTitle:@"Open in Warp"
                                                                action:@selector(openFileInApplicationFromMenu:)
                                                         keyEquivalent:@""];
        openInWarpItem.target = self;
        openInWarpItem.enabled = (warpURL != nil);
        if (warpURL) {
            openInWarpItem.representedObject = @{ @"path": row.path, @"applicationURL": warpURL };
        }
        [openItems addObject:openInWarpItem];

        NSMenuItem *openWithItem = [[NSMenuItem alloc] initWithTitle:@"Open With"
                                                              action:nil
                                                       keyEquivalent:@""];
        openWithItem.submenu = [self openWithMenuForPath:row.path];
        [openItems addObject:openWithItem];
    }
    if (openItems.count > 0) {
        [menu addItem:[self sidecarFileMenuSectionHeader:@"Open"]];
        for (NSMenuItem *item in openItems) {
            [menu addItem:item];
        }
    }

    // Section 2 — AURELIAN (Canvas / Design / Plan surfaces)
    NSMutableArray<NSMenuItem *> *aurelianItems = [NSMutableArray array];
    const BOOL rowAlreadyPromoted = [row.contextSourceKind isEqualToString:@"canvas-artifact"] ||
            [row.contextSourceKind isEqualToString:@"design-model"];
    const BOOL rowCanPromote = !row.inert && !rowAlreadyPromoted;
    if (rowCanPromote) {
        NSMenuItem *newCanvasItem = [[NSMenuItem alloc] initWithTitle:@"Promote to Canvas"
                                                               action:@selector(newCanvasArtifactFromMenu:)
                                                        keyEquivalent:@""];
        newCanvasItem.target = self;
        newCanvasItem.representedObject = row.path;
        [aurelianItems addObject:newCanvasItem];
    }
    if (iTermWorkspaceSidecarPathIsActiveCanvasArtifact(row.path)) {
        NSMenuItem *removeCanvasItem = [[NSMenuItem alloc] initWithTitle:@"Remove Canvas Artifact"
                                                                  action:@selector(removeCanvasArtifactFromMenu:)
                                                           keyEquivalent:@""];
        removeCanvasItem.target = self;
        removeCanvasItem.representedObject = row.path;
        [aurelianItems addObject:removeCanvasItem];
    }
    if (row.directory) {
        NSMenuItem *newPlanItem = [[NSMenuItem alloc] initWithTitle:@"New Plan Artifact"
                                                             action:@selector(newPlanArtifactFromMenu:)
                                                      keyEquivalent:@""];
        newPlanItem.target = self;
        newPlanItem.representedObject = row.path;
        [aurelianItems addObject:newPlanItem];
    }
    if ([row.contextSourceKind isEqualToString:@"design-model"]) {
        NSMenuItem *openInspectorItem = [[NSMenuItem alloc] initWithTitle:@"Open Design Model Inspector"
                                                                   action:@selector(openDesignModelInspectorFromMenu:)
                                                            keyEquivalent:@""];
        openInspectorItem.target = self;
        openInspectorItem.representedObject = row.path;
        [aurelianItems addObject:openInspectorItem];
    }
    if (aurelianItems.count > 0) {
        if (menu.numberOfItems > 0) {
            [menu addItem:[NSMenuItem separatorItem]];
        }
        [menu addItem:[self sidecarFileMenuSectionHeader:@"Aurelian"]];
        for (NSMenuItem *item in aurelianItems) {
            [menu addItem:item];
        }
    }

    // Section 3 — REVEAL & COPY (always present)
    if (menu.numberOfItems > 0) {
        [menu addItem:[NSMenuItem separatorItem]];
    }
    [menu addItem:[self sidecarFileMenuSectionHeader:@"Reveal & Copy"]];
    NSMenuItem *revealItem = [[NSMenuItem alloc] initWithTitle:@"Reveal in Finder"
                                                        action:@selector(revealFileFromMenu:)
                                                 keyEquivalent:@""];
    revealItem.target = self;
    revealItem.representedObject = row.path;
    [menu addItem:revealItem];
    [self addMenuItemWithTitle:@"Copy Path" action:@selector(copyPathFromMenu:) row:row toMenu:menu];
    [self addMenuItemWithTitle:@"Copy Relative Path" action:@selector(copyRelativePathFromMenu:) row:row toMenu:menu];
    [self addMenuItemWithTitle:@"Insert Path" action:@selector(insertPathFromMenu:) row:row toMenu:menu];
    [self addMenuItemWithTitle:@"Insert Relative Path" action:@selector(insertRelativePathFromMenu:) row:row toMenu:menu];

    return menu;
}

- (NSMenu *)openWithMenuForPath:(NSString *)path {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Open With"];
    NSURL *fileURL = [NSURL fileURLWithPath:path];
    NSArray<NSURL *> *applicationURLs = [NSWorkspace.sharedWorkspace URLsForApplicationsToOpenURL:fileURL];
    NSUInteger count = 0;
    for (NSURL *applicationURL in applicationURLs) {
        if (count >= 12) {
            break;
        }
        NSString *title = applicationURL.lastPathComponent.stringByDeletingPathExtension;
        if (!title.length) {
            continue;
        }
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                      action:@selector(openFileInApplicationFromMenu:)
                                               keyEquivalent:@""];
        item.target = self;
        item.representedObject = @{ @"path": path, @"applicationURL": applicationURL };
        [menu addItem:item];
        count++;
    }
    if (menu.itemArray.count == 0) {
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"No Applications Found"
                                                      action:nil
                                               keyEquivalent:@""];
        item.enabled = NO;
        [menu addItem:item];
    }
    return menu;
}

- (void)addMenuItemWithTitle:(NSString *)title
                      action:(SEL)action
                         row:(iTermWorkspaceSidecarFileRow *)row
                      toMenu:(NSMenu *)menu {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    item.representedObject = row.path;
    [menu addItem:item];
}

- (NSString *)relativePathForPath:(NSString *)path {
    if (!self.directory.length || !path.length) {
        return path ?: @"";
    }
    NSString *prefix = [self.directory stringByAppendingString:@"/"];
    if ([path isEqualToString:self.directory]) {
        return @".";
    }
    if ([path hasPrefix:prefix]) {
        return [path substringFromIndex:prefix.length];
    }
    return path;
}

- (void)openFileFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    if (path.length) {
        [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path]];
    }
}

- (void)openHTMLFileInBrowserFromMenu:(NSMenuItem *)sender {
    [self openHTMLFileInBrowserAtPath:sender.representedObject];
}

- (void)openDesignModelInspectorFromMenu:(NSMenuItem *)sender {
    [self.delegate workspaceSidecarView:self
                   didClickFileWithPath:sender.representedObject ?: @""
                            isDirectory:NO];
}

- (void)openFileInApplicationFromMenu:(NSMenuItem *)sender {
    NSDictionary *payload = sender.representedObject;
    NSString *path = payload[@"path"];
    NSURL *applicationURL = payload[@"applicationURL"];
    if (!path.length || !applicationURL) {
        return;
    }
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    [NSWorkspace.sharedWorkspace openURLs:@[ [NSURL fileURLWithPath:path] ]
                     withApplicationAtURL:applicationURL
                            configuration:configuration
                        completionHandler:nil];
}

- (void)revealFileFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    if (path.length) {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:path] ]];
    }
}

- (void)newPlanArtifactFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionNewPlanArtifact
                                   path:path ?: @""
                            isDirectory:YES];
}

- (void)newCanvasArtifactFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionNewCanvasArtifact
                                   path:path ?: @""
                            isDirectory:NO];
}


- (void)removeCanvasArtifactFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionRemoveCanvasArtifact
                                   path:path ?: @""
                            isDirectory:NO];
}

- (void)insertPathFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionInsertPath
                                   path:path ?: @""
                            isDirectory:NO];
}

- (void)insertRelativePathFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    [self.delegate workspaceSidecarView:self
                   didRequestMenuAction:iTermWorkspaceSidecarMenuActionInsertRelativePath
                                   path:[self relativePathForPath:path]
                            isDirectory:NO];
}

- (void)copyPathFromMenu:(NSMenuItem *)sender {
    [self copyStringToPasteboard:sender.representedObject ?: @""];
}

- (void)copyRelativePathFromMenu:(NSMenuItem *)sender {
    [self copyStringToPasteboard:[self relativePathForPath:sender.representedObject]];
}

- (void)copyStringToPasteboard:(NSString *)string {
    NSPasteboard *pasteboard = NSPasteboard.generalPasteboard;
    [pasteboard clearContents];
    [pasteboard setString:string ?: @"" forType:NSPasteboardTypeString];
}

- (NSString *)workspaceSidecarDisplayPathForDirectory:(NSString *)directory {
    NSString *home = NSHomeDirectory();
    if (directory.length && home.length && [directory hasPrefix:home]) {
        NSString *suffix = [directory substringFromIndex:home.length];
        if (suffix.length == 0) {
            return @"~";
        }
        return [@"~" stringByAppendingString:suffix];
    }
    return directory.length ? directory : @"unavailable";
}

- (BOOL)workspaceSidecarDirectoryIsAvailable:(NSString *)directory {
    if (!directory.length) {
        return NO;
    }
    BOOL isDirectory = NO;
    return [NSFileManager.defaultManager fileExistsAtPath:directory
                                               isDirectory:&isDirectory] && isDirectory;
}

- (NSString *)workspaceSidecarStatusForDirectory:(NSString *)directory {
    if (!directory.length) {
        return @"disabled";
    }
    if ([self workspaceSidecarDirectoryIsAvailable:directory]) {
        return @"available";
    }
    return @"stale";
}

- (NSString *)workspaceSidecarEmptyDetailForStatus:(NSString *)status {
    if ([status isEqualToString:@"disabled"]) {
        return @"Open a local shell directory to populate Context.";
    }
    if ([status isEqualToString:@"stale"]) {
        return @"The active terminal directory is no longer available.";
    }
    return @"This directory is empty.";
}

- (void)updateCopy {
    NSString *status = [self workspaceSidecarStatusForDirectory:self.directory];
    switch (self.selectedModeIndex) {
        case 1: // Web
            _titleLabel.stringValue = @"";
            _emptyTitleLabel.stringValue = @"";
            _emptyDetailLabel.stringValue = @"";
            break;
        case 2: // Design
            _titleLabel.stringValue = @"Design Lab";
            _emptyTitleLabel.stringValue = @"Design Lab";
            _emptyDetailLabel.stringValue = [status isEqualToString:@"available"] ?
                    @"Open a source folder, then promote pages into Canvas." :
                    @"Open a Mac folder to use as the Design source.";
            break;
        default: // Context
            _titleLabel.stringValue = @"Context";
            _emptyTitleLabel.stringValue = @"Context";
            _emptyDetailLabel.stringValue = [status isEqualToString:@"available"] ?
                    @"Open a folder to choose the Sidecar source." :
                    [self workspaceSidecarEmptyDetailForStatus:status];
            break;
    }
    _subtitleLabel.stringValue = @"";
    NSString *displayPath = [self workspaceSidecarDisplayPathForDirectory:self.directory];
    _directoryLabel.stringValue = [NSString stringWithFormat:@"Source %@", displayPath];

    NSDictionary *rootItem = [self.fileItems.firstObject isKindOfClass:NSDictionary.class] ? self.fileItems.firstObject : @{};
    NSString *sourceOrigin = [rootItem[iTermWorkspaceSidecarFileItemContextSourceOriginKey] isKindOfClass:NSString.class] ? rootItem[iTermWorkspaceSidecarFileItemContextSourceOriginKey] : @"terminal";
    NSString *sourceKind = [rootItem[iTermWorkspaceSidecarFileItemContextSourceKindKey] isKindOfClass:NSString.class] ? rootItem[iTermWorkspaceSidecarFileItemContextSourceKindKey] : @"directory";
    const BOOL sourceAdmitted = [rootItem[iTermWorkspaceSidecarFileItemContextSourceAdmittedKey] boolValue];
    NSString *sourceName = self.directory.lastPathComponent.length ? self.directory.lastPathComponent : displayPath;
    _contextEyebrowLabel.stringValue = @"Context source";
    _contextSourceTitleLabel.stringValue = sourceName.length ? sourceName : @"No source selected";
    _contextSourcePathLabel.stringValue = displayPath;
    // Provenance demoted to a single quiet metadata line; the admitted/not-admitted
    // epistemic signal is preserved (moved into the footnote below), not deleted.
    _contextOriginLabel.stringValue = [NSString stringWithFormat:@"origin %@ · kind %@ · %@",
                                       sourceOrigin, sourceKind, sourceAdmitted ? @"admitted" : @"not admitted"];
    _contextAdmissionLabel.stringValue = @"";
    _contextBoundaryLabel.stringValue = @"Console at rest — a plan, debug, learn, or research artifact will render here. Not admitted as evidence by itself.";

    // Console header (mode 0 with an active artifact). The lens keys off the
    // artifact_type; provenance labels above stay as the empty state.
    if (_activeArtifactPath.length) {
        iTermConsoleLensDescriptor lens = iTermConsoleLensDescriptorForArtifactType(_activeArtifactType);
        _consoleEyebrowLabel.stringValue = lens.eyebrow;
        _consoleEyebrowLabel.textColor = lens.accent;
        _consoleTitleLabel.stringValue = _activeArtifactTitle.length ? _activeArtifactTitle : @"Untitled";
        _consoleStatusLabel.stringValue = _activeArtifactStatus.length ? _activeArtifactStatus : @"";
        _consoleStatusLabel.textColor = [lens.accent colorWithAlphaComponent:0.9];
    }
    [self setNeedsLayout:YES];
}

- (void)layout {
    [super layout];

    const CGFloat width = NSWidth(self.bounds);
    const CGFloat contentWidth = MAX(0, width - kWorkspaceSidecarInset * 2);
    CGFloat y = kWorkspaceSidecarInset;

    const BOOL showingContext = (self.selectedModeIndex == 0);
    // Mode 0 renders the Console when a work-mode artifact is active; otherwise
    // it falls back to the provenance card (empty state).
    const BOOL showingConsoleArtifact = showingContext && _activeArtifactPath.length > 0;
    const BOOL showingContextCard = showingContext && !showingConsoleArtifact;
    // Provenance header only for Context (Web=1, Design=2 have their own chrome).
    const BOOL showingProvenance = (self.selectedModeIndex == 0);
    const BOOL showingProvenanceHeader = showingProvenance && !showingConsoleArtifact;
    _titleLabel.hidden = !showingProvenanceHeader;
    _subtitleLabel.hidden = YES;
    _directoryLabel.hidden = !showingProvenanceHeader;
    _sourceOpenFolderButton.hidden = !showingProvenanceHeader;
    _contextCardView.hidden = !showingContextCard;
    _contextEyebrowLabel.hidden = !showingContextCard;
    _contextSourceTitleLabel.hidden = !showingContextCard;
    _contextSourcePathLabel.hidden = !showingContextCard;
    _contextOriginLabel.hidden = !showingContextCard;
    _contextAdmissionLabel.hidden = !showingContextCard;
    // Session workbench: working-set rows show in Context-at-rest, below the
    // identity card. When a console artifact renders, it takes the space.
    const BOOL showingWorkbench = showingContextCard && _fileRows.count > 0;
    // The boundary "console at rest" hint only shows when there is no workbench.
    _contextBoundaryLabel.hidden = !showingContextCard || showingWorkbench;
    _fileScrollView.hidden = !showingWorkbench;
    _consoleEyebrowLabel.hidden = !showingConsoleArtifact;
    _consoleTitleLabel.hidden = !showingConsoleArtifact;
    _consoleStatusLabel.hidden = !showingConsoleArtifact;
    _consoleScrollView.hidden = !showingConsoleArtifact;
    _titleLabel.frame = NSZeroRect;
    _subtitleLabel.frame = NSZeroRect;
    _directoryLabel.frame = NSZeroRect;
    _sourceOpenFolderButton.frame = NSZeroRect;
    _contextCardView.frame = NSZeroRect;

    _toggleButton.frame = NSMakeRect(NSWidth(self.bounds) - kWorkspaceSidecarInset - 28,
                                     y,
                                     28,
                                     24);
    _expandButton.frame = NSMakeRect(NSMinX(_toggleButton.frame) - 34,
                                     y,
                                     28,
                                     24);
    _modeControl.frame = NSMakeRect(kWorkspaceSidecarInset,
                                    y,
                                    MIN(168, MAX(0, contentWidth - 70)),
                                    24);
    y += 34;

    if (showingProvenanceHeader) {
        const CGFloat sourceButtonWidth = 84;
        _titleLabel.frame = NSMakeRect(kWorkspaceSidecarInset,
                                       y,
                                       MAX(0, contentWidth - sourceButtonWidth - 8),
                                       17);
        _sourceOpenFolderButton.frame = NSMakeRect(kWorkspaceSidecarInset + contentWidth - sourceButtonWidth,
                                                   y - 3,
                                                   sourceButtonWidth,
                                                   24);
        _directoryLabel.frame = NSMakeRect(kWorkspaceSidecarInset,
                                           y + 24,
                                           contentWidth,
                                           14);
        y += 48;
    }

    _resizeHandleView.frame = NSMakeRect(0, 0, 7, NSHeight(self.bounds));

    // Files mode removed from Sidecar — left rail owns the explorer.
    const BOOL showingFiles = NO;
    const BOOL showingBrowse = (self.selectedModeIndex == 1);
    const BOOL showingDesignLab = (self.selectedModeIndex == 2);
    for (NSButton *button in _browserTabButtons) {
        button.hidden = !showingBrowse;
    }
    _browserAddTabButton.hidden = !showingBrowse;
    _browserBackButton.hidden = !showingBrowse;
    _browserForwardButton.hidden = !showingBrowse;
    _browserReloadButton.hidden = !showingBrowse;
    _browserMenuButton.hidden = !showingBrowse;
    _browserURLField.hidden = !showingBrowse;
    [_browserWebViews enumerateObjectsUsingBlock:^(WKWebView *webView, NSUInteger index, BOOL *stop) {
        webView.hidden = !showingBrowse || ((NSInteger)index != _activeBrowserTabIndex) || ![self browserTabHasLoadedRequestAtIndex:(NSInteger)index];
    }];
    _designLabSidecarWebView.hidden = !showingDesignLab;
    _emptyEmblemView.hidden = showingContext || showingFiles || showingBrowse || showingDesignLab;
    _browserEmblemView.hidden = !showingBrowse || _browserHasLoadedRequest;
    _emptyTitleLabel.hidden = showingContext || showingFiles || showingBrowse || showingDesignLab;
    _emptyDetailLabel.hidden = showingContext || showingFiles || showingBrowse || showingDesignLab;
    _browserAddFavoriteButton.hidden = !showingBrowse || !_browserHasLoadedRequest;
    _browserFavoritesMenuButton.hidden = !showingBrowse;
    _browserAppleTVButton.hidden = !showingBrowse;
    for (NSButton *button in _browserFavoriteButtons) {
        button.hidden = !showingBrowse;
    }
    _browserServersTitleLabel.hidden = !showingBrowse || _browserHasLoadedRequest;
    _browserServersDetailLabel.hidden = !showingBrowse || _browserHasLoadedRequest;
    _browserShowAllButton.hidden = !showingBrowse || _browserHasLoadedRequest;

    if (showingContextCard) {
        const CGFloat cardHeight = 138;
        _contextCardView.frame = NSMakeRect(kWorkspaceSidecarInset,
                                            y,
                                            contentWidth,
                                            cardHeight);
        const CGFloat cardInset = 12;
        const CGFloat cardWidth = MAX(0, contentWidth - cardInset * 2);
        _contextEyebrowLabel.frame = NSMakeRect(cardInset, 12, cardWidth, 12);
        _contextSourceTitleLabel.frame = NSMakeRect(cardInset, 30, cardWidth, 17);
        _contextSourcePathLabel.frame = NSMakeRect(cardInset, 51, cardWidth, 14);
        _contextOriginLabel.frame = NSMakeRect(cardInset, 74, cardWidth, 13);
        _contextAdmissionLabel.frame = NSZeroRect;
        _contextBoundaryLabel.frame = NSMakeRect(cardInset, 95, cardWidth, 36);
        if (showingWorkbench) {
            // Working set (git Changes + Open editors) below the identity card.
            const CGFloat listTop = y + cardHeight + 8;
            const CGFloat listHeight = MAX(0, NSHeight(self.bounds) - listTop - kWorkspaceSidecarInset);
            _fileScrollView.frame = NSMakeRect(kWorkspaceSidecarInset, listTop, contentWidth, listHeight);
            const CGFloat rowWidth = contentWidth;
            const CGFloat totalHeight = (CGFloat)_fileRows.count * kWorkspaceSidecarFileRowHeight;
            _fileListView.frame = NSMakeRect(0, 0, rowWidth, MAX(totalHeight, listHeight));
            NSUInteger reflowIndex = 0;
            for (iTermWorkspaceSidecarFileRow *row in _fileRows) {
                row.frame = NSMakeRect(0,
                                       reflowIndex * kWorkspaceSidecarFileRowHeight,
                                       rowWidth,
                                       kWorkspaceSidecarFileRowHeight);
                reflowIndex++;
            }
        } else {
            _fileScrollView.frame = NSZeroRect;
        }
    } else if (showingConsoleArtifact) {
        _consoleEyebrowLabel.frame = NSMakeRect(kWorkspaceSidecarInset, y, contentWidth, 12);
        const CGFloat statusWidth = 96;
        _consoleStatusLabel.frame = NSMakeRect(kWorkspaceSidecarInset + contentWidth - statusWidth, y + 15, statusWidth, 15);
        _consoleTitleLabel.frame = NSMakeRect(kWorkspaceSidecarInset, y + 15, MAX(0, contentWidth - statusWidth - 8), 20);
        const CGFloat headerBottom = y + 42;
        _consoleScrollView.frame = NSMakeRect(kWorkspaceSidecarInset,
                                              headerBottom,
                                              contentWidth,
                                              MAX(0, NSHeight(self.bounds) - headerBottom - kWorkspaceSidecarInset));
        _consoleTextView.textContainer.containerSize = NSMakeSize(contentWidth, CGFLOAT_MAX);
        [_consoleTextView setFrameSize:NSMakeSize(contentWidth, MAX(NSHeight(_consoleScrollView.contentView.bounds), NSHeight(_consoleTextView.frame)))];
    }

    if (showingDesignLab) {
        const CGFloat webY = y;
        _designLabSidecarWebView.frame = NSMakeRect(kWorkspaceSidecarInset,
                                                    webY,
                                                    contentWidth,
                                                    MAX(0, NSHeight(self.bounds) - webY - kWorkspaceSidecarInset));
    } else if (showingBrowse) {
        const CGFloat tabY = y;
        const CGFloat tabWidth = 96;
        const CGFloat tabGap = 6;
        const CGFloat addTabWidth = 24;
        const CGFloat availableTabWidth = MAX(0, contentWidth - addTabWidth - 8);
        const NSInteger maxVisibleTabs = MAX(1, (NSInteger)floor((availableTabWidth + tabGap) / (tabWidth + tabGap)));
        const NSInteger tabCount = (NSInteger)_browserTabButtons.count;
        const NSInteger firstVisibleTab = MAX(0, MIN(_activeBrowserTabIndex, tabCount - maxVisibleTabs));
        const NSInteger lastVisibleTab = MIN(tabCount, firstVisibleTab + maxVisibleTabs);
        CGFloat tabX = kWorkspaceSidecarInset;
        for (NSInteger index = 0; index < tabCount; index++) {
            NSButton *button = _browserTabButtons[index];
            const BOOL visible = index >= firstVisibleTab && index < lastVisibleTab;
            button.hidden = !visible;
            if (visible) {
                button.frame = NSMakeRect(tabX, tabY, tabWidth, 24);
                tabX += tabWidth + tabGap;
            }
        }
        _browserAddTabButton.frame = NSMakeRect(tabX + 2, tabY, addTabWidth, 24);

        const CGFloat toolbarY = tabY + 34;
        const CGFloat buttonSize = 24;
        const CGFloat gap = 6;
        CGFloat x = kWorkspaceSidecarInset + 2;
        _browserBackButton.frame = NSMakeRect(x, toolbarY, buttonSize, 24);
        x += buttonSize + gap;
        _browserForwardButton.frame = NSMakeRect(x, toolbarY, buttonSize, 24);
        x += buttonSize + gap;
        _browserReloadButton.frame = NSMakeRect(x, toolbarY, buttonSize, 24);
        x += buttonSize + 14;
        const CGFloat appleTVButtonWidth = kWorkspaceSidecarAppleTVButtonWidth;
        const CGFloat menuButtonSize = 24;
        const CGFloat urlWidth = MAX(120, width - x - kWorkspaceSidecarInset - menuButtonSize - appleTVButtonWidth - 4);
        _browserURLField.frame = NSMakeRect(x, toolbarY - 1, urlWidth, 26);
        _browserAppleTVButton.frame = NSMakeRect(NSMaxX(_browserURLField.frame) + 4, toolbarY, appleTVButtonWidth, 24);
        _browserMenuButton.frame = NSMakeRect(NSMaxX(_browserAppleTVButton.frame) + 4, toolbarY, menuButtonSize, 24);

        const CGFloat favoritesBarTop = toolbarY + 34;
        const BOOL hasFavorites = _browserFavorites.count > 0;
        const CGFloat favoritesBarHeight = hasFavorites ? 26 : 0;
        if (hasFavorites) {
            CGFloat favX = kWorkspaceSidecarInset + 2;
            const CGFloat favMaxWidth = MAX(0, contentWidth - 56);
            CGFloat favUsedWidth = 0;
            for (NSInteger i = 0; i < (NSInteger)_browserFavoriteButtons.count && favUsedWidth < favMaxWidth; i++) {
                NSButton *button = _browserFavoriteButtons[i];
                NSString *title = _browserFavorites[i][@"title"] ?: @"";
                NSSize textSize = [title sizeWithAttributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium] }];
                const CGFloat btnWidth = MIN(188, MAX(40, ceil(textSize.width) + 14));
                if (favUsedWidth + btnWidth + 4 > favMaxWidth) {
                    button.hidden = YES;
                    continue;
                }
                button.hidden = NO;
                button.frame = NSMakeRect(favX, favoritesBarTop, btnWidth, 22);
                favX += btnWidth + 4;
                favUsedWidth += btnWidth + 4;
            }
            _browserAddFavoriteButton.frame = NSMakeRect(favX + 2, favoritesBarTop, 22, 22);
            _browserFavoritesMenuButton.frame = NSMakeRect(favX + 26, favoritesBarTop, 22, 22);
            _browserFavoritesMenuButton.hidden = NO;
            _browserAddFavoriteButton.hidden = !_browserHasLoadedRequest;
        } else {
            _browserFavoritesMenuButton.frame = NSZeroRect;
            _browserFavoritesMenuButton.hidden = YES;
            _browserAddFavoriteButton.frame = NSZeroRect;
            _browserAddFavoriteButton.hidden = YES;
        }

        const CGFloat webY = favoritesBarTop + favoritesBarHeight + 8;
        NSRect webFrame = NSMakeRect(kWorkspaceSidecarInset,
                                     webY,
                                     contentWidth,
                                     MAX(0, NSHeight(self.bounds) - webY - kWorkspaceSidecarInset));
        for (WKWebView *webView in _browserWebViews) {
            webView.frame = webFrame;
        }

        const CGFloat browserWidth = MIN(contentWidth, 280);
        const CGFloat browserX = floor((width - browserWidth) / 2.0);
        const CGFloat topY = MAX(webY + 48, floor(NSHeight(self.bounds) * 0.50));
        _browserEmblemView.frame = NSMakeRect(floor((width - 74) / 2.0), topY, 74, 74);
        _emptyTitleLabel.frame = NSMakeRect(browserX, topY + 90, browserWidth, 0);
        _emptyDetailLabel.frame = NSMakeRect(browserX, topY + 90, browserWidth, 0);
        _browserServersTitleLabel.frame = NSMakeRect(browserX, topY + 98, browserWidth, 20);
        _browserServersDetailLabel.frame = NSMakeRect(browserX, topY + 126, browserWidth, 18);
        _browserShowAllButton.frame = NSMakeRect(floor((width - 74) / 2.0), topY + 158, 74, 24);
    } else {
        const CGFloat emptyWidth = MIN(contentWidth, 260);
        const CGFloat emptyX = floor((width - emptyWidth) / 2.0);
        const CGFloat emptyY = floor(NSHeight(self.bounds) * 0.34);
        _emptyEmblemView.frame = NSMakeRect(floor((width - 72) / 2.0), emptyY, 72, 64);
        _emptyTitleLabel.frame = NSMakeRect(emptyX, emptyY + 74, emptyWidth, 22);
        _emptyDetailLabel.frame = NSMakeRect(emptyX, emptyY + 104, emptyWidth, 58);
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    [iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(iTermWorkspaceChromeBaseAlphaForView(self))) setFill];
    NSRectFill(dirtyRect);
}

- (NSArray<NSDictionary<NSString *, id> *> *)loadBrowserFavorites {
    // Legacy NSUserDefaults favorites are migrated into the shared Aurelian
    // BrowserDatabase on first launch (see -migrateLegacyBookmarksAndRefresh).
    // The synchronous return here is the in-memory cache; real reads flow
    // through the adapter's async fetchBookmarks: helper.
    return @[];
}

- (void)refreshBrowserFavoritesFromDatabase {
    __weak __typeof(self) weakSelf = self;
    [_browserAdapter fetchBookmarksWithCompletion:^(NSArray<NSDictionary<NSString *,NSString *> *> *bookmarks) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { return; }
        strongSelf->_browserFavorites = [bookmarks mutableCopy] ?: [NSMutableArray array];
        [strongSelf rebuildBrowserFavoriteButtons];
        [strongSelf setNeedsLayout:YES];
    }];
}

- (void)migrateLegacyBookmarksAndRefresh {
    __weak __typeof(self) weakSelf = self;
    [_browserAdapter migrateLegacyFavoritesIfNeededWithCompletion:^{
        [weakSelf refreshBrowserFavoritesFromDatabase];
    }];
}

- (void)rebuildBrowserFavoriteButtons {
    for (NSButton *button in _browserFavoriteButtons) {
        [button removeFromSuperview];
    }
    [_browserFavoriteButtons removeAllObjects];

    for (NSDictionary<NSString *, id> *fav in _browserFavorites) {
        NSString *title = [fav[@"title"] isKindOfClass:NSString.class] ? fav[@"title"] : @"";
        if (title.length == 0) {
            title = [fav[@"url"] isKindOfClass:NSString.class] ? fav[@"url"] : @"";
        }
        title = title.length > 32 ? [[title substringToIndex:30] stringByAppendingString:@"…"] : title;

        NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
        button.title = @"";
        button.bordered = NO;
        button.attributedTitle = [self browserChromeTitle:title alpha:0.68 weight:NSFontWeightMedium size:10.5];
        button.refusesFirstResponder = YES;
        button.target = self;
        button.action = @selector(browserFavoriteButtonDidClick:);
        button.toolTip = fav[@"url"] ?: @"";
        button.wantsLayer = YES;
        button.layer.cornerRadius = 4;
        const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
        button.layer.backgroundColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.06].CGColor;
        button.layer.borderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.08].CGColor;
        button.layer.borderWidth = 0.5;
        [self addSubview:button];
        [_browserFavoriteButtons addObject:button];
    }
}

- (void)browserFavoriteButtonDidClick:(NSButton *)sender {
    NSInteger index = [_browserFavoriteButtons indexOfObjectIdenticalTo:sender];
    if (index == NSNotFound || index >= (NSInteger)_browserFavorites.count) {
        return;
    }
    NSString *urlString = _browserFavorites[index][@"url"];
    if (![urlString isKindOfClass:NSString.class] || urlString.length == 0) {
        return;
    }
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url || !url.scheme.length) {
        url = [NSURL URLWithString:[@"https://" stringByAppendingString:urlString]];
    }
    if (url) {
        [self loadURL:url inBrowserWebView:_browserWebView];
    }
}

- (void)browserAddFavoriteButtonDidClick:(id)sender {
    if (!_browserWebView.URL || !_browserWebView.title.length) {
        return;
    }
    NSString *url = _browserWebView.URL.absoluteString ?: @"";
    NSString *title = _browserWebView.title ?: @"";
    if (url.length == 0) { return; }
    __weak __typeof(self) weakSelf = self;
    [_browserAdapter addBookmarkWithURL:url title:title completion:^(BOOL added) {
        [weakSelf refreshBrowserFavoritesFromDatabase];
    }];
}

- (void)browserAppleTVButtonDidClick:(id)sender {
    NSURL *url = [NSURL URLWithString:@"https://tv.apple.com"];
    if (url) {
        [self createBrowserTabWithURL:url configuration:nil selecting:YES];
    }
}

- (void)browserFavoritesMenuButtonDidClick:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Bookmarks"];
    menu.autoenablesItems = NO;

    for (NSInteger i = 0; i < (NSInteger)_browserFavorites.count; i++) {
        NSDictionary *fav = _browserFavorites[i];
        NSString *displayTitle = fav[@"title"] ?: fav[@"url"] ?: @"";
        if (displayTitle.length > 48) {
            displayTitle = [[displayTitle substringToIndex:45] stringByAppendingString:@"…"];
        }
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:displayTitle
                                                      action:@selector(browserFavoritesMenuItemDidClick:)
                                               keyEquivalent:@""];
        item.target = self;
        item.representedObject = @(i);
        item.toolTip = fav[@"url"];
        [menu addItem:item];
    }

    if (_browserFavorites.count > 0) {
        [menu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *clearItem = [[NSMenuItem alloc] initWithTitle:@"Clear All Bookmarks"
                                                           action:@selector(browserClearFavoritesMenuItemDidClick:)
                                                    keyEquivalent:@""];
        clearItem.target = self;
        [menu addItem:clearItem];
    } else {
        NSMenuItem *emptyItem = [[NSMenuItem alloc] initWithTitle:@"No Bookmarks" action:nil keyEquivalent:@""];
        emptyItem.enabled = NO;
        [menu addItem:emptyItem];
    }

    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSHeight(sender.bounds)) inView:sender];
}

- (void)browserFavoritesMenuItemDidClick:(NSMenuItem *)sender {
    NSInteger index = [(NSNumber *)sender.representedObject integerValue];
    if (index < 0 || index >= (NSInteger)_browserFavorites.count) {
        return;
    }
    NSString *urlString = _browserFavorites[index][@"url"];
    if (![urlString isKindOfClass:NSString.class] || urlString.length == 0) {
        return;
    }
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url || !url.scheme.length) {
        url = [NSURL URLWithString:[@"https://" stringByAppendingString:urlString]];
    }
    if (url) {
        [self loadURL:url inBrowserWebView:_browserWebView];
    }
}

- (void)browserClearFavoritesMenuItemDidClick:(id)sender {
    __weak __typeof(self) weakSelf = self;
    [_browserAdapter clearAllBookmarksWithCompletion:^{
        [weakSelf refreshBrowserFavoritesFromDatabase];
    }];
}

@end

@interface iTermWorkspaceSidecarPanel : NSPanel
@end

@implementation iTermWorkspaceSidecarPanel

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    SEL selector = @selector(workspaceSidecarPerformBrowserKeyEquivalent:);
    if ([self.contentView respondsToSelector:selector] && [(id)self.contentView workspaceSidecarPerformBrowserKeyEquivalent:event]) {
        return YES;
    }
    if ([super performKeyEquivalent:event]) {
        return YES;
    }
    // This borderless sidecar panel can be the key window (e.g. for browser
    // URL/web input). Menu shortcuts owned by the parent terminal window's
    // view hierarchy would otherwise be stranded, so give the parent a chance.
    NSWindow *parent = self.parentWindow;
    if (parent && parent != self) {
        return [parent performKeyEquivalent:event];
    }
    return NO;
}

// Main-menu shortcuts (e.g. ⌘B to toggle the Workspace Rail) are dispatched
// against the KEY window's responder chain. When this child sidecar panel is
// key, PseudoTerminal — which implements those actions and lives in the PARENT
// window's responder chain — is unreachable, so the shortcut silently no-ops.
// Route any action this panel's own chain can't handle to the parent window's
// controller so those shortcuts keep working while the sidecar has focus.
- (id)supplementalTargetForAction:(SEL)action sender:(id)sender {
    id target = [super supplementalTargetForAction:action sender:sender];
    if (target) {
        return target;
    }
    id parentController = self.parentWindow.windowController;
    if (parentController && [parentController respondsToSelector:action]) {
        return parentController;
    }
    return nil;
}

@end

@protocol iTermWorkspacePreviewPanelCancelable<NSObject>
- (BOOL)workspacePreviewPanelDidRequestCancel:(id)sender;
@end

@interface iTermWorkspaceMarkdownPreviewPanel : NSPanel
@property(nonatomic) BOOL workspacePreviewFullscreen;
@end

@implementation iTermWorkspaceMarkdownPreviewPanel

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return YES;
}

- (BOOL)mouseDownCanMoveWindow {
    return !self.workspacePreviewFullscreen;
}

- (BOOL)workspacePreviewPanelRequestCancel {
    if (![self.contentView conformsToProtocol:@protocol(iTermWorkspacePreviewPanelCancelable)]) {
        return NO;
    }
    id<iTermWorkspacePreviewPanelCancelable> cancelableContentView = (id<iTermWorkspacePreviewPanelCancelable>)self.contentView;
    return [cancelableContentView workspacePreviewPanelDidRequestCancel:self];
}

- (void)cancelOperation:(id)sender {
    if ([self workspacePreviewPanelRequestCancel]) {
        return;
    }
    [super cancelOperation:sender];
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && event.keyCode == 53 && [self workspacePreviewPanelRequestCancel]) {
        return YES;
    }
    return [super performKeyEquivalent:event];
}

@end

@interface iTermWorkspacePreviewTabButton : NSButton
@property(nonatomic) BOOL previewCloseEnabled;
@property(nonatomic, weak) id previewCloseTarget;
@property(nonatomic) SEL previewCloseAction;
@end

@implementation iTermWorkspacePreviewTabButton {
    NSTrackingArea *_previewTrackingArea;
    BOOL _previewHovered;
}

- (BOOL)mouseDownCanMoveWindow {
    return NO;
}

- (void)setState:(NSControlStateValue)state {
    [super setState:state];
    self.needsDisplay = YES;
}

- (void)setPreviewCloseEnabled:(BOOL)previewCloseEnabled {
    _previewCloseEnabled = previewCloseEnabled;
    self.needsDisplay = YES;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_previewTrackingArea) {
        [self removeTrackingArea:_previewTrackingArea];
    }
    _previewTrackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                        options:(NSTrackingMouseEnteredAndExited |
                                                                 NSTrackingActiveInActiveApp |
                                                                 NSTrackingInVisibleRect)
                                                          owner:self
                                                       userInfo:nil];
    [self addTrackingArea:_previewTrackingArea];
}

- (void)mouseEntered:(NSEvent *)event {
    _previewHovered = YES;
    self.needsDisplay = YES;
}

- (void)mouseExited:(NSEvent *)event {
    _previewHovered = NO;
    self.needsDisplay = YES;
}

- (NSRect)previewCloseHitRect {
    return NSMakeRect(MAX(0, NSWidth(self.bounds) - 22), 0, MIN(22, NSWidth(self.bounds)), NSHeight(self.bounds));
}

- (NSRect)previewCloseGlyphRect {
    const CGFloat glyphSize = 12;
    return NSMakeRect(NSMaxX(self.bounds) - 17,
                      floor((NSHeight(self.bounds) - glyphSize) / 2.0),
                      glyphSize,
                      glyphSize);
}

- (BOOL)showsPreviewCloseGlyph {
    return self.previewCloseEnabled && (_previewHovered || self.state == NSControlStateValueOn);
}

- (void)mouseDown:(NSEvent *)event {
    if ([self showsPreviewCloseGlyph]) {
        NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
        if (NSPointInRect(point, [self previewCloseHitRect])) {
            [NSApp sendAction:self.previewCloseAction to:self.previewCloseTarget from:self];
            return;
        }
    }
    [super mouseDown:event];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    if (![self showsPreviewCloseGlyph]) {
        return;
    }
    NSColor *glyphColor = self.contentTintColor ?: NSColor.labelColor;
    if (self.state != NSControlStateValueOn && !_previewHovered) {
        glyphColor = [glyphColor colorWithAlphaComponent:0.55];
    }
    NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
    paragraphStyle.alignment = NSTextAlignmentCenter;
    NSDictionary<NSAttributedStringKey, id> *attributes = @{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: glyphColor,
        NSParagraphStyleAttributeName: paragraphStyle
    };
    [@"×" drawInRect:[self previewCloseGlyphRect] withAttributes:attributes];
}

@end

@interface iTermWorkspaceDesignLabInstrumentView : NSView
@property(nonatomic, copy) NSString *sourceName;
@property(nonatomic, copy) NSString *sourceKind;
@property(nonatomic, copy) NSString *renderState;
@property(nonatomic, copy) NSString *assetState;
@property(nonatomic, copy) NSString *exportState;
@property(nonatomic, copy) NSString *modelState;
@property(nonatomic) NSInteger activeModeIndex;
@property(nonatomic) NSInteger activeInspectorIndex;
@property(nonatomic) NSInteger viewportWidth;
@property(nonatomic) NSInteger viewportHeight;
@property(nonatomic) NSInteger regionCount;
@property(nonatomic) NSInteger componentCount;
@property(nonatomic) NSInteger evidenceCount;
@end

@implementation iTermWorkspaceDesignLabInstrumentView

- (BOOL)isFlipped {
    return YES;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _sourceName = @"source";
        _sourceKind = @"unknown";
        _renderState = @"not-rendered";
        _assetState = @"not-evaluated";
        _exportState = @"not-exported";
        _modelState = @"draft";
        _activeModeIndex = 0;
        _activeInspectorIndex = 0;
        _viewportWidth = 1200;
        _viewportHeight = 800;
        self.wantsLayer = YES;
    }
    return self;
}

- (NSColor *)designLabBackgroundColor {
    return [NSColor colorWithCalibratedRed:0.035 green:0.034 blue:0.030 alpha:1.0];
}

- (NSColor *)designLabPanelColor {
    return [NSColor colorWithCalibratedRed:0.055 green:0.052 blue:0.046 alpha:1.0];
}

- (NSColor *)designLabLineColor {
    return [NSColor colorWithCalibratedRed:0.78 green:0.68 blue:0.45 alpha:0.18];
}

- (NSColor *)designLabMutedTextColor {
    return [NSColor colorWithCalibratedRed:0.60 green:0.56 blue:0.48 alpha:0.88];
}

- (NSColor *)designLabPrimaryTextColor {
    return [NSColor colorWithCalibratedRed:0.88 green:0.84 blue:0.75 alpha:0.96];
}

- (NSColor *)designLabAccentColor {
    return [NSColor colorWithCalibratedRed:0.78 green:0.62 blue:0.32 alpha:1.0];
}

- (void)drawText:(NSString *)text
          inRect:(NSRect)rect
            font:(NSFont *)font
           color:(NSColor *)color
       alignment:(NSTextAlignment)alignment {
    NSMutableParagraphStyle *paragraphStyle = [[NSMutableParagraphStyle alloc] init];
    paragraphStyle.alignment = alignment;
    paragraphStyle.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary<NSAttributedStringKey, id> *attributes = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: color,
        NSParagraphStyleAttributeName: paragraphStyle
    };
    [text ?: @"" drawInRect:rect withAttributes:attributes];
}

- (void)strokeRect:(NSRect)rect color:(NSColor *)color {
    [color setStroke];
    NSBezierPath *path = [NSBezierPath bezierPathWithRect:NSInsetRect(rect, 0.5, 0.5)];
    path.lineWidth = 1;
    [path stroke];
}

- (void)drawStatusDotAtX:(CGFloat)x y:(CGFloat)y active:(BOOL)active label:(NSString *)label {
    NSColor *dotColor = active ? [self designLabAccentColor] : [NSColor colorWithCalibratedWhite:0.55 alpha:0.42];
    [dotColor setFill];
    NSBezierPath *dot = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x, y + 5, 5, 5)];
    [dot fill];
    [self drawText:label
            inRect:NSMakeRect(x + 12, y, 170, 14)
              font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightMedium]
             color:active ? [self designLabPrimaryTextColor] : [self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
}

- (void)drawRect:(NSRect)dirtyRect {
    [[self designLabBackgroundColor] setFill];
    NSRectFill(self.bounds);

    const CGFloat width = NSWidth(self.bounds);
    const CGFloat height = NSHeight(self.bounds);
    const CGFloat topBarHeight = 48;
    const CGFloat pipelineHeight = 34;
    const CGFloat bottomBarHeight = 30;
    const CGFloat leftWidth = 300;
    const CGFloat rightWidth = 330;
    const CGFloat contentTop = topBarHeight + pipelineHeight;

    [[self designLabPanelColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, topBarHeight));
    NSRectFill(NSMakeRect(0, topBarHeight, width, pipelineHeight));
    NSRectFill(NSMakeRect(0, contentTop, leftWidth, MAX(0, height - contentTop - bottomBarHeight)));
    NSRectFill(NSMakeRect(width - rightWidth, contentTop, rightWidth, MAX(0, height - contentTop - bottomBarHeight)));
    NSRectFill(NSMakeRect(0, height - bottomBarHeight, width, bottomBarHeight));

    [self strokeRect:NSMakeRect(0, 0, width, topBarHeight) color:[self designLabLineColor]];
    [self strokeRect:NSMakeRect(0, topBarHeight, width, pipelineHeight) color:[self designLabLineColor]];
    [self strokeRect:NSMakeRect(0, contentTop, leftWidth, MAX(0, height - contentTop - bottomBarHeight)) color:[self designLabLineColor]];
    [self strokeRect:NSMakeRect(width - rightWidth, contentTop, rightWidth, MAX(0, height - contentTop - bottomBarHeight)) color:[self designLabLineColor]];
    [self strokeRect:NSMakeRect(0, height - bottomBarHeight, width, bottomBarHeight) color:[self designLabLineColor]];

    [self drawText:@"▦ AURELIAN :: design lab"
            inRect:NSMakeRect(18, 15, 250, 18)
              font:[NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightSemibold]
             color:[self designLabPrimaryTextColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"SOURCE  %@", self.sourceName ?: @"source"]
            inRect:NSMakeRect(310, 16, 360, 16)
              font:[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];

    NSString *activeModeName = self.activeModeIndex == 0 ? @"REFERENCE MODE" : (self.activeModeIndex == 1 ? @"COMPOSE MODE" : @"EXPORT MODE");
    [self drawText:activeModeName
            inRect:NSMakeRect(leftWidth + 22, contentTop + 18, 190, 16)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabAccentColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"%@ × %@  ·  observed box · inferred region · selected", @(self.viewportWidth), @(self.viewportHeight)]
            inRect:NSMakeRect(leftWidth + 190, contentTop + 18, 430, 16)
              font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];

    [self drawStatusDotAtX:90 y:topBarHeight + 10 active:YES label:@"SOURCE ADMITTED"];
    [self drawStatusDotAtX:350 y:topBarHeight + 10 active:YES label:@"RENDER SANDBOXED"];
    [self drawStatusDotAtX:620 y:topBarHeight + 10 active:(self.regionCount > 0) label:@"LAYOUT EXTRACTED"];
    [self drawStatusDotAtX:900 y:topBarHeight + 10 active:(self.evidenceCount > 0) label:@"CANDIDATES PENDING"];
    [self drawStatusDotAtX:1210 y:topBarHeight + 10 active:![self.exportState containsString:@"exported"] label:@"PACKAGE UNSAVED"];

    [self drawText:@"Layers    Components    Packages"
            inRect:NSMakeRect(18, contentTop + 16, leftWidth - 36, 18)
              font:[NSFont systemFontOfSize:13 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    [[self designLabAccentColor] setFill];
    NSRectFill(NSMakeRect(18, contentTop + 45, 70, 2));

    [self drawText:@"SOURCE"
            inRect:NSMakeRect(18, contentTop + 78, 120, 14)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[self.sourceKind uppercaseString]
            inRect:NSMakeRect(34, contentTop + 116, 88, 16)
              font:[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightSemibold]
             color:[self designLabAccentColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"kind        %@", self.sourceKind ?: @"unknown"]
            inRect:NSMakeRect(118, contentTop + 105, 160, 16)
              font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"render      %@", self.renderState ?: @"unknown"]
            inRect:NSMakeRect(118, contentTop + 126, 168, 16)
              font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular]
             color:[self designLabPrimaryTextColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"assets      %@", self.assetState ?: @"unknown"]
            inRect:NSMakeRect(118, contentTop + 147, 168, 16)
              font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular]
             color:[self designLabAccentColor]
         alignment:NSTextAlignmentLeft];

    [self drawText:[NSString stringWithFormat:@"EXTRACTED REGIONS  %@", @(self.regionCount)]
            inRect:NSMakeRect(18, contentTop + 214, 180, 16)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    NSArray<NSString *> *regions = @[ @"Nav Bar", @"Hero", @"Primary CTA", @"Feature Grid", @"Feature Card", @"CTA Band", @"Footer" ];
    for (NSUInteger index = 0; index < regions.count; index++) {
        CGFloat rowY = contentTop + 250 + index * 38;
        [self drawText:[NSString stringWithFormat:@"▪  %@", regions[index]]
                inRect:NSMakeRect(30, rowY, 180, 18)
                  font:[NSFont systemFontOfSize:13 weight:NSFontWeightRegular]
                 color:index == 0 ? [self designLabPrimaryTextColor] : [self designLabMutedTextColor]
             alignment:NSTextAlignmentLeft];
    }

    const CGFloat rightX = width - rightWidth;
    NSArray<NSString *> *inspectorNames = @[ @"Evidence", @"Region", @"Palette", @"Type", @"Space", @"Effects" ];
    NSString *inspectorName = (self.activeInspectorIndex >= 0 && self.activeInspectorIndex < (NSInteger)inspectorNames.count) ? inspectorNames[(NSUInteger)self.activeInspectorIndex] : @"Evidence";
    [self drawText:[inspectorNames componentsJoinedByString:@"    "]
            inRect:NSMakeRect(rightX + 18, contentTop + 16, rightWidth - 36, 18)
              font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    [[self designLabAccentColor] setFill];
    NSRectFill(NSMakeRect(rightX + 18 + self.activeInspectorIndex * 48, contentTop + 45, 72, 2));
    [self drawText:[NSString stringWithFormat:@"%@ INSPECTOR", [inspectorName uppercaseString]]
            inRect:NSMakeRect(rightX + 18, contentTop + 78, rightWidth - 36, 14)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];
    NSArray<NSArray<NSString *> *> *evidenceRows = @[
        @[ @"SOURCE", self.sourceName ?: @"source" ],
        @[ @"KIND", self.sourceKind ?: @"unknown" ],
        @[ @"RENDER", self.renderState ?: @"unknown" ],
        @[ @"ASSETS", self.assetState ?: @"unknown" ],
        @[ @"REGIONS", [NSString stringWithFormat:@"%@", @(self.regionCount)] ],
        @[ @"EVIDENCE", [NSString stringWithFormat:@"%@", @(self.evidenceCount)] ],
        @[ @"STATE", self.modelState ?: @"draft" ]
    ];
    for (NSUInteger index = 0; index < evidenceRows.count; index++) {
        CGFloat rowY = contentTop + 120 + index * 38;
        [self drawText:evidenceRows[index][0]
                inRect:NSMakeRect(rightX + 18, rowY, 88, 16)
                  font:[NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular]
                 color:[self designLabMutedTextColor]
             alignment:NSTextAlignmentLeft];
        [self drawText:evidenceRows[index][1]
                inRect:NSMakeRect(rightX + 120, rowY, rightWidth - 138, 16)
                  font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular]
                 color:[self designLabPrimaryTextColor]
             alignment:NSTextAlignmentRight];
    }
    [self drawText:@"Select a region or DOM node to inspect computed style and bounding box."
            inRect:NSMakeRect(rightX + 18, contentTop + 420, rightWidth - 36, 52)
              font:[NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentLeft];

    [self drawText:[NSString stringWithFormat:@"● source admitted  ·  assets %@  ·  %@ regions  ·  %@ evidence rows", self.assetState ?: @"unknown", @(self.regionCount), @(self.evidenceCount)]
            inRect:NSMakeRect(18, height - 22, 620, 16)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabAccentColor]
         alignment:NSTextAlignmentLeft];
    [self drawText:[NSString stringWithFormat:@"%@ · v0.1.0", self.exportState ?: @"not-exported"]
            inRect:NSMakeRect(width - 260, height - 22, 240, 16)
              font:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium]
             color:[self designLabMutedTextColor]
         alignment:NSTextAlignmentRight];
}

@end

@interface iTermWorkspaceMarkdownPreviewView : NSView<WKNavigationDelegate, iTermWorkspacePreviewPanelCancelable>
@property(nonatomic, assign, nullable) id<iTermWorkspaceMarkdownPreviewViewDelegate> delegate;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *path;
@property(nonatomic, copy) NSString *contents;
@property(nonatomic, strong) NSImage *previewImage;
@property(nonatomic, copy) NSString *canvasMetadataSummary;
@property(nonatomic, copy) NSString *designModelRelatedArtifactPath;
@property(nonatomic) BOOL showsImagePreview;
@property(nonatomic) BOOL showsCanvasArtifactPreview;
@property(nonatomic) BOOL showsDesignModelPreview;
@property(nonatomic) BOOL showsDesignLabApplicationPreview;
@property(nonatomic) BOOL fullscreen;
- (void)focusEditor;
- (void)refreshScrollablePreviewLayout;
- (NSColor *)previewPrimaryTextColor;
- (NSColor *)previewSecondaryTextColor;
- (void)applyRawPreviewTextColor;
- (void)openTextPreviewWithTitle:(NSString *)title path:(NSString *)path contents:(NSString *)contents;
- (void)openCanvasArtifactPreviewWithTitle:(NSString *)title path:(NSString *)path contents:(NSString *)contents;
- (void)openDesignModelPreviewWithTitle:(NSString *)title
                                   path:(NSString *)path
                               contents:(NSString *)contents
                    relatedArtifactPath:(NSString *)relatedArtifactPath;
- (void)openDesignLabApplicationPreview;
- (void)openImagePreviewWithTitle:(NSString *)title path:(NSString *)path image:(NSImage *)image;
@end

@implementation iTermWorkspaceMarkdownPreviewView {
    NSTextField *_titleLabel;
    NSTextField *_pathLabel;
    NSTextField *_canvasMetadataLabel;
    NSButton *_saveButton;
    NSButton *_designLabExportButton;
    NSSegmentedControl *_markdownModeControl;
    NSButton *_fullscreenButton;
    NSButton *_closeButton;
    NSView *_previewTabStripView;
    NSMutableArray<NSMutableDictionary<NSString *, id> *> *_previewTabs;
    NSMutableArray<NSButton *> *_previewTabButtons;
    NSButton *_previewTabOverflowButton;
    NSInteger _activePreviewTabIndex;
    NSUInteger _previewTabAccessCounter;
    BOOL _applyingPreviewTab;
    NSScrollView *_scrollView;
    NSTextView *_textView;
    NSTextView *_renderedTextView;
    NSImageView *_imageView;
    WKWebView *_designLabApplicationWebView;
    NSView *_designLabContainerView;
    iTermWorkspaceDesignLabInstrumentView *_designLabInstrumentView;
    NSSegmentedControl *_designLabModeControl;
    NSSegmentedControl *_designLabInspectorControl;
    NSSegmentedControl *_designLabViewportControl;
    NSSegmentedControl *_designLabLeftPanelControl;
    NSButton *_designLabImportButton;
    NSButton *_designLabReplaceButton;
    NSButton *_designLabRerenderButton;
    NSButton *_designLabExtractButton;
    NSButton *_designLabPromoteButton;
    NSView *_designLabSourceContainerView;
    WKWebView *_designLabSourceWebView;
    NSImageView *_designLabSourceImageView;
    NSTextField *_designLabSourceStatusLabel;
    NSURL *_designLabLoadedSourceURL;
    NSURL *_designLabLastExtractedSourceURL;
    NSString *_designLabExtractionScript;
    BOOL _designLabExtractionInFlight;
    BOOL _markdownPreviewAvailable;
    BOOL _markdownRendered;
    BOOL _shouldScrollPreviewToTopAfterLayout;
    BOOL _forwardingScrollWheelEvent;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        self.layer.cornerRadius = 10;
        self.layer.masksToBounds = YES;

        _titleLabel = [NSTextField newLabelStyledTextField];
        _titleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _titleLabel.textColor = [self previewPrimaryTextColor];
        [self addSubview:_titleLabel];

        _pathLabel = [NSTextField newLabelStyledTextField];
        _pathLabel.font = [NSFont monospacedSystemFontOfSize:10 weight:NSFontWeightRegular];
        _pathLabel.textColor = [self previewSecondaryTextColor];
        _pathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self addSubview:_pathLabel];

        _canvasMetadataLabel = [NSTextField newLabelStyledTextField];
        _canvasMetadataLabel.font = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        _canvasMetadataLabel.textColor = [self previewSecondaryTextColor];
        _canvasMetadataLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _canvasMetadataLabel.hidden = YES;
        [self addSubview:_canvasMetadataLabel];

        _saveButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _saveButton.title = @"Save";
        _saveButton.bezelStyle = NSBezelStyleTexturedRounded;
        _saveButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _saveButton.refusesFirstResponder = YES;
        _saveButton.target = self;
        _saveButton.action = @selector(saveButtonDidClick:);
        _saveButton.toolTip = @"Save File";
        [self addSubview:_saveButton];

        _designLabExportButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabExportButton.title = @"Export Package";
        _designLabExportButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabExportButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _designLabExportButton.refusesFirstResponder = YES;
        _designLabExportButton.target = self;
        _designLabExportButton.action = @selector(designLabExportButtonDidClick:);
        _designLabExportButton.toolTip = @"Export Canonical Design Package";
        _designLabExportButton.hidden = YES;
        [self addSubview:_designLabExportButton];

        _markdownModeControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        [_markdownModeControl setSegmentCount:2];
        NSImageSymbolConfiguration *markdownModeSymbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:12
                                                                                                                     weight:NSFontWeightRegular
                                                                                                                      scale:NSImageSymbolScaleSmall];
        NSImage *renderedMarkdownImage = [NSImage imageWithSystemSymbolName:@"doc.richtext" accessibilityDescription:@"Rendered Markdown"];
        renderedMarkdownImage = [renderedMarkdownImage imageWithSymbolConfiguration:markdownModeSymbolConfiguration] ?: renderedMarkdownImage;
        NSImage *rawMarkdownImage = [NSImage imageWithSystemSymbolName:@"chevron.left.forwardslash.chevron.right" accessibilityDescription:@"Raw Markdown"];
        rawMarkdownImage = [rawMarkdownImage imageWithSymbolConfiguration:markdownModeSymbolConfiguration] ?: rawMarkdownImage;
        if (renderedMarkdownImage) {
            [_markdownModeControl setImage:renderedMarkdownImage forSegment:0];
        } else {
            [_markdownModeControl setLabel:@"◱" forSegment:0];
        }
        if (rawMarkdownImage) {
            [_markdownModeControl setImage:rawMarkdownImage forSegment:1];
        } else {
            [_markdownModeControl setLabel:@"<>" forSegment:1];
        }
        [_markdownModeControl setWidth:34 forSegment:0];
        [_markdownModeControl setWidth:34 forSegment:1];
        _markdownModeControl.selectedSegment = 1;
        _markdownModeControl.toolTip = @"Toggle Rendered / Raw Markdown";
        _markdownModeControl.hidden = YES;
        _markdownModeControl.refusesFirstResponder = YES;
        _markdownModeControl.target = self;
        _markdownModeControl.action = @selector(markdownModeControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _markdownModeControl.segmentStyle = NSSegmentStyleRounded;
        }
        [self addSubview:_markdownModeControl];

        _fullscreenButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _fullscreenButton.title = @"⛶";
        _fullscreenButton.bezelStyle = NSBezelStyleTexturedRounded;
        _fullscreenButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _fullscreenButton.refusesFirstResponder = YES;
        _fullscreenButton.target = self;
        _fullscreenButton.action = @selector(fullscreenButtonDidClick:);
        _fullscreenButton.toolTip = @"Toggle Full Screen Preview";
        [self addSubview:_fullscreenButton];

        _closeButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _closeButton.title = @"×";
        _closeButton.bezelStyle = NSBezelStyleTexturedRounded;
        _closeButton.font = [NSFont systemFontOfSize:14 weight:NSFontWeightMedium];
        _closeButton.refusesFirstResponder = YES;
        _closeButton.target = self;
        _closeButton.action = @selector(closeButtonDidClick:);
        _closeButton.toolTip = @"Close Preview";
        [self addSubview:_closeButton];

        _previewTabStripView = [[NSView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_previewTabStripView];
        _previewTabs = [NSMutableArray array];
        _previewTabButtons = [NSMutableArray array];
        _activePreviewTabIndex = -1;
        _previewTabAccessCounter = 0;
        _previewTabOverflowButton = [[iTermWorkspacePreviewTabButton alloc] initWithFrame:NSZeroRect];
        _previewTabOverflowButton.bezelStyle = NSBezelStyleTexturedRounded;
        _previewTabOverflowButton.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        _previewTabOverflowButton.refusesFirstResponder = YES;
        _previewTabOverflowButton.target = self;
        _previewTabOverflowButton.action = @selector(previewTabOverflowButtonDidClick:);
        _previewTabOverflowButton.hidden = YES;
        [_previewTabStripView addSubview:_previewTabOverflowButton];

        _textView = [[NSTextView alloc] initWithFrame:NSZeroRect];
        _textView.editable = YES;
        _textView.selectable = YES;
        _textView.drawsBackground = NO;
        _textView.textColor = [self previewPrimaryTextColor];
        _textView.insertionPointColor = [self previewPrimaryTextColor];
        _textView.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
        _textView.textContainerInset = NSMakeSize(12, 12);
        _textView.autoresizingMask = NSViewWidthSizable;

        _renderedTextView = [[NSTextView alloc] initWithFrame:NSZeroRect];
        _renderedTextView.editable = NO;
        _renderedTextView.selectable = YES;
        _renderedTextView.drawsBackground = NO;
        _renderedTextView.textColor = [self previewPrimaryTextColor];
        _renderedTextView.font = [NSFont systemFontOfSize:13 weight:NSFontWeightRegular];
        _renderedTextView.textContainerInset = NSMakeSize(18, 18);
        _renderedTextView.autoresizingMask = NSViewWidthSizable;

        _imageView = [[NSImageView alloc] initWithFrame:NSZeroRect];
        _imageView.imageAlignment = NSImageAlignCenter;
        _imageView.imageScaling = NSImageScaleProportionallyUpOrDown;
        _imageView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

        WKWebViewConfiguration *designLabApplicationConfiguration = [[WKWebViewConfiguration alloc] init];
        designLabApplicationConfiguration.suppressesIncrementalRendering = NO;
        _designLabApplicationWebView = [[WKWebView alloc] initWithFrame:NSZeroRect
                                                           configuration:designLabApplicationConfiguration];
        _designLabApplicationWebView.hidden = YES;
        _designLabApplicationWebView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

        _designLabContainerView = [[NSView alloc] initWithFrame:NSZeroRect];
        _designLabContainerView.wantsLayer = YES;
        _designLabInstrumentView = [[iTermWorkspaceDesignLabInstrumentView alloc] initWithFrame:NSZeroRect];
        [_designLabContainerView addSubview:_designLabInstrumentView];

        _designLabModeControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        [_designLabModeControl setSegmentCount:3];
        [_designLabModeControl setLabel:@"REFERENCE" forSegment:0];
        [_designLabModeControl setLabel:@"COMPOSE" forSegment:1];
        [_designLabModeControl setLabel:@"EXPORT" forSegment:2];
        [_designLabModeControl setWidth:126 forSegment:0];
        [_designLabModeControl setWidth:126 forSegment:1];
        [_designLabModeControl setWidth:126 forSegment:2];
        _designLabModeControl.selectedSegment = 0;
        _designLabModeControl.refusesFirstResponder = YES;
        _designLabModeControl.target = self;
        _designLabModeControl.action = @selector(designLabModeControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _designLabModeControl.segmentStyle = NSSegmentStyleTexturedRounded;
        }
        [self addSubview:_designLabModeControl];

        _designLabInspectorControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        NSArray<NSString *> *inspectorLabels = @[ @"Evidence", @"Region", @"Palette", @"Type", @"Space", @"Effects" ];
        [_designLabInspectorControl setSegmentCount:inspectorLabels.count];
        for (NSUInteger index = 0; index < inspectorLabels.count; index++) {
            [_designLabInspectorControl setLabel:inspectorLabels[index] forSegment:index];
            [_designLabInspectorControl setWidth:(index == 0 ? 70 : 54) forSegment:index];
        }
        _designLabInspectorControl.selectedSegment = 0;
        _designLabInspectorControl.refusesFirstResponder = YES;
        _designLabInspectorControl.target = self;
        _designLabInspectorControl.action = @selector(designLabInspectorControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _designLabInspectorControl.segmentStyle = NSSegmentStyleTexturedRounded;
        }
        [self addSubview:_designLabInspectorControl];

        _designLabViewportControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        [_designLabViewportControl setSegmentCount:4];
        [_designLabViewportControl setLabel:@"1440" forSegment:0];
        [_designLabViewportControl setLabel:@"1200" forSegment:1];
        [_designLabViewportControl setLabel:@"Tablet" forSegment:2];
        [_designLabViewportControl setLabel:@"Mobile" forSegment:3];
        for (NSInteger index = 0; index < 4; index++) {
            [_designLabViewportControl setWidth:(index < 2 ? 58 : 66) forSegment:index];
        }
        _designLabViewportControl.selectedSegment = 1;
        _designLabViewportControl.refusesFirstResponder = YES;
        _designLabViewportControl.target = self;
        _designLabViewportControl.action = @selector(designLabViewportControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _designLabViewportControl.segmentStyle = NSSegmentStyleTexturedRounded;
        }
        [self addSubview:_designLabViewportControl];

        _designLabLeftPanelControl = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        [_designLabLeftPanelControl setSegmentCount:3];
        [_designLabLeftPanelControl setLabel:@"Layers" forSegment:0];
        [_designLabLeftPanelControl setLabel:@"Components" forSegment:1];
        [_designLabLeftPanelControl setLabel:@"Packages" forSegment:2];
        [_designLabLeftPanelControl setWidth:76 forSegment:0];
        [_designLabLeftPanelControl setWidth:106 forSegment:1];
        [_designLabLeftPanelControl setWidth:92 forSegment:2];
        _designLabLeftPanelControl.selectedSegment = 0;
        _designLabLeftPanelControl.refusesFirstResponder = YES;
        if (@available(macOS 10.12, *)) {
            _designLabLeftPanelControl.segmentStyle = NSSegmentStyleTexturedRounded;
        }
        [self addSubview:_designLabLeftPanelControl];

        _designLabImportButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabImportButton.title = @"+ Import";
        _designLabImportButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabImportButton.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabImportButton.refusesFirstResponder = YES;
        _designLabImportButton.target = self;
        _designLabImportButton.action = @selector(designLabImportButtonDidClick:);
        [self addSubview:_designLabImportButton];

        _designLabReplaceButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabReplaceButton.title = @"Replace";
        _designLabReplaceButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabReplaceButton.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabReplaceButton.refusesFirstResponder = YES;
        _designLabReplaceButton.target = self;
        _designLabReplaceButton.action = @selector(designLabImportButtonDidClick:);
        [self addSubview:_designLabReplaceButton];

        _designLabRerenderButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabRerenderButton.title = @"Re-render";
        _designLabRerenderButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabRerenderButton.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabRerenderButton.refusesFirstResponder = YES;
        _designLabRerenderButton.target = self;
        _designLabRerenderButton.action = @selector(designLabRerenderButtonDidClick:);
        [self addSubview:_designLabRerenderButton];

        _designLabExtractButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabExtractButton.title = @"Extract Layout";
        _designLabExtractButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabExtractButton.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabExtractButton.refusesFirstResponder = YES;
        _designLabExtractButton.target = self;
        _designLabExtractButton.action = @selector(designLabExtractButtonDidClick:);
        [self addSubview:_designLabExtractButton];

        _designLabPromoteButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _designLabPromoteButton.title = @"Promote ↗";
        _designLabPromoteButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabPromoteButton.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabPromoteButton.refusesFirstResponder = YES;
        _designLabPromoteButton.target = self;
        _designLabPromoteButton.action = @selector(designLabPromoteButtonDidClick:);
        [self addSubview:_designLabPromoteButton];

        _designLabSourceContainerView = [[NSView alloc] initWithFrame:NSZeroRect];
        _designLabSourceContainerView.wantsLayer = YES;
        _designLabSourceContainerView.layer.cornerRadius = 8;
        _designLabSourceContainerView.layer.masksToBounds = YES;
        [_designLabContainerView addSubview:_designLabSourceContainerView];

        WKWebViewConfiguration *designLabWebConfiguration = [[WKWebViewConfiguration alloc] init];
        designLabWebConfiguration.suppressesIncrementalRendering = NO;
        _designLabSourceWebView = [[WKWebView alloc] initWithFrame:NSZeroRect
                                                     configuration:designLabWebConfiguration];
        _designLabSourceWebView.navigationDelegate = self;
        _designLabSourceWebView.hidden = YES;
        [_designLabSourceContainerView addSubview:_designLabSourceWebView];

        _designLabSourceImageView = [[NSImageView alloc] initWithFrame:NSZeroRect];
        _designLabSourceImageView.imageAlignment = NSImageAlignCenter;
        _designLabSourceImageView.imageScaling = NSImageScaleProportionallyUpOrDown;
        _designLabSourceImageView.hidden = YES;
        [_designLabSourceContainerView addSubview:_designLabSourceImageView];

        _designLabSourceStatusLabel = [NSTextField newLabelStyledTextField];
        _designLabSourceStatusLabel.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
        _designLabSourceStatusLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [_designLabSourceContainerView addSubview:_designLabSourceStatusLabel];

        _scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _scrollView.drawsBackground = NO;
        _scrollView.hasVerticalScroller = YES;
        _scrollView.autohidesScrollers = NO;
        _scrollView.borderType = NSNoBorder;
        _scrollView.documentView = _textView;
        [self addSubview:_scrollView];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceChromeThemeDidChangeNotification
                                                 object:nil];
        [self updateWorkspaceChromeTheme];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)mouseDownCanMoveWindow {
    return YES;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateWorkspaceChromeTheme];
}

- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceChromeTheme];
}

- (NSColor *)previewPrimaryTextColor {
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.06 : 0.96)
                                       alpha:1];
}

- (NSColor *)previewSecondaryTextColor {
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.28 : 0.90)
                                       alpha:(lightTheme ? 0.88 : 0.88)];
}

- (void)applyRawPreviewTextColor {
    NSColor *primaryTextColor = [self previewPrimaryTextColor];
    _textView.textColor = primaryTextColor;
    _textView.insertionPointColor = primaryTextColor;
    _textView.typingAttributes = @{
        NSForegroundColorAttributeName: primaryTextColor,
        NSFontAttributeName: _textView.font ?: [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular]
    };
    if (_textView.textStorage.length > 0) {
        [_textView.textStorage addAttribute:NSForegroundColorAttributeName
                                      value:primaryTextColor
                                      range:NSMakeRange(0, _textView.textStorage.length)];
    }
}

- (void)updateWorkspaceChromeTheme {
    self.appearance = iTermWorkspaceMainViewAppearanceForCurrentTheme();
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
    NSColor *primaryTextColor = [self previewPrimaryTextColor];
    NSColor *secondaryTextColor = [self previewSecondaryTextColor];
    self.layer.backgroundColor = iTermWorkspaceChromePreviewBackgroundColorForView(self).CGColor;
    _titleLabel.textColor = primaryTextColor;
    _pathLabel.textColor = secondaryTextColor;
    _canvasMetadataLabel.textColor = secondaryTextColor;
    [self applyRawPreviewTextColor];
    _renderedTextView.textColor = primaryTextColor;
    _renderedTextView.insertionPointColor = primaryTextColor;
    _designLabSourceStatusLabel.textColor = secondaryTextColor;
    _designLabSourceContainerView.layer.backgroundColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0.96 : 0.05)
                                                                                       alpha:(lightTheme ? 0.78 : 0.58)].CGColor;
    _designLabSourceContainerView.layer.borderColor = [NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1)
                                                                                  alpha:(lightTheme ? 0.10 : 0.13)].CGColor;
    _designLabSourceContainerView.layer.borderWidth = 1;
    _scrollView.scrollerStyle = NSScrollerStyleOverlay;
    _scrollView.scrollerKnobStyle = lightTheme ? NSScrollerKnobStyleDefault : NSScrollerKnobStyleLight;
    if (_renderedTextView.string.length) {
        if (self.showsDesignModelPreview) {
            [self updateDesignModelInspectorWithContents:_textView.string ?: @"" path:self.path ?: @""];
        } else {
            [self updateRenderedMarkdownWithContents:_textView.string ?: @""];
        }
    }
    [self updatePreviewTabButtons];
    [self setNeedsDisplay:YES];
}

- (NSString *)previewTabButtonTitleForTitle:(NSString *)title path:(NSString *)path {
    NSString *candidate = title.length ? title : path.lastPathComponent;
    if (!candidate.length) {
        candidate = @"Preview";
    }
    return candidate.length > 24 ? [[candidate substringToIndex:21] stringByAppendingString:@"…"] : candidate;
}

- (NSInteger)previewTabIndexForPath:(NSString *)path {
    if (!path.length) {
        return -1;
    }
    for (NSUInteger index = 0; index < _previewTabs.count; index++) {
        NSString *candidate = _previewTabs[index][@"path"];
        if ([candidate isEqualToString:path]) {
            return (NSInteger)index;
        }
    }
    return -1;
}

- (void)markPreviewTabAccessedAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_previewTabs.count) {
        return;
    }
    _previewTabs[index][@"lastAccessedAt"] = @(++_previewTabAccessCounter);
}

- (NSArray<NSNumber *> *)previewTabIndicesSortedByMostRecentFirst:(NSArray<NSNumber *> *)indices {
    return [indices sortedArrayUsingComparator:^NSComparisonResult(NSNumber *lhs, NSNumber *rhs) {
        NSNumber *lhsAccess = _previewTabs[lhs.unsignedIntegerValue][@"lastAccessedAt"] ?: @0;
        NSNumber *rhsAccess = _previewTabs[rhs.unsignedIntegerValue][@"lastAccessedAt"] ?: @0;
        NSComparisonResult result = [rhsAccess compare:lhsAccess];
        if (result != NSOrderedSame) {
            return result;
        }
        return [rhs compare:lhs];
    }];
}

- (NSArray<NSNumber *> *)visiblePreviewTabIndices {
    static const NSInteger kVisiblePreviewTabLimit = 5;
    if (_previewTabs.count <= kVisiblePreviewTabLimit) {
        NSMutableArray<NSNumber *> *allIndices = [NSMutableArray arrayWithCapacity:_previewTabs.count];
        for (NSUInteger index = 0; index < _previewTabs.count; index++) {
            [allIndices addObject:@(index)];
        }
        return allIndices;
    }

    NSMutableArray<NSNumber *> *visible = [NSMutableArray arrayWithCapacity:kVisiblePreviewTabLimit];
    if (_activePreviewTabIndex >= 0 && _activePreviewTabIndex < (NSInteger)_previewTabs.count) {
        [visible addObject:@(_activePreviewTabIndex)];
    }

    NSMutableArray<NSNumber *> *inactive = [NSMutableArray arrayWithCapacity:_previewTabs.count];
    for (NSUInteger index = 0; index < _previewTabs.count; index++) {
        if ((NSInteger)index != _activePreviewTabIndex) {
            [inactive addObject:@(index)];
        }
    }
    for (NSNumber *index in [self previewTabIndicesSortedByMostRecentFirst:inactive]) {
        if (visible.count >= kVisiblePreviewTabLimit) {
            break;
        }
        [visible addObject:index];
    }
    return [visible sortedArrayUsingSelector:@selector(compare:)];
}

- (NSArray<NSNumber *> *)hiddenPreviewTabIndices {
    NSArray<NSNumber *> *visible = [self visiblePreviewTabIndices];
    NSMutableSet<NSNumber *> *visibleSet = [NSMutableSet setWithArray:visible];
    NSMutableArray<NSNumber *> *hidden = [NSMutableArray array];
    for (NSUInteger index = 0; index < _previewTabs.count; index++) {
        NSNumber *boxedIndex = @(index);
        if (![visibleSet containsObject:boxedIndex]) {
            [hidden addObject:boxedIndex];
        }
    }
    return [self previewTabIndicesSortedByMostRecentFirst:hidden];
}

- (BOOL)pathCanRenderMarkdown:(NSString *)path {
    NSString *extension = path.pathExtension.lowercaseString ?: @"";
    return [extension isEqualToString:@"md"] || [extension isEqualToString:@"markdown"];
}

- (BOOL)defaultMarkdownRenderedForNewPreviewAtPath:(NSString *)path {
    return [self pathCanRenderMarkdown:path];
}

- (NSMutableDictionary<NSString *, id> *)previewTabWithTitle:(NSString *)title
                                                        path:(NSString *)path
                                                    contents:(NSString *)contents
                                                       image:(NSImage *)image
                                           showsImagePreview:(BOOL)showsImagePreview
                                           markdownRendered:(BOOL)markdownRendered {
    NSMutableDictionary<NSString *, id> *tab = [@{
        @"title": title ?: @"",
        @"path": path ?: @"",
        @"contents": contents ?: @"",
        @"lastLoadedContents": contents ?: @"",
        @"showsImagePreview": @(showsImagePreview),
        @"showsCanvasArtifactPreview": @NO,
        @"showsDesignModelPreview": @NO,
        @"canvasMetadataSummary": @"",
        @"designModelRelatedArtifactPath": @"",
        @"markdownRendered": @(markdownRendered && !showsImagePreview && [self pathCanRenderMarkdown:path ?: @""]),
        @"lastAccessedAt": @(++_previewTabAccessCounter)
    } mutableCopy];
    if (image) {
        tab[@"image"] = image;
    }
    return tab;
}

- (void)persistActivePreviewTab {
    if (_applyingPreviewTab || _activePreviewTabIndex < 0 || _activePreviewTabIndex >= (NSInteger)_previewTabs.count) {
        return;
    }
    NSMutableDictionary<NSString *, id> *tab = _previewTabs[_activePreviewTabIndex];
    tab[@"title"] = self.title ?: @"";
    tab[@"path"] = self.path ?: @"";
    const BOOL rawTextIsAuthoritative = !self.showsImagePreview && (!_markdownRendered || _scrollView.documentView == _textView);
    if (rawTextIsAuthoritative) {
        tab[@"contents"] = _textView.string ?: @"";
        if (!tab[@"lastLoadedContents"]) {
            tab[@"lastLoadedContents"] = _textView.string ?: @"";
        }
    }
    tab[@"showsImagePreview"] = @(self.showsImagePreview);
    tab[@"showsCanvasArtifactPreview"] = @(self.showsCanvasArtifactPreview);
    tab[@"showsDesignModelPreview"] = @(self.showsDesignModelPreview);
    tab[@"canvasMetadataSummary"] = self.canvasMetadataSummary ?: @"";
    tab[@"designModelRelatedArtifactPath"] = self.designModelRelatedArtifactPath ?: @"";
    tab[@"markdownRendered"] = @(_markdownRendered);
    if (self.previewImage) {
        tab[@"image"] = self.previewImage;
    } else {
        [tab removeObjectForKey:@"image"];
    }
}

- (void)refreshTextPreviewTabAtIndex:(NSInteger)index
                               title:(NSString *)title
                                path:(NSString *)path
                            contents:(NSString *)contents {
    if (index < 0 || index >= (NSInteger)_previewTabs.count) {
        return;
    }
    NSMutableDictionary<NSString *, id> *tab = _previewTabs[index];
    NSString *freshContents = contents ?: @"";
    NSString *tabContents = tab[@"contents"] ?: @"";
    NSString *lastLoadedContents = tab[@"lastLoadedContents"];
    const BOOL missingLoadedSnapshot = (lastLoadedContents == nil);
    if (missingLoadedSnapshot) {
        lastLoadedContents = tabContents;
    }
    const BOOL tabHasUnsavedEdit = ![tabContents isEqualToString:lastLoadedContents ?: @""];
    const BOOL tabIsBlankButFileIsNot = !tabContents.length && freshContents.length;
    if (!tabHasUnsavedEdit || tabIsBlankButFileIsNot) {
        tab[@"contents"] = freshContents;
        tab[@"lastLoadedContents"] = freshContents;
    } else if (missingLoadedSnapshot) {
        tab[@"lastLoadedContents"] = lastLoadedContents ?: @"";
    }
    tab[@"title"] = title ?: @"";
    tab[@"path"] = path ?: @"";
    tab[@"showsImagePreview"] = @NO;
    tab[@"showsCanvasArtifactPreview"] = @NO;
    tab[@"showsDesignModelPreview"] = @NO;
    tab[@"canvasMetadataSummary"] = @"";
    tab[@"designModelRelatedArtifactPath"] = @"";
    tab[@"markdownRendered"] = @([self defaultMarkdownRenderedForNewPreviewAtPath:path]);
    [tab removeObjectForKey:@"image"];
}

- (void)applyPreviewTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_previewTabs.count) {
        return;
    }
    _activePreviewTabIndex = index;
    [self markPreviewTabAccessedAtIndex:index];
    NSDictionary<NSString *, id> *tab = _previewTabs[index];
    _applyingPreviewTab = YES;
    self.title = tab[@"title"] ?: @"";
    self.path = tab[@"path"] ?: @"";
    self.previewImage = tab[@"image"];
    self.showsDesignLabApplicationPreview = NO;
    self.showsImagePreview = [tab[@"showsImagePreview"] boolValue];
    self.showsCanvasArtifactPreview = [tab[@"showsCanvasArtifactPreview"] boolValue];
    self.showsDesignModelPreview = [tab[@"showsDesignModelPreview"] boolValue];
    self.canvasMetadataSummary = tab[@"canvasMetadataSummary"] ?: @"";
    self.designModelRelatedArtifactPath = tab[@"designModelRelatedArtifactPath"] ?: @"";
    self.contents = tab[@"contents"] ?: @"";
    [self updateMarkdownPreviewAvailability];
    _markdownRendered = [tab[@"markdownRendered"] boolValue] && _markdownPreviewAvailable;
    _markdownModeControl.selectedSegment = _markdownRendered ? 0 : 1;
    if (_markdownRendered) {
        [self updateRenderedMarkdownWithContents:_textView.string ?: self.contents ?: @""];
    }
    [self updateWorkspaceChromeTheme];
    [self updateDocumentViewForCurrentMode];
    _applyingPreviewTab = NO;
    [self updatePreviewTabButtons];
    [self refreshScrollablePreviewLayout];
}

- (void)rebuildPreviewTabButtons {
    for (NSButton *button in _previewTabButtons) {
        [button removeFromSuperview];
    }
    [_previewTabButtons removeAllObjects];
    [_previewTabs enumerateObjectsUsingBlock:^(NSDictionary<NSString *, id> *tab, NSUInteger index, BOOL *stop) {
        iTermWorkspacePreviewTabButton *button = [[iTermWorkspacePreviewTabButton alloc] initWithFrame:NSZeroRect];
        button.title = [self previewTabButtonTitleForTitle:tab[@"title"] path:tab[@"path"]];
        button.bezelStyle = NSBezelStyleTexturedRounded;
        button.font = [NSFont systemFontOfSize:11 weight:NSFontWeightRegular];
        button.refusesFirstResponder = YES;
        button.tag = (NSInteger)index;
        button.target = self;
        button.action = @selector(previewTabButtonDidClick:);
        button.previewCloseEnabled = YES;
        button.previewCloseTarget = self;
        button.previewCloseAction = @selector(previewTabCloseButtonDidClick:);
        [_previewTabStripView addSubview:button];
        [_previewTabButtons addObject:button];
    }];
    [self updatePreviewTabButtons];
    [self setNeedsLayout:YES];
}

- (void)updatePreviewTabButtons {
    NSSet<NSNumber *> *visibleIndices = [NSSet setWithArray:[self visiblePreviewTabIndices]];
    [_previewTabButtons enumerateObjectsUsingBlock:^(NSButton *button, NSUInteger index, BOOL *stop) {
        button.tag = (NSInteger)index;
        button.hidden = ![visibleIndices containsObject:@(index)];
        button.state = ((NSInteger)index == _activePreviewTabIndex) ? NSControlStateValueOn : NSControlStateValueOff;
        button.contentTintColor = [self previewPrimaryTextColor];
    }];
    const NSUInteger hiddenCount = [self hiddenPreviewTabIndices].count;
    _previewTabOverflowButton.hidden = (hiddenCount == 0);
    _previewTabOverflowButton.title = hiddenCount ? [NSString stringWithFormat:@"+%@ ▾", @(hiddenCount)] : @"";
    _previewTabOverflowButton.contentTintColor = [self previewPrimaryTextColor];
}

- (void)previewTabButtonDidClick:(NSButton *)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_previewTabs.count) {
        return;
    }
    NSString *path = _previewTabs[index][@"path"];
    NSInteger pathIndex = [self previewTabIndexForPath:path];
    if (pathIndex >= 0) {
        index = pathIndex;
    }
    if (index == _activePreviewTabIndex) {
        [self updatePreviewTabButtons];
        return;
    }
    [self persistActivePreviewTab];
    [self applyPreviewTabAtIndex:index];
}

- (void)previewTabCloseButtonDidClick:(NSButton *)sender {
    [self closePreviewTabAtIndex:sender.tag];
}

- (NSInteger)mostRecentlyAccessedPreviewTabIndex {
    NSMutableArray<NSNumber *> *indices = [NSMutableArray arrayWithCapacity:_previewTabs.count];
    for (NSUInteger index = 0; index < _previewTabs.count; index++) {
        [indices addObject:@(index)];
    }
    return [self previewTabIndicesSortedByMostRecentFirst:indices].firstObject.integerValue;
}

- (void)closePreviewTabAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_previewTabs.count) {
        return;
    }
    [self persistActivePreviewTab];
    const BOOL closedActiveTab = (index == _activePreviewTabIndex);
    [_previewTabs removeObjectAtIndex:(NSUInteger)index];
    if (!_previewTabs.count) {
        [self rebuildPreviewTabButtons];
        _activePreviewTabIndex = -1;
        [self updatePreviewTabButtons];
        [self.delegate workspaceMarkdownPreviewViewDidRequestClose:self];
        return;
    }
    if (closedActiveTab) {
        _activePreviewTabIndex = -1;
        NSInteger nextIndex = [self mostRecentlyAccessedPreviewTabIndex];
        [self rebuildPreviewTabButtons];
        [self applyPreviewTabAtIndex:nextIndex];
        return;
    }
    if (index < _activePreviewTabIndex) {
        _activePreviewTabIndex--;
    }
    [self rebuildPreviewTabButtons];
    [self updatePreviewTabButtons];
}

- (void)previewTabOverflowItemDidClick:(NSMenuItem *)sender {
    NSInteger index = sender.tag;
    if (index < 0 || index >= (NSInteger)_previewTabs.count || index == _activePreviewTabIndex) {
        return;
    }
    [self persistActivePreviewTab];
    [self applyPreviewTabAtIndex:index];
}

- (void)previewTabOverflowButtonDidClick:(NSButton *)sender {
    NSArray<NSNumber *> *hiddenIndices = [self hiddenPreviewTabIndices];
    if (!hiddenIndices.count) {
        return;
    }
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Hidden Preview Tabs"];
    for (NSNumber *boxedIndex in hiddenIndices) {
        NSInteger index = boxedIndex.integerValue;
        NSDictionary<NSString *, id> *tab = _previewTabs[(NSUInteger)index];
        NSString *title = [self previewTabButtonTitleForTitle:tab[@"title"] path:tab[@"path"]];
        NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                      action:@selector(previewTabOverflowItemDidClick:)
                                               keyEquivalent:@""];
        item.target = self;
        item.tag = index;
        [menu addItem:item];
    }
    [menu popUpMenuPositioningItem:nil
                        atLocation:NSMakePoint(0, NSHeight(sender.bounds) + 2)
                            inView:sender];
}

- (NSString *)canvasArtifactValueForKey:(NSString *)key inContents:(NSString *)contents {
    if (!key.length || !contents.length) {
        return @"";
    }
    NSArray<NSString *> *lines = [contents componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    if (lines.count == 0 || ![lines.firstObject isEqualToString:@"---"]) {
        return @"";
    }
    NSString *prefix = [key stringByAppendingString:@":"];
    for (NSUInteger index = 1; index < lines.count; index++) {
        NSString *line = lines[index];
        if ([line isEqualToString:@"---"]) {
            break;
        }
        if (![line hasPrefix:prefix]) {
            continue;
        }
        NSString *value = [line substringFromIndex:prefix.length];
        return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    return @"";
}

- (NSString *)canvasArtifactMetadataSummaryForContents:(NSString *)contents {
    NSString *status = [self canvasArtifactValueForKey:@"status" inContents:contents];
    NSString *reviewStatus = [self canvasArtifactValueForKey:@"review_status" inContents:contents];
    NSString *artifactKind = [self canvasArtifactValueForKey:@"artifact_kind" inContents:contents];
    NSString *renderMode = [self canvasArtifactValueForKey:@"render_mode" inContents:contents];
    NSString *designModelPath = [self canvasArtifactValueForKey:@"design_model_path" inContents:contents];
    NSString *honestyContract = [self canvasArtifactValueForKey:@"honesty_contract" inContents:contents];
    NSString *sourceKind = [self canvasArtifactValueForKey:@"source_kind" inContents:contents];
    NSString *sourceOrigin = [self canvasArtifactValueForKey:@"source_origin" inContents:contents];
    NSString *sourceLocator = [self canvasArtifactValueForKey:@"source_locator" inContents:contents];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (status.length) {
        [parts addObject:status];
    }
    if (reviewStatus.length) {
        [parts addObject:reviewStatus];
    }
    if (artifactKind.length) {
        [parts addObject:artifactKind];
    }
    if (renderMode.length) {
        [parts addObject:renderMode];
    }
    if (designModelPath.length) {
        [parts addObject:[@"model: " stringByAppendingString:designModelPath]];
    }
    if (honestyContract.length) {
        [parts addObject:[@"honesty: " stringByAppendingString:honestyContract]];
    }
    if (sourceKind.length || sourceOrigin.length) {
        NSString *source = [NSString stringWithFormat:@"source: %@%@%@",
                            sourceOrigin.length ? sourceOrigin : @"unknown",
                            sourceOrigin.length && sourceKind.length ? @"/" : @"",
                            sourceKind.length ? sourceKind : @""];
        [parts addObject:source];
    }
    if (sourceLocator.length) {
        [parts addObject:sourceLocator];
    }
    return parts.count ? [parts componentsJoinedByString:@" · "] : @"CanvasArtifact · provenance unavailable";
}

- (NSDictionary *)designModelJSONObjectForContents:(NSString *)contents {
    NSData *data = [contents dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length) {
        return nil;
    }
    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [object isKindOfClass:NSDictionary.class] ? object : nil;
}

- (NSString *)designModelStringForKey:(NSString *)key inDictionary:(NSDictionary *)dictionary fallback:(NSString *)fallback {
    id value = dictionary[key];
    if ([value isKindOfClass:NSString.class]) {
        return value;
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [value boolValue] ? @"true" : @"false";
    }
    if ([value respondsToSelector:@selector(stringValue)]) {
        return [value stringValue];
    }
    return fallback ?: @"";
}

- (NSString *)designModelJoinedArray:(id)value fallback:(NSString *)fallback {
    if (![value isKindOfClass:NSArray.class]) {
        return fallback ?: @"";
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (id item in (NSArray *)value) {
        if ([item isKindOfClass:NSString.class]) {
            [parts addObject:item];
        } else if ([item respondsToSelector:@selector(stringValue)]) {
            [parts addObject:[item stringValue]];
        }
    }
    return parts.count ? [parts componentsJoinedByString:@", "] : (fallback ?: @"");
}

- (NSUInteger)designModelCountForCollection:(id)value {
    if ([value isKindOfClass:NSArray.class]) {
        return [(NSArray *)value count];
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        return [(NSDictionary *)value count];
    }
    if ([value isKindOfClass:NSSet.class]) {
        return [(NSSet *)value count];
    }
    return 0;
}

- (NSString *)designModelInspectorMarkdownForContents:(NSString *)contents
                                                 path:(NSString *)path
                                  relatedArtifactPath:(NSString *)relatedArtifactPath {
    NSDictionary *model = [self designModelJSONObjectForContents:contents ?: @""];
    if (!model) {
        return @"# Design Model Inspector\n\nPreview unavailable.\n\nThis file is not readable design-model JSON.";
    }

    NSDictionary *source = [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{};
    NSDictionary *tokens = [model[@"tokens"] isKindOfClass:NSDictionary.class] ? model[@"tokens"] : @{};
    NSDictionary *exports = [model[@"exports"] isKindOfClass:NSDictionary.class] ? model[@"exports"] : @{};
    NSDictionary *provenance = [model[@"provenance"] isKindOfClass:NSDictionary.class] ? model[@"provenance"] : @{};
    NSArray<NSString *> *tokenGroups = @[ @"colors", @"typography", @"spacing", @"radius", @"borders", @"effects", @"motion" ];

    NSString *sourceKind = [self designModelStringForKey:@"kind" inDictionary:source fallback:@"unknown"];
    NSString *sourceOrigin = [self designModelStringForKey:@"origin" inDictionary:source fallback:@"unknown"];
    NSString *sourceLocator = [self designModelStringForKey:@"locator" inDictionary:source fallback:@""];
    NSString *sourceFormat = [self designModelStringForKey:@"format" inDictionary:source fallback:@""];
    NSString *sourceAdmitted = [self designModelStringForKey:@"admitted" inDictionary:source fallback:@"false"];
    NSString *assetCompleteness = [self designModelStringForKey:@"assetCompleteness" inDictionary:source fallback:@"not-evaluated"];
    NSString *renderState = [self designModelStringForKey:@"renderState" inDictionary:source fallback:@"not-rendered"];
    NSString *exportStatus = [self designModelStringForKey:@"status" inDictionary:exports fallback:@"unknown"];
    NSNumber *regionCount = @([self designModelCountForCollection:model[@"regions"]]);
    NSNumber *componentCount = @([self designModelCountForCollection:model[@"components"]]);
    NSNumber *evidenceCount = @([self designModelCountForCollection:model[@"evidence"]]);

    NSMutableString *result = [NSMutableString string];
    [result appendString:@"# Aurelian Design Lab\n\n"];
    [result appendString:@"Reference → Compose → Export\n\n"];
    [result appendString:@"HTML or image remains evidence. The approved design package becomes truth.\n\n"];
    [result appendFormat:@"Model: `%@`\n\n", path ?: @""];

    [result appendString:@"## Workbench State\n\n"];
    [result appendFormat:@"- schema: %@\n", [self designModelStringForKey:@"schemaVersion" inDictionary:model fallback:@"unknown"]];
    [result appendFormat:@"- model state: %@\n", [self designModelStringForKey:@"modelState" inDictionary:provenance fallback:@"unknown"]];
    [result appendFormat:@"- source: %@ / %@\n", sourceOrigin, sourceKind];
    [result appendFormat:@"- render: %@\n", renderState];
    [result appendFormat:@"- assets: %@\n", assetCompleteness];
    [result appendFormat:@"- regions: %@ · components: %@ · evidence: %@\n", regionCount, componentCount, evidenceCount];
    [result appendFormat:@"- export: %@\n\n", exportStatus];

    [result appendString:@"## Reference\n\n"];
    [result appendString:@"Source evidence and admission boundary.\n\n"];
    [result appendFormat:@"- kind: %@\n", sourceKind];
    [result appendFormat:@"- origin: %@\n", sourceOrigin];
    [result appendFormat:@"- locator: %@\n", sourceLocator];
    [result appendFormat:@"- admitted: %@\n", sourceAdmitted];
    [result appendFormat:@"- format: %@\n", sourceFormat];
    [result appendFormat:@"- render state: %@\n", renderState];
    [result appendFormat:@"- asset completeness: %@\n\n", assetCompleteness];

    [result appendString:@"## Compose\n\n"];
    [result appendString:@"Editable model layer for tokens, regions, components, and evidence.\n\n"];
    [result appendString:@"### Token Candidates\n\n"];
    for (NSString *group in tokenGroups) {
        id groupValue = tokens[group];
        [result appendFormat:@"- %@: %@\n", group, @([self designModelCountForCollection:groupValue])];
    }
    [result appendString:@"\n"];
    [result appendString:@"### Structure Candidates\n\n"];
    [result appendFormat:@"- regions: %@\n", regionCount];
    [result appendFormat:@"- components: %@\n", componentCount];
    [result appendFormat:@"- evidence rows: %@\n\n", evidenceCount];
    [result appendString:@"### Honesty Contract\n\n"];
    [result appendFormat:@"- %@\n\n", [self designModelJoinedArray:provenance[@"honestyContract"] fallback:@"not declared"]];

    [result appendString:@"## Export\n\n"];
    [result appendString:@"Canonical package targets for implementation handoff.\n\n"];
    [result appendFormat:@"- status: %@\n", exportStatus];
    [result appendFormat:@"- targets: %@\n\n", [self designModelJoinedArray:exports[@"targets"] fallback:@"none"]];

    [result appendString:@"## Related Canvas Artifact\n\n"];
    if (relatedArtifactPath.length) {
        [result appendFormat:@"- status: linked\n- artifact: %@\n", relatedArtifactPath];
    } else {
        [result appendString:@"- status: orphan model\n- artifact: missing or archived\n"];
    }
    return result;
}

- (NSString *)designModelMetadataSummaryForContents:(NSString *)contents {
    NSDictionary *model = [self designModelJSONObjectForContents:contents ?: @""];
    if (!model) {
        return @"design-model · unreadable";
    }
    NSDictionary *source = [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{};
    NSDictionary *provenance = [model[@"provenance"] isKindOfClass:NSDictionary.class] ? model[@"provenance"] : @{};
    NSString *schemaVersion = [self designModelStringForKey:@"schemaVersion" inDictionary:model fallback:@"unknown-schema"];
    NSString *artifactKind = [self designModelStringForKey:@"artifactKind" inDictionary:model fallback:@"design-reference-model"];
    NSString *modelState = [self designModelStringForKey:@"modelState" inDictionary:provenance fallback:@"unknown-state"];
    NSString *sourceKind = [self designModelStringForKey:@"kind" inDictionary:source fallback:@"source"];
    NSString *exportStatus = @"unknown-export";
    NSDictionary *exports = [model[@"exports"] isKindOfClass:NSDictionary.class] ? model[@"exports"] : @{};
    exportStatus = [self designModelStringForKey:@"status" inDictionary:exports fallback:exportStatus];
    return [@[ artifactKind, schemaVersion, modelState, sourceKind, exportStatus ] componentsJoinedByString:@" · "];
}

- (NSURL *)designLabFileURLForLocator:(NSString *)locator {
    if (!locator.length) {
        return nil;
    }
    NSURL *url = [locator hasPrefix:@"file://"] ? [NSURL URLWithString:locator] : [NSURL fileURLWithPath:locator];
    return url.isFileURL ? url : nil;
}

- (BOOL)designLabPathExtensionIsHTML:(NSString *)extension {
    NSString *lowercaseExtension = extension.lowercaseString ?: @"";
    return [lowercaseExtension isEqualToString:@"html"] || [lowercaseExtension isEqualToString:@"htm"];
}

- (BOOL)designLabPathExtensionIsImage:(NSString *)extension {
    NSString *lowercaseExtension = extension.lowercaseString ?: @"";
    return [@[ @"png", @"jpg", @"jpeg", @"gif", @"webp", @"tiff", @"tif", @"heic" ] containsObject:lowercaseExtension];
}

- (NSURL *)designLabPreferredHTMLURLForDirectoryURL:(NSURL *)directoryURL {
    if (!directoryURL.isFileURL) {
        return nil;
    }
    NSURL *indexURL = [directoryURL URLByAppendingPathComponent:@"index.html"];
    if ([NSFileManager.defaultManager fileExistsAtPath:indexURL.path]) {
        return indexURL;
    }
    NSArray<NSURL *> *children = [NSFileManager.defaultManager contentsOfDirectoryAtURL:directoryURL
                                                             includingPropertiesForKeys:nil
                                                                                options:NSDirectoryEnumerationSkipsHiddenFiles
                                                                                  error:nil];
    NSMutableArray<NSURL *> *htmlFiles = [NSMutableArray array];
    for (NSURL *childURL in children) {
        BOOL isDirectory = NO;
        if ([NSFileManager.defaultManager fileExistsAtPath:childURL.path isDirectory:&isDirectory] &&
            !isDirectory &&
            [self designLabPathExtensionIsHTML:childURL.pathExtension]) {
            [htmlFiles addObject:childURL];
        }
    }
    [htmlFiles sortUsingComparator:^NSComparisonResult(NSURL *lhs, NSURL *rhs) {
        return [lhs.lastPathComponent compare:rhs.lastPathComponent options:NSCaseInsensitiveSearch];
    }];
    return htmlFiles.firstObject;
}

- (NSURL *)designLabRenderableSourceURLForModelContents:(NSString *)contents status:(NSString **)status {
    NSDictionary *model = [self designModelJSONObjectForContents:contents ?: @""];
    NSDictionary *source = [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{};
    NSString *locator = [self designModelStringForKey:@"locator" inDictionary:source fallback:@""];
    NSString *sourceKind = [self designModelStringForKey:@"kind" inDictionary:source fallback:@"source"];
    NSURL *sourceURL = [self designLabFileURLForLocator:locator];
    if (!sourceURL) {
        if (status) {
            *status = @"Reference source unavailable · no local locator";
        }
        return nil;
    }

    BOOL isDirectory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:sourceURL.path isDirectory:&isDirectory]) {
        if (status) {
            *status = @"Reference source missing on disk";
        }
        return nil;
    }

    if (isDirectory) {
        NSURL *htmlURL = [self designLabPreferredHTMLURLForDirectoryURL:sourceURL];
        if (htmlURL) {
            if (status) {
                *status = [NSString stringWithFormat:@"Reference render · folder source via %@", htmlURL.lastPathComponent ?: @"HTML"];
            }
            return htmlURL;
        }
        if (status) {
            *status = @"Reference source is a folder · no top-level HTML found";
        }
        return nil;
    }

    NSString *extension = sourceURL.pathExtension ?: @"";
    if ([self designLabPathExtensionIsHTML:extension]) {
        if (status) {
            *status = [NSString stringWithFormat:@"Reference render · %@ HTML evidence", sourceKind];
        }
        return sourceURL;
    }
    if ([self designLabPathExtensionIsImage:extension]) {
        if (status) {
            *status = [NSString stringWithFormat:@"Reference plate · %@ image evidence", sourceKind];
        }
        return sourceURL;
    }
    if (status) {
        *status = [NSString stringWithFormat:@"Reference source linked · %@ is not renderable yet", extension.length ? extension : @"unknown format"];
    }
    return nil;
}

- (NSString *)designLabExtractionScript {
    if (_designLabExtractionScript.length) {
        return _designLabExtractionScript;
    }
    NSString *path = [NSBundle.mainBundle pathForResource:@"design-lab-extract-evidence" ofType:@"js"];
    _designLabExtractionScript = [[NSString alloc] initWithContentsOfFile:path ?: @""
                                                                  encoding:NSUTF8StringEncoding
                                                                     error:nil];
    return _designLabExtractionScript ?: @"";
}

- (NSMutableDictionary *)designLabMutableModelForContents:(NSString *)contents {
    NSData *data = [contents dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length) {
        return nil;
    }
    id object = [NSJSONSerialization JSONObjectWithData:data
                                                options:NSJSONReadingMutableContainers
                                                  error:nil];
    return [object isKindOfClass:NSMutableDictionary.class] ? object : nil;
}

- (NSMutableDictionary *)designLabMutableDictionaryFromModel:(NSMutableDictionary *)model key:(NSString *)key {
    id value = model[key];
    if ([value isKindOfClass:NSMutableDictionary.class]) {
        return value;
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *copy = [value mutableCopy];
        model[key] = copy;
        return copy;
    }
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    model[key] = dictionary;
    return dictionary;
}

- (NSArray *)designLabArrayByKeepingManualEntriesFromArray:(id)existing addingExtractedEntries:(id)extracted {
    NSMutableArray *merged = [NSMutableArray array];
    if ([existing isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)existing) {
            if (![item isKindOfClass:NSDictionary.class]) {
                [merged addObject:item];
                continue;
            }
            NSString *provenance = [(NSDictionary *)item objectForKey:@"provenance"];
            if (![provenance isEqualToString:@"observed"] && ![provenance isEqualToString:@"inferred"]) {
                [merged addObject:item];
            }
        }
    }
    if ([extracted isKindOfClass:NSArray.class]) {
        [merged addObjectsFromArray:(NSArray *)extracted];
    }
    return merged;
}

- (void)mergeDesignLabExtractedTokenGroup:(NSDictionary *)extractedGroup intoTokenGroup:(NSMutableDictionary *)tokenGroup {
    if (![extractedGroup isKindOfClass:NSDictionary.class]) {
        return;
    }
    for (NSString *key in extractedGroup) {
        id value = extractedGroup[key];
        if ([key hasPrefix:@"observed-"] || [key hasPrefix:@"inferred-"]) {
            tokenGroup[key] = value;
        }
    }
}

- (BOOL)writeDesignLabModel:(NSDictionary *)model toPath:(NSString *)path newContents:(NSString **)newContents {
    if (!path.length || !model) {
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:model
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:nil];
    if (!data.length || ![data writeToFile:path atomically:YES]) {
        return NO;
    }
    if (newContents) {
        *newContents = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    }
    return YES;
}

- (BOOL)writeDesignLabJSONObject:(id)object toPath:(NSString *)path {
    if (!path.length || ![NSJSONSerialization isValidJSONObject:object]) {
        return NO;
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:object
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:nil];
    return data.length && [data writeToFile:path atomically:YES];
}

- (NSString *)designLabRenderStateForSourceURL:(NSURL *)sourceURL isDirectory:(BOOL)isDirectory {
    if (isDirectory) {
        return [self designLabPreferredHTMLURLForDirectoryURL:sourceURL] ? @"renderable-folder-html" : @"source-linked";
    }
    NSString *extension = sourceURL.pathExtension ?: @"";
    if ([self designLabPathExtensionIsHTML:extension]) {
        return @"renderable-local-html";
    }
    if ([self designLabPathExtensionIsImage:extension]) {
        return @"renderable-local-image";
    }
    return @"source-linked";
}

- (BOOL)replaceDesignLabSourceWithURL:(NSURL *)sourceURL {
    if (!sourceURL.isFileURL) {
        return NO;
    }
    NSMutableDictionary *model = [self designLabMutableModelForContents:self.contents ?: @""];
    if (!model) {
        _designLabSourceStatusLabel.stringValue = @"Source replace failed · model JSON unreadable";
        return NO;
    }
    BOOL isDirectory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:sourceURL.path isDirectory:&isDirectory]) {
        _designLabSourceStatusLabel.stringValue = @"Source replace failed · file missing";
        return NO;
    }
    NSMutableDictionary *source = [self designLabMutableDictionaryFromModel:model key:@"source"];
    source[@"kind"] = isDirectory ? @"directory" : @"file";
    source[@"origin"] = @"operator-selected";
    source[@"locator"] = sourceURL.path ?: @"";
    source[@"format"] = isDirectory ? @"directory" : (sourceURL.pathExtension.lowercaseString ?: @"file");
    source[@"admitted"] = @YES;
    source[@"renderState"] = [self designLabRenderStateForSourceURL:sourceURL isDirectory:isDirectory];
    source[@"assetCompleteness"] = isDirectory ? @"observed-local-document" : @"observed-local-file";
    NSMutableDictionary *provenance = [self designLabMutableDictionaryFromModel:model key:@"provenance"];
    provenance[@"modelState"] = @"source-admitted";
    provenance[@"lastSourceReplace"] = @{
        @"at": [NSDate.date descriptionWithLocale:nil] ?: @"",
        @"locator": sourceURL.path ?: @"",
        @"operation": @"operator-selected-source"
    };
    NSString *newContents = nil;
    if (![self writeDesignLabModel:model toPath:self.path ?: @"" newContents:&newContents]) {
        _designLabSourceStatusLabel.stringValue = @"Source replace failed · could not write model";
        return NO;
    }
    _designLabLoadedSourceURL = nil;
    _designLabLastExtractedSourceURL = nil;
    self.contents = newContents ?: self.contents;
    [self updateDesignModelInspectorWithContents:self.contents ?: @"" path:self.path ?: @""];
    _designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Source admitted · %@", sourceURL.lastPathComponent ?: @"source"];
    return YES;
}

- (void)designLabModeControlDidChange:(id)sender {
    NSInteger index = _designLabModeControl.selectedSegment;
    _designLabInstrumentView.activeModeIndex = index;
    _designLabSourceStatusLabel.stringValue = index == 0 ? @"Reference mode · source evidence active" : (index == 1 ? @"Compose mode · candidates ready for review" : @"Export mode · package targets ready");
    [_designLabInstrumentView setNeedsDisplay:YES];
}

- (void)designLabInspectorControlDidChange:(id)sender {
    _designLabInstrumentView.activeInspectorIndex = _designLabInspectorControl.selectedSegment;
    [_designLabInstrumentView setNeedsDisplay:YES];
}

- (void)designLabViewportControlDidChange:(id)sender {
    switch (_designLabViewportControl.selectedSegment) {
        case 0:
            _designLabInstrumentView.viewportWidth = 1440;
            _designLabInstrumentView.viewportHeight = 900;
            break;
        case 2:
            _designLabInstrumentView.viewportWidth = 834;
            _designLabInstrumentView.viewportHeight = 1112;
            break;
        case 3:
            _designLabInstrumentView.viewportWidth = 390;
            _designLabInstrumentView.viewportHeight = 844;
            break;
        case 1:
        default:
            _designLabInstrumentView.viewportWidth = 1200;
            _designLabInstrumentView.viewportHeight = 800;
            break;
    }
    [self updateScrollableDocumentGeometryRestoringOrigin:NSZeroPoint];
    [_designLabInstrumentView setNeedsDisplay:YES];
}

- (void)designLabImportButtonDidClick:(id)sender {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.title = @"Choose Design Lab Source";
    panel.prompt = @"Admit Source";
    if ([panel runModal] != NSModalResponseOK) {
        return;
    }
    [self replaceDesignLabSourceWithURL:panel.URL];
}

- (void)designLabRerenderButtonDidClick:(id)sender {
    _designLabLoadedSourceURL = nil;
    _designLabLastExtractedSourceURL = nil;
    [self updateDesignLabSourceRenderWithContents:self.contents ?: @""];
}

- (void)designLabExtractButtonDidClick:(id)sender {
    if (!_designLabLoadedSourceURL) {
        [self updateDesignLabSourceRenderWithContents:self.contents ?: @""];
    }
    if (!_designLabLoadedSourceURL) {
        _designLabSourceStatusLabel.stringValue = @"Extract skipped · no rendered HTML source";
        return;
    }
    _designLabLastExtractedSourceURL = nil;
    [self extractDesignLabEvidenceForSourceURL:_designLabLoadedSourceURL];
}

- (void)designLabPromoteButtonDidClick:(id)sender {
    _designLabModeControl.selectedSegment = 2;
    [self designLabModeControlDidChange:_designLabModeControl];
    [self designLabExportButtonDidClick:sender];
}

- (NSString *)designLabExportDirectoryForModelPath:(NSString *)modelPath model:(NSDictionary *)model {
    NSString *modelDirectory = modelPath.stringByDeletingLastPathComponent ?: @"";
    NSString *canvasDirectory = [modelDirectory.lastPathComponent isEqualToString:@"models"] ?
            modelDirectory.stringByDeletingLastPathComponent : modelDirectory.stringByDeletingLastPathComponent;
    NSString *exportsDirectory = [canvasDirectory stringByAppendingPathComponent:@"exports"];
    NSString *sourceLocator = [self designModelStringForKey:@"locator"
                                               inDictionary:[model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{}
                                                   fallback:@"design"];
    NSString *baseName = sourceLocator.lastPathComponent.stringByDeletingPathExtension ?: @"design";
    if (!baseName.length) {
        baseName = modelPath.lastPathComponent.stringByDeletingPathExtension ?: @"design";
    }
    NSMutableString *safeName = [NSMutableString string];
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"];
    for (NSUInteger i = 0; i < baseName.length; i++) {
        unichar character = [baseName characterAtIndex:i];
        [safeName appendString:[allowed characterIsMember:character] ? [NSString stringWithCharacters:&character length:1] : @"-"];
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *timestamp = [formatter stringFromDate:NSDate.date];
    return [exportsDirectory stringByAppendingPathComponent:[NSString stringWithFormat:@"design-%@-%@", safeName.length ? safeName : @"source", timestamp]];
}

- (NSDictionary *)designLabPackageManifestForModel:(NSDictionary *)model
                                        exportPath:(NSString *)exportPath
                                      writtenFiles:(NSArray<NSString *> *)writtenFiles
                                         createdAt:(NSNumber *)createdAt {
    NSDictionary *provenance = [model[@"provenance"] isKindOfClass:NSDictionary.class] ? model[@"provenance"] : @{};
    return @{
        @"schemaVersion": @"aurelian.design-package.v1",
        @"status": @"canonical-export-created",
        @"createdAt": createdAt ?: @0,
        @"modelPath": self.path ?: @"",
        @"relatedArtifactPath": self.designModelRelatedArtifactPath ?: @"",
        @"exportPath": exportPath ?: @"",
        @"files": writtenFiles ?: @[],
        @"source": [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{},
        @"honestyContract": [provenance[@"honestyContract"] isKindOfClass:NSArray.class] ? provenance[@"honestyContract"] : @[ @"observed", @"inferred", @"manual", @"canonical" ],
        @"lastExtraction": [provenance[@"lastExtraction"] isKindOfClass:NSDictionary.class] ? provenance[@"lastExtraction"] : @{}
    };
}

- (void)designLabExportButtonDidClick:(id)sender {
    if (!self.showsDesignModelPreview) {
        return;
    }
    NSMutableDictionary *model = [self designLabMutableModelForContents:self.contents ?: @""];
    if (!model) {
        _designLabSourceStatusLabel.stringValue = @"Export failed · model JSON unreadable";
        return;
    }

    NSString *exportPath = [self designLabExportDirectoryForModelPath:self.path ?: @"" model:model];
    NSError *createError = nil;
    if (![NSFileManager.defaultManager createDirectoryAtPath:exportPath
                                 withIntermediateDirectories:YES
                                                  attributes:nil
                                                       error:&createError]) {
        _designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Export failed · %@", createError.localizedDescription ?: @"could not create directory"];
        return;
    }

    NSDictionary *provenance = [model[@"provenance"] isKindOfClass:NSDictionary.class] ? model[@"provenance"] : @{};
    NSDictionary *lastExtraction = [provenance[@"lastExtraction"] isKindOfClass:NSDictionary.class] ? provenance[@"lastExtraction"] : @{};
    NSNumber *createdAt = @((long long)[NSDate.date timeIntervalSince1970]);
    NSMutableArray<NSString *> *writtenFiles = [NSMutableArray array];
    NSArray<NSDictionary<NSString *, id> *> *artifacts = @[
        @{
            @"name": @"design-tokens.json",
            @"object": @{
                @"schemaVersion": @"aurelian.design-tokens.v1",
                @"createdAt": createdAt,
                @"status": @"canonical-export-created",
                @"tokens": [model[@"tokens"] isKindOfClass:NSDictionary.class] ? model[@"tokens"] : @{}
            }
        },
        @{
            @"name": @"component-manifest.json",
            @"object": @{
                @"schemaVersion": @"aurelian.component-manifest.v1",
                @"createdAt": createdAt,
                @"status": @"canonical-export-created",
                @"components": [model[@"components"] isKindOfClass:NSArray.class] ? model[@"components"] : @[]
            }
        },
        @{
            @"name": @"layout-schema.json",
            @"object": @{
                @"schemaVersion": @"aurelian.layout-schema.v1",
                @"createdAt": createdAt,
                @"status": @"canonical-export-created",
                @"viewport": [lastExtraction[@"viewport"] isKindOfClass:NSDictionary.class] ? lastExtraction[@"viewport"] : @{},
                @"regions": [model[@"regions"] isKindOfClass:NSArray.class] ? model[@"regions"] : @[]
            }
        },
        @{
            @"name": @"source-report.json",
            @"object": @{
                @"schemaVersion": @"aurelian.source-report.v1",
                @"createdAt": createdAt,
                @"status": @"canonical-export-created",
                @"source": [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{},
                @"provenance": provenance,
                @"evidenceCount": @([self designModelCountForCollection:model[@"evidence"]]),
                @"relatedArtifactPath": self.designModelRelatedArtifactPath ?: @""
            }
        }
    ];

    for (NSDictionary<NSString *, id> *artifact in artifacts) {
        NSString *name = [artifact[@"name"] isKindOfClass:NSString.class] ? artifact[@"name"] : @"";
        NSString *artifactPath = [exportPath stringByAppendingPathComponent:name];
        if (![self writeDesignLabJSONObject:artifact[@"object"] toPath:artifactPath]) {
            _designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Export failed · could not write %@", name.length ? name : @"package file"];
            return;
        }
        [writtenFiles addObject:name];
    }

    NSDictionary *packageManifest = [self designLabPackageManifestForModel:model
                                                                exportPath:exportPath
                                                              writtenFiles:writtenFiles
                                                                 createdAt:createdAt];
    NSString *packagePath = [exportPath stringByAppendingPathComponent:@"aurelian-design-package.json"];
    if (![self writeDesignLabJSONObject:packageManifest toPath:packagePath]) {
        _designLabSourceStatusLabel.stringValue = @"Export failed · could not write package manifest";
        return;
    }
    [writtenFiles addObject:@"aurelian-design-package.json"];

    NSMutableDictionary *exports = [self designLabMutableDictionaryFromModel:model key:@"exports"];
    exports[@"status"] = @"exported-canonical-package";
    exports[@"lastExportPath"] = exportPath ?: @"";
    exports[@"exportedAt"] = createdAt;
    exports[@"targets"] = writtenFiles;
    NSMutableDictionary *mutableProvenance = [self designLabMutableDictionaryFromModel:model key:@"provenance"];
    mutableProvenance[@"modelState"] = @"canonical-package-exported";
    mutableProvenance[@"lastExport"] = packageManifest;

    NSString *newContents = nil;
    if (![self writeDesignLabModel:model toPath:self.path ?: @"" newContents:&newContents]) {
        _designLabSourceStatusLabel.stringValue = @"Export wrote package · failed to update model";
        return;
    }
    _designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Exported canonical package · %@", exportPath.lastPathComponent ?: @"package"];
    self.contents = newContents ?: self.contents ?: @"";
}

- (void)mergeDesignLabExtractionResult:(NSDictionary *)result sourceURL:(NSURL *)sourceURL {
    if (![result isKindOfClass:NSDictionary.class] || !sourceURL) {
        return;
    }
    NSMutableDictionary *model = [self designLabMutableModelForContents:self.contents ?: @""];
    if (!model) {
        _designLabSourceStatusLabel.stringValue = @"Reference render · extraction skipped: model JSON unreadable";
        return;
    }

    NSMutableDictionary *source = [self designLabMutableDictionaryFromModel:model key:@"source"];
    source[@"renderState"] = @"observed-evidence-extracted";
    source[@"assetCompleteness"] = @"observed-local-document";
    source[@"renderedLocator"] = sourceURL.path ?: @"";

    NSMutableDictionary *tokens = [self designLabMutableDictionaryFromModel:model key:@"tokens"];
    NSDictionary *extractedTokens = [result[@"tokens"] isKindOfClass:NSDictionary.class] ? result[@"tokens"] : @{};
    for (NSString *groupName in @[ @"colors", @"typography", @"spacing", @"radius", @"effects" ]) {
        NSMutableDictionary *tokenGroup = [self designLabMutableDictionaryFromModel:tokens key:groupName];
        [self mergeDesignLabExtractedTokenGroup:extractedTokens[groupName] intoTokenGroup:tokenGroup];
    }

    model[@"evidence"] = [self designLabArrayByKeepingManualEntriesFromArray:model[@"evidence"]
                                                       addingExtractedEntries:result[@"evidence"]];
    model[@"regions"] = [self designLabArrayByKeepingManualEntriesFromArray:model[@"regions"]
                                                      addingExtractedEntries:result[@"regions"]];
    model[@"components"] = [self designLabArrayByKeepingManualEntriesFromArray:model[@"components"]
                                                         addingExtractedEntries:result[@"components"]];

    NSMutableDictionary *provenance = [self designLabMutableDictionaryFromModel:model key:@"provenance"];
    provenance[@"modelState"] = @"observed-evidence-extracted";
    NSMutableDictionary *extraction = [NSMutableDictionary dictionary];
    for (NSString *key in @[ @"schemaVersion", @"extractedAt", @"url", @"title", @"viewport" ]) {
        id value = result[key];
        if (value) {
            extraction[key] = value;
        }
    }
    extraction[@"sourcePath"] = sourceURL.path ?: @"";
    extraction[@"status"] = @"observed";
    provenance[@"lastExtraction"] = extraction;

    NSString *newContents = nil;
    if (![self writeDesignLabModel:model toPath:self.path ?: @"" newContents:&newContents]) {
        _designLabSourceStatusLabel.stringValue = @"Reference render · extraction failed to save model";
        return;
    }

    _designLabLastExtractedSourceURL = sourceURL;
    NSUInteger evidenceCount = [result[@"evidence"] isKindOfClass:NSArray.class] ? [(NSArray *)result[@"evidence"] count] : 0;
    _designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Reference render · extracted %@ observed evidence rows", @(evidenceCount)];
    self.contents = newContents ?: self.contents ?: @"";
}

- (void)extractDesignLabEvidenceForSourceURL:(NSURL *)sourceURL {
    if (!self.showsDesignModelPreview || !sourceURL || _designLabExtractionInFlight || [_designLabLastExtractedSourceURL isEqual:sourceURL]) {
        return;
    }
    NSString *script = [self designLabExtractionScript];
    if (!script.length) {
        _designLabSourceStatusLabel.stringValue = @"Reference render · extraction script unavailable";
        return;
    }

    _designLabExtractionInFlight = YES;
    __weak __typeof(self) weakSelf = self;
    [_designLabSourceWebView evaluateJavaScript:script
                              completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf->_designLabExtractionInFlight = NO;
        if (error) {
            strongSelf->_designLabSourceStatusLabel.stringValue = [NSString stringWithFormat:@"Reference render · extraction unavailable: %@", error.localizedDescription ?: @"WebKit error"];
            return;
        }
        if (![result isKindOfClass:NSDictionary.class]) {
            strongSelf->_designLabSourceStatusLabel.stringValue = @"Reference render · extraction returned no evidence";
            return;
        }
        [strongSelf mergeDesignLabExtractionResult:(NSDictionary *)result sourceURL:sourceURL];
    }];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    if (webView != _designLabSourceWebView || !_designLabLoadedSourceURL) {
        return;
    }
    [self extractDesignLabEvidenceForSourceURL:_designLabLoadedSourceURL];
}

- (void)updateDesignLabSourceRenderWithContents:(NSString *)contents {
    NSString *status = nil;
    NSURL *sourceURL = [self designLabRenderableSourceURLForModelContents:contents ?: @"" status:&status];
    _designLabSourceStatusLabel.stringValue = status ?: @"Reference source unavailable";
    _designLabSourceWebView.hidden = YES;
    _designLabSourceImageView.hidden = YES;
    _designLabSourceImageView.image = nil;

    if (!sourceURL) {
        _designLabLoadedSourceURL = nil;
        return;
    }

    if ([self designLabPathExtensionIsHTML:sourceURL.pathExtension]) {
        _designLabSourceWebView.hidden = NO;
        if (![_designLabLoadedSourceURL isEqual:sourceURL]) {
            NSURL *readAccessURL = sourceURL.URLByDeletingLastPathComponent ?: sourceURL;
            [_designLabSourceWebView loadFileURL:sourceURL allowingReadAccessToURL:readAccessURL];
            _designLabLoadedSourceURL = sourceURL;
        } else {
            [self extractDesignLabEvidenceForSourceURL:sourceURL];
        }
        return;
    }

    if ([self designLabPathExtensionIsImage:sourceURL.pathExtension]) {
        _designLabSourceImageView.hidden = NO;
        _designLabSourceImageView.image = [[NSImage alloc] initWithContentsOfURL:sourceURL];
        _designLabLoadedSourceURL = sourceURL;
        _designLabLastExtractedSourceURL = sourceURL;
    }
}

- (void)updateDesignModelInspectorWithContents:(NSString *)contents path:(NSString *)path {
    NSDictionary *model = [self designModelJSONObjectForContents:contents ?: @""];
    NSDictionary *source = [model[@"source"] isKindOfClass:NSDictionary.class] ? model[@"source"] : @{};
    NSDictionary *exports = [model[@"exports"] isKindOfClass:NSDictionary.class] ? model[@"exports"] : @{};
    NSDictionary *provenance = [model[@"provenance"] isKindOfClass:NSDictionary.class] ? model[@"provenance"] : @{};
    NSString *locator = [self designModelStringForKey:@"locator" inDictionary:source fallback:path ?: @""];
    NSURL *sourceURL = [self designLabFileURLForLocator:locator];
    _designLabInstrumentView.sourceName = sourceURL.lastPathComponent.length ? sourceURL.lastPathComponent : (path.lastPathComponent ?: @"source");
    _designLabInstrumentView.sourceKind = [self designModelStringForKey:@"kind" inDictionary:source fallback:@"unknown"];
    _designLabInstrumentView.renderState = [self designModelStringForKey:@"renderState" inDictionary:source fallback:@"not-rendered"];
    _designLabInstrumentView.assetState = [self designModelStringForKey:@"assetCompleteness" inDictionary:source fallback:@"not-evaluated"];
    _designLabInstrumentView.exportState = [self designModelStringForKey:@"status" inDictionary:exports fallback:@"not-exported"];
    _designLabInstrumentView.modelState = [self designModelStringForKey:@"modelState" inDictionary:provenance fallback:@"draft"];
    _designLabInstrumentView.regionCount = [self designModelCountForCollection:model[@"regions"]];
    _designLabInstrumentView.componentCount = [self designModelCountForCollection:model[@"components"]];
    _designLabInstrumentView.evidenceCount = [self designModelCountForCollection:model[@"evidence"]];
    [_designLabInstrumentView setNeedsDisplay:YES];
    [self updateDesignLabSourceRenderWithContents:contents ?: @""];
    [self updateScrollableDocumentGeometryRestoringOrigin:_scrollView.contentView.bounds.origin];
}

- (void)openTextPreviewWithTitle:(NSString *)title path:(NSString *)path contents:(NSString *)contents {
    NSInteger index = [self previewTabIndexForPath:path];
    if (index >= 0 && index == _activePreviewTabIndex && !self.showsImagePreview) {
        [self persistActivePreviewTab];
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
        [self applyPreviewTabAtIndex:index];
        return;
    }

    [self persistActivePreviewTab];
    if (index < 0) {
        [_previewTabs addObject:[self previewTabWithTitle:title
                                                      path:path
                                                  contents:contents
                                                     image:nil
                                         showsImagePreview:NO
                                         markdownRendered:[self defaultMarkdownRenderedForNewPreviewAtPath:path]]];
        index = (NSInteger)_previewTabs.count - 1;
        [self rebuildPreviewTabButtons];
    } else {
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
    }
    [self applyPreviewTabAtIndex:index];
}

- (void)openCanvasArtifactPreviewWithTitle:(NSString *)title path:(NSString *)path contents:(NSString *)contents {
    NSString *metadataSummary = [self canvasArtifactMetadataSummaryForContents:contents ?: @""];
    NSInteger index = [self previewTabIndexForPath:path];
    if (index >= 0 && index == _activePreviewTabIndex && !self.showsImagePreview) {
        [self persistActivePreviewTab];
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
        NSMutableDictionary<NSString *, id> *tab = _previewTabs[index];
        tab[@"showsCanvasArtifactPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
        [self applyPreviewTabAtIndex:index];
        return;
    }

    [self persistActivePreviewTab];
    if (index < 0) {
        NSMutableDictionary<NSString *, id> *tab = [self previewTabWithTitle:title
                                                                        path:path
                                                                    contents:contents
                                                                       image:nil
                                                           showsImagePreview:NO
                                                           markdownRendered:[self defaultMarkdownRenderedForNewPreviewAtPath:path]];
        tab[@"showsCanvasArtifactPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
        [_previewTabs addObject:tab];
        index = (NSInteger)_previewTabs.count - 1;
        [self rebuildPreviewTabButtons];
    } else {
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
        NSMutableDictionary<NSString *, id> *tab = _previewTabs[index];
        tab[@"showsCanvasArtifactPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
    }
    [self applyPreviewTabAtIndex:index];
}

- (void)openDesignModelPreviewWithTitle:(NSString *)title
                                   path:(NSString *)path
                               contents:(NSString *)contents
                    relatedArtifactPath:(NSString *)relatedArtifactPath {
    NSString *metadataSummary = [self designModelMetadataSummaryForContents:contents ?: @""];
    NSString *relationSummary = relatedArtifactPath.length ? @"linked artifact" : @"orphan model";
    metadataSummary = metadataSummary.length ?
            [metadataSummary stringByAppendingFormat:@" · %@", relationSummary] :
            relationSummary;
    NSInteger index = [self previewTabIndexForPath:path];
    if (index >= 0 && index == _activePreviewTabIndex && !self.showsImagePreview) {
        [self persistActivePreviewTab];
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
        NSMutableDictionary<NSString *, id> *tab = _previewTabs[index];
        tab[@"showsDesignModelPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
        tab[@"designModelRelatedArtifactPath"] = relatedArtifactPath ?: @"";
        [self applyPreviewTabAtIndex:index];
        return;
    }

    [self persistActivePreviewTab];
    if (index < 0) {
        NSMutableDictionary<NSString *, id> *tab = [self previewTabWithTitle:title
                                                                        path:path
                                                                    contents:contents
                                                                       image:nil
                                                           showsImagePreview:NO
                                                           markdownRendered:NO];
        tab[@"showsDesignModelPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
        tab[@"designModelRelatedArtifactPath"] = relatedArtifactPath ?: @"";
        [_previewTabs addObject:tab];
        index = (NSInteger)_previewTabs.count - 1;
        [self rebuildPreviewTabButtons];
    } else {
        [self refreshTextPreviewTabAtIndex:index title:title path:path contents:contents];
        NSMutableDictionary<NSString *, id> *tab = _previewTabs[index];
        tab[@"showsDesignModelPreview"] = @YES;
        tab[@"canvasMetadataSummary"] = metadataSummary;
        tab[@"designModelRelatedArtifactPath"] = relatedArtifactPath ?: @"";
    }
    [self applyPreviewTabAtIndex:index];
}

- (NSURL *)designLabApplicationURL {
    NSString *path = [NSBundle.mainBundle pathForResource:@"aurelian-design-lab" ofType:@"html"];
    return path.length ? [NSURL fileURLWithPath:path] : nil;
}

- (void)openDesignLabApplicationPreview {
    [self persistActivePreviewTab];
    self.title = @"Aurelian Design Lab";
    self.path = @"aurelian-design-lab://app";
    self.contents = @"";
    self.previewImage = nil;
    self.canvasMetadataSummary = @"web-application · prototype-runtime";
    self.designModelRelatedArtifactPath = @"";
    self.showsImagePreview = NO;
    self.showsCanvasArtifactPreview = NO;
    self.showsDesignModelPreview = NO;
    self.showsDesignLabApplicationPreview = YES;
    _activePreviewTabIndex = -1;
    [self updatePreviewTabButtons];
    NSURL *appURL = [self designLabApplicationURL];
    if (appURL) {
        [_designLabApplicationWebView loadFileURL:appURL allowingReadAccessToURL:appURL.URLByDeletingLastPathComponent];
    }
    [self updateDocumentViewForCurrentMode];
    [self setNeedsLayout:YES];
}

- (void)openImagePreviewWithTitle:(NSString *)title path:(NSString *)path image:(NSImage *)image {
    NSInteger index = [self previewTabIndexForPath:path];
    if (index >= 0 && index == _activePreviewTabIndex && self.showsImagePreview) {
        [self updatePreviewTabButtons];
        return;
    }

    [self persistActivePreviewTab];
    if (index < 0) {
        [_previewTabs addObject:[self previewTabWithTitle:title
                                                      path:path
                                                  contents:@""
                                                     image:image
                                         showsImagePreview:YES
                                         markdownRendered:NO]];
        index = (NSInteger)_previewTabs.count - 1;
        [self rebuildPreviewTabButtons];
    }
    [self applyPreviewTabAtIndex:index];
}

- (void)setTitle:(NSString *)title {
    _title = [title ?: @"" copy];
    _titleLabel.stringValue = _title.length ? _title : @"File Preview";
    _titleLabel.textColor = [self previewPrimaryTextColor];
}

- (void)setPath:(NSString *)path {
    NSString *newPath = path ?: @"";
    const BOOL pathChanged = ![_path ?: @"" isEqualToString:newPath];
    _path = [newPath copy];
    _pathLabel.stringValue = _path;
    _pathLabel.textColor = [self previewSecondaryTextColor];
    if (pathChanged) {
        [self scrollPreviewToTopAfterNextLayout];
    }
    [self updateMarkdownPreviewAvailability];
}

- (void)setCanvasMetadataSummary:(NSString *)canvasMetadataSummary {
    _canvasMetadataSummary = [canvasMetadataSummary ?: @"" copy];
    _canvasMetadataLabel.stringValue = _canvasMetadataSummary;
    _canvasMetadataLabel.hidden = !(self.showsCanvasArtifactPreview || self.showsDesignModelPreview) || _canvasMetadataSummary.length == 0;
    [self setNeedsLayout:YES];
}

- (void)setShowsCanvasArtifactPreview:(BOOL)showsCanvasArtifactPreview {
    _showsCanvasArtifactPreview = showsCanvasArtifactPreview;
    _canvasMetadataLabel.hidden = !(showsCanvasArtifactPreview || self.showsDesignModelPreview) || self.canvasMetadataSummary.length == 0;
    [self setNeedsLayout:YES];
}

- (void)setShowsDesignModelPreview:(BOOL)showsDesignModelPreview {
    _showsDesignModelPreview = showsDesignModelPreview;
    _canvasMetadataLabel.hidden = !(showsDesignModelPreview || self.showsCanvasArtifactPreview) || self.canvasMetadataSummary.length == 0;
    const BOOL designFace = showsDesignModelPreview || self.showsDesignLabApplicationPreview;
    _closeButton.title = designFace ? @"← Workspace" : @"×";
    _closeButton.toolTip = designFace ? @"Back to Workspace" : @"Close Preview";
    _fullscreenButton.hidden = designFace;
    [self updateMarkdownPreviewAvailability];
    [self updateDocumentViewForCurrentMode];
    [self setNeedsLayout:YES];
}

- (void)setShowsDesignLabApplicationPreview:(BOOL)showsDesignLabApplicationPreview {
    _showsDesignLabApplicationPreview = showsDesignLabApplicationPreview;
    const BOOL designFace = showsDesignLabApplicationPreview || self.showsDesignModelPreview;
    _closeButton.title = designFace ? @"← Workspace" : @"×";
    _closeButton.toolTip = designFace ? @"Back to Workspace" : @"Close Preview";
    _fullscreenButton.hidden = designFace;
    [self updateMarkdownPreviewAvailability];
    [self updateDocumentViewForCurrentMode];
    [self setNeedsLayout:YES];
}

- (void)setContents:(NSString *)contents {
    NSString *newContents = contents ?: @"";
    const BOOL contentsChanged = ![_contents ?: @"" isEqualToString:newContents];
    const BOOL textViewOutOfSync = ![_textView.string ?: @"" isEqualToString:newContents];
    _contents = [newContents copy];
    if (contentsChanged || textViewOutOfSync || _applyingPreviewTab) {
        _textView.string = _contents;
        [self applyRawPreviewTextColor];
        if (!_applyingPreviewTab && contentsChanged) {
            _markdownRendered = NO;
            _markdownModeControl.selectedSegment = 1;
            [self scrollPreviewToTopAfterNextLayout];
        }
        if (self.showsDesignModelPreview) {
            [self updateDesignModelInspectorWithContents:_contents path:self.path ?: @""];
        } else {
            [self updateRenderedMarkdownWithContents:_contents];
        }
    }
    const BOOL previewUnavailable = [_contents hasPrefix:@"Preview unavailable.\n\n"];
    _textView.editable = !previewUnavailable && !self.showsDesignModelPreview;
    _saveButton.enabled = !previewUnavailable && !self.showsDesignModelPreview;
    _saveButton.hidden = self.showsDesignModelPreview;
    _designLabExportButton.hidden = !self.showsDesignModelPreview;
    _designLabExportButton.enabled = self.showsDesignModelPreview && !previewUnavailable;
    self.previewImage = nil;
    self.showsImagePreview = NO;
}

- (void)setPreviewImage:(NSImage *)previewImage {
    _previewImage = previewImage;
    _imageView.image = previewImage;
    if (previewImage) {
        [self scrollPreviewToTopAfterNextLayout];
    }
}

- (void)setShowsImagePreview:(BOOL)showsImagePreview {
    _showsImagePreview = showsImagePreview;
    [self updateMarkdownPreviewAvailability];
    [self updateDocumentViewForCurrentMode];
    [self setNeedsLayout:YES];
}

- (void)markdownModeControlDidChange:(id)sender {
    _markdownRendered = (_markdownModeControl.selectedSegment == 0) && _markdownPreviewAvailable;
    _markdownModeControl.selectedSegment = _markdownRendered ? 0 : 1;
    if (_markdownRendered) {
        [self updateRenderedMarkdownWithContents:_textView.string ?: @""];
    }
    [self updateDocumentViewForCurrentMode];
    [self persistActivePreviewTab];
    [self setNeedsLayout:YES];
}

- (void)saveButtonDidClick:(id)sender {
    if (self.showsImagePreview) {
        return;
    }
    [self.delegate workspaceMarkdownPreviewView:self
                          didRequestSaveContents:_textView.string ?: @""
                                           toPath:self.path ?: @""];
}

- (void)fullscreenButtonDidClick:(id)sender {
    [self.delegate workspaceMarkdownPreviewViewDidRequestToggleFullscreen:self];
}

- (void)closeButtonDidClick:(id)sender {
    if (self.showsDesignLabApplicationPreview) {
        self.showsDesignLabApplicationPreview = NO;
        [self.delegate workspaceMarkdownPreviewViewDidRequestClose:self];
        return;
    }
    if (_activePreviewTabIndex >= 0 && _activePreviewTabIndex < (NSInteger)_previewTabs.count) {
        [self closePreviewTabAtIndex:_activePreviewTabIndex];
        return;
    }
    [_previewTabs removeAllObjects];
    [self rebuildPreviewTabButtons];
    _activePreviewTabIndex = -1;
    [self updatePreviewTabButtons];
    [self.delegate workspaceMarkdownPreviewViewDidRequestClose:self];
}

- (BOOL)workspacePreviewPanelDidRequestCancel:(id)sender {
    if (!self.showsDesignModelPreview && !self.showsDesignLabApplicationPreview) {
        return NO;
    }
    [self closeButtonDidClick:sender];
    return YES;
}

- (void)setFullscreen:(BOOL)fullscreen {
    _fullscreen = fullscreen;
    _fullscreenButton.toolTip = fullscreen ? @"Exit Full Screen Preview" : @"Enter Full Screen Preview";
    [self refreshScrollablePreviewLayout];
}

- (void)focusEditor {
    if (!self.showsImagePreview && !self.showsDesignModelPreview && !self.showsDesignLabApplicationPreview && !_markdownRendered) {
        [self.window makeFirstResponder:_textView];
    } else if (self.showsDesignLabApplicationPreview) {
        [self.window makeFirstResponder:_designLabApplicationWebView];
    }
}

- (void)refreshScrollablePreviewLayout {
    [self setNeedsLayout:YES];
    [self layoutSubtreeIfNeeded];
    [self updateScrollableDocumentGeometryRestoringOrigin:_scrollView.contentView.bounds.origin];
    [_scrollView flashScrollers];
}

- (void)scrollWheel:(NSEvent *)event {
    if (_forwardingScrollWheelEvent) {
        [super scrollWheel:event];
        return;
    }
    _forwardingScrollWheelEvent = YES;
    [_scrollView scrollWheel:event];
    _forwardingScrollWheelEvent = NO;
}

- (BOOL)pathIsMarkdown {
    return [self pathCanRenderMarkdown:self.path ?: @""];
}

- (void)scrollPreviewToTopAfterNextLayout {
    _shouldScrollPreviewToTopAfterLayout = YES;
    [self setNeedsLayout:YES];
}

- (void)scrollCurrentPreviewDocumentToTop {
    if (_scrollView.documentView == _textView) {
        [_textView scrollRangeToVisible:NSMakeRange(0, 0)];
    } else if (_scrollView.documentView == _renderedTextView) {
        [_renderedTextView scrollRangeToVisible:NSMakeRange(0, 0)];
    } else {
        [_scrollView.contentView scrollToPoint:NSMakePoint(0, 0)];
    }
    [_scrollView reflectScrolledClipView:_scrollView.contentView];
}

- (void)updateMarkdownPreviewAvailability {
    _markdownPreviewAvailable = !self.showsImagePreview && !self.showsDesignModelPreview && !self.showsDesignLabApplicationPreview && [self pathIsMarkdown];
    if (!_markdownPreviewAvailable) {
        _markdownRendered = NO;
        _markdownModeControl.selectedSegment = 1;
    }
    _markdownModeControl.hidden = !_markdownPreviewAvailable;
}

- (void)updateDocumentViewForCurrentMode {
    const NSPoint visibleOrigin = _scrollView.contentView.bounds.origin;
    const BOOL previewUnavailable = [_textView.string ?: @"" hasPrefix:@"Preview unavailable.\n\n"];
    NSView *documentView = _textView;
    if (self.showsDesignLabApplicationPreview) {
        documentView = _designLabApplicationWebView;
    } else if (self.showsImagePreview) {
        documentView = _imageView;
    } else if (self.showsDesignModelPreview) {
        documentView = _designLabContainerView;
    } else if (_markdownPreviewAvailable && _markdownRendered) {
        documentView = _renderedTextView;
    }
    if (_scrollView.documentView != documentView) {
        _scrollView.documentView = documentView;
    }
    _scrollView.hasVerticalScroller = !self.showsDesignLabApplicationPreview;
    [self updateScrollableDocumentGeometryRestoringOrigin:self.showsDesignLabApplicationPreview ? NSZeroPoint : visibleOrigin];
    [documentView setNeedsDisplay:YES];
    [_scrollView.contentView setNeedsDisplay:YES];
    [_scrollView setNeedsDisplay:YES];
    _saveButton.hidden = self.showsDesignLabApplicationPreview || self.showsDesignModelPreview || self.showsImagePreview || (_markdownPreviewAvailable && _markdownRendered);
    _saveButton.enabled = !previewUnavailable && !self.showsDesignLabApplicationPreview && !self.showsDesignModelPreview && !self.showsImagePreview && !(_markdownPreviewAvailable && _markdownRendered);
    _designLabExportButton.hidden = !self.showsDesignModelPreview;
    _designLabExportButton.enabled = self.showsDesignModelPreview && !previewUnavailable;
}

- (NSString *)canvasRenderedMarkdownContentsForContents:(NSString *)contents {
    NSString *string = contents ?: @"";
    if (!self.showsCanvasArtifactPreview) {
        return string;
    }
    NSArray<NSString *> *lines = [string componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    if (lines.count == 0 || ![lines.firstObject isEqualToString:@"---"]) {
        return string;
    }
    NSInteger closingIndex = -1;
    for (NSUInteger index = 1; index < lines.count; index++) {
        if ([lines[index] isEqualToString:@"---"]) {
            closingIndex = (NSInteger)index;
            break;
        }
    }
    if (closingIndex < 0 || closingIndex + 1 >= (NSInteger)lines.count) {
        return string;
    }
    NSUInteger bodyStartIndex = (NSUInteger)closingIndex + 1;
    while (bodyStartIndex < lines.count && [lines[bodyStartIndex] length] == 0) {
        bodyStartIndex++;
    }
    if (bodyStartIndex >= lines.count) {
        return @"";
    }
    NSArray<NSString *> *bodyLines = [lines subarrayWithRange:NSMakeRange(bodyStartIndex, lines.count - bodyStartIndex)];
    return [bodyLines componentsJoinedByString:@"\n"];
}

- (void)updateRenderedMarkdownWithContents:(NSString *)contents {
    NSString *renderedContents = [self canvasRenderedMarkdownContentsForContents:contents ?: @""];
    [_renderedTextView.textStorage setAttributedString:[self renderedMarkdownAttributedStringFromString:renderedContents]];
    [_renderedTextView.layoutManager ensureLayoutForTextContainer:_renderedTextView.textContainer];
    [_renderedTextView setNeedsDisplay:YES];
    [self updateScrollableDocumentGeometryRestoringOrigin:_scrollView.contentView.bounds.origin];
}

- (NSAttributedString *)renderedMarkdownAttributedStringFromString:(NSString *)contents {
    // Delegate to the shared renderer so the preview panel and the Sidecar
    // Console render identically. Frontmatter is already stripped upstream by
    // -canvasRenderedMarkdownContentsForContents:, so don't strip again here.
    iTermConsoleMarkdownRenderer *renderer =
        [[iTermConsoleMarkdownRenderer alloc] initWithLightTheme:iTermWorkspaceChromeUsesLightThemeForView(self)
                                                    primaryColor:[self previewPrimaryTextColor]
                                                  secondaryColor:[self previewSecondaryTextColor]];
    return [renderer attributedStringFromMarkdown:contents stripFrontmatter:NO];
}

- (void)configureTextViewForScrolling:(NSTextView *)textView {
    const CGFloat clipWidth = MAX(0, NSWidth(_scrollView.contentView.bounds));
    const CGFloat clipHeight = MAX(0, NSHeight(_scrollView.contentView.bounds));
    if (clipWidth <= 0 || clipHeight <= 0) {
        return;
    }

    textView.minSize = NSMakeSize(0, clipHeight);
    textView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    textView.verticallyResizable = YES;
    textView.horizontallyResizable = NO;
    textView.autoresizingMask = NSViewWidthSizable;
    textView.textContainer.containerSize = NSMakeSize(clipWidth, CGFLOAT_MAX);
    textView.textContainer.widthTracksTextView = YES;
    [textView.layoutManager ensureLayoutForTextContainer:textView.textContainer];

    const NSRect usedRect = [textView.layoutManager usedRectForTextContainer:textView.textContainer];
    const CGFloat textHeight = ceil(NSMaxY(usedRect) + textView.textContainerInset.height * 2);
    textView.frame = NSMakeRect(0, 0, clipWidth, MAX(clipHeight, textHeight));
}

- (CGFloat)configureTextView:(NSTextView *)textView
                     forWidth:(CGFloat)width
                minimumHeight:(CGFloat)minimumHeight {
    const CGFloat safeWidth = MAX(1, width);
    textView.minSize = NSMakeSize(0, minimumHeight);
    textView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    textView.verticallyResizable = YES;
    textView.horizontallyResizable = NO;
    textView.autoresizingMask = NSViewWidthSizable;
    textView.textContainer.containerSize = NSMakeSize(safeWidth, CGFLOAT_MAX);
    textView.textContainer.widthTracksTextView = YES;
    [textView.layoutManager ensureLayoutForTextContainer:textView.textContainer];

    const NSRect usedRect = [textView.layoutManager usedRectForTextContainer:textView.textContainer];
    const CGFloat textHeight = ceil(NSMaxY(usedRect) + textView.textContainerInset.height * 2);
    textView.frame = NSMakeRect(0, 0, safeWidth, MAX(minimumHeight, textHeight));
    return NSHeight(textView.frame);
}

- (void)layoutDesignLabDocumentForVisibleHeight:(CGFloat)visibleHeight width:(CGFloat)width {
    const CGFloat safeWidth = MAX(1, width);
    const CGFloat safeHeight = MAX(420, visibleHeight);
    const CGFloat topBarHeight = 48;
    const CGFloat pipelineHeight = 34;
    const CGFloat bottomBarHeight = 30;
    const CGFloat leftWidth = 300;
    const CGFloat rightWidth = 330;
    const CGFloat horizontalGutter = 64;
    const CGFloat verticalGutter = 58;
    const CGFloat statusHeight = 30;
    _designLabContainerView.frame = NSMakeRect(0, 0, safeWidth, safeHeight);
    _designLabInstrumentView.frame = _designLabContainerView.bounds;
    if (_renderedTextView.superview == _designLabContainerView) {
        [_renderedTextView removeFromSuperview];
    }
    const CGFloat availableCanvasWidth = MAX(360, safeWidth - leftWidth - rightWidth - horizontalGutter * 2);
    const CGFloat availableCanvasHeight = MAX(260, safeHeight - topBarHeight - pipelineHeight - bottomBarHeight - verticalGutter * 2);
    const CGFloat viewportWidth = MAX(1, _designLabInstrumentView.viewportWidth);
    const CGFloat viewportHeight = MAX(1, _designLabInstrumentView.viewportHeight);
    const CGFloat canvasScale = MIN(1.0, MIN(availableCanvasWidth / viewportWidth, availableCanvasHeight / (viewportHeight + statusHeight)));
    const CGFloat sourceWidth = floor(viewportWidth * canvasScale);
    const CGFloat sourceHeight = floor(viewportHeight * canvasScale) + statusHeight;
    const CGFloat sourceX = leftWidth + horizontalGutter + floor((availableCanvasWidth - sourceWidth) / 2.0);
    const CGFloat sourceY = bottomBarHeight + verticalGutter + floor((availableCanvasHeight - sourceHeight) / 2.0);
    _designLabSourceContainerView.frame = NSMakeRect(sourceX, sourceY, sourceWidth, sourceHeight);
    _designLabSourceStatusLabel.frame = NSMakeRect(14, 7, MAX(0, sourceWidth - 28), 16);
    const NSRect renderFrame = NSMakeRect(0,
                                          statusHeight,
                                          sourceWidth,
                                          MAX(0, sourceHeight - statusHeight));
    _designLabSourceWebView.frame = renderFrame;
    _designLabSourceImageView.frame = renderFrame;
}

- (void)updateScrollableDocumentGeometryRestoringOrigin:(NSPoint)visibleOrigin {
    if (self.showsDesignLabApplicationPreview) {
        _designLabApplicationWebView.frame = _scrollView.contentView.bounds;
    } else if (self.showsDesignModelPreview) {
        [self layoutDesignLabDocumentForVisibleHeight:NSHeight(_scrollView.contentView.bounds)
                                                width:NSWidth(_scrollView.contentView.bounds)];
    } else if (self.showsImagePreview) {
        _imageView.frame = _scrollView.contentView.bounds;
    } else {
        [self configureTextViewForScrolling:_textView];
        [self configureTextViewForScrolling:_renderedTextView];
    }

    NSView *documentView = _scrollView.documentView;
    if (documentView) {
        const CGFloat maxY = MAX(0, NSHeight(documentView.frame) - NSHeight(_scrollView.contentView.bounds));
        visibleOrigin.y = MIN(MAX(0, visibleOrigin.y), maxY);
        visibleOrigin.x = 0;
        [_scrollView.contentView scrollToPoint:visibleOrigin];
    }
    [_scrollView reflectScrolledClipView:_scrollView.contentView];
}

- (void)layout {
    [super layout];
    const CGFloat inset = 18;
    const CGFloat width = NSWidth(self.bounds);
    const CGFloat contentWidth = MAX(0, width - inset * 2);
    CGFloat y = inset;

    if (self.showsDesignLabApplicationPreview) {
        _designLabApplicationWebView.hidden = NO;
        _previewTabStripView.hidden = YES;
        _titleLabel.hidden = YES;
        _pathLabel.hidden = YES;
        _canvasMetadataLabel.hidden = YES;
        _markdownModeControl.hidden = YES;
        _fullscreenButton.hidden = YES;
        _saveButton.hidden = YES;
        _designLabExportButton.hidden = YES;
        _designLabModeControl.hidden = YES;
        _designLabInspectorControl.hidden = YES;
        _designLabViewportControl.hidden = YES;
        _designLabLeftPanelControl.hidden = YES;
        _designLabImportButton.hidden = YES;
        _designLabReplaceButton.hidden = YES;
        _designLabRerenderButton.hidden = YES;
        _designLabExtractButton.hidden = YES;
        _designLabPromoteButton.hidden = YES;
        _closeButton.hidden = NO;
        const CGFloat closeButtonWidth = 112;
        const CGFloat closeButtonX = width - inset - closeButtonWidth;
        _closeButton.frame = NSMakeRect(closeButtonX, 10, closeButtonWidth, 28);
        _scrollView.frame = self.bounds;
        _scrollView.hasVerticalScroller = NO;
        [self addSubview:_scrollView positioned:NSWindowBelow relativeTo:_closeButton];
        [self addSubview:_closeButton positioned:NSWindowAbove relativeTo:_scrollView];
        [self updateScrollableDocumentGeometryRestoringOrigin:NSZeroPoint];
        return;
    }

    if (self.showsDesignModelPreview) {
        _previewTabStripView.hidden = YES;
        _titleLabel.hidden = YES;
        _pathLabel.hidden = YES;
        _canvasMetadataLabel.hidden = YES;
        _markdownModeControl.hidden = YES;
        _fullscreenButton.hidden = YES;
        _saveButton.hidden = YES;
        _designLabExportButton.hidden = NO;
        _closeButton.hidden = NO;
        _designLabModeControl.hidden = NO;
        _designLabInspectorControl.hidden = NO;
        _designLabViewportControl.hidden = NO;
        _designLabLeftPanelControl.hidden = NO;
        _designLabImportButton.hidden = NO;
        _designLabReplaceButton.hidden = NO;
        _designLabRerenderButton.hidden = NO;
        _designLabExtractButton.hidden = NO;
        _designLabPromoteButton.hidden = NO;
        const CGFloat closeButtonWidth = 112;
        const CGFloat closeButtonX = width - inset - closeButtonWidth;
        const CGFloat rightPanelX = width - 330;
        _closeButton.frame = NSMakeRect(closeButtonX, 7, closeButtonWidth, 34);
        _designLabExportButton.frame = NSMakeRect(closeButtonX - 132, 7, 122, 34);
        _designLabModeControl.frame = NSMakeRect(floor((width - 378) / 2.0), 6, 378, 36);
        _designLabViewportControl.frame = NSMakeRect(width - 330 - 538, 92, 260, 28);
        _designLabInspectorControl.frame = NSMakeRect(rightPanelX + 18, 92, 292, 28);
        _designLabLeftPanelControl.frame = NSMakeRect(18, 92, 276, 28);
        _designLabImportButton.frame = NSMakeRect(246, 154, 92, 28);
        _designLabReplaceButton.frame = NSMakeRect(18, 490, 154, 34);
        _designLabRerenderButton.frame = NSMakeRect(182, 490, 154, 34);
        _designLabExtractButton.frame = NSMakeRect(18, 535, 154, 34);
        _designLabPromoteButton.frame = NSMakeRect(182, 535, 154, 34);
        _scrollView.frame = self.bounds;
        _scrollView.hasVerticalScroller = NO;
        [self addSubview:_scrollView positioned:NSWindowBelow relativeTo:_designLabExportButton];
        NSArray<NSView *> *designControls = @[ _designLabModeControl, _designLabViewportControl, _designLabInspectorControl, _designLabLeftPanelControl, _designLabImportButton, _designLabReplaceButton, _designLabRerenderButton, _designLabExtractButton, _designLabPromoteButton, _designLabExportButton, _closeButton ];
        for (NSView *control in designControls) {
            [self addSubview:control positioned:NSWindowAbove relativeTo:_scrollView];
        }
        [self updateScrollableDocumentGeometryRestoringOrigin:NSZeroPoint];
        return;
    }

    _designLabApplicationWebView.hidden = YES;
    _designLabModeControl.hidden = YES;
    _designLabInspectorControl.hidden = YES;
    _designLabViewportControl.hidden = YES;
    _designLabLeftPanelControl.hidden = YES;
    _designLabImportButton.hidden = YES;
    _designLabReplaceButton.hidden = YES;
    _designLabRerenderButton.hidden = YES;
    _designLabExtractButton.hidden = YES;
    _designLabPromoteButton.hidden = YES;
    _titleLabel.hidden = NO;
    _pathLabel.hidden = NO;

    const BOOL showsPreviewTabs = (_previewTabs.count > 1);
    _previewTabStripView.hidden = !showsPreviewTabs;
    if (showsPreviewTabs) {
        _previewTabStripView.frame = NSMakeRect(inset, y - 2, contentWidth, 24);
        CGFloat tabX = 0;
        const CGFloat tabGap = 6;
        const CGFloat overflowWidth = 54;
        const CGFloat availableWidth = MAX(0, contentWidth - 4);
        NSArray<NSNumber *> *visibleIndices = [self visiblePreviewTabIndices];
        const NSUInteger hiddenCount = [self hiddenPreviewTabIndices].count;
        const BOOL showsOverflow = (hiddenCount > 0);
        const CGFloat reservedOverflowWidth = showsOverflow ? overflowWidth + tabGap : 0;
        const CGFloat tabAvailableWidth = MAX(0, availableWidth - reservedOverflowWidth);
        const CGFloat tabWidth = MIN(142, MAX(72, floor((tabAvailableWidth - tabGap * MAX(0, (NSInteger)visibleIndices.count - 1)) / MAX(1, (NSInteger)visibleIndices.count))));
        for (NSNumber *boxedIndex in visibleIndices) {
            NSInteger index = boxedIndex.integerValue;
            if (index < 0 || index >= (NSInteger)_previewTabButtons.count) {
                continue;
            }
            NSButton *button = _previewTabButtons[(NSUInteger)index];
            button.hidden = NO;
            button.frame = NSMakeRect(tabX, 0, tabWidth, 22);
            tabX += tabWidth + tabGap;
        }
        _previewTabOverflowButton.hidden = !showsOverflow;
        if (showsOverflow) {
            _previewTabOverflowButton.frame = NSMakeRect(tabX, 0, overflowWidth, 22);
        }
        y += 30;
    }

    const CGFloat closeButtonWidth = self.showsDesignModelPreview ? 112 : 28;
    const CGFloat closeButtonX = width - inset - closeButtonWidth;
    _closeButton.frame = NSMakeRect(closeButtonX, y - 2, closeButtonWidth, 24);
    _fullscreenButton.hidden = self.showsDesignModelPreview;
    _fullscreenButton.frame = NSMakeRect(closeButtonX - 34, y - 2, 28, 24);
    _saveButton.hidden = self.showsDesignModelPreview;
    _saveButton.frame = NSMakeRect(closeButtonX - 94, y - 2, 54, 24);
    _designLabExportButton.hidden = !self.showsDesignModelPreview;
    _designLabExportButton.frame = NSMakeRect(closeButtonX - 124, y - 2, 116, 24);
    _markdownModeControl.frame = NSMakeRect(closeButtonX - 216, y - 2, 72, 24);
    const CGFloat titleReservedWidth = _markdownPreviewAvailable ? 216 : (self.showsImagePreview ? 74 : (self.showsDesignModelPreview ? 248 : 134));
    _titleLabel.frame = NSMakeRect(inset, y, MAX(0, contentWidth - titleReservedWidth), 20);
    y += 22;
    _pathLabel.frame = NSMakeRect(inset, y, contentWidth, 16);
    y += 18;
    if ((self.showsCanvasArtifactPreview || self.showsDesignModelPreview) && self.canvasMetadataSummary.length > 0) {
        _canvasMetadataLabel.hidden = NO;
        _canvasMetadataLabel.frame = NSMakeRect(inset, y, contentWidth, 16);
        y += 22;
    } else {
        _canvasMetadataLabel.hidden = YES;
    }
    y += 12;
    _scrollView.frame = NSMakeRect(inset,
                                   y,
                                   contentWidth,
                                   MAX(0, NSHeight(self.bounds) - y - inset));
    _scrollView.hasVerticalScroller = !self.showsDesignModelPreview;
    [self updateScrollableDocumentGeometryRestoringOrigin:self.showsDesignModelPreview ? NSZeroPoint : _scrollView.contentView.bounds.origin];
    if (_shouldScrollPreviewToTopAfterLayout) {
        _shouldScrollPreviewToTopAfterLayout = NO;
        [self scrollCurrentPreviewDocumentToTop];
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
    [iTermWorkspaceChromePreviewBackgroundColorForView(self) setFill];
    NSRectFill(dirtyRect);
    if (self.showsDesignModelPreview || self.showsDesignLabApplicationPreview) {
        return;
    }
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1)
                                 alpha:(lightTheme ? 0.115 : 0.12)] setStroke];
    NSBezierPath *border = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5)
                                                           xRadius:10
                                                           yRadius:10];
    border.lineWidth = 1;
    [border stroke];
}

@end

@implementation iTermRootTerminalView {
    BOOL _tabViewFrameReduced;
    BOOL _haveShownToolbelt;
    iTermStoplightHotbox *_stoplightHotbox;
    iTermStandardWindowButtonsView *_standardWindowButtonsView;
    NSMutableDictionary<NSNumber *, NSButton *> *_standardButtons;
    NSString *_windowTitle;
    NSNumber *_windowNumber;
    NSTextField *_windowNumberLabel;
    iTermFakeWindowTitleLabel *_windowTitleLabel;
    iTermTabBarBacking *_tabBarBacking NS_AVAILABLE_MAC(10_14);
    iTermGenericStatusBarContainer *_statusBarContainer;
    NSDictionary *_desiredToolbeltProportions;
    iTermWindowSizeView *_windowSizeView NS_AVAILABLE_MAC(10_14);

    iTermLayerBackedSolidColorView *_titleBackgroundView NS_AVAILABLE_MAC(10_14);
    NSVisualEffectView *_titleBackgroundVEV NS_AVAILABLE_MAC(10_14);
    // Overlay-titlebar mode (rail owns navigation): floating hover chrome that
    // replaces the reserved band above. Hosts the stoplights/title/number/proxy.
    iTermTitlebarOverlayView *_titlebarOverlayView;

    iTermWindowBorderView *_windowBorderView NS_AVAILABLE_MAC(10_14);
    BOOL _cornerRadiusDetectionFailed NS_AVAILABLE_MAC(10_14);

    iTermImageView *_backgroundImage NS_AVAILABLE_MAC(10_14);
    NSView *_workaroundView;  // 10.14 only. See issue 8701.
    iTermLayerBackedSolidColorView *_notchMask NS_AVAILABLE_MAC(12_0);
    iTermCompactProxyIconView *_compactProxyIconView;

    // Option A: the Workspace Sidecar lives in its own borderless child window
    // so it never shares the terminal's compositing tree. This makes the
    // blank-terminal class of bug structurally impossible.
    NSWindow *_workspaceSidecarWindow;
    BOOL _workspaceRailResizing;
    CGFloat _workspaceRailResizeDragStartX;
    CGFloat _workspaceRailResizeDragStartWidth;
    NSWindow *_workspaceMarkdownPreviewWindow;
    BOOL _workspaceMarkdownPreviewVisible;
    BOOL _workspaceMarkdownPreviewFullscreen;
    BOOL _workspaceMarkdownPreviewHasManualScreenOrigin;
    BOOL _workspaceMarkdownPreviewApplyingProgrammaticFrame;
    BOOL _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen;
    BOOL _workspaceDesignLabBackFaceActive;
    BOOL _workspaceSidecarShouldRestoreModeAfterDesignLab;
    NSInteger _workspaceSidecarLastNonDesignModeIndex;
    NSPoint _workspaceMarkdownPreviewManualScreenOrigin;
    NSRect _workspaceMarkdownPreviewNormalScreenFrameBeforeFullscreen;
}

- (NSColor *)workspaceFloatingSidecarToggleGlyphColor {
    const BOOL lightMainView = iTermWorkspaceMainViewUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightMainView ? 0.10 : 1)
                                       alpha:(lightMainView ? 0.78 : 0.88)];
}

- (NSImage *)workspaceFloatingSidecarToggleImageWithDescription:(NSString *)description {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(12, 12)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    NSColor *ink = [self workspaceFloatingSidecarToggleGlyphColor];
    NSRect outlineRect = NSMakeRect(2.25, 2.0, 7.5, 8.0);
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect
                                                            xRadius:1.6
                                                            yRadius:1.6];
    outline.lineWidth = 1.0;
    [ink setStroke];
    [outline stroke];

    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(7.0, 2.9)];
    [divider lineToPoint:NSMakePoint(7.0, 9.1)];
    divider.lineWidth = 0.9;
    [divider stroke];

    [image unlockFocus];
    return image;
}

- (void)updateWorkspaceSidecarToggleButtonIcon {
    NSString *description = self.shouldShowWorkspaceSidecar ? @"Hide Workspace Sidecar" : @"Show Workspace Sidecar";
    self.workspaceSidecarToggleButton.toolTip = description;
    self.workspaceSidecarToggleButton.image = [self workspaceFloatingSidecarToggleImageWithDescription:description];
    self.workspaceSidecarToggleButton.imagePosition = NSImageOnly;
    self.workspaceSidecarToggleButton.title = @"";
    [self.workspaceSidecarToggleButton setNeedsDisplay:YES];
}

// Dedicated (not shared with workspaceSidecarToggleButton) so redesigning the
// sidebar's own icon never silently changes the unrelated Sidecar toggle's
// icon. Filled left segment + rounded-rect outline + divider — the same mark
// family as the web sidebar.ts GLYPHS.sidebar SVG, so the icon reads
// identically whether the rail is expanded (web glyph) or collapsed (this
// floating button).
- (NSImage *)workspaceRailRevealButtonImageWithDescription:(NSString *)description {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(12, 12)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    NSColor *ink = [self workspaceFloatingSidecarToggleGlyphColor];
    NSRect outlineRect = NSMakeRect(2.25, 2.0, 7.5, 8.0);
    const CGFloat radius = 1.6;
    const CGFloat dividerX = 7.0;

    NSBezierPath *leftFill = [NSBezierPath bezierPath];
    [leftFill moveToPoint:NSMakePoint(dividerX, NSMaxY(outlineRect))];
    [leftFill lineToPoint:NSMakePoint(NSMinX(outlineRect) + radius, NSMaxY(outlineRect))];
    [leftFill appendBezierPathWithArcWithCenter:NSMakePoint(NSMinX(outlineRect) + radius, NSMaxY(outlineRect) - radius)
                                          radius:radius
                                      startAngle:90
                                        endAngle:180
                                       clockwise:NO];
    [leftFill lineToPoint:NSMakePoint(NSMinX(outlineRect), NSMinY(outlineRect) + radius)];
    [leftFill appendBezierPathWithArcWithCenter:NSMakePoint(NSMinX(outlineRect) + radius, NSMinY(outlineRect) + radius)
                                          radius:radius
                                      startAngle:180
                                        endAngle:270
                                       clockwise:NO];
    [leftFill lineToPoint:NSMakePoint(dividerX, NSMinY(outlineRect))];
    [leftFill closePath];
    [ink setFill];
    [leftFill fill];

    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect xRadius:radius yRadius:radius];
    outline.lineWidth = 1.0;
    [ink setStroke];
    [outline stroke];

    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(dividerX, 2.9)];
    [divider lineToPoint:NSMakePoint(dividerX, 9.1)];
    divider.lineWidth = 0.9;
    [divider stroke];

    [image unlockFocus];
    return image;
}

- (void)updateWorkspaceRailRevealButtonIcon {
    NSButton *button = self.workspaceRailRevealButton;
    if (!button) {
        return;
    }
    NSString *description = @"Show Workspace Sidebar";
    button.toolTip = description;
    button.image = [self workspaceRailRevealButtonImageWithDescription:description];
    button.imagePosition = NSImageOnly;
    button.title = @"";
    [button setNeedsDisplay:YES];
}

- (instancetype)initWithFrame:(NSRect)frameRect
                        color:(NSColor *)color
               tabBarDelegate:(id<iTermTabBarControlViewDelegate,PSMTabBarControlDelegate>)tabBarDelegate
                     delegate:(id<iTermRootTerminalViewDelegate, iTermToolbeltViewDelegate>)delegate {
    self = [super initWithFrame:frameRect color:color];
    if (self) {
        _delegate = delegate;
        const CGFloat storedWorkspaceRailWidth = [NSUserDefaults.standardUserDefaults doubleForKey:iTermWorkspaceRailWidthPreferenceKey];
        _workspaceRailPreferredWidth = storedWorkspaceRailWidth > 0 ? storedWorkspaceRailWidth : kWorkspaceRailDefaultWidth;
        _workspaceSidecarPreferredWidth = kWorkspaceSidecarDefaultWidth;
        _workspaceSidecarRestoreWidth = kWorkspaceSidecarDefaultWidth;
        _workspaceSidecarLastNonDesignModeIndex = 1;

        self.autoresizesSubviews = YES;
        [self updateWorkspaceMainViewTheme];
        _leftTabBarPreferredWidth = round([iTermPreferences doubleForKey:kPreferenceKeyLeftTabBarWidth]);
        [self setLeftTabBarWidthFromPreferredWidth];

        _backgroundImage = [[iTermImageView alloc] init];
        _backgroundImage.frame = self.bounds;
        _backgroundImage.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _backgroundImage.hidden = YES;
        [self addSubview:_backgroundImage];

        // Create the tab view.
        self.tabView = [[PTYTabView alloc] initWithFrame:self.bounds];
        self.tabView.drawsBackground = NO;
        _tabView.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);
        _tabView.autoresizesSubviews = YES;
        _tabView.allowsTruncatedLabels = NO;
        _tabView.controlSize = NSControlSizeSmall;
        _tabView.tabViewType = NSNoTabsNoBorder;
        _tabView.swipeHandler = delegate;
        [self addSubview:_tabView];

        self.workspaceRailView = [[iTermWorkspaceRailView alloc] initWithFrame:NSMakeRect(0, 0, [self workspaceRailWidth], NSHeight(self.bounds))];
        _workspaceRailView.autoresizingMask = NSViewHeightSizable | NSViewMaxXMargin;
        _workspaceRailView.hidden = YES;
        [self addSubview:_workspaceRailView];

        self.workspaceSidecarView = [[iTermWorkspaceSidecarView alloc] initWithFrame:NSMakeRect(0, 0, kWorkspaceSidecarDefaultWidth, NSHeight(self.bounds))];
        _workspaceSidecarView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _workspaceSidecarView.delegate = self;

        self.workspaceMarkdownPreviewView = [[iTermWorkspaceMarkdownPreviewView alloc] initWithFrame:NSZeroRect];
        _workspaceMarkdownPreviewView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _workspaceMarkdownPreviewView.delegate = self;
        // The Workspace Sidecar is hosted by a borderless child window (Option A),
        // not by this content view, so it never enters the terminal's render tree.
        // It is attached lazily on first show in -layoutWorkspaceSidecar.

        self.workspaceSidecarToggleButton = [[iTermWorkspaceFloatingSidecarToggleButton alloc] initWithFrame:NSZeroRect];
        _workspaceSidecarToggleButton.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        _workspaceSidecarToggleButton.refusesFirstResponder = YES;
        _workspaceSidecarToggleButton.target = self;
        _workspaceSidecarToggleButton.action = @selector(workspaceSidecarToggleButtonDidClick:);
        [self updateWorkspaceSidecarToggleButtonIcon];
        [self addSubview:_workspaceSidecarToggleButton];

        // Reveal glyph for the collapsed left rail. target=nil routes the action
        // up the responder chain to PseudoTerminal's -toggleWorkspaceRailVisibility:,
        // identical to the "Show Workspace Sidebar" (⌘B) menu item. Uses the
        // same floating-chip button class as the sidecar toggle so it never
        // visually merges with the terminal content it floats above.
        self.workspaceRailRevealButton = [[iTermWorkspaceFloatingSidecarToggleButton alloc] initWithFrame:NSZeroRect];
        _workspaceRailRevealButton.bordered = NO;
        _workspaceRailRevealButton.refusesFirstResponder = YES;
        _workspaceRailRevealButton.imagePosition = NSImageOnly;
        _workspaceRailRevealButton.title = @"";
        _workspaceRailRevealButton.target = nil;
        _workspaceRailRevealButton.action = @selector(toggleWorkspaceRailVisibility:);
        _workspaceRailRevealButton.hidden = YES;
        [self updateWorkspaceRailRevealButtonIcon];
        [self addSubview:_workspaceRailRevealButton];

        // Create the tab bar.
        NSRect tabBarFrame = self.bounds;
        tabBarFrame.size.height = _tabBarControl.height;
        _tabBarBacking = [[iTermTabBarBacking alloc] init];
        _tabBarBacking.hidesWhenTabBarHidden = [delegate rootTerminalViewShouldHideTabBarBackingWhenTabBarIsHidden];
        _tabBarBacking.autoresizesSubviews = YES;

        self.tabBarControl = [[iTermTabBarControlView alloc] initWithFrame:tabBarFrame];
        self.tabBarControl.height = [delegate rootTerminalViewHeightOfTabBar:self];

        _tabBarControl.itermTabBarDelegate = self;

        NSRect stoplightFrame = NSMakeRect(0,
                                           0,
                                           iTermStoplightHotboxWidth,
                                           iTermStoplightHotboxHeight);
        _stoplightHotbox = [[iTermStoplightHotbox alloc] initWithFrame:stoplightFrame];
        [self addSubview:_stoplightHotbox];
        _stoplightHotbox.hidden = YES;
        _stoplightHotbox.delegate = self;
        
        NSUInteger theModifier =
            [iTermPreferences maskForModifierTag:[iTermPreferences intForKey:kPreferenceKeySwitchTabModifier]];
        if (theModifier == NSUIntegerMax) {
            theModifier = 0;
        }
        [_tabBarControl setModifier:theModifier];
        _tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
        switch ([iTermPreferences intForKey:kPreferenceKeyTabPosition]) {
            case PSMTab_BottomTab:
                _tabBarControl.orientation = PSMTabBarHorizontalOrientation;
                [self setTabBarControlAutoresizingMask:(NSViewWidthSizable | NSViewMinYMargin)];
                break;

            case PSMTab_TopTab:
                _tabBarControl.orientation = PSMTabBarHorizontalOrientation;
                [self setTabBarControlAutoresizingMask:(NSViewWidthSizable | NSViewMaxYMargin)];
                break;

            case PSMTab_LeftTab:
                _tabBarControl.orientation = PSMTabBarVerticalOrientation;
                [self setTabBarControlAutoresizingMask:(NSViewHeightSizable | NSViewMaxXMargin)];
                break;

            case PSMTab_RightTab:
                _tabBarControl.orientation = PSMTabBarVerticalOrientation;
                [self setTabBarControlAutoresizingMask:(NSViewHeightSizable | NSViewMinXMargin)];
                break;
        }
        [self addSubview:_tabBarBacking];
        [_tabBarBacking addSubview:_tabBarControl];
        _tabBarControl.tabView = _tabView;
        [_tabView setDelegate:_tabBarControl];
        _tabBarControl.delegate = tabBarDelegate;
        _tabBarControl.hideForSingleTab = NO;

        // Create the toolbelt with its current default size.
        _toolbeltWidth = [iTermPreferences floatForKey:kPreferenceKeyDefaultToolbeltWidth];

        self.toolbelt = [[iTermToolbeltView alloc] initWithFrame:[self toolbeltFrameInWindow:nil]
                                                        delegate:(id)_delegate];
        // Wait until whoever is creating the window sets it to its proper size before laying out the toolbelt.
        // The hope is that the window controller will call updateToolbeltProportionsIfNeeded during this spin
        // of the runloop, but if not we'll get it next time 'round.
        [self setToolbeltProportions:[iTermToolbeltView savedProportions]];
        _toolbelt.autoresizingMask = (NSViewMinXMargin | NSViewHeightSizable);
        [self addSubview:_toolbelt];
        [self updateToolbeltForWindow:nil];

        _windowNumberLabel = [NSTextField newLabelStyledTextField];
        if (@available(macOS 10.16, *)) {
            _windowNumberLabel.font = [NSFont titleBarFontOfSize:[NSFont systemFontSize]];
        }
        _windowNumberLabel.alphaValue = 0.75;
        _windowNumberLabel.hidden = YES;
        _windowNumberLabel.autoresizingMask = (NSViewMaxXMargin | NSViewMinYMargin);
        [self addSubview:_windowNumberLabel];

        _windowTitleLabel = [iTermFakeWindowTitleLabel newLabelStyledTextField];
        if (@available(macOS 10.16, *)) {
            _windowTitleLabel.font = [NSFont titleBarFontOfSize:[NSFont systemFontSize]];
        }
        _windowTitleLabel.alphaValue = 1;
        _windowTitleLabel.alignment = NSTextAlignmentCenter;
        _windowTitleLabel.hidden = YES;
        _windowTitleLabel.autoresizingMask = (NSViewMinYMargin | NSViewWidthSizable);
        [self addSubview:_windowTitleLabel];
        
        _windowBorderView = [[iTermWindowBorderView alloc] initWithFrame:self.bounds];
        _windowBorderView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _windowBorderView.cornerRadius =
            [iTermAdvancedSettingsModel squareWindowCorners] ? 0 : iTermWindowBorderRadius;
        [self addSubview:_windowBorderView];

        if (@available(macOS 10.15, *)) {} else {
            // 10.14 only
            _workaroundView = [[SolidColorView alloc] initWithFrame:NSMakeRect(0, 0, 1, 1) color:[NSColor clearColor]];
            [self addSubview:_workaroundView];
        }
        if (@available(macOS 12.0, *)) {
            _notchMask = [[iTermLayerBackedSolidColorView alloc] initWithFrame:NSMakeRect(0, 0, 0, 0) color:[NSColor blackColor]];
            _notchMask.hidden = YES;
            [self addSubview:_notchMask];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(advancedSettingsDidChange:)
                                                     name:iTermAdvancedSettingsDidChange
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(workspaceMainViewThemeDidChange:)
                                                     name:iTermWorkspaceChromeThemeDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _tabBarControl.itermTabBarDelegate = nil;
    _verticalTabBarDragHandle.delegate = nil;
    if (_workspaceSidecarWindow) {
        [_workspaceSidecarWindow.parentWindow removeChildWindow:_workspaceSidecarWindow];
        [_workspaceSidecarWindow orderOut:nil];
    }
    if (_workspaceMarkdownPreviewWindow) {
        [NSNotificationCenter.defaultCenter removeObserver:self
                                                        name:NSWindowDidMoveNotification
                                                      object:_workspaceMarkdownPreviewWindow];
        [_workspaceMarkdownPreviewWindow.parentWindow removeChildWindow:_workspaceMarkdownPreviewWindow];
        [_workspaceMarkdownPreviewWindow orderOut:nil];
    }
}

- (void)advancedSettingsDidChange:(NSNotification *)notification NS_AVAILABLE_MAC(10_14) {
    [self updateBorderViews];
}

- (void)setDelegate:(id<iTermRootTerminalViewDelegate>)delegate {
    _delegate = delegate;
    _tabView.swipeHandler = delegate;
}

- (void)invalidateAutomaticTabBarBackingHiding {
    _tabBarBacking.hidesWhenTabBarHidden = [self.delegate rootTerminalViewShouldHideTabBarBackingWhenTabBarIsHidden];
    if (_tabBarControl.isHidden) {
        _tabBarBacking.hidden = _tabBarBacking.hidesWhenTabBarHidden;
    }
}

- (NSView *)hitTest:(NSPoint)point {
    NSView *view = [super hitTest:point];
    if ([self pointIsInWorkspaceRailResizeHandle:point]) {
        return self;
    }
    if ([self shouldUseOverlayTitlebar]) {
        // The overlay hosts the labels and does its own hit routing.
        return view;
    }
    if (!_tabBarControlOnLoan && !_windowNumberLabel.hidden && view == _windowNumberLabel && !_tabBarControl.isHidden) {
        return _tabBarControl;
    } else if (!_windowTitleLabel.hidden && view == _windowTitleLabel) {
        return self;
    } else {
        return view;
    }
}

- (void)resetCursorRects {
    [super resetCursorRects];
    NSRect resizeHandleFrame = [self workspaceRailResizeHandleFrame];
    if (!CGRectIsEmpty(resizeHandleFrame)) {
        [self addCursorRect:resizeHandleFrame cursor:[NSCursor resizeLeftRightCursor]];
    }
}

- (void)mouseDown:(NSEvent *)event {
    const NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if ([self pointIsInWorkspaceRailResizeHandle:point]) {
        _workspaceRailResizing = YES;
        _workspaceRailResizeDragStartX = event.locationInWindow.x;
        _workspaceRailResizeDragStartWidth = [self workspaceRailWidth];
        [[NSCursor resizeLeftRightCursor] push];
        return;
    }
    [super mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (_workspaceRailResizing) {
        const CGFloat deltaX = event.locationInWindow.x - _workspaceRailResizeDragStartX;
        self.workspaceRailPreferredWidth = [self constrainedWorkspaceRailWidthForPreferredWidth:(_workspaceRailResizeDragStartWidth + deltaX)];
        [self layoutSubviews];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    [super mouseDragged:event];
}

- (void)mouseUp:(NSEvent *)event {
    if (_workspaceRailResizing) {
        _workspaceRailResizing = NO;
        [self persistWorkspaceRailPreferredWidth];
        [NSCursor pop];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    // In overlay mode the title label is un-hidden inside the overlay, so its
    // hidden bit no longer means "no titlebar strip"; the overlay owns
    // double-click-to-zoom there.
    if (![self shouldUseOverlayTitlebar] && !_windowTitleLabel.hidden && event.clickCount == 2) {
        const NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
        const CGFloat titleBarHeight = _tabBarControl.height;
        NSRect rect = NSMakeRect(0, self.bounds.size.height - titleBarHeight, self.bounds.size.width, titleBarHeight);
        if (NSPointInRect(point, rect)) {
            [self.window it_titleBarDoubleClick];
        }
    }
    [super mouseUp:event];
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
    if (_windowTitleLabel.hidden || [self shouldUseOverlayTitlebar]) {
        return nil;
    }
    return [_tabBarControl menuForEvent:event];
}

- (BOOL)mouseDownCanMoveWindow {
    return YES;
}

- (CGFloat)leftInsetForWindowButtons {
    if (@available(macOS 26, *)) {
        const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
        switch (preferredStyle) {
            case TAB_STYLE_MINIMAL:
                return 2.5;
            case TAB_STYLE_COMPACT:
                return 6 + 3;
            case TAB_STYLE_DARK:
            case TAB_STYLE_LIGHT:
            case TAB_STYLE_AUTOMATIC:
            case TAB_STYLE_DARK_HIGH_CONTRAST:
            case TAB_STYLE_LIGHT_HIGH_CONTRAST:
                break;
        }
    }
    return 6;
}

- (CGFloat)widthForStandardButtonsView {
    if (@available(macOS 26, *)) {
        const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
        switch (preferredStyle) {
            case TAB_STYLE_COMPACT:
                return iTermStandardButtonsViewWidth + 3;
            case TAB_STYLE_MINIMAL:
            case TAB_STYLE_DARK:
            case TAB_STYLE_LIGHT:
            case TAB_STYLE_AUTOMATIC:
            case TAB_STYLE_DARK_HIGH_CONTRAST:
            case TAB_STYLE_LIGHT_HIGH_CONTRAST:
                break;
        }
    }
    return iTermStandardButtonsViewWidth;
}

- (CGFloat)strideForWindowButtons {
    if (@available(macOS 26, *)) {
        const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
        switch (preferredStyle) {
            case TAB_STYLE_MINIMAL:
                return 23;
            case TAB_STYLE_COMPACT:
            case TAB_STYLE_DARK:
            case TAB_STYLE_LIGHT:
            case TAB_STYLE_AUTOMATIC:
            case TAB_STYLE_DARK_HIGH_CONTRAST:
            case TAB_STYLE_LIGHT_HIGH_CONTRAST:
                break;
        }
    }
    return 20;
}

- (NSEdgeInsets)insetsForStoplightHotbox {
    if (![self.delegate enableStoplightHotbox]) {
        NSEdgeInsets insets = NSEdgeInsetsZero;
        const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
        insets.bottom = -[self.delegate rootTerminalViewStoplightButtonsOffset:self];
        switch (preferredStyle) {
            case TAB_STYLE_MINIMAL:
                if (@available(macOS 26, *)) {
                    // Use fixed value on macOS 26 regardless of tab bar height.
                    // This matches the default tab bar height of 38: (38-25)/2 = 6.5
                    insets.left = insets.right = 6.5;
                } else {
                    insets.left = insets.right = MAX(0, -insets.bottom);
                }
                break;
            case TAB_STYLE_COMPACT:
                if (@available(macOS 26, *)) {
                    insets.left = insets.right = 3;
                } else {
                    insets.left = insets.right = 0;
                }
                break;
            case TAB_STYLE_DARK:
            case TAB_STYLE_LIGHT:
            case TAB_STYLE_AUTOMATIC:
            case TAB_STYLE_DARK_HIGH_CONTRAST:
            case TAB_STYLE_LIGHT_HIGH_CONTRAST:
                insets.left = insets.right = 0;
                break;
        }

        insets.left = [self retinaRound:insets.left];
        insets.top = [self retinaRound:insets.top];
        insets.bottom = [self retinaRound:insets.bottom];
        insets.right = [self retinaRound:insets.right];

        return insets;
    }

    const CGFloat hotboxSideInset = (iTermStoplightHotboxWidth - [self widthForStandardButtonsView]) / 2.0;
    const CGFloat hotboxVerticalInset = (iTermStoplightHotboxHeight - iTermStandardButtonsViewHeight) / 2.0;
    return NSEdgeInsetsMake(hotboxVerticalInset, hotboxSideInset, hotboxVerticalInset, hotboxSideInset);
}

- (NSRect)frameForStandardWindowButtons {
    const NSEdgeInsets insets = [self insetsForStoplightHotbox];
    CGFloat height;
    if ([self.delegate enableStoplightHotbox]) {
        height = iTermStoplightHotboxHeight;
    } else {
        height = iTermStandardButtonsViewHeight;
    }
    NSRect frame = NSMakeRect(insets.left,
                              self.frame.size.height - height + insets.bottom + 1,
                              [self widthForStandardButtonsView],
                              iTermStandardButtonsViewHeight);
    return [self retinaRoundRect:frame];
}

- (NSRect)frameForWindowNumberLabel {
    if (_tabBarControlOnLoan) {
        return NSZeroRect;
    }
    [_windowNumberLabel sizeToFit];
    const NSRect standardButtonsFrame = [self frameForStandardWindowButtons];
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const CGFloat tabBarHeight = (tabPosition == PSMTab_LeftTab || tabPosition == PSMTab_RightTab) ? 26.0 : _tabBarControl.height;
    const CGFloat windowNumberHeight = _windowNumberLabel.frame.size.height;
    const CGFloat baselineOffset = -_windowNumberLabel.font.descender;
    const CGFloat capHeight = _windowNumberLabel.font.capHeight;
    const CGFloat myHeight = self.frame.size.height;
    iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    CGFloat shift = (preferredStyle == TAB_STYLE_MINIMAL) ? 0 : 1;
    if (@available(macOS 26, *)) {
        if (preferredStyle == TAB_STYLE_MINIMAL) {
            shift = 1;  // Move down by 3 points on macOS 26 for minimal theme
        }
    }
    NSRect rect = NSMakeRect(NSMaxX(standardButtonsFrame) + [self compactProxyIconWidthIncludingMargin] + iTermRootTerminalViewWindowNumberLabelMargin,
                             myHeight - tabBarHeight + (tabBarHeight - capHeight) / 2.0 - baselineOffset - shift,
                             iTermRootTerminalViewWindowNumberLabelWidth,
                             windowNumberHeight);
    return [self retinaRoundRect:rect];
}

- (NSRect)frameForWindowTitleLabel {
    return [self frameForWindowTitleLabel:_windowTitleLabel
                              hasSubtitle:_windowTitleLabel.subtitle.length > 0
                           getLeftAligned:nil];
}

- (NSRect)frameForWindowTitleLabel:(NSTextField *)textField
                       hasSubtitle:(BOOL)hasSubtitle
                    getLeftAligned:(BOOL *)leftAlignedPtr {
    if (_tabBarControlOnLoan) {
        return NSZeroRect;
    }
    const CGFloat tabBarHeight = _tabBarControl.height;
    const CGFloat baselineOffset = -textField.font.descender;
    const CGFloat capHeight = textField.font.capHeight;
    const CGFloat myHeight = self.frame.size.height;
    const NSEdgeInsets insets = [self.delegate tabBarInsets];

    // Prefer to center it, using the same inset on both sides. There's no need
    // to have an inset on the right otherwise so if the title doesn't fit then
    // left-align it and make it as wide as the available space.
    // This mirrors what NSWindow's title does.
    const CGFloat mostGenerousInset = MAX(MAX(insets.left, insets.right), iTermRootTerminalViewWindowNumberLabelMargin);
    const CGFloat containerWidth = NSWidth(self.frame) - ([self shouldShowToolbelt] ? NSWidth(_toolbelt.frame) : 0);
    const NSSize fittingSize = textField.fittingSize;
    const CGFloat desiredWidth = fittingSize.width;
    CGFloat leftInset = mostGenerousInset;
    CGFloat rightInset = mostGenerousInset;
    CGFloat proposedWidth = containerWidth - leftInset - rightInset;
    const CGFloat overage = desiredWidth - proposedWidth;
    if (overage > 0) {
        rightInset = MAX(4, rightInset - overage);
        if (leftAlignedPtr) {
            DLog(@"Use left alignment with text “%@” desiredWidth %@, proposedWidth %@, containerWidth %@",
                 textField.stringValue, @(desiredWidth), @(proposedWidth), @(containerWidth));
            *leftAlignedPtr = YES;
        }
    }
    if (@available(macOS 26, *)) {
        if (leftAlignedPtr && [iTermAdvancedSettingsModel leftAlignTitleBarMinimalTahoe]) {
            *leftAlignedPtr = YES;
        }
    }
    CGFloat y;
    if (hasSubtitle) {
        y = [self retinaRound:myHeight - (tabBarHeight - fittingSize.height) / 2.0 - ceil(fittingSize.height)];
    } else {
        y = [self retinaRound:myHeight - tabBarHeight + (tabBarHeight - capHeight) / 2.0 - baselineOffset];
        if (@available(macOS 26, *)) {
            y -= 1.5;
        }
    }
    NSRect rect = NSMakeRect([self retinaRound:leftInset],
                             y,
                             ceil(MAX(0, containerWidth - leftInset - rightInset)),
                             ceil(fittingSize.height));
    return [self retinaRoundRect:rect];
}

- (NSWindowButton *)windowButtonTypes {
    static NSWindowButton buttons[] = {
        NSWindowCloseButton,
        NSWindowMiniaturizeButton,
        NSWindowZoomButton
    };
    return buttons;
}

- (NSInteger)numberOfWindowButtons {
    return 3;
}

- (void)viewDidMoveToWindow {
    if (!self.window) {
        return;
    }
    [self didChangeCompactness];
    for (int i = 0; i < self.numberOfWindowButtons; i++) {
        NSButton *button = _standardButtons[@(self.windowButtonTypes[i])];
        if (self.windowButtonTypes[i] == NSWindowZoomButton) {
            button.target = _standardWindowButtonsView;
            button.action = @selector(zoomButtonEvent);
        } else {
            button.target = self.window;
        }
    }
}

- (void)didChangeCompactness {
    id<PTYWindow> ptyWindow = self.window.ptyWindow;
    const BOOL needCustomButtons = (ptyWindow.isCompact && [self.delegate rootTerminalViewShouldDrawStoplightButtons]);
    if (!needCustomButtons) {
        [_standardWindowButtonsView removeFromSuperview];
        _standardWindowButtonsView = nil;
        [_compactProxyIconView removeFromSuperview];
        _compactProxyIconView = nil;
        if ([self.delegate rootTerminalViewShouldRevealStandardWindowButtons]) {
            for (int i = 0; i < self.numberOfWindowButtons; i++) {
                [[self.window standardWindowButton:self.windowButtonTypes[i]] setHidden:NO];
            }
        }
        return;
    }
    if (_standardWindowButtonsView) {
        return;
    }

    // This is a compact window that gets special handling for the stoplights buttons.
    CGFloat x = self.leftInsetForWindowButtons;
    const CGFloat stride = self.strideForWindowButtons;
    _standardWindowButtonsView = [[iTermStandardWindowButtonsView alloc] initWithFrame:[self frameForStandardWindowButtons]];
    _standardWindowButtonsView.autoresizingMask = (NSViewMaxXMargin | NSViewMinYMargin);
    [self addSubview:_standardWindowButtonsView];

    const NSUInteger styleMask = self.window.styleMask;
    _standardButtons = [[NSMutableDictionary alloc] init];
    for (int i = 0; i < self.numberOfWindowButtons; i++) {
        NSButton *button = [NSWindow standardWindowButton:self.windowButtonTypes[i]
                                             forStyleMask:styleMask];
        NSRect frame = button.frame;
        frame.origin.x = x;
        frame.origin.y = 4;
        button.frame = frame;

        [_standardWindowButtonsView addSubview:button];
        _standardButtons[@(self.windowButtonTypes[i])] = button;
        if (self.windowButtonTypes[i] == NSWindowZoomButton) {
            // 😠
            // In issue 8401 a user reported that option-clicking the zoom button doesn't work after
            // exiting full screen.
            //
            // A disassembly of -[NSWindow _setNeedsZoom:] shows that option-clicking only works if
            // -[NSWindow _lastLeftHit] == -[NSWindow standardWindowButton:2]. So for some reason,
            // Apple intended option+zoom to only work with their own zoom button.
            //
            // Chrome ran into the same thing here:
            // https://bugs.chromium.org/p/chromium/issues/detail?id=393808
            //
            // Worth reading for the mention of _evilHackToClearlastLeftHitInWindow.
            //
            // Their analysis is different than mine. I see that _lastLeftHit is actually MY button,
            // which is not what they saw. I suspect a different etiology.
            //
            // I don't recall why I implemented zoomButtonEvent: in the first place; I suspect it
            // was a less well-informed attempt to work around this issue when I added compact
            // windows originally. Since I can't use the "real" button for this window, this seems
            // like the only reasonable fix.
            //
            // Apologies to my future self for whatever bugs this introduces.
            button.target = _standardWindowButtonsView;
            button.action = @selector(zoomButtonEvent);
        }
        x += stride;
        dispatch_async(dispatch_get_main_queue(), ^{
            [button setNeedsDisplay:YES];
        });
    }

    [self createCompactProxyIconButtonIfNeeded];
    [self layoutSubviews];
}

- (BOOL)shouldShowCompactProxyIcon {
    return [iTermPreferences boolForKey:kPreferenceKeyEnableProxyIcon];
}

- (CGFloat)compactProxyIconWidthIncludingMargin {
    if ([self shouldShowCompactProxyIcon]) {
        return iTermCompactProxyIconLeftMargin + iTermCompactProxyIconSize + iTermCompactProxyIconRightMargin;
    }
    return 0;
}

- (void)createCompactProxyIconButtonIfNeeded {
    [_compactProxyIconView removeFromSuperview];
    _compactProxyIconView = nil;

    if (![self shouldShowCompactProxyIcon]) {
        return;
    }

    const NSRect stoplightFrame = [self frameForStandardWindowButtons];
    // Stoplight buttons are 12pt tall at y=4 within the buttons view.
    const CGFloat buttonSize = 12;
    const CGFloat buttonYInView = 4;
    const CGFloat buttonCenterY = NSMinY(stoplightFrame) + buttonYInView + buttonSize / 2.0;
    const CGFloat y = buttonCenterY - iTermCompactProxyIconSize / 2.0 + 1;
    NSRect frame = NSMakeRect(NSMaxX(stoplightFrame) + iTermCompactProxyIconLeftMargin,
                              y,
                              iTermCompactProxyIconSize,
                              iTermCompactProxyIconSize);
    _compactProxyIconView = [[iTermCompactProxyIconView alloc] initWithFrame:frame];
    _compactProxyIconView.autoresizingMask = (NSViewMaxXMargin | NSViewMinYMargin);
    [self addSubview:_compactProxyIconView];
}

- (void)updateProxyIcon {
    if (!_compactProxyIconView) {
        return;
    }
    _compactProxyIconView.url = self.window.representedURL;
}

- (void)updateCompactProxyIconFrame {
    if (!_compactProxyIconView) {
        return;
    }
    const NSRect stoplightFrame = [self frameForStandardWindowButtons];
    const CGFloat buttonSize = 12;
    const CGFloat buttonYInView = 4;
    const CGFloat buttonCenterY = NSMinY(stoplightFrame) + buttonYInView + buttonSize / 2.0;
    const CGFloat y = buttonCenterY - iTermCompactProxyIconSize / 2.0 + 1;
    _compactProxyIconView.frame = NSMakeRect(NSMaxX(stoplightFrame) + iTermCompactProxyIconLeftMargin,
                                               y,
                                               iTermCompactProxyIconSize,
                                               iTermCompactProxyIconSize);
}

- (void)flagsChanged:(NSEvent *)event {
    if (_standardWindowButtonsView) {
        NSUInteger modifiers = ([NSEvent modifierFlags] & NSEventModifierFlagDeviceIndependentFlagsMask);
        BOOL optionKey = modifiers & NSEventModifierFlagOption ? YES : NO;
        
        [_standardWindowButtonsView setOptionModifier:optionKey];
    }
    [super flagsChanged:event];
}

- (BOOL)shouldDrawWindowTitleInPlaceOfTabBar {
    // Legacy reserved-band mode: a strip of tab-bar height is reserved at the
    // top and painted as fake titlebar chrome. In overlay-titlebar mode (rail
    // owns navigation) this is deliberately NO — content fills to the window
    // top and chrome floats in _titlebarOverlayView instead.
    return [_delegate rootTerminalViewShouldDrawWindowTitleInPlaceOfTabBar];
}

- (BOOL)shouldUseOverlayTitlebar {
    return [_delegate rootTerminalViewShouldUseOverlayTitlebar];
}

- (NSRect)frameForTitleBackgroundView {
    const CGFloat height = [_delegate rootTerminalViewHeightOfTabBar:self];
    return NSMakeRect(0,
                      self.frame.size.height - height,
                      self.frame.size.width,
                      height);
}

- (void)drawRect:(NSRect)dirtyRect {
}

- (NSRect)frameForLeftBorderView {
    return NSMakeRect(0, 0, 1, self.bounds.size.height);
}

- (NSRect)frameForRightBorderView {
    return NSMakeRect(self.bounds.size.width - 1, 0, 1, self.bounds.size.height);
}

- (NSRect)frameForTopBorderView {
    return NSMakeRect(0, self.bounds.size.height - 1, self.bounds.size.width, 1);
}

- (NSRect)frameForBottomBorderView {
    return NSMakeRect(0, 0, self.bounds.size.width, 1);
}

- (void)updateTitleAndBorderViews NS_AVAILABLE_MAC(10_14) {
    const BOOL wantsTitleBackgroundView = [self shouldDrawWindowTitleInPlaceOfTabBar];
    if (wantsTitleBackgroundView) {
        if (!_titleBackgroundView) {
            _titleBackgroundView = [[iTermLayerBackedSolidColorView alloc] initWithFrame:self.frameForTitleBackgroundView];
            _titleBackgroundView.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
        }
        _titleBackgroundView.color = [_delegate rootTerminalViewTabBarBackgroundColorIgnoringTabColor:NO];
        _titleBackgroundView.frame = self.frameForTitleBackgroundView;
        // Re-assert placement unconditionally (the old `superview != self` guard let
        // it keep a stale frame). Anchor it BELOW the terminal/rail/sidecar: the
        // reservation strip is empty space above the terminal, so a bottom-stacked
        // full-width band shows through only in that gap and can never paint over
        // the sidebar/sidecar (which own their columns' top edge).
        [self addSubview:_titleBackgroundView positioned:NSWindowBelow relativeTo:self.tabView];

        // Upstream Compact expects an NSVisualEffectMaterialTitlebar backing
        // because it routes through Yosemite/Tahoe-style tab chrome. In this
        // fork Compact routes through the minimal renderer, so it should share
        // the same solid terminal-native backing as Minimal instead of reviving
        // old boxed/material titlebar chrome here.
        [_titleBackgroundVEV removeFromSuperview];
    } else {
        [_titleBackgroundView removeFromSuperview];
        [_titleBackgroundVEV removeFromSuperview];
    }

    // Theme/appearance changes funnel through here; keep the floating
    // titlebar overlay's fill in sync with the same source of truth the
    // legacy band uses.
    [_titlebarOverlayView updateBackgroundColor];

    [self updateBorderViews];
    [self updateTextColors];
}

- (NSColor *)resolvedWindowBorderColor NS_AVAILABLE_MAC(10_14) {
    NSColor *focused = [NSColor colorFromHexString:[iTermAdvancedSettingsModel windowBorderColor]];
    NSColor *unfocused = [NSColor colorFromHexString:[iTermAdvancedSettingsModel windowBorderColorUnfocused]];
    NSColor *base = self.window.isKeyWindow ? (focused ?: unfocused) : (unfocused ?: focused);
    if (base == nil) {
        return [NSColor colorWithWhite:0.5 alpha:0.75];
    }
    return [base colorWithAlphaComponent:0.75];
}

// Path arc is concentric with the system mask: same center, same radius. The
// stroke straddles the mask boundary so half of it is clipped and half is
// visible (with `outset` shifting which half ends up where). Updated on cache
// miss by the early-return path in updateBorderViews.
- (CGFloat)resolvedWindowBorderCornerRadius NS_AVAILABLE_MAC(10_14) {
    if ([iTermAdvancedSettingsModel squareWindowCorners]) {
        return 0;
    }
    NSWindow *window = self.window;
    NSNumber *cached = (window == nil) ? nil : [iTermWindowCornerRadiusDetector cachedCornerRadiusFor:window];
    if (cached == nil) {
        return iTermWindowBorderRadius;
    }
    return MAX(0, cached.doubleValue);
}

- (void)updateBorderViews NS_AVAILABLE_MAC(10_14) {
    NSWindow *window = self.window;

    // Hide the border until the detector has cached a radius for this window
    // state. Otherwise on a translucent window our own stroke is the only
    // opaque content in the corner of the captured frame and the SSE fit
    // converges on it instead of the system mask. If detection has already
    // failed once for this view, fall through to the static fallback.
    if (window != nil
        && ![iTermAdvancedSettingsModel squareWindowCorners]
        && !_cornerRadiusDetectionFailed
        && [iTermWindowCornerRadiusDetector cachedCornerRadiusFor:window] == nil) {
        _windowBorderView.hidden = YES;
        __weak __typeof(self) weakSelf = self;
        [iTermWindowCornerRadiusDetector detectCornerRadiusFor:window
                                                    completion:^(CGFloat radius, BOOL success) {
            __strong __typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf == nil) { return; }
            if (!success) {
                strongSelf->_cornerRadiusDetectionFailed = YES;
            }
            [strongSelf updateBorderViews];
        }];
        return;
    }

    _windowBorderView.hidden = NO;
    _windowBorderView.borderWidth = 2;
    _windowBorderView.outset = 1;
    _windowBorderView.cornerRadius = [self resolvedWindowBorderCornerRadius];
    _windowBorderView.haveLeftEdge = self.delegate.haveLeftBorder;
    _windowBorderView.haveTopEdge = self.delegate.haveTopBorder;
    _windowBorderView.haveRightEdge = self.delegate.haveRightBorderRegardlessOfScrollBar;
    _windowBorderView.haveBottomEdge = self.delegate.haveBottomBorder;
    _windowBorderView.borderColor = [self resolvedWindowBorderColor];
}

- (void)setUseMetal:(BOOL)useMetal {
    if (useMetal == _useMetal) {
        return;
    }
    _useMetal = useMetal;
    self.tabView.drawsBackground = NO;
    if (@available(macOS 10.15, *)) { } else {
        if (useMetal) {
            self.wantsLayer = YES;
            self.layer = [[CALayer alloc] init];
        } else {
            self.wantsLayer = NO;
            self.layer = nil;
        }
    }
    [self updateTitleAndBorderViews];

    [_divisionView removeFromSuperview];
    _divisionView = nil;

    [self updateDivisionViewAndWindowNumberLabel];
}

- (void)viewDidChangeEffectiveAppearance NS_AVAILABLE_MAC(10_14) {
    // This can be called from within -[NSWindow setStyleMask:]
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.delegate rootTerminalViewDidChangeEffectiveAppearance];
    });
    [self updateWorkspaceMainViewTheme];
    [self updateBorderViews];
}

- (void)workspaceMainViewThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceMainViewTheme];
    [self setNeedsLayout:YES];
}

- (void)updateWorkspaceMainViewTheme {
    self.color = iTermWorkspaceMainViewBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(1));
    [self updateWorkspaceSidecarToggleButtonIcon];
    [self.workspaceSidecarToggleButton setNeedsDisplay:YES];
    [self updateWorkspaceRailRevealButtonIcon];
    [self.workspaceRailRevealButton setNeedsDisplay:YES];
    [self setNeedsDisplay:YES];
}

- (void)windowTitleDidChangeTo:(NSString *)title {
    _windowTitle = [title copy];

    [self setWindowTitleLabelToString:_windowTitle
                             subtitle:[self.delegate rootTerminalViewCurrentTabSubtitle]
                                 icon:[self.delegate rootTerminalViewCurrentTabIcon]];
    if (!_windowTitleLabel.hidden) {
        [self layoutWindowPaneDecorations];
    }
}

- (void)setSubtitle:(NSString *)subtitle {
    [self setWindowTitleLabelToString:_windowTitleLabel.windowTitle
                             subtitle:subtitle
                                 icon:_windowTitleLabel.windowIcon];
}

- (void)setWindowTitleLabelToString:(NSString *)title subtitle:(NSString *)subtitle icon:(NSImage *)icon {
    _windowTitleLabel.puaFontProvider = [self.delegate rootTerminalViewPUAFontProvider];
    [_windowTitleLabel setTitle:title subtitle:subtitle icon:icon alignmentProvider:
     ^NSTextAlignment(NSTextField * _Nonnull scratch) {
         BOOL leftAligned = NO;
         [self frameForWindowTitleLabel:scratch
                            hasSubtitle:subtitle.length > 0
                         getLeftAligned:&leftAligned];

         return leftAligned ? NSTextAlignmentLeft : NSTextAlignmentCenter;
    }];
}

- (void)setWindowTitleIcon:(NSImage *)icon {
    [self setWindowTitleLabelToString:_windowTitle
                             subtitle:[self.delegate rootTerminalViewCurrentTabSubtitle]
                                 icon:icon];
}

- (iTermTabBarControlView *)borrowTabBarControl {
    DLog(@"Borrow tabbar control");
    assert(!_tabBarControlOnLoan);
    iTermTabBarControlView *view = _tabBarControl;
    _tabBarControlOnLoan = YES;
    _tabBarBacking.hidden = YES;
    [_tabBarControl removeFromSuperview];
    // Fix size in case we just went from left-of to top-of since it's now going full-width.
    [self.tabBarControl setTabLocation:[iTermPreferences intForKey:kPreferenceKeyTabPosition]];
    const CGFloat desiredHeight = [self.delegate rootTerminalViewHeightOfTabBar:self];
    _tabBarControl.height = desiredHeight;
    _tabBarControl.frame = NSMakeRect(0, 0, _tabBarControl.frame.size.width, desiredHeight);
    _tabBarControl.hidden = NO;

    return view;
}

- (void)returnTabBarControlView:(iTermTabBarControlView *)tabBarControl {
    DLog(@"Return tabbar control");
    assert(_tabBarControlOnLoan);
    _tabBarControlOnLoan = NO;
    [_tabBarBacking addSubview:tabBarControl];
    _tabBarControl.frame = _tabBarBacking.bounds;
    _tabBarControl = tabBarControl;
    [self.tabBarControl updateFlashing];
    _tabBarBacking.hidden = NO;
}

- (void)windowNumberDidChangeTo:(NSNumber *)number {
    _windowNumber = number;
    BOOL deemphasized;
    _windowNumberLabel.stringValue = [iTermWindowShortcutLabelTitlebarAccessoryViewController stringForOrdinal:number.intValue deemphasized:&deemphasized];
}

- (void)setNeedsDisplay:(BOOL)needsDisplay {
    [super setNeedsDisplay:YES];
    [_statusBarContainer setNeedsDisplay:YES];
    [_tabBarBacking setNeedsDisplay:YES];
    [_tabBarControl setNeedsDisplay:YES];
}

- (void)setToolbeltProportions:(NSDictionary *)proportions {
    _desiredToolbeltProportions = [proportions copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateToolbeltProportionsIfNeeded];
    });
}

- (void)updateToolbeltProportionsIfNeeded {
    if (_desiredToolbeltProportions) {
        [self.toolbelt setProportions:_desiredToolbeltProportions];
        _desiredToolbeltProportions = nil;
    }
}

- (void)setShowsWindowSize:(BOOL)showsWindowSize {
    if (!showsWindowSize) {
        // Hide
        [_windowSizeView removeFromSuperview];
        _windowSizeView = nil;
        return;
    }

    // Show
    if (_windowSizeView) {
        return;
    }
    _windowSizeView = [[iTermWindowSizeView alloc] initWithDetail:[self.delegate rootTerminalViewWindowSizeViewDetailString]];
    [self addSubview:_windowSizeView];
    NSRect myBounds = self.bounds;
    _windowSizeView.frame = NSMakeRect(NSMidX(myBounds), NSMidY(myBounds), 0, 0);
    _windowSizeView.autoresizingMask = (NSViewMinXMargin | NSViewMaxXMargin | NSViewMinYMargin | NSViewMaxYMargin);
    [_windowSizeView setWindowSize:[self.delegate rootTerminalViewCurrentSessionSize]];
}

- (void)windowDidResize {
    [_windowSizeView setWindowSize:[self.delegate rootTerminalViewCurrentSessionSize]];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    // Structural invariant: top-pinned chrome must never lag the window frame.
    // Window resizes driven by fitWindowToTabSize: run with
    // contentView.autoresizesSubviews = NO (e.g. ⌘T), so autoresizing masks do
    // not fire. Reassert floating chrome on every frame-size change.
    if (_titlebarOverlayView && !_titlebarOverlayView.isHidden) {
        _titlebarOverlayView.frame = [self frameForTitlebarOverlay];
    }
    [self synchronizeWorkspaceRailGeometry];
    if (@available(macOS 10.14, *)) {
        [self updateTitleAndBorderViews];
    }
}

- (void)setCurrentSessionAlpha:(CGFloat)alpha {
    _tabBarBacking.visualEffectView.hidden = PSMShouldExtendTransparencyIntoMinimalTabBar() && (alpha < 1);
}

#pragma mark - Division View

- (void)updateDivisionViewAndWindowNumberLabel {
    BOOL shouldBeVisible = _delegate.divisionViewShouldBeVisible;
    if (shouldBeVisible) {
        NSRect tabViewFrame = _tabView.frame;
        NSRect divisionViewFrame = NSMakeRect(0,
                                              NSMaxY(tabViewFrame),
                                              self.bounds.size.width,
                                              kDivisionViewHeight);
        if ([_delegate rootTerminalViewSharedStatusBarViewController] &&
            [iTermPreferences boolForKey:kPreferenceKeyStatusBarPosition] == iTermStatusBarPositionTop) {
            // Have a top status bar. Move the division view to sit above it.
            divisionViewFrame.origin.y += iTermGetStatusBarHeight();
        }
        if (!_divisionView) {
            Class theClass;
            if (@available(macOS 14.0, *)) {
                // There's a bug in Sonoma (first seen in 14.0 Beta (23A5301h) which I believe is beta 4)
                // where using a non-layer-backed division view caused all the other views to disappear, including those over it.
                // I don't remember why I fell back to a non-layer-backed view for non-metal. Probably bugs in old macOS versions.
                theClass = [iTermLayerBackedSolidColorView class];
            } else {
                theClass = _useMetal ? [iTermLayerBackedSolidColorView class] : [SolidColorView class];
            }
            _divisionView = [[theClass alloc] initWithFrame:divisionViewFrame];
            _divisionView.autoresizingMask = (NSViewWidthSizable | NSViewMinYMargin);
            [self addSubview:_divisionView];
        }
        iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
        switch ([self.effectiveAppearance it_tabStyle:preferredStyle]) {
            case TAB_STYLE_AUTOMATIC:
            case TAB_STYLE_COMPACT:
            case TAB_STYLE_MINIMAL:
                assert(NO);
                
            case TAB_STYLE_LIGHT:
            case TAB_STYLE_LIGHT_HIGH_CONTRAST:
                _divisionView.color = (self.window.isKeyWindow
                                       ? [NSColor colorWithCalibratedHue:1 saturation:0 brightness:0.70 alpha:1]
                                       : [NSColor colorWithCalibratedHue:1 saturation:0 brightness:0.86 alpha:1]);
                break;

            case TAB_STYLE_DARK:
            case TAB_STYLE_DARK_HIGH_CONTRAST:
                _divisionView.color = (self.window.isKeyWindow
                                       ? [NSColor colorWithCalibratedHue:1 saturation:0 brightness:0.1 alpha:1]
                                       : [NSColor colorWithCalibratedHue:1 saturation:0 brightness:0.07 alpha:1]);
                break;
        }

        _divisionView.frame = divisionViewFrame;
    } else if (_divisionView) {
        // Remove existing division
        [_divisionView removeFromSuperview];
        _divisionView = nil;
    }
    [self updateTextColors];
    if (_windowTitleLabel.windowIcon) {
        [self setWindowTitleLabelToString:_windowTitleLabel.windowTitle
                                 subtitle:_windowTitleLabel.subtitle
                                     icon:_windowTitleLabel.windowIcon];
    }
}

- (void)updateTextColors {
    _windowNumberLabel.textColor = [self.delegate rootTerminalViewTabBarTextColorForWindowNumber];
    _windowTitleLabel.textColor = [self.delegate rootTerminalViewTabBarTextColorForTitle];
}

#pragma mark - Toolbelt

- (void)updateToolbeltForWindow:(NSWindow *)thisWindow {
    _toolbelt.frame = [self toolbeltFrameInWindow:thisWindow];
    _toolbelt.hidden = ![self shouldShowToolbelt];
    [_delegate repositionWidgets];
    [_toolbelt relayoutAllTools];
}

- (void)constrainToolbeltWidth {
    _toolbeltWidth = [self maximumToolbeltWidthForViewWidth:self.frame.size.width];
}

- (CGFloat)maximumToolbeltWidthForViewWidth:(CGFloat)viewWidth {
    CGFloat minSize = MIN(kMinimumToolbeltSizeInPoints,
                          viewWidth * kMinimumToolbeltSizeAsFractionOfWindow);
    return MAX(MIN(_toolbeltWidth,
                   viewWidth * kMaximumToolbeltSizeAsFractionOfWindow),
               minSize);
}

- (NSRect)toolbeltFrameInWindow:(NSWindow *)thisWindow {
    // Use calculator for toolbelt frame calculation
    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    return [iTermLayoutCalculator toolbeltFrameWithInputs:inputs];
}

- (void)setShouldShowToolbelt:(BOOL)shouldShowToolbelt {
    if (shouldShowToolbelt == _shouldShowToolbelt) {
        return;
    }
    if (shouldShowToolbelt && !_haveShownToolbelt) {
        _toolbeltWidth = [iTermPreferences floatForKey:kPreferenceKeyDefaultToolbeltWidth];
        _haveShownToolbelt = YES;
    }
    _shouldShowToolbelt = shouldShowToolbelt;
    if (shouldShowToolbelt) {
        _shouldShowWorkspaceSidecar = NO;
        [self detachWorkspaceSidecarWindow];
    }
    _toolbelt.hidden = !shouldShowToolbelt;
}

- (void)updateToolbeltFrameForWindow:(NSWindow *)thisWindow {
    const NSRect toolbeltFrame = [self toolbeltFrameInWindow:thisWindow];
    DLog(@"Set toolbelt frame to %@", NSStringFromRect(toolbeltFrame));
    [self constrainToolbeltWidth];
    [self.toolbelt setFrame:toolbeltFrame];
}

- (void)shutdown {
    [self detachWorkspaceSidecarWindow];
    [self detachWorkspaceMarkdownPreviewWindow];
    [_toolbelt shutdown];
    _toolbelt = nil;
    _delegate = nil;
}

- (BOOL)scrollbarShouldBeVisible {
    return ![iTermPreferences boolForKey:kPreferenceKeyHideScrollbar];
}

- (NSEdgeInsets)workspaceAdjustedTabBarInsets {
    return [self.delegate tabBarInsets];
}

- (BOOL)workspaceRailOwnsTabBarNavigation {
    // The sidebar (Pinned + Recents) is the navigation surface; the top tab
    // cards are retired. Tabs still exist — ⌘1…9 and sidebar Recents switch
    // them — but no tab-bar chrome is rendered.
    return YES;
}

- (BOOL)tabBarShouldBeVisible {
    if ([self workspaceRailOwnsTabBarNavigation]) {
        DLog(@"Tab bar should not be visible because Workspace rail owns branch navigation");
        return NO;
    }
    if (_tabBarControlOnLoan) {
        DLog(@"Tab bar should not be visible because it is on loan");
        return NO;
    }
    return [self tabBarShouldBeVisibleEvenWhenOnLoan];
}

- (BOOL)tabBarShouldBeVisibleEvenWhenOnLoan {
    if ([self workspaceRailOwnsTabBarNavigation]) {
        DLog(@"Tabbar should not be visible even when on loan because Workspace rail owns branch navigation");
        return NO;
    }
    if (self.tabBarControl.flashing) {
        DLog(@"Tabbar should be visible because it is flashing");
        return YES;
    } else {
        return [self tabBarShouldBeVisibleWithAdditionalTabs:0];
    }
}

- (BOOL)tabBarShouldBeVisibleWithAdditionalTabs:(int)numberOfAdditionalTabs {
    if ([self workspaceRailOwnsTabBarNavigation]) {
        // Same guard as tabBarShouldBeVisible / …EvenWhenOnLoan. Without it this
        // predicate answered YES at 2+ tabs and windowDecorationSize reserved a
        // phantom tab-bar-height strip that no view paints — a black band at the
        // top from the second tab onward.
        return NO;
    }
    const NSInteger tabCount = [self.tabView numberOfTabViewItems] + numberOfAdditionalTabs;
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const iTermPreferencesTabStyle tabStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    if (self.shouldShowWorkspaceSidecar && self.workspaceSidecarExpanded) {
        DLog(@"Tabbar should not be visible because expanded Workspace Sidecar owns the chrome");
        return NO;
    }
    if (tabPosition == PSMTab_TopTab && self.shouldShowWorkspaceRail && tabCount <= 1) {
        DLog(@"Tabbar should not be visible because Workspace single-tab chrome would be empty");
        return NO;
    }
    if (tabPosition == PSMTab_TopTab && self.shouldShowWorkspaceRail && tabCount > 1) {
        DLog(@"Tabbar should be visible because Workspace top tabs are stable multi-tab content chrome");
        return YES;
    }
    if (([_delegate anyFullScreen] || [_delegate enteringLionFullscreen]) &&
        ![iTermPreferences boolForKey:kPreferenceKeyShowFullscreenTabBar]) {
        DLog(@"Tabbar should not be visible because in full screen");
        return NO;
    }
    if (tabPosition == PSMTab_TopTab &&
        (tabStyle == TAB_STYLE_MINIMAL || tabStyle == TAB_STYLE_COMPACT) &&
        tabCount > 0) {
        DLog(@"Tabbar should be visible because minimal/compact top tabs are persistent content chrome");
        return YES;
    }
    if ([_delegate tabBarAlwaysVisible]) {
        DLog(@"Tabbar should be visible because it is configured to always be visible");
        return YES;
    }
    const BOOL result = tabCount > 1;
    DLog(@"returning %@", @(result));
    return result;
}

- (void)removeVerticalTabBarDragHandle {
    [self.verticalTabBarDragHandle removeFromSuperview];
    self.verticalTabBarDragHandle = nil;
}

- (void)updateWindowNumberFont {
    if ([self tabBarShouldBeVisible]) {
        if (@available(macOS 10.16, *)) {
            _windowNumberLabel.font = [NSFont titleBarFontOfSize:[NSFont smallSystemFontSize]];
        } else {
            _windowNumberLabel.font = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
        }
    } else {
        if (@available(macOS 10.16, *)) {
            _windowNumberLabel.font = [NSFont titleBarFontOfSize:[NSFont systemFontSize]];
        } else {
            _windowNumberLabel.font = [NSFont systemFontOfSize:[NSFont systemFontSize]];
        }
    }
}

- (void)layoutSubviewsWithVisibleTabBarForWindow:(NSWindow *)thisWindow inlineToolbelt:(BOOL)showToolbeltInline {
    assert(!_tabBarControlOnLoan);
    if ([self workspaceRailOwnsTabBarNavigation]) {
        DLog(@"repositionWidgets - forcing hidden tabbar because Workspace rail owns branch navigation");
        [self layoutSubviewsWithHiddenTabBarForWindow:thisWindow];
        return;
    }
    // The tabBar control is visible.
    DLog(@"repositionWidgets - tabs are visible. Adjusting window size...");
    _tabBarBacking.hidden = NO;
    self.tabBarControl.hidden = NO;
    [self.tabBarControl setTabLocation:[iTermPreferences intForKey:kPreferenceKeyTabPosition]];

    switch ([iTermPreferences intForKey:kPreferenceKeyTabPosition]) {
        case PSMTab_TopTab: {
            // Place tabs at the top.
            // Add 1px border
            [self layoutSubviewsTopTabBarVisible:YES forWindow:thisWindow];
            break;
        }

        case PSMTab_BottomTab: {
            [self layoutSubviewsWithVisibleBottomTabBarForWindow:thisWindow];
            break;
        }

        case PSMTab_LeftTab: {
            [self layoutSubviewsWithVisibleLeftTabBarAndInlineToolbelt:showToolbeltInline forWindow:thisWindow];
            break;
        }

        case PSMTab_RightTab: {
            [self layoutSubviewsWithVisibleRightTabBarAndInlineToolbelt:showToolbeltInline forWindow:thisWindow];
            break;
        }
    }
}

- (BOOL)shouldLeaveEmptyAreaAtTop {
    if (!_tabBarControlOnLoan) {
        DLog(@"NO: Tabbar control not on loan");
        return NO;
    }
    if (![self tabBarShouldBeVisibleWithAdditionalTabs:0]) {
        DLog(@"NO: tabbar should not be visible");
        return NO;
    }
    if (![self.delegate rootTerminalViewShouldLeaveEmptyAreaAtTop]) {
        DLog(@"NO: delegate says not to leave an empty area on top");
        return NO;
    }
    DLog(@"YES");
    return YES;
}

- (CGFloat)notchInset {
    if (![_delegate fullScreen]) {
        return 0;
    }
    const BOOL wantToHideMenuBar = [iTermPreferences boolForKey:kPreferenceKeyHideMenuBarInFullscreen];
    if (!wantToHideMenuBar) {
        // No need to use a notch mask because the menu bar serves that purpose.
        return 0;
    }
    const CGFloat fakeHeight = [iTermAdvancedSettingsModel fakeNotchHeight];
    if (fakeHeight > 0) {
        return fakeHeight;
    }
    if (@available(macOS 12, *)) {
        // self.safeAreaInsets is all 0s on a notch Mac. Why the hell doesn't anything work right?
        const NSEdgeInsets safeAreaInsets = self.window.screen.safeAreaInsets;
        return safeAreaInsets.top;
    }
    return 0;
}

#pragma mark - Layout Calculator Integration

- (CGFloat)constrainedWorkspaceRailWidthForPreferredWidth:(CGFloat)preferredWidth {
    const CGFloat maximumWidth = MIN(kWorkspaceRailMaximumWidth,
                                     MAX(0, NSWidth(self.bounds) - kWorkspaceMinimumTerminalLayoutWidth));
    if (maximumWidth <= 0) {
        return 0;
    }
    const CGFloat minimumWidth = MIN(kWorkspaceRailMinimumWidth, maximumWidth);
    return [self retinaRound:MAX(minimumWidth, MIN(preferredWidth, maximumWidth))];
}

- (CGFloat)workspaceRailWidth {
    if (!self.shouldShowWorkspaceRail) {
        return 0;
    }
    return [self constrainedWorkspaceRailWidthForPreferredWidth:self.workspaceRailPreferredWidth];
}

- (NSRect)workspaceRailResizeHandleFrame {
    const CGFloat railWidth = [self workspaceRailWidth];
    if (railWidth <= 0) {
        return NSZeroRect;
    }
    return NSMakeRect(MAX(0, railWidth - kWorkspaceRailResizeHandleWidth / 2.0),
                      0,
                      kWorkspaceRailResizeHandleWidth,
                      NSHeight(self.bounds));
}

- (BOOL)pointIsInWorkspaceRailResizeHandle:(NSPoint)point {
    return NSPointInRect(point, [self workspaceRailResizeHandleFrame]);
}

- (void)persistWorkspaceRailPreferredWidth {
    [NSUserDefaults.standardUserDefaults setDouble:[self workspaceRailWidth]
                                            forKey:iTermWorkspaceRailWidthPreferenceKey];
}

- (CGFloat)workspaceSidecarExpandedWidth {
    const CGFloat availableWidth = MAX(0, NSWidth(self.bounds) - [self workspaceRailWidth]);
    return [self retinaRound:MAX(kWorkspaceSidecarMinimumWidth, availableWidth)];
}

- (CGFloat)constrainedWorkspaceSidecarWidthForPreferredWidth:(CGFloat)preferredWidth {
    const BOOL browserMode = (self.workspaceSidecarView.selectedModeIndex == 1 || self.workspaceSidecarView.selectedModeIndex == 2);
    const CGFloat maximumWidth = MIN(browserMode ? kWorkspaceBrowserSidecarMaximumWidth : kWorkspaceSidecarMaximumWidth,
                                     MAX(0, NSWidth(self.bounds) * (browserMode ? kWorkspaceBrowserSidecarMaximumWidthAsFractionOfWindow : kWorkspaceSidecarMaximumWidthAsFractionOfWindow)));
    if (maximumWidth <= 0) {
        return 0;
    }
    const CGFloat minimumWidth = MIN(browserMode ? kWorkspaceBrowserSidecarMinimumWidth : kWorkspaceSidecarMinimumWidth, maximumWidth);
    return [self retinaRound:MAX(minimumWidth, MIN(preferredWidth, maximumWidth))];
}

- (CGFloat)workspaceSidecarRestoredWidth {
    const CGFloat restoreWidth = self.workspaceSidecarRestoreWidth > 0 ? self.workspaceSidecarRestoreWidth : self.workspaceSidecarPreferredWidth;
    return [self constrainedWorkspaceSidecarWidthForPreferredWidth:restoreWidth];
}

- (CGFloat)workspaceSidecarLayoutReservedWidth {
    if (!self.shouldShowWorkspaceSidecar) {
        return 0;
    }
    if (self.workspaceSidecarExpanded) {
        return [self workspaceSidecarRestoredWidth];
    }
    return [self constrainedWorkspaceSidecarWidthForPreferredWidth:self.workspaceSidecarPreferredWidth];
}

- (CGFloat)workspaceSidecarWidth {
    if (!self.shouldShowWorkspaceSidecar) {
        return 0;
    }
    if (self.workspaceSidecarExpanded) {
        return [self workspaceSidecarExpandedWidth];
    }
    return [self constrainedWorkspaceSidecarWidthForPreferredWidth:self.workspaceSidecarPreferredWidth];
}

- (CGFloat)workspaceSidecarReservedWidthForWindowSizing {
    return [self workspaceSidecarLayoutReservedWidth];
}

- (CGFloat)workspaceChromeReservedWidthForWindowSizing {
    return [self retinaRound:[self workspaceRailWidth] + [self workspaceSidecarReservedWidthForWindowSizing]];
}

- (NSRect)frameByApplyingWorkspaceChromeToFrame:(NSRect)frame {
    if (CGRectIsEmpty(frame)) {
        return frame;
    }
    // Workspace chrome is reserved native layout space. The left rail and
    // right sidecar both reduce the terminal frame so terminal-adjacent cards
    // and panes respond to the visible chrome instead of being covered by it.
    // During startup and aggressive resize, however, AppKit can hand native
    // iTerm layout a narrow intermediate frame. Let Workspace chrome yield in
    // that state so PTYSplitView never receives a zero-width terminal surface.
    const CGFloat railWidth = MIN([self workspaceRailWidth], MAX(0, NSWidth(frame)));
    const CGFloat terminalWidthAfterRail = MAX(0, NSWidth(frame) - railWidth);
    const CGFloat maximumSidecarReservation = MAX(0, terminalWidthAfterRail - kWorkspaceMinimumTerminalLayoutWidth);
    const CGFloat sidecarWidth = MIN([self workspaceSidecarLayoutReservedWidth], maximumSidecarReservation);
    frame.origin.x += railWidth;
    frame.size.width = MAX(0, terminalWidthAfterRail - sidecarWidth);
    return frame;
}

- (NSRect)frameByOffsettingForWorkspaceRail:(NSRect)frame {
    const CGFloat railWidth = [self workspaceRailWidth];
    if (railWidth <= 0 || CGRectIsEmpty(frame)) {
        return frame;
    }
    frame.origin.x += railWidth;
    return frame;
}

- (CGFloat)workspaceRailContentAlignedTopInset {
    const CGFloat fallback = [self retinaRound:MAX(0, [self.delegate rootTerminalViewHeightOfTabBar:self])];
    if (!CGRectIsEmpty(self.tabView.frame)) {
        const CGFloat computed = [self retinaRound:MAX(0, NSHeight(self.bounds) - NSMaxY(self.tabView.frame))];
        const CGFloat maximumReasonableInset = fallback + iTermStoplightHotboxHeight + kWorkspaceRailWindowButtonPadding;
        if (computed <= maximumReasonableInset) {
            return computed;
        }
    }
    return fallback;
}

- (CGFloat)workspaceRailWindowButtonExclusionTopInset {
    if ([self.delegate anyFullScreen]) {
        return 0;
    }
    if ([self.delegate enableStoplightHotbox]) {
        return [self retinaRound:iTermStoplightHotboxHeight + kWorkspaceRailWindowButtonPadding];
    }
    const NSRect buttonsFrame = [self frameForStandardWindowButtons];
    if (CGRectIsEmpty(buttonsFrame)) {
        return 0;
    }
    return [self retinaRound:MAX(0, NSHeight(self.bounds) - NSMinY(buttonsFrame) + kWorkspaceRailWindowButtonPadding)];
}

- (CGFloat)workspaceRailContentTopInset {
    if ([self shouldUseOverlayTitlebar]) {
        // No reserved strip: the sidebar starts at the window top (its own
        // topbar provides breathing room) and the hover overlay floats above
        // it, CMUX-style.
        return 0;
    }
    if ([self workspaceRailWidth] <= 0) {
        return 0;
    }
    return MAX([self workspaceRailContentAlignedTopInset],
               [self workspaceRailWindowButtonExclusionTopInset]);
}

- (void)synchronizeWorkspaceRailGeometry {
    if (!self.workspaceRailView) {
        return;
    }
    const CGFloat railWidth = [self workspaceRailWidth];
    self.workspaceRailView.hidden = _workspaceDesignLabBackFaceActive || (railWidth <= 0);
    self.workspaceRailView.contentTopInset = [self workspaceRailContentTopInset];
    const CGFloat scale = MAX(1, self.window.backingScaleFactor);
    const CGFloat seamCoverWidth = railWidth > 0 ? 1.0 / scale : 0;
    self.workspaceRailView.frame = NSMakeRect(0, 0, railWidth + seamCoverWidth, NSHeight(self.bounds));
    [self layoutWorkspaceRailRevealButton];
}

- (void)layoutWorkspaceRail {
    [self synchronizeWorkspaceRailGeometry];
    // Z-order is structural and only needs reassertion during the complete
    // workspace layout. Geometry-only callbacks above must not remove/re-add a
    // view while AppKit is traversing its native layout transaction.
    [self.workspaceRailView removeFromSuperview];
    [self addSubview:self.workspaceRailView positioned:NSWindowAbove relativeTo:self.tabView];
}

- (void)layoutWorkspaceRailRevealButton {
    NSButton *button = self.workspaceRailRevealButton;
    if (!button) {
        return;
    }
    const BOOL railVisible = [self workspaceRailWidth] > 0;
    const BOOL hidden = railVisible || _workspaceDesignLabBackFaceActive;
    button.hidden = hidden;
    if (hidden) {
        return;
    }
    const CGFloat buttonWidth = 24;
    const CGFloat buttonHeight = 24;
    const NSRect stoplightFrame = [self frameForStandardWindowButtons];
    const BOOL haveStoplights = ![self.delegate anyFullScreen] && !CGRectIsEmpty(stoplightFrame);
    // Claude places the collapse toggle top-left, in the traffic-light band.
    const CGFloat buttonX = haveStoplights ? NSMaxX(stoplightFrame) + 8 : 8;
    CGFloat buttonY;
    if (!CGRectIsEmpty(stoplightFrame)) {
        buttonY = NSMidY(stoplightFrame) - buttonHeight / 2.0;
    } else {
        buttonY = NSHeight(self.bounds) - buttonHeight - 8;
    }
    buttonY = MIN(MAX(8, buttonY), MAX(8, NSHeight(self.bounds) - buttonHeight - 4));
    button.frame = NSMakeRect(buttonX, buttonY, buttonWidth, buttonHeight);
    [self updateWorkspaceRailRevealButtonIcon];
    [button removeFromSuperview];
    [self addSubview:button positioned:NSWindowAbove relativeTo:nil];
}

- (NSWindow *)workspaceSidecarWindow {
    if (_workspaceSidecarWindow) {
        return _workspaceSidecarWindow;
    }
    NSPanel *panel = [[iTermWorkspaceSidecarPanel alloc] initWithContentRect:NSMakeRect(0, 0, kWorkspaceSidecarDefaultWidth, 200)
                                                                   styleMask:NSWindowStyleMaskBorderless
                                                                     backing:NSBackingStoreBuffered
                                                                       defer:YES];
    // Borderless child panel: it stays visually attached to the right sidecar.
    // becomesKeyOnlyIfNeeded = YES so ordinary clicks (Files rows, Context,
    // Palette, buttons, scrolling) do NOT steal key focus from the terminal —
    // that was intermittently breaking ⌘B (toggle rail) and first-click sidebar
    // resize. The panel still becomes key when a view that needs input (the
    // browser URL field or web content) is clicked.
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.floatingPanel = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.opaque = YES;
    panel.hasShadow = NO;
    panel.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self.workspaceSidecarView,
                                                                      iTermWorkspaceAlphaForBaseAlpha(iTermWorkspaceChromeBaseAlphaForView(self.workspaceSidecarView)));
    panel.contentView = self.workspaceSidecarView;
    self.workspaceSidecarView.frame = ((NSView *)panel.contentView).bounds;
    self.workspaceSidecarView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _workspaceSidecarWindow = panel;
    return _workspaceSidecarWindow;
}

- (void)detachWorkspaceSidecarWindow {
    if (_workspaceSidecarWindow && _workspaceSidecarWindow.parentWindow) {
        [_workspaceSidecarWindow.parentWindow removeChildWindow:_workspaceSidecarWindow];
    }
    [_workspaceSidecarWindow orderOut:nil];
}

- (NSWindow *)workspaceMarkdownPreviewWindow {
    if (_workspaceMarkdownPreviewWindow) {
        return _workspaceMarkdownPreviewWindow;
    }
    NSPanel *panel = [[iTermWorkspaceMarkdownPreviewPanel alloc] initWithContentRect:NSMakeRect(0, 0, 640, 420)
                                                                           styleMask:NSWindowStyleMaskBorderless
                                                                             backing:NSBackingStoreBuffered
                                                                               defer:YES];
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.floatingPanel = NO;
    panel.becomesKeyOnlyIfNeeded = NO;
    panel.opaque = NO;
    panel.hasShadow = YES;
    panel.backgroundColor = NSColor.clearColor;
    panel.movableByWindowBackground = YES;
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(workspaceMarkdownPreviewWindowDidMove:)
                                               name:NSWindowDidMoveNotification
                                             object:panel];
    NSView *defaultContentView = panel.contentView;
    self.workspaceMarkdownPreviewView.frame = defaultContentView.bounds;
    self.workspaceMarkdownPreviewView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    panel.contentView = self.workspaceMarkdownPreviewView;
    _workspaceMarkdownPreviewWindow = panel;
    return _workspaceMarkdownPreviewWindow;
}

- (void)detachWorkspaceMarkdownPreviewWindow {
    if (_workspaceMarkdownPreviewWindow && _workspaceMarkdownPreviewWindow.parentWindow) {
        [_workspaceMarkdownPreviewWindow.parentWindow removeChildWindow:_workspaceMarkdownPreviewWindow];
    }
    [_workspaceMarkdownPreviewWindow orderOut:nil];
}

- (void)workspaceMarkdownPreviewWindowDidMove:(NSNotification *)notification {
    if (notification.object != _workspaceMarkdownPreviewWindow ||
        _workspaceMarkdownPreviewApplyingProgrammaticFrame ||
        _workspaceMarkdownPreviewFullscreen) {
        return;
    }
    _workspaceMarkdownPreviewManualScreenOrigin = _workspaceMarkdownPreviewWindow.frame.origin;
    _workspaceMarkdownPreviewHasManualScreenOrigin = YES;
}

- (NSPoint)clampedWorkspaceMarkdownPreviewOrigin:(NSPoint)origin
                                        forSize:(NSSize)size
                                    insideFrame:(NSRect)containingFrame {
    origin.x = MIN(MAX(NSMinX(containingFrame), origin.x), MAX(NSMinX(containingFrame), NSMaxX(containingFrame) - size.width));
    origin.y = MIN(MAX(NSMinY(containingFrame), origin.y), MAX(NSMinY(containingFrame), NSMaxY(containingFrame) - size.height));
    return origin;
}

- (NSRect)workspaceDesignLabBackFaceFrame {
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const CGFloat tabBarHeight = [self retinaRound:MAX(0, [self.delegate rootTerminalViewHeightOfTabBar:self])];
    // Gate on actual visibility, not just position — the tab-bar height getter
    // never returns 0, so a hidden bar would otherwise reserve a phantom gap.
    const BOOL topTabs = tabPosition == PSMTab_TopTab &&
                         tabBarHeight > 0 &&
                         [self tabBarShouldBeVisibleWithAdditionalTabs:0];
    return NSMakeRect(0,
                      0,
                      NSWidth(self.bounds),
                      MAX(0, NSHeight(self.bounds) - (topTabs ? tabBarHeight : 0)));
}

- (void)layoutWorkspaceMarkdownPreview {
    if (!_workspaceMarkdownPreviewVisible || !_workspaceMarkdownPreviewWindow || !self.window) {
        return;
    }
    NSRect containingFrame = _workspaceDesignLabBackFaceActive ? [self workspaceDesignLabBackFaceFrame] : (self.workspaceSidecarExpanded ? self.bounds : self.tabView.frame);
    if (CGRectIsEmpty(containingFrame)) {
        containingFrame = _workspaceDesignLabBackFaceActive ? [self workspaceDesignLabBackFaceFrame] : (self.workspaceSidecarExpanded ? self.bounds : [self frameByApplyingWorkspaceChromeToFrame:self.bounds]);
    }
    const CGFloat previewWidth = _workspaceDesignLabBackFaceActive ? [self retinaRound:NSWidth(containingFrame)] : (_workspaceMarkdownPreviewFullscreen ? [self retinaRound:MAX(320, NSWidth(containingFrame) - 36)] : [self retinaRound:MIN(860, MAX(320, NSWidth(containingFrame) * 0.72))]);
    const CGFloat previewHeight = _workspaceDesignLabBackFaceActive ? [self retinaRound:NSHeight(containingFrame)] : (_workspaceMarkdownPreviewFullscreen ? [self retinaRound:MAX(260, NSHeight(containingFrame) - 36)] : [self retinaRound:MIN(620, MAX(260, NSHeight(containingFrame) * 0.72))]);
    const NSRect containingWindowRect = [self convertRect:containingFrame toView:nil];
    const NSRect containingScreenRect = [self.window convertRectToScreen:containingWindowRect];
    NSWindow *panel = [self workspaceMarkdownPreviewWindow];
    if ([panel isKindOfClass:iTermWorkspaceMarkdownPreviewPanel.class]) {
        ((iTermWorkspaceMarkdownPreviewPanel *)panel).workspacePreviewFullscreen = _workspaceMarkdownPreviewFullscreen;
    }
    panel.opaque = _workspaceDesignLabBackFaceActive;
    panel.hasShadow = !_workspaceDesignLabBackFaceActive;
    panel.backgroundColor = _workspaceDesignLabBackFaceActive ? iTermWorkspaceChromePreviewBackgroundColorForView(self.workspaceMarkdownPreviewView) : NSColor.clearColor;
    NSPoint targetOrigin;
    if (_workspaceDesignLabBackFaceActive) {
        targetOrigin = containingScreenRect.origin;
    } else if (_workspaceMarkdownPreviewHasManualScreenOrigin && !_workspaceMarkdownPreviewFullscreen) {
        targetOrigin = _workspaceMarkdownPreviewManualScreenOrigin;
    } else {
        targetOrigin = NSMakePoint(NSMinX(containingScreenRect) + floor((NSWidth(containingScreenRect) - previewWidth) / 2.0),
                                   NSMinY(containingScreenRect) + floor((NSHeight(containingScreenRect) - previewHeight) / 2.0));
    }
    targetOrigin = [self clampedWorkspaceMarkdownPreviewOrigin:targetOrigin
                                                       forSize:NSMakeSize(previewWidth, previewHeight)
                                                   insideFrame:containingScreenRect];
    if (!_workspaceMarkdownPreviewFullscreen) {
        _workspaceMarkdownPreviewManualScreenOrigin = targetOrigin;
        _workspaceMarkdownPreviewHasManualScreenOrigin = YES;
    }
    const NSRect screenRect = NSMakeRect(targetOrigin.x, targetOrigin.y, previewWidth, previewHeight);
    _workspaceMarkdownPreviewApplyingProgrammaticFrame = YES;
    [panel setFrame:screenRect display:YES];
    _workspaceMarkdownPreviewApplyingProgrammaticFrame = NO;
    if (panel.parentWindow != self.window) {
        _workspaceMarkdownPreviewApplyingProgrammaticFrame = YES;
        [self detachWorkspaceMarkdownPreviewWindow];
        [self.window addChildWindow:panel ordered:NSWindowAbove];
        _workspaceMarkdownPreviewApplyingProgrammaticFrame = NO;
    }
}

- (void)layoutWorkspaceSidecar {
    const CGFloat sidecarWidth = [self workspaceSidecarWidth];
    NSWindow *parentWindow = self.window;
    if (_workspaceDesignLabBackFaceActive || sidecarWidth <= 0 || !parentWindow) {
        [self detachWorkspaceSidecarWindow];
    } else {
        // Position the child window over the right edge of the terminal content,
        // converting from view coordinates to screen coordinates. The child window
        // lives in its own compositing tree, so it cannot blank the Metal-rendered
        // terminal surface or perturb keyboard input.
        const CGFloat scale = MAX(1, self.window.backingScaleFactor);
        const CGFloat seamCoverWidth = 1.0 / scale;
        const CGFloat collapsedSidecarX = NSWidth(self.bounds) - sidecarWidth - seamCoverWidth;
        const CGFloat sidecarX = self.workspaceSidecarExpanded ? [self workspaceRailWidth] : collapsedSidecarX;
        const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
        const CGFloat tabBarHeight = [self retinaRound:MAX(0, [self.delegate rootTerminalViewHeightOfTabBar:self])];
        const BOOL topTabChromePresent = (![self shouldUseOverlayTitlebar] &&
                                          tabPosition == PSMTab_TopTab &&
                                          tabBarHeight > 0 &&
                                          (self.workspaceSidecarExpanded || [self tabBarShouldBeVisibleWithAdditionalTabs:0]));
        const CGFloat topChromeHeight = topTabChromePresent ? tabBarHeight : 0;
        const NSRect localRect = NSMakeRect(sidecarX,
                                            0,
                                            sidecarWidth + seamCoverWidth,
                                            MAX(0, NSHeight(self.bounds) - topChromeHeight));
        const NSRect windowRect = [self convertRect:localRect toView:nil];
        const NSRect screenRect = [parentWindow convertRectToScreen:windowRect];
        NSWindow *panel = [self workspaceSidecarWindow];
        [panel setFrame:screenRect display:YES];
        if (panel.parentWindow != parentWindow) {
            [self detachWorkspaceSidecarWindow];
            [parentWindow addChildWindow:panel ordered:NSWindowAbove];
        }
        [panel orderFront:nil];
    }

    // The tab-bar height getter never returns 0, so gate the chrome offset on
    // actual visibility — with the top tab cards retired, an unguarded offset
    // would drop this button by a phantom card height.
    const BOOL tabBarVisible = [self tabBarShouldBeVisibleWithAdditionalTabs:0];
    const CGFloat tabBarHeight = tabBarVisible ? [self.delegate rootTerminalViewHeightOfTabBar:self] : 0;
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const CGFloat buttonWidth = 28;
    const CGFloat buttonHeight = 24;
    const BOOL topTabs = tabPosition == PSMTab_TopTab && tabBarVisible;
    CGFloat buttonX = NSWidth(self.bounds) - 42;
    CGFloat buttonY;
    if (topTabs) {
        // Anchor from the root layout model, not the transitional tabView frame.
        // During sidecar open/close and fullscreen reflow, tabView.frame can still
        // describe the previous terminal width, which moves the toggle into the
        // middle of the window. The visible main card's right edge is the root
        // width minus the currently visible sidecar reservation.
        const CGFloat mainCardRightEdge = NSWidth(self.bounds) - [self workspaceSidecarWidth];
        const CGFloat cardTopEdge = NSHeight(self.bounds) - tabBarHeight;
        const CGFloat cardInset = 16;
        buttonX = mainCardRightEdge - buttonWidth - cardInset;
        buttonY = cardTopEdge - buttonHeight - 10;
    } else {
        buttonY = NSHeight(self.bounds) - tabBarHeight - 28;
    }
    buttonX = MAX(8, buttonX);
    buttonY = MIN(MAX(8, buttonY), MAX(8, NSHeight(self.bounds) - buttonHeight - 4));
    self.workspaceSidecarToggleButton.hidden = _workspaceDesignLabBackFaceActive || self.shouldShowWorkspaceSidecar;
    self.workspaceSidecarToggleButton.frame = NSMakeRect(buttonX,
                                                         buttonY,
                                                         buttonWidth,
                                                         buttonHeight);
    [self updateWorkspaceSidecarToggleButtonIcon];
    [self.workspaceSidecarToggleButton removeFromSuperview];
    [self addSubview:self.workspaceSidecarToggleButton positioned:NSWindowAbove relativeTo:nil];
}

- (void)workspaceSidecarToggleButtonDidClick:(id)sender {
    [self.delegate rootTerminalViewDidRequestToggleWorkspaceSidecar:self];
}

- (void)workspaceSidecarWorkspaceNameDidChangeTo:(NSString *)workspaceName {
    self.workspaceSidecarView.workspaceName = workspaceName;
}

- (void)workspaceSidecarDirectoryDidChangeTo:(NSString *)directory fileItems:(NSArray<NSDictionary *> *)fileItems {
    const BOOL directoryChanged = ![self.workspaceSidecarView.directory ?: @"" isEqualToString:directory ?: @""];
    self.workspaceSidecarView.directory = directory;
    self.workspaceSidecarView.fileItems = fileItems;
    if (directoryChanged) {
        [self.workspaceSidecarView scrollFileListToTopAfterNextLayout];
    }
}

- (void)workspaceSidecarDidChangeActiveArtifactPath:(NSString *)path
                                           contents:(NSString *)contents
                                               type:(NSString *)type
                                             status:(NSString *)status
                                              title:(NSString *)title {
    [self.workspaceSidecarView setActiveArtifactPath:path contents:contents type:type status:status title:title];
}

- (BOOL)workspaceSidecarCanUseChosenSource {
    // Chosen source applies to Context only (not Web=1 or Design=2).
    return self.workspaceSidecarView.selectedModeIndex == 0;
}

- (void)enterWorkspaceDesignLabBackFace {
    if (_workspaceDesignLabBackFaceActive) {
        return;
    }
    _workspaceDesignLabBackFaceActive = YES;
    _workspaceMarkdownPreviewFullscreen = YES;
    _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen = NO;
    self.workspaceMarkdownPreviewView.fullscreen = YES;
    [self detachWorkspaceSidecarWindow];
    [self layoutWorkspaceRail];
    [self layoutWorkspaceSidecar];
    [self setNeedsLayout:YES];
}

- (void)returnFromWorkspaceDesignLabBackFace {
    if (!_workspaceDesignLabBackFaceActive) {
        return;
    }
    _workspaceDesignLabBackFaceActive = NO;
    _workspaceMarkdownPreviewFullscreen = NO;
    self.workspaceMarkdownPreviewView.fullscreen = NO;
    [self layoutWorkspaceRail];
    [self layoutWorkspaceSidecar];
    [self setNeedsLayout:YES];
}

- (void)workspaceSidecarPreviewMarkdownFileAtPath:(NSString *)path
                                            title:(NSString *)title
                                         contents:(NSString *)contents {
    [self returnFromWorkspaceDesignLabBackFace];
    [self workspaceMarkdownPreviewWindow];
    [self.workspaceMarkdownPreviewView openTextPreviewWithTitle:title
                                                           path:path
                                                       contents:contents];
    [self showWorkspaceMarkdownPreviewPanelAndFocus:YES];
}

- (void)workspaceSidecarPreviewCanvasArtifactAtPath:(NSString *)path
                                              title:(NSString *)title
                                           contents:(NSString *)contents {
    [self returnFromWorkspaceDesignLabBackFace];
    NSWindow *panel = [self workspaceMarkdownPreviewWindow];
    NSString *canvasTitle = title.length ? [@"Canvas · " stringByAppendingString:title] : @"Canvas Artifact";
    [self.workspaceMarkdownPreviewView openCanvasArtifactPreviewWithTitle:canvasTitle
                                                                     path:path
                                                                 contents:contents];
    if (!_workspaceMarkdownPreviewFullscreen) {
        if (_workspaceMarkdownPreviewVisible) {
            _workspaceMarkdownPreviewNormalScreenFrameBeforeFullscreen = panel.frame;
            _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen = YES;
        } else {
            _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen = NO;
        }
    }
    _workspaceMarkdownPreviewFullscreen = YES;
    [self showWorkspaceMarkdownPreviewPanelAndFocus:YES];
}

- (void)workspaceSidecarOpenDesignLabApplication {
    _workspaceSidecarShouldRestoreModeAfterDesignLab = YES;
    [self enterWorkspaceDesignLabBackFace];
    [self workspaceMarkdownPreviewWindow];
    [self.workspaceMarkdownPreviewView openDesignLabApplicationPreview];
    [self showWorkspaceMarkdownPreviewPanelAndFocus:YES];
}

- (void)workspaceSidecarPreviewDesignModelAtPath:(NSString *)path
                                           title:(NSString *)title
                                        contents:(NSString *)contents
                             relatedArtifactPath:(NSString *)relatedArtifactPath {
    [self enterWorkspaceDesignLabBackFace];
    [self workspaceMarkdownPreviewWindow];
    NSString *designTitle = title.length ? [@"Design Lab · " stringByAppendingString:title] : @"Design Lab";
    [self.workspaceMarkdownPreviewView openDesignModelPreviewWithTitle:designTitle
                                                                  path:path
                                                              contents:contents
                                                   relatedArtifactPath:relatedArtifactPath ?: @""];
    [self showWorkspaceMarkdownPreviewPanelAndFocus:NO];
}

- (NSString *)workspaceSidecarPreviewPath {
    return self.workspaceMarkdownPreviewView.path ?: @"";
}

- (void)workspaceSidecarPreviewImageFileAtPath:(NSString *)path
                                         title:(NSString *)title
                                         image:(NSImage *)image {
    [self returnFromWorkspaceDesignLabBackFace];
    [self workspaceMarkdownPreviewWindow];
    [self.workspaceMarkdownPreviewView openImagePreviewWithTitle:title
                                                            path:path
                                                           image:image];
    [self showWorkspaceMarkdownPreviewPanelAndFocus:NO];
}

- (void)workspaceSidecarClosePreviewIfShowingPath:(NSString *)path {
    if (!path.length || ![self.workspaceMarkdownPreviewView.path ?: @"" isEqualToString:path]) {
        return;
    }
    [self returnFromWorkspaceDesignLabBackFace];
    _workspaceMarkdownPreviewVisible = NO;
    [self detachWorkspaceMarkdownPreviewWindow];
}

- (void)showWorkspaceMarkdownPreviewPanelAndFocus:(BOOL)focusEditor {
    NSWindow *panel = [self workspaceMarkdownPreviewWindow];
    const BOOL wasVisible = _workspaceMarkdownPreviewVisible;
    if (_workspaceMarkdownPreviewVisible && !_workspaceMarkdownPreviewFullscreen) {
        _workspaceMarkdownPreviewManualScreenOrigin = panel.frame.origin;
        _workspaceMarkdownPreviewHasManualScreenOrigin = YES;
    }
    _workspaceMarkdownPreviewVisible = YES;
    self.workspaceMarkdownPreviewView.fullscreen = _workspaceMarkdownPreviewFullscreen;
    if (panel.parentWindow != self.window && self.window) {
        [self.window addChildWindow:panel ordered:NSWindowAbove];
    }
    [self layoutWorkspaceMarkdownPreview];
    const BOOL reduceMotion = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    if (_workspaceDesignLabBackFaceActive && !wasVisible && !reduceMotion) {
        panel.alphaValue = 0.01;
    }
    [panel makeKeyAndOrderFront:nil];
    if (_workspaceDesignLabBackFaceActive && !wasVisible && !reduceMotion) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.24;
            context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            panel.animator.alphaValue = 1.0;
        } completionHandler:nil];
    } else {
        panel.alphaValue = 1.0;
    }
    [self.workspaceMarkdownPreviewView refreshScrollablePreviewLayout];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_workspaceMarkdownPreviewVisible) {
            return;
        }
        [self layoutWorkspaceMarkdownPreview];
        [self.workspaceMarkdownPreviewView refreshScrollablePreviewLayout];
        if (focusEditor) {
            [self.workspaceMarkdownPreviewView focusEditor];
        }
    });
}

- (void)workspaceMarkdownPreviewViewDidRequestClose:(iTermWorkspaceMarkdownPreviewView *)previewView {
    const BOOL restoreSidecarMode = _workspaceSidecarShouldRestoreModeAfterDesignLab && self.workspaceSidecarView.selectedModeIndex == 2;
    [self returnFromWorkspaceDesignLabBackFace];
    if (restoreSidecarMode) {
        self.workspaceSidecarView.selectedModeIndex = _workspaceSidecarLastNonDesignModeIndex;
        if ([self.delegate respondsToSelector:@selector(rootTerminalViewDidChangeWorkspaceSidecarMode:)]) {
            [self.delegate rootTerminalViewDidChangeWorkspaceSidecarMode:self];
        }
    }
    _workspaceSidecarShouldRestoreModeAfterDesignLab = NO;
    _workspaceMarkdownPreviewVisible = NO;
    [self detachWorkspaceMarkdownPreviewWindow];
}

- (void)workspaceMarkdownPreviewViewDidRequestToggleFullscreen:(iTermWorkspaceMarkdownPreviewView *)previewView {
    NSWindow *panel = [self workspaceMarkdownPreviewWindow];
    const BOOL enteringFullscreen = !_workspaceMarkdownPreviewFullscreen;
    if (enteringFullscreen) {
        _workspaceMarkdownPreviewNormalScreenFrameBeforeFullscreen = panel.frame;
        _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen = YES;
    } else if (_workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen) {
        _workspaceMarkdownPreviewManualScreenOrigin = _workspaceMarkdownPreviewNormalScreenFrameBeforeFullscreen.origin;
        _workspaceMarkdownPreviewHasManualScreenOrigin = YES;
    }

    _workspaceMarkdownPreviewFullscreen = enteringFullscreen;
    self.workspaceMarkdownPreviewView.fullscreen = _workspaceMarkdownPreviewFullscreen;
    [self layoutWorkspaceMarkdownPreview];
    [panel makeKeyAndOrderFront:nil];
    [self.workspaceMarkdownPreviewView refreshScrollablePreviewLayout];

    if (!_workspaceMarkdownPreviewFullscreen) {
        _workspaceMarkdownPreviewHasNormalScreenFrameBeforeFullscreen = NO;
    }
}

- (void)workspaceMarkdownPreviewView:(iTermWorkspaceMarkdownPreviewView *)previewView
               didRequestSaveContents:(NSString *)contents
                                toPath:(NSString *)path {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestSaveWorkspaceSidecarFileAtPath:contents:)]) {
        [self.delegate rootTerminalView:self
 didRequestSaveWorkspaceSidecarFileAtPath:path
                               contents:contents];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
        didClickFileWithPath:(NSString *)path
                 isDirectory:(BOOL)isDirectory {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestOpenWorkspaceSidecarPath:isDirectory:)]) {
        [self.delegate rootTerminalView:self
       didRequestOpenWorkspaceSidecarPath:path
                              isDirectory:isDirectory];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
      didRequestMenuAction:(NSString *)action
                      path:(NSString *)path
               isDirectory:(BOOL)isDirectory {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestWorkspaceSidecarMenuAction:path:)]) {
        [self.delegate rootTerminalView:self
 didRequestWorkspaceSidecarMenuAction:action
                                   path:path];
    }
}

- (void)workspaceSidecarViewDidRequestToggle:(iTermWorkspaceSidecarView *)sidecarView {
    [self.delegate rootTerminalViewDidRequestToggleWorkspaceSidecar:self];
}

- (void)openBlankBrowserTabInSidecar {
    if (!self.workspaceSidecarView) {
        return;
    }
    // Ensure the sidecar host is enabled. Do NOT force `workspaceSidecarExpanded`
    // — that state is the full-width overlay used by Design Lab and would
    // squash the terminal. We want the sidecar docked in its normal
    // side-by-side layout; `workspaceSidecarViewDidChangeMode:` handles the
    // browser-mode auto-widening and calls `rootTerminalViewDidResizeContentArea`
    // so the terminal cell grid gets refit.
    if (!self.shouldShowWorkspaceSidecar) {
        self.shouldShowWorkspaceSidecar = YES;
    }
    // Switch to Web mode (index 1) and spawn a blank tab.
    self.workspaceSidecarView.selectedModeIndex = 1;
    [self workspaceSidecarViewDidChangeMode:self.workspaceSidecarView];
    [self.workspaceSidecarView createBrowserTabWithURL:nil selecting:YES];
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
 didRequestResizeByDeltaX:(CGFloat)deltaX {
    self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode = NO;
    CGFloat preferredWidth = self.workspaceSidecarPreferredWidth;
    if (self.workspaceSidecarExpanded) {
        preferredWidth = [self workspaceSidecarExpandedWidth];
        self.workspaceSidecarExpanded = NO;
        self.workspaceSidecarRestoreWidth = 0;
        self.workspaceSidecarView.panelExpanded = NO;
    }
    self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:(preferredWidth - deltaX)];
    [self layoutSubviews];
}

- (void)workspaceSidecarViewDidFinishResize:(iTermWorkspaceSidecarView *)sidecarView {
    [self.delegate rootTerminalViewDidResizeContentArea];
}

- (void)restoreWorkspaceSidecarFromExpandedModeForTerminalTabSelection {
    if (!self.shouldShowWorkspaceSidecar || !self.workspaceSidecarExpanded) {
        return;
    }
    const CGFloat restoreWidth = self.workspaceSidecarRestoreWidth > 0 ? self.workspaceSidecarRestoreWidth : kWorkspaceSidecarDefaultWidth;
    self.workspaceSidecarExpanded = NO;
    self.workspaceSidecarRestoreWidth = 0;
    self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:restoreWidth];
    self.workspaceSidecarView.panelExpanded = NO;
    [self setNeedsLayout:YES];
    [self layoutSubviews];
    [self.delegate rootTerminalViewDidResizeContentArea];
}

- (void)workspaceSidecarViewDidRequestToggleExpanded:(iTermWorkspaceSidecarView *)sidecarView {
    if (self.workspaceSidecarExpanded) {
        [self restoreWorkspaceSidecarFromExpandedModeForTerminalTabSelection];
        return;
    }
    self.workspaceSidecarRestoreWidth = [self workspaceSidecarLayoutReservedWidth];
    self.workspaceSidecarExpanded = YES;
    self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode = NO;
    [self setNeedsLayout:YES];
    self.workspaceSidecarView.panelExpanded = self.workspaceSidecarExpanded;
    [self layoutSubviews];
    [self.delegate rootTerminalViewDidResizeContentArea];
}

- (void)workspaceSidecarViewDidChangeMode:(iTermWorkspaceSidecarView *)sidecarView {
    if ([self.delegate respondsToSelector:@selector(rootTerminalViewDidChangeWorkspaceSidecarMode:)]) {
        [self.delegate rootTerminalViewDidChangeWorkspaceSidecarMode:self];
    }
    const BOOL designMode = (sidecarView.selectedModeIndex == 2);
    if (designMode) {
        [sidecarView openDesignLabApplicationInSidecar];
    } else {
        _workspaceSidecarLastNonDesignModeIndex = sidecarView.selectedModeIndex;
        _workspaceSidecarShouldRestoreModeAfterDesignLab = NO;
    }
    if (self.workspaceSidecarExpanded) {
        [self layoutSubviews];
        [self.delegate rootTerminalViewDidResizeContentArea];
        return;
    }
    if (sidecarView.selectedModeIndex == 1 || designMode) {
        const BOOL compactWidth = self.workspaceSidecarPreferredWidth <= kWorkspaceSidecarDefaultWidth + 1;
        if (compactWidth) {
            self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:kWorkspaceBrowserSidecarDefaultWidth];
            self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode = YES;
        } else {
            self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:self.workspaceSidecarPreferredWidth];
        }
    } else if (self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode) {
        self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:kWorkspaceSidecarDefaultWidth];
        self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode = NO;
    }
    [self layoutSubviews];
    [self.delegate rootTerminalViewDidResizeContentArea];
}

- (void)setShouldShowWorkspaceRail:(BOOL)shouldShowWorkspaceRail {
    if (shouldShowWorkspaceRail == _shouldShowWorkspaceRail) {
        return;
    }
    _shouldShowWorkspaceRail = shouldShowWorkspaceRail;
}

- (void)setShouldShowWorkspaceSidecar:(BOOL)shouldShowWorkspaceSidecar {
    if (shouldShowWorkspaceSidecar == _shouldShowWorkspaceSidecar) {
        return;
    }
    _shouldShowWorkspaceSidecar = shouldShowWorkspaceSidecar;
    if (shouldShowWorkspaceSidecar) {
        _shouldShowToolbelt = NO;
        _toolbelt.hidden = YES;
    } else {
        if (self.workspaceSidecarExpanded) {
            const CGFloat restoreWidth = self.workspaceSidecarRestoreWidth > 0 ? self.workspaceSidecarRestoreWidth : kWorkspaceSidecarDefaultWidth;
            self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:restoreWidth];
        }
        self.workspaceSidecarExpanded = NO;
        self.workspaceSidecarRestoreWidth = 0;
        self.workspaceSidecarView.panelExpanded = NO;
        [self detachWorkspaceSidecarWindow];
    }
}

- (iTermLayoutInputs)layoutInputsForWindow:(NSWindow *)thisWindow {
    iTermLayoutInputs inputs = {0};

    // Content view dimensions - fall back to self.bounds if window is nil
    // (e.g., during initialization before window is set)
    NSRect contentFrame;
    if (thisWindow) {
        contentFrame = [[thisWindow contentView] frame];
    } else {
        contentFrame = self.bounds;
    }
    inputs.contentViewWidth = contentFrame.size.width;
    inputs.contentViewHeight = contentFrame.size.height;

    // Tab bar dimensions
    inputs.tabBarHeight = _tabBarControl.height;
    inputs.leftTabBarWidth = _leftTabBarWidth;

    // Toolbelt remains native iTerm chrome. Workspace chrome is applied after
    // the native layout calculation so Appearance/tabbar/titlebar settings do
    // not misclassify the Workspace Sidecar as Toolbelt.
    inputs.toolbeltWidth = floor(self.toolbeltWidth);
    inputs.shouldShowToolbelt = self.shouldShowToolbelt;

    // Status bar
    iTermStatusBarViewController *statusBarViewController = [_delegate rootTerminalViewSharedStatusBarViewController];
    inputs.statusBarHeight = statusBarViewController ? iTermGetStatusBarHeight() : 0;
    inputs.hasStatusBar = (statusBarViewController != nil);
    inputs.statusBarOnTop = ([iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition] == iTermStatusBarPositionTop);

    // Tab bar state
    inputs.tabBarVisible = [self tabBarShouldBeVisibleWithAdditionalTabs:0];
    inputs.tabBarOnLoan = _tabBarControlOnLoan;
    inputs.tabBarFlashing = _tabBarControl.flashing;
    inputs.tabBarShouldBeAccessory = [self tabBarShouldBeVisibleEvenWhenOnLoan];
    inputs.tabBarAccessoryOverlapsContent = [self.delegate rootTerminalViewFullScreenTabBarAccessoryOverlapsContent];

    // Fullscreen state
    inputs.enteringFullscreen = [self.delegate enteringLionFullscreen];
    inputs.inFullscreen = [self.delegate fullScreen] || [self.delegate lionFullScreen];

    // Tab position
    inputs.tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];

    // Division view
    inputs.divisionViewVisible = self.delegate.divisionViewShouldBeVisible;
    inputs.divisionViewHeight = kDivisionViewHeight;

    // Notch inset
    inputs.notchInset = [self notchInset];

    // Transitional state
    inputs.shouldLeaveEmptyAreaAtTop = [self shouldLeaveEmptyAreaAtTop];

    // Title in tab bar
    inputs.drawWindowTitleInPlaceOfTabBar = [self shouldDrawWindowTitleInPlaceOfTabBar];

    return inputs;
}

- (void)layoutSubviewsWithHiddenTabBarForWindow:(NSWindow *)thisWindow {
    if (!_tabBarControlOnLoan || [self workspaceRailOwnsTabBarNavigation]) {
        self.tabBarControl.hidden = YES;
    }
    // Rail-owns mode has NO reserved band on ANY path, including fullscreen —
    // gate on workspaceRailOwnsTabBarNavigation, not shouldUseOverlayTitlebar.
    // shouldUseOverlayTitlebar is false in fullscreen (it_wouldDrawWindow-
    // TitleInPlaceOfTabBar excludes anyFullScreen), which used to unhide this
    // backing view believing legacy band chrome was active. But
    // shouldDrawWindowTitleInPlaceOfTabBar is false there too, so this method
    // never reaches layoutSubviewsTopTabBarVisible: / setTabBarFrame: to frame
    // it — the backing became visible with a stale frame from whatever it was
    // last sized to, painting a black titlebar-material band at the window
    // top on fullscreen entry. In legacy (non-rail) mode the backing is
    // deliberate titlebar chrome and must stay visible or the band shows a
    // black gap.
    _tabBarBacking.hidden = [self workspaceRailOwnsTabBarNavigation];
    if ([self shouldDrawWindowTitleInPlaceOfTabBar]) {
        [self layoutSubviewsTopTabBarVisible:NO forWindow:thisWindow];
        return;
    }

    [self removeVerticalTabBarDragHandle];

    // Build inputs and calculate layout using the calculator
    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    inputs.tabBarVisible = NO;  // Force hidden for this method
    iTermLayoutOutputs outputs = [iTermLayoutCalculator calculateLayoutWithInputs:inputs];

    // Apply tab view frame
    DLog(@"repositionWidgets - Set tab view frame to %@", NSStringFromRect(outputs.tabViewFrame));
    [self.tabView setFrame:[self frameByApplyingWorkspaceChromeToFrame:outputs.tabViewFrame]];

    // Layout status bar using calculator outputs
    [self layoutStatusBarWithOutputs:outputs window:thisWindow];

    [self updateDivisionViewAndWindowNumberLabel];

    // Even though it's not visible it needs an accurate number so we can compute the proper
    // window size when it appears.
    [self setLeftTabBarWidthFromPreferredWidth];

    if ([_delegate iTermTabBarWindowIsFullScreen]) {
        // When in full screen the insets must be reset even though the tab bar is not visible.
        self.tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
    }
}

- (void)layoutSubviewsTopTabBarVisible:(BOOL)topTabBarVisible forWindow:(NSWindow *)thisWindow {
    [self removeVerticalTabBarDragHandle];

    // Build inputs and calculate layout using the calculator
    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    inputs.tabBarVisible = topTabBarVisible;
    inputs.tabPosition = kLayoutTabPositionTop;
    iTermLayoutOutputs outputs = [iTermLayoutCalculator calculateLayoutWithInputs:inputs];

    // Apply tab view frame
    DLog(@"repositionWidgets - Set tab view frame to %@", NSStringFromRect(outputs.tabViewFrame));
    [self.tabView setFrame:[self frameByApplyingWorkspaceChromeToFrame:outputs.tabViewFrame]];

    // Layout status bar using calculator outputs
    [self layoutStatusBarWithOutputs:outputs window:thisWindow];

    [self updateDivisionViewAndWindowNumberLabel];

    if (!_tabBarControlOnLoan) {
        self.tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
        // Frame the backing to the titlebar band in every case so it paints the
        // top chrome; the tab cards stay suppressed via _tabBarControl.hidden
        // when the rail owns navigation.
        [self setTabBarFrame:[self frameByApplyingWorkspaceChromeToFrame:outputs.tabBarFrame]];
        [self setTabBarControlAutoresizingMask:(NSViewWidthSizable | NSViewMinYMargin)];
    }
}

- (void)setTabBarFrame:(NSRect)frame {
    assert(!_tabBarControlOnLoan);
    _tabBarBacking.frame = frame;
    self.tabBarControl.frame = _tabBarBacking.bounds;
}

- (void)layoutSubviewsWithVisibleBottomTabBarForWindow:(NSWindow *)thisWindow {
    assert(!_tabBarControlOnLoan);
    DLog(@"repositionWidgets - putting tabs at bottom");
    [self removeVerticalTabBarDragHandle];

    // Build inputs and calculate layout using the calculator
    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    inputs.tabBarVisible = YES;
    inputs.tabPosition = kLayoutTabPositionBottom;
    iTermLayoutOutputs outputs = [iTermLayoutCalculator calculateLayoutWithInputs:inputs];

    // Apply tab bar frame and settings
    self.tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
    [self setTabBarFrame:[self frameByApplyingWorkspaceChromeToFrame:outputs.tabBarFrame]];
    [self setTabBarControlAutoresizingMask:(NSViewWidthSizable | NSViewMaxYMargin)];

    // Apply tab view frame
    DLog(@"repositionWidgets - Set tab view frame to %@", NSStringFromRect(outputs.tabViewFrame));
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToFrame:outputs.tabViewFrame];

    // Layout status bar using calculator outputs
    [self layoutStatusBarWithOutputs:outputs window:thisWindow];

    [self updateDivisionViewAndWindowNumberLabel];
}

- (void)setTabBarControlAutoresizingMask:(NSAutoresizingMaskOptions)mask {
    if (_tabBarBacking) {
        _tabBarBacking.autoresizingMask = mask;
        _tabBarControl.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);
        return;
    }

    _tabBarControl.autoresizingMask = mask;
}

- (void)layoutSubviewsWithVisibleLeftTabBarAndInlineToolbelt:(BOOL)showToolbeltInline forWindow:(NSWindow *)thisWindow {
    assert(!_tabBarControlOnLoan);
    [self setLeftTabBarWidthFromPreferredWidth];

    // Build inputs and calculate layout using the calculator
    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    inputs.tabBarVisible = YES;
    inputs.tabPosition = kLayoutTabPositionLeft;
    iTermLayoutOutputs outputs = [iTermLayoutCalculator calculateLayoutWithInputs:inputs];

    // Apply tab bar frame and settings
    self.tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
    NSRect tabBarFrame = [self frameByOffsettingForWorkspaceRail:outputs.tabBarFrame];
    [self setTabBarFrame:tabBarFrame];
    [self setTabBarControlAutoresizingMask:(NSViewHeightSizable | NSViewMaxXMargin)];

    // Apply tab view frame
    DLog(@"repositionWidgets - Set tab view frame to %@", NSStringFromRect(outputs.tabViewFrame));
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToFrame:outputs.tabViewFrame];

    // Layout status bar using calculator outputs
    [self layoutStatusBarWithOutputs:outputs window:thisWindow];

    [self updateDivisionViewAndWindowNumberLabel];

    // Handle left tab bar drag handle
    [self updateLeftTabBarDragHandleForTabBarFrame:tabBarFrame];
}

- (void)layoutSubviewsWithVisibleRightTabBarAndInlineToolbelt:(BOOL)showToolbeltInline forWindow:(NSWindow *)thisWindow {
    assert(!_tabBarControlOnLoan);
    [self setLeftTabBarWidthFromPreferredWidth];

    iTermLayoutInputs inputs = [self layoutInputsForWindow:thisWindow];
    inputs.tabBarVisible = YES;
    inputs.tabPosition = kLayoutTabPositionRight;
    iTermLayoutOutputs outputs = [iTermLayoutCalculator calculateLayoutWithInputs:inputs];

    self.tabBarControl.insets = [self workspaceAdjustedTabBarInsets];
    [self setTabBarFrame:outputs.tabBarFrame];
    [self setTabBarControlAutoresizingMask:(NSViewHeightSizable | NSViewMinXMargin)];

    DLog(@"repositionWidgets - Set tab view frame to %@", NSStringFromRect(outputs.tabViewFrame));
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToFrame:outputs.tabViewFrame];

    [self layoutStatusBarWithOutputs:outputs window:thisWindow];

    [self updateDivisionViewAndWindowNumberLabel];

    [self updateRightTabBarDragHandleForTabBarFrame:outputs.tabBarFrame];
}

- (void)updateLeftTabBarDragHandleForTabBarFrame:(CGRect)tabBarFrame {
    if (CGRectIsEmpty(tabBarFrame)) {
        [self removeVerticalTabBarDragHandle];
        return;
    }

    const CGFloat dragHandleWidth = 3;
    NSRect leftTabBarDragHandleFrame = NSMakeRect(NSMaxX(tabBarFrame) - dragHandleWidth,
                                                  0,
                                                  dragHandleWidth,
                                                  NSHeight(tabBarFrame));
    if (!self.verticalTabBarDragHandle) {
        self.verticalTabBarDragHandle = [[iTermDragHandleView alloc] initWithFrame:leftTabBarDragHandleFrame];
        self.verticalTabBarDragHandle.delegate = self;
        [self addSubview:self.verticalTabBarDragHandle];
    } else {
        self.verticalTabBarDragHandle.frame = leftTabBarDragHandleFrame;
    }
}

- (void)updateRightTabBarDragHandleForTabBarFrame:(CGRect)tabBarFrame {
    if (CGRectIsEmpty(tabBarFrame)) {
        [self removeVerticalTabBarDragHandle];
        return;
    }

    const CGFloat dragHandleWidth = 3;
    NSRect rightTabBarDragHandleFrame = NSMakeRect(NSMinX(tabBarFrame),
                                                   0,
                                                   dragHandleWidth,
                                                   NSHeight(tabBarFrame));
    if (!self.verticalTabBarDragHandle) {
        self.verticalTabBarDragHandle = [[iTermDragHandleView alloc] initWithFrame:rightTabBarDragHandleFrame];
        self.verticalTabBarDragHandle.delegate = self;
        [self addSubview:self.verticalTabBarDragHandle];
    } else {
        self.verticalTabBarDragHandle.frame = rightTabBarDragHandleFrame;
    }
}

- (NSRect)frameForTitlebarOverlay {
    const CGFloat height = [_delegate rootTerminalViewHeightOfTabBar:self];
    return NSMakeRect(0,
                      self.frame.size.height - height,
                      self.frame.size.width,
                      height);
}

- (NSRect)frameForTitlebarOverlayWindowTitleLabel {
    NSRect frame = [_titlebarOverlayView convertRect:[self frameForWindowTitleLabel]
                                            fromView:self];

    // The legacy title frame spans almost the whole window and may be
    // left-aligned (notably on Tahoe). In the floating overlay that lets a
    // short title such as “-zsh” draw through the stoplights. Preserve visual
    // centering while carving out a symmetric safe region for all leading
    // chrome hosted by the overlay.
    CGFloat leadingChromeMaxX = 0;
    if (_standardWindowButtonsView) {
        leadingChromeMaxX = NSMaxX(_standardWindowButtonsView.frame) + [self compactProxyIconWidthIncludingMargin];
    }
    if (!_windowNumberLabel.hidden) {
        leadingChromeMaxX = MAX(leadingChromeMaxX, NSMaxX(_windowNumberLabel.frame));
    }
    const CGFloat safeInset = MIN(NSWidth(_titlebarOverlayView.bounds) / 2.0,
                                  leadingChromeMaxX + 8);
    frame.origin.x = safeInset;
    frame.size.width = MAX(0, NSWidth(_titlebarOverlayView.bounds) - safeInset * 2);
    return [self retinaRoundRect:frame];
}

// Overlay-titlebar mode: the reserved band is gone; the fake chrome
// (stoplights, title, ⌥⌘N label, proxy icon) is hosted inside
// _titlebarOverlayView, a floating strip pinned to the window top that fades
// in on hover and never participates in layout. All frameFor* chrome methods
// answer in root-view coordinates; the overlay occupies exactly the top strip
// those methods assume, so a convertRect: is all that is needed.
- (void)layoutTitlebarOverlay {
    if (!_titlebarOverlayView) {
        _titlebarOverlayView = [[iTermTitlebarOverlayView alloc] initWithFrame:[self frameForTitlebarOverlay]];
        _titlebarOverlayView.delegate = self;
        _titlebarOverlayView.autoresizingMask = (NSViewWidthSizable | NSViewMinYMargin);
    }
    if (_titlebarOverlayView.superview != self) {
        [self addSubview:_titlebarOverlayView positioned:NSWindowAbove relativeTo:nil];
    }
    _titlebarOverlayView.hidden = NO;
    _titlebarOverlayView.frame = [self frameForTitlebarOverlay];
    [_titlebarOverlayView updateBackgroundColor];

    // The legacy hotbox plays no role in overlay mode.
    _stoplightHotbox.hidden = YES;

    if (_standardWindowButtonsView) {
        if (_standardWindowButtonsView.superview != _titlebarOverlayView) {
            [_titlebarOverlayView addSubview:_standardWindowButtonsView];
        }
        // The overlay's alpha is the sole reveal control; the buttons stay
        // opaque within it.
        _standardWindowButtonsView.alphaValue = 1;
        _standardWindowButtonsView.frame = [_titlebarOverlayView convertRect:[self frameForStandardWindowButtons]
                                                                    fromView:self];
    }

    if (_windowNumberLabel.superview != _titlebarOverlayView) {
        [_titlebarOverlayView addSubview:_windowNumberLabel];
    }
    [_windowNumberLabel sizeToFit];
    _windowNumberLabel.frame = [_titlebarOverlayView convertRect:[self frameForWindowNumberLabel]
                                                        fromView:self];
    _windowNumberLabel.hidden = ![self.delegate rootTerminalViewWindowNumberLabelShouldBeVisible];

    if (_windowTitleLabel.superview != _titlebarOverlayView) {
        [_titlebarOverlayView addSubview:_windowTitleLabel];
    }
    // Visibility is the overlay's alpha, not the label's hidden bit. Its
    // overlay-specific frame excludes the stoplight/proxy/number cluster.
    _windowTitleLabel.hidden = NO;
    _windowTitleLabel.frame = [self frameForTitlebarOverlayWindowTitleLabel];

    // Keep background drag alive even though the reserved band (whose title
    // label used to gate this) is gone.
    self.window.movableByWindowBackground = YES;

    if (_standardWindowButtonsView && !_compactProxyIconView && [self shouldShowCompactProxyIcon]) {
        [self createCompactProxyIconButtonIfNeeded];
        [self updateProxyIcon];
    }
    [self updateCompactProxyIconFrame];
    if (_compactProxyIconView) {
        if (_compactProxyIconView.superview != _titlebarOverlayView) {
            [_titlebarOverlayView addSubview:_compactProxyIconView];
        }
        _compactProxyIconView.frame = [_titlebarOverlayView convertRect:_compactProxyIconView.frame
                                                               fromView:self];
    }
}

- (void)layoutWindowPaneDecorations {
    [self updateTextColors];
    if (_windowTitleLabel.windowIcon) {
        [self setWindowTitleLabelToString:_windowTitleLabel.windowTitle
                                 subtitle:_windowTitleLabel.subtitle
                                     icon:_windowTitleLabel.windowIcon];
    }

    [self updateWindowNumberFont];

    if ([self shouldUseOverlayTitlebar]) {
        // Overlay-titlebar mode: no reserved strip; all fake chrome lives in
        // the floating hover overlay. The legacy hotbox/static branches below
        // must not run — they would fight the overlay for the same views.
        [self layoutTitlebarOverlay];
        [self updateTitleAndBorderViews];
        return;
    }
    if (_titlebarOverlayView) {
        // Hiding a layer-backed view leaves its WindowServer host attached.
        // Detach it for legacy/fullscreen mode so a later restore cannot reuse
        // a host created for the pre-fullscreen window surface.
        [_titlebarOverlayView concealImmediately];
        _titlebarOverlayView.hidden = YES;
        [_titlebarOverlayView removeFromSuperview];
    }

    if ([self.delegate enableStoplightHotbox]) {
        _stoplightHotbox.hidden = NO;
        _stoplightHotbox.alphaValue = 0;
        _standardWindowButtonsView.alphaValue = 0;
        [_stoplightHotbox setFrameOrigin:NSMakePoint(0, self.frame.size.height - _stoplightHotbox.frame.size.height)];
        if (_windowNumberLabel.superview != _stoplightHotbox) {
            [_stoplightHotbox addSubview:_windowNumberLabel];
        }
    } else {
        _stoplightHotbox.hidden = YES;
        _standardWindowButtonsView.alphaValue = 1;
        if (_windowNumberLabel.superview != self) {
            [self addSubview:_windowNumberLabel];
        }
        [_windowNumberLabel sizeToFit];
        _windowNumberLabel.frame = [self frameForWindowNumberLabel];
    }
    const BOOL hideWindowTitleLabel = ![self shouldDrawWindowTitleInPlaceOfTabBar];
    if (!hideWindowTitleLabel) {
        if (_windowTitleLabel.superview != self) {
            [self addSubview:_windowTitleLabel];
        }
        _windowTitleLabel.frame = [self frameForWindowTitleLabel];
    }
    _windowTitleLabel.hidden = hideWindowTitleLabel;
    self.window.movableByWindowBackground = !hideWindowTitleLabel;
    _windowNumberLabel.hidden = ![self.delegate rootTerminalViewWindowNumberLabelShouldBeVisible];
    _standardWindowButtonsView.frame = [self frameForStandardWindowButtons];
    if (_standardWindowButtonsView && !_compactProxyIconView && [self shouldShowCompactProxyIcon]) {
        [self createCompactProxyIconButtonIfNeeded];
        [self updateProxyIcon];
    }
    [self updateCompactProxyIconFrame];
    [self updateTitleAndBorderViews];
}

- (void)layoutSubviews {
    DLog(@"Before:\n%@", [self iterm_recursiveDescription]);
    [self.delegate rootTerminalViewWillLayoutSubviews];

    if (@available(macOS 10.15, *)) { } else {
        _workaroundView.frame = NSMakeRect(0, self.bounds.size.height - 1, 1, 1);
    }
    const BOOL showToolbeltInline = self.shouldShowToolbelt;
    NSWindow *thisWindow = _delegate.window;
    if (!_tabBarControlOnLoan) {
        self.tabBarControl.height = [_delegate rootTerminalViewHeightOfTabBar:self];
    }

    _backgroundImage.frame = self.bounds;
    [self layoutWorkspaceRail];
    [self layoutWorkspaceSidecar];
    [self layoutWindowPaneDecorations];

    // The tab view frame (calculated below) is based on the toolbelt's width. If the toolbelt is
    // too big for the current window size, you could end up with a negative-width tab view frame.
    if (_shouldShowToolbelt) {
        [self constrainToolbeltWidth];
    }
    _tabViewFrameReduced = NO;
    if (![self tabBarShouldBeVisible]) {
        [self layoutSubviewsWithHiddenTabBarForWindow:thisWindow];
    } else {
        [self layoutSubviewsWithVisibleTabBarForWindow:thisWindow inlineToolbelt:showToolbeltInline];
    }
    self.workspaceRailView.contentTopInset = [self workspaceRailContentTopInset];
    if (@available(macOS 12.0, *)) {
        const CGFloat notchHeight = [self notchInset];
        _notchMask.hidden = (notchHeight == 0);
        _notchMask.frame = NSMakeRect(0, NSHeight(self.bounds) - notchHeight, NSWidth(self.bounds), notchHeight);
    }

    if (showToolbeltInline) {
        [self updateToolbeltFrameForWindow:thisWindow];
    }

    // Update the tab style.
    [self.tabBarControl setDisableTabClose:!iTermAdvancedSettingsModel.tabCloseButtonsAlwaysVisible];
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const iTermPreferencesTabStyle tabStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    const BOOL minimalCompatibleTopTabs = (tabPosition == PSMTab_TopTab &&
                                           (tabStyle == TAB_STYLE_MINIMAL || tabStyle == TAB_STYLE_COMPACT));
    if (minimalCompatibleTopTabs) {
        [self.tabBarControl setCellMinWidth:76];
    } else if ([iTermPreferences boolForKey:kPreferenceKeyHideTabNumber]) {
        [self.tabBarControl setCellMinWidth:[iTermAdvancedSettingsModel minCompactTabWidth]];
    } else {
        [self.tabBarControl setCellMinWidth:[iTermAdvancedSettingsModel minTabWidth]];
    }
    [self.tabBarControl setSizeCellsToFit:[iTermAdvancedSettingsModel useUnevenTabs]];
    [self.tabBarControl setStretchCellsToFit:(!minimalCompatibleTopTabs &&
                                              [iTermPreferences boolForKey:kPreferenceKeyStretchTabsToFillBar])];
    [self.tabBarControl setCellOptimumWidth:(minimalCompatibleTopTabs ? 118 : [iTermAdvancedSettingsModel optimumTabWidth])];
    [self.tabBarControl setPinnedTabWidth:[iTermAdvancedSettingsModel pinnedTabWidth]];
    self.tabBarControl.smartTruncation = [iTermAdvancedSettingsModel tabTitlesUseSmartTruncation];

    DLog(@"repositionWidgets - redraw view");
    // Note: this used to call setNeedsDisplay on each session in the current tab.
    [self setNeedsDisplay:YES];

    DLog(@"repositionWidgets - update tab bar");
    if (!_tabBarControlOnLoan) {
        [self.tabBarControl updateFlashing];
    }
    [self layoutWorkspaceMarkdownPreview];
    [self assertFloatingChromeZOrder];
    DLog(@"After:\n%@", [self iterm_recursiveDescription]);
    [self.delegate rootTerminalViewDidLayoutSubviews];
}

// The titlebar overlay must float above everything laid out earlier in this
// pass (rail, sidecar chrome, terminal), and the two floating toggle buttons
// must in turn stay clickable above the overlay while it is revealed —
// otherwise a hover would occlude them and a collapsed rail could never be
// re-expanded from the top-left.
- (void)assertFloatingChromeZOrder {
    if (!_titlebarOverlayView || _titlebarOverlayView.isHidden) {
        return;
    }
    [self addSubview:_titlebarOverlayView positioned:NSWindowAbove relativeTo:nil];
    if (_workspaceRailRevealButton.superview == self) {
        [self addSubview:_workspaceRailRevealButton positioned:NSWindowAbove relativeTo:nil];
    }
    if (_workspaceSidecarToggleButton.superview == self) {
        [self addSubview:_workspaceSidecarToggleButton positioned:NSWindowAbove relativeTo:nil];
    }
}

- (CGFloat)minimumTabBarWidth {
    const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    switch (preferredStyle) {
        case TAB_STYLE_DARK:
        case TAB_STYLE_LIGHT:
        case TAB_STYLE_AUTOMATIC:
        case TAB_STYLE_DARK_HIGH_CONTRAST:
        case TAB_STYLE_LIGHT_HIGH_CONTRAST:
            return 50;
        case TAB_STYLE_MINIMAL:
        case TAB_STYLE_COMPACT:
            return 114;
    }
    assert(NO);
}

- (CGFloat)leftTabBarWidthForPreferredWidth:(CGFloat)preferredWidth contentWidth:(CGFloat)contentWidth {
    const CGFloat minimumWidth = [self minimumTabBarWidth];
    const CGFloat maximumWidth = MAX(1, contentWidth - [iTermPreferences intForKey:kPreferenceKeySideMargins] * 2 - 10);
    return MAX(MIN(maximumWidth, preferredWidth), minimumWidth);
}

- (CGFloat)leftTabBarWidthForPreferredWidth:(CGFloat)preferredWidth {
    return [self leftTabBarWidthForPreferredWidth:preferredWidth contentWidth:self.bounds.size.width];
}

- (void)setLeftTabBarWidthFromPreferredWidth {
    _leftTabBarWidth = [self leftTabBarWidthForPreferredWidth:_leftTabBarPreferredWidth];
}

- (void)willShowTabBar {
    _leftTabBarWidth = [self leftTabBarWidthForPreferredWidth:_leftTabBarPreferredWidth
                                                 contentWidth:self.bounds.size.width];
}

#pragma mark - Status Bar Layout

- (NSRect)frameForStatusBarInContainingFrame:(NSRect)containingFrame {
    switch ([iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition]) {
        case iTermStatusBarPositionTop:
            return NSMakeRect(NSMinX(containingFrame),
                              NSMaxY(containingFrame) - iTermGetStatusBarHeight(),
                              NSWidth(containingFrame),
                              iTermGetStatusBarHeight());

        case iTermStatusBarPositionBottom:
            return NSMakeRect(NSMinX(containingFrame),
                              NSMinY(containingFrame),
                              NSWidth(containingFrame),
                              iTermGetStatusBarHeight());
    }
    return NSZeroRect;
}

- (NSAutoresizingMaskOptions)statusBarContainerAutoresizingMask {
    switch ([iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition]) {
        case iTermStatusBarPositionTop:
            return NSViewWidthSizable | NSViewMinYMargin;

        case iTermStatusBarPositionBottom:
            return NSViewWidthSizable | NSViewMaxYMargin;
    }

    return NSViewWidthSizable | NSViewMinYMargin;
}

- (void)updateDecorationHeightsForStatusBar:(iTermDecorationHeights *)decorationHeights {
    switch ([iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition]) {
        case iTermStatusBarPositionTop: {
            decorationHeights->top += iTermGetStatusBarHeight();
            break;
        }
        case iTermStatusBarPositionBottom:
            decorationHeights->bottom += iTermGetStatusBarHeight();
            break;
    }
}

- (void)layoutIfStatusBarChanged {
    iTermStatusBarViewController *statusBarViewController = [_delegate rootTerminalViewSharedStatusBarViewController];
    if (statusBarViewController != _statusBarViewController ||
        _statusBarViewController.view != statusBarViewController.view ||
        statusBarViewController.view.superview != _statusBarContainer) {
        [self layoutSubviews];
    }
}

- (void)layoutStatusBar:(iTermDecorationHeights *)decorationHeights
                 window:(NSWindow *)thisWindow
                  frame:(NSRect)containingFrame {
    iTermStatusBarViewController *statusBarViewController = [_delegate rootTerminalViewSharedStatusBarViewController];
    NSRect statusBarFrame = [self frameForStatusBarInContainingFrame:containingFrame];
    if (statusBarViewController) {
        [self updateDecorationHeightsForStatusBar:decorationHeights];
    }
    if (_statusBarViewController.view != statusBarViewController.view ||
        _statusBarViewController.view.superview != _statusBarContainer) {
        if (!_statusBarContainer) {
            _statusBarContainer = [[iTermGenericStatusBarContainer alloc] initWithFrame:statusBarFrame];
            _statusBarContainer.autoresizesSubviews = YES;
            _statusBarContainer.delegate = self;
            NSInteger index = [self.subviews indexOfObject:_stoplightHotbox];
            if (index == NSNotFound) {
                [self addSubview:_statusBarContainer];
            } else {
                [self insertSubview:_statusBarContainer atIndex:index];
            }
        }
        if (_statusBarViewController.view.superview == _statusBarContainer) {
            [_statusBarViewController.view removeFromSuperview];
        }
        if (statusBarViewController.view.superview != _statusBarContainer) {
            [_statusBarContainer addSubview:statusBarViewController.view];
            statusBarViewController.view.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);
            statusBarViewController.view.frame = _statusBarContainer.bounds;
        }
    }
    _statusBarContainer.autoresizingMask = [self statusBarContainerAutoresizingMask];
    _statusBarContainer.hidden = (statusBarViewController == nil);
    _statusBarViewController = statusBarViewController;
    _statusBarContainer.frame = statusBarFrame;
}

/// Layout status bar using pre-calculated outputs from iTermLayoutCalculator.
/// This is the new path that uses the calculator outputs directly.
- (void)layoutStatusBarWithOutputs:(iTermLayoutOutputs)outputs
                            window:(NSWindow *)thisWindow {
    iTermStatusBarViewController *statusBarViewController = [_delegate rootTerminalViewSharedStatusBarViewController];
    NSRect statusBarFrame = [self frameByApplyingWorkspaceChromeToFrame:outputs.statusBarFrame];

    if (_statusBarViewController.view != statusBarViewController.view ||
        _statusBarViewController.view.superview != _statusBarContainer) {
        if (!_statusBarContainer) {
            _statusBarContainer = [[iTermGenericStatusBarContainer alloc] initWithFrame:statusBarFrame];
            _statusBarContainer.autoresizesSubviews = YES;
            _statusBarContainer.delegate = self;
            NSInteger index = [self.subviews indexOfObject:_stoplightHotbox];
            if (index == NSNotFound) {
                [self addSubview:_statusBarContainer];
            } else {
                [self insertSubview:_statusBarContainer atIndex:index];
            }
        }
        if (_statusBarViewController.view.superview == _statusBarContainer) {
            [_statusBarViewController.view removeFromSuperview];
        }
        if (statusBarViewController.view.superview != _statusBarContainer) {
            [_statusBarContainer addSubview:statusBarViewController.view];
            statusBarViewController.view.autoresizingMask = (NSViewWidthSizable | NSViewHeightSizable);
            statusBarViewController.view.frame = _statusBarContainer.bounds;
        }
    }
    _statusBarContainer.autoresizingMask = [self statusBarContainerAutoresizingMask];
    _statusBarContainer.hidden = (statusBarViewController == nil);
    _statusBarViewController = statusBarViewController;
    _statusBarContainer.frame = statusBarFrame;
}

#pragma mark - iTermTabBarControlViewDelegate

- (BOOL)iTermTabBarShouldFlashAutomatically {
    if (_tabBarControlOnLoan) {
        return NO;
    }
    return [_delegate iTermTabBarShouldFlashAutomatically];
}

- (void)iTermTabBarWillBeginFlash {
    [_delegate iTermTabBarWillBeginFlash];
}

- (void)iTermTabBarDidFinishFlash {
    [_delegate iTermTabBarDidFinishFlash];
}

- (BOOL)iTermTabBarWindowIsFullScreen {
    return [_delegate iTermTabBarWindowIsFullScreen];
}

- (BOOL)iTermTabBarCanDragWindow {
    return [_delegate iTermTabBarCanDragWindow];
}

- (void)iTermTabBarDidUpdateProgressBars {
    if ([_delegate respondsToSelector:@selector(iTermTabBarDidUpdateProgressBars)]) {
        [_delegate iTermTabBarDidUpdateProgressBars];
    }
}

- (BOOL)iTermTabBarShouldHideBacking {
    const iTermPreferencesTabStyle preferredStyle = [iTermPreferences intForKey:kPreferenceKeyTabStyle];
    if (preferredStyle != TAB_STYLE_MINIMAL) {
        return YES;
    }
    BOOL isTop = NO;
    switch ([iTermPreferences intForKey:kPreferenceKeyTabPosition]) {
        case PSMTab_BottomTab:
        case PSMTab_LeftTab:
        case PSMTab_RightTab:
            return YES;

        case PSMTab_TopTab:
            isTop = YES;
            break;
    }
    if ([_delegate lionFullScreen] || [_delegate enteringLionFullscreen]) {
        if (isTop) {
            if ([iTermPreferences boolForKey:kPreferenceKeyFlashTabBarInFullscreen]) {
                return YES;
            }
            if (![self tabBarShouldBeVisible] && !_tabBarControlOnLoan) {
                // Code path taken big Big Sur workaround for issue #9199
                return YES;
            }
        } else {
            return NO;
        }
    }

    return YES;
}

#pragma mark - iTermDragHandleViewDelegate

// For the left-side or right-side tab bar.
- (CGFloat)dragHandleView:(iTermDragHandleView *)dragHandle didMoveBy:(CGFloat)delta {
    CGFloat originalValue = _leftTabBarPreferredWidth;
    const BOOL isRight = ([iTermPreferences intForKey:kPreferenceKeyTabPosition] == PSMTab_RightTab);
    const CGFloat signedDelta = isRight ? -delta : delta;
    _leftTabBarPreferredWidth = round([self leftTabBarWidthForPreferredWidth:_leftTabBarPreferredWidth + signedDelta]);
    [self layoutSubviews];  // This may modify _leftTabBarWidth if it's too big or too small.
    [[iTermUserDefaults userDefaults] setDouble:_leftTabBarPreferredWidth
                                              forKey:kPreferenceKeyLeftTabBarWidth];
    // Return the handle's actual movement in window coordinates. For the
    // right-side tab bar the handle is on the bar's left edge, so it moves
    // opposite to the width change.
    const CGFloat widthChange = _leftTabBarPreferredWidth - originalValue;
    return isRight ? -widthChange : widthChange;
}

- (void)dragHandleViewDidFinishMoving:(iTermDragHandleView *)dragHandle {
    [_delegate rootTerminalViewDidResizeContentArea];
}

#pragma mark - iTermStoplightHotboxDelegate

- (void)stoplightHotboxMouseExit {
    [NSView animateWithDuration:0.25
                     animations:^{
                         self->_stoplightHotbox.animator.alphaValue = 0;
                         self->_standardWindowButtonsView.animator.alphaValue = 0;
                     }
                     completion:^(BOOL finished) {
                         if (!finished) {
                             return;
                         }
                     }];
}

- (BOOL)shouldRevealHotbox {
    if ([[iTermApplication sharedApplication] it_modifierFlags] & NSEventModifierFlagCommand) {
        return NO;
    }
    if (!self.window.isKeyWindow) {
        return YES;
    }
    if (!NSApp.isActive) {
        return YES;
    }
    NSView *firstResponder = [NSView castFrom:self.window.firstResponder];
    if (!firstResponder) {
        return YES;
    }
    const NSRect firstResponderFrame = [firstResponder convertRect:firstResponder.bounds toView:nil];
    const NSRect hotboxFrame = [_stoplightHotbox convertRect:_stoplightHotbox.bounds toView:nil];
    if (!NSIntersectsRect(firstResponderFrame, hotboxFrame)) {
        return YES;
    }
    if (![firstResponder respondsToSelector:@selector(delegate)]) {
        return YES;
    }
    id delegate = [(id)firstResponder delegate];
    if (![delegate conformsToProtocol:@protocol(iTermHotboxSuppressing)]) {
        return YES;
    }
    id<iTermHotboxSuppressing> suppressing = delegate;
    return ![suppressing supressesHotbox];
}

- (BOOL)stoplightHotboxMouseEnter {
    if (![self shouldRevealHotbox]) {
        return NO;
    }

    [_stoplightHotbox setNeedsDisplay:YES];
    _stoplightHotbox.alphaValue = 0;
    _standardWindowButtonsView.alphaValue = 0;
    [NSView animateWithDuration:0.25
                     animations:^{
                         self->_stoplightHotbox.animator.alphaValue = 1;
                         self->_standardWindowButtonsView.animator.alphaValue = 1;
                     }
                     completion:nil];
    return YES;
}

- (NSColor *)stoplightHotboxColor {
    return [NSColor windowBackgroundColor];
}

- (NSColor *)stoplightHotboxOutlineColor {
    return [NSColor grayColor];
}

- (BOOL)stoplightHotboxCanDrag {
    return ([self.delegate iTermTabBarCanDragWindow] &&
            ![self.delegate iTermTabBarWindowIsFullScreen]);
}

#pragma mark - iTermTitlebarOverlayViewDelegate

- (NSColor *)titlebarOverlayBackgroundColor {
    return [_delegate rootTerminalViewTabBarBackgroundColorIgnoringTabColor:NO];
}

// Same policy as shouldRevealHotbox, tested against the overlay's strip: never
// while ⌘ is held (⌘-drag in top rows), always for non-key/inactive windows,
// and defer to a hotbox-suppressing first responder (e.g. the mini search
// field) that overlaps the strip.
- (BOOL)titlebarOverlayShouldReveal {
    if ([[iTermApplication sharedApplication] it_modifierFlags] & NSEventModifierFlagCommand) {
        return NO;
    }
    if (!self.window.isKeyWindow) {
        return YES;
    }
    if (!NSApp.isActive) {
        return YES;
    }
    NSView *firstResponder = [NSView castFrom:self.window.firstResponder];
    if (!firstResponder) {
        return YES;
    }
    const NSRect firstResponderFrame = [firstResponder convertRect:firstResponder.bounds toView:nil];
    const NSRect overlayFrame = [_titlebarOverlayView convertRect:_titlebarOverlayView.bounds toView:nil];
    if (!NSIntersectsRect(firstResponderFrame, overlayFrame)) {
        return YES;
    }
    if (![firstResponder respondsToSelector:@selector(delegate)]) {
        return YES;
    }
    id delegate = [(id)firstResponder delegate];
    if (![delegate conformsToProtocol:@protocol(iTermHotboxSuppressing)]) {
        return YES;
    }
    id<iTermHotboxSuppressing> suppressing = delegate;
    return ![suppressing supressesHotbox];
}

- (BOOL)titlebarOverlayCanDragWindow {
    return ([self.delegate iTermTabBarCanDragWindow] &&
            ![self.delegate iTermTabBarWindowIsFullScreen]);
}

#pragma mark - iTermGenericStatusBarContainer

- (NSColor *)genericStatusBarContainerBackgroundColor {
    return [self.delegate rootTerminalViewTabBarBackgroundColorIgnoringTabColor:YES];
}

@end

BOOL PSMShouldExtendTransparencyIntoMinimalTabBar(void) {
    if (@available(macOS 10.16, *)) { } else {
        return NO;
    }
    switch ([iTermPreferences intForKey:kPreferenceKeyTabStyle]) {
        case TAB_STYLE_MINIMAL:
        case TAB_STYLE_COMPACT:
            return YES;

        case TAB_STYLE_AUTOMATIC:
        case TAB_STYLE_LIGHT:
        case TAB_STYLE_LIGHT_HIGH_CONTRAST:
        case TAB_STYLE_DARK:
        case TAB_STYLE_DARK_HIGH_CONTRAST:
            return NO;
    }
    return NO;
}
