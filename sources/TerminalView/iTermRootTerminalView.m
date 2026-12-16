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
#import "iTermWorkspaceChromeMetrics.h"
#import "iTermWorkspacePairedTheme.h"
#import "iTermWorkspaceMainHeaderView.h"
#import "NSColor+iTerm.h"
#import "NSEvent+iTerm.h"
#import "NSFileManager+iTerm.h"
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
#import "iTermWorkspaceArtifact.h"
#import "iTermWindowSizeView.h"
#import "iTermWorkspaceRailView.h"
#import "iTermWorkspaceFilesTreeView.h"
#import "iTermWorkspaceFilesTreeModel.h"
#import "iTermWorkspaceFileViewerView.h"

#import <QuartzCore/QuartzCore.h>
#import <Vision/Vision.h>
#import <WebKit/WebKit.h>
#import "iTermWeakScriptMessageHandler.h"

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
static const CGFloat kWorkspaceRailDefaultWidth = 240;
static const CGFloat kWorkspaceRailMinimumWidth = 180;
static const CGFloat kWorkspaceRailMaximumWidth = 360;
static const CGFloat kWorkspaceRailCompactWidth = 44;
static const CGFloat kWorkspaceFilesTreeDefaultWidth = 240;
static const CGFloat kWorkspaceFilesTreeMinimumWidth = 160;
static const CGFloat kWorkspaceFilesTreeMaximumWidth = 560;
static NSString *const iTermWorkspaceFilesTreeWidthPreferenceKey = @"NoSyncWorkspaceFilesTreeWidth";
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
// Artifact cards: two comfortable text lines + card padding, with a gap
// between stacked cards so each reads as its own admittable object.
static const CGFloat kWorkspaceSidecarArtifactCardHeight = 56;
static const CGFloat kWorkspaceSidecarArtifactCardGap = 8;
static const CGFloat kWorkspaceSidecarAppleTVButtonWidth = 40;
static NSString *const iTermWorkspaceSidecarAppleTVButtonTitle = @" tv";
static NSString *const iTermWorkspaceDesignLabMessageHandlerName = @"aurelianDesignLab";

static BOOL iTermWorkspaceSidecarPathIsHTMLFile(NSString *path) {
    NSString *extension = path.pathExtension.lowercaseString;
    return [extension isEqualToString:@"html"] || [extension isEqualToString:@"htm"];
}

// Warm brass accent, shared by the Stale gate color and the Re-admit button tint.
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
static NSString *const iTermWorkspaceRailWidthPreferenceKey = @"NoSyncWorkspaceRailWidth";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";

static BOOL iTermWorkspaceChromeThemeIsValid(NSString *theme) {
    return [theme isEqualToString:iTermWorkspaceChromeThemeAuto] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight] ||
           [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark] ||
           iTermWorkspaceThemeIsPaired(theme) ||
           iTermWorkspaceThemeIsSumi(theme);
}

// Unset or unknown, the chrome wears Sumi, the default.
static NSString *iTermWorkspaceChromeCurrentTheme(void) {
    NSString *theme = [[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceChromeThemePreferenceKey];
    if (iTermWorkspaceChromeThemeIsValid(theme)) {
        return theme;
    }
    return iTermWorkspaceThemeSumi;
}

static BOOL iTermWorkspaceMainViewThemeIsValid(NSString *theme) {
    return [theme isEqualToString:iTermWorkspaceMainViewThemePaper] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeWhite] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemePorcelain] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeMercury] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeSilver] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
           [theme isEqualToString:iTermWorkspaceMainViewThemeBlack] ||
           iTermWorkspaceThemeIsPaired(theme);
}

// The main view follows the Appearance unless a terminal theme was chosen
// (iTermWorkspacePairedTheme.h).
static NSString *iTermWorkspaceMainViewCurrentTheme(void) {
    return iTermWorkspaceMainViewResolvedTheme();
}

// The shared Transparency rule (iTermWorkspaceChromeMetrics).

// The chrome's alpha in the window the view sits in (none in full screen).
static CGFloat iTermWorkspaceAlphaForBaseAlpha(NSView *view, CGFloat baseAlpha) {
    return iTermWorkspaceChromeAlphaForWindow(baseAlpha, view.window);
}

static NSAppearance *iTermWorkspaceChromeAppearanceForCurrentTheme(void) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark] ||
        iTermWorkspaceThemeIsPaired(theme)) {
        return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight] ||
        iTermWorkspaceThemeIsSumi(theme)) {
        return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    }
    return nil;
}

static BOOL iTermWorkspaceChromeUsesLightThemeForView(NSView *view) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceChromeThemeDark] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark] ||
        iTermWorkspaceThemeIsPaired(theme)) {
        return NO;
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeLight] ||
        [theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight] ||
        iTermWorkspaceThemeIsSumi(theme)) {
        return YES;
    }
    return !(view.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
}

static NSAppearance *iTermWorkspaceMainViewAppearanceForCurrentTheme(void) {
    NSString *theme = iTermWorkspaceMainViewCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
        [theme isEqualToString:iTermWorkspaceMainViewThemeBlack] ||
        iTermWorkspaceThemeIsPaired(theme)) {
        return [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    }
    return [NSAppearance appearanceNamed:NSAppearanceNameAqua];
}

static BOOL iTermWorkspaceMainViewUsesLightThemeForView(NSView *view) {
    NSString *theme = iTermWorkspaceMainViewCurrentTheme();
    if ([theme isEqualToString:iTermWorkspaceMainViewThemeTungsten] ||
        [theme isEqualToString:iTermWorkspaceMainViewThemeBlack] ||
        iTermWorkspaceThemeIsPaired(theme)) {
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
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeRailColor(theme, alpha);
    }
    if (iTermWorkspaceThemeIsSumi(theme)) {
        return iTermWorkspaceSumiRailColor(alpha);
    }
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
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeGroundColor(theme, alpha);
    }
    if ([theme isEqualToString:iTermWorkspaceMainViewThemePaper]) {
        return iTermWorkspaceSumiPaperColor(alpha);
    }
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

// Design Lab theme bridge: emit chrome colors as CSS-ready strings for the panel.
static NSString *iTermDesignLabHexFromColor(NSColor *color) {
    NSColor *c = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace] ?: color;
    int r = (int)round(c.redComponent * 255.0);
    int g = (int)round(c.greenComponent * 255.0);
    int b = (int)round(c.blueComponent * 255.0);
    return [NSString stringWithFormat:@"#%02x%02x%02x", r, g, b];
}

static NSString *iTermDesignLabRGBAFromColor(NSColor *color, CGFloat alpha) {
    NSColor *c = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace] ?: color;
    int r = (int)round(c.redComponent * 255.0);
    int g = (int)round(c.greenComponent * 255.0);
    int b = (int)round(c.blueComponent * 255.0);
    return [NSString stringWithFormat:@"rgba(%d, %d, %d, %.2f)", r, g, b, alpha];
}

static NSColor *iTermWorkspaceChromePreviewBackgroundColorForView(NSView *view) {
    return iTermWorkspaceMainViewBackgroundColorForView(view, iTermWorkspaceAlphaForBaseAlpha(view, iTermWorkspaceMainViewUsesLightThemeForView(view) ? 0.985 : 0.97));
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
// A file preview started or ended: the sidecar's own hide button shows or hides.
- (void)workspaceSidecarViewDidChangeFilePreview:(iTermWorkspaceSidecarView *)sidecarView;
// Context panel Artifact admit/revoke. Digest is the artifact's currentDigest
// at the moment of the click, so the approval binds to an exact version.
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestAdmitArtifactWithIdentifier:(NSString *)identifier
                       digest:(NSString *)digest;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestRevokeArtifactWithIdentifier:(NSString *)identifier;
- (void)workspaceSidecarViewDidRequestImportWorkRecord:(iTermWorkspaceSidecarView *)sidecarView;
- (void)workspaceSidecarViewDidRequestResetWorkRecord:(iTermWorkspaceSidecarView *)sidecarView;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestRunWorkspaceScript:(NSString *)kind;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestPromptCompanion:(NSString *)kind;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestSaveWorkspaceScript:(NSString *)kind
                    body:(NSString *)body;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
           didSelectWorkID:(NSString *)workID;
- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
    didRequestInspectLocator:(NSString *)locator;
@end

@protocol iTermWorkspaceRailIconStripViewDelegate;
@class iTermWorkspaceRailIconStripView;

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
    iTermSessionLibraryViewDelegate,
    iTermCreateBriefViewDelegate,
    iTermWorkspaceSettingsViewDelegate,
    iTermWorkspaceRailSettingsDelegate,
    iTermWorkspaceMarkdownPreviewViewDelegate,
    iTermWorkspaceRailIconStripViewDelegate,
    iTermWorkspaceFilesTreeViewDelegate,
    iTermWorkspaceFileViewerViewDelegate,
    iTermWorkspaceMainHeaderViewDelegate>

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
@property(nonatomic, strong) iTermWorkspaceRailIconStripView *workspaceRailIconStrip;
@property(nonatomic, strong) iTermWorkspaceFilesTreeView *workspaceFilesTreeView;
@property(nonatomic) CGFloat workspaceFilesTreePreferredWidth;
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

static NSString *const iTermWorkspaceSidecarMenuActionOpenSourceFolder = @"openSourceFolder";

@protocol iTermWorkspaceRailIconStripViewDelegate;
@class iTermWorkspaceRailIconStripView;

@interface iTermWorkspaceFloatingSidecarToggleButton : NSButton
@property(nonatomic) BOOL drawsFloatingChip;
// The thin edge-panel glyph (outline plus a divider on the panel's side),
// drawn directly so its ink can follow the surface the button sits on.
@property(nonatomic) BOOL drawsPanelGlyph;
@property(nonatomic) BOOL panelOnLeadingEdge;
@property(nonatomic, strong) NSColor *glyphColor;
@end

@implementation iTermWorkspaceFloatingSidecarToggleButton

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.bordered = NO;
        _drawsFloatingChip = YES;
    }
    return self;
}

// These buttons float directly over arbitrary terminal content — the reveal
// button sits at the top-left, exactly where a shell prompt begins once the
// rail is collapsed and the overlay conversion stopped reserving that space.
// A bare image-only NSButton has no backing, so its glyph visually merges
// with whatever text happens to be underneath. Paint an opaque chip first so
// the icon always reads as a floating control, never as a mark on the prompt.
// The right-hand sidecar toggle skips the chip: it sits in empty chrome, not
// over a prompt, and the card reads as extra furniture.
- (void)setGlyphColor:(NSColor *)glyphColor {
    if ([_glyphColor isEqual:glyphColor]) {
        return;
    }
    _glyphColor = glyphColor;
    [self setNeedsDisplay:YES];
}

- (void)drawPanelGlyph {
    // ph--sidebar-simple-thin geometry on a 12pt grid, centered.
    const NSRect glyph = NSMakeRect(round(NSMidX(self.bounds) - 6), round(NSMidY(self.bounds) - 6), 12, 12);
    const NSRect outlineRect = NSMakeRect(NSMinX(glyph) + 1.3125, NSMinY(glyph) + 2.0625, 9.375, 7.875);
    const CGFloat panelWidth = 2.625;
    NSColor *ink = self.glyphColor ?: [NSColor colorWithWhite:0.5 alpha:0.9];
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect xRadius:0.6 yRadius:0.6];
    [ink setStroke];
    outline.lineWidth = 0.7;
    [outline stroke];
    const CGFloat dividerX = self.panelOnLeadingEdge ? NSMinX(outlineRect) + panelWidth : NSMaxX(outlineRect) - panelWidth;
    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(dividerX, NSMinY(outlineRect))];
    [divider lineToPoint:NSMakePoint(dividerX, NSMaxY(outlineRect))];
    divider.lineWidth = 0.7;
    [divider stroke];
}

- (void)drawRect:(NSRect)dirtyRect {
    if (self.drawsPanelGlyph) {
        [self drawPanelGlyph];
        return;
    }
    if (self.drawsFloatingChip) {
        NSBezierPath *chip = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:7 yRadius:7];
        [iTermWorkspaceMainViewBackgroundColorForView(self, iTermWorkspaceChromeBaseAlphaForView(self)) setFill];
        [chip fill];
        const BOOL lightTheme = iTermWorkspaceMainViewUsesLightThemeForView(self);
        [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:(lightTheme ? 0.10 : 0.14)] setStroke];
        chip.lineWidth = 0.8;
        [chip stroke];
    }
    [super drawRect:dirtyRect];
}

@end

// One device pixel marking where the sidebar ends, full height. It never takes
// a click: the rail's resize handle straddles the same edge.
@interface iTermWorkspaceEdgeHairlineView : NSView
@property(nonatomic, strong) NSColor *color;
@end

@implementation iTermWorkspaceEdgeHairlineView

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
    }
    return self;
}

- (void)setColor:(NSColor *)color {
    _color = color;
    self.layer.backgroundColor = color.CGColor;
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    self.layer.backgroundColor = self.color.CGColor;
}

- (NSView *)hitTest:(NSPoint)point {
    return nil;
}

@end

// The sheet round the terminal well while the window is see-through: a shape
// filling the terminal's space minus the well (layoutWorkspaceTerminalWell).
// It is decoration, so it never takes a click.
@interface iTermWorkspaceTerminalMarginView : NSView
@property(nonatomic, readonly) CAShapeLayer *shapeLayer;
@end

@implementation iTermWorkspaceTerminalMarginView

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        _shapeLayer = [CAShapeLayer layer];
        _shapeLayer.fillRule = kCAFillRuleEvenOdd;
        [self.layer addSublayer:_shapeLayer];
    }
    return self;
}

- (NSView *)hitTest:(NSPoint)point {
    return nil;
}

@end

// Compact left rail: Obsidian-style full-height icon strip. Destinations are
// Aurelian's (Workspace / Operator / Plugins), not a tool clone; Create opens
// the brief.
@protocol iTermWorkspaceRailIconStripViewDelegate<NSObject>
- (void)railIconStripDidRequestExpand:(NSView *)strip;
- (void)railIconStrip:(NSView *)strip didSelectFacet:(NSString *)facet;
- (void)railIconStripDidRequestCreate:(NSView *)strip;
- (BOOL)railIconStripCreateVisible:(NSView *)strip;
- (void)railIconStripDidSelectPlugins:(NSView *)strip;
- (void)railIconStripDidRequestFiles:(NSView *)strip;
- (void)railIconStripDidRequestSettings:(NSView *)strip fromButton:(NSButton *)button;
- (NSImage *)railIconStrip:(NSView *)strip imageForKey:(NSString *)key selected:(BOOL)selected;
- (BOOL)railIconStripPluginsSelected:(NSView *)strip;
- (NSString *)railIconStripSelectedFacet:(NSView *)strip;
@end

@interface iTermWorkspaceRailIconStripView : NSView
@property(nonatomic, weak) id<iTermWorkspaceRailIconStripViewDelegate> stripDelegate;
@property(nonatomic) CGFloat topInset;
- (void)reload;
@end

@implementation iTermWorkspaceRailIconStripView {
    NSButton *_expandButton;
    NSButton *_workspaceButton;
    NSButton *_operatorButton;
    NSButton *_createButton;
    NSButton *_pluginsButton;
    NSButton *_filesButton;
    NSButton *_settingsButton;
}

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.wantsLayer = YES;
        _expandButton = [self newStripButtonWithTooltip:@"Show Sidebar" action:@selector(expand:)];
        _workspaceButton = [self newStripButtonWithTooltip:@"Workspace" action:@selector(workspace:)];
        _operatorButton = [self newStripButtonWithTooltip:@"Operator" action:@selector(operator:)];
        _createButton = [self newStripButtonWithTooltip:@"Create" action:@selector(create:)];
        _pluginsButton = [self newStripButtonWithTooltip:@"Plugins" action:@selector(plugins:)];
        _filesButton = [self newStripButtonWithTooltip:@"Files" action:@selector(files:)];
        _settingsButton = [self newStripButtonWithTooltip:@"Appearance" action:@selector(settings:)];
    }
    return self;
}

- (NSButton *)newStripButtonWithTooltip:(NSString *)tooltip action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.imagePosition = NSImageOnly;
    button.title = @"";
    button.refusesFirstResponder = YES;
    button.toolTip = tooltip;
    button.target = self;
    button.action = action;
    [self addSubview:button];
    return button;
}

- (NSArray<NSButton *> *)stripButtons {
    return @[ _expandButton, _workspaceButton, _operatorButton, _createButton, _pluginsButton, _filesButton ];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self layoutStripButtons];
}

- (void)setTopInset:(CGFloat)topInset {
    _topInset = topInset;
    [self layoutStripButtons];
}

- (void)layoutStripButtons {
    const CGFloat hit = 32;
    if (NSWidth(self.bounds) < 8 || NSHeight(self.bounds) < hit) {
        return;
    }
    const CGFloat x = MAX(0, floor((NSWidth(self.bounds) - hit) / 2.0));
    CGFloat y = NSHeight(self.bounds) - _topInset - hit - 6;
    for (NSButton *button in [self stripButtons]) {
        button.hidden = NO;
        button.frame = NSMakeRect(x, y, hit, hit);
        y -= hit + 2;
    }
    _settingsButton.hidden = NO;
    _settingsButton.frame = NSMakeRect(x, 10, hit, hit);
}

- (void)drawRect:(NSRect)dirtyRect {
    const CGFloat alpha = iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self));
    [iTermWorkspaceChromeBackgroundColorForView(self, alpha) setFill];
    NSRectFill(self.bounds);

    const BOOL light = iTermWorkspaceChromeUsesLightThemeForView(self);
    const BOOL pluginsOn = [self.stripDelegate railIconStripPluginsSelected:self];
    const BOOL createOn = [self.stripDelegate railIconStripCreateVisible:self];
    NSString *facet = [self.stripDelegate railIconStripSelectedFacet:self] ?: @"workspace";
    NSButton *selectedButton = nil;
    if (createOn) {
        // The brief is what is in front while it is open.
        selectedButton = _createButton;
    } else if (pluginsOn) {
        selectedButton = _pluginsButton;
    } else if ([facet isEqualToString:@"operator"]) {
        selectedButton = _operatorButton;
    } else {
        selectedButton = _workspaceButton;
    }
    if (selectedButton) {
        NSRect wash = NSInsetRect(selectedButton.frame, 2, 2);
        NSBezierPath *pill = [NSBezierPath bezierPathWithRoundedRect:wash xRadius:7 yRadius:7];
        [[NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:(light ? 0.08 : 0.10)] setFill];
        [pill fill];
    }

    if (iTermWorkspaceChromeShowsHairlines()) {
        [[NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:(light ? 0.10 : 0.12)] setStroke];
        NSBezierPath *hairline = [NSBezierPath bezierPath];
        const CGFloat x = NSWidth(self.bounds) - 0.5;
        [hairline moveToPoint:NSMakePoint(x, 0)];
        [hairline lineToPoint:NSMakePoint(x, NSHeight(self.bounds))];
        hairline.lineWidth = 1;
        [hairline stroke];
    }
}

- (void)reload {
    const BOOL pluginsOn = [self.stripDelegate railIconStripPluginsSelected:self];
    const BOOL createOn = [self.stripDelegate railIconStripCreateVisible:self];
    NSString *facet = [self.stripDelegate railIconStripSelectedFacet:self] ?: @"workspace";
    const BOOL facetShown = !pluginsOn && !createOn;
    [self styleButton:_expandButton key:@"expand" selected:NO];
    [self styleButton:_workspaceButton key:@"workspace" selected:facetShown && [facet isEqualToString:@"workspace"]];
    [self styleButton:_operatorButton key:@"operator" selected:facetShown && [facet isEqualToString:@"operator"]];
    [self styleButton:_createButton key:@"create" selected:createOn];
    [self styleButton:_pluginsButton key:@"plugins" selected:pluginsOn];
    [self styleButton:_filesButton key:@"files" selected:NO];
    [self styleButton:_settingsButton key:@"settings" selected:NO];
    [self layoutStripButtons];
    [self setNeedsDisplay:YES];
}

- (void)styleButton:(NSButton *)button key:(NSString *)key selected:(BOOL)selected {
    button.image = [self.stripDelegate railIconStrip:self imageForKey:key selected:selected];
    button.imagePosition = NSImageOnly;
    button.title = @"";
    if (@available(macOS 10.14, *)) {
        const BOOL light = iTermWorkspaceChromeUsesLightThemeForView(self);
        button.contentTintColor = selected
            ? [NSColor colorWithCalibratedWhite:(light ? 0.12 : 1) alpha:(light ? 0.88 : 0.92)]
            : [NSColor colorWithCalibratedWhite:(light ? 0.12 : 1) alpha:(light ? 0.42 : 0.48)];
    }
}

- (void)expand:(id)sender {
    [self.stripDelegate railIconStripDidRequestExpand:self];
}

- (void)workspace:(id)sender {
    [self.stripDelegate railIconStrip:self didSelectFacet:@"workspace"];
}

- (void)operator:(id)sender {
    [self.stripDelegate railIconStrip:self didSelectFacet:@"operator"];
}

- (void)create:(id)sender {
    [self.stripDelegate railIconStripDidRequestCreate:self];
}

- (void)plugins:(id)sender {
    [self.stripDelegate railIconStripDidSelectPlugins:self];
}

- (void)files:(id)sender {
    [self.stripDelegate railIconStripDidRequestFiles:self];
}

- (void)settings:(id)sender {
    [self.stripDelegate railIconStripDidRequestSettings:self fromButton:_settingsButton];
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

// Thin overlay scrollbar for the sidecar lists. Overrides the system scroller
// width so it stays micro even when "Show scroll bars: Always" is set, draws a
// hairline knob with no visible track — matching the sidebar's quiet chrome.
@interface iTermWorkspaceSidecarMicroScroller : NSScroller
@end

@implementation iTermWorkspaceSidecarMicroScroller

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
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:0.28] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:thin
                                     xRadius:NSWidth(thin) / 2.0
                                     yRadius:NSWidth(thin) / 2.0] fill];
}

@end


@interface iTermWorkspaceSidecarArtifactStackView : NSView
@end

@implementation iTermWorkspaceSidecarArtifactStackView

- (BOOL)isFlipped {
    return YES;
}

@end

// One compact card per Artifact (the code-change working set, or a ledger
// doc). Owns two interactions — body click to expand into the trust ladder,
// and an Admit/Revoke button — so it hand-rolls hit-testing rather than
// leaning on NSControl's single target/action.
@class iTermWorkspaceSidecarArtifactRowView;
@protocol iTermWorkspaceSidecarArtifactRowViewDelegate<NSObject>
- (void)artifactRowViewDidClickBody:(iTermWorkspaceSidecarArtifactRowView *)row;
// The row already knows its own gate, so a single toggle covers both
// directions; the delegate reads row.artifact.gate to decide admit vs revoke.
- (void)artifactRowViewDidToggleAdmit:(iTermWorkspaceSidecarArtifactRowView *)row;
@end

static NSString *iTermWorkspaceArtifactKindGlyph(iTermWorkspaceArtifactKind kind) {
    switch (kind) {
        case iTermWorkspaceArtifactKindCodeChange: return @"arrow.triangle.branch";
        case iTermWorkspaceArtifactKindPlan: return @"checklist";
        case iTermWorkspaceArtifactKindDebug: return @"ladybug";
        case iTermWorkspaceArtifactKindLearn: return @"book";
        case iTermWorkspaceArtifactKindResearch: return @"magnifyingglass";
        case iTermWorkspaceArtifactKindLedgerOther: return @"text.alignleft";
    }
    return @"doc";
}

static NSString *iTermWorkspaceArtifactGateWord(iTermWorkspaceArtifactGate gate) {
    switch (gate) {
        case iTermWorkspaceArtifactGateLocked: return @"Not admitted";
        // Reserved: no evaluator exists in v1, so this word is currently unreachable
        // (-[iTermWorkspaceArtifact gate] never returns Blocked). Kept distinct from
        // "Not admitted" for when a future evaluator can actually fail a check.
        case iTermWorkspaceArtifactGateBlocked: return @"Blocked";
        case iTermWorkspaceArtifactGateStale: return @"Stale — re-admit";
        case iTermWorkspaceArtifactGateReady: return @"Admitted";
    }
    return @"";
}

static NSColor *iTermWorkspaceArtifactGateColor(iTermWorkspaceArtifactGate gate, BOOL lightTheme) {
    switch (gate) {
        case iTermWorkspaceArtifactGateLocked:
            return lightTheme ? [NSColor colorWithCalibratedWhite:0.42 alpha:0.85]
                              : [NSColor colorWithCalibratedWhite:0.72 alpha:0.85];
        // Reserved (see iTermWorkspaceArtifactGateWord); distinct red so a future
        // evaluator failure reads unambiguously worse than "just not admitted yet."
        case iTermWorkspaceArtifactGateBlocked:
            return lightTheme ? [NSColor colorWithCalibratedRed:0.66 green:0.28 blue:0.24 alpha:1.0]
                              : [NSColor colorWithCalibratedRed:0.84 green:0.46 blue:0.42 alpha:1.0];
        case iTermWorkspaceArtifactGateStale:
            return iTermSidecarFileRowBrass();
        case iTermWorkspaceArtifactGateReady:
            return lightTheme ? [NSColor colorWithCalibratedRed:0.24 green:0.52 blue:0.30 alpha:1.0]
                              : [NSColor colorWithCalibratedRed:0.52 green:0.78 blue:0.55 alpha:1.0];
    }
    return NSColor.secondaryLabelColor;
}

@interface iTermWorkspaceSidecarArtifactRowView : NSControl
@property(nonatomic, strong) iTermWorkspaceArtifact *artifact;
@property(nonatomic) BOOL rowExpanded;
@property(nonatomic, weak) id<iTermWorkspaceSidecarArtifactRowViewDelegate> rowDelegate;
@end

@implementation iTermWorkspaceSidecarArtifactRowView {
    NSButton *_admitButton;
    NSTrackingArea *_trackingArea;
    BOOL _hovered;
    BOOL _pressed;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _admitButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _admitButton.bezelStyle = NSBezelStyleRecessed;
        _admitButton.controlSize = NSControlSizeMini;
        _admitButton.font = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        _admitButton.refusesFirstResponder = YES;
        _admitButton.target = self;
        _admitButton.action = @selector(admitButtonDidClick:);
        [self addSubview:_admitButton];
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)setArtifact:(iTermWorkspaceArtifact *)artifact {
    _artifact = artifact;
    // The affordance is the state: Admit (locked) / Revoke (admitted, quiet) /
    // Re-admit (stale). The gate word never needs to repeat in the meta line.
    switch (artifact.gate) {
        case iTermWorkspaceArtifactGateReady:
            _admitButton.title = @"Revoke";
            _admitButton.contentTintColor = nil;
            break;
        case iTermWorkspaceArtifactGateStale:
            _admitButton.title = @"Re-admit";
            _admitButton.contentTintColor = iTermSidecarFileRowBrass();
            break;
        default:
            _admitButton.title = @"Admit";
            _admitButton.contentTintColor = nil;
            break;
    }
    [_admitButton sizeToFit];
    self.toolTip = [NSString stringWithFormat:@"%@\n%@ · %@ · not evaluated",
                    artifact.title ?: @"", artifact.digestShort, iTermWorkspaceArtifactGateWord(artifact.gate)];
    [self setNeedsDisplay:YES];
    [self setNeedsLayout:YES];
}

- (void)setRowExpanded:(BOOL)rowExpanded {
    _rowExpanded = rowExpanded;
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)admitButtonDidClick:(id)sender {
    [self.rowDelegate artifactRowViewDidToggleAdmit:self];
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
    _hovered = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseExited:(NSEvent *)event {
    _hovered = NO;
    _pressed = NO;
    [self setNeedsDisplay:YES];
}

- (void)mouseDown:(NSEvent *)event {
    _pressed = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event {
    const BOOL inside = _pressed && NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds);
    _pressed = NO;
    [self setNeedsDisplay:YES];
    if (inside) {
        [self.rowDelegate artifactRowViewDidClickBody:self];
    }
}

// Card padding: 12 horizontal, content spans two lines. The Admit/Re-admit
// affordance sits on the top (title) line; the quiet Revoke for an admitted
// artifact drops to the bottom (meta) line so the top line reads as a calm
// green confirmation. A code-change card reserves room for its chevron.
- (void)layout {
    [super layout];
    // Expanded, the Approved rung of the ladder owns admit/revoke, so the face
    // button steps aside — a single source of state and action.
    _admitButton.hidden = self.rowExpanded;
    const CGFloat cardRight = NSWidth(self.bounds) - 12;
    const CGFloat buttonWidth = MAX(52, NSWidth(_admitButton.frame));
    const CGFloat buttonHeight = 18;
    if (self.artifact.gate == iTermWorkspaceArtifactGateReady) {
        // Every card now carries a chevron on the meta line; reserve room for it.
        const CGFloat chevronReserve = 18;
        _admitButton.frame = NSMakeRect(cardRight - chevronReserve - buttonWidth,
                                        NSHeight(self.bounds) - 9 - buttonHeight,
                                        buttonWidth,
                                        buttonHeight);
    } else {
        _admitButton.frame = NSMakeRect(cardRight - buttonWidth, 9, buttonWidth, buttonHeight);
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const iTermWorkspaceArtifactGate gate = self.artifact.gate;

    // Card chrome — drawn here (not on a layer) because rows are rebuilt on
    // every rebuildArtifactRows and never visited by the theme refresh, so a
    // layer approach would need per-row theme plumbing. Fill recipe matches
    // the retired identity card: chrome background blended toward white/black.
    NSRect card = NSInsetRect(self.bounds, 0.5, 1);
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:card xRadius:12 yRadius:12];
    NSColor *chromeBackground = [iTermWorkspaceChromeBackgroundColorForView(self, 1.0)
                                    colorUsingColorSpace:NSColorSpace.genericRGBColorSpace];
    NSColor *cardBlendTarget = lightTheme ? NSColor.whiteColor : NSColor.blackColor;
    NSColor *cardFill = [chromeBackground blendedColorWithFraction:(lightTheme ? 0.34 : 0.14)
                                                           ofColor:cardBlendTarget] ?: chromeBackground;
    [cardFill setFill];
    [cardPath fill];
    if (_hovered || self.rowExpanded || _pressed) {
        const CGFloat wash = _pressed ? 0.06 : (self.rowExpanded ? 0.05 : 0.035);
        [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:wash] setFill];
        [cardPath fill];
    }
    NSColor *cardHairline = lightTheme
        ? [NSColor colorWithCalibratedWhite:0 alpha:0.09]
        : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.10];
    [cardHairline setStroke];
    cardPath.lineWidth = 0.5;
    [cardPath stroke];

    const CGFloat cardH = NSHeight(self.bounds);
    const CGFloat glyphSize = 15;
    const CGFloat glyphX = 12;
    const CGFloat textX = glyphX + glyphSize + 9;

    NSColor *glyphColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.22 alpha:0.68]
                                     : NSColor.secondaryLabelColor;
    [self drawSymbolNamed:iTermWorkspaceArtifactKindGlyph(self.artifact.kind)
                   inRect:NSMakeRect(glyphX, 10, glyphSize, glyphSize)
                    color:glyphColor
                pointSize:13
                   weight:NSFontWeightRegular];

    static NSParagraphStyle *truncStyle;
    static NSFont *titleFont;
    static NSFont *metaFont;
    static NSFont *stateFont;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.lineBreakMode = NSLineBreakByTruncatingTail;
        truncStyle = [ps copy];
        titleFont = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        metaFont = [NSFont monospacedSystemFontOfSize:9.5 weight:NSFontWeightRegular];
        stateFont = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    });

    // Collapsed, the face carries state: a calm green confirmation on the top
    // line, or the Admit/Re-admit affordance. Expanded, all of that moves into
    // the trust ladder below, so the face is just glyph + title + chevron.
    CGFloat titleRight = NSWidth(self.bounds) - 12;
    if (!self.rowExpanded) {
        if (gate == iTermWorkspaceArtifactGateReady) {
            NSColor *readyColor = iTermWorkspaceArtifactGateColor(iTermWorkspaceArtifactGateReady, lightTheme);
            NSDictionary *stateAttrs = @{ NSForegroundColorAttributeName: readyColor,
                                          NSFontAttributeName: stateFont };
            NSString *readyLabel = @"✓ Admitted";
            const CGFloat labelW = ceil([readyLabel sizeWithAttributes:stateAttrs].width);
            NSRect labelFrame = NSMakeRect(NSWidth(self.bounds) - 12 - labelW, 10, labelW, 16);
            [readyLabel drawInRect:labelFrame withAttributes:stateAttrs];
            titleRight = NSMinX(labelFrame) - 8;
        } else {
            titleRight = NSMinX(_admitButton.frame) - 8;
        }
    }

    NSDictionary *titleAttrs = @{
        NSForegroundColorAttributeName: NSColor.labelColor,
        NSFontAttributeName: titleFont,
        NSParagraphStyleAttributeName: truncStyle,
    };
    NSRect titleFrame = NSMakeRect(textX, 9, MAX(0, titleRight - textX), 17);
    [(self.artifact.title.length ? self.artifact.title : @"Untitled") drawInRect:titleFrame withAttributes:titleAttrs];

    // Chevron discloses the trust ladder — present on every card kind now.
    const CGFloat chevronSize = 11;
    NSRect chevronRect = NSMakeRect(NSWidth(self.bounds) - 12 - chevronSize, cardH - 22, chevronSize, chevronSize);
    [self drawSymbolNamed:(self.rowExpanded ? @"chevron.down" : @"chevron.right")
                   inRect:chevronRect
                    color:NSColor.tertiaryLabelColor
                pointSize:9
                   weight:NSFontWeightMedium];

    // Meta line lives only on the collapsed face; expanded, the ladder's
    // Produced rung carries the digest, so repeating it here would double up.
    if (!self.rowExpanded) {
        CGFloat metaRight = NSMinX(chevronRect) - 6;
        if (gate == iTermWorkspaceArtifactGateReady) {
            metaRight = MIN(metaRight, NSMinX(_admitButton.frame) - 8);
        }
        NSString *summary = self.artifact.summary.length ? self.artifact.summary : @"—";
        NSString *meta = [NSString stringWithFormat:@"%@ · %@ · not evaluated",
                          self.artifact.digestShort.length ? self.artifact.digestShort : @"………",
                          summary];
        NSDictionary *metaAttrs = @{
            NSForegroundColorAttributeName: NSColor.tertiaryLabelColor,
            NSFontAttributeName: metaFont,
            NSParagraphStyleAttributeName: truncStyle,
        };
        NSRect metaFrame = NSMakeRect(textX, cardH - 22, MAX(0, metaRight - textX), 13);
        [meta drawInRect:metaFrame withAttributes:metaAttrs];
    }
}

- (void)drawSymbolNamed:(NSString *)symbolName
                 inRect:(NSRect)rect
                  color:(NSColor *)color
              pointSize:(CGFloat)pointSize
                 weight:(NSFontWeight)weight {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                                weight:weight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSImage *tinted = [tintedImage imageTintedWithColor:color size:rect.size];
    [tinted drawInRect:rect
              fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver
              fraction:1
        respectFlipped:YES
                 hints:nil];
}

@end

// The trust ladder — the vertical spine of the Reviewable-Artifact System Map,
// restricted to the four stages Aurelian actually owns on disk. Shown in the
// detail pane when a card is expanded. Unlike artifact rows (rebuilt every
// -setArtifacts:), this is a single persistent subview, so it redraws against
// the current theme like the console reader does.
static const CGFloat kWorkspaceSidecarLadderRungHeight = 38;
static const CGFloat kWorkspaceSidecarLadderHeight = kWorkspaceSidecarLadderRungHeight * 4;

@interface iTermWorkspaceSidecarLadderView : NSView
@property(nonatomic, strong) iTermWorkspaceArtifact *artifact;
+ (CGFloat)ladderHeight;
- (void)setAdmitButtonTarget:(id)target action:(SEL)action;
@end

@implementation iTermWorkspaceSidecarLadderView {
    iTermWorkspaceArtifact *_artifact;
    NSButton *_admitButton;
}

+ (CGFloat)ladderHeight {
    return kWorkspaceSidecarLadderHeight;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _admitButton = [[NSButton alloc] initWithFrame:NSZeroRect];
        _admitButton.bezelStyle = NSBezelStyleRecessed;
        _admitButton.controlSize = NSControlSizeMini;
        _admitButton.font = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        _admitButton.refusesFirstResponder = YES;
        [self addSubview:_admitButton];
    }
    return self;
}

- (BOOL)isFlipped {
    return YES;
}

- (void)setAdmitButtonTarget:(id)target action:(SEL)action {
    _admitButton.target = target;
    _admitButton.action = action;
}

- (void)setArtifact:(iTermWorkspaceArtifact *)artifact {
    _artifact = artifact;
    switch (artifact.gate) {
        case iTermWorkspaceArtifactGateReady:
            _admitButton.title = @"Revoke";
            _admitButton.contentTintColor = nil;
            break;
        case iTermWorkspaceArtifactGateStale:
            _admitButton.title = @"Re-admit";
            _admitButton.contentTintColor = iTermSidecarFileRowBrass();
            break;
        default:
            _admitButton.title = @"Admit";
            _admitButton.contentTintColor = nil;
            break;
    }
    [_admitButton sizeToFit];
    // Nothing to admit without a digest (e.g. a clean repo's code-change card).
    _admitButton.hidden = (artifact.currentDigest.length == 0);
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)layout {
    [super layout];
    // Approved is the third rung (index 2); its affordance sits at that rung's
    // right edge, vertically centered in the rung slot.
    const CGFloat buttonWidth = MAX(52, NSWidth(_admitButton.frame));
    const CGFloat buttonHeight = 18;
    const CGFloat rungTop = 2 * kWorkspaceSidecarLadderRungHeight;
    _admitButton.frame = NSMakeRect(NSWidth(self.bounds) - 12 - buttonWidth,
                                    rungTop + (kWorkspaceSidecarLadderRungHeight - buttonHeight) / 2.0,
                                    buttonWidth,
                                    buttonHeight);
}

- (NSString *)shortDigest:(NSString *)digest {
    if (digest.length <= 8) {
        return digest ?: @"";
    }
    return [digest substringToIndex:8];
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const iTermWorkspaceArtifactGate gate = _artifact.gate;

    static NSParagraphStyle *truncStyle;
    static NSFont *nameFont;
    static NSFont *valueFont;
    static NSFont *monoFont;
    static NSFont *subFont;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.lineBreakMode = NSLineBreakByTruncatingTail;
        truncStyle = [ps copy];
        nameFont = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
        valueFont = [NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular];
        monoFont = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
        subFont = [NSFont systemFontOfSize:10 weight:NSFontWeightRegular];
    });

    NSColor *nameColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.20 alpha:0.92]
                                    : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.92];
    NSColor *valueColor = NSColor.labelColor;
    NSColor *mutedColor = NSColor.tertiaryLabelColor;

    const CGFloat glyphX = 8;
    const CGFloat glyphSize = 15;
    const CGFloat nameX = 32;
    const CGFloat valueX = 112;

    // Captured by the rung block below; hoisted so the block doesn't implicitly
    // retain self through the bare ivar.
    const BOOL admitVisible = !_admitButton.hidden;
    const CGFloat admitLeft = NSMinX(_admitButton.frame);

    // Renders one rung. mainLineOnly rungs vertically center a single line;
    // rungs with a sub-line stack a value line above a muted reason line.
    void (^drawRung)(NSInteger, NSString *, NSColor *, NSString *, NSString *, NSColor *, NSDictionary *, NSString *, NSColor *) =
        ^(NSInteger index, NSString *symbol, NSColor *symbolColor, NSString *name,
          NSString *value, NSColor *valColor, NSDictionary *valFontAttr, NSString *sub, NSColor *subColor) {
        const CGFloat top = index * kWorkspaceSidecarLadderRungHeight;
        const CGFloat rightMargin = NSWidth(self.bounds) - 12;
        // The Approved rung reserves room for its button.
        const CGFloat valueRight = (index == 2 && admitVisible) ? admitLeft - 8 : rightMargin;

        [self drawSymbolNamed:symbol
                       inRect:NSMakeRect(glyphX, top + (kWorkspaceSidecarLadderRungHeight - glyphSize) / 2.0, glyphSize, glyphSize)
                        color:symbolColor
                    pointSize:13
                       weight:NSFontWeightRegular];

        NSDictionary *nameAttrs = @{ NSForegroundColorAttributeName: nameColor, NSFontAttributeName: nameFont };
        const CGFloat nameY = sub.length ? top + 6 : top + (kWorkspaceSidecarLadderRungHeight - 16) / 2.0;
        [name drawInRect:NSMakeRect(nameX, nameY, valueX - nameX - 6, 16) withAttributes:nameAttrs];

        if (value.length) {
            NSMutableDictionary *valAttrs = [@{ NSForegroundColorAttributeName: valColor,
                                                NSParagraphStyleAttributeName: truncStyle } mutableCopy];
            [valAttrs addEntriesFromDictionary:valFontAttr];
            [value drawInRect:NSMakeRect(valueX, nameY, MAX(0, valueRight - valueX), 16) withAttributes:valAttrs];
        }
        if (sub.length) {
            NSDictionary *subAttrs = @{ NSForegroundColorAttributeName: subColor,
                                        NSFontAttributeName: subFont,
                                        NSParagraphStyleAttributeName: truncStyle };
            [sub drawInRect:NSMakeRect(valueX, top + 22, MAX(0, rightMargin - valueX), 13) withAttributes:subAttrs];
        }
    };

    NSColor *doneColor = iTermWorkspaceArtifactGateColor(iTermWorkspaceArtifactGateReady, lightTheme);
    NSDictionary *monoAttr = @{ NSFontAttributeName: monoFont };
    NSDictionary *valueAttr = @{ NSFontAttributeName: valueFont };

    // 1 — Produced: the artifact exists; identify it by digest. Always satisfied.
    drawRung(0, @"checkmark.circle.fill", [doneColor colorWithAlphaComponent:0.75], @"Produced",
             (_artifact.digestShort.length ? _artifact.digestShort : @"………"), valueColor, monoAttr, nil, nil);

    // 2 — Evaluated: no producer in v1. Honest empty, clearly a future stage.
    drawRung(1, @"circle.dashed", mutedColor, @"Evaluated",
             @"no evaluator yet", mutedColor, valueAttr,
             @"Tests and hash-chain land here later", NSColor.quaternaryLabelColor);

    // 3 — Approved: human authorization bound to an exact digest. Hosts the button.
    NSString *approvedValue;
    NSString *approvedSymbol;
    NSColor *approvedSymbolColor;
    switch (gate) {
        case iTermWorkspaceArtifactGateReady:
            approvedValue = [@"admitted " stringByAppendingString:_artifact.digestShort ?: @""];
            approvedSymbol = @"checkmark.circle.fill";
            approvedSymbolColor = doneColor;
            break;
        case iTermWorkspaceArtifactGateStale:
            approvedValue = [NSString stringWithFormat:@"admitted %@ — superseded",
                             [self shortDigest:_artifact.approval.approvedDigest]];
            approvedSymbol = @"exclamationmark.circle";
            approvedSymbolColor = iTermSidecarFileRowBrass();
            break;
        default:
            approvedValue = @"not admitted";
            approvedSymbol = @"circle.dashed";
            approvedSymbolColor = mutedColor;
            break;
    }
    drawRung(2, approvedSymbol, approvedSymbolColor, @"Approved",
             approvedValue, valueColor, valueAttr, nil, nil);

    // 4 — Gate: the derived verdict, recomputed from the rungs above.
    NSColor *gateColor = iTermWorkspaceArtifactGateColor(gate, lightTheme);
    NSString *gateReason;
    switch (gate) {
        case iTermWorkspaceArtifactGateReady:   gateReason = @"Approved at this digest"; break;
        case iTermWorkspaceArtifactGateStale:   gateReason = @"Approved digest no longer current"; break;
        case iTermWorkspaceArtifactGateBlocked: gateReason = @"A required check failed"; break;
        default:                                gateReason = @"Needs approval at this digest"; break;
    }
    drawRung(3, (gate == iTermWorkspaceArtifactGateReady) ? @"diamond.fill" : @"diamond", gateColor, @"Gate",
             iTermWorkspaceArtifactGateWord(gate), gateColor, valueAttr, gateReason, mutedColor);
}

- (void)drawSymbolNamed:(NSString *)symbolName
                 inRect:(NSRect)rect
                  color:(NSColor *)color
              pointSize:(CGFloat)pointSize
                 weight:(NSFontWeight)weight {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                                weight:weight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSImage *tinted = [tintedImage imageTintedWithColor:color size:rect.size];
    [tinted drawInRect:rect
              fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver
              fraction:1
        respectFlipped:YES
                 hints:nil];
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

@protocol iTermWorkspaceFileViewerViewDelegate;

// Minimal's mode switcher: a soft pill. A tonal track with the chosen segment
// raised on it and no outline. The segments fill the control equally, so the
// segments drawn are the ones that track the mouse.
@interface iTermWorkspaceSoftSegmentedCell : NSSegmentedCell
@end

@implementation iTermWorkspaceSoftSegmentedCell

- (void)drawWithFrame:(NSRect)cellFrame inView:(NSView *)controlView {
    const NSInteger count = self.segmentCount;
    if (count <= 0) {
        return;
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(controlView);
    NSColor *ink = lightTheme ? NSColor.blackColor : NSColor.whiteColor;
    const NSRect track = NSInsetRect(cellFrame, 0.5, 0.5);
    const CGFloat trackRadius = NSHeight(track) / 2;
    [[ink colorWithAlphaComponent:(lightTheme ? 0.05 : 0.06)] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:trackRadius yRadius:trackRadius] fill];
    const CGFloat segmentWidth = NSWidth(track) / count;
    for (NSInteger i = 0; i < count; i++) {
        const NSRect segment = NSMakeRect(NSMinX(track) + i * segmentWidth, NSMinY(track), segmentWidth, NSHeight(track));
        if ([self isSelectedForSegment:i]) {
            const NSRect knob = NSInsetRect(segment, 2, 2);
            const CGFloat knobRadius = NSHeight(knob) / 2;
            [(lightTheme ? [NSColor colorWithWhite:1 alpha:0.92] : [ink colorWithAlphaComponent:0.12]) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:knob xRadius:knobRadius yRadius:knobRadius] fill];
        }
        [self drawSegment:i inFrame:segment withView:controlView];
    }
}

- (void)drawSegment:(NSInteger)segment inFrame:(NSRect)frame withView:(NSView *)controlView {
    NSImage *image = [self imageForSegment:segment];
    if (!image) {
        [super drawSegment:segment inFrame:frame withView:controlView];
        return;
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(controlView);
    const BOOL selected = [self isSelectedForSegment:segment];
    NSColor *tint = [(lightTheme ? NSColor.blackColor : NSColor.whiteColor) colorWithAlphaComponent:(selected ? 0.86 : 0.5)];
    const NSSize size = image.size;
    const NSRect rect = NSMakeRect(round(NSMidX(frame) - size.width / 2),
                                   round(NSMidY(frame) - size.height / 2),
                                   size.width,
                                   size.height);
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    [[tintedImage imageTintedWithColor:tint size:size] drawInRect:rect
                                                          fromRect:NSZeroRect
                                                         operation:NSCompositingOperationSourceOver
                                                          fraction:1
                                                    respectFlipped:YES
                                                             hints:nil];
}

@end

@interface iTermWorkspaceSoftSegmentedControl : NSSegmentedControl
@end

@implementation iTermWorkspaceSoftSegmentedControl

+ (Class)cellClass {
    return iTermWorkspaceSoftSegmentedCell.class;
}

@end

@interface iTermWorkspaceSidecarView : NSView<NSTextFieldDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, NSMenuDelegate, iTermSidecarBrowserAdapterDelegate, iTermWorkspaceSidecarArtifactRowViewDelegate, iTermContextWorkViewDelegate>
@property(nonatomic, assign, nullable) id<iTermWorkspaceSidecarViewDelegate> delegate;
@property(nonatomic, copy) NSString *workspaceName;
@property(nonatomic, copy) NSString *directory;
// The Context panel Artifacts list: the code-change artifact (if the source
// is inside a repo) followed by every recognized ledger doc. Replaces the
// old single activeArtifactPath as the top-level state driver — that API
// stays, now used only to expand one ledger artifact's body into the Console
// reader when its row is clicked.
@property(nonatomic, copy) NSArray<iTermWorkspaceArtifact *> *artifacts;
@property(nonatomic) NSInteger selectedModeIndex;
@property(nonatomic) BOOL panelExpanded;
// Whether the terminal sits in Minimal's well; its edge is then the boundary
// and the sidecar draws none of its own.
@property(nonatomic, readonly) BOOL workspaceTerminalWellActive;
// Minimal: the mode row sits in the header's lane (laneHeight, 0 when there
// is no header) and the content starts level with the terminal's first line.
- (void)setWorkspaceTitleLaneHeight:(CGFloat)laneHeight
                   terminalTopInset:(CGFloat)terminalTopInset
                         wellActive:(BOOL)wellActive;
- (void)setContextSnapshot:(iTermContextSnapshot *)snapshot;
// Push the active work-mode artifact into the Console (mode 0). Pass a nil path
// to clear it and fall back to the provenance empty state.
- (void)setActiveArtifactPath:(NSString *)path
                     contents:(NSString *)contents
                         type:(NSString *)type
                       status:(NSString *)status
                        title:(NSString *)title;
- (void)openHTMLFileInBrowserAtPath:(NSString *)path;
- (void)openDesignLabApplicationInSidecar;
- (void)showFilePreviewAtPath:(NSString *)path;
- (void)hideFilePreview;
- (BOOL)filePreviewActive;
- (void)setFilePreviewDelegate:(id<iTermWorkspaceFileViewerViewDelegate>)delegate;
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

- (BOOL)mouseDownCanMoveWindow {
    return NO;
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

    // With the terminal in its well, the well's edge is the only boundary.
    if (!iTermWorkspaceChromeShowsHairlines() || self.sidecarView.workspaceTerminalWellActive) {
        return;
    }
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
    // Standalone empty-state label (folder identity now lives in the header
    // trio, not a card). Shown centered when the directory has no artifacts.
    NSTextField *_contextBoundaryLabel;
    // Console (mode 0 when a work-mode artifact is active): a scrollable rendered
    // Plan/Debug/Learn/Research document.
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
    // Context panel Artifacts list: one row per element of self.artifacts,
    // stacked in a plain flipped container above the expanded card's detail
    // pane (the trust ladder, plus a Console reader for ledger docs).
    iTermContextWorkView *_contextWorkView;
    iTermWorkspaceSidecarArtifactStackView *_artifactStackView;
    NSMutableArray<iTermWorkspaceSidecarArtifactRowView *> *_artifactRowViews;
    NSArray<iTermWorkspaceArtifact *> *_artifacts;
    // The trust ladder for whichever card is expanded (Produced/Evaluated/
    // Approved/Gate). A single persistent subview so it redraws against the
    // current theme, unlike the rows which are rebuilt each -setArtifacts:.
    iTermWorkspaceSidecarLadderView *_artifactLadderView;
    // Identifier of the artifact whose detail pane is showing below the
    // stack, or nil if none is expanded. Nil by default — the panel opens
    // calm; the user expands a card to reveal its evidence.
    NSString *_expandedArtifactIdentifier;
    NSMutableArray<NSDictionary<NSString *, id> *> *_browserFavorites;
    NSMutableArray<NSButton *> *_browserFavoriteButtons;
    NSButton *_browserAddFavoriteButton;
    NSButton *_browserFavoritesMenuButton;
    NSButton *_browserAppleTVButton;
    iTermWorkspaceFileViewerView *_filePreviewView;
    NSString *_heldDocumentPath;
    BOOL _showingHeldDocument;
    NSButton *_documentChip;
    WKWebView *_designLabSidecarWebView;
    WKWebView *_designLabExtractionWebView;
    iTermWeakScriptMessageHandler *_designLabScriptMessageHandler;
    NSURL *_designLabExtractionSourceURL;
    NSString *_designLabExtractionScript;
    NSString *_designLabSerializeSourceScript;
    NSString *_designLabDismissOverlaysScript;
    BOOL _designLabOverlaysDismissed;
    NSMutableArray<NSString *> *_designLabOverlayVendors;
    NSInteger _designLabOverlayDismissAttempts;
    BOOL _designLabSidecarWebViewLoaded;
    // Phase 2 — remote-URL analysis (scroll-through capture) state.
    BOOL _designLabAnalyzingRemoteURL;
    NSURL *_designLabAnalyzeURL;
    NSMutableArray<NSString *> *_designLabSectionShots;
    // Monotonic run id. Every async continuation captures the generation it belongs to and
    // bails when it no longer matches, so a superseded run can never deliver its evidence
    // over a newer one (the stale Colors/Typography defect).
    NSInteger _designLabAnalyzeGeneration;
    // Generation whose capture loop has already been started, so a site that fires several
    // didFinish callbacks (client-side redirects, SPA route settles) starts exactly one loop.
    NSInteger _designLabCaptureStartedGeneration;
    // Monotonic sequence for minting capture ids. Minting must never touch
    // `_designLabAnalyzeGeneration` — that counter is bumped only where a run starts
    // or ends, or every async hop's liveness check is invalidated mid-run.
    NSInteger _designLabCaptureIdSequence;
    // Scroll-through state (reset at every run start): virtual-scroll fallback mode,
    // inter-section duplicate detection, and the latest merged extraction evidence
    // from the per-section passes.
    BOOL _designLabVirtualScrollMode;
    NSInteger _designLabVirtualScrollSteps;
    NSData *_designLabLastSectionFingerprint;
    NSInteger _designLabDuplicateSectionStreak;
    NSDictionary *_designLabLatestExtractionEvidence;
    // The retained capture — native produced these and now keeps them so export never asks
    // the web to hand back a re-encoded copy of bytes we already hold. `_designLabCaptureId`
    // is minted from a timestamp plus `_designLabCaptureIdSequence` (unique without
    // disturbing the run generation) and must match the id an export payload carries.
    NSString *_designLabCaptureId;
    NSArray<NSString *> *_designLabRetainedSections;
    NSString *_designLabRetainedSourceHTML;
    CGFloat _workspaceTitleLaneHeight;
    CGFloat _workspaceTerminalTopInset;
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

- (void)installSidecarModeImages {
    [_modeControl setImage:[self sidecarModeSymbolNamed:@"text.alignleft" description:@"Context"] forSegment:0];
    [_modeControl setImage:[self sidecarModeSymbolNamed:@"globe" description:@"Web"] forSegment:1];
    [_modeControl setImage:[self sidecarModeSymbolNamed:@"paintpalette" description:@"Design"] forSegment:2];
}

- (NSColor *)sidecarPanelGlyphColor {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.12 : 1)
                                       alpha:(lightTheme ? 0.64 : 0.70)];
}

// ph--sidebar-simple-thin geometry (design_system_icon/ph--sidebar-simple-thin.svg),
// scaled 256→14 with the narrow column on the RIGHT (the side the sidecar docks on) —
// the same mark as the floating toggle, just at this chrome's 14px size. Thin weight,
// no filled segment. State-independent: the button's meaning ("the sidecar") doesn't
// change with expansion, so `expanded` is accepted but no longer alters the mark.
- (NSImage *)sidecarPanelImageExpanded:(BOOL)expanded description:(NSString *)description {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(14, 14)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    NSColor *ink = [self sidecarPanelGlyphColor];
    // Phosphor: rect (28,44)-(228,212) r=12, divider 28% in from the panel edge.
    NSRect outlineRect = NSMakeRect(1.53125, 2.40625, 10.9375, 9.1875);
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect
                                                            xRadius:0.65
                                                            yRadius:0.65];
    outline.lineWidth = 0.75;
    [ink setStroke];
    [outline stroke];

    const CGFloat dividerX = NSMaxX(outlineRect) - 3.0625;
    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(dividerX, NSMinY(outlineRect))];
    [divider lineToPoint:NSMakePoint(dividerX, NSMaxY(outlineRect))];
    divider.lineWidth = 0.75;
    [divider stroke];

    [image unlockFocus];
    return image;
}

// Phosphor corners (design_system_icon/corners-out-light.svg, and its corners-in
// counterpart), scaled 256→14 as stroke centerlines: "corners out" offers Expand,
// "corners in" offers Restore — the same mark family as the Design Lab panel's own
// fullscreen trigger.
- (NSImage *)sidecarPanelCornersImageExpanded:(BOOL)expanded description:(NSString *)description {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(14, 14)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    [[self sidecarPanelGlyphColor] setStroke];

    // 256-grid rescaled (×14/256): 48→2.625, 88→4.8125, 96→5.25, 160→8.75,
    // 168→9.1875, 208→11.375.
    NSBezierPath *path = [NSBezierPath bezierPath];
    if (expanded) {
        // corners-in: elbows toward the center, arms pointing at the corners.
        [path moveToPoint:NSMakePoint(5.25, 2.625)];
        [path lineToPoint:NSMakePoint(5.25, 5.25)];
        [path lineToPoint:NSMakePoint(2.625, 5.25)];
        [path moveToPoint:NSMakePoint(8.75, 2.625)];
        [path lineToPoint:NSMakePoint(8.75, 5.25)];
        [path lineToPoint:NSMakePoint(11.375, 5.25)];
        [path moveToPoint:NSMakePoint(5.25, 11.375)];
        [path lineToPoint:NSMakePoint(5.25, 8.75)];
        [path lineToPoint:NSMakePoint(2.625, 8.75)];
        [path moveToPoint:NSMakePoint(8.75, 11.375)];
        [path lineToPoint:NSMakePoint(8.75, 8.75)];
        [path lineToPoint:NSMakePoint(11.375, 8.75)];
    } else {
        // corners-out: elbows at the corners, arms opening inward.
        [path moveToPoint:NSMakePoint(2.625, 4.8125)];
        [path lineToPoint:NSMakePoint(2.625, 2.625)];
        [path lineToPoint:NSMakePoint(4.8125, 2.625)];
        [path moveToPoint:NSMakePoint(11.375, 4.8125)];
        [path lineToPoint:NSMakePoint(11.375, 2.625)];
        [path lineToPoint:NSMakePoint(9.1875, 2.625)];
        [path moveToPoint:NSMakePoint(2.625, 9.1875)];
        [path lineToPoint:NSMakePoint(2.625, 11.375)];
        [path lineToPoint:NSMakePoint(4.8125, 11.375)];
        [path moveToPoint:NSMakePoint(11.375, 9.1875)];
        [path lineToPoint:NSMakePoint(11.375, 11.375)];
        [path lineToPoint:NSMakePoint(9.1875, 11.375)];
    }
    path.lineWidth = 0.75;
    [path stroke];

    [image unlockFocus];
    return image;
}

- (void)updateExpandButton {
    NSString *description = self.panelExpanded ? @"Restore panel width" : @"Expand panel";
    _expandButton.toolTip = description;
    NSImage *image = [self sidecarPanelCornersImageExpanded:self.panelExpanded description:description];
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
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
        self.canDrawSubviewsIntoLayer = YES;
        self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceChromeThemeDidChangeNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeZoomDidChange:)
                                                   name:iTermWorkspaceChromeZoomDidChangeNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceTransparencyDidChange:)
                                                   name:iTermWorkspaceTransparencyDidChangeNotification
                                                 object:nil];
        self.layer.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self))).CGColor;

        _titleLabel = [NSTextField newLabelStyledTextField];
        _titleLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
        _titleLabel.textColor = NSColor.labelColor;
        [self addSubview:_titleLabel];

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
        _modeControl = [[iTermWorkspaceSoftSegmentedControl alloc] initWithFrame:NSZeroRect];
        _modeControl.segmentCount = 3;
        [_modeControl setLabel:@"" forSegment:0];
        [_modeControl setLabel:@"" forSegment:1];
        [_modeControl setLabel:@"" forSegment:2];
        [self installSidecarModeImages];
        [_modeControl setToolTip:@"Context" forSegment:0];
        [_modeControl setToolTip:@"Web" forSegment:1];
        [_modeControl setToolTip:@"Design" forSegment:2];
        // Equal segments filling the pill (see iTermWorkspaceSoftSegmentedCell).
        _modeControl.segmentDistribution = NSSegmentDistributionFillEqually;
        _modeControl.controlSize = NSControlSizeSmall;
        _modeControl.selectedSegment = 0;
        _modeControl.refusesFirstResponder = YES;
        _modeControl.target = self;
        _modeControl.action = @selector(modeControlDidChange:);
        if (@available(macOS 10.12, *)) {
            _modeControl.segmentStyle = NSSegmentStyleRounded;
        }
        [self addSubview:_modeControl];

        _documentChip = [[NSButton alloc] initWithFrame:NSZeroRect];
        _documentChip.bordered = NO;
        _documentChip.hidden = YES;
        _documentChip.refusesFirstResponder = YES;
        _documentChip.target = self;
        _documentChip.action = @selector(documentChipDidClick:);
        _documentChip.lineBreakMode = NSLineBreakByTruncatingMiddle;
        [self addSubview:_documentChip];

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

        _contextBoundaryLabel = [NSTextField newLabelStyledTextField];
        _contextBoundaryLabel.font = [NSFont systemFontOfSize:11.5 weight:NSFontWeightRegular];
        _contextBoundaryLabel.alignment = NSTextAlignmentCenter;
        _contextBoundaryLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _contextBoundaryLabel.usesSingleLineMode = NO;
        [self addSubview:_contextBoundaryLabel];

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
        _consoleScrollView.verticalScroller = [[iTermWorkspaceSidecarMicroScroller alloc] initWithFrame:NSZeroRect];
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
        _designLabScriptMessageHandler = [[iTermWeakScriptMessageHandler alloc] initWithDelegate:self];
        [designLabConfiguration.userContentController addScriptMessageHandler:_designLabScriptMessageHandler
                                                                         name:iTermWorkspaceDesignLabMessageHandlerName];
        // Apply the Aurelian chrome theme at documentStart so the panel never flashes
        // its default palette. The value is replayed by the bundle on mount, and the
        // authoritative current theme is pushed again on didFinish (see below).
        NSString *themeBootstrap = [NSString stringWithFormat:
            @"window.__aurelianInitialTheme = %@;"
            @"(function(t){try{var r=document.documentElement;r.dataset.theme=t.mode;var v=t.vars;"
            @"r.style.setProperty('--ink',v.ink);r.style.setProperty('--paper',v.paper);"
            @"r.style.setProperty('--hairline',v.hairline);r.style.setProperty('--hairline-strong',v.hairlineStrong);"
            @"r.style.setProperty('--accent',v.accent);r.style.setProperty('--text',v.text);"
            @"r.style.setProperty('--text-dim',v.textDim);r.style.setProperty('--field',v.field);}catch(e){}})(window.__aurelianInitialTheme);",
            [self designLabThemeJSON]];
        WKUserScript *themeScript = [[WKUserScript alloc] initWithSource:themeBootstrap
                                                          injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                                       forMainFrameOnly:YES];
        [designLabConfiguration.userContentController addUserScript:themeScript];
        _designLabSidecarWebView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:designLabConfiguration];
        // Without this the panel gets no navigation callbacks at all: it is built here
        // rather than through -newBrowserWebViewWithConfiguration:, which is the only
        // other place a delegate is assigned. The didFinishNavigation: branch that pushes
        // the authoritative chrome theme was silently dead until this line existed.
        _designLabSidecarWebView.navigationDelegate = self;
        _designLabSidecarWebView.hidden = YES;
        // No autoresizing: -layout sets this frame whenever it shows. Sizable,
        // its zero frame froze its margins at the sidecar's width when built
        // (286pt), and with Auto Layout active in the panel that held the panel
        // at least that wide: dragged narrower, it hung past the window's edge.
        _designLabSidecarWebView.autoresizingMask = NSViewNotSizable;
        _designLabSidecarWebView.customUserAgent = [self browserCustomUserAgent];
        if (@available(macOS 13.3, *)) {
            // Safari Web Inspector for the Design Lab panel (dev-tool surface).
            _designLabSidecarWebView.inspectable = YES;
        }
        [self addSubview:_designLabSidecarWebView];

        WKWebViewConfiguration *designLabExtractionConfiguration = [[WKWebViewConfiguration alloc] init];
        [self configureBrowserWebViewConfiguration:designLabExtractionConfiguration];
        // Isolated from the user's browsing store: bot-challenge cookies set
        // during a hidden analyze pass must not follow the user back to the
        // same host in a real tab.
        designLabExtractionConfiguration.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
        designLabExtractionConfiguration.preferences.javaScriptCanOpenWindowsAutomatically = NO;
        _designLabExtractionWebView = [[WKWebView alloc] initWithFrame:NSMakeRect(-20000, -20000, 1440, 1600)
                                                          configuration:designLabExtractionConfiguration];
        // LIMITATION: this view lives offscreen, so WebKit treats it as occluded and
        // throttles requestAnimationFrame — virtual-scroll sites that move content from
        // rAF (Lenis/GSAP) can stall mid-capture. There is no documented opt-out; moving
        // the view onscreen (even at alpha 0.01) risks hit-testing and layout side
        // effects in the workspace chrome, and the occlusion SPI is private. The capture
        // pipeline mitigates instead: synthesized WheelEvents plus fingerprint-based
        // termination, so a stalled page ends the run rather than hanging it.
        _designLabExtractionWebView.navigationDelegate = self;
        _designLabExtractionWebView.customUserAgent = [self browserCustomUserAgent];
        _designLabExtractionWebView.hidden = YES;
        if (@available(macOS 13.3, *)) {
            _designLabExtractionWebView.inspectable = YES;
        }
        [self addSubview:_designLabExtractionWebView];

        _artifactRowViews = [NSMutableArray array];
        _contextWorkView = [[iTermContextWorkView alloc] initWithFrame:NSZeroRect];
        _contextWorkView.workDelegate = self;
        _contextWorkView.hidden = YES;
        [self addSubview:_contextWorkView];
        _artifactStackView = [[iTermWorkspaceSidecarArtifactStackView alloc] initWithFrame:NSZeroRect];
        _artifactStackView.wantsLayer = YES;
        [self addSubview:_artifactStackView];

        // The trust ladder for the expanded card. Persistent (redraws against
        // the current theme); its Admit/Revoke button routes back to us.
        _artifactLadderView = [[iTermWorkspaceSidecarLadderView alloc] initWithFrame:NSZeroRect];
        _artifactLadderView.hidden = YES;
        [_artifactLadderView setAdmitButtonTarget:self action:@selector(ladderAdmitButtonDidClick:)];
        [self addSubview:_artifactLadderView];

        _filePreviewView = [[iTermWorkspaceFileViewerView alloc] initWithFrame:NSZeroRect];
        _filePreviewView.hidden = YES;
        [self addSubview:_filePreviewView];

        self.workspaceName = @"Workspace";
        self.directory = @"";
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

- (void)setFrameSize:(NSSize)newSize {
    const BOOL changed = !NSEqualSizes(self.bounds.size, newSize);
    [super setFrameSize:newSize];
    if (changed) {
        [self layout];
    }
}

- (NSView *)hitTest:(NSPoint)point {
    if (_resizeHandleView && !_resizeHandleView.hidden &&
        NSPointInRect(point, _resizeHandleView.frame)) {
        return _resizeHandleView;
    }
    return [super hitTest:point];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateWorkspaceChromeTheme];
}

- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceChromeTheme];
    // The Hairlines switch posts this too without changing the appearance,
    // which is all the Context view watches.
    [_contextWorkView refreshChrome];
}

- (void)workspaceChromeZoomDidChange:(NSNotification *)notification {
    (void)notification;
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

// Transparency thins the panel's fill and decides whether its window is
// opaque; the rest of the theme pass (the Design Lab's theme, the controls)
// does not depend on it.
- (void)workspaceTransparencyDidChange:(NSNotification *)notification {
    NSColor *backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
    self.layer.backgroundColor = backgroundColor.CGColor;
    if ([self.window isKindOfClass:NSClassFromString(@"iTermWorkspaceSidecarPanel")]) {
        self.window.opaque = (iTermWorkspaceTransparencyPercentForWindow(self.window) <= 0.0);
        // The panel's view paints the fill; a see-through window painting it
        // too would double it.
        self.window.backgroundColor = self.window.opaque ? backgroundColor : NSColor.clearColor;
    }
}

- (void)setWorkspaceTitleLaneHeight:(CGFloat)laneHeight
                   terminalTopInset:(CGFloat)terminalTopInset
                         wellActive:(BOOL)wellActive {
    if (laneHeight == _workspaceTitleLaneHeight &&
        terminalTopInset == _workspaceTerminalTopInset &&
        wellActive == _workspaceTerminalWellActive) {
        return;
    }
    _workspaceTitleLaneHeight = laneHeight;
    _workspaceTerminalTopInset = terminalTopInset;
    _workspaceTerminalWellActive = wellActive;
    [self setNeedsLayout:YES];
    [_resizeHandleView setNeedsDisplay:YES];
}

- (void)updateWorkspaceChromeTheme {
    self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
    self.layer.backgroundColor = backgroundColor.CGColor;
    // Only the sidecar panel may take this appearance. Assigning it to the
    // parent terminal window paints the native titlebar dark while the
    // workspace is in a light main-view theme.
    if ([self.window isKindOfClass:NSClassFromString(@"iTermWorkspaceSidecarPanel")]) {
        self.window.appearance = self.appearance;
        self.window.opaque = (iTermWorkspaceTransparencyPercentForWindow(self.window) <= 0.0);
        // The panel's view paints the fill; a see-through window painting it
        // too would double it.
        self.window.backgroundColor = self.window.opaque ? backgroundColor : NSColor.clearColor;
    }
    _expandButton.appearance = self.appearance;
    _sourceOpenFolderButton.appearance = self.appearance;
    _browserAddTabButton.appearance = self.appearance;
    _browserMenuButton.appearance = self.appearance;
    _browserURLField.appearance = self.appearance;
    _emptyTitleLabel.textColor = NSColor.labelColor;
    _emptyDetailLabel.textColor = NSColor.secondaryLabelColor;
    // Empty-state hint ("No artifacts yet…"). Artifact cards draw their own
    // theme-derived chrome in -drawRect: (see iTermWorkspaceSidecarArtifactRowView).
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
    [self pushDesignLabTheme];
}

// Resolve the Aurelian chrome theme into CSS-ready vars for the Design Lab panel.
// Chrome (ink/paper/hairline/text) tracks the app; the panel keeps the captured
// system's own colors as content. One accent (sage) reads on both modes.
- (NSDictionary *)designLabThemeDictionary {
    const BOOL light = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *ink = iTermWorkspaceChromeBackgroundColorForView(self, 1.0);
    NSColor *paper = light ? [ink blendedColorWithFraction:0.55 ofColor:NSColor.whiteColor]
                           : [ink blendedColorWithFraction:0.06 ofColor:NSColor.whiteColor];
    NSColor *text = light ? [NSColor colorWithSRGBRed:0.11 green:0.11 blue:0.10 alpha:1.0]
                          : [NSColor colorWithSRGBRed:0.914 green:0.898 blue:0.847 alpha:1.0];
    NSColor *textDim = [text blendedColorWithFraction:0.45 ofColor:ink];
    NSColor *accent = light ? [NSColor colorWithSRGBRed:0.427 green:0.478 blue:0.388 alpha:1.0]
                            : [NSColor colorWithSRGBRed:0.686 green:0.725 blue:0.655 alpha:1.0];
    NSColor *field = light ? NSColor.whiteColor
                           : [ink blendedColorWithFraction:0.5 ofColor:NSColor.blackColor];
    return @{
        @"mode": light ? @"light" : @"dark",
        @"vars": @{
            @"ink": iTermDesignLabHexFromColor(ink),
            @"paper": iTermDesignLabHexFromColor(paper),
            @"hairline": iTermDesignLabRGBAFromColor(text, 0.12),
            @"hairlineStrong": iTermDesignLabRGBAFromColor(text, 0.22),
            @"accent": iTermDesignLabHexFromColor(accent),
            @"text": iTermDesignLabHexFromColor(text),
            @"textDim": iTermDesignLabHexFromColor(textDim),
            @"field": iTermDesignLabHexFromColor(field),
        }
    };
}

- (NSString *)designLabThemeJSON {
    NSData *data = [NSJSONSerialization dataWithJSONObject:[self designLabThemeDictionary]
                                                  options:0
                                                    error:nil];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

- (void)pushDesignLabTheme {
    if (!_designLabSidecarWebView || !_designLabSidecarWebViewLoaded) {
        return;
    }
    NSString *script = [NSString stringWithFormat:
        @"window.aurelianDesignLabReceiveNativeTheme && window.aurelianDesignLabReceiveNativeTheme(%@);",
        [self designLabThemeJSON]];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:nil];
}

- (void)setWorkspaceName:(NSString *)workspaceName {
    _workspaceName = [workspaceName.length ? workspaceName : @"Workspace" copy];
    [self updateCopy];
}

- (void)setDirectory:(NSString *)directory {
    _directory = [directory ?: @"" copy];
    [self updateCopy];
}

- (void)setArtifacts:(NSArray<iTermWorkspaceArtifact *> *)artifacts {
    _artifacts = [artifacts ?: @[] copy];
    // Nothing is expanded by default — the panel opens calm as a stack of
    // collapsed cards; the user expands a card to see its evidence. Once
    // expanded, the choice is preserved across refreshes (so admitting an
    // artifact doesn't yank the detail pane away); only a vanished artifact
    // (e.g. a removed ledger doc) collapses.
    if (_expandedArtifactIdentifier.length) {
        BOOL stillExists = NO;
        for (iTermWorkspaceArtifact *artifact in _artifacts) {
            if ([artifact.identifier isEqualToString:_expandedArtifactIdentifier]) {
                stillExists = YES;
                break;
            }
        }
        if (!stillExists) {
            _expandedArtifactIdentifier = nil;
        }
    }
    [self rebuildArtifactRows];
    [self updateExpandedArtifactDetailPane];
    [self updateCopy];
}

- (void)setContextSnapshot:(iTermContextSnapshot *)snapshot {
    [_contextWorkView apply:snapshot];
    [self setNeedsLayout:YES];
}

#pragma mark - iTermContextWorkViewDelegate

- (void)contextWorkViewDidRequestImport:(iTermContextWorkView *)view {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarViewDidRequestImportWorkRecord:)]) {
        [self.delegate workspaceSidecarViewDidRequestImportWorkRecord:self];
    }
}

- (void)contextWorkViewDidRequestReset:(iTermContextWorkView *)view {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarViewDidRequestResetWorkRecord:)]) {
        [self.delegate workspaceSidecarViewDidRequestResetWorkRecord:self];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestRunScript:(NSString *)kind {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestRunWorkspaceScript:)]) {
        [self.delegate workspaceSidecarView:self didRequestRunWorkspaceScript:kind];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestPromptCompanion:(NSString *)kind {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestPromptCompanion:)]) {
        [self.delegate workspaceSidecarView:self didRequestPromptCompanion:kind];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestSaveScript:(NSString *)kind body:(NSString *)body {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestSaveWorkspaceScript:body:)]) {
        [self.delegate workspaceSidecarView:self didRequestSaveWorkspaceScript:kind body:body];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didSelectWorkID:(NSString *)workID {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didSelectWorkID:)]) {
        [self.delegate workspaceSidecarView:self didSelectWorkID:workID];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestInspectLocator:(NSString *)locator {
    if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestInspectLocator:)]) {
        [self.delegate workspaceSidecarView:self didRequestInspectLocator:locator];
    }
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestRevealLocator:(NSString *)locator {
    [self contextWorkView:view didRequestInspectLocator:locator];
}

- (void)contextWorkView:(iTermContextWorkView *)view didRequestCopyLocator:(NSString *)locator {
    if (!locator.length) {
        return;
    }
    NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
    [pasteboard clearContents];
    [pasteboard setString:locator forType:NSPasteboardTypeString];
}

- (void)contextWorkView:(iTermContextWorkView *)view didSelectEvidenceIdentifier:(NSString *)identifier {
    if (!identifier.length) {
        return;
    }
    _expandedArtifactIdentifier = identifier;
    [self updateExpandedArtifactDetailPane];
    [self setNeedsLayout:YES];
}

- (void)rebuildArtifactRows {
    for (iTermWorkspaceSidecarArtifactRowView *row in _artifactRowViews) {
        [row removeFromSuperview];
    }
    [_artifactRowViews removeAllObjects];
    if (!_artifactStackView) {
        return;
    }
    const CGFloat rowWidth = MAX(0, NSWidth(_artifactStackView.bounds));
    // Seed frame only; -layout reflows to the real card height.
    const CGFloat rowHeight = kWorkspaceSidecarArtifactCardHeight;
    NSUInteger rowIndex = 0;
    for (iTermWorkspaceArtifact *artifact in _artifacts) {
        iTermWorkspaceSidecarArtifactRowView *row = [[iTermWorkspaceSidecarArtifactRowView alloc]
            initWithFrame:NSMakeRect(0, rowIndex * rowHeight, rowWidth, rowHeight)];
        row.autoresizingMask = NSViewWidthSizable;
        row.artifact = artifact;
        row.rowExpanded = [artifact.identifier isEqualToString:_expandedArtifactIdentifier];
        row.rowDelegate = self;
        [_artifactStackView addSubview:row];
        [_artifactRowViews addObject:row];
        rowIndex++;
    }
    [self setNeedsLayout:YES];
}

// Drives the detail pane below the artifact stack: the expanded card's trust
// ladder (Produced/Evaluated/Approved/Gate), plus — for a ledger artifact — the
// single-document Console reader below it. A code-change card is ladder-only:
// its console is cleared, so nothing renders beneath the ladder.
- (void)updateExpandedArtifactDetailPane {
    iTermWorkspaceArtifact *expanded = nil;
    for (iTermWorkspaceArtifact *artifact in _artifacts) {
        if ([artifact.identifier isEqualToString:_expandedArtifactIdentifier]) {
            expanded = artifact;
            break;
        }
    }
    [_artifactLadderView setArtifact:expanded];
    if (!expanded || expanded.kind == iTermWorkspaceArtifactKindCodeChange) {
        [self setActiveArtifactPath:nil contents:nil type:nil status:nil title:nil];
        return;
    }
    NSString *lensType = @"";
    switch (expanded.kind) {
        case iTermWorkspaceArtifactKindPlan: lensType = @"PlanArtifact"; break;
        case iTermWorkspaceArtifactKindDebug: lensType = @"DebugArtifact"; break;
        case iTermWorkspaceArtifactKindLearn: lensType = @"LearnArtifact"; break;
        case iTermWorkspaceArtifactKindResearch: lensType = @"ResearchArtifact"; break;
        default: break;
    }
    [self setActiveArtifactPath:expanded.path
                        contents:expanded.contents
                            type:lensType
                          status:iTermWorkspaceArtifactGateWord(expanded.gate)
                           title:expanded.title];
}

#pragma mark - iTermWorkspaceSidecarArtifactRowViewDelegate

- (void)artifactRowViewDidClickBody:(iTermWorkspaceSidecarArtifactRowView *)row {
    NSString *identifier = row.artifact.identifier;
    if (!identifier.length) {
        return;
    }
    _expandedArtifactIdentifier = [identifier isEqualToString:_expandedArtifactIdentifier] ? nil : identifier;
    for (iTermWorkspaceSidecarArtifactRowView *rowView in _artifactRowViews) {
        rowView.rowExpanded = [rowView.artifact.identifier isEqualToString:_expandedArtifactIdentifier];
    }
    [self updateExpandedArtifactDetailPane];
    [self setNeedsLayout:YES];
}

- (void)artifactRowViewDidToggleAdmit:(iTermWorkspaceSidecarArtifactRowView *)row {
    [self toggleAdmitForArtifact:row.artifact];
}

// The ladder's Approved rung hosts the admit affordance when a card is
// expanded; it resolves the expanded artifact and shares the row's toggle path.
- (void)ladderAdmitButtonDidClick:(id)sender {
    for (iTermWorkspaceArtifact *artifact in _artifacts) {
        if ([artifact.identifier isEqualToString:_expandedArtifactIdentifier]) {
            [self toggleAdmitForArtifact:artifact];
            return;
        }
    }
}

- (void)toggleAdmitForArtifact:(iTermWorkspaceArtifact *)artifact {
    if (!artifact.identifier.length) {
        return;
    }
    if (artifact.gate == iTermWorkspaceArtifactGateReady) {
        if ([self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestRevokeArtifactWithIdentifier:)]) {
            [self.delegate workspaceSidecarView:self didRequestRevokeArtifactWithIdentifier:artifact.identifier];
        }
    } else if (artifact.currentDigest.length &&
               [self.delegate respondsToSelector:@selector(workspaceSidecarView:didRequestAdmitArtifactWithIdentifier:digest:)]) {
        [self.delegate workspaceSidecarView:self
      didRequestAdmitArtifactWithIdentifier:artifact.identifier
                                      digest:artifact.currentDigest];
    }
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
    // 0 Context · 1 Web · 2 Design. Switching a destination hides the held
    // document body without destroying it — the chip keeps the file.
    const BOOL wasPreviewing = [self filePreviewActive];
    _showingHeldDocument = NO;
    _selectedModeIndex = MAX(0, MIN(2, selectedModeIndex));
    _modeControl.selectedSegment = _selectedModeIndex;
    [self updateCopy];
    if (wasPreviewing) {
        [self.delegate workspaceSidecarViewDidChangeFilePreview:self];
    }
}

- (void)setPanelExpanded:(BOOL)panelExpanded {
    if (_panelExpanded == panelExpanded) {
        return;
    }
    _panelExpanded = panelExpanded;
    [self updateExpandButton];
    [self setNeedsLayout:YES];
}

- (void)modeControlDidChange:(id)sender {
    self.selectedModeIndex = _modeControl.selectedSegment;
    [self.delegate workspaceSidecarViewDidChangeMode:self];
    [self setNeedsLayout:YES];
}

- (void)documentChipDidClick:(id)sender {
    (void)sender;
    if (!_heldDocumentPath.length) {
        return;
    }
    _showingHeldDocument = YES;
    _modeControl.selectedSegment = -1;
    if (![_filePreviewView.path isEqualToString:_heldDocumentPath]) {
        [_filePreviewView openPath:_heldDocumentPath];
    }
    _filePreviewView.hidden = NO;
    [self setNeedsLayout:YES];
    [self.delegate workspaceSidecarViewDidChangeFilePreview:self];
}

- (void)styleDocumentChip {
    NSString *name = _heldDocumentPath.lastPathComponent ?: @"";
    if (_filePreviewView.isDirty && name.length) {
        name = [name stringByAppendingString:@" ·"];
    }
    const BOOL light = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *color = _showingHeldDocument
        ? [NSColor colorWithCalibratedWhite:(light ? 0.12 : 0.92) alpha:0.92]
        : [NSColor colorWithCalibratedWhite:(light ? 0.30 : 0.62) alpha:0.72];
    _documentChip.attributedTitle = [[NSAttributedString alloc] initWithString:name
                                                                    attributes:@{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:iTermWorkspaceChromeSize(9) weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: color,
        NSKernAttributeName: @0.4,
    }];
    _documentChip.toolTip = _heldDocumentPath;
}

- (void)setFilePreviewDelegate:(id<iTermWorkspaceFileViewerViewDelegate>)delegate {
    _filePreviewView.delegate = delegate;
}

- (BOOL)filePreviewActive {
    return _showingHeldDocument && _heldDocumentPath.length;
}

- (void)showFilePreviewAtPath:(NSString *)path {
    if (!path.length) {
        return;
    }
    if ([_filePreviewView.path isEqualToString:path] && _heldDocumentPath.length) {
        _showingHeldDocument = YES;
        _modeControl.selectedSegment = -1;
        _filePreviewView.hidden = NO;
        [self styleDocumentChip];
        [self setNeedsLayout:YES];
        [self.delegate workspaceSidecarViewDidChangeFilePreview:self];
        return;
    }
    if (_heldDocumentPath.length && ![_heldDocumentPath isEqualToString:path] &&
        _filePreviewView.isDirty && ![_filePreviewView commitIfDirtyOrCancel]) {
        return;
    }
    _heldDocumentPath = [path copy];
    _showingHeldDocument = YES;
    _modeControl.selectedSegment = -1;
    [_filePreviewView openPath:path];
    _filePreviewView.hidden = NO;
    [self styleDocumentChip];
    [self addSubview:_filePreviewView positioned:NSWindowAbove relativeTo:nil];
    [self setNeedsLayout:YES];
    [self.delegate workspaceSidecarViewDidChangeFilePreview:self];
}

- (void)hideFilePreview {
    if (!_heldDocumentPath.length && _filePreviewView.hidden) {
        return;
    }
    if (_filePreviewView.isDirty && ![_filePreviewView commitIfDirtyOrCancel]) {
        return;
    }
    _heldDocumentPath = nil;
    _showingHeldDocument = NO;
    [_filePreviewView reset];
    _filePreviewView.hidden = YES;
    [self setNeedsLayout:YES];
    [self.delegate workspaceSidecarViewDidChangeFilePreview:self];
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
    // A page opening a window (window.open, a sign-in popup) passes WebKit's
    // configuration, and the tab must be made from it: WebKit throws when
    // handed any other web view, and only that configuration keeps the popup
    // tied to its opener. Tabs the user opens come from the browser adapter,
    // which vends WKWebViews with the iterm2-about: scheme handlers wired up
    // (bookmarks / history / settings pages).
    WKWebView *webView = (configuration
                          ? [self newBrowserWebViewWithConfiguration:configuration]
                          : ([_browserAdapter createTabWebView] ?: [self newBrowserWebView]));
    // No autoresizing, as for the Design Lab view: -layout sets the frame, and
    // a sizable zero frame would hold the panel at its width when the tab opened.
    webView.autoresizingMask = NSViewNotSizable;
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

- (NSString *)designLabSerializeSourceScript {
    if (_designLabSerializeSourceScript.length) {
        return _designLabSerializeSourceScript;
    }
    NSString *path = [NSBundle.mainBundle pathForResource:@"design-lab-serialize-source" ofType:@"js"];
    _designLabSerializeSourceScript = [[NSString alloc] initWithContentsOfFile:path ?: @""
                                                                      encoding:NSUTF8StringEncoding
                                                                         error:nil];
    return _designLabSerializeSourceScript ?: @"";
}

- (NSString *)designLabDismissOverlaysScript {
    if (_designLabDismissOverlaysScript.length) {
        return _designLabDismissOverlaysScript;
    }
    NSString *path = [NSBundle.mainBundle pathForResource:@"design-lab-dismiss-overlays" ofType:@"js"];
    _designLabDismissOverlaysScript = [[NSString alloc] initWithContentsOfFile:path ?: @""
                                                                      encoding:NSUTF8StringEncoding
                                                                         error:nil];
    return _designLabDismissOverlaysScript ?: @"";
}

- (void)recordDesignLabOverlayVendors:(id)vendors {
    if (![vendors isKindOfClass:NSArray.class]) {
        return;
    }
    if (!_designLabOverlayVendors) {
        _designLabOverlayVendors = [NSMutableArray array];
    }
    for (id item in (NSArray *)vendors) {
        if (![item isKindOfClass:NSString.class] || ![item length]) {
            continue;
        }
        if (![_designLabOverlayVendors containsObject:item]) {
            [_designLabOverlayVendors addObject:item];
        }
    }
}

/**
 * Defense in depth for captured HTML: drop leftover script tags if the
 * in-page serializer was unavailable. Does not touch stylesheets or images.
 */
- (NSString *)designLabHTMLByStrippingScriptLoads:(NSString *)html {
    if (!html.length) {
        return html;
    }
    NSError *error = nil;
    NSRegularExpression *scripts = [NSRegularExpression regularExpressionWithPattern:
                                    @"<script\\b[^>]*>[\\s\\S]*?</script\\s*>|<script\\b[^>]*/?>"
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:&error];
    if (!scripts) {
        return html;
    }
    return [scripts stringByReplacingMatchesInString:html
                                             options:0
                                               range:NSMakeRange(0, html.length)
                                        withTemplate:@""];
}

- (void)deliverDesignLabNativeExtractionResult:(NSDictionary *)result captureId:(NSString *)captureId {
    if (!result || !_designLabSidecarWebView) {
        return;
    }
    NSDictionary *payload = @{
        @"captureId": captureId ?: @"",
        @"evidence": result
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
    // Liveness guard: this webview is shared with remote URL analysis. If an analyze run
    // starts (bumping the generation) or a different source is loaded while this
    // evaluation is in flight, the pending result describes a page the webview no longer
    // shows — it must not deliver mid-analyze.
    const NSInteger generation = _designLabAnalyzeGeneration;
    [_designLabExtractionWebView evaluateJavaScript:script
                                  completionHandler:^(id result, NSError *error) {
        if (self->_designLabAnalyzingRemoteURL ||
            generation != self->_designLabAnalyzeGeneration ||
            ![self->_designLabExtractionSourceURL isEqual:sourceURL]) {
            return;
        }
        if (error) {
            NSLog(@"Design Lab extraction failed: %@", error.localizedDescription ?: @"WebKit error");
            [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction failed"];
            return;
        }
        if (![result isKindOfClass:NSDictionary.class]) {
            [self deliverDesignLabNativeStatus:@"error" detail:@"Extraction returned no evidence"];
            return;
        }
        [self deliverDesignLabNativeExtractionResult:(NSDictionary *)result
                                           captureId:self->_designLabCaptureId ?: @""];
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

#pragma mark - Design Lab capture identity + retention

/**
 * Mint the identity of the capture native is about to retain.
 *
 * Minting must never mutate `_designLabAnalyzeGeneration`: minting happens mid-delivery
 * (deliverRemoteAnalyzeResult), and bumping the run counter there retires the live run
 * out from under its own continuations. Uniqueness comes from a timestamp plus a
 * monotonic per-view sequence instead; the generation counter is bumped exactly where a
 * run starts (handleDesignLabAnalyzeUrl:) and where it ends
 * (teardownDesignLabRemoteAnalyzeWithError:).
 *
 * Both paths mint: uploads are Phase 1, not an exotic case, and an upload with no id would
 * either fail export validation or skip the identity check entirely.
 */
- (NSString *)mintDesignLabCaptureIdWithSlug:(NSString *)slug {
    _designLabCaptureIdSequence += 1;
    NSString *safeSlug = [self designLabSlugForPackage:@{ @"name": slug ?: @"capture" }
                                              fallback:@"capture"];
    return [NSString stringWithFormat:@"%@-%lld-%ld",
            safeSlug,
            (long long)NSDate.date.timeIntervalSince1970,
            (long)_designLabCaptureIdSequence];
}

/** Take ownership of what this capture produced. Survives analyze teardown by design. */
- (void)retainDesignLabCaptureWithId:(NSString *)captureId
                            sections:(NSArray<NSString *> *)sections
                          sourceHTML:(NSString *)sourceHTML {
    _designLabCaptureId = captureId;
    _designLabRetainedSections = [sections copy] ?: @[];
    _designLabRetainedSourceHTML = [sourceHTML copy] ?: @"";
}

#pragma mark - Design Lab remote URL analysis (Phase 2)

// Upper bound on scroll-through sections captured per analyze pass (guards infinite scroll).
static const NSInteger iTermDesignLabMaxSections = 12;
// Downscaled snapshot width (points) — keeps section data URIs light for the bridge.
static const CGFloat iTermDesignLabSectionSnapshotWidth = 600;

// Readiness gate for the first snapshot. The page is polled until it stops changing
// rather than waited on for a fixed interval: preloaders, lazy hydration, and late
// fonts each clear on their own schedule, so a constant tuned to one site is wrong for
// the next. isidor.ai delivered 3 of its 10 sections as a GSAP preloader under the
// previous fixed 0.9s delay — the top three viewport-heights of the page were never
// captured with content at all (Coms D-3/32, /33).
static const CGFloat iTermDesignLabReadinessProbeWidth = 64;
static const NSTimeInterval iTermDesignLabReadinessProbeInterval = 0.30;
// Hard ceiling. A page that animates forever must not hang the run; capture anyway.
static const NSInteger iTermDesignLabReadinessMaxProbes = 20;
// Consecutive unchanged probes required before the page counts as settled. Two (three
// frames, ~0.9s) rather than one, so a preloader that pauses mid-animation can't pass.
static const NSInteger iTermDesignLabReadinessStableStreak = 2;
// Share of fingerprint bytes allowed to differ and still read as unchanged.
static const double iTermDesignLabReadinessTolerance = 0.01;
// Blank test: share of pixels allowed to differ from the first pixel, and the
// per-channel slack that counts as "the same colour". A frame that passes this is
// treated as not-yet-ready rather than settled — see the fingerprint doc comment.
//
// Deliberately tight, and the value is measured rather than guessed. Rendering test
// scenes at 1440×1600 and downscaling to the 64pt probe (4544 px) gives: an unpainted
// frame 0 differing px, a single headline on an otherwise empty page 9, a nav plus a
// paragraph 72. At 0.005 (22 px) the sparse-headline case is misread as blank — which
// would ride every minimalist page to the readiness ceiling and report "never rendered"
// falsely. 0.001 (≈4 px) separates "nothing painted" from "sparse but painted" with
// margin on both sides. An unpainted page is exactly uniform, so it needs no slack.
static const double iTermDesignLabReadinessBlankTolerance = 0.001;
static const int iTermDesignLabReadinessBlankChannelSlack = 4;
// Overlay dismiss is part of readiness, not a second pass. Cap attempts so a
// sheet that refuses to die cannot consume the whole probe budget.
static const NSInteger iTermDesignLabOverlayDismissMaxAttempts = 3;

// Hard ceiling on a whole analyze run, measured from the moment Analyze is pressed.
// Distinct from the readiness ceiling, which only bounds the wait before the first
// snapshot: this bounds everything, including a navigation that never completes.
// over-stimulated.com needed ~76s just to reach `load` (Coms D-3/41 §2), so this is
// deliberately generous — it exists to end hangs, not to enforce a performance budget.
// 240s because per-section extraction passes now run inside the loop: 12 sections x
// (settle + snapshot + extraction) plus serialization can exceed two minutes on a
// heavy page.
static const NSTimeInterval iTermDesignLabAnalyzeRunTimeout = 240.0;

// Virtual-scroll fallback: settle time after a synthesized WheelEvent before snapshotting,
// and the "scroll did not advance" slack in pixels.
static const NSTimeInterval iTermDesignLabVirtualScrollSettleInterval = 0.6;
static const CGFloat iTermDesignLabVirtualScrollSlack = 2;
// Consecutive near-identical section fingerprints that mean "end of page" (both modes).
static const NSInteger iTermDesignLabMaxDuplicateSections = 2;
// Cap on a stored section PNG data URI (~3MB of PNG, base64-inflated) — oversized frames
// are skipped rather than retained (12 sections x unbounded PNG would exhaust the bridge).
static const NSUInteger iTermDesignLabMaxSectionDataURILength = 4 * 1024 * 1024;

- (void)handleDesignLabAnalyzeUrl:(NSString *)urlString {
    NSString *trimmed = [urlString stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURL *url = trimmed.length ? [NSURL URLWithString:trimmed] : nil;
    NSString *scheme = url.scheme.lowercaseString;
    if (!url || !([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"])) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"Enter a valid http(s) URL"];
        return;
    }
    if (_designLabAnalyzingRemoteURL) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"Already analyzing a URL"];
        return;
    }
    // Retire anything still in flight from a previous run before starting this one.
    _designLabAnalyzeGeneration += 1;
    // No capture loop belongs to this run yet — a fresh run must not inherit the
    // previous run's started-generation, or didFinish would never start its loop.
    _designLabCaptureStartedGeneration = 0;
    _designLabAnalyzingRemoteURL = YES;
    _designLabAnalyzeURL = url;
    _designLabSectionShots = [NSMutableArray array];
    _designLabExtractionSourceURL = nil;
    _designLabOverlaysDismissed = NO;
    _designLabOverlayVendors = [NSMutableArray array];
    _designLabOverlayDismissAttempts = 0;
    _designLabVirtualScrollMode = NO;
    _designLabVirtualScrollSteps = 0;
    _designLabLastSectionFingerprint = nil;
    _designLabDuplicateSectionStreak = 0;
    _designLabLatestExtractionEvidence = nil;
    // Snapshots require the extraction webview to render; it stays offscreen (-20000).
    _designLabExtractionWebView.hidden = NO;
    [self deliverDesignLabNativeStatus:@"analyzing" detail:url.host ?: url.absoluteString];
    [_designLabExtractionWebView loadRequest:[NSURLRequest requestWithURL:url]];
    [self armDesignLabAnalyzeTimeoutForGeneration:_designLabAnalyzeGeneration];
}

/**
 * Bound the whole run. The readiness ceiling only covers the wait before the first
 * snapshot; nothing covered a navigation that never finishes, so a page that never
 * fires `didFinishNavigation` parked the panel in "Analyzing…" permanently with no
 * way out (Coms D-3/40, /41). Fires only if this generation is still the live one,
 * so a completed or canceled run leaves it inert.
 */
- (void)armDesignLabAnalyzeTimeoutForGeneration:(NSInteger)generation {
    __weak __typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(iTermDesignLabAnalyzeRunTimeout * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        // Distinguish "never got in" from "died mid-run" — the remedies differ, and the
        // user should not be told the page failed to load when we were already capturing.
        const BOOL captureStarted = (strongSelf->_designLabCaptureStartedGeneration == generation);
        [strongSelf teardownDesignLabRemoteAnalyzeWithError:
            captureStarted
                ? [NSString stringWithFormat:@"Capture timed out after %.0fs mid-run",
                                             iTermDesignLabAnalyzeRunTimeout]
                : [NSString stringWithFormat:@"Analysis timed out after %.0fs — the page never finished loading",
                                             iTermDesignLabAnalyzeRunTimeout]];
    });
}

/**
 * User-initiated stop. Reuses the existing teardown, which already bumps the
 * generation counter every async hop checks — so the readiness probes, the
 * scroll-through, and the extraction all retire themselves on their next hop.
 *
 * Torn down with a nil detail so teardown stays silent, then reported as
 * `"canceled"` rather than `"error"`: a deliberate choice by the user is not a
 * failure, and the status vocabulary now carries that distinction
 * (`NativeStatusValue`, native.ts — Coms D-3/43).
 */
- (void)handleDesignLabCancelAnalyze {
    if (!_designLabAnalyzingRemoteURL) {
        return;
    }
    [self teardownDesignLabRemoteAnalyzeWithError:nil];
    [self deliverDesignLabNativeStatus:@"canceled" detail:@"Analysis canceled"];
}

/** YES only while `generation` is still the live analyze run. */
- (BOOL)designLabAnalyzeGenerationIsLive:(NSInteger)generation {
    return _designLabAnalyzingRemoteURL && generation == _designLabAnalyzeGeneration;
}

/**
 * Does a finished navigation belong to the URL we were asked to analyze? The teardown
 * blank-reload and any in-page redirect chatter must never be mistaken for the target,
 * or they start a second capture loop against the wrong document.
 */
- (BOOL)designLabNavigationMatchesAnalyzeTarget:(NSURL *)finishedURL {
    if (!finishedURL || !_designLabAnalyzeURL) {
        return NO;
    }
    NSString *scheme = finishedURL.scheme.lowercaseString;
    if (!([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"])) {
        return NO;  // about:blank / the idle placeholder
    }
    // Host equality is the useful test: sites routinely redirect path, add/strip "www",
    // or append tracking params between the request and the committed document.
    NSString *finishedHost = finishedURL.host.lowercaseString ?: @"";
    NSString *targetHost = _designLabAnalyzeURL.host.lowercaseString ?: @"";
    NSString *(^bare)(NSString *) = ^NSString *(NSString *host) {
        return [host hasPrefix:@"www."] ? [host substringFromIndex:4] : host;
    };
    return finishedHost.length > 0 && [bare(finishedHost) isEqualToString:bare(targetHost)];
}

/**
 * Downsampled raw bytes of a snapshot, used only to tell "this frame differs from the
 * last" apart from "the page stopped moving". Deliberately tiny: at 64pt wide,
 * antialiasing and rasterization noise average out, so a match means layout settled
 * rather than that two frames are bit-identical.
 *
 * Kept separate from `designLabPNGDataURIFromImage:` because this operates on the raw
 * bitmap before any encoding — the same place the blank check belongs (Coms D-3/34).
 *
 * `outBlank` reports whether the frame is a near-uniform field of one colour. The
 * readiness gate needs it because **a blank page is maximally stable**: two identical
 * blank frames satisfy a pure stability test perfectly, so "hasn't started rendering"
 * and "has finished rendering" are indistinguishable without it (Coms D-3/41 §3).
 */
- (NSData *)designLabReadinessFingerprintForImage:(NSImage *)image isBlank:(BOOL *)outBlank {
    if (outBlank) {
        *outBlank = NO;
    }
    if (!image) {
        return nil;
    }
    CGImageRef cgImage = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (!cgImage) {
        return nil;
    }
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cgImage];
    const unsigned char *bytes = rep.bitmapData;
    const NSInteger bytesPerRow = rep.bytesPerRow;
    const NSInteger length = bytesPerRow * rep.pixelsHigh;
    if (!bytes || length <= 0) {
        return nil;
    }
    // Compare every pixel to the first one, on colour channels only — alpha is
    // uniformly opaque in these snapshots and would mask a real difference.
    const NSInteger bytesPerPixel = rep.bitsPerPixel / 8;
    if (outBlank && bytesPerPixel >= 3) {
        const NSInteger width = rep.pixelsWide;
        const NSInteger height = rep.pixelsHigh;
        const NSInteger totalPixels = width * height;
        const NSInteger budget = (NSInteger)(totalPixels * iTermDesignLabReadinessBlankTolerance);
        NSInteger differing = 0;
        BOOL blank = totalPixels > 0;
        for (NSInteger y = 0; y < height && blank; y++) {
            const unsigned char *row = bytes + (y * bytesPerRow);
            for (NSInteger x = 0; x < width; x++) {
                const unsigned char *pixel = row + (x * bytesPerPixel);
                if (abs((int)pixel[0] - (int)bytes[0]) > iTermDesignLabReadinessBlankChannelSlack ||
                    abs((int)pixel[1] - (int)bytes[1]) > iTermDesignLabReadinessBlankChannelSlack ||
                    abs((int)pixel[2] - (int)bytes[2]) > iTermDesignLabReadinessBlankChannelSlack) {
                    if (++differing > budget) {
                        blank = NO;
                        break;
                    }
                }
            }
        }
        *outBlank = blank;
    }
    return [NSData dataWithBytes:bytes length:(NSUInteger)length];
}

/** YES when two fingerprints differ by less than the tolerance. */
- (BOOL)designLabReadinessFingerprint:(NSData *)lhs matchesFingerprint:(NSData *)rhs {
    if (!lhs || !rhs || lhs.length == 0 || lhs.length != rhs.length) {
        return NO;
    }
    const unsigned char *a = lhs.bytes;
    const unsigned char *b = rhs.bytes;
    const NSUInteger budget = (NSUInteger)(lhs.length * iTermDesignLabReadinessTolerance);
    NSUInteger differing = 0;
    for (NSUInteger i = 0; i < lhs.length; i++) {
        if (a[i] != b[i] && ++differing > budget) {
            return NO;
        }
    }
    return YES;
}

- (void)beginDesignLabRemoteCaptureForGeneration:(NSInteger)generation {
    // Dismiss known legal chrome first. A stable cookie sheet is maximally
    // stable, so the readiness gate would otherwise snapshot the overlay.
    [self designLabDismissOverlaysThenWaitForGeneration:generation
                                                  probe:0
                                                 streak:0
                                        lastFingerprint:nil
                                              lastBlank:NO];
}

- (void)designLabDismissOverlaysThenWaitForGeneration:(NSInteger)generation
                                                probe:(NSInteger)probe
                                               streak:(NSInteger)streak
                                      lastFingerprint:(NSData *)lastFingerprint
                                            lastBlank:(BOOL)lastBlank {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    NSString *script = [self designLabDismissOverlaysScript];
    const BOOL canAttempt = script.length > 0 &&
        _designLabOverlayDismissAttempts < iTermDesignLabOverlayDismissMaxAttempts;
    if (!canAttempt) {
        [self designLabWaitForReadinessForGeneration:generation
                                               probe:probe
                                              streak:streak
                                     lastFingerprint:lastFingerprint
                                           lastBlank:lastBlank];
        return;
    }
    _designLabOverlayDismissAttempts += 1;
    __weak __typeof(self) weakSelf = self;
    [_designLabExtractionWebView evaluateJavaScript:script
                                  completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        BOOL dismissed = NO;
        if ([result isKindOfClass:NSDictionary.class]) {
            NSDictionary *payload = (NSDictionary *)result;
            dismissed = [payload[@"dismissed"] boolValue];
            [strongSelf recordDesignLabOverlayVendors:payload[@"vendors"]];
        }
        if (dismissed) {
            strongSelf->_designLabOverlaysDismissed = YES;
            [strongSelf deliverDesignLabNativeStatus:@"analyzing"
                                              detail:@"dismissing legal overlay"];
            [strongSelf designLabWaitForReadinessForGeneration:generation
                                                       probe:probe
                                                      streak:0
                                             lastFingerprint:nil
                                                   lastBlank:NO];
            return;
        }
        [strongSelf designLabWaitForReadinessForGeneration:generation
                                                   probe:probe
                                                  streak:streak
                                         lastFingerprint:lastFingerprint
                                               lastBlank:lastBlank];
    }];
}

/**
 * Poll the extraction webview until two consecutive probes come back unchanged, then
 * start the scroll-through. Recursive rather than looping because every step is an async
 * snapshot; each hop re-checks generation liveness so a retired run stops here.
 *
 * `lastBlank` exists only so the ceiling can say which failure happened. Both a
 * perpetually-animating page and a never-painting page exhaust the probes, and
 * reporting "still changing" for an empty frame would be a false status — the exact
 * class of unearned claim this pipeline is supposed to refuse.
 */
- (void)designLabWaitForReadinessForGeneration:(NSInteger)generation
                                         probe:(NSInteger)probe
                                        streak:(NSInteger)streak
                               lastFingerprint:(NSData *)lastFingerprint
                                     lastBlank:(BOOL)lastBlank {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    if (probe >= iTermDesignLabReadinessMaxProbes) {
        // Never settled. A capture of a moving page is still evidence; a hung run isn't.
        // Say so rather than presenting the result as though the page had come to rest.
        [self deliverDesignLabNativeStatus:@"analyzing"
                                    detail:(lastBlank
                                            ? @"page never rendered — capturing anyway"
                                            : @"page still changing — capturing anyway")];
        [self captureDesignLabSectionAtOffset:0 generation:generation];
        return;
    }
    __weak __typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(iTermDesignLabReadinessProbeInterval * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        WKSnapshotConfiguration *config = [[WKSnapshotConfiguration alloc] init];
        config.snapshotWidth = @(iTermDesignLabReadinessProbeWidth);
        [strongSelf->_designLabExtractionWebView takeSnapshotWithConfiguration:config
                                                            completionHandler:^(NSImage *image, NSError *error) {
            __strong __typeof(weakSelf) innerSelf = weakSelf;
            if (!innerSelf || ![innerSelf designLabAnalyzeGenerationIsLive:generation]) {
                return;
            }
            BOOL isBlank = NO;
            NSData *fingerprint = [innerSelf designLabReadinessFingerprintForImage:image
                                                                           isBlank:&isBlank];
            // A failed probe is "not settled", not "settled" — never fail open here.
            // A *blank* probe is likewise not settled: an empty frame is perfectly
            // stable against the next empty frame, so without this the gate exits at
            // its 0.9s floor on any page that hasn't painted yet, which is exactly the
            // fixed delay it replaced (Coms D-3/41 §3). A page that is genuinely blank
            // never streaks and rides to the ceiling, which is the correct outcome.
            const NSInteger nextStreak =
                (fingerprint && !isBlank &&
                 [innerSelf designLabReadinessFingerprint:fingerprint
                                       matchesFingerprint:lastFingerprint]) ? streak + 1 : 0;
            if (nextStreak >= iTermDesignLabReadinessStableStreak) {
                [innerSelf captureDesignLabSectionAtOffset:0 generation:generation];
                return;
            }
            [innerSelf designLabDismissOverlaysThenWaitForGeneration:generation
                                                              probe:probe + 1
                                                             streak:nextStreak
                                                    lastFingerprint:fingerprint
                                                          lastBlank:isBlank];
        }];
    });
}

- (void)captureDesignLabSectionAtOffset:(CGFloat)offset generation:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    __weak __typeof(self) weakSelf = self;
    // behavior:'instant' — the default 'auto' honors CSS scroll-behavior:smooth, which
    // would leave scrollY short of the target when read back synchronously.
    NSString *scrollJS = [NSString stringWithFormat:
        @"(function(){window.scrollTo({top:%f,left:0,behavior:'instant'});var d=document.documentElement,b=document.body||d;"
        @"return {y:window.scrollY||0,h:Math.max(d.scrollHeight||0,b.scrollHeight||0),"
        @"vh:window.innerHeight||d.clientHeight||0,vw:window.innerWidth||d.clientWidth||0};})();", offset];
    [_designLabExtractionWebView evaluateJavaScript:scrollJS completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        if (error || ![result isKindOfClass:NSDictionary.class]) {
            [strongSelf finishDesignLabRemoteCaptureForGeneration:generation];
            return;
        }
        NSDictionary *metrics = (NSDictionary *)result;
        const CGFloat scrolledY = [metrics[@"y"] doubleValue];
        CGFloat pageHeight = [metrics[@"h"] doubleValue];
        CGFloat viewportHeight = [metrics[@"vh"] doubleValue];
        const CGFloat viewportWidth = [metrics[@"vw"] doubleValue];
        // Virtual-scroll detection: a scroll-hijacked page (Lenis/GSAP-style) ignores
        // scrollTo, so scrollY does not advance past where the previous section left it.
        // The previousOffset comparison matters — a normal page's last partial section
        // also lands short of target (clamped at max scroll) and must not trip this.
        const CGFloat step = viewportHeight > 0 ? viewportHeight : 800;
        const CGFloat previousOffset = offset - step;
        const BOOL scrollDidNotAdvance = offset > 0 &&
            scrolledY < offset - iTermDesignLabVirtualScrollSlack &&
            scrolledY <= previousOffset + iTermDesignLabVirtualScrollSlack;
        if (scrollDidNotAdvance && !strongSelf->_designLabVirtualScrollMode) {
            [strongSelf enterDesignLabVirtualScrollModeWithViewportHeight:viewportHeight
                                                            viewportWidth:viewportWidth
                                                               generation:generation];
            return;
        }
        // Let lazy-load / scroll-reveal settle, then snapshot this section.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [strongSelf snapshotDesignLabSectionFromOffset:offset
                                                pageHeight:pageHeight
                                            viewportHeight:viewportHeight
                                             viewportWidth:viewportWidth
                                                generation:generation];
        });
    }];
}

/**
 * Lenis/GSAP-style virtual scroll pins the document to one viewport (scrollHeight ==
 * innerHeight) and moves content by transform in response to wheel input. scrollTo is a
 * no-op there, so the run switches to synthesized WheelEvents — dispatched on both
 * window and the element under the viewport centre, because implementations listen at
 * either level.
 */
- (void)enterDesignLabVirtualScrollModeWithViewportHeight:(CGFloat)viewportHeight
                                            viewportWidth:(CGFloat)viewportWidth
                                               generation:(NSInteger)generation {
    _designLabVirtualScrollMode = YES;
    _designLabVirtualScrollSteps = 0;
    [self deliverDesignLabNativeStatus:@"analyzing"
                                detail:@"virtual scroll detected — synthesizing scroll input"];
    [self captureDesignLabVirtualSectionWithViewportHeight:viewportHeight
                                             viewportWidth:viewportWidth
                                                generation:generation];
}

- (void)captureDesignLabVirtualSectionWithViewportHeight:(CGFloat)viewportHeight
                                           viewportWidth:(CGFloat)viewportWidth
                                              generation:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    if (_designLabVirtualScrollSteps >= iTermDesignLabMaxSections) {
        [self finishDesignLabRemoteCaptureForGeneration:generation];
        return;
    }
    _designLabVirtualScrollSteps += 1;
    __weak __typeof(self) weakSelf = self;
    const CGFloat wheelDelta = viewportHeight > 0 ? viewportHeight : 800;
    const CGFloat centerX = viewportWidth > 0 ? viewportWidth / 2 : 720;
    const CGFloat centerY = wheelDelta / 2;
    NSString *wheelJS = [NSString stringWithFormat:
        @"(function(){var o={bubbles:true,cancelable:true,deltaY:%f,deltaMode:0};"
        @"window.dispatchEvent(new WheelEvent('wheel',o));"
        @"var el=document.elementFromPoint(%f,%f);"
        @"if(el){el.dispatchEvent(new WheelEvent('wheel',o));}return true;})();",
        wheelDelta, centerX, centerY];
    [_designLabExtractionWebView evaluateJavaScript:wheelJS completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        // Give the page's wheel/rAF handlers time to move content, then snapshot.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(iTermDesignLabVirtualScrollSettleInterval * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [strongSelf snapshotDesignLabSectionFromOffset:0
                                                pageHeight:0
                                            viewportHeight:viewportHeight
                                             viewportWidth:viewportWidth
                                                generation:generation];
        });
    }];
}

- (void)snapshotDesignLabSectionFromOffset:(CGFloat)offset
                                pageHeight:(CGFloat)pageHeight
                            viewportHeight:(CGFloat)viewportHeight
                             viewportWidth:(CGFloat)viewportWidth
                                generation:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    __weak __typeof(self) weakSelf = self;
    WKSnapshotConfiguration *config = [[WKSnapshotConfiguration alloc] init];
    config.snapshotWidth = @(iTermDesignLabSectionSnapshotWidth);
    [_designLabExtractionWebView takeSnapshotWithConfiguration:config
                                            completionHandler:^(NSImage *image, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        [strongSelf processDesignLabSectionSnapshot:image
                                             offset:offset
                                         pageHeight:pageHeight
                                     viewportHeight:viewportHeight
                                      viewportWidth:viewportWidth
                                         generation:generation];
    }];
}

/**
 * Dedup + bookkeeping for one section snapshot, shared by both capture modes. A frame
 * near-identical to the previous section (readiness fingerprint + tolerance) is not
 * appended and not counted; two consecutive duplicates mean the page stopped moving —
 * end of page in normal mode, end of virtual content in virtual mode.
 */
- (void)processDesignLabSectionSnapshot:(NSImage *)image
                                 offset:(CGFloat)offset
                             pageHeight:(CGFloat)pageHeight
                         viewportHeight:(CGFloat)viewportHeight
                          viewportWidth:(CGFloat)viewportWidth
                             generation:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    NSData *fingerprint = [self designLabReadinessFingerprintForImage:image isBlank:NULL];
    if (fingerprint &&
        [self designLabReadinessFingerprint:fingerprint
                         matchesFingerprint:_designLabLastSectionFingerprint]) {
        _designLabDuplicateSectionStreak += 1;
        if (_designLabDuplicateSectionStreak >= iTermDesignLabMaxDuplicateSections) {
            [self finishDesignLabRemoteCaptureForGeneration:generation];
            return;
        }
        [self advanceDesignLabCaptureFromOffset:offset
                                     pageHeight:pageHeight
                                 viewportHeight:viewportHeight
                                  viewportWidth:viewportWidth
                                     generation:generation];
        return;
    }
    _designLabDuplicateSectionStreak = 0;
    if (fingerprint) {
        _designLabLastSectionFingerprint = fingerprint;
    }
    NSString *dataURI = [self designLabPNGDataURIFromImage:image];
    if (dataURI.length > iTermDesignLabMaxSectionDataURILength) {
        // Skip storing oversized frames rather than blowing up the bridge payload.
        NSLog(@"Design Lab section snapshot too large (%@ chars) — skipped", @(dataURI.length));
        dataURI = nil;
    }
    if (!dataURI.length) {
        [self advanceDesignLabCaptureFromOffset:offset
                                     pageHeight:pageHeight
                                 viewportHeight:viewportHeight
                                  viewportWidth:viewportWidth
                                     generation:generation];
        return;
    }
    [_designLabSectionShots addObject:dataURI];
    // Report what was actually appended — not a pre-counted guess.
    [self deliverDesignLabNativeStatus:@"analyzing"
                                detail:[NSString stringWithFormat:@"capturing section %@",
                                        @(_designLabSectionShots.count)]];
    // Per-section extraction: the script accumulates merged evidence in
    // window.__aurelianEvidenceV2 across evaluations, so the latest pass is always the
    // most complete. Virtual-scroll DOM in particular is only observable while mounted
    // at this scroll position.
    __weak __typeof(self) weakSelf = self;
    [self runDesignLabExtractionPassForGeneration:generation completion:^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf advanceDesignLabCaptureFromOffset:offset
                                           pageHeight:pageHeight
                                       viewportHeight:viewportHeight
                                        viewportWidth:viewportWidth
                                           generation:generation];
    }];
}

/** One extraction pass mid-capture. Keeps only the latest merged result. */
- (void)runDesignLabExtractionPassForGeneration:(NSInteger)generation
                                     completion:(void (^)(void))completion {
    NSString *script = [self designLabSidecarExtractionScript];
    if (!script.length) {
        completion();
        return;
    }
    __weak __typeof(self) weakSelf = self;
    [_designLabExtractionWebView evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            // Retired mid-pass: no completion — the run's continuations are dead anyway.
            return;
        }
        if (!error && [result isKindOfClass:NSDictionary.class]) {
            strongSelf->_designLabLatestExtractionEvidence = (NSDictionary *)result;
        }
        completion();
    }];
}

- (void)advanceDesignLabCaptureFromOffset:(CGFloat)offset
                               pageHeight:(CGFloat)pageHeight
                           viewportHeight:(CGFloat)viewportHeight
                            viewportWidth:(CGFloat)viewportWidth
                               generation:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    if (_designLabVirtualScrollMode) {
        if (_designLabVirtualScrollSteps >= iTermDesignLabMaxSections ||
            _designLabSectionShots.count >= iTermDesignLabMaxSections) {
            [self finishDesignLabRemoteCaptureForGeneration:generation];
            return;
        }
        [self captureDesignLabVirtualSectionWithViewportHeight:viewportHeight
                                                 viewportWidth:viewportWidth
                                                    generation:generation];
        return;
    }
    CGFloat step = viewportHeight > 0 ? viewportHeight : 800;
    CGFloat nextOffset = offset + step;
    BOOL more = viewportHeight > 0 &&
                nextOffset < pageHeight - 1 &&
                _designLabSectionShots.count < iTermDesignLabMaxSections;
    if (more) {
        [self captureDesignLabSectionAtOffset:nextOffset generation:generation];
        return;
    }
    // A document that reports exactly one viewport of scrollable height may still be a
    // virtual-scroll page whose content never enters document flow (scrollHeight ==
    // innerHeight). Try wheel input before settling for a single section.
    if (viewportHeight > 0 && pageHeight <= viewportHeight + 1) {
        [self enterDesignLabVirtualScrollModeWithViewportHeight:viewportHeight
                                                  viewportWidth:viewportWidth
                                                     generation:generation];
        return;
    }
    [self finishDesignLabRemoteCaptureForGeneration:generation];
}

- (NSString *)designLabPNGDataURIFromImage:(NSImage *)image {
    if (!image) {
        return nil;
    }
    CGImageRef cgImage = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (!cgImage) {
        return nil;
    }
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithCGImage:cgImage];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (!png.length) {
        return nil;
    }
    return [@"data:image/png;base64," stringByAppendingString:[png base64EncodedStringWithOptions:0]];
}

- (void)finishDesignLabRemoteCaptureForGeneration:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    if (_designLabSectionShots.count == 0) {
        // Zero sections is a failed capture, not an empty success.
        [self teardownDesignLabRemoteAnalyzeWithError:@"capture produced no usable sections"];
        return;
    }
    if (_designLabVirtualScrollMode) {
        [self deliverDesignLabNativeStatus:@"analyzing"
                                    detail:[NSString stringWithFormat:@"virtual scroll detected — captured %@ sections",
                                            @(_designLabSectionShots.count)]];
    }
    // Return to the top (best-effort) so the page is left in a natural state. The
    // evidence delivered next is the accumulated per-section result, so this scroll no
    // longer gates extraction.
    __weak __typeof(self) weakSelf = self;
    [_designLabExtractionWebView evaluateJavaScript:@"window.scrollTo(0,0);"
                                  completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        [strongSelf deliverDesignLabEvidenceAndFinishForGeneration:generation];
    }];
}

/**
 * Deliver the evidence accumulated by the per-section passes. Guarantees at least one
 * evaluation even when the scroll-through appended no fresh section before finishing
 * (a capture whose only snapshots were duplicates reaches here with nothing).
 */
- (void)deliverDesignLabEvidenceAndFinishForGeneration:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    if (_designLabLatestExtractionEvidence) {
        [self serializeDesignLabSourceAndDeliverForGeneration:generation];
        return;
    }
    NSString *script = [self designLabSidecarExtractionScript];
    if (!script.length) {
        [self teardownDesignLabRemoteAnalyzeWithError:@"Design Lab extraction script unavailable"];
        return;
    }
    __weak __typeof(self) weakSelf = self;
    [_designLabExtractionWebView evaluateJavaScript:script completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || ![strongSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        if (error || ![result isKindOfClass:NSDictionary.class]) {
            [strongSelf teardownDesignLabRemoteAnalyzeWithError:error.localizedDescription ?: @"Extraction returned no evidence"];
            return;
        }
        strongSelf->_designLabLatestExtractionEvidence = (NSDictionary *)result;
        [strongSelf serializeDesignLabSourceAndDeliverForGeneration:generation];
    }];
}

- (void)serializeDesignLabSourceAndDeliverForGeneration:(NSInteger)generation {
    if (![self designLabAnalyzeGenerationIsLive:generation]) {
        return;
    }
    NSDictionary *evidence = _designLabLatestExtractionEvidence;
    if (!evidence) {
        [self teardownDesignLabRemoteAnalyzeWithError:@"Extraction returned no evidence"];
        return;
    }
    NSURL *analyzeURL = _designLabAnalyzeURL;
    NSArray<NSString *> *shots = [_designLabSectionShots copy] ?: @[];
    NSMutableDictionary *evidenceResult = [evidence mutableCopy];
    evidenceResult[@"overlays"] = @{
        @"dismissed": @(_designLabOverlaysDismissed),
        @"vendors": [_designLabOverlayVendors copy] ?: @[]
    };
    // Serialize a script-stripped clone. Tokens already came from the live
    // DOM; this HTML is only reconstruction + export, and must not re-hit
    // the origin for <script src> / modulepreload after the analyze pass.
    NSString *serialize = [self designLabSerializeSourceScript];
    NSString *htmlJS = serialize.length
        ? serialize
        : @"(function(){try{return document.documentElement.outerHTML;}catch(e){return '';}})();";
    __weak __typeof(self) weakSelf = self;
    [_designLabExtractionWebView
        evaluateJavaScript:htmlJS
         completionHandler:^(id htmlResult, NSError *htmlError) {
        __strong __typeof(weakSelf) innerSelf = weakSelf;
        if (!innerSelf || ![innerSelf designLabAnalyzeGenerationIsLive:generation]) {
            return;
        }
        NSString *rawHTML = [htmlResult isKindOfClass:NSString.class] ? htmlResult : @"";
        rawHTML = [innerSelf designLabHTMLByStrippingScriptLoads:rawHTML];
        NSString *html = rawHTML;
        // Serializer injects <base>. Fallback only if the in-page script
        // was missing — reconstruction still needs relative CSS/images.
        BOOL hasBase = [rawHTML rangeOfString:@"<base" options:NSCaseInsensitiveSearch].location != NSNotFound;
        if (!hasBase) {
            NSString *escapedBase = [(analyzeURL.absoluteString ?: @"")
                                     stringByReplacingOccurrencesOfString:@"\"" withString:@"%22"];
            if (escapedBase.length) {
                html = [NSString stringWithFormat:@"<base href=\"%@\">%@", escapedBase, rawHTML];
            }
        }
        [innerSelf deliverRemoteAnalyzeResult:evidenceResult
                                         html:html
                                     sections:shots
                                   analyzeURL:analyzeURL];
        [innerSelf teardownDesignLabRemoteAnalyzeWithError:nil];
    }];
}

- (void)deliverRemoteAnalyzeResult:(NSDictionary *)result
                              html:(NSString *)html
                          sections:(NSArray<NSString *> *)sections
                        analyzeURL:(NSURL *)analyzeURL {
    // Retain what this capture produced before anything is delivered — export reads these,
    // not a copy shipped back across the bridge.
    NSString *captureId = [self mintDesignLabCaptureIdWithSlug:analyzeURL.host ?: @"capture"];
    [self retainDesignLabCaptureWithId:captureId sections:sections sourceHTML:html];

    // 1) HTML as an "import" so the Preview card + source name populate (does not mark
    //    captured). `sourceKind` is stated here because this event fires on BOTH paths —
    //    presence of html is not an upload discriminator.
    [self deliverDesignLabNativeImportPayload:@{
        @"name": analyzeURL.host ?: (analyzeURL.absoluteString ?: @"captured"),
        @"html": html ?: @"",
        @"sourcePath": analyzeURL.absoluteString ?: @"",
        @"assetRoot": @"",
        @"sourceKind": @"url",
        @"captureId": captureId
    }];
    // 2) Scroll-through section screenshots (the recording).
    [self deliverDesignLabNativeSections:sections captureId:captureId];
    // 3) Evidence → classify → captured.
    [self deliverDesignLabNativeExtractionResult:result captureId:captureId];
    // 4) Gated fallback: when DOM extraction came back thin but we hold section stills,
    //    mine the screenshots for palette + measured text and deliver that after the
    //    extraction event, under the same capture id.
    NSDictionary *tokens = [result[@"tokens"] isKindOfClass:NSDictionary.class] ? result[@"tokens"] : nil;
    NSArray *colors = [tokens[@"colors"] isKindOfClass:NSArray.class] ? tokens[@"colors"] : @[];
    NSArray *typography = [tokens[@"typography"] isKindOfClass:NSArray.class] ? tokens[@"typography"] : @[];
    if ((colors.count < 3 || typography.count < 2) && sections.count > 0) {
        [self mineDesignLabScreenshotEvidenceWithCaptureId:captureId sections:sections];
    }
    NSArray *evidence = [result[@"evidence"] isKindOfClass:NSArray.class] ? result[@"evidence"] : @[];
    [self deliverDesignLabNativeStatus:@"extracted"
                                detail:[NSString stringWithFormat:@"%@ sections · %@ evidence rows",
                                        @(sections.count), @(evidence.count)]];
}

- (void)deliverDesignLabNativeSections:(NSArray<NSString *> *)sections captureId:(NSString *)captureId {
    if (!_designLabSidecarWebView) {
        return;
    }
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:@{
        @"captureId": captureId ?: @"",
        @"sections": sections ?: @[]
    }
                                                  options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab sections callback failed: %@", error.localizedDescription ?: @"could not serialize sections");
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativeSections && window.aurelianDesignLabReceiveNativeSections(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:nil];
}

#pragma mark - Design Lab screenshot evidence mining (gated fallback)

// Mining runs only when DOM extraction came back thin AND section stills are held.
static const NSInteger iTermDesignLabMineMaxPaletteSections = 8;
static const NSInteger iTermDesignLabMineMaxTextSections = 6;
static const NSInteger iTermDesignLabMinePaletteSampleWidth = 150;
static const NSInteger iTermDesignLabMinePaletteMaxColors = 8;
static const NSInteger iTermDesignLabMineMaxTextRuns = 40;
static const CGFloat iTermDesignLabMineMinTextPixelHeight = 8;
static const CGFloat iTermDesignLabMineMaxTextPixelHeight = 400;

/**
 * Mine the retained section stills for evidence the DOM extraction missed. Runs off the
 * main thread; any failure (bad PNG, Vision error, exception) just skips the event —
 * mining is a fallback and must never fail the run.
 */
- (void)mineDesignLabScreenshotEvidenceWithCaptureId:(NSString *)captureId
                                            sections:(NSArray<NSString *> *)sections {
    if (!captureId.length || !sections.count) {
        return;
    }
    NSArray<NSString *> *sectionsCopy = [sections copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *mined = nil;
        @try {
            mined = [self designLabMinedScreenshotEvidenceFromSections:sectionsCopy];
        } @catch (NSException *exception) {
            NSLog(@"Design Lab screenshot mining failed: %@", exception);
            mined = nil;
        }
        if (!mined) {
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self deliverDesignLabNativeScreenshotEvidence:mined captureId:captureId];
        });
    });
}

- (NSDictionary *)designLabMinedScreenshotEvidenceFromSections:(NSArray<NSString *> *)sections {
    NSArray<NSDictionary *> *palette = [self designLabMinedPaletteFromSections:sections];
    NSArray<NSDictionary *> *text = [self designLabMinedTextRunsFromSections:sections];
    if (!palette.count && !text.count) {
        return nil;
    }
    return @{ @"palette": palette ?: @[], @"text": text ?: @[] };
}

/**
 * Palette from the section stills: downscale to a fixed-width rep, sample every 4th
 * pixel, quantize to 4 bits/channel, take the top 8 bins, then merge bins whose
 * quantized colours sit close together. Deliberately simple and deterministic — this is
 * a fallback approximation, not a colour pipeline.
 */
- (NSArray<NSDictionary *> *)designLabMinedPaletteFromSections:(NSArray<NSString *> *)sections {
    NSUInteger histogram[4096] = {0};
    NSUInteger totalSamples = 0;
    const NSInteger limit = MIN((NSInteger)sections.count, iTermDesignLabMineMaxPaletteSections);
    for (NSInteger i = 0; i < limit; i++) {
        NSData *png = [self designLabDataFromDataURI:sections[i]];
        NSBitmapImageRep *rep = png ? [NSBitmapImageRep imageRepWithData:png] : nil;
        if (!rep || rep.pixelsWide <= 0 || rep.pixelsHigh <= 0) {
            continue;
        }
        const NSInteger sampleWidth = MIN((NSInteger)rep.pixelsWide, iTermDesignLabMinePaletteSampleWidth);
        const NSInteger sampleHeight = MAX(1, (NSInteger)(rep.pixelsHigh * sampleWidth / rep.pixelsWide));
        NSBitmapImageRep *small = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                          pixelsWide:sampleWidth
                                                                          pixelsHigh:sampleHeight
                                                                       bitsPerSample:8
                                                                     samplesPerPixel:4
                                                                            hasAlpha:YES
                                                                            isPlanar:NO
                                                                      colorSpaceName:NSDeviceRGBColorSpace
                                                                         bytesPerRow:0
                                                                        bitsPerPixel:0];
        if (!small.bitmapData) {
            continue;
        }
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:small]];
        [rep drawInRect:NSMakeRect(0, 0, sampleWidth, sampleHeight)];
        [NSGraphicsContext restoreGraphicsState];
        const unsigned char *bytes = small.bitmapData;
        const NSInteger bytesPerRow = small.bytesPerRow;
        const NSInteger bytesPerPixel = small.bitsPerPixel / 8;
        if (bytesPerPixel < 3) {
            continue;
        }
        for (NSInteger y = 0; y < sampleHeight; y += 4) {
            const unsigned char *row = bytes + (y * bytesPerRow);
            for (NSInteger x = 0; x < sampleWidth; x += 4) {
                const unsigned char *pixel = row + (x * bytesPerPixel);
                const NSUInteger bin = ((NSUInteger)(pixel[0] >> 4) << 8) |
                                       ((NSUInteger)(pixel[1] >> 4) << 4) |
                                       (NSUInteger)(pixel[2] >> 4);
                histogram[bin] += 1;
                totalSamples += 1;
            }
        }
    }
    if (totalSamples == 0) {
        return @[];
    }
    NSMutableArray<NSDictionary *> *bins = [NSMutableArray array];
    for (NSUInteger bin = 0; bin < 4096; bin++) {
        if (histogram[bin] > 0) {
            [bins addObject:@{ @"bin": @(bin), @"count": @(histogram[bin]) }];
        }
    }
    [bins sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"count" ascending:NO]]];
    // Top bins, merged pairwise when their bin-centre colours are near each other.
    NSMutableArray<NSMutableDictionary *> *merged = [NSMutableArray array];
    for (NSDictionary *entry in bins) {
        if (merged.count >= iTermDesignLabMinePaletteMaxColors) {
            break;
        }
        const NSUInteger bin = [entry[@"bin"] unsignedIntegerValue];
        const NSUInteger count = [entry[@"count"] unsignedIntegerValue];
        const NSInteger r = (NSInteger)((bin >> 8) & 0xF) * 16 + 8;
        const NSInteger g = (NSInteger)((bin >> 4) & 0xF) * 16 + 8;
        const NSInteger b = (NSInteger)(bin & 0xF) * 16 + 8;
        NSMutableDictionary *match = nil;
        for (NSMutableDictionary *kept in merged) {
            const NSInteger dr = r - [kept[@"r"] integerValue];
            const NSInteger dg = g - [kept[@"g"] integerValue];
            const NSInteger db = b - [kept[@"b"] integerValue];
            if (dr * dr + dg * dg + db * db < 48 * 48) {
                match = kept;
                break;
            }
        }
        if (match) {
            match[@"count"] = @([match[@"count"] unsignedIntegerValue] + count);
        } else {
            [merged addObject:[@{
                @"r": @(r), @"g": @(g), @"b": @(b), @"count": @(count)
            } mutableCopy]];
        }
    }
    // Near-white / near-black families dominate most pages; cap each family at 3 so the
    // palette keeps the actual brand colours.
    for (NSInteger family = 0; family < 2; family++) {
        NSMutableArray<NSMutableDictionary *> *familyBins = [NSMutableArray array];
        for (NSMutableDictionary *kept in merged) {
            const NSInteger r = [kept[@"r"] integerValue];
            const NSInteger g = [kept[@"g"] integerValue];
            const NSInteger b = [kept[@"b"] integerValue];
            const BOOL nearWhite = r >= 232 && g >= 232 && b >= 232;
            const BOOL nearBlack = r <= 24 && g <= 24 && b <= 24;
            if ((family == 0 && nearWhite) || (family == 1 && nearBlack)) {
                [familyBins addObject:kept];
            }
        }
        if (familyBins.count > 3) {
            [familyBins sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"count" ascending:NO]]];
            for (NSInteger i = 3; i < (NSInteger)familyBins.count; i++) {
                [merged removeObject:familyBins[i]];
            }
        }
    }
    NSMutableArray<NSDictionary *> *palette = [NSMutableArray array];
    for (NSMutableDictionary *kept in merged) {
        NSString *hex = [NSString stringWithFormat:@"#%02x%02x%02x",
                         (int)[kept[@"r"] integerValue],
                         (int)[kept[@"g"] integerValue],
                         (int)[kept[@"b"] integerValue]];
        const double coverage = (double)[kept[@"count"] unsignedIntegerValue] / (double)totalSamples;
        [palette addObject:@{ @"hex": hex, @"coverage": @(coverage) }];
    }
    return palette;
}

/**
 * Measured text from the section stills via Vision: one best candidate per observation,
 * with its bounding-box height mapped back to image pixels. Runs outside 8–400px are
 * noise (icons, full-bleed imagery) rather than type evidence.
 */
- (NSArray<NSDictionary *> *)designLabMinedTextRunsFromSections:(NSArray<NSString *> *)sections {
    NSMutableArray<NSDictionary *> *runs = [NSMutableArray array];
    const NSInteger limit = MIN((NSInteger)sections.count, iTermDesignLabMineMaxTextSections);
    for (NSInteger i = 0; i < limit && runs.count < iTermDesignLabMineMaxTextRuns; i++) {
        NSData *png = [self designLabDataFromDataURI:sections[i]];
        NSBitmapImageRep *rep = png ? [NSBitmapImageRep imageRepWithData:png] : nil;
        CGImageRef cgImage = rep.CGImage;
        if (!cgImage) {
            continue;
        }
        VNRecognizeTextRequest *request = [[VNRecognizeTextRequest alloc] init];
        request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:cgImage
                                                                                options:@{}];
        NSError *error = nil;
        if (![handler performRequests:@[request] error:&error]) {
            NSLog(@"Design Lab text mining failed on section %ld: %@",
                  (long)i, error.localizedDescription ?: @"Vision error");
            continue;
        }
        const CGFloat imageHeight = (CGFloat)CGImageGetHeight(cgImage);
        for (VNRecognizedTextObservation *observation in request.results) {
            NSString *string = [observation topCandidates:1].firstObject.string;
            const CGFloat pixelHeight = observation.boundingBox.size.height * imageHeight;
            if (!string.length ||
                pixelHeight < iTermDesignLabMineMinTextPixelHeight ||
                pixelHeight > iTermDesignLabMineMaxTextPixelHeight) {
                continue;
            }
            [runs addObject:@{ @"content": string, @"pixelHeight": @(pixelHeight) }];
            if (runs.count >= iTermDesignLabMineMaxTextRuns) {
                break;
            }
        }
    }
    return runs;
}

- (void)deliverDesignLabNativeScreenshotEvidence:(NSDictionary *)mined captureId:(NSString *)captureId {
    if (!mined || !captureId.length || !_designLabSidecarWebView) {
        return;
    }
    NSDictionary *payload = @{
        @"captureId": captureId,
        @"palette": mined[@"palette"] ?: @[],
        @"text": mined[@"text"] ?: @[]
    };
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&error];
    if (!data.length) {
        NSLog(@"Design Lab screenshot evidence callback failed: %@", error.localizedDescription ?: @"could not serialize payload");
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    NSString *script = [NSString stringWithFormat:@"window.aurelianDesignLabReceiveNativeScreenshotEvidence && window.aurelianDesignLabReceiveNativeScreenshotEvidence(%@);", json];
    [_designLabSidecarWebView evaluateJavaScript:script completionHandler:^(id callbackResult, NSError *callbackError) {
        if (callbackError) {
            NSLog(@"Design Lab screenshot evidence callback failed: %@", callbackError.localizedDescription ?: @"WebKit error");
        }
    }];
}

- (void)teardownDesignLabRemoteAnalyzeWithError:(NSString *)detail {
    BOOL wasAnalyzing = _designLabAnalyzingRemoteURL;
    // Retire the run: any continuation still in flight now fails its generation check,
    // and the blank reload below cannot be mistaken for a live capture target.
    _designLabAnalyzeGeneration += 1;
    _designLabAnalyzingRemoteURL = NO;
    _designLabAnalyzeURL = nil;
    _designLabSectionShots = nil;
    _designLabExtractionSourceURL = nil;
    _designLabOverlaysDismissed = NO;
    _designLabOverlayVendors = nil;
    _designLabOverlayDismissAttempts = 0;
    _designLabVirtualScrollMode = NO;
    _designLabVirtualScrollSteps = 0;
    _designLabLastSectionFingerprint = nil;
    _designLabDuplicateSectionStreak = 0;
    _designLabLatestExtractionEvidence = nil;
    // The retained capture (_designLabRetainedSections/_designLabRetainedSourceHTML)
    // deliberately survives: export reads it after the run has ended. It is released by
    // replacement when the next capture is retained, not here.
    _designLabExtractionWebView.hidden = YES;
    if (detail.length && wasAnalyzing) {
        [self deliverDesignLabNativeStatus:@"error" detail:detail];
    }
    // Drop the remote page from the offscreen webview (privacy + resource release).
    // didFinish for this blank load is ignored (no source URL, not analyzing).
    [_designLabExtractionWebView loadHTMLString:@"<!doctype html><title>idle</title>" baseURL:nil];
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
    // Uploads mint an identity too — Phase 1 is not an exotic path, and an upload without
    // an id would fail export validation or skip the identity check entirely. No stills on
    // this path, so `expects.sections` will be 0 and the folder slug comes from the file.
    NSString *captureId = [self mintDesignLabCaptureIdWithSlug:htmlURL.lastPathComponent ?: @"source"];
    [self retainDesignLabCaptureWithId:captureId sections:@[] sourceHTML:inlinedHTML];
    return @{
        @"name": htmlURL.lastPathComponent ?: @"source.html",
        @"html": inlinedHTML ?: @"",
        @"sourcePath": sourceHTMLPath ?: @"",
        @"assetRoot": sourcePackagePath ?: @"",
        @"sourceKind": @"upload",
        @"captureId": captureId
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


- (void)handleDesignLabDownloadDesignMd:(NSString *)name markdown:(NSString *)markdown {
    if (!markdown.length) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"nothing to download"];
        return;
    }
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = @"DESIGN.md";
    panel.title = @"Download DESIGN.md";
    panel.message = [NSString stringWithFormat:@"Save the captured design system%@",
                     name.length ? [NSString stringWithFormat:@" for %@", name] : @""];
    NSString *copyOfMarkdown = [markdown copy];
    __weak __typeof(self) weakSelf = self;
    void (^completion)(NSModalResponse) = ^(NSModalResponse result) {
        if (result != NSModalResponseOK || !panel.URL) {
            return;
        }
        NSError *error = nil;
        if ([copyOfMarkdown writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
            [weakSelf deliverDesignLabNativeStatus:@"saved" detail:panel.URL.path ?: @""];
        } else {
            [weakSelf deliverDesignLabNativeStatus:@"error"
                                            detail:error.localizedDescription ?: @"could not write DESIGN.md"];
        }
    };
    if (self.window) {
        [panel beginSheetModalForWindow:self.window completionHandler:completion];
    } else {
        completion([panel runModal]);
    }
}

#pragma mark - Design Lab export bundle (D-3)

/** Decode a `data:...;base64,...` URI to bytes. Returns nil for anything else. */
- (NSData *)designLabDataFromDataURI:(NSString *)dataURI {
    NSRange marker = [dataURI rangeOfString:@";base64,"];
    if (marker.location == NSNotFound) {
        return nil;
    }
    NSString *encoded = [dataURI substringFromIndex:NSMaxRange(marker)];
    return [[NSData alloc] initWithBase64EncodedString:encoded
                                               options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

/**
 * Validate that the capture the web wants to export is the one we are holding.
 *
 * `captureId` catches "wrong capture" (analyze A, analyze B, export). `expects` catches a
 * failure the id cannot see: identity correct but retention lost or partial. Two detectors
 * because they mean different things — and either way we refuse rather than ship a bundle
 * whose stills and tokens describe different pages.
 */
- (NSString *)designLabExportRefusalReasonForBundle:(NSDictionary *)bundle {
    NSString *captureId = [bundle[@"captureId"] isKindOfClass:NSString.class] ? bundle[@"captureId"] : @"";
    if (!_designLabCaptureId.length) {
        return @"Nothing captured yet — analyze a URL or import an HTML reference first";
    }
    if (![captureId isEqualToString:_designLabCaptureId]) {
        return @"This capture is no longer the current one — re-analyze before exporting";
    }
    NSDictionary *expects = [bundle[@"expects"] isKindOfClass:NSDictionary.class] ? bundle[@"expects"] : @{};
    NSInteger expectedSections = [expects[@"sections"] respondsToSelector:@selector(integerValue)]
        ? [expects[@"sections"] integerValue] : -1;
    if (expectedSections >= 0 && expectedSections != (NSInteger)_designLabRetainedSections.count) {
        return [NSString stringWithFormat:@"Capture retention mismatch: panel expects %ld sections, %lu retained",
                (long)expectedSections, (unsigned long)_designLabRetainedSections.count];
    }
    if ([expects[@"sourceHtml"] boolValue] && !_designLabRetainedSourceHTML.length) {
        return @"Capture retention mismatch: panel expects source HTML, none retained";
    }
    return nil;
}

/** Ask for the parent directory — Chief chose "a chosen folder"; we name the bundle inside it. */
- (void)handleDesignLabExportBundle:(NSDictionary *)bundle {
    NSString *refusal = [self designLabExportRefusalReasonForBundle:bundle];
    if (refusal.length) {
        [self deliverDesignLabNativeStatus:@"error" detail:refusal];
        return;
    }
    NSDictionary *documents = [bundle[@"documents"] isKindOfClass:NSDictionary.class] ? bundle[@"documents"] : @{};
    if (documents.count == 0) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"Export bundle carried no documents"];
        return;
    }
    NSString *rawFolder = [bundle[@"folderName"] isKindOfClass:NSString.class] ? bundle[@"folderName"] : @"";
    NSString *folderName = rawFolder.lastPathComponent.length ? rawFolder.lastPathComponent : @"aurelian-design-export";

    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseDirectories = YES;
    panel.canChooseFiles = NO;
    panel.canCreateDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.prompt = @"Export Here";
    panel.message = @"Choose where to write the design bundle";

    NSArray<NSString *> *sections = [_designLabRetainedSections copy];
    NSString *sourceHTML = [_designLabRetainedSourceHTML copy];
    NSString *captureId = _designLabCaptureId;
    __weak __typeof(self) weakSelf = self;
    void (^completion)(NSModalResponse) = ^(NSModalResponse response) {
        if (response != NSModalResponseOK || !panel.URL) {
            return;
        }
        [weakSelf writeDesignLabBundleInParent:panel.URL
                                    folderName:folderName
                                     documents:documents
                                      sections:sections
                                    sourceHTML:sourceHTML
                                     captureId:captureId];
    };
    if (self.window) {
        [panel beginSheetModalForWindow:self.window completionHandler:completion];
    } else {
        completion([panel runModal]);
    }
}

/**
 * Build the whole bundle in a staging directory, then rename it into place.
 *
 * The staging directory lives INSIDE the chosen parent, not in NSTemporaryDirectory():
 * `moveItemAtURL:` is atomic only within one volume, and a chosen folder can sit on an
 * external disk or a mounted share. Cross-volume it degrades to copy+delete, which
 * resurrects exactly the half-written-folder failure this design exists to prevent. A
 * partial bundle is worse than none — it looks complete.
 */
- (void)writeDesignLabBundleInParent:(NSURL *)parentURL
                          folderName:(NSString *)folderName
                           documents:(NSDictionary<NSString *, NSString *> *)documents
                            sections:(NSArray<NSString *> *)sections
                          sourceHTML:(NSString *)sourceHTML
                           captureId:(NSString *)captureId {
    __weak __typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        NSURL *stagingURL = [parentURL URLByAppendingPathComponent:
                             [NSString stringWithFormat:@".aurelian-export-%@", captureId ?: @"capture"]];
        NSError *error = nil;

        void (^fail)(NSString *) = ^(NSString *detail) {
            [fm removeItemAtURL:stagingURL error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf deliverDesignLabNativeStatus:@"error"
                                                detail:detail ?: @"could not write export bundle"];
            });
        };

        [fm removeItemAtURL:stagingURL error:nil];  // leftover from an earlier crash
        if (![fm createDirectoryAtURL:stagingURL withIntermediateDirectories:YES attributes:nil error:&error]) {
            fail(error.localizedDescription);
            return;
        }

        // Text artifacts — written verbatim. Every provenance decision was made in
        // design-core; no formatting rule is reimplemented in Objective-C.
        for (NSString *rawName in documents) {
            NSString *fileName = rawName.lastPathComponent;  // the bridge is the trust boundary
            if (!fileName.length) {
                continue;
            }
            NSString *contents = [documents[rawName] isKindOfClass:NSString.class] ? documents[rawName] : @"";
            NSURL *fileURL = [stagingURL URLByAppendingPathComponent:fileName];
            if (![contents writeToURL:fileURL atomically:NO encoding:NSUTF8StringEncoding error:&error]) {
                fail([NSString stringWithFormat:@"%@: %@", fileName, error.localizedDescription ?: @"write failed"]);
                return;
            }
        }

        if (sourceHTML.length) {
            if (![sourceHTML writeToURL:[stagingURL URLByAppendingPathComponent:@"source.html"]
                             atomically:NO
                               encoding:NSUTF8StringEncoding
                                  error:&error]) {
                fail([NSString stringWithFormat:@"source.html: %@", error.localizedDescription ?: @"write failed"]);
                return;
            }
        }

        if (sections.count > 0) {
            NSURL *sectionsURL = [stagingURL URLByAppendingPathComponent:@"sections"];
            if (![fm createDirectoryAtURL:sectionsURL withIntermediateDirectories:YES attributes:nil error:&error]) {
                fail(error.localizedDescription);
                return;
            }
            for (NSUInteger i = 0; i < sections.count; i++) {
                NSData *png = [weakSelf designLabDataFromDataURI:sections[i]];
                if (!png.length) {
                    fail([NSString stringWithFormat:@"section %lu could not be decoded", (unsigned long)(i + 1)]);
                    return;
                }
                // Numbered in read order — the sequence is itself evidence.
                NSString *name = [NSString stringWithFormat:@"%02lu.png", (unsigned long)(i + 1)];
                if (![png writeToURL:[sectionsURL URLByAppendingPathComponent:name] options:0 error:&error]) {
                    fail([NSString stringWithFormat:@"%@: %@", name, error.localizedDescription ?: @"write failed"]);
                    return;
                }
            }
        }

        // Never overwrite something already there — suffix and report the real path.
        NSURL *finalURL = [parentURL URLByAppendingPathComponent:folderName];
        NSUInteger suffix = 2;
        while ([fm fileExistsAtPath:finalURL.path]) {
            finalURL = [parentURL URLByAppendingPathComponent:
                        [NSString stringWithFormat:@"%@-%lu", folderName, (unsigned long)suffix++]];
        }
        if (![fm moveItemAtURL:stagingURL toURL:finalURL error:&error]) {
            fail(error.localizedDescription);
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf deliverDesignLabNativeStatus:@"exported" detail:finalURL.path ?: @""];
        });
    });
}

/** One text artifact, user-named. Mirrors the downloadDesignMd save-panel idiom. */
- (void)handleDesignLabSaveArtifact:(NSString *)fileName text:(NSString *)text {
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = fileName.lastPathComponent.length ? fileName.lastPathComponent : @"artifact.txt";
    NSString *copyOfText = [text copy] ?: @"";
    __weak __typeof(self) weakSelf = self;
    void (^completion)(NSModalResponse) = ^(NSModalResponse result) {
        if (result != NSModalResponseOK || !panel.URL) {
            return;
        }
        NSError *error = nil;
        if ([copyOfText writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
            [weakSelf deliverDesignLabNativeStatus:@"saved" detail:panel.URL.path ?: @""];
        } else {
            [weakSelf deliverDesignLabNativeStatus:@"error"
                                            detail:error.localizedDescription ?: @"could not write artifact"];
        }
    };
    if (self.window) {
        [panel beginSheetModalForWindow:self.window completionHandler:completion];
    } else {
        completion([panel runModal]);
    }
}

/**
 * Save one retained still. Takes an index, not a data URI — native holds the original bytes,
 * and `<a download>` on a data: URI cannot write a file from this panel (the sidecar webview
 * has no navigation or download delegate, and the file has no download machinery at all).
 * `captureId` guards the narrower staleness window of a re-analyze racing an open overlay.
 */
- (void)handleDesignLabSaveCapturedSection:(NSString *)captureId index:(NSInteger)index {
    if (!_designLabCaptureId.length || ![captureId isEqualToString:_designLabCaptureId]) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"This capture is no longer the current one"];
        return;
    }
    if (index < 0 || index >= (NSInteger)_designLabRetainedSections.count) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"That section is no longer retained"];
        return;
    }
    NSData *png = [self designLabDataFromDataURI:_designLabRetainedSections[index]];
    if (!png.length) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"Section could not be decoded"];
        return;
    }
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.nameFieldStringValue = [NSString stringWithFormat:@"%02ld.png", (long)(index + 1)];
    __weak __typeof(self) weakSelf = self;
    void (^completion)(NSModalResponse) = ^(NSModalResponse result) {
        if (result != NSModalResponseOK || !panel.URL) {
            return;
        }
        NSError *error = nil;
        if ([png writeToURL:panel.URL options:0 error:&error]) {
            [weakSelf deliverDesignLabNativeStatus:@"saved" detail:panel.URL.path ?: @""];
        } else {
            [weakSelf deliverDesignLabNativeStatus:@"error"
                                            detail:error.localizedDescription ?: @"could not write section"];
        }
    };
    if (self.window) {
        [panel beginSheetModalForWindow:self.window completionHandler:completion];
    } else {
        completion([panel runModal]);
    }
}

/** Turn the inert saved-path status into a place. */
- (void)handleDesignLabRevealPath:(NSString *)path {
    if (!path.length || ![NSFileManager.defaultManager fileExistsAtPath:path]) {
        [self deliverDesignLabNativeStatus:@"error" detail:@"That path no longer exists"];
        return;
    }
    [NSWorkspace.sharedWorkspace selectFile:path
                   inFileViewerRootedAtPath:path.stringByDeletingLastPathComponent];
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
    if ([action isEqualToString:@"downloadDesignMd"]) {
        NSString *name = [body[@"name"] isKindOfClass:NSString.class] ? body[@"name"] : @"design";
        NSString *markdown = [body[@"markdown"] isKindOfClass:NSString.class] ? body[@"markdown"] : @"";
        [self handleDesignLabDownloadDesignMd:name markdown:markdown];
        return;
    }
    if ([action isEqualToString:@"requestAnalyzeUrl"]) {
        NSString *urlString = [body[@"url"] isKindOfClass:NSString.class] ? body[@"url"] : @"";
        [self handleDesignLabAnalyzeUrl:urlString];
        return;
    }
    if ([action isEqualToString:@"cancelAnalyze"]) {
        [self handleDesignLabCancelAnalyze];
        return;
    }
    if ([action isEqualToString:@"exportBundle"]) {
        NSDictionary *bundle = [body[@"bundle"] isKindOfClass:NSDictionary.class] ? body[@"bundle"] : @{};
        [self handleDesignLabExportBundle:bundle];
        return;
    }
    if ([action isEqualToString:@"saveArtifact"]) {
        NSString *fileName = [body[@"fileName"] isKindOfClass:NSString.class] ? body[@"fileName"] : @"";
        NSString *text = [body[@"text"] isKindOfClass:NSString.class] ? body[@"text"] : @"";
        [self handleDesignLabSaveArtifact:fileName text:text];
        return;
    }
    if ([action isEqualToString:@"saveCapturedSection"]) {
        NSString *captureId = [body[@"captureId"] isKindOfClass:NSString.class] ? body[@"captureId"] : @"";
        NSInteger index = [body[@"index"] respondsToSelector:@selector(integerValue)]
            ? [body[@"index"] integerValue] : -1;
        [self handleDesignLabSaveCapturedSection:captureId index:index];
        return;
    }
    if ([action isEqualToString:@"revealPath"]) {
        NSString *path = [body[@"path"] isKindOfClass:NSString.class] ? body[@"path"] : @"";
        [self handleDesignLabRevealPath:path];
        return;
    }
    NSDictionary *package = [body[@"package"] isKindOfClass:NSDictionary.class] ? body[@"package"] : @{};
    if (package.count == 0) {
        return;
    }
    // `savePackage` writes the canvas model that the history reader scans; it is the
    // shelf's storage, not an export path. The old `exportPackage` (five JSONs, none of
    // the product's actual output) is gone — `exportBundle` supersedes it.
    if ([action isEqualToString:@"savePackage"]) {
        [self handleDesignLabSavePackage:package];
    }
}

- (NSURL *)designLabApplicationURL {
    NSString *path = [NSBundle.mainBundle pathForResource:@"aurelian-design-lab" ofType:@"html"];
    return path.length ? [NSURL fileURLWithPath:path] : nil;
}

- (void)openDesignLabApplicationInSidecar {
    self.selectedModeIndex = 2;
    NSURL *appURL = [self designLabApplicationURL];
    if (appURL) {
        // Always load from disk. The sidecar WKWebView otherwise keeps the first
        // file:// document for the process lifetime, so Resource copies never appear.
        [_designLabSidecarWebView loadFileURL:appURL
                      allowingReadAccessToURL:appURL.URLByDeletingLastPathComponent];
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
        if (_designLabAnalyzingRemoteURL) {
            // Only the analyze target may start a capture. The teardown blank-reload and
            // redirect chatter otherwise race a fresh run and deliver the previous page.
            if ([self designLabNavigationMatchesAnalyzeTarget:webView.URL] &&
                _designLabCaptureStartedGeneration != _designLabAnalyzeGeneration) {
                _designLabCaptureStartedGeneration = _designLabAnalyzeGeneration;
                [self beginDesignLabRemoteCaptureForGeneration:_designLabAnalyzeGeneration];
            }
        } else if (_designLabExtractionSourceURL) {
            [self extractDesignLabEvidenceForImportedSourceURL:_designLabExtractionSourceURL];
        }
        // Otherwise this is the idle blank reload after a teardown — ignore.
        return;
    }
    if (webView == _designLabSidecarWebView) {
        // Push the authoritative current chrome theme now that the panel has loaded.
        [self pushDesignLabTheme];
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
    if (webView == _designLabSidecarWebView) {
        // The panel is not a browser tab; browser chrome must not react to its failures.
        NSLog(@"Design Lab panel failed to load: %@", error.localizedDescription ?: @"WebKit error");
        return;
    }
    if (webView == _designLabExtractionWebView) {
        if (_designLabAnalyzingRemoteURL) {
            [self teardownDesignLabRemoteAnalyzeWithError:error.localizedDescription ?: @"URL failed to load"];
        } else {
            [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction page load failed"];
        }
        return;
    }
    if ([self browserTabIndexForWebView:webView] == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        [self updateBrowserControls];
    }
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    if (webView == _designLabSidecarWebView) {
        NSLog(@"Design Lab panel failed to load: %@", error.localizedDescription ?: @"WebKit error");
        return;
    }
    if (webView == _designLabExtractionWebView) {
        if (_designLabAnalyzingRemoteURL) {
            [self teardownDesignLabRemoteAnalyzeWithError:error.localizedDescription ?: @"URL failed to load"];
        } else {
            [self deliverDesignLabNativeStatus:@"error" detail:error.localizedDescription ?: @"extraction page load failed"];
        }
        return;
    }
    if ([self browserTabIndexForWebView:webView] == _activeBrowserTabIndex) {
        _browserReloadButton.title = @"↻";
        [self updateBrowserControls];
    }
}

// A page closed the window it opened, as a sign-in popup does once it has
// handed the result back: close that tab.
- (void)webViewDidClose:(WKWebView *)webView {
    const NSInteger index = [self browserTabIndexForWebView:webView];
    if (index >= 0) {
        [self closeBrowserTabAtIndex:index];
    }
}

- (WKWebView *)webView:(WKWebView *)webView
createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
   forNavigationAction:(WKNavigationAction *)navigationAction
        windowFeatures:(WKWindowFeatures *)windowFeatures {
    // Analyze / panel surfaces must not open real tabs. A target=_blank or
    // window.open during extraction would otherwise load the destination in
    // the user's browser with their cookies.
    if (webView == _designLabExtractionWebView || webView == _designLabSidecarWebView) {
        return nil;
    }
    if ((navigationAction.targetFrame == nil || !navigationAction.targetFrame.isMainFrame) && navigationAction.request.URL) {
        return [self createBrowserTabWithURL:navigationAction.request.URL
                               configuration:configuration
                                   selecting:YES];
    }
    return nil;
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
    NSString *displayPath = [self workspaceSidecarDisplayPathForDirectory:self.directory];
    _directoryLabel.stringValue = [NSString stringWithFormat:@"Source %@", displayPath];
    _contextBoundaryLabel.stringValue = @"No artifacts yet — code changes and ledger docs for this directory will appear here.";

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
    const BOOL showingWorkRecords = showingContext && [iTermUserDefaults contextWorkRecordsEnabled];
    // Work-record Context owns the panel. The artifact stack / admission
    // ladder (Code changes) is the previous surface and stays off while the
    // flag is on.
    const BOOL showingConsoleArtifact = showingContext && !showingWorkRecords && _activeArtifactPath.length > 0;
    const BOOL showingArtifactStack = showingContext && !showingWorkRecords;
    const BOOL showingLadder = showingArtifactStack && _expandedArtifactIdentifier.length > 0;
    // Provenance header only for Context (Web=1, Design=2 have their own chrome).
    const BOOL showingProvenanceHeader = showingContext;
    _titleLabel.hidden = !showingProvenanceHeader;
    _directoryLabel.hidden = !showingProvenanceHeader;
    _sourceOpenFolderButton.hidden = !showingProvenanceHeader;
    _artifactStackView.hidden = !showingArtifactStack;
    // The empty-state hint shows only when the directory has no artifacts.
    _contextBoundaryLabel.hidden = !showingContext || _artifacts.count > 0 || [iTermUserDefaults contextWorkRecordsEnabled];
    _artifactLadderView.hidden = !showingLadder;
    _consoleEyebrowLabel.hidden = !showingConsoleArtifact;
    _consoleTitleLabel.hidden = !showingConsoleArtifact;
    _consoleStatusLabel.hidden = !showingConsoleArtifact;
    _consoleScrollView.hidden = !showingConsoleArtifact;
    _titleLabel.frame = NSZeroRect;
    _directoryLabel.frame = NSZeroRect;
    _sourceOpenFolderButton.frame = NSZeroRect;
    _contextBoundaryLabel.frame = NSZeroRect;
    _artifactStackView.frame = NSZeroRect;

    const CGFloat chromeBtn = iTermWorkspaceChromeSize(28);
    const CGFloat chromeH = iTermWorkspaceChromeSize(24);
    const CGFloat segmentW = iTermWorkspaceChromeSize(42);
    const CGFloat modeMinWidth = segmentW * 3 + 8;
    // Minimal: the mode row sits in the header's lane, so the switcher, the
    // header and the sidecar's buttons read as one line.
    const CGFloat lane = _workspaceTitleLaneHeight;
    if (lane > 0) {
        y = MAX(0, floor((lane - chromeH) / 2));
    }
    _toggleButton.frame = NSMakeRect(NSWidth(self.bounds) - kWorkspaceSidecarInset - chromeBtn,
                                     y,
                                     chromeBtn,
                                     chromeH);
    _expandButton.frame = NSMakeRect(NSMinX(_toggleButton.frame) - iTermWorkspaceChromeSize(34),
                                     y,
                                     chromeBtn,
                                     chromeH);
    const BOOL holdingDocument = _heldDocumentPath.length > 0;
    const BOOL previewing = [self filePreviewActive];
    _modeControl.hidden = previewing;
    const CGFloat chromeRight = NSMinX(_expandButton.frame) - 6;
    // The pill is as wide as its three segments.
    const CGFloat modeWidth = holdingDocument ? iTermWorkspaceChromeSize(132) : modeMinWidth;
    if (!holdingDocument && NSMaxX(NSMakeRect(kWorkspaceSidecarInset, y, modeWidth, chromeH)) > chromeRight) {
        _expandButton.hidden = YES;
        _toggleButton.frame = NSMakeRect(NSWidth(self.bounds) - kWorkspaceSidecarInset - chromeBtn, y, chromeBtn, chromeH);
    } else {
        _expandButton.hidden = previewing;
    }
    _toggleButton.hidden = previewing;
    _modeControl.frame = NSMakeRect(kWorkspaceSidecarInset,
                                    y,
                                    MAX(modeMinWidth, modeWidth),
                                    chromeH);
    [self installSidecarModeImages];
    [_modeControl setNeedsDisplay:YES];
    [_expandButton setNeedsDisplay:YES];
    [_toggleButton setNeedsDisplay:YES];
    _documentChip.hidden = previewing || !holdingDocument;
    if (holdingDocument && !previewing) {
        if (_showingHeldDocument) {
            _modeControl.selectedSegment = -1;
        } else if (_modeControl.selectedSegment < 0) {
            _modeControl.selectedSegment = _selectedModeIndex;
        }
        const CGFloat chipX = NSMaxX(_modeControl.frame) + 6;
        const CGFloat chipMax = NSMinX(_expandButton.frame) - 4;
        _documentChip.frame = NSMakeRect(chipX, y + 3, MAX(36, chipMax - chipX), iTermWorkspaceChromeSize(18));
        [self styleDocumentChip];
    }
    if (previewing) {
        _titleLabel.hidden = YES;
        _directoryLabel.hidden = YES;
        _sourceOpenFolderButton.hidden = YES;
        _artifactStackView.hidden = YES;
        _contextBoundaryLabel.hidden = YES;
        _artifactLadderView.hidden = YES;
        _consoleEyebrowLabel.hidden = YES;
        _consoleTitleLabel.hidden = YES;
        _consoleStatusLabel.hidden = YES;
        _consoleScrollView.hidden = YES;
        _emptyEmblemView.hidden = YES;
        _emptyTitleLabel.hidden = YES;
        _emptyDetailLabel.hidden = YES;
        _designLabSidecarWebView.hidden = YES;
        _browserAddTabButton.hidden = YES;
        _browserBackButton.hidden = YES;
        _browserForwardButton.hidden = YES;
        _browserReloadButton.hidden = YES;
        _browserMenuButton.hidden = YES;
        _browserURLField.hidden = YES;
        _browserEmblemView.hidden = YES;
        for (NSButton *button in _browserTabButtons) {
            button.hidden = YES;
        }
        [_browserWebViews enumerateObjectsUsingBlock:^(WKWebView *webView, NSUInteger index, BOOL *stop) {
            (void)index;
            webView.hidden = YES;
        }];
        _filePreviewView.hidden = NO;
        _filePreviewView.previewExpanded = self.panelExpanded;
        // Sit flush with the sidecar top — skip the mode-chrome band (inset + 34)
        // that is hidden while a file/image/PDF is previewed.
        _filePreviewView.frame = NSMakeRect(0, 0, width, NSHeight(self.bounds));
        _resizeHandleView.frame = NSMakeRect(0, 0, kWorkspaceRailResizeHandleWidth, NSHeight(self.bounds));
        [self addSubview:_resizeHandleView positioned:NSWindowAbove relativeTo:nil];
        [self addSubview:_filePreviewView positioned:NSWindowAbove relativeTo:_resizeHandleView];
        return;
    }

    // ...and the content starts level with the terminal's first line.
    y = (lane > 0
         ? MAX(y + chromeH + 5, _workspaceTerminalTopInset)
         : y + iTermWorkspaceChromeSize(34));
    _filePreviewView.hidden = YES;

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

    _resizeHandleView.frame = NSMakeRect(0, 0, kWorkspaceRailResizeHandleWidth, NSHeight(self.bounds));
    [self addSubview:_resizeHandleView positioned:NSWindowAbove relativeTo:nil];
    [self addSubview:_modeControl positioned:NSWindowAbove relativeTo:_resizeHandleView];
    [self addSubview:_expandButton positioned:NSWindowAbove relativeTo:_modeControl];
    [self addSubview:_toggleButton positioned:NSWindowAbove relativeTo:_expandButton];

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

    _contextWorkView.hidden = !showingWorkRecords;
    if (showingWorkRecords) {
        const CGFloat workHeight = MAX(0, NSHeight(self.bounds) - y - kWorkspaceSidecarInset);
        _contextWorkView.frame = NSMakeRect(kWorkspaceSidecarInset, y, contentWidth, workHeight);
        y += workHeight;
    }

    if (showingContext && !showingWorkRecords) {
        CGFloat detailTop = y;
        if (_artifacts.count == 0) {
            // Calm centered empty-state, no card, no stack.
            const CGFloat labelH = 44;
            const CGFloat labelY = floor(NSHeight(self.bounds) * 0.30);
            _contextBoundaryLabel.frame = NSMakeRect(kWorkspaceSidecarInset, labelY, contentWidth, labelH);
        } else {
            _contextBoundaryLabel.frame = NSZeroRect;
            // Artifact card stack, with a gap between cards so each reads as
            // its own admittable object.
            const CGFloat cardH = kWorkspaceSidecarArtifactCardHeight;
            const CGFloat gap = kWorkspaceSidecarArtifactCardGap;
            const CGFloat stackHeight = (CGFloat)_artifacts.count * cardH + MAX(0, (CGFloat)_artifacts.count - 1) * gap;
            _artifactStackView.frame = NSMakeRect(kWorkspaceSidecarInset, y, contentWidth, stackHeight);
            NSUInteger reflowIndex = 0;
            for (iTermWorkspaceSidecarArtifactRowView *row in _artifactRowViews) {
                row.frame = NSMakeRect(0, reflowIndex * (cardH + gap), contentWidth, cardH);
                reflowIndex++;
            }
            detailTop = y + stackHeight + gap;
        }

        // Detail pane for whichever artifact card is expanded: the trust ladder
        // flush beneath the stack, then — for a ledger card — the Console reader
        // below the ladder. A code-change card is ladder-only.
        if (showingLadder) {
            const CGFloat ladderHeight = [iTermWorkspaceSidecarLadderView ladderHeight];
            _artifactLadderView.frame = NSMakeRect(kWorkspaceSidecarInset, detailTop, contentWidth, ladderHeight);
            detailTop += ladderHeight + kWorkspaceSidecarArtifactCardGap;
        } else {
            _artifactLadderView.frame = NSZeroRect;
        }

        if (showingConsoleArtifact) {
            _consoleEyebrowLabel.frame = NSMakeRect(kWorkspaceSidecarInset, detailTop, contentWidth, 12);
            const CGFloat statusWidth = 96;
            _consoleStatusLabel.frame = NSMakeRect(kWorkspaceSidecarInset + contentWidth - statusWidth, detailTop + 15, statusWidth, 15);
            _consoleTitleLabel.frame = NSMakeRect(kWorkspaceSidecarInset, detailTop + 15, MAX(0, contentWidth - statusWidth - 8), 20);
            const CGFloat headerBottom = detailTop + 42;
            _consoleScrollView.frame = NSMakeRect(kWorkspaceSidecarInset,
                                                  headerBottom,
                                                  contentWidth,
                                                  MAX(0, NSHeight(self.bounds) - headerBottom - kWorkspaceSidecarInset));
            _consoleTextView.textContainer.containerSize = NSMakeSize(contentWidth, CGFLOAT_MAX);
            [_consoleTextView setFrameSize:NSMakeSize(contentWidth, MAX(NSHeight(_consoleScrollView.contentView.bounds), NSHeight(_consoleTextView.frame)))];
        }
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
    [iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self))) setFill];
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
        _designLabExportButton.title = @"Export Model Snapshot";
        _designLabExportButton.bezelStyle = NSBezelStyleTexturedRounded;
        _designLabExportButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _designLabExportButton.refusesFirstResponder = YES;
        _designLabExportButton.target = self;
        _designLabExportButton.action = @selector(designLabExportButtonDidClick:);
        _designLabExportButton.toolTip = @"Export this saved model's tokens and manifest — no section stills, no DESIGN.md";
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
        // Its fill is thinned by Transparency too.
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceTransparencyDidChangeNotification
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
    iTermWorkspaceMainHeaderView *_workspaceMainHeaderView;
    NSUInteger _workspaceNeedsYouCount;
    NSString *_workspaceNeedsYouKeyHint;
    iTermWorkspaceEdgeHairlineView *_workspaceLeftChromeEdgeView;
    iTermLayerBackedSolidColorView *_workspaceTerminalWellView;
    BOOL _workspaceTerminalWellWasActive;
    iTermWorkspaceTerminalMarginView *_workspaceTerminalMarginView;
    CAShapeLayer *_workspaceTerminalWellRingLayer;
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
    BOOL _workspaceFilesTreeResizing;
    CGFloat _workspaceFilesTreeResizeDragStartX;
    CGFloat _workspaceFilesTreeResizeDragStartWidth;
    BOOL _workspaceSidecarOpenedForFilePreview;
    BOOL _workspaceSidecarResizing;
    CGFloat _workspaceSidecarResizeDragStartX;
    CGFloat _workspaceSidecarResizeDragStartWidth;
    iTermLayerBackedSolidColorView *_workspaceChromeLiveFill;
    BOOL _workspaceChromeSavedTabViewAutoresizesSubviews;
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
    NSPanel *_workspaceLibraryWindow;
    iTermSessionLibraryView *_workspaceLibraryView;
    BOOL _workspaceLibraryVisible;
    __weak NSResponder *_workspaceLibraryPreviousFirstResponder;
    NSPanel *_workspaceCreateWindow;
    iTermCreateBriefView *_workspaceCreateView;
    BOOL _workspaceCreateVisible;
    __weak NSResponder *_workspaceCreatePreviousFirstResponder;
    NSPanel *_workspaceSettingsWindow;
    iTermWorkspaceSettingsView *_workspaceSettingsView;
    BOOL _workspaceSettingsVisible;
    NSString *_workspaceSettingsPage;
    __weak NSResponder *_workspaceSettingsPreviousFirstResponder;
}

- (NSColor *)workspaceFloatingSidecarToggleGlyphColor {
    const BOOL lightMainView = iTermWorkspaceMainViewUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightMainView ? 0.10 : 1)
                                       alpha:(lightMainView ? 0.78 : 0.88)];
}

// Ink for an edge toggle. On the header or the sidebar's band it reads against
// the chrome; only a toggle floating over the terminal (header switched off)
// takes the main view's ink. A light chrome over a dark terminal is the case
// that used to leave the glyphs white on white.
- (NSColor *)workspaceEdgeToggleGlyphColorOnChrome:(BOOL)onChrome {
    if (!onChrome) {
        return [self workspaceFloatingSidecarToggleGlyphColor];
    }
    const BOOL lightChrome = iTermWorkspaceChromeUsesLightThemeForView(self);
    return [NSColor colorWithCalibratedWhite:(lightChrome ? 0.10 : 1)
                                       alpha:(lightChrome ? 0.72 : 0.80)];
}

// ph--sidebar-simple-thin geometry (design_system_icon/ph--sidebar-simple-thin.svg),
// scaled 256→12 and mirrored horizontally so the narrow column sits on the RIGHT —
// the side the workspace sidecar actually docks on. Thin weight, no filled segment
// (unlike the rail reveal glyph, which keeps its own filled-left mark).
- (NSImage *)workspaceFloatingSidecarToggleImageWithDescription:(NSString *)description {
    return [self workspacePanelToggleImageWithDescription:description dividerOnLeadingEdge:NO];
}

// The panel glyph shared by both edge toggles; the divider sits on the side of
// the panel it shows or hides.
- (NSImage *)workspacePanelToggleImageWithDescription:(NSString *)description dividerOnLeadingEdge:(BOOL)leading {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(12, 12)];
    image.template = NO;
    image.accessibilityDescription = description;
    [image lockFocus];

    NSColor *ink = [self workspaceFloatingSidecarToggleGlyphColor];
    // Phosphor: rect (28,44)-(228,212) r=12, divider 28% in from the panel edge.
    NSRect outlineRect = NSMakeRect(1.3125, 2.0625, 9.375, 7.875);
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:outlineRect
                                                            xRadius:0.6
                                                            yRadius:0.6];
    outline.lineWidth = 0.7;
    [ink setStroke];
    [outline stroke];

    const CGFloat dividerX = leading ? NSMinX(outlineRect) + 2.625 : NSMaxX(outlineRect) - 2.625;
    NSBezierPath *divider = [NSBezierPath bezierPath];
    [divider moveToPoint:NSMakePoint(dividerX, NSMinY(outlineRect))];
    [divider lineToPoint:NSMakePoint(dividerX, NSMaxY(outlineRect))];
    divider.lineWidth = 0.7;
    [divider stroke];

    [image unlockFocus];
    return image;
}

- (void)updateWorkspaceSidecarToggleButtonIcon {
    NSString *description = self.shouldShowWorkspaceSidecar ? @"Hide Workspace Sidecar" : @"Show Workspace Sidecar";
    iTermWorkspaceFloatingSidecarToggleButton *button = (iTermWorkspaceFloatingSidecarToggleButton *)self.workspaceSidecarToggleButton;
    button.toolTip = description;
    button.accessibilityLabel = description;
    button.image = nil;
    button.title = @"";
    button.drawsPanelGlyph = YES;
    button.panelOnLeadingEdge = NO;
    button.glyphColor = [self workspaceEdgeToggleGlyphColorOnChrome:[self workspaceMainHeaderVisible]];
}

- (void)updateWorkspaceRailRevealButtonIcon {
    NSButton *button = self.workspaceRailRevealButton;
    if (!button) {
        return;
    }
    NSString *description = self.shouldShowWorkspaceRail ? @"Hide Workspace Sidebar" : @"Show Workspace Sidebar";
    iTermWorkspaceFloatingSidecarToggleButton *toggle = (iTermWorkspaceFloatingSidecarToggleButton *)button;
    toggle.toolTip = description;
    toggle.accessibilityLabel = description;
    toggle.image = nil;
    toggle.title = @"";
    toggle.drawsPanelGlyph = YES;
    toggle.panelOnLeadingEdge = YES;
    toggle.glyphColor = [self workspaceEdgeToggleGlyphColorOnChrome:([self workspaceMainHeaderVisible] ||
                                                                     self.shouldShowWorkspaceRail)];
}

- (instancetype)initWithFrame:(NSRect)frameRect
                        color:(NSColor *)color
               tabBarDelegate:(id<iTermTabBarControlViewDelegate,PSMTabBarControlDelegate>)tabBarDelegate
                     delegate:(id<iTermRootTerminalViewDelegate, iTermToolbeltViewDelegate>)delegate {
    self = [super initWithFrame:frameRect color:color];
    if (self) {
        _delegate = delegate;
        const CGFloat storedWorkspaceRailWidth = [[iTermUserDefaults userDefaults] doubleForKey:iTermWorkspaceRailWidthPreferenceKey];
        _workspaceRailPreferredWidth = storedWorkspaceRailWidth > 0 ? storedWorkspaceRailWidth : kWorkspaceRailDefaultWidth;
        const CGFloat storedFilesWidth = [[iTermUserDefaults userDefaults] doubleForKey:iTermWorkspaceFilesTreeWidthPreferenceKey];
        _workspaceFilesTreePreferredWidth = storedFilesWidth > 0 ? storedFilesWidth : kWorkspaceFilesTreeDefaultWidth;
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
        // The terminal well follows the terminal wherever layout puts it.
        _tabView.postsFrameChangedNotifications = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(workspaceTabViewFrameDidChange:)
                                                     name:NSViewFrameDidChangeNotification
                                                   object:_tabView];

        self.workspaceRailView = [[iTermWorkspaceRailView alloc] initWithFrame:NSMakeRect(0, 0, [self workspaceRailWidth], NSHeight(self.bounds))];
        _workspaceRailView.autoresizingMask = NSViewHeightSizable | NSViewMaxXMargin;
        _workspaceRailView.hidden = YES;
        [self addSubview:_workspaceRailView];

        self.workspaceSidecarView = [[iTermWorkspaceSidecarView alloc] initWithFrame:NSMakeRect(0, 0, kWorkspaceSidecarDefaultWidth, NSHeight(self.bounds))];
        _workspaceSidecarView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _workspaceSidecarView.delegate = self;
        [_workspaceSidecarView setFilePreviewDelegate:self];

        self.workspaceMarkdownPreviewView = [[iTermWorkspaceMarkdownPreviewView alloc] initWithFrame:NSZeroRect];
        _workspaceMarkdownPreviewView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _workspaceMarkdownPreviewView.delegate = self;
        // The Workspace Sidecar is hosted by a borderless child window (Option A),
        // not by this content view, so it never enters the terminal's render tree.
        // It is attached lazily on first show in -layoutWorkspaceSidecar.

        self.workspaceSidecarToggleButton = [[iTermWorkspaceFloatingSidecarToggleButton alloc] initWithFrame:NSZeroRect];
        ((iTermWorkspaceFloatingSidecarToggleButton *)_workspaceSidecarToggleButton).drawsFloatingChip = NO;
        _workspaceSidecarToggleButton.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
        _workspaceSidecarToggleButton.refusesFirstResponder = YES;
        _workspaceSidecarToggleButton.target = self;
        _workspaceSidecarToggleButton.action = @selector(workspaceSidecarToggleButtonDidClick:);
        [self updateWorkspaceSidecarToggleButtonIcon];
        [self addSubview:_workspaceSidecarToggleButton];

        // The sidebar toggle, beside the window's buttons in the titlebar band.
        // target=nil routes the action up the responder chain to
        // PseudoTerminal's -toggleWorkspaceRailVisibility:, identical to the
        // "Show Workspace Sidebar" (⌘B) menu item. It sits on chrome, not on
        // terminal text, so like the sidecar toggle it draws no chip.
        self.workspaceRailRevealButton = [[iTermWorkspaceFloatingSidecarToggleButton alloc] initWithFrame:NSZeroRect];
        ((iTermWorkspaceFloatingSidecarToggleButton *)_workspaceRailRevealButton).drawsFloatingChip = NO;
        _workspaceRailRevealButton.bordered = NO;
        _workspaceRailRevealButton.refusesFirstResponder = YES;
        _workspaceRailRevealButton.imagePosition = NSImageOnly;
        _workspaceRailRevealButton.title = @"";
        _workspaceRailRevealButton.target = nil;
        _workspaceRailRevealButton.action = @selector(toggleWorkspaceRailVisibility:);
        _workspaceRailRevealButton.hidden = YES;
        [self updateWorkspaceRailRevealButtonIcon];
        [self addSubview:_workspaceRailRevealButton];

        self.workspaceRailIconStrip = [[iTermWorkspaceRailIconStripView alloc] initWithFrame:NSZeroRect];
        _workspaceRailIconStrip.stripDelegate = self;
        _workspaceRailIconStrip.hidden = YES;
        [self addSubview:_workspaceRailIconStrip];

        self.workspaceFilesTreeView = [[iTermWorkspaceFilesTreeView alloc] initWithFrame:NSZeroRect];
        _workspaceFilesTreeView.delegate = self;
        _workspaceFilesTreeView.hidden = YES;
        [self addSubview:_workspaceFilesTreeView];

        // File preview lives in the sidecar, not over the terminal.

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
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(workspaceTransparencyDidChange:)
                                                     name:iTermWorkspaceTransparencyDidChangeNotification
                                                   object:nil];
        iTermWorkspaceObserveFullScreenTransparency();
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
    if ([self pointIsInWorkspaceRailResizeHandle:point] ||
        [self pointIsInWorkspaceFilesTreeResizeHandle:point] ||
        [self pointIsInWorkspaceSidecarResizeHandle:point]) {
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
    NSRect sidecarHandleFrame = [self workspaceSidecarResizeHandleFrame];
    if (!CGRectIsEmpty(sidecarHandleFrame)) {
        [self addCursorRect:sidecarHandleFrame cursor:[NSCursor resizeLeftRightCursor]];
    }
    NSRect filesHandleFrame = [self workspaceFilesTreeResizeHandleFrame];
    if (!CGRectIsEmpty(filesHandleFrame)) {
        [self addCursorRect:filesHandleFrame cursor:[NSCursor resizeLeftRightCursor]];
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
    if ([self pointIsInWorkspaceSidecarResizeHandle:point]) {
        _workspaceSidecarResizing = YES;
        _workspaceSidecarResizeDragStartX = event.locationInWindow.x;
        _workspaceSidecarResizeDragStartWidth = [self workspaceSidecarWidth];
        [[NSCursor resizeLeftRightCursor] push];
        return;
    }
    if ([self pointIsInWorkspaceFilesTreeResizeHandle:point]) {
        _workspaceFilesTreeResizing = YES;
        _workspaceFilesTreeResizeDragStartX = event.locationInWindow.x;
        _workspaceFilesTreeResizeDragStartWidth = [self workspaceFilesTreeWidth];
        [[NSCursor resizeLeftRightCursor] push];
        return;
    }
    [super mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (_workspaceRailResizing) {
        const CGFloat deltaX = event.locationInWindow.x - _workspaceRailResizeDragStartX;
        self.workspaceRailPreferredWidth = [self constrainedWorkspaceRailWidthForPreferredWidth:(_workspaceRailResizeDragStartWidth + deltaX)];
        [self layoutWorkspaceLeftChromeForLiveResize];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    if (_workspaceFilesTreeResizing) {
        const CGFloat deltaX = event.locationInWindow.x - _workspaceFilesTreeResizeDragStartX;
        self.workspaceFilesTreePreferredWidth = [self constrainedWorkspaceFilesTreeWidthForPreferredWidth:(_workspaceFilesTreeResizeDragStartWidth + deltaX)];
        [self layoutWorkspaceLeftChromeForLiveResize];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    if (_workspaceSidecarResizing) {
        const CGFloat deltaX = event.locationInWindow.x - _workspaceSidecarResizeDragStartX;
        self.workspaceSidecarWidthWasAutoAdjustedForBrowserMode = NO;
        CGFloat preferredWidth = _workspaceSidecarResizeDragStartWidth;
        if (self.workspaceSidecarExpanded) {
            preferredWidth = [self workspaceSidecarExpandedWidth];
            self.workspaceSidecarExpanded = NO;
            self.workspaceSidecarRestoreWidth = 0;
            self.workspaceSidecarView.panelExpanded = NO;
        }
        self.workspaceSidecarPreferredWidth = [self constrainedWorkspaceSidecarWidthForPreferredWidth:(preferredWidth - deltaX)];
        [self layoutWorkspaceSidecar];
        [self applyLiveWorkspaceChromeReservation];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    [super mouseDragged:event];
}

- (void)mouseUp:(NSEvent *)event {
    if (_workspaceRailResizing) {
        _workspaceRailResizing = NO;
        [self persistWorkspaceRailPreferredWidth];
        [self endLiveWorkspaceChromeReservation];
        [self layoutSubviews];
        [self.delegate rootTerminalViewDidResizeContentArea];
        [NSCursor pop];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    if (_workspaceFilesTreeResizing) {
        _workspaceFilesTreeResizing = NO;
        [[iTermUserDefaults userDefaults] setDouble:[self workspaceFilesTreeWidth]
                                                forKey:iTermWorkspaceFilesTreeWidthPreferenceKey];
        [self endLiveWorkspaceChromeReservation];
        [self layoutSubviews];
        [self.delegate rootTerminalViewDidResizeContentArea];
        [NSCursor pop];
        [self.window invalidateCursorRectsForView:self];
        return;
    }
    if (_workspaceSidecarResizing) {
        _workspaceSidecarResizing = NO;
        [self endLiveWorkspaceChromeReservation];
        [self layoutSubviews];
        [self.delegate rootTerminalViewDidResizeContentArea];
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

// Transparency thins the backing, the header and the icon strip, and decides
// whether the well shows the desktop through. All of them read it when drawn,
// so a slider tick repaints and re-lays nothing else.
- (void)workspaceTransparencyDidChange:(NSNotification *)notification {
    [self setWorkspaceBackingColor:iTermWorkspaceMainViewBackgroundColorForView(self, 1)];
    [self updateWorkspaceLibraryAppearance];
    [self updateWorkspaceCreateAppearance];
    [self updateWorkspaceSettingsAppearance];
    [self layoutWorkspaceTerminalWell];
    [_workspaceMainHeaderView setNeedsDisplay:YES];
    [self.workspaceRailIconStrip setNeedsDisplay:YES];
    [self setNeedsDisplay:YES];
}

- (void)workspaceMainViewThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceMainViewTheme];
    [self updateWorkspaceLibraryAppearance];
    [self updateWorkspaceCreateAppearance];
    [self updateWorkspaceSettingsAppearance];
    // The Hairlines switch posts this too. The left chrome edge is shown or
    // hidden only when it is laid out, and setNeedsLayout: alone never lays
    // it out here (this view has no -layout of its own).
    [self layoutWorkspaceLeftChromeEdge];
    [self setNeedsLayout:YES];
}

- (void)setWorkspaceBackingColor:(NSColor *)color {
    if ([self workspaceTerminalWellIsActive]) {
        // Around the well the window is one sheet with the sidebar and the
        // header, whatever colour the terminal or its tab carries. See-through,
        // the backing paints nothing: the sidebar, header and Files paint their
        // own fills and the margin view the sheet round the well
        // (layoutWorkspaceTerminalWell), so no point gets two translucent fills.
        self.color = (iTermWorkspaceTransparencyPercentForWindow(self.window) > 0
                      ? NSColor.clearColor
                      : iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self))));
        if (_workspaceChromeLiveFill) {
            _workspaceChromeLiveFill.color = [self workspaceLiveFillColor];
        }
        return;
    }
    // Tab-color changes must not repaint an opaque plate behind the terminal.
    // The terminal renderer owns the visible background alpha; this view only
    // fills the canvas when transparency is off (or in native fullscreen).
    const BOOL revealDesktop = iTermWorkspaceTransparencyPercentForWindow(self.window) > 0;
    self.color = revealDesktop ? [color colorWithAlphaComponent:0] : color;
    if (_workspaceChromeLiveFill) {
        _workspaceChromeLiveFill.color = [self workspaceLiveFillColor];
    }
}

- (void)updateWorkspaceMainViewTheme {
    [self setWorkspaceBackingColor:iTermWorkspaceMainViewBackgroundColorForView(self, 1)];
    [self layoutWorkspaceTerminalWell];
    NSAppearance *appearance = iTermWorkspaceMainViewAppearanceForCurrentTheme();
    if (appearance) {
        self.appearance = appearance;
        self.window.appearance = appearance;
    }
    [self updateWorkspaceSidecarToggleButtonIcon];
    [self.workspaceSidecarToggleButton setNeedsDisplay:YES];
    [_workspaceMainHeaderView refresh];
    _workspaceLeftChromeEdgeView.color = [self workspaceMainHeaderHairlineColor];
    [self updateWorkspaceRailRevealButtonIcon];
    [self.workspaceRailRevealButton setNeedsDisplay:YES];
    [self.workspaceRailIconStrip reload];
    [self.workspaceFilesTreeView setNeedsDisplay:YES];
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
    [_workspaceLibraryView stopObservingIndex];
    [self detachWorkspaceLibraryWindow];
    [self detachWorkspaceCreateWindow];
    [self detachWorkspaceSettingsWindow];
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
    if (_workspaceDesignLabBackFaceActive) {
        return 0;
    }
    if (!self.shouldShowWorkspaceRail) {
        // Closed means gone: the terminal takes the whole width and only the
        // toggle in the titlebar band remains. (The compact icon strip that
        // used to stay behind is never shown now.)
        return 0;
    }
    return [self constrainedWorkspaceRailWidthForPreferredWidth:self.workspaceRailPreferredWidth];
}

- (CGFloat)constrainedWorkspaceFilesTreeWidthForPreferredWidth:(CGFloat)preferredWidth {
    const CGFloat sidecarWidth = [self workspaceSidecarLayoutReservedWidth];
    const CGFloat maximumWidth = MIN(kWorkspaceFilesTreeMaximumWidth,
                                     MAX(0, NSWidth(self.bounds) - [self workspaceRailWidth] - sidecarWidth - kWorkspaceMinimumTerminalLayoutWidth));
    if (maximumWidth <= 0) {
        return 0;
    }
    const CGFloat minimumWidth = MIN(kWorkspaceFilesTreeMinimumWidth, maximumWidth);
    return [self retinaRound:MAX(minimumWidth, MIN(preferredWidth, maximumWidth))];
}

- (CGFloat)workspaceFilesTreeWidth {
    if (_workspaceDesignLabBackFaceActive) {
        return 0;
    }
    if (!self.shouldShowWorkspaceFilesTree) {
        return 0;
    }
    return [self constrainedWorkspaceFilesTreeWidthForPreferredWidth:self.workspaceFilesTreePreferredWidth];
}

- (NSRect)workspaceFilesTreeResizeHandleFrame {
    const CGFloat filesWidth = [self workspaceFilesTreeWidth];
    if (filesWidth <= 0) {
        return NSZeroRect;
    }
    const CGFloat x = [self workspaceRailWidth] + filesWidth;
    return NSMakeRect(MAX(0, x - kWorkspaceRailResizeHandleWidth / 2.0),
                      0,
                      kWorkspaceRailResizeHandleWidth,
                      NSHeight(self.bounds));
}

- (BOOL)pointIsInWorkspaceFilesTreeResizeHandle:(NSPoint)point {
    return NSPointInRect(point, [self workspaceFilesTreeResizeHandleFrame]);
}

- (NSRect)workspaceRailResizeHandleFrame {
    if (!self.shouldShowWorkspaceRail) {
        return NSZeroRect;
    }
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

- (NSRect)workspaceSidecarResizeHandleFrame {
    if (!self.shouldShowWorkspaceSidecar || _workspaceDesignLabBackFaceActive) {
        return NSZeroRect;
    }
    const CGFloat sidecarWidth = [self workspaceSidecarWidth];
    if (sidecarWidth <= 0) {
        return NSZeroRect;
    }
    const CGFloat scale = MAX(1, self.window.backingScaleFactor);
    const CGFloat seamCoverWidth = 1.0 / scale;
    const CGFloat sidecarX = self.workspaceSidecarExpanded
        ? [self workspaceRailWidth]
        : (NSWidth(self.bounds) - sidecarWidth - seamCoverWidth);
    return NSMakeRect(sidecarX - kWorkspaceRailResizeHandleWidth / 2.0,
                      0,
                      kWorkspaceRailResizeHandleWidth,
                      NSHeight(self.bounds));
}

- (BOOL)pointIsInWorkspaceSidecarResizeHandle:(NSPoint)point {
    return NSPointInRect(point, [self workspaceSidecarResizeHandleFrame]);
}

- (void)persistWorkspaceRailPreferredWidth {
    [[iTermUserDefaults userDefaults] setDouble:[self workspaceRailWidth]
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
    if (_workspaceDesignLabBackFaceActive) {
        return 0;
    }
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

// Window sizing adds these to the terminal's size, so they must count every
// point the terminal frame gives up, the well's insets included: anything left
// out shrinks the window by that much on every fit (a theme change, closing a
// tab) until the well switches off.
- (CGFloat)workspaceChromeReservedWidthForWindowSizing {
    const NSEdgeInsets well = [self workspaceTerminalWellInsets];
    return [self retinaRound:([self workspaceRailWidth] + [self workspaceFilesTreeWidth] +
                              [self workspaceSidecarReservedWidthForWindowSizing] + well.left + well.right)];
}

- (CGFloat)workspaceChromeReservedHeightForWindowSizing {
    const NSEdgeInsets well = [self workspaceTerminalWellInsets];
    return [self workspaceMainHeaderHeight] + well.top + well.bottom;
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
    const CGFloat filesWidth = MIN([self workspaceFilesTreeWidth], MAX(0, NSWidth(frame) - railWidth));
    const CGFloat leftChrome = railWidth + filesWidth;
    const CGFloat terminalWidthAfterLeft = MAX(0, NSWidth(frame) - leftChrome);
    const NSEdgeInsets well = [self workspaceTerminalWellInsets];
    const CGFloat maximumSidecarReservation = MAX(0, terminalWidthAfterLeft - kWorkspaceMinimumTerminalLayoutWidth - well.left - well.right);
    const CGFloat sidecarWidth = MIN([self workspaceSidecarLayoutReservedWidth], maximumSidecarReservation);
    frame.origin.x += leftChrome;
    frame.size.width = MAX(0, terminalWidthAfterLeft - sidecarWidth);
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
        const NSRect space = [self workspaceTerminalSpaceForTerminalFrame:self.tabView.frame];
        const CGFloat computed = [self retinaRound:MAX(0, NSHeight(self.bounds) - NSMaxY(space))];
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

#pragma mark - Main header

// After Conductor's main view: a strip across the terminal column, closed by a
// hairline, carrying the "Open in" button and the sidecar toggle.
static const CGFloat kWorkspaceMainHeaderHeight = 33;

// On by default. NoSyncWorkspaceMainHeader = NO hides it; it is read on every
// layout, so flipping it takes effect at the next relayout.
- (BOOL)workspaceMainHeaderVisible {
    NSNumber *enabled = [[iTermUserDefaults userDefaults] objectForKey:@"NoSyncWorkspaceMainHeader"];
    return ((enabled == nil || enabled.boolValue) &&
            [self workspaceRailOwnsTabBarNavigation] &&
            !_workspaceDesignLabBackFaceActive &&
            !self.workspaceSidecarExpanded);
}

- (CGFloat)workspaceMainHeaderHeight {
    return [self workspaceMainHeaderVisible] ? kWorkspaceMainHeaderHeight : 0;
}

// The shared status bar's height while it sits at the top of the window with
// the header showing. It then hangs under the header, and the terminal column
// starts under both (windowDecorationSize counts both heights).
- (CGFloat)workspaceMainHeaderTopStatusBarHeight {
    if (![self workspaceMainHeaderVisible] ||
        ![_delegate rootTerminalViewSharedStatusBarViewController] ||
        [iTermPreferences unsignedIntegerForKey:kPreferenceKeyStatusBarPosition] != iTermStatusBarPositionTop) {
        return 0;
    }
    return iTermGetStatusBarHeight();
}

// The terminal column under the header. The top edge is clamped, not reduced,
// so re-applying this to an already-placed frame (live resize does) never
// shrinks the terminal a second time.
- (NSRect)frameByApplyingWorkspaceChromeToTerminalFrame:(NSRect)frame {
    NSRect result = [self frameByApplyingWorkspaceChromeToFrame:frame];
    const CGFloat headerHeight = [self workspaceMainHeaderHeight];
    if (headerHeight > 0 && !CGRectIsEmpty(result)) {
        const CGFloat top = NSHeight(self.bounds) - headerHeight - [self workspaceMainHeaderTopStatusBarHeight];
        if (NSMaxY(result) > top) {
            result.size.height = MAX(0, top - NSMinY(result));
        }
    }
    const NSEdgeInsets well = [self workspaceTerminalWellInsets];
    if (well.left > 0 && !CGRectIsEmpty(result)) {
        result = [self retinaRoundRect:NSMakeRect(NSMinX(result) + well.left,
                                                  NSMinY(result) + well.bottom,
                                                  MAX(0, NSWidth(result) - well.left - well.right),
                                                  MAX(0, NSHeight(result) - well.top - well.bottom))];
    }
    return result;
}

#pragma mark - Terminal well

// Minimal's terminal well, on by default (NoSyncWorkspaceTerminalWell NO turns
// it off): only in the workspace layout, and only in a window large enough to
// give the space up (iTermWorkspaceTerminalWellInsets).
- (NSEdgeInsets)workspaceTerminalWellInsets {
    if (![self workspaceMainHeaderVisible]) {
        return NSEdgeInsetsZero;
    }
    return iTermWorkspaceTerminalWellInsets(self.bounds.size);
}

- (BOOL)workspaceTerminalWellIsActive {
    return [self workspaceTerminalWellInsets].left > 0;
}

// How far below the top of the window the terminal's first line sits: the
// header, a shared status bar hung under it, then the well's top inset (the
// same steps frameByApplyingWorkspaceChromeToTerminalFrame: takes).
- (CGFloat)workspaceTerminalTopInset {
    return ([self workspaceMainHeaderHeight] +
            [self workspaceMainHeaderTopStatusBarHeight] +
            [self workspaceTerminalWellInsets].top);
}

// The space a terminal frame was placed in, before the well's insets. Code
// that measures from the terminal's edges (the live-resize reservation, the
// sidebar's aligned top) measures from here, so the well never moves it.
- (NSRect)workspaceTerminalSpaceForTerminalFrame:(NSRect)frame {
    const NSEdgeInsets well = [self workspaceTerminalWellInsets];
    if (well.left <= 0 || CGRectIsEmpty(frame)) {
        return frame;
    }
    return NSMakeRect(NSMinX(frame) - well.left,
                      NSMinY(frame) - well.bottom,
                      NSWidth(frame) + well.left + well.right,
                      NSHeight(frame) + well.top + well.bottom);
}

- (void)workspaceTabViewFrameDidChange:(NSNotification *)notification {
    [self layoutWorkspaceTerminalWell];
}

// The well is the terminal's own background, rounded, showing its padding
// around the terminal. The terminal is never masked, so the GPU renderer pays
// nothing for the corners. The well goes clear when the terminal shows the
// desktop or a background image through, which the terminal draws itself.
- (void)layoutWorkspaceTerminalWell {
    const BOOL active = [self workspaceTerminalWellIsActive];
    if (active != _workspaceTerminalWellWasActive) {
        // The window crossed the well's size threshold: the backing behind
        // the terminal switches between the sheet and the terminal's colour.
        _workspaceTerminalWellWasActive = active;
        [self setWorkspaceBackingColor:iTermWorkspaceMainViewBackgroundColorForView(self, 1)];
    }
    if (!active || CGRectIsEmpty(self.tabView.frame) || self.tabView.hidden) {
        _workspaceTerminalWellView.hidden = YES;
        _workspaceTerminalMarginView.hidden = YES;
        return;
    }
    if (!_workspaceTerminalWellView) {
        _workspaceTerminalWellView = [[iTermLayerBackedSolidColorView alloc] initWithFrame:NSZeroRect
                                                                                     color:NSColor.clearColor];
        _workspaceTerminalWellRingLayer = [CAShapeLayer layer];
        _workspaceTerminalWellRingLayer.fillRule = kCAFillRuleEvenOdd;
        [_workspaceTerminalWellView.layer addSublayer:_workspaceTerminalWellRingLayer];
        [self addSubview:_workspaceTerminalWellView positioned:NSWindowBelow relativeTo:self.tabView];
        _workspaceTerminalMarginView = [[iTermWorkspaceTerminalMarginView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_workspaceTerminalMarginView positioned:NSWindowBelow relativeTo:_workspaceTerminalWellView];
    }
    // Opaque, the well is the terminal's colour, rounded, over the sheet the
    // backing paints. See-through (Transparency in this window), every point
    // gets exactly one translucent fill: the backing paints nothing, the
    // margin view paints the sheet round the well, the well only its ring
    // round the terminal, and the terminal paints itself. Shapes, not masks:
    // the terminal is never masked.
    const double transparency = iTermWorkspaceTransparencyPercentForWindow(self.window);
    const BOOL seeThrough = transparency > 0;
    const CGFloat padding = iTermWorkspaceTerminalWellPadding();
    const NSRect wellFrame = NSInsetRect(self.tabView.frame, -padding, -padding);
    const CGFloat radius = MIN(iTermWorkspaceTerminalWellRadius(), MIN(NSWidth(wellFrame), NSHeight(wellFrame)) / 2);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _workspaceTerminalWellView.color = (seeThrough || !_backgroundImage.hidden) ? NSColor.clearColor
                                                                              : iTermWorkspaceMainViewBackgroundColorForView(self, 1);
    // Circular while see-through, so the layer's edge meets the shapes' edge.
    _workspaceTerminalWellView.layer.cornerCurve = seeThrough ? kCACornerCurveCircular : kCACornerCurveContinuous;
    _workspaceTerminalWellView.layer.cornerRadius = radius;
    // With hairlines on, the well's edge is the main view's only line.
    _workspaceTerminalWellView.layer.borderWidth =
        iTermWorkspaceChromeShowsHairlines() ? 1.0 / MAX(1, self.window.backingScaleFactor) : 0;
    _workspaceTerminalWellView.layer.borderColor = [self workspaceMainHeaderHairlineColor].CGColor;
    _workspaceTerminalWellView.frame = wellFrame;
    _workspaceTerminalWellView.hidden = NO;
    _workspaceTerminalWellRingLayer.hidden = !seeThrough;
    _workspaceTerminalMarginView.hidden = !seeThrough;
    if (seeThrough) {
        // The ring round the terminal, in the terminal's colour at the
        // terminal's alpha, so the well reads as the terminal's own.
        const NSRect wellBounds = (NSRect){ NSZeroPoint, wellFrame.size };
        CGMutablePathRef ring = CGPathCreateMutable();
        CGPathAddRoundedRect(ring, NULL, wellBounds, radius, radius);
        CGPathAddRect(ring, NULL, NSInsetRect(wellBounds, padding, padding));
        _workspaceTerminalWellRingLayer.frame = wellBounds;
        _workspaceTerminalWellRingLayer.path = ring;
        CGPathRelease(ring);
        _workspaceTerminalWellRingLayer.fillColor = iTermWorkspaceMainViewBackgroundColorForView(self, 1.0 - transparency / 100.0).CGColor;

        // The sheet round the well: the terminal's space minus the well.
        const NSRect space = [self workspaceTerminalSpaceForTerminalFrame:self.tabView.frame];
        const NSRect spaceBounds = (NSRect){ NSZeroPoint, space.size };
        CGMutablePathRef margin = CGPathCreateMutable();
        CGPathAddRect(margin, NULL, spaceBounds);
        CGPathAddRoundedRect(margin, NULL, NSOffsetRect(wellFrame, -NSMinX(space), -NSMinY(space)), radius, radius);
        _workspaceTerminalMarginView.frame = space;
        _workspaceTerminalMarginView.shapeLayer.frame = spaceBounds;
        _workspaceTerminalMarginView.shapeLayer.path = margin;
        CGPathRelease(margin);
        _workspaceTerminalMarginView.shapeLayer.fillColor =
            iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self))).CGColor;
    }
    [CATransaction commit];
}

// A shared status bar at the top moves down under the header rather than
// being covered by it. Clamped like the terminal column, so re-applying it to
// a placed frame changes nothing.
- (NSRect)frameByApplyingWorkspaceChromeToStatusBarFrame:(NSRect)frame {
    NSRect result = [self frameByApplyingWorkspaceChromeToFrame:frame];
    if ([self workspaceMainHeaderTopStatusBarHeight] > 0 && !CGRectIsEmpty(result)) {
        const CGFloat top = NSHeight(self.bounds) - [self workspaceMainHeaderHeight];
        result.origin.y = MIN(NSMinY(result), top - NSHeight(result));
    }
    return result;
}

- (void)layoutWorkspaceMainHeader {
    if (![self workspaceMainHeaderVisible]) {
        _workspaceMainHeaderView.hidden = YES;
        return;
    }
    if (!_workspaceMainHeaderView) {
        _workspaceMainHeaderView = [[iTermWorkspaceMainHeaderView alloc] initWithFrame:NSZeroRect];
        _workspaceMainHeaderView.delegate = self;
        _workspaceMainHeaderView.needsYouKeyHint = _workspaceNeedsYouKeyHint ?: @"";
        _workspaceMainHeaderView.needsYouCount = _workspaceNeedsYouCount;
    }
    id delegate = self.delegate;
    _workspaceMainHeaderView.host = ([delegate conformsToProtocol:@protocol(iTermWorkspaceOpenTargetHost)]
                                     ? (id<iTermWorkspaceOpenTargetHost>)delegate
                                     : nil);
    _workspaceMainHeaderView.frame = [self workspaceMainHeaderFrame];
    _workspaceMainHeaderView.hidden = NO;
    if (_workspaceMainHeaderView.superview != self) {
        // Above the terminal, below the titlebar overlay (added topmost later).
        [self addSubview:_workspaceMainHeaderView positioned:NSWindowAbove relativeTo:self.tabView];
    }
    [self updateWorkspaceMainHeaderLeadingInset];
}

- (void)setWorkspaceNeedsYouCount:(NSUInteger)count keyHint:(NSString *)keyHint {
    _workspaceNeedsYouCount = count;
    _workspaceNeedsYouKeyHint = [keyHint copy];
    _workspaceMainHeaderView.needsYouKeyHint = keyHint ?: @"";
    _workspaceMainHeaderView.needsYouCount = count;
}

- (NSRect)workspaceMainHeaderFrame {
    const NSRect strip = NSMakeRect(0,
                                    NSHeight(self.bounds) - kWorkspaceMainHeaderHeight,
                                    NSWidth(self.bounds),
                                    kWorkspaceMainHeaderHeight);
    return [self retinaRoundRect:[self frameByApplyingWorkspaceChromeToFrame:strip]];
}

- (NSColor *)workspaceMainHeaderBackgroundColor {
    // The header continues the sidebar's chrome across the terminal column.
    return iTermWorkspaceChromeBackgroundColorForView(self,
                                                      iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
}

- (BOOL)workspaceMainHeaderIsDark {
    return !iTermWorkspaceChromeUsesLightThemeForView(self);
}

// The menu takes the paired theme's raised card; other themes get one quiet
// step up from the chrome it hangs over.
- (NSColor *)workspaceMainHeaderMenuSurfaceColor {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeCardColor(theme);
    }
    NSColor *chrome = iTermWorkspaceChromeBackgroundColorForView(self, 1.0);
    NSColor *raised = [self workspaceMainHeaderIsDark] ? [chrome blendedColorWithFraction:0.06 ofColor:NSColor.whiteColor]
                                                       : [chrome blendedColorWithFraction:0.7 ofColor:NSColor.whiteColor];
    return raised ?: chrome;
}

- (NSColor *)workspaceMainHeaderMenuInkColor {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeInkColor(theme);
    }
    return [self workspaceMainHeaderIsDark] ? [NSColor colorWithSRGBRed:225.0 / 255.0 green:222.0 / 255.0 blue:218.0 / 255.0 alpha:0.9]
                                            : [NSColor colorWithWhite:0 alpha:0.82];
}

// The theme accent: the paired themes' orange (#F0883E, about 6:1 on dark
// chrome), the same on other dark chrome, and a deeper cut on light chrome
// (#C2570C) so the mark stays visible there.
- (NSColor *)workspaceMainHeaderAccentColor {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeAccentColor(theme);
    }
    return [self workspaceMainHeaderIsDark] ? [NSColor colorWithSRGBRed:0xF0 / 255.0 green:0x88 / 255.0 blue:0x3E / 255.0 alpha:1]
                                            : [NSColor colorWithSRGBRed:0xC2 / 255.0 green:0x57 / 255.0 blue:0x0C / 255.0 alpha:1];
}

// Green for commits moving between the branch and its upstream (the ahead and
// behind arrows); a deeper cut on light chrome.
- (NSColor *)workspaceMainHeaderSyncColor {
    return [self workspaceMainHeaderIsDark] ? [NSColor colorWithSRGBRed:0x56 / 255.0 green:0xC2 / 255.0 blue:0x6A / 255.0 alpha:1]
                                            : [NSColor colorWithSRGBRed:0x2E / 255.0 green:0x8A / 255.0 blue:0x44 / 255.0 alpha:1];
}

- (NSColor *)workspaceMainHeaderMenuSecondaryInkColor {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeSecondaryInkColor(theme);
    }
    return [self workspaceMainHeaderIsDark] ? [NSColor colorWithSRGBRed:225.0 / 255.0 green:222.0 / 255.0 blue:218.0 / 255.0 alpha:0.55]
                                            : [NSColor colorWithWhite:0 alpha:0.5];
}

- (NSRect)workspaceLiveTerminalReservationRect {
    NSRect tab = [self workspaceTerminalSpaceForTerminalFrame:self.tabView.frame];
    if (CGRectIsEmpty(tab)) {
        tab = self.bounds;
    }
    NSRect proposed = NSMakeRect(0, NSMinY(tab), NSWidth(self.bounds), MAX(1, NSHeight(tab)));
    return [self frameByApplyingWorkspaceChromeToTerminalFrame:proposed];
}

// The left chrome moves as one strip on every drag frame: the sidebar, the
// Files panel beside it, and the edge hairline and header that follow them;
// then the terminal's reserved frame. Each drag used to move only its own
// panel, so dragging the sidebar left the Files panel behind, a bare band
// beside it and the terminal sliding underneath.
- (void)layoutWorkspaceLeftChromeForLiveResize {
    [self synchronizeWorkspaceRailGeometry];
    [self layoutWorkspaceFilesTree];
    [self layoutWorkspaceLeftChromeEdge];
    [self applyLiveWorkspaceChromeReservation];
}

// What a frozen terminal leaves uncovered while chrome is dragged is painted
// as the terminal itself: its main-view background (the backing colour can be
// a tab colour or white, which read as a light band), or clear when the
// window shows the desktop through.
- (NSColor *)workspaceLiveFillColor {
    const BOOL revealDesktop = iTermWorkspaceTransparencyPercentForWindow(self.window) > 0;
    return revealDesktop ? NSColor.clearColor : iTermWorkspaceMainViewBackgroundColorForView(self, 1);
}

- (void)applyLiveWorkspaceChromeReservation {
    const NSRect live = [self workspaceLiveTerminalReservationRect];
    NSColor *fillColor = [self workspaceLiveFillColor];
    if (!_workspaceChromeLiveFill) {
        _workspaceChromeLiveFill = [[iTermLayerBackedSolidColorView alloc] initWithFrame:live color:fillColor];
        _workspaceChromeLiveFill.autoresizingMask = NSViewHeightSizable;
        [self addSubview:_workspaceChromeLiveFill positioned:NSWindowBelow relativeTo:self.tabView];
    }
    _workspaceChromeLiveFill.color = fillColor;
    _workspaceChromeLiveFill.hidden = NO;
    _workspaceChromeLiveFill.frame = live;
    [_workspaceChromeLiveFill setNeedsDisplay:YES];
    [self setNeedsDisplayInRect:live];

    if (self.tabView.autoresizesSubviews) {
        _workspaceChromeSavedTabViewAutoresizesSubviews = YES;
        self.tabView.autoresizesSubviews = NO;
    }
    if (!NSEqualRects(self.tabView.frame, live)) {
        self.tabView.frame = live;
    }
}

- (void)endLiveWorkspaceChromeReservation {
    if (_workspaceChromeSavedTabViewAutoresizesSubviews) {
        self.tabView.autoresizesSubviews = YES;
        _workspaceChromeSavedTabViewAutoresizesSubviews = NO;
    }
    _workspaceChromeLiveFill.hidden = YES;
}

- (void)synchronizeWorkspaceRailGeometry {
    if (!self.workspaceRailView) {
        return;
    }
    const CGFloat railWidth = [self workspaceRailWidth];
    const BOOL expanded = self.shouldShowWorkspaceRail && railWidth > 0;
    const BOOL compact = !expanded && railWidth > 0 && !_workspaceDesignLabBackFaceActive;
    self.workspaceRailView.hidden = !expanded || _workspaceDesignLabBackFaceActive;
    self.workspaceRailView.contentTopInset = [self workspaceRailContentTopInset];
    const CGFloat scale = MAX(1, self.window.backingScaleFactor);
    const CGFloat seamCoverWidth = expanded ? 1.0 / scale : 0;
    self.workspaceRailView.frame = NSMakeRect(0, 0, expanded ? (railWidth + seamCoverWidth) : 0, NSHeight(self.bounds));
    if (self.workspaceRailIconStrip) {
        self.workspaceRailIconStrip.hidden = !compact;
        if (compact) {
            self.workspaceRailIconStrip.hidden = NO;
            self.workspaceRailIconStrip.topInset = [self workspaceRailContentTopInset];
            self.workspaceRailIconStrip.frame = NSMakeRect(0, 0, kWorkspaceRailCompactWidth, NSHeight(self.bounds));
            [self.workspaceRailIconStrip reload];
            [self.workspaceRailIconStrip setNeedsDisplay:YES];
        }
    }
    [self layoutWorkspaceRailRevealButton];
    [self layoutWorkspaceLeftChromeEdge];
}

- (void)layoutWorkspaceRail {
    [self synchronizeWorkspaceRailGeometry];
    if (self.workspaceRailView.superview != self) {
        [self addSubview:self.workspaceRailView positioned:NSWindowAbove relativeTo:self.tabView];
    } else if (!_workspaceRailResizing) {
        [self.workspaceRailView.superview addSubview:self.workspaceRailView
                                          positioned:NSWindowAbove
                                          relativeTo:self.tabView];
    }
    if (self.workspaceRailIconStrip) {
        if (self.workspaceRailIconStrip.superview != self) {
            [self addSubview:self.workspaceRailIconStrip positioned:NSWindowAbove relativeTo:self.tabView];
        } else if (!_workspaceRailResizing) {
            [self.workspaceRailIconStrip.superview addSubview:self.workspaceRailIconStrip
                                                   positioned:NSWindowAbove
                                                   relativeTo:self.tabView];
        }
    }
    [self layoutWorkspaceFilesTree];
    [self layoutWorkspaceLeftChromeEdge];
    [self layoutWorkspaceRailRevealButton];
}

- (void)layoutWorkspaceFilesTree {
    if (!self.workspaceFilesTreeView) {
        return;
    }
    const CGFloat filesWidth = [self workspaceFilesTreeWidth];
    const BOOL show = filesWidth > 0 && !_workspaceDesignLabBackFaceActive;
    self.workspaceFilesTreeView.hidden = !show;
    if (!show) {
        return;
    }
    self.workspaceFilesTreeView.contentTopInset = [self workspaceRailContentTopInset];
    self.workspaceFilesTreeView.frame = NSMakeRect([self workspaceRailWidth],
                                                   0,
                                                   filesWidth,
                                                   NSHeight(self.bounds));
    if (self.workspaceFilesTreeView.superview != self) {
        [self addSubview:self.workspaceFilesTreeView positioned:NSWindowAbove relativeTo:self.tabView];
    }
    [self.workspaceFilesTreeView setNeedsLayout:YES];
    [self.workspaceFilesTreeView layoutSubtreeIfNeeded];
}

// The sidebar toggle stays put in the titlebar band beside the window's
// buttons, open or closed, so the control is where the hand left it.
- (void)layoutWorkspaceRailRevealButton {
    NSButton *button = self.workspaceRailRevealButton;
    if (!button) {
        return;
    }
    button.hidden = _workspaceDesignLabBackFaceActive;
    if (button.hidden) {
        return;
    }
    const CGFloat buttonWidth = 28;
    const CGFloat buttonHeight = 24;
    const NSRect stoplightFrame = [self frameForStandardWindowButtons];
    const BOOL haveStoplights = ![self.delegate anyFullScreen] && !CGRectIsEmpty(stoplightFrame);
    // Just past the titlebar overlay's stoplight corner, which keeps the
    // clicks inside it for the window's own buttons.
    const CGFloat buttonX = (haveStoplights
                             ? [self titlebarOverlayContentInsets].left + [self titlebarOverlayCornerWidth]
                             : 8);
    CGFloat buttonY;
    if ([self workspaceMainHeaderVisible]) {
        buttonY = NSHeight(self.bounds) - kWorkspaceMainHeaderHeight / 2.0 - buttonHeight / 2.0;
    } else if (haveStoplights) {
        buttonY = NSMidY(stoplightFrame) - buttonHeight / 2.0;
    } else {
        buttonY = NSHeight(self.bounds) - buttonHeight - 4;
    }
    buttonY = MIN(MAX(8, buttonY), MAX(8, NSHeight(self.bounds) - buttonHeight - 4));
    button.frame = [self retinaRoundRect:NSMakeRect(buttonX, buttonY, buttonWidth, buttonHeight)];
    [self updateWorkspaceRailRevealButtonIcon];
    // Above the chrome it sits on (rail, files tree, header); re-inserted only
    // when something has been placed over it, so a click in flight survives.
    NSArray<NSView *> *subviews = self.subviews;
    const NSUInteger buttonIndex = [subviews indexOfObject:button];
    BOOL covered = (buttonIndex == NSNotFound);
    for (NSView *view in subviews) {
        if (covered) {
            break;
        }
        if (view == self.workspaceRailView || view == self.workspaceFilesTreeView || view == _workspaceMainHeaderView) {
            covered = [subviews indexOfObject:view] > buttonIndex;
        }
    }
    if (covered) {
        [self addSubview:button positioned:NSWindowAbove relativeTo:nil];
    }
    [self updateWorkspaceMainHeaderLeadingInset];
}

// The header's leading content starts after whatever sits over its leading
// end: the window buttons and the sidebar toggle while the sidebar is closed.
- (void)updateWorkspaceMainHeaderLeadingInset {
    if (!_workspaceMainHeaderView) {
        return;
    }
    const CGFloat headerMinX = NSMinX(_workspaceMainHeaderView.frame);
    NSButton *toggle = self.workspaceRailRevealButton;
    CGFloat inset = 12;
    if (toggle && !toggle.isHidden && NSMaxX(toggle.frame) > headerMinX) {
        inset = NSMaxX(toggle.frame) - headerMinX + 8;
    }
    _workspaceMainHeaderView.leadingInset = inset;
}

- (NSColor *)workspaceMainHeaderHairlineColor {
    return [self workspaceMainHeaderIsDark] ? [NSColor colorWithWhite:1 alpha:0.07] : [NSColor colorWithWhite:0 alpha:0.09];
}

// With hairlines on, the sidebar (and the files tree beside it) ends on its
// own full-height hairline, the same line that closes the header; otherwise
// it ends on the change of tone. The header follows the edge so the two lines
// meet while dragging too.
- (void)layoutWorkspaceLeftChromeEdge {
    const CGFloat leftChrome = [self workspaceRailWidth] + [self workspaceFilesTreeWidth];
    if (_workspaceMainHeaderView && !_workspaceMainHeaderView.hidden) {
        _workspaceMainHeaderView.frame = [self workspaceMainHeaderFrame];
        [self updateWorkspaceMainHeaderLeadingInset];
    }
    if (leftChrome <= 0 || _workspaceDesignLabBackFaceActive || !iTermWorkspaceChromeShowsHairlines()) {
        _workspaceLeftChromeEdgeView.hidden = YES;
        return;
    }
    if (!_workspaceLeftChromeEdgeView) {
        _workspaceLeftChromeEdgeView = [[iTermWorkspaceEdgeHairlineView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_workspaceLeftChromeEdgeView positioned:NSWindowAbove relativeTo:nil];
    }
    const CGFloat pixel = 1.0 / MAX(1, self.window.backingScaleFactor);
    _workspaceLeftChromeEdgeView.color = [self workspaceMainHeaderHairlineColor];
    _workspaceLeftChromeEdgeView.frame = NSMakeRect(leftChrome - pixel, 0, pixel, NSHeight(self.bounds));
    _workspaceLeftChromeEdgeView.hidden = NO;
}

- (void)railIconStripExpandLabeledRail {
    if (self.shouldShowWorkspaceRail) {
        return;
    }
    [NSApp sendAction:@selector(toggleWorkspaceRailVisibility:) to:nil from:self];
}

- (void)railIconStripDidRequestExpand:(NSView *)strip {
    [self railIconStripExpandLabeledRail];
}

- (void)railIconStrip:(NSView *)strip didSelectFacet:(NSString *)facet {
    [self.workspaceRailView selectSidebarFacet:facet];
    [self railIconStripExpandLabeledRail];
}

- (void)railIconStripDidRequestCreate:(NSView *)strip {
    (void)strip;
    [NSApp sendAction:@selector(toggleWorkspaceCreate:) to:nil from:self];
}

- (BOOL)railIconStripCreateVisible:(NSView *)strip {
    (void)strip;
    return _workspaceCreateVisible;
}

// Plugins and MCP live in Settings (plan 2026-12-15, Phase 3).
- (void)railIconStripDidSelectPlugins:(NSView *)strip {
    (void)strip;
    [self showWorkspaceSettingsAtPage:@"plugins"];
}

- (void)railIconStripDidRequestSettings:(NSView *)strip fromButton:(NSButton *)button {
    (void)strip;
    (void)button;
    [self toggleWorkspaceSettingsAtPage:@"appearance"];
}

- (void)railIconStripDidRequestFiles:(NSView *)strip {
    (void)strip;
    [NSApp sendAction:@selector(toggleWorkspaceFilesTreeVisibility:) to:nil from:self];
}

- (BOOL)railIconStripPluginsSelected:(NSView *)strip {
    (void)strip;
    return _workspaceSettingsVisible && [_workspaceSettingsPage isEqualToString:@"plugins"];
}

- (NSString *)railIconStripSelectedFacet:(NSView *)strip {
    return [self.workspaceRailView sidebarSelectedFacet];
}

- (NSImage *)railStripSymbolNamed:(NSString *)symbolName description:(NSString *)description {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:description];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:13
                                                                                                weight:NSFontWeightLight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    image.template = YES;
    return image;
}

- (NSImage *)railIconStrip:(NSView *)strip imageForKey:(NSString *)key selected:(BOOL)selected {
    (void)selected;
    if ([key isEqualToString:@"expand"]) {
        return [self workspaceFloatingSidecarToggleImageWithDescription:@"Show Sidebar"];
    }
    if ([key isEqualToString:@"workspace"]) {
        return [self railStripSymbolNamed:@"square.grid.2x2" description:@"Workspace"];
    }
    if ([key isEqualToString:@"operator"]) {
        return [self railStripSymbolNamed:@"person" description:@"Operator"];
    }
    if ([key isEqualToString:@"create"]) {
        return [self railStripSymbolNamed:@"plus.square" description:@"Create"]
            ?: [self railStripSymbolNamed:@"plus" description:@"Create"];
    }
    if ([key isEqualToString:@"plugins"]) {
        NSImage *plug = [self railStripSymbolNamed:@"powerplug" description:@"Plugins"];
        return plug ?: [self railStripSymbolNamed:@"cable.connector" description:@"Plugins"];
    }
    if ([key isEqualToString:@"files"]) {
        return [self railStripSymbolNamed:@"folder" description:@"Files"]
            ?: [self railStripSymbolNamed:@"internaldrive" description:@"Files"];
    }
    if ([key isEqualToString:@"settings"]) {
        return [self railStripSymbolNamed:@"paintpalette" description:@"Appearance"]
            ?: [self railStripSymbolNamed:@"circle.lefthalf.filled" description:@"Appearance"];
    }
    return nil;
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
                                                                      iTermWorkspaceAlphaForBaseAlpha(self.workspaceSidecarView, iTermWorkspaceChromeBaseAlphaForView(self.workspaceSidecarView)));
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

#pragma mark - Library

// The Library (the sidebar's search icon) lists every Twin-Sparrow arc. It
// takes the place an expanded sidecar takes, right of the rail, in a child
// window of its own: the same compositing rule as the sidecar, while the
// sidecar's mode, width and expansion are never touched, so closing the
// Library restores them by construction. The column it replaces draws nothing
// meanwhile (setWorkspaceColumnReplacedByExpandedSidecar:), and keyboard focus
// returns where it was.

- (BOOL)workspaceLibraryVisible {
    return _workspaceLibraryVisible;
}

- (void)toggleWorkspaceLibraryInDirectory:(NSString *)directory
                                activeArc:(NSString *)activeArc
                                 liveArcs:(NSArray<NSString *> *)liveArcs {
    if (_workspaceLibraryVisible) {
        [self hideWorkspaceLibrary];
    } else {
        [self showWorkspaceLibraryInDirectory:directory activeArc:activeArc liveArcs:liveArcs];
    }
}

- (void)showWorkspaceLibraryInDirectory:(NSString *)directory
                              activeArc:(NSString *)activeArc
                               liveArcs:(NSArray<NSString *> *)liveArcs {
    if (_workspaceLibraryVisible || !self.window) {
        return;
    }
    [self hideWorkspaceCreate];
    [self hideWorkspaceSettings];
    _workspaceLibraryVisible = YES;
    _workspaceLibraryPreviousFirstResponder = self.window.firstResponder;
    [self workspaceLibraryWindow];
    [self updateWorkspaceLibraryAppearance];
    // Each open starts where you are: the active tab's folder (plan §5.1a).
    [_workspaceLibraryView setScopeDirectory:directory home:NSHomeDirectory() activeArc:activeArc];
    [_workspaceLibraryView setLiveArcs:liveArcs ?: @[]];
    [_workspaceLibraryView startObservingIndex];
    [self layoutWorkspaceSidecar];
    [_workspaceLibraryWindow makeKeyWindow];
    [_workspaceLibraryView focusPage];
}

- (void)hideWorkspaceLibrary {
    if (!_workspaceLibraryVisible) {
        return;
    }
    _workspaceLibraryVisible = NO;
    [_workspaceLibraryView stopObservingIndex];
    [self layoutWorkspaceSidecar];
    NSResponder *previous = _workspaceLibraryPreviousFirstResponder;
    _workspaceLibraryPreviousFirstResponder = nil;
    if (self.window.isVisible) {
        [self.window makeKeyWindow];
        if ([previous isKindOfClass:NSView.class] && ((NSView *)previous).window == self.window) {
            [self.window makeFirstResponder:previous];
        }
    }
}

- (NSWindow *)workspaceLibraryWindow {
    if (_workspaceLibraryWindow) {
        return _workspaceLibraryWindow;
    }
    _workspaceLibraryView = [[iTermSessionLibraryView alloc] initWithFrame:NSMakeRect(0, 0, 640, 480)];
    _workspaceLibraryView.delegate = self;
    // The sidecar's panel class: borderless, and menu shortcuts still reach
    // the terminal window while the Library is key.
    NSPanel *panel = [[iTermWorkspaceSidecarPanel alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
                                                                   styleMask:NSWindowStyleMaskBorderless
                                                                     backing:NSBackingStoreBuffered
                                                                       defer:YES];
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.floatingPanel = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.hasShadow = NO;
    panel.contentView = _workspaceLibraryView;
    _workspaceLibraryView.frame = ((NSView *)panel.contentView).bounds;
    _workspaceLibraryView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _workspaceLibraryWindow = panel;
    return panel;
}

// The sidebar's ground and theme: the panel paints the ground (the page draws
// none), and the page takes the sidebar's theme token, so the two read as one.
- (void)updateWorkspaceLibraryAppearance {
    if (!_workspaceLibraryWindow) {
        return;
    }
    // As the sidecar's panel: opaque unless Transparency is on. See-through,
    // the window paints the one fill; the page paints none, so it never doubles.
    _workspaceLibraryWindow.opaque = (iTermWorkspaceTransparencyPercentForWindow(self.window) <= 0.0);
    _workspaceLibraryWindow.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
    NSString *chromeTheme = iTermWorkspaceChromeCurrentTheme();
    NSString *theme = iTermWorkspacePageThemeToken(chromeTheme, iTermWorkspaceChromeUsesLightThemeForView(self));
    [_workspaceLibraryView setPageTheme:theme
                                   zoom:iTermWorkspaceChromeScale()
                              hairlines:iTermWorkspaceChromeShowsHairlines()
                             laneHeight:[self workspaceMainHeaderHeight]];
}

- (void)layoutWorkspaceLibrary {
    NSWindow *parentWindow = self.window;
    if (!_workspaceLibraryVisible || !parentWindow) {
        [self detachWorkspaceLibraryWindow];
        return;
    }
    NSWindow *panel = [self workspaceLibraryWindow];
    // The expanded sidecar's frame: right of the rail, full height, over the
    // tab strip, with the same one-pixel seam cover.
    const CGFloat seamCoverWidth = 1.0 / MAX(1, parentWindow.backingScaleFactor);
    const NSRect localRect = NSMakeRect([self workspaceRailWidth],
                                        0,
                                        [self workspaceSidecarExpandedWidth] + seamCoverWidth,
                                        NSHeight(self.bounds));
    const NSRect screenRect = [parentWindow convertRectToScreen:[self convertRect:localRect toView:nil]];
    [panel setFrame:screenRect display:YES];
    if (panel.parentWindow != parentWindow) {
        [self detachWorkspaceLibraryWindow];
        [parentWindow addChildWindow:panel ordered:NSWindowAbove];
    }
    [panel orderFront:nil];
}

- (void)detachWorkspaceLibraryWindow {
    if (_workspaceLibraryWindow.parentWindow) {
        [_workspaceLibraryWindow.parentWindow removeChildWindow:_workspaceLibraryWindow];
    }
    [_workspaceLibraryWindow orderOut:nil];
}

- (void)sessionLibraryViewDidRequestClose:(iTermSessionLibraryView *)view {
    [self hideWorkspaceLibrary];
}

- (void)sessionLibraryView:(iTermSessionLibraryView *)view didRequestResumeOfArcAtPath:(NSString *)path {
    [self hideWorkspaceLibrary];
    [self.delegate rootTerminalView:self didRequestResumeArcAtPath:path];
}

#pragma mark - Create

// Create (the rail's Create row, ⇧⌘N) is the brief: what an agent should do,
// what it should read, and where it runs. It is hosted as the Library is, in a
// child window of its own right of the rail, by the same compositing rule; the
// two never show at once. The brief's draft (text and attachments) survives
// closing it, and keyboard focus returns where it was.

- (BOOL)workspaceCreateVisible {
    return _workspaceCreateVisible;
}

- (void)toggleWorkspaceCreateWithProjects:(NSArray<NSDictionary<NSString *, NSString *> *> *)projects
                             activeFolder:(NSString *)activeFolder {
    if (_workspaceCreateVisible) {
        [self hideWorkspaceCreate];
    } else {
        [self showWorkspaceCreateWithProjects:projects activeFolder:activeFolder];
    }
}

- (void)showWorkspaceCreateWithProjects:(NSArray<NSDictionary<NSString *, NSString *> *> *)projects
                           activeFolder:(NSString *)activeFolder {
    if (_workspaceCreateVisible || !self.window) {
        return;
    }
    [self hideWorkspaceLibrary];
    [self hideWorkspaceSettings];
    _workspaceCreateVisible = YES;
    _workspaceCreatePreviousFirstResponder = self.window.firstResponder;
    [self workspaceCreateWindow];
    [self updateWorkspaceCreateAppearance];
    [_workspaceCreateView setProjects:projects ?: @[] activeFolder:activeFolder];
    [self layoutWorkspaceSidecar];
    [_workspaceCreateWindow makeKeyWindow];
    [_workspaceCreateView focusPage];
    // The rail's Create row and the icon strip show the brief open.
    [self.workspaceRailView reloadData];
    [self.workspaceRailIconStrip reload];
}

- (void)showWorkspaceCreateForRoomWithProjects:(NSArray<NSDictionary<NSString *, NSString *> *> *)projects
                                  activeFolder:(NSString *)activeFolder {
    if (!_workspaceCreateVisible) {
        [self showWorkspaceCreateWithProjects:projects activeFolder:activeFolder];
    }
    [_workspaceCreateView presetRoom];
    [_workspaceCreateView focusPage];
}

- (void)hideWorkspaceCreate {
    if (!_workspaceCreateVisible) {
        return;
    }
    _workspaceCreateVisible = NO;
    [self layoutWorkspaceSidecar];
    // However it closed (Esc, Create, a sent brief, a tab chosen), say so.
    [self.workspaceRailView reloadData];
    [self.workspaceRailIconStrip reload];
    NSResponder *previous = _workspaceCreatePreviousFirstResponder;
    _workspaceCreatePreviousFirstResponder = nil;
    if (self.window.isVisible) {
        [self.window makeKeyWindow];
        if ([previous isKindOfClass:NSView.class] && ((NSView *)previous).window == self.window) {
            [self.window makeFirstResponder:previous];
        }
    }
}

- (NSWindow *)workspaceCreateWindow {
    if (_workspaceCreateWindow) {
        return _workspaceCreateWindow;
    }
    // Never nil: Application Support may be impossible to make (the app has warned).
    NSString *briefs = [iTermAurelianFolders briefs];
    _workspaceCreateView = [[iTermCreateBriefView alloc] initWithFrame:NSMakeRect(0, 0, 640, 480) briefsFolder:briefs];
    _workspaceCreateView.delegate = self;
    // The sidecar's panel class: borderless, and menu shortcuts still reach
    // the terminal window while the brief is key.
    NSPanel *panel = [[iTermWorkspaceSidecarPanel alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
                                                                   styleMask:NSWindowStyleMaskBorderless
                                                                     backing:NSBackingStoreBuffered
                                                                       defer:YES];
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.floatingPanel = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.hasShadow = NO;
    panel.contentView = _workspaceCreateView;
    _workspaceCreateView.frame = ((NSView *)panel.contentView).bounds;
    _workspaceCreateView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _workspaceCreateWindow = panel;
    return panel;
}

// The Library's ground and theme, so the brief reads as the same surface.
- (void)updateWorkspaceCreateAppearance {
    if (!_workspaceCreateWindow) {
        return;
    }
    _workspaceCreateWindow.opaque = (iTermWorkspaceTransparencyPercentForWindow(self.window) <= 0.0);
    _workspaceCreateWindow.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
    NSString *chromeTheme = iTermWorkspaceChromeCurrentTheme();
    NSString *theme = iTermWorkspacePageThemeToken(chromeTheme, iTermWorkspaceChromeUsesLightThemeForView(self));
    [_workspaceCreateView setPageTheme:theme
                                  zoom:iTermWorkspaceChromeScale()
                             hairlines:iTermWorkspaceChromeShowsHairlines()
                            laneHeight:[self workspaceMainHeaderHeight]];
}

- (void)layoutWorkspaceCreate {
    NSWindow *parentWindow = self.window;
    if (!_workspaceCreateVisible || !parentWindow) {
        [self detachWorkspaceCreateWindow];
        return;
    }
    NSWindow *panel = [self workspaceCreateWindow];
    // The Library's frame: right of the rail, full height, with the same
    // one-pixel seam cover.
    const CGFloat seamCoverWidth = 1.0 / MAX(1, parentWindow.backingScaleFactor);
    const NSRect localRect = NSMakeRect([self workspaceRailWidth],
                                        0,
                                        [self workspaceSidecarExpandedWidth] + seamCoverWidth,
                                        NSHeight(self.bounds));
    const NSRect screenRect = [parentWindow convertRectToScreen:[self convertRect:localRect toView:nil]];
    [panel setFrame:screenRect display:YES];
    if (panel.parentWindow != parentWindow) {
        [self detachWorkspaceCreateWindow];
        [parentWindow addChildWindow:panel ordered:NSWindowAbove];
    }
    [panel orderFront:nil];
}

- (void)detachWorkspaceCreateWindow {
    if (_workspaceCreateWindow.parentWindow) {
        [_workspaceCreateWindow.parentWindow removeChildWindow:_workspaceCreateWindow];
    }
    [_workspaceCreateWindow orderOut:nil];
}

- (void)createBriefViewDidRequestClose:(iTermCreateBriefView *)view {
    [self hideWorkspaceCreate];
}

- (NSString *)createBriefView:(iTermCreateBriefView *)view commandForAgent:(NSString *)agent {
    return [self.delegate rootTerminalView:self commandForBriefAgent:agent];
}

- (void)createBriefView:(iTermCreateBriefView *)view
       didSubmitCommand:(NSString *)command
            inDirectory:(NSString *)directory
                  agent:(NSString *)agent {
    [self hideWorkspaceCreate];
    [self.delegate rootTerminalView:self didSubmitBriefCommand:command inDirectory:directory agent:agent];
}

#pragma mark - Settings

// Settings (plan 2026-12-15, Phase 3) is a place, not a menu: the sidebar
// becomes its index and the page takes the expanded sidecar's place right of
// the rail, in a child window of its own as the Library and the brief do, by
// the same compositing rule. The three never show at once. Back to work, Esc,
// ⌘, again or choosing a tab closes it, and focus returns where it was. Which
// page shows is decided here and told to both the index and the page.

- (BOOL)workspaceSettingsVisible {
    return _workspaceSettingsVisible;
}

- (void)toggleWorkspaceSettingsAtPage:(NSString *)page {
    if (_workspaceSettingsVisible && (!page.length || [page isEqualToString:_workspaceSettingsPage])) {
        [self hideWorkspaceSettings];
    } else {
        [self showWorkspaceSettingsAtPage:page];
    }
}

- (void)showWorkspaceSettingsAtPage:(NSString *)page {
    if (!self.window) {
        return;
    }
    [self workspaceSettingsWindow];
    iTermWorkspaceSettingsController *controller = _workspaceSettingsView.controller;
    NSString *next = @"appearance";
    if (page.length && [controller hasPage:page]) {
        next = page;
    } else if (_workspaceSettingsPage.length && [controller hasPage:_workspaceSettingsPage]) {
        next = _workspaceSettingsPage;
    }
    if (_workspaceSettingsVisible) {
        [self showWorkspaceSettingsPage:next];
        return;
    }
    [self hideWorkspaceLibrary];
    [self hideWorkspaceCreate];
    // The index is the sidebar: from the icon strip, the labeled rail comes back.
    [self railIconStripExpandLabeledRail];
    _workspaceSettingsVisible = YES;
    _workspaceSettingsPreviousFirstResponder = self.window.firstResponder;
    [self updateWorkspaceSettingsAppearance];
    [self showWorkspaceSettingsPage:next];
    [self layoutWorkspaceSidecar];
    [_workspaceSettingsWindow makeKeyWindow];
    [_workspaceSettingsView focusPage];
}

- (void)showWorkspaceSettingsPage:(NSString *)page {
    _workspaceSettingsPage = [page copy];
    [_workspaceSettingsView showPage:page];
    [self updateWorkspaceSettingsIndex];
    [self.workspaceRailIconStrip reload];
}

// The sidebar's index: the pages, and the one shown. Nil while closed.
- (void)updateWorkspaceSettingsIndex {
    if (!_workspaceSettingsVisible || !_workspaceSettingsView) {
        self.workspaceRailView.sidebarSettings = nil;
        return;
    }
    self.workspaceRailView.sidebarSettings = @{ @"open": @YES,
                                                @"page": _workspaceSettingsPage ?: @"",
                                                @"pages": [_workspaceSettingsView.controller indexPages] };
}

- (void)hideWorkspaceSettings {
    if (!_workspaceSettingsVisible) {
        return;
    }
    _workspaceSettingsVisible = NO;
    [self updateWorkspaceSettingsIndex];
    [self layoutWorkspaceSidecar];
    [self.workspaceRailIconStrip reload];
    NSResponder *previous = _workspaceSettingsPreviousFirstResponder;
    _workspaceSettingsPreviousFirstResponder = nil;
    if (self.window.isVisible) {
        [self.window makeKeyWindow];
        if ([previous isKindOfClass:NSView.class] && ((NSView *)previous).window == self.window) {
            [self.window makeFirstResponder:previous];
        }
    }
}

- (NSWindow *)workspaceSettingsWindow {
    if (_workspaceSettingsWindow) {
        return _workspaceSettingsWindow;
    }
    iTermWorkspaceSettingsController *controller = [[iTermWorkspaceSettingsController alloc] init];
    // The rail has always kept the Plugins & MCP inventory; Settings shows it.
    controller.pluginSource = (id<iTermWorkspaceSettingsPluginSource>)self.workspaceRailView;
    _workspaceSettingsView = [[iTermWorkspaceSettingsView alloc] initWithFrame:NSMakeRect(0, 0, 640, 480)
                                                                     controller:controller];
    _workspaceSettingsView.delegate = self;
    __weak __typeof(self) weakSelf = self;
    // A change, here or elsewhere: the index may have changed (a project
    // renamed, added or removed), and App zoom reaches the page.
    _workspaceSettingsView.onRefresh = ^{
        [weakSelf updateWorkspaceSettingsIndex];
        [weakSelf updateWorkspaceSettingsAppearance];
    };
    self.workspaceRailView.settingsDelegate = self;
    // The sidecar's panel class: borderless, and menu shortcuts still reach
    // the terminal window while Settings is key.
    NSPanel *panel = [[iTermWorkspaceSidecarPanel alloc] initWithContentRect:NSMakeRect(0, 0, 640, 480)
                                                                   styleMask:NSWindowStyleMaskBorderless
                                                                     backing:NSBackingStoreBuffered
                                                                       defer:YES];
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.floatingPanel = NO;
    panel.becomesKeyOnlyIfNeeded = YES;
    panel.hasShadow = NO;
    panel.contentView = _workspaceSettingsView;
    _workspaceSettingsView.frame = ((NSView *)panel.contentView).bounds;
    _workspaceSettingsView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _workspaceSettingsWindow = panel;
    return panel;
}

// The Library's ground and theme, so the page reads as the same surface.
- (void)updateWorkspaceSettingsAppearance {
    if (!_workspaceSettingsWindow) {
        return;
    }
    _workspaceSettingsWindow.opaque = (iTermWorkspaceTransparencyPercentForWindow(self.window) <= 0.0);
    _workspaceSettingsWindow.backgroundColor = iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, iTermWorkspaceChromeBaseAlphaForView(self)));
    NSString *chromeTheme = iTermWorkspaceChromeCurrentTheme();
    NSString *theme = iTermWorkspacePageThemeToken(chromeTheme, iTermWorkspaceChromeUsesLightThemeForView(self));
    [_workspaceSettingsView setPageTheme:theme
                                    zoom:iTermWorkspaceChromeScale()
                               hairlines:iTermWorkspaceChromeShowsHairlines()
                              laneHeight:[self workspaceMainHeaderHeight]];
}

- (void)layoutWorkspaceSettings {
    NSWindow *parentWindow = self.window;
    if (!_workspaceSettingsVisible || !parentWindow) {
        [self detachWorkspaceSettingsWindow];
        return;
    }
    NSWindow *panel = [self workspaceSettingsWindow];
    // The Library's frame: right of the rail, full height, with the same
    // one-pixel seam cover.
    const CGFloat seamCoverWidth = 1.0 / MAX(1, parentWindow.backingScaleFactor);
    const NSRect localRect = NSMakeRect([self workspaceRailWidth],
                                        0,
                                        [self workspaceSidecarExpandedWidth] + seamCoverWidth,
                                        NSHeight(self.bounds));
    const NSRect screenRect = [parentWindow convertRectToScreen:[self convertRect:localRect toView:nil]];
    [panel setFrame:screenRect display:YES];
    if (panel.parentWindow != parentWindow) {
        [self detachWorkspaceSettingsWindow];
        [parentWindow addChildWindow:panel ordered:NSWindowAbove];
    }
    [panel orderFront:nil];
}

- (void)detachWorkspaceSettingsWindow {
    if (_workspaceSettingsWindow.parentWindow) {
        [_workspaceSettingsWindow.parentWindow removeChildWindow:_workspaceSettingsWindow];
    }
    [_workspaceSettingsWindow orderOut:nil];
}

#pragma mark iTermWorkspaceSettingsViewDelegate

- (void)settingsViewDidRequestClose:(iTermWorkspaceSettingsView *)view {
    [self hideWorkspaceSettings];
}

- (void)settingsView:(iTermWorkspaceSettingsView *)view didRequestPage:(NSString *)page {
    if (_workspaceSettingsVisible && [view.controller hasPage:page]) {
        [self showWorkspaceSettingsPage:page];
    }
}

// ⌘F on the page: the search is in the index, in this window.
- (void)settingsViewDidRequestSearch:(iTermWorkspaceSettingsView *)view {
    (void)view;
    [self.window makeKeyWindow];
    [self.workspaceRailView focusSidebarSettingsSearch];
}

#pragma mark iTermWorkspaceRailSettingsDelegate

- (void)workspaceRailViewDidRequestSettingsClose:(iTermWorkspaceRailView *)railView {
    [self hideWorkspaceSettings];
}

- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didRequestSettingsPage:(NSString *)page {
    if (_workspaceSettingsVisible && [_workspaceSettingsView.controller hasPage:page]) {
        [self showWorkspaceSettingsPage:page];
    }
}

- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didSearchSettings:(NSString *)query {
    if (_workspaceSettingsVisible) {
        [_workspaceSettingsView setQuery:query ?: @""];
    }
}

// An expanded sidecar replaces everything right of the rail; it does not cover
// it. With Transparency its panel is see-through, so what it replaces must not
// draw at all, or the terminal's text and the Files panel show through it.
// Alpha, not hidden: hiding the terminal would move keyboard focus and relayout.
- (void)setWorkspaceColumnReplacedByExpandedSidecar:(BOOL)replaced {
    const CGFloat alpha = replaced ? 0 : 1;
    NSView *replacedViews[] = { self.tabView, self.workspaceFilesTreeView, _workspaceLeftChromeEdgeView, _workspaceTerminalWellView, _workspaceTerminalMarginView };
    for (size_t i = 0; i < sizeof(replacedViews) / sizeof(*replacedViews); i++) {
        if (replacedViews[i].alphaValue != alpha) {
            replacedViews[i].alphaValue = alpha;
        }
    }
}

- (void)layoutWorkspaceSidecar {
    const CGFloat sidecarWidth = [self workspaceSidecarWidth];
    NSWindow *parentWindow = self.window;
    // The Library, or Create, takes the expanded sidecar's place; the sidecar
    // steps out untouched while one shows and returns as it was.
    const BOOL libraryShowing = (_workspaceLibraryVisible || _workspaceCreateVisible || _workspaceSettingsVisible) && parentWindow != nil;
    [self setWorkspaceColumnReplacedByExpandedSidecar:((self.workspaceSidecarExpanded &&
                                                        sidecarWidth > 0 &&
                                                        !_workspaceDesignLabBackFaceActive &&
                                                        parentWindow != nil) ||
                                                       libraryShowing)];
    if (libraryShowing || _workspaceDesignLabBackFaceActive || sidecarWidth <= 0 || !parentWindow) {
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
        // Expanded is an immersive take-over: cover the tab strip instead of
        // reserving it, so the terminal's tab row never peeks above the panel.
        const BOOL topTabChromePresent = (!self.workspaceSidecarExpanded &&
                                          ![self shouldUseOverlayTitlebar] &&
                                          tabPosition == PSMTab_TopTab &&
                                          tabBarHeight > 0 &&
                                          [self tabBarShouldBeVisibleWithAdditionalTabs:0]);
        const CGFloat topChromeHeight = topTabChromePresent ? tabBarHeight : 0;
        const NSRect localRect = NSMakeRect(sidecarX,
                                            0,
                                            sidecarWidth + seamCoverWidth,
                                            MAX(0, NSHeight(self.bounds) - topChromeHeight));
        const NSRect windowRect = [self convertRect:localRect toView:nil];
        const NSRect screenRect = [parentWindow convertRectToScreen:windowRect];
        NSWindow *panel = [self workspaceSidecarWindow];
        const BOOL liveDrag = _workspaceSidecarResizing;
        [panel setFrame:screenRect display:!liveDrag];
        if (panel.contentView != self.workspaceSidecarView) {
            self.workspaceSidecarView.frame = ((NSView *)panel.contentView).bounds;
        }
        // The panel's top is the window's only when no tab strip sits above
        // it; only then can its mode row share the header's lane.
        [self.workspaceSidecarView setWorkspaceTitleLaneHeight:(topChromeHeight > 0 ? 0 : [self workspaceMainHeaderHeight])
                                              terminalTopInset:[self workspaceTerminalTopInset]
                                                    wellActive:[self workspaceTerminalWellIsActive]];
        [self.workspaceSidecarView setNeedsLayout:YES];
        [self.workspaceSidecarView layoutSubtreeIfNeeded];
        if (liveDrag) {
            [self.workspaceSidecarView displayIfNeeded];
        }
        if (panel.parentWindow != parentWindow) {
            [self detachWorkspaceSidecarWindow];
            [parentWindow addChildWindow:panel ordered:NSWindowAbove];
        }
        [panel orderFront:nil];
    }
    [self layoutWorkspaceLibrary];
    [self layoutWorkspaceCreate];
    [self layoutWorkspaceSettings];

    // The tab-bar height getter never returns 0, so gate the chrome offset on
    // actual visibility — with the top tab cards retired, an unguarded offset
    // would drop this button by a phantom card height.
    const BOOL tabBarVisible = [self tabBarShouldBeVisibleWithAdditionalTabs:0];
    const CGFloat tabBarHeight = tabBarVisible ? [self.delegate rootTerminalViewHeightOfTabBar:self] : 0;
    const PSMTabPosition tabPosition = [iTermPreferences intForKey:kPreferenceKeyTabPosition];
    const CGFloat buttonWidth = 28;
    const CGFloat buttonHeight = 24;
    [self layoutWorkspaceMainHeader];
    if ([self workspaceMainHeaderVisible]) {
        // The toggle sits in the header's trailing end instead of floating
        // over the terminal's top-right corner. While the sidecar is open it
        // has its own hide button, in the window's top-right corner where this
        // toggle was before it opened, like the sidebar's toggle opposite:
        // this one steps aside so there is one toggle, not two side by side.
        self.workspaceSidecarToggleButton.hidden = (_workspaceDesignLabBackFaceActive ||
                                                    [self workspaceSidecarShowsItsOwnHideButton]);
        self.workspaceSidecarToggleButton.frame = NSMakeRect(0, 0, buttonWidth, buttonHeight);
        [self updateWorkspaceSidecarToggleButtonIcon];
        _workspaceMainHeaderView.trailingAccessoryView = self.workspaceSidecarToggleButton;
        [_workspaceMainHeaderView refresh];
        return;
    }
    if (self.workspaceSidecarToggleButton.superview == _workspaceMainHeaderView) {
        _workspaceMainHeaderView.trailingAccessoryView = nil;
    }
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

// The sidecar hides its own hide button while it previews a file; then the
// header's toggle is the way to close it.
- (BOOL)workspaceSidecarShowsItsOwnHideButton {
    return (self.shouldShowWorkspaceSidecar &&
            self.workspaceSidecarView != nil &&
            ![self.workspaceSidecarView filePreviewActive]);
}

- (void)workspaceSidecarToggleButtonDidClick:(id)sender {
    [self.delegate rootTerminalViewDidRequestToggleWorkspaceSidecar:self];
}

- (void)workspaceSidecarWorkspaceNameDidChangeTo:(NSString *)workspaceName {
    self.workspaceSidecarView.workspaceName = workspaceName;
}

- (void)workspaceSidecarDirectoryDidChangeTo:(NSString *)directory fileItems:(NSArray<NSDictionary *> *)fileItems {
    // Context no longer renders a file list; only the header needs the directory.
    // `fileItems` is retained in the signature for the Files-rail call paths that
    // still pass a tree through here, but Context ignores it.
    self.workspaceSidecarView.directory = directory;
}

- (void)workspaceSidecarDidChangeActiveArtifactPath:(NSString *)path
                                           contents:(NSString *)contents
                                               type:(NSString *)type
                                             status:(NSString *)status
                                              title:(NSString *)title {
    [self.workspaceSidecarView setActiveArtifactPath:path contents:contents type:type status:status title:title];
}

- (void)workspaceSidecarDidChangeArtifacts:(NSArray<iTermWorkspaceArtifact *> *)artifacts {
    self.workspaceSidecarView.artifacts = artifacts;
}

- (void)workspaceSidecarDidChangeContextSnapshot:(iTermContextSnapshot *)snapshot {
    [self.workspaceSidecarView setContextSnapshot:snapshot];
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
    _workspaceSidecarResizing = YES;
    [self layoutWorkspaceSidecar];
    [self applyLiveWorkspaceChromeReservation];
}

- (void)workspaceSidecarViewDidFinishResize:(iTermWorkspaceSidecarView *)sidecarView {
    _workspaceSidecarResizing = NO;
    [self endLiveWorkspaceChromeReservation];
    [self layoutSubviews];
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

- (void)workspaceSidecarViewDidChangeFilePreview:(iTermWorkspaceSidecarView *)sidecarView {
    [self layoutWorkspaceSidecar];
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

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestAdmitArtifactWithIdentifier:(NSString *)identifier
                       digest:(NSString *)digest {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestAdmitArtifactWithIdentifier:digest:)]) {
        [self.delegate rootTerminalView:self didRequestAdmitArtifactWithIdentifier:identifier digest:digest];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestRevokeArtifactWithIdentifier:(NSString *)identifier {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestRevokeArtifactWithIdentifier:)]) {
        [self.delegate rootTerminalView:self didRequestRevokeArtifactWithIdentifier:identifier];
    }
}

- (void)workspaceSidecarViewDidRequestImportWorkRecord:(iTermWorkspaceSidecarView *)sidecarView {
    if ([self.delegate respondsToSelector:@selector(rootTerminalViewDidRequestImportWorkRecord:)]) {
        [self.delegate rootTerminalViewDidRequestImportWorkRecord:self];
    }
}

- (void)workspaceSidecarViewDidRequestResetWorkRecord:(iTermWorkspaceSidecarView *)sidecarView {
    if ([self.delegate respondsToSelector:@selector(rootTerminalViewDidRequestResetWorkRecord:)]) {
        [self.delegate rootTerminalViewDidRequestResetWorkRecord:self];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestRunWorkspaceScript:(NSString *)kind {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestRunWorkspaceScript:)]) {
        [self.delegate rootTerminalView:self didRequestRunWorkspaceScript:kind];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestPromptCompanion:(NSString *)kind {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestPromptCompanion:)]) {
        [self.delegate rootTerminalView:self didRequestPromptCompanion:kind];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
didRequestSaveWorkspaceScript:(NSString *)kind
                    body:(NSString *)body {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestSaveWorkspaceScript:body:)]) {
        [self.delegate rootTerminalView:self didRequestSaveWorkspaceScript:kind body:body];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
           didSelectWorkID:(NSString *)workID {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didSelectWorkID:)]) {
        [self.delegate rootTerminalView:self didSelectWorkID:workID];
    }
}

- (void)workspaceSidecarView:(iTermWorkspaceSidecarView *)sidecarView
    didRequestInspectLocator:(NSString *)locator {
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestInspectWorkLocator:)]) {
        [self.delegate rootTerminalView:self didRequestInspectWorkLocator:locator];
    }
}

- (void)setShouldShowWorkspaceRail:(BOOL)shouldShowWorkspaceRail {
    if (shouldShowWorkspaceRail == _shouldShowWorkspaceRail) {
        return;
    }
    _shouldShowWorkspaceRail = shouldShowWorkspaceRail;
}

- (void)setShouldShowWorkspaceFilesTree:(BOOL)shouldShowWorkspaceFilesTree {
    if (shouldShowWorkspaceFilesTree == _shouldShowWorkspaceFilesTree) {
        return;
    }
    _shouldShowWorkspaceFilesTree = shouldShowWorkspaceFilesTree;
    if (shouldShowWorkspaceFilesTree) {
        NSString *root = nil;
        if ([self.delegate respondsToSelector:@selector(rootTerminalViewFilesTreeRootPath:)]) {
            root = [self.delegate rootTerminalViewFilesTreeRootPath:self];
        }
        [self.workspaceFilesTreeView setRootPath:root];
        [self.window makeFirstResponder:self.workspaceFilesTreeView];
    }
    [self setNeedsLayout:YES];
}

- (void)openHTMLFileInBrowserAtPath:(NSString *)path {
    if (!path.length || !self.workspaceSidecarView) {
        return;
    }
    if (!self.shouldShowWorkspaceSidecar) {
        self.shouldShowWorkspaceSidecar = YES;
    }
    [self.workspaceSidecarView openHTMLFileInBrowserAtPath:path];
    [self layoutWorkspaceSidecar];
}

- (void)openWorkspaceFileViewerAtPath:(NSString *)path {
    if (!path.length) {
        return;
    }
    if (!self.shouldShowWorkspaceSidecar) {
        _workspaceSidecarOpenedForFilePreview = YES;
        [self.delegate rootTerminalViewDidRequestToggleWorkspaceSidecar:self];
    }
    [self.workspaceSidecarView showFilePreviewAtPath:path];
    [self layoutWorkspaceSidecar];
}

- (void)closeWorkspaceFileViewer {
    [self.workspaceSidecarView hideFilePreview];
    if (_workspaceSidecarOpenedForFilePreview) {
        _workspaceSidecarOpenedForFilePreview = NO;
        if (self.shouldShowWorkspaceSidecar) {
            [self.delegate rootTerminalViewDidRequestToggleWorkspaceSidecar:self];
        }
    }
    [self layoutWorkspaceSidecar];
}

#pragma mark - Files tree

- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didSelectNode:(iTermWorkspaceFilesNode *)node {
    (void)view;
    (void)node;
}

// Markdown opens as a Document tab in the main view; every other file keeps
// the sidecar's viewer (plan 2026-12-15-chat-mode, Phase 1).
- (BOOL)openDocumentTabIfMarkdownAtPath:(NSString *)path {
    if (![iTermSumiPages isMarkdownPath:path] ||
        ![self.delegate respondsToSelector:@selector(rootTerminalView:didRequestOpenDocumentAtPath:)]) {
        return NO;
    }
    [self.delegate rootTerminalView:self didRequestOpenDocumentAtPath:path];
    return YES;
}

- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didOpenNode:(iTermWorkspaceFilesNode *)node {
    (void)view;
    if (node.directory) {
        return;
    }
    if (![self openDocumentTabIfMarkdownAtPath:node.path]) {
        [self openWorkspaceFileViewerAtPath:node.path];
    }
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestOpenFilesPath:isDirectory:)]) {
        [self.delegate rootTerminalView:self didRequestOpenFilesPath:node.path isDirectory:NO];
    }
}

- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didRequestViewNode:(iTermWorkspaceFilesNode *)node {
    (void)view;
    if (!node.directory && ![self openDocumentTabIfMarkdownAtPath:node.path]) {
        [self openWorkspaceFileViewerAtPath:node.path];
    }
}

- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didRequestAttachNode:(iTermWorkspaceFilesNode *)node {
    (void)view;
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestAttachFilesPath:)]) {
        [self.delegate rootTerminalView:self didRequestAttachFilesPath:node.path];
    }
}

- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view
 didRequestOpenNode:(iTermWorkspaceFilesNode *)node
           inTarget:(NSString *)target {
    (void)view;
    if ([target isEqualToString:@"sidecar"] || [target isEqualToString:@"browser"]) {
        [self openHTMLFileInBrowserAtPath:node.path];
        return;
    }
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestOpenFilesPath:inTarget:)]) {
        [self.delegate rootTerminalView:self didRequestOpenFilesPath:node.path inTarget:target];
    }
}

- (void)filesTreeViewDidRequestCloseViewer:(iTermWorkspaceFilesTreeView *)view {
    (void)view;
    [self closeWorkspaceFileViewer];
}

- (void)fileViewerViewDidRequestClose:(iTermWorkspaceFileViewerView *)view {
    (void)view;
    [self closeWorkspaceFileViewer];
}

- (void)fileViewerViewDidRequestToggleFullscreen:(iTermWorkspaceFileViewerView *)view {
    (void)view;
    [self workspaceSidecarViewDidRequestToggleExpanded:self.workspaceSidecarView];
}

- (void)fileViewerView:(iTermWorkspaceFileViewerView *)view didRequestSavePath:(NSString *)path contents:(NSString *)contents {
    (void)view;
    if ([self.delegate respondsToSelector:@selector(rootTerminalView:didRequestSaveFilesPath:contents:)]) {
        [self.delegate rootTerminalView:self didRequestSaveFilesPath:path contents:contents];
    }
}

- (void)fileViewerView:(iTermWorkspaceFileViewerView *)view didRequestOpenInSidecar:(NSString *)path {
    (void)view;
    [self openHTMLFileInBrowserAtPath:path];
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
        _workspaceSidecarOpenedForFilePreview = NO;
        [self.workspaceSidecarView hideFilePreview];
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
    [self.tabView setFrame:[self frameByApplyingWorkspaceChromeToTerminalFrame:outputs.tabViewFrame]];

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
    [self.tabView setFrame:[self frameByApplyingWorkspaceChromeToTerminalFrame:outputs.tabViewFrame]];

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
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToTerminalFrame:outputs.tabViewFrame];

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
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToTerminalFrame:outputs.tabViewFrame];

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
    self.tabView.frame = [self frameByApplyingWorkspaceChromeToTerminalFrame:outputs.tabViewFrame];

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
    // With the header showing, the strip is exactly the header band, so the
    // window buttons share its center line with the toggles and Open in.
    const CGFloat height = ([self workspaceMainHeaderVisible]
                            ? kWorkspaceMainHeaderHeight
                            : [_delegate rootTerminalViewHeightOfTabBar:self]);
    return NSMakeRect(0,
                      self.frame.size.height - height,
                      self.frame.size.width,
                      height);
}

- (NSRect)frameForTitlebarOverlayWindowTitleLabel {
    const NSEdgeInsets insets = [self titlebarOverlayContentInsets];
    NSRect fill = _titlebarOverlayView.bounds;
    fill.origin.x += insets.left;
    fill.size.width -= insets.left + insets.right;
    CGFloat leading = 8;
    if (_standardWindowButtonsView) {
        leading = MAX(leading, NSMaxX(_standardWindowButtonsView.frame) - fill.origin.x + 8);
    }
    const CGFloat titleX = fill.origin.x + leading;
    const CGFloat titleW = MAX(40, NSWidth(fill) - leading - 8);
    const CGFloat titleH = 16;
    return [self retinaRoundRect:NSMakeRect(titleX,
                                            floor((NSHeight(fill) - titleH) / 2.0),
                                            titleW,
                                            titleH)];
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
    // Over the header band the buttons cover no terminal content, so they
    // stay up at rest, at the window's leading corner (as in Conductor).
    _titlebarOverlayView.alwaysRevealed = ([self workspaceMainHeaderVisible] &&
                                           ![self.delegate anyFullScreen]);
    [_titlebarOverlayView updateBackgroundColor];

    // The legacy hotbox plays no role in overlay mode.
    _stoplightHotbox.hidden = YES;

    const NSEdgeInsets overlayInsets = [self titlebarOverlayContentInsets];
    NSRect overlayFill = _titlebarOverlayView.bounds;
    overlayFill.origin.x += overlayInsets.left;
    overlayFill.size.width -= overlayInsets.left + overlayInsets.right;

    if (_standardWindowButtonsView) {
        if (_standardWindowButtonsView.superview != _titlebarOverlayView) {
            [_titlebarOverlayView addSubview:_standardWindowButtonsView];
        }
        _standardWindowButtonsView.alphaValue = 1;
        NSRect buttons = _standardWindowButtonsView.frame;
        buttons.origin.x = overlayFill.origin.x + 8;
        buttons.origin.y = floor((NSHeight(overlayFill) - NSHeight(buttons)) / 2.0);
        const NSRect circles = [self standardWindowButtonsUnion];
        if (_titlebarOverlayView.alwaysRevealed && !NSIsEmptyRect(circles)) {
            // Center the buttons themselves, not their padded container, on
            // the header's line so they sit level with the toggles.
            buttons.origin.y = [self retinaRound:NSHeight(overlayFill) / 2.0 - NSMidY(circles)];
        }
        _standardWindowButtonsView.frame = buttons;
    }

    if (_windowNumberLabel.superview != _titlebarOverlayView) {
        [_titlebarOverlayView addSubview:_windowNumberLabel];
    }
    _windowNumberLabel.hidden = YES;

    if (_windowTitleLabel.superview != _titlebarOverlayView) {
        [_titlebarOverlayView addSubview:_windowTitleLabel];
    }
    // The overlay is now only the stoplight corner (titlebarOverlayCornerWidth);
    // pane title bars and the sidebar already name each session.
    _windowTitleLabel.hidden = YES;
    _windowTitleLabel.alignment = NSTextAlignmentCenter;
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
        _compactProxyIconView.hidden = YES;
    }
    // The sidebar toggle is placed from the buttons just laid out.
    [self layoutWorkspaceRailRevealButton];
}

// The window buttons' own extent inside their container (which pads them).
- (NSRect)standardWindowButtonsUnion {
    NSRect result = NSZeroRect;
    for (NSView *view in _standardWindowButtonsView.subviews) {
        if ([view isKindOfClass:[NSButton class]] && !view.isHidden) {
            result = NSIsEmptyRect(result) ? view.frame : NSUnionRect(result, view.frame);
        }
    }
    return result;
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
        [_titlebarOverlayView concealImmediately];  // also clears alwaysRevealed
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
    if (_workspaceRailIconStrip.superview == self) {
        [self addSubview:_workspaceRailIconStrip positioned:NSWindowAbove relativeTo:nil];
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
    NSRect statusBarFrame = [self frameByApplyingWorkspaceChromeToStatusBarFrame:outputs.statusBarFrame];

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
    if ([self workspaceMainHeaderVisible]) {
        // The corner sits on the sidebar's band or the header, which already
        // paint this chrome. Painting it again stacks a translucent light
        // chrome (0.98) into a visibly lighter patch, so paint nothing.
        return NSColor.clearColor;
    }
    return iTermWorkspaceMainViewBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, 1));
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

- (NSEdgeInsets)titlebarOverlayContentInsets {
    // With the header showing, the window buttons belong at the window's own
    // leading corner, over the sidebar's band, with the sidebar toggle beside
    // them. Without it they keep to the terminal column.
    const CGFloat leading = ([self workspaceMainHeaderVisible]
                             ? 0
                             : [self workspaceRailWidth] + [self workspaceFilesTreeWidth]);
    return NSEdgeInsetsMake(0, leading, 0, [self workspaceSidecarLayoutReservedWidth]);
}

// The stoplights sit 8pt in from the strip's leading edge (layoutTitlebarOverlay).
// The overlay wakes only over them plus a small margin; pane title bars along
// the rest of the strip keep their own close and menu buttons reachable.
- (CGFloat)titlebarOverlayCornerWidth {
    const NSRect circles = [self standardWindowButtonsUnion];
    if (_titlebarOverlayView.alwaysRevealed && !NSIsEmptyRect(circles)) {
        // Just past the zoom button, so the sidebar toggle can sit beside the
        // buttons at about one button's spacing.
        const CGFloat leading = [self titlebarOverlayContentInsets].left;
        return ceil(NSMinX(_standardWindowButtonsView.frame) + NSMaxX(circles) - leading) + 2;
    }
    return 8 + [self widthForStandardButtonsView] + 10;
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
