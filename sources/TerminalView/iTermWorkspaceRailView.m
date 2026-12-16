//
//  iTermWorkspaceRailView.m
//  iTerm2
//
//  Left Files rail: project explorer + new-branch menu. Hara-grounded surface.
//

#import "iTermWorkspaceRailView.h"
#import "iTermWeakScriptMessageHandler.h"

#import "NSAppearance+iTerm.h"
#import "iTermWorkspaceChromeMetrics.h"
#import "iTermWorkspacePairedTheme.h"
#import "iTermWorkspaceSettingsAccess.h"
#import "DebugLogging.h"
#import "iTerm2SharedARC-Swift.h"
#import "iTermApplication.h"
#import "iTermApplicationDelegate.h"
#import "iTermPreferences.h"
#import "iTermScriptsMenuController.h"
#import "iTermWorkspace.h"
#import "PreferencePanel.h"

#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#import <WebKit/WebKit.h>
#import "iTermUserDefaults.h"

NSString * const iTermWorkspaceRailChooseFolderPath = @"__aurelian_choose_folder__";

static const CGFloat iTermWorkspaceRailPreferredWidth = 240;
static const CGFloat iTermWorkspaceRailHeaderHeight = 36;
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
static NSString *const iTermWorkspaceTerminalFontPreferenceKey = @"NoSyncWorkspaceTerminalFont";
static NSString *const iTermWorkspaceTerminalFontMenlo = @"Menlo";
static NSString *const iTermWorkspaceTerminalFontSFMono = @"SF Mono";
static NSString *const iTermWorkspaceTerminalFontAndaleMono = @"Andale Mono";
static NSString *const iTermWorkspaceTerminalFontMonaco = @"Monaco";
static NSString *const iTermWorkspaceTerminalFontCourierNew = @"Courier New";
static NSString *const iTermWorkspaceTerminalFontFiraCode = @"Fira Code";
static NSString *const iTermWorkspaceChromeThemeDidChangeNotification = @"iTermWorkspaceChromeThemeDidChangeNotification";
static NSString *const iTermWorkspaceCursorStylePreferenceKey = @"NoSyncWorkspaceCursorStyle";
static NSString *const iTermWorkspaceCursorStyleBar = @"bar";
static NSString *const iTermWorkspaceCursorStyleBlock = @"block";
static NSString *const iTermWorkspaceCursorStyleUnderline = @"underline";
static NSString *const iTermWorkspaceCursorStyleDidChangeNotification = @"iTermWorkspaceCursorStyleDidChangeNotification";
static NSString *const iTermWorkspaceScrollLinesPreferenceKey = @"NoSyncWorkspaceScrollLines";

static NSString *const kFileItemNameKey = @"name";
static NSString *const kFileItemPathKey = @"path";
static NSString *const kFileItemIsDirectoryKey = @"isDirectory";
static NSString *const kFileItemExpandedKey = @"expanded";
static NSString *const kFileItemInertKey = @"inert";
static NSString *const kFileItemRootKey = @"root";
static NSString *const kFileItemSectionHeaderKey = @"sectionHeader";
static NSString *const kFileItemGitStatusKey = @"gitStatus";
static NSString *const kFileItemDepthKey = @"depth";
static NSString *const kFileItemContextSourceKindKey = @"contextSourceKind";
static NSString *const kFileItemSectionKey = @"sectionKey";

static NSString *const kFilesRailSectionOpenEditors = @"openEditors";
static NSString *const kFilesRailSectionChanges = @"changes";
static NSString *const kFilesRailSectionProject = @"project";

static NSString *const kFilesRailOpenEditorsExpandedKey = @"NoSyncFilesRailOpenEditorsExpanded";
static NSString *const kFilesRailChangesExpandedKey = @"NoSyncFilesRailChangesExpanded";
static NSString *const kFilesRailProjectExpandedKey = @"NoSyncFilesRailProjectExpanded";
static NSString *const kAurelianRailFacetKey = @"NoSyncAurelianRailFacet";
static NSString *const kFirecrawlKeychainService = @"dev.twin-sparrow.mcp.firecrawl";
static NSString *const kFirecrawlKeychainAccount = @"default";

static NSDictionary *iTermFirecrawlKeychainQuery(void) {
    return @{
        (id)kSecClass: (id)kSecClassGenericPassword,
        (id)kSecAttrService: kFirecrawlKeychainService,
        (id)kSecAttrAccount: kFirecrawlKeychainAccount,
        (id)kSecAttrSynchronizable: @NO,
    };
}

static OSStatus iTermFirecrawlKeychainStatus(void) {
    NSMutableDictionary *query = [iTermFirecrawlKeychainQuery() mutableCopy];
    query[(id)kSecReturnAttributes] = @YES;
    query[(id)kSecMatchLimit] = (id)kSecMatchLimitOne;
    CFTypeRef result = NULL;
    const OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (result) CFRelease(result);
    return status;
}

static OSStatus iTermFirecrawlKeychainSave(NSData *rawKey) {
    NSMutableDictionary *item = [iTermFirecrawlKeychainQuery() mutableCopy];
    item[(id)kSecValueData] = rawKey;
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
    if (status == errSecDuplicateItem) {
        status = SecItemUpdate((__bridge CFDictionaryRef)iTermFirecrawlKeychainQuery(),
                               (__bridge CFDictionaryRef)@{ (id)kSecValueData: rawKey });
    }
    return status;
}

// Read-only config inventory. Never bridge the raw MCP object (URLs, headers,
// tokens, and environment references all stay on the native side).
static void iTermMcpMergeConfigAtPath(NSString *path,
                                      NSString *scope,
                                      NSMutableDictionary<NSString *, NSDictionary *> *entries,
                                      NSMutableArray<NSString *> *order,
                                      NSMutableArray<NSString *> *issues) {
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) return;
    NSString *label = [scope isEqualToString:@"user"] ? @"User" : @"Directory";
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    if (!attributes || [attributes fileSize] > 1024 * 1024) {
        [issues addObject:[NSString stringWithFormat:@"%@ MCP configuration could not be read.", label]];
        return;
    }
    NSData *data = [NSData dataWithContentsOfFile:path options:0 error:nil];
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    NSDictionary *servers = [json isKindOfClass:NSDictionary.class] &&
        [json[@"mcpServers"] isKindOfClass:NSDictionary.class] ? json[@"mcpServers"] : nil;
    if (!servers) {
        [issues addObject:[NSString stringWithFormat:@"%@ MCP configuration is unreadable or invalid.", label]];
        return;
    }
    if (servers.count > 256) {
        [issues addObject:[NSString stringWithFormat:@"%@ MCP configuration has too many entries to display.", label]];
        return;
    }
    for (NSString *name in [[servers allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        if (!entries[name]) [order addObject:name];
        id value = servers[name];
        NSString *state = ![value isKindOfClass:NSDictionary.class] ? @"invalid"
            : [value[@"disabled"] isEqual:@YES] ? @"disabled" : @"listed";
        entries[name] = @{ @"id": name, @"title": name, @"scope": scope, @"state": state };
    }
}

static NSString *iTermSidebarCurrentFacet(void) {
    NSString *facet = [[iTermUserDefaults userDefaults] stringForKey:kAurelianRailFacetKey];
    // Workspace and Operator are the facets; a saved "create" or "engine"
    // (both retired: Create opens the brief) falls back to Workspace.
    if ([facet isEqualToString:@"operator"] ||
        [facet isEqualToString:@"workspace"]) {
        return facet;
    }
    return @"workspace";
}

static void iTermFilesRailSetSectionExpanded(NSString *defaultsKey, BOOL expanded) {
    [[iTermUserDefaults userDefaults] setBool:expanded forKey:defaultsKey];
}

static NSString *iTermFilesRailDefaultsKeyForSection(NSString *sectionKey) {
    if ([sectionKey isEqualToString:kFilesRailSectionOpenEditors]) {
        return kFilesRailOpenEditorsExpandedKey;
    }
    if ([sectionKey isEqualToString:kFilesRailSectionChanges]) {
        return kFilesRailChangesExpandedKey;
    }
    if ([sectionKey isEqualToString:kFilesRailSectionProject]) {
        return kFilesRailProjectExpandedKey;
    }
    return nil;
}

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
    return iTermWorkspaceChromeThemeIsValid(theme) ? theme : iTermWorkspaceThemeSumi;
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

static void iTermWorkspaceMainViewSetCurrentTheme(NSString *theme) {
    NSString *validTheme = ([theme isEqualToString:iTermWorkspaceMainViewThemeMatchAppearance] ||
                            iTermWorkspaceMainViewThemeIsValid(theme)) ? theme : iTermWorkspaceMainViewThemeMatchAppearance;
    [[iTermUserDefaults userDefaults] setObject:validTheme forKey:iTermWorkspaceMainViewThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

static BOOL iTermWorkspaceCursorStyleIsValid(NSString *style) {
    return [style isEqualToString:iTermWorkspaceCursorStyleBar] ||
           [style isEqualToString:iTermWorkspaceCursorStyleBlock] ||
           [style isEqualToString:iTermWorkspaceCursorStyleUnderline];
}

static NSString *iTermWorkspaceCursorStyleCurrent(void) {
    NSString *style = [[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceCursorStylePreferenceKey];
    return iTermWorkspaceCursorStyleIsValid(style) ? style : iTermWorkspaceCursorStyleUnderline;
}

static void iTermWorkspaceSetCurrentCursorStyle(NSString *style) {
    NSString *validStyle = iTermWorkspaceCursorStyleIsValid(style) ? style : iTermWorkspaceCursorStyleUnderline;
    [[iTermUserDefaults userDefaults] setObject:validStyle forKey:iTermWorkspaceCursorStylePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceCursorStyleDidChangeNotification object:nil];
}

static NSInteger iTermWorkspaceScrollLines(void) {
    id stored = [[iTermUserDefaults userDefaults] objectForKey:iTermWorkspaceScrollLinesPreferenceKey];
    if (![stored isKindOfClass:NSNumber.class]) {
        return 3;
    }
    return MIN(10, MAX(1, [stored integerValue]));
}

static void iTermWorkspaceSetScrollLines(NSInteger lines) {
    [[iTermUserDefaults userDefaults] setInteger:MIN(10, MAX(1, lines))
                                             forKey:iTermWorkspaceScrollLinesPreferenceKey];
}

// The shared Transparency rule (iTermWorkspaceChromeMetrics).
static double iTermWorkspaceTransparencyPercent(void) {
    return iTermWorkspaceChromeTransparencyPercent();
}

static void iTermWorkspaceSetTransparencyPercent(double value) {
    iTermWorkspaceSetChromeTransparencyPercent(value);
}

// The chrome's alpha in the window the view sits in (none in full screen).
static CGFloat iTermWorkspaceAlphaForBaseAlpha(NSView *view, CGFloat baseAlpha) {
    return iTermWorkspaceChromeAlphaForWindow(baseAlpha, view.window);
}

static void iTermWorkspaceRegisterBundledTerminalFonts(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSURL *url = [[NSBundle mainBundle] URLForResource:@"FiraCode-Regular" withExtension:@"ttf"];
        if (!url) {
            return;
        }
        CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL);
    });
}

static NSFont *iTermWorkspaceTerminalFontWithName(NSString *name, CGFloat size) {
    if (!name.length) {
        return nil;
    }
    iTermWorkspaceRegisterBundledTerminalFonts();
    NSFont *font = [NSFont fontWithName:name size:size];
    if (font) {
        return font;
    }
    if ([name isEqualToString:iTermWorkspaceTerminalFontFiraCode]) {
        return [NSFont fontWithName:@"FiraCode-Regular" size:size];
    }
    return nil;
}

static BOOL iTermWorkspaceTerminalFontIsInstalled(NSString *name) {
    return iTermWorkspaceTerminalFontWithName(name, 12) != nil;
}

static NSArray<NSString *> *iTermWorkspaceTerminalFontChoices(void) {
    NSArray<NSString *> *candidates = @[
        iTermWorkspaceTerminalFontMenlo,
        iTermWorkspaceTerminalFontSFMono,
        iTermWorkspaceTerminalFontAndaleMono,
        iTermWorkspaceTerminalFontMonaco,
        iTermWorkspaceTerminalFontCourierNew,
        iTermWorkspaceTerminalFontFiraCode
    ];
    NSMutableArray<NSString *> *installed = [NSMutableArray array];
    for (NSString *name in candidates) {
        if (iTermWorkspaceTerminalFontIsInstalled(name)) {
            [installed addObject:name];
        }
    }
    if (!installed.count) {
        [installed addObject:iTermWorkspaceTerminalFontMenlo];
    }
    return installed;
}

static NSString *iTermWorkspaceTerminalFontFamily(void) {
    NSString *name = [[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceTerminalFontPreferenceKey];
    if (iTermWorkspaceTerminalFontIsInstalled(name)) {
        return name;
    }
    return iTermWorkspaceTerminalFontMenlo;
}

static void iTermWorkspaceSetTerminalFontFamily(NSString *name) {
    NSString *valid = iTermWorkspaceTerminalFontIsInstalled(name) ? name : iTermWorkspaceTerminalFontMenlo;
    [[iTermUserDefaults userDefaults] setObject:valid forKey:iTermWorkspaceTerminalFontPreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

// A paired theme names the whole window, so it lands in both keys with a
// single change notification (one refresh, not two).
static void iTermWorkspaceSetPairedTheme(NSString *theme) {
    if (!iTermWorkspaceThemeIsPaired(theme)) {
        return;
    }
    [[iTermUserDefaults userDefaults] setObject:theme forKey:iTermWorkspaceChromeThemePreferenceKey];
    // The main view follows the Appearance from now on, so a later sidebar
    // theme brings its own terminal with it.
    [[iTermUserDefaults userDefaults] setObject:iTermWorkspaceMainViewThemeMatchAppearance
                                            forKey:iTermWorkspaceMainViewThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

static void iTermWorkspaceChromeSetCurrentTheme(NSString *theme) {
    NSString *validTheme = iTermWorkspaceChromeThemeIsValid(theme) ? theme : iTermWorkspaceChromeThemeLight;
    [[iTermUserDefaults userDefaults] setObject:validTheme forKey:iTermWorkspaceChromeThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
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

// Material Dark/Light tokens must stay in lockstep with the Sidecar copy
// (iTermRootTerminalView.m) so left and right chrome share one material plane.
static NSColor *iTermWorkspaceChromeBackgroundColorForView(NSView *view, CGFloat alpha) {
    NSString *theme = iTermWorkspaceChromeCurrentTheme();
    if (iTermWorkspaceThemeIsPaired(theme)) {
        return iTermWorkspacePairedThemeRailColor(theme, alpha);
    }
    if (iTermWorkspaceThemeIsSumi(theme)) {
        return iTermWorkspaceSumiRailColor(alpha);
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        return [NSColor colorWithCalibratedRed:232.0 / 255.0 green:232.0 / 255.0 blue:228.0 / 255.0 alpha:alpha];
    }
    if ([theme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        return [NSColor colorWithCalibratedRed:24.0 / 255.0 green:24.0 / 255.0 blue:23.0 / 255.0 alpha:alpha];
    }
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(view);
    return [NSColor colorWithCalibratedWhite:(lightTheme ? 0.94 : 0.09) alpha:alpha];
}

static NSColor *iTermFilesRailBrass(void) {
    return [NSColor colorWithCalibratedRed:201.0 / 255.0 green:163.0 / 255.0 blue:90.0 / 255.0 alpha:1.0];
}

static NSString *iTermFilesRailGlyphForPath(NSString *path, NSString *kind) {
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
        [ext isEqualToString:@"js"] || [ext isEqualToString:@"ts"] || [ext isEqualToString:@"tsx"] ||
        [ext isEqualToString:@"css"] || [ext isEqualToString:@"rs"] || [ext isEqualToString:@"go"]) {
        return @"chevron.left.forwardslash.chevron.right";
    }
    if ([ext isEqualToString:@"pdf"]) return @"doc.richtext";
    if ([ext isEqualToString:@"zip"] || [ext isEqualToString:@"tar"] || [ext isEqualToString:@"gz"]) return @"shippingbox";
    return @"doc";
}

@implementation iTermWorkspaceBranchItem
@end

#pragma mark - New-branch popover (nested)

typedef NS_ENUM(NSInteger, iTermWorkspaceNewMenuPanel) {
    iTermWorkspaceNewMenuPanelRoot = 0,
    iTermWorkspaceNewMenuPanelShellFolder,
    iTermWorkspaceNewMenuPanelAgentPick,
    iTermWorkspaceNewMenuPanelAgentFolder,
    iTermWorkspaceNewMenuPanelChatFolder,
    iTermWorkspaceNewMenuPanelChatAgent,
};

@interface iTermWorkspaceNewMenuView : NSView
- (instancetype)initWithLightTheme:(BOOL)lightTheme
                      directories:(NSArray<NSDictionary *> *)directories;
@property(nonatomic, copy) void (^onPickKind)(iTermWorkspaceBranchKind kind);
@property(nonatomic, copy) void (^onPickShellDirectory)(NSString *directory);
@property(nonatomic, copy) void (^onPickChat)(NSString *agent, NSString *directory);
@property(nonatomic, copy) void (^onPickAgent)(NSString *agentID, NSString *directory);
@property(nonatomic, copy) void (^onRequestResize)(NSSize size);
@end

static NSImage *iTermWorkspaceAgentMenuIconNamed(NSString *name) {
    if (!name.length) {
        return nil;
    }
    static NSDictionary<NSString *, NSImage *> *icons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableDictionary<NSString *, NSImage *> *loaded = [NSMutableDictionary dictionary];
        for (NSString *resourceName in @[ @"grok", @"codex", @"clude", @"cherries-light" ]) {
            NSURL *URL = [NSBundle.mainBundle URLForResource:resourceName withExtension:@"svg"];
            NSImage *image = URL ? [[NSImage alloc] initWithContentsOfURL:URL] : nil;
            if (image) {
                loaded[resourceName] = image;
            }
        }
        icons = [loaded copy];
    });
    return icons[name];
}

@implementation iTermWorkspaceNewMenuView {
    BOOL _lightTheme;
    NSInteger _hoverIndex;
    iTermWorkspaceNewMenuPanel _panel;
    NSArray<NSDictionary *> *_directories;
    NSString *_pendingAgentID;
    NSString *_pendingChatAgent;
    NSArray<NSDictionary *> *_rows;
}

- (instancetype)initWithLightTheme:(BOOL)lightTheme
                      directories:(NSArray<NSDictionary *> *)directories {
    self = [super initWithFrame:NSMakeRect(0, 0, 200, 148)];
    if (self) {
        _lightTheme = lightTheme;
        _hoverIndex = -1;
        _panel = iTermWorkspaceNewMenuPanelRoot;
        _directories = [directories copy] ?: @[];
        _pendingAgentID = nil;
        [self rebuildRows];
        NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                            options:(NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect)
                                                              owner:self
                                                           userInfo:nil];
        [self addTrackingArea:area];
    }
    return self;
}

- (BOOL)isFlipped { return YES; }

- (NSArray<NSDictionary *> *)agentCatalog {
    // Last-used agent pinned to top when present.
    NSString *last = [[iTermUserDefaults userDefaults] stringForKey:@"NoSyncAurelianLaunchLastAgent"];
    NSArray<NSDictionary *> *base = @[
        @{ @"id": @"grok",   @"label": @"Grok CLI",     @"iconResource": @"grok",           @"symbol": @"sparkles" },
        @{ @"id": @"tws",    @"label": @"Twin-Sparrow", @"iconResource": @"cherries-light", @"symbol": @"chevron.left.forwardslash.chevron.right" },
        @{ @"id": @"codex",  @"label": @"Codex",        @"iconResource": @"codex",          @"symbol": @"cube" },
        @{ @"id": @"claude", @"label": @"Claude",   @"iconResource": @"clude", @"symbol": @"hexagon" },
    ];
    if (!last.length) {
        return base;
    }
    NSMutableArray *ordered = [NSMutableArray array];
    for (NSDictionary *item in base) {
        if ([item[@"id"] isEqualToString:last]) {
            [ordered insertObject:item atIndex:0];
        } else {
            [ordered addObject:item];
        }
    }
    return ordered;
}

// The agents a chat can be with in this build (iTermChatStore knows), the
// last one chosen first.
- (NSArray<NSDictionary *> *)chatAgentCatalog {
    NSDictionary<NSString *, NSDictionary *> *known = @{
        @"twin-sparrow": @{ @"id": @"twin-sparrow", @"label": @"Twin-Sparrow", @"iconResource": @"cherries-light", @"symbol": @"chevron.left.forwardslash.chevron.right" },
        @"claude": @{ @"id": @"claude", @"label": @"Claude", @"iconResource": @"clude", @"symbol": @"hexagon" },
        @"codex": @{ @"id": @"codex", @"label": @"Codex", @"iconResource": @"codex", @"symbol": @"cube" },
    };
    NSString *last = [[iTermUserDefaults userDefaults] stringForKey:@"NoSyncAurelianChatLastAgent"];
    NSMutableArray<NSDictionary *> *agents = [NSMutableArray array];
    for (NSString *agentID in [iTermChatStore availableAgents]) {
        NSDictionary *agent = known[agentID];
        if (!agent) {
            continue;
        }
        if ([agentID isEqualToString:last]) {
            [agents insertObject:agent atIndex:0];
        } else {
            [agents addObject:agent];
        }
    }
    return agents;
}

- (void)rebuildRows {
    switch (_panel) {
        case iTermWorkspaceNewMenuPanelRoot: {
            // Each says the shortcut the Shell menu gives it (plan
            // 2026-12-15-chat-mode, Phase 5a): ⌘T opens a chat unless
            // Settings › General gives it back to terminals.
            const BOOL chats = [iTermNewTabKind opensChats];
            _rows = @[
                @{ @"symbol": @"bubble.left", @"label": @"Chat", @"chat": @YES, @"chevron": @YES, @"shortcut": chats ? @"⌘T" : @"" },
                @{ @"symbol": @"terminal", @"label": @"Terminal", @"kind": @(iTermWorkspaceBranchKindShell), @"chevron": @YES,
                   @"shortcut": chats ? @"⇧⌘T" : @"⌘T" },
                @{ @"symbol": @"hexagon", @"label": @"Agent", @"kind": @(iTermWorkspaceBranchKindAgent), @"chevron": @YES },
                @{ @"symbol": @"globe", @"label": @"Browser", @"kind": @(iTermWorkspaceBranchKindBrowser) },
                @{ @"symbol": @"square.stack", @"label": @"Canvas", @"kind": @(iTermWorkspaceBranchKindCanvas) },
            ];
            break;
        }
        case iTermWorkspaceNewMenuPanelShellFolder:
        case iTermWorkspaceNewMenuPanelChatFolder:
        case iTermWorkspaceNewMenuPanelAgentFolder: {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *dir in _directories) {
                NSString *path = dir[@"path"] ?: @"";
                NSString *title = dir[@"title"] ?: path.lastPathComponent;
                NSString *subtitle = dir[@"subtitle"] ?: @"";
                BOOL choose = [path isEqualToString:iTermWorkspaceRailChooseFolderPath];
                [rows addObject:@{
                    @"symbol": choose ? @"folder.badge.plus" : @"folder",
                    @"label": title,
                    @"subtitle": subtitle,
                    @"path": path,
                    @"choose": @(choose),
                }];
            }
            _rows = rows;
            break;
        }
        case iTermWorkspaceNewMenuPanelChatAgent: {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *agent in [self chatAgentCatalog]) {
                [rows addObject:@{
                    @"symbol": agent[@"symbol"],
                    @"label": agent[@"label"],
                    @"chatAgent": agent[@"id"],
                    @"iconResource": agent[@"iconResource"],
                    @"chevron": @YES,
                }];
            }
            _rows = rows;
            break;
        }
        case iTermWorkspaceNewMenuPanelAgentPick: {
            NSMutableArray *rows = [NSMutableArray array];
            for (NSDictionary *agent in [self agentCatalog]) {
                NSMutableDictionary *row = [@{
                    @"symbol": agent[@"symbol"] ?: @"hexagon",
                    @"label": agent[@"label"] ?: agent[@"id"],
                    @"agentID": agent[@"id"],
                    @"chevron": @YES,
                } mutableCopy];
                if ([agent[@"iconResource"] isKindOfClass:NSString.class]) {
                    row[@"iconResource"] = agent[@"iconResource"];
                }
                [rows addObject:row];
            }
            _rows = rows;
            break;
        }
    }
    const CGFloat height = 24 + _rows.count * 30 + 8;
    const CGFloat width = (_panel == iTermWorkspaceNewMenuPanelRoot) ? 168 : 220;
    self.frame = NSMakeRect(0, 0, width, height);
    if (self.onRequestResize) {
        self.onRequestResize(self.frame.size);
    }
    _hoverIndex = -1;
    [self setNeedsDisplay:YES];
}

- (NSString *)headerTitle {
    switch (_panel) {
        case iTermWorkspaceNewMenuPanelRoot: return @"New";
        case iTermWorkspaceNewMenuPanelShellFolder: return @"Folder";
        case iTermWorkspaceNewMenuPanelAgentPick: return @"Agent";
        case iTermWorkspaceNewMenuPanelAgentFolder: return @"Folder";
        case iTermWorkspaceNewMenuPanelChatFolder: return @"Folder";
        case iTermWorkspaceNewMenuPanelChatAgent: return @"Chat with";
    }
    return @"New";
}

- (BOOL)headerShowsBack {
    return _panel != iTermWorkspaceNewMenuPanelRoot;
}

- (NSInteger)rowIndexAtPoint:(NSPoint)point {
    if (point.y < 24) {
        return -1;
    }
    const NSInteger index = (NSInteger)floor((point.y - 24) / 30.0);
    if (index < 0 || index >= (NSInteger)_rows.count) {
        return -1;
    }
    return index;
}

- (void)drawRect:(NSRect)dirtyRect {
    // Solid instrument plate (Hara): no glass, no chromatic lift, no float shadow.
    // Fill sits in the same material family as Files chrome; hairline separates.
    const BOOL light = _lightTheme;
    NSString *chromeTheme = iTermWorkspaceChromeCurrentTheme();
    NSColor *cardBG;
    if (iTermWorkspaceThemeIsSumi(chromeTheme)) {
        // Sumi: a card is white paper on the rail's ground, edged by a hairline.
        cardBG = iTermWorkspaceSumiPaperColor(1.0);
    } else if ([chromeTheme isEqualToString:iTermWorkspaceChromeThemeMaterialLight]) {
        // One step lighter than Material Light rail (232) so the plate reads without shadow.
        cardBG = [NSColor colorWithCalibratedRed:238.0 / 255.0 green:238.0 / 255.0 blue:234.0 / 255.0 alpha:1.0];
    } else if (iTermWorkspaceThemeIsPaired(chromeTheme)) {
        cardBG = iTermWorkspacePairedThemeCardColor(chromeTheme);
    } else if ([chromeTheme isEqualToString:iTermWorkspaceChromeThemeMaterialDark]) {
        // Lifted slightly above Material Dark rail (24/24/23).
        cardBG = [NSColor colorWithCalibratedRed:32.0 / 255.0 green:32.0 / 255.0 blue:30.0 / 255.0 alpha:1.0];
    } else if (light) {
        cardBG = [NSColor colorWithCalibratedWhite:0.96 alpha:1.0];
    } else {
        cardBG = [NSColor colorWithCalibratedRed:31.0 / 255.0 green:29.0 / 255.0 blue:23.0 / 255.0 alpha:1.0];
    }
    NSColor *borderColor = iTermWorkspaceThemeIsSumi(chromeTheme) ? iTermWorkspaceSumiHairlineColor()
        : (light ? [NSColor colorWithCalibratedWhite:0 alpha:0.12]
                 : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.12]);
    NSColor *ink = light ? [NSColor colorWithCalibratedWhite:0.12 alpha:0.90]
                         : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.88];
    NSColor *stone = light ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.72]
                           : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.72];
    NSColor *hover = light ? [NSColor colorWithCalibratedWhite:0 alpha:0.05]
                           : [NSColor colorWithCalibratedRed:231.0 / 255.0 green:226.0 / 255.0 blue:216.0 / 255.0 alpha:0.05];
    NSColor *muted = light ? [NSColor colorWithCalibratedWhite:0.36 alpha:0.55]
                           : [NSColor colorWithCalibratedRed:143.0 / 255.0 green:138.0 / 255.0 blue:130.0 / 255.0 alpha:0.55];

    // Opaque full-bounds underpaint so rounded corners never read as glass.
    [cardBG setFill];
    NSRectFill(self.bounds);

    NSRect card = NSInsetRect(self.bounds, 0.5, 0.5);
    NSBezierPath *cardPath = [NSBezierPath bezierPathWithRoundedRect:card xRadius:7 yRadius:7];
    [cardBG setFill];
    [cardPath fill];
    [borderColor setStroke];
    cardPath.lineWidth = 1.0 / MAX(1, self.window.backingScaleFactor);
    [cardPath stroke];

    NSDictionary *headerAttributes = @{
        NSForegroundColorAttributeName: [stone colorWithAlphaComponent:0.55],
        NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightMedium]
    };
    CGFloat headerX = 13;
    if ([self headerShowsBack]) {
        NSDictionary *backAttrs = @{
            NSForegroundColorAttributeName: stone,
            NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium]
        };
        [@"‹" drawInRect:NSMakeRect(10, 5, 14, 14) withAttributes:backAttrs];
        headerX = 26;
    }
    [[self headerTitle] drawInRect:NSMakeRect(headerX, 7, 140, 12) withAttributes:headerAttributes];

    for (NSInteger i = 0; i < (NSInteger)_rows.count; i++) {
        NSRect rowFrame = NSMakeRect(4, 24 + i * 30, NSWidth(self.bounds) - 8, 30);
        if (i == _hoverIndex) {
            [hover setFill];
            [[NSBezierPath bezierPathWithRoundedRect:rowFrame xRadius:4 yRadius:4] fill];
        }
        NSDictionary *item = _rows[i];
        NSImage *glyph = iTermWorkspaceAgentMenuIconNamed(item[@"iconResource"]);
        if (!glyph) {
            glyph = [NSImage imageWithSystemSymbolName:item[@"symbol"] accessibilityDescription:nil];
            NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:11
                                                                                                        weight:NSFontWeightRegular
                                                                                                         scale:NSImageSymbolScaleSmall];
            glyph = [glyph imageWithSymbolConfiguration:configuration] ?: glyph;
        }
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
        NSString *subtitle = item[@"subtitle"];
        const BOOL hasSubtitle = [subtitle isKindOfClass:NSString.class] && subtitle.length > 0;
        NSDictionary *labelAttributes = @{
            NSForegroundColorAttributeName: ink,
            NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightRegular]
        };
        CGFloat labelY = hasSubtitle ? NSMidY(rowFrame) - 12 : NSMidY(rowFrame) - 8;
        NSString *shortcut = [item[@"shortcut"] isKindOfClass:NSString.class] ? item[@"shortcut"] : @"";
        NSDictionary *shortcutAttributes = @{
            NSForegroundColorAttributeName: muted,
            NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightRegular]
        };
        const CGFloat shortcutWidth = shortcut.length ? ceil([shortcut sizeWithAttributes:shortcutAttributes].width) + 8 : 0;
        CGFloat labelWidth = NSWidth(rowFrame) - 44 - ([item[@"chevron"] boolValue] ? 14 : 0) - shortcutWidth;
        [item[@"label"] drawInRect:NSMakeRect(NSMaxX(glyphFrame) + 10, labelY, labelWidth, 16)
                    withAttributes:labelAttributes];
        if (hasSubtitle) {
            NSDictionary *subAttrs = @{
                NSForegroundColorAttributeName: muted,
                NSFontAttributeName: [NSFont systemFontOfSize:10 weight:NSFontWeightRegular]
            };
            [subtitle drawInRect:NSMakeRect(NSMaxX(glyphFrame) + 10, NSMidY(rowFrame) + 2, labelWidth, 12)
                  withAttributes:subAttrs];
        }
        if (shortcut.length) {
            const CGFloat right = NSMaxX(rowFrame) - ([item[@"chevron"] boolValue] ? 24 : 10);
            [shortcut drawAtPoint:NSMakePoint(right - (shortcutWidth - 8), NSMidY(rowFrame) - 7) withAttributes:shortcutAttributes];
        }
        if ([item[@"chevron"] boolValue]) {
            NSImage *chev = [NSImage imageWithSystemSymbolName:@"chevron.forward" accessibilityDescription:nil];
            NSImageSymbolConfiguration *chevConfig = [NSImageSymbolConfiguration configurationWithPointSize:9
                                                                                                     weight:NSFontWeightMedium
                                                                                                      scale:NSImageSymbolScaleSmall];
            chev = [chev imageWithSymbolConfiguration:chevConfig] ?: chev;
            if (chev) {
                NSRect chevFrame = NSMakeRect(NSMaxX(rowFrame) - 18, NSMidY(rowFrame) - 5, 10, 10);
                iTermTintedImage *tinted = [[iTermTintedImage alloc] initWithImage:chev];
                [[tinted imageTintedWithColor:muted size:chevFrame.size] drawInRect:chevFrame
                                                                            fromRect:NSZeroRect
                                                                           operation:NSCompositingOperationSourceOver
                                                                            fraction:1
                                                                      respectFlipped:YES
                                                                               hints:nil];
            }
        }
    }
}

- (void)mouseMoved:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    const NSInteger index = [self rowIndexAtPoint:point];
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

- (void)goBack {
    if (_panel == iTermWorkspaceNewMenuPanelAgentFolder) {
        _panel = iTermWorkspaceNewMenuPanelAgentPick;
        _pendingAgentID = nil;
    } else if (_panel == iTermWorkspaceNewMenuPanelChatFolder && [self chatAgentCatalog].count > 1) {
        _panel = iTermWorkspaceNewMenuPanelChatAgent;
        _pendingChatAgent = nil;
    } else {
        _pendingChatAgent = nil;
        _panel = iTermWorkspaceNewMenuPanelRoot;
        _pendingAgentID = nil;
    }
    [self rebuildRows];
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (point.y < 24 && [self headerShowsBack]) {
        [self goBack];
        return;
    }
    const NSInteger index = [self rowIndexAtPoint:point];
    if (index < 0) {
        return;
    }
    NSDictionary *item = _rows[index];
    switch (_panel) {
        case iTermWorkspaceNewMenuPanelRoot: {
            if ([item[@"chat"] boolValue]) {
                // Only one agent can chat in this build: straight to its folder.
                NSArray<NSDictionary *> *agents = [self chatAgentCatalog];
                if (agents.count == 1) {
                    _pendingChatAgent = [agents.firstObject[@"id"] copy];
                    _panel = iTermWorkspaceNewMenuPanelChatFolder;
                } else {
                    _panel = iTermWorkspaceNewMenuPanelChatAgent;
                }
                [self rebuildRows];
                return;
            }
            iTermWorkspaceBranchKind kind = (iTermWorkspaceBranchKind)[item[@"kind"] integerValue];
            if (kind == iTermWorkspaceBranchKindShell) {
                _panel = iTermWorkspaceNewMenuPanelShellFolder;
                [self rebuildRows];
                return;
            }
            if (kind == iTermWorkspaceBranchKindAgent) {
                _panel = iTermWorkspaceNewMenuPanelAgentPick;
                [self rebuildRows];
                return;
            }
            if (self.onPickKind) {
                self.onPickKind(kind);
            }
            break;
        }
        case iTermWorkspaceNewMenuPanelShellFolder: {
            NSString *path = item[@"path"];
            if (self.onPickShellDirectory) {
                self.onPickShellDirectory(path ?: @"");
            }
            break;
        }
        case iTermWorkspaceNewMenuPanelChatAgent: {
            _pendingChatAgent = [item[@"chatAgent"] copy];
            _panel = iTermWorkspaceNewMenuPanelChatFolder;
            [self rebuildRows];
            break;
        }
        case iTermWorkspaceNewMenuPanelChatFolder: {
            NSString *path = item[@"path"];
            if (self.onPickChat && _pendingChatAgent.length) {
                self.onPickChat(_pendingChatAgent, path ?: @"");
            }
            break;
        }
        case iTermWorkspaceNewMenuPanelAgentPick: {
            _pendingAgentID = [item[@"agentID"] copy];
            _panel = iTermWorkspaceNewMenuPanelAgentFolder;
            [self rebuildRows];
            break;
        }
        case iTermWorkspaceNewMenuPanelAgentFolder: {
            NSString *path = item[@"path"];
            if (self.onPickAgent && _pendingAgentID.length) {
                self.onPickAgent(_pendingAgentID, path ?: @"");
            }
            break;
        }
    }
}

@end

#pragma mark - File row

@interface iTermFilesRailRow : NSControl
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *path;
@property(nonatomic) BOOL directory;
@property(nonatomic) BOOL expanded;
@property(nonatomic) BOOL inert;
@property(nonatomic) BOOL root;
@property(nonatomic) BOOL sectionHeader;
@property(nonatomic, copy) NSString *sectionKey;
@property(nonatomic, copy) NSString *gitStatus;
@property(nonatomic, copy) NSString *contextSourceKind;
@property(nonatomic) NSInteger depth;
@property(nonatomic) BOOL fileSelected;
@property(nonatomic) BOOL activatedByDoubleClick;
@end

@implementation iTermFilesRailRow {
    BOOL _pressed;
    BOOL _hovered;
    NSTrackingArea *_trackingArea;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _title = @"";
        _path = @"";
        _gitStatus = @"";
        _contextSourceKind = @"";
        self.wantsLayer = YES;
        self.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
        self.layerContentsPlacement = NSViewLayerContentsPlacementLeft;
    }
    return self;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return !self.inert; }

- (void)setTitle:(NSString *)title {
    _title = [title ?: @"" copy];
    self.toolTip = _path.length ? _path : _title;
    [self setNeedsDisplay:YES];
}

- (void)setPath:(NSString *)path {
    _path = [path ?: @"" copy];
    self.toolTip = _path.length ? _path : _title;
    [self setNeedsDisplay:YES];
}

- (void)setFileSelected:(BOOL)fileSelected {
    _fileSelected = fileSelected;
    [self setNeedsDisplay:YES];
}

- (void)setInert:(BOOL)inert {
    _inert = inert;
    [self setNeedsDisplay:YES];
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
    if (self.inert) {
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
    const BOOL shouldSend = _pressed && NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds);
    _pressed = NO;
    [self setNeedsDisplay:YES];
    if (shouldSend) {
        self.activatedByDoubleClick = (event.clickCount >= 2);
        [NSApp sendAction:self.action to:self.target from:self];
        self.activatedByDoubleClick = NO;
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    if (self.inert || !self.path.length) {
        return;
    }
    if ([self.target respondsToSelector:@selector(filesRailRow:menuForEvent:)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        NSMenu *menu = [self.target performSelector:@selector(filesRailRow:menuForEvent:)
                                         withObject:self
                                         withObject:event];
#pragma clang diagnostic pop
        if (menu) {
            [NSMenu popUpContextMenu:menu withEvent:event forView:self];
        }
    }
}

- (void)drawSymbolNamed:(NSString *)symbolName inRect:(NSRect)rect color:(NSColor *)color pointSize:(CGFloat)pointSize {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                                                                weight:NSFontWeightRegular
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    if (!image) {
        return;
    }
    iTermTintedImage *tinted = [[iTermTintedImage alloc] initWithImage:image];
    [[tinted imageTintedWithColor:color size:rect.size] drawInRect:rect
                                                          fromRect:NSZeroRect
                                                         operation:NSCompositingOperationSourceOver
                                                          fraction:1
                                                    respectFlipped:YES
                                                             hints:nil];
}

- (void)drawDisclosureInRect:(NSRect)rect color:(NSColor *)color expanded:(BOOL)expanded {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *transform = [NSAffineTransform transform];
    [transform translateXBy:NSMidX(rect) yBy:NSMidY(rect)];
    if (expanded) {
        [transform rotateByDegrees:90];
    }
    [transform translateXBy:-NSMidX(rect) yBy:-NSMidY(rect)];
    [transform concat];
    [self drawSymbolNamed:@"chevron.forward" inRect:rect color:color pointSize:9];
    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawRect:(NSRect)dirtyRect {
    static NSParagraphStyle *truncStyle;
    static NSFont *titleFont;
    static NSFont *sectionFont;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
        ps.lineBreakMode = NSLineBreakByTruncatingTail;
        truncStyle = [ps copy];
        titleFont = [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
        sectionFont = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    });

    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    const BOOL pressed = _pressed && _hovered;
    const BOOL selected = self.fileSelected && !self.inert;
    const BOOL emphasized = selected || pressed || _hovered;
    const CGFloat rowH = NSHeight(self.bounds);

    if (self.sectionHeader) {
        NSColor *headerColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.30 alpha:0.58]
                                          : [NSColor colorWithCalibratedWhite:1.0 alpha:0.40];
        if (_hovered || _pressed) {
            NSRect backgroundFrame = NSInsetRect(self.bounds, 4, 1);
            CGFloat alpha = _pressed ? 0.10 : 0.05;
            [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:alpha] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:backgroundFrame xRadius:4 yRadius:4] fill];
        }
        // Chevron explains hierarchy only (Hara / instrument).
        [self drawDisclosureInRect:NSMakeRect(8, floor((rowH - 9) / 2.0), 9, 9)
                             color:headerColor
                          expanded:self.expanded];
        NSDictionary *headerAttrs = @{
            NSForegroundColorAttributeName: headerColor,
            NSFontAttributeName: sectionFont,
            NSParagraphStyleAttributeName: truncStyle,
        };
        NSRect headerFrame = NSMakeRect(22, floor((rowH - 13) / 2.0), MAX(0, NSWidth(self.bounds) - 30), 13);
        // Sentence case — do not force uppercase.
        [self.title drawInRect:headerFrame withAttributes:headerAttrs];
        return;
    }

    if (emphasized && !self.inert) {
        NSRect backgroundFrame = NSInsetRect(self.bounds, 4, 1);
        CGFloat alpha = selected ? (pressed ? 0.18 : 0.12) : (pressed ? 0.10 : 0.05);
        [[NSColor colorWithCalibratedWhite:(lightTheme ? 0 : 1) alpha:alpha] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:backgroundFrame xRadius:4 yRadius:4] fill];
    }

    if (self.gitStatus.length) {
        const CGFloat changeIndent = 6 + MAX(0, self.depth) * 12;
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
            statusColor = iTermFilesRailBrass();
            statusWord = @"modified";
        }
        NSRect dotRect = NSMakeRect(changeIndent + 2, floor((rowH - 6) / 2.0), 6, 6);
        [statusColor setFill];
        [[NSBezierPath bezierPathWithOvalInRect:dotRect] fill];

        static NSParagraphStyle *wordStyle;
        static NSParagraphStyle *nameStyle;
        static NSFont *wordFont;
        static dispatch_once_t changeOnce;
        dispatch_once(&changeOnce, ^{
            NSMutableParagraphStyle *right = [[NSMutableParagraphStyle alloc] init];
            right.alignment = NSTextAlignmentRight;
            right.lineBreakMode = NSLineBreakByClipping;
            wordStyle = [right copy];
            NSMutableParagraphStyle *mid = [[NSMutableParagraphStyle alloc] init];
            mid.lineBreakMode = NSLineBreakByTruncatingMiddle;
            nameStyle = [mid copy];
            wordFont = [NSFont systemFontOfSize:10 weight:NSFontWeightMedium];
        });
        NSDictionary *wordAttrs = @{
            NSForegroundColorAttributeName: [statusColor colorWithAlphaComponent:0.9],
            NSFontAttributeName: wordFont,
            NSParagraphStyleAttributeName: wordStyle,
        };
        const CGFloat wordWidth = ceil([statusWord sizeWithAttributes:wordAttrs].width) + 2;
        NSRect wordFrame = NSMakeRect(MAX(0, NSWidth(self.bounds) - 10 - wordWidth), floor((rowH - 13) / 2.0), wordWidth, 13);
        [statusWord drawInRect:wordFrame withAttributes:wordAttrs];
        NSColor *nameColor = selected
            ? (lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98] : [NSColor colorWithCalibratedWhite:0.95 alpha:0.98])
            : NSColor.labelColor;
        NSDictionary *nameAttrs = @{
            NSForegroundColorAttributeName: nameColor,
            NSFontAttributeName: titleFont,
            NSParagraphStyleAttributeName: nameStyle,
        };
        const CGFloat nameX = changeIndent + 16;
        [self.title drawInRect:NSMakeRect(nameX, floor((rowH - 14) / 2.0), MAX(0, NSMinX(wordFrame) - nameX - 6), 14)
                withAttributes:nameAttrs];
        return;
    }

    NSColor *iconColor = lightTheme
        ? (self.inert ? [NSColor colorWithCalibratedWhite:0.34 alpha:0.48] : [NSColor colorWithCalibratedWhite:0.22 alpha:0.68])
        : (self.inert ? NSColor.tertiaryLabelColor : NSColor.secondaryLabelColor);
    NSColor *textColor = self.inert ? NSColor.tertiaryLabelColor : NSColor.labelColor;
    if (selected) {
        iconColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98] : NSColor.labelColor;
        textColor = lightTheme ? [NSColor colorWithCalibratedWhite:0.10 alpha:0.98] : [NSColor colorWithCalibratedWhite:0.96 alpha:0.98];
    }

    const CGFloat indent = 4 + MAX(0, self.depth) * 12;
    const CGFloat chevronX = indent + 2;
    const CGFloat iconX = indent + 16;
    const CGFloat textX = indent + 36;
    const CGFloat iconSize = 14;

    if (self.directory) {
        if (!self.root) {
            [self drawDisclosureInRect:NSMakeRect(chevronX, floor((rowH - 9) / 2.0), 9, 9)
                                 color:iconColor
                              expanded:self.expanded];
        }
        [self drawSymbolNamed:@"folder.fill"
                       inRect:NSMakeRect(iconX, floor((rowH - iconSize) / 2.0), iconSize, iconSize)
                        color:iconColor
                    pointSize:13];
    } else {
        NSString *symbol = iTermFilesRailGlyphForPath(self.path, self.contextSourceKind);
        [self drawSymbolNamed:symbol
                       inRect:NSMakeRect(iconX, floor((rowH - iconSize) / 2.0), iconSize, iconSize)
                        color:iconColor
                    pointSize:13];
    }

    NSDictionary *titleAttrs = @{
        NSForegroundColorAttributeName: textColor,
        NSFontAttributeName: self.root ? [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold] : titleFont,
        NSParagraphStyleAttributeName: truncStyle,
    };
    [self.title drawInRect:NSMakeRect(textX, floor((rowH - 14) / 2.0), MAX(0, NSWidth(self.bounds) - textX - 8), 14)
            withAttributes:titleAttrs];
}

@end

#pragma mark - Rail

@interface iTermWorkspaceRailView () <WKScriptMessageHandler, WKNavigationDelegate, iTermWorkspaceSettingsPluginSource>
@property(nonatomic, strong) NSWindow *menuHostWindow;
@property(nonatomic, strong) id menuDismissMonitor;
@property(nonatomic, strong) WKWebView *filesWebView;
@property(nonatomic) BOOL filesRailReady;
@property(nonatomic) NSUInteger sidebarStateRevision;
@property(nonatomic) BOOL sidebarPushScheduled;
@property(nonatomic) CFTimeInterval lastSidebarPushTime;
// What the page last received, without its revision; an equal state is not resent.
@property(nonatomic, copy, nullable) NSDictionary *lastPushedSidebarContent;
@property(nonatomic, copy) NSString *firecrawlConnectionState;
@property(nonatomic, copy) NSArray<NSDictionary *> *mcpConnectionRows;
@property(nonatomic, copy) NSString *mcpInventoryIssue;
@property(nonatomic) BOOL sidebarRenameShortcutPending;
// Screen-space anchor for the New menu popover when presented from a web row.
@property(nonatomic) NSRect sidebarNewMenuAnchorScreenRect;
@property(nonatomic) BOOL sidebarNewMenuHasAnchor;
- (void)updateSidebarWebViewFrame;
- (void)drawSettingsButton;
@end

@implementation iTermWorkspaceRailView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _workspaces = @[];
        _branches = @[];
        _fileItems = @[];
        _openEditorItems = @[];
        _sidebarProjectItems = @[];
        _sidebarUnfiledItems = @[];
        _sidebarNodesFilter = @"all";
        self.wantsLayer = YES;
        // The rail is a hard visual boundary. A WKWebView may briefly retain
        // stale fullscreen/live-resize dimensions, but it must never paint
        // over the terminal or the native Settings footer while catching up.
        self.layer.masksToBounds = YES;

        WKUserContentController *userContent = [[WKUserContentController alloc] init];
        // Not self: the content controller keeps its handlers, and the rail
        // keeps the web view, so registering self kept every rail alive.
        [userContent addScriptMessageHandler:[[iTermWeakScriptMessageHandler alloc] initWithDelegate:self]
                                        name:@"sidebar"];
        WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
        config.userContentController = userContent;
        if (@available(macOS 11.0, *)) {
            config.defaultWebpagePreferences.allowsContentJavaScript = YES;
        }
        _filesWebView = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
        _filesWebView.navigationDelegate = self;
        _filesWebView.enclosingScrollView.drawsBackground = NO;
        // Transparent instrument surface (no web chrome wash).
        _filesWebView.wantsLayer = YES;
        _filesWebView.layer.backgroundColor = NSColor.clearColor.CGColor;
        if (@available(macOS 12.0, *)) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wpartial-availability"
            // underPageBackgroundColor available newer; clear via setValue fallback
#pragma clang diagnostic pop
        }
        @try {
            [_filesWebView setValue:@NO forKey:@"drawsBackground"];
        } @catch (__unused NSException *ex) {}
        if (@available(macOS 10.15, *)) {
            _filesWebView.allowsMagnification = NO;
        }
        [self addSubview:_filesWebView];
        [self loadSidebarWebContent];

        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeThemeDidChange:)
                                                   name:iTermWorkspaceChromeThemeDidChangeNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceTransparencyDidChange:)
                                                   name:iTermWorkspaceTransparencyDidChangeNotification
                                                 object:nil];
        [NSNotificationCenter.defaultCenter addObserver:self
                                               selector:@selector(workspaceChromeZoomDidChange:)
                                                   name:iTermWorkspaceChromeZoomDidChangeNotification
                                                 object:nil];
        [self updateWorkspaceChromeTheme];
    }
    return self;
}

- (void)dealloc {
    [self dismissNewMenu];
    [self.filesWebView.configuration.userContentController removeScriptMessageHandlerForName:@"sidebar"];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (BOOL)isFlipped { return YES; }
- (CGFloat)preferredWidth { return iTermWorkspaceRailPreferredWidth; }

- (void)workspaceChromeThemeDidChange:(NSNotification *)notification {
    [self updateWorkspaceChromeTheme];
}

// Transparency only thins the sidebar's own fill: the web sidebar draws none,
// so its state is not pushed again.
- (void)workspaceTransparencyDidChange:(NSNotification *)notification {
    [self setNeedsDisplay:YES];
}

- (void)workspaceChromeZoomDidChange:(NSNotification *)notification {
    (void)notification;
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
    [self updateSidebarWebViewFrame];
    [self pushSidebarState];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self setNeedsDisplay:YES];
    [self pushSidebarState];
}

- (void)updateWorkspaceChromeTheme {
    self.appearance = iTermWorkspaceChromeAppearanceForCurrentTheme();
    [self setNeedsDisplay:YES];
    [self pushSidebarState];
}

- (void)loadSidebarWebContent {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"sidebar" ofType:@"html"];
    if (!path.length) {
        path = [[NSBundle mainBundle] pathForResource:@"sidebar" ofType:@"html" inDirectory:@"Sidebar"];
    }
    if (!path.length) {
        DLog(@"Sidebar: sidebar.html missing from bundle");
        return;
    }
    // Cache-bust so CSS/JS updates are not sticky in WKWebView.
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    NSDate *mtime = attrs[NSFileModificationDate];
    NSString *version = mtime ? [NSString stringWithFormat:@"%.0f", mtime.timeIntervalSince1970] : @"1";
    NSURL *fileURL = [NSURL fileURLWithPath:path];
    NSURL *dir = fileURL.URLByDeletingLastPathComponent;
    NSURLComponents *components = [NSURLComponents componentsWithURL:fileURL resolvingAgainstBaseURL:NO];
    components.queryItems = @[ [NSURLQueryItem queryItemWithName:@"v" value:version] ];
    NSURL *url = components.URL ?: fileURL;
    [self.filesWebView loadFileURL:url allowingReadAccessToURL:dir];
}

- (NSString *)filesRailThemeToken {
    return iTermWorkspacePageThemeToken(iTermWorkspaceChromeCurrentTheme(), iTermWorkspaceChromeUsesLightThemeForView(self));
}

- (NSArray *)filesRailNormalizedRows:(NSArray<NSDictionary *> *)rows {
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *item in rows) {
        if (![item isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSMutableDictionary *row = [NSMutableDictionary dictionary];
        row[@"name"] = [item[kFileItemNameKey] isKindOfClass:NSString.class] ? item[kFileItemNameKey] : @"";
        row[@"path"] = [item[kFileItemPathKey] isKindOfClass:NSString.class] ? item[kFileItemPathKey] : @"";
        row[@"isDirectory"] = @([item[kFileItemIsDirectoryKey] boolValue]);
        row[@"depth"] = @([item[kFileItemDepthKey] integerValue]);
        row[@"expanded"] = @([item[kFileItemExpandedKey] boolValue]);
        row[@"inert"] = @([item[kFileItemInertKey] boolValue]);
        row[@"root"] = @([item[kFileItemRootKey] boolValue]);
        row[@"sectionHeader"] = @([item[kFileItemSectionHeaderKey] boolValue]);
        if ([item[kFileItemSectionKey] isKindOfClass:NSString.class]) {
            row[@"sectionKey"] = item[kFileItemSectionKey];
        }
        if ([item[kFileItemGitStatusKey] isKindOfClass:NSString.class]) {
            row[@"gitStatus"] = item[kFileItemGitStatusKey];
        }
        if ([item[kFileItemContextSourceKindKey] isKindOfClass:NSString.class]) {
            row[@"contextSourceKind"] = item[kFileItemContextSourceKindKey];
        }
        [out addObject:row];
    }
    return out;
}

#pragma mark - Sidebar surface (Projects + Unfiled)

// Terminal-node rows; injects "editing" when a row's id matches
// sidebarEditingNodeIdentifier, so both a Project's nested items and the
// top-level Unfiled list can flip into inline-rename mode.
- (NSArray<NSDictionary *> *)sidebarNormalizedItems:(NSArray<NSDictionary *> *)items {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (NSDictionary *item in items) {
        if (![item isKindOfClass:NSDictionary.class]) {
            continue;
        }
        if (self.sidebarEditingNodeIdentifier.length &&
            [item[@"id"] isEqual:self.sidebarEditingNodeIdentifier]) {
            NSMutableDictionary *row = [item mutableCopy];
            row[@"editing"] = @YES;
            [out addObject:row];
        } else {
            [out addObject:item];
        }
    }
    return out;
}

- (NSArray<NSDictionary *> *)sidebarAllNodeRows {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    void (^collect)(NSArray *) = ^(NSArray *items) {
        if (![items isKindOfClass:NSArray.class]) {
            return;
        }
        for (NSDictionary *item in items) {
            if ([item isKindOfClass:NSDictionary.class]) {
                [out addObject:item];
            }
        }
    };
    for (NSDictionary *project in self.sidebarProjectItems) {
        if ([project isKindOfClass:NSDictionary.class]) {
            collect(project[@"items"]);
        }
    }
    collect(self.sidebarUnfiledItems);
    return out;
}

- (NSArray<NSDictionary *> *)sidebarDerivedOperators {
    NSArray<NSDictionary *> *rows = [self sidebarAllNodeRows];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    NSDictionary *active = nil;
    for (NSDictionary *item in rows) {
        if ([item[@"active"] boolValue]) {
            active = item;
            break;
        }
    }
    if (active) {
        NSMutableDictionary *you = [active mutableCopy];
        you[@"title"] = @"You";
        you[@"kind"] = @"you";
        [out addObject:you];
    }
    for (NSDictionary *item in rows) {
        if (![item[@"kind"] isEqualToString:@"agent"]) {
            continue;
        }
        if (active && [item[@"id"] isEqual:active[@"id"]]) {
            continue;
        }
        [out addObject:item];
    }
    return out;
}

- (void)sidebarCollectScriptItems:(NSArray<iTermScriptItem *> *)items
                             into:(NSMutableArray<NSDictionary *> *)out {
    for (iTermScriptItem *item in items) {
        if (item.isFolder) {
            [self sidebarCollectScriptItems:item.children into:out];
            continue;
        }
        if (!item.name.length) {
            continue;
        }
        [out addObject:@{
            @"id": item.path.length ? item.path : item.name,
            @"title": item.name,
            @"kind": @"script",
            @"enabled": @YES,
            @"subtitle": item.isAutoLaunchFolderItem ? @"auto-launch" : @"script",
        }];
    }
}

- (NSArray<NSDictionary *> *)sidebarDerivedPlugins {
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    iTermScriptsMenuController *scripts =
        [[[iTermApplication sharedApplication] delegate] scriptsMenuController];
    if (scripts) {
        [self sidebarCollectScriptItems:scripts.scriptItems into:out];
    }
    return out;
}

- (void)invalidateMcpInventory {
    self.mcpConnectionRows = nil;
    self.mcpInventoryIssue = nil;
    self.firecrawlConnectionState = nil;
}

// Read on demand (Settings › Plugins & MCP) and kept until Refresh or a folder change.
- (NSArray<NSDictionary *> *)sidebarMcpConnections {
    if (self.mcpConnectionRows) return self.mcpConnectionRows;

    NSMutableDictionary<NSString *, NSDictionary *> *entries = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSMutableArray<NSString *> *issues = [NSMutableArray array];
    NSString *agentDir = NSProcessInfo.processInfo.environment[@"TWIN-SPARROW_CODING_AGENT_DIR"];
    if (!agentDir.length) agentDir = [NSHomeDirectory() stringByAppendingPathComponent:@".twin-sparrow/agent"];
    agentDir = [agentDir stringByExpandingTildeInPath];
    if ([agentDir isAbsolutePath]) {
        iTermMcpMergeConfigAtPath([agentDir stringByAppendingPathComponent:@".mcp.json"],
                                 @"user", entries, order, issues);
    } else {
        [issues addObject:@"Relative user MCP directory cannot be inspected here."];
    }
    NSString *directory = [self.sidebarMcpDirectory stringByStandardizingPath];
    if (directory.length && [directory isAbsolutePath]) {
        iTermMcpMergeConfigAtPath([directory stringByAppendingPathComponent:@".mcp.json"],
                                 @"directory", entries, order, issues);
    }
    const OSStatus keychain = iTermFirecrawlKeychainStatus();
    self.firecrawlConnectionState = keychain == errSecSuccess ? @"saved"
        : keychain == errSecItemNotFound ? @"missing" : @"unavailable";
    if (!entries[@"firecrawl"]) {
        entries[@"firecrawl"] = @{ @"id": @"firecrawl", @"title": @"firecrawl",
                                  @"scope": @"setup", @"state": @"setup" };
        [order addObject:@"firecrawl"];
    }
    NSMutableArray<NSDictionary *> *rows = [NSMutableArray arrayWithCapacity:order.count];
    for (NSString *name in order) {
        NSDictionary *entry = entries[name];
        if ([name isEqualToString:@"firecrawl"]) {
            NSMutableDictionary *firecrawl = [entry mutableCopy];
            firecrawl[@"credential"] = self.firecrawlConnectionState;
            [rows addObject:firecrawl];
        } else {
            [rows addObject:entry];
        }
    }
    self.mcpInventoryIssue = [issues componentsJoinedByString:@" · "];
    self.mcpConnectionRows = rows;
    return self.mcpConnectionRows;
}

- (void)showFirecrawlConnectionError:(NSString *)message {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Firecrawl connection not changed";
    alert.informativeText = message;
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}

- (void)editFirecrawlConnection {
    const BOOL saved = iTermFirecrawlKeychainStatus() == errSecSuccess;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = saved ? @"Manage Firecrawl credential" : @"Add Firecrawl credential";
    alert.informativeText = @"Paste the raw API key, without Bearer. It is stored in macOS Keychain and used by new Twin-Sparrow sessions. This is not a script plugin.";
    [alert addButtonWithTitle:saved ? @"Replace Key" : @"Save Key"];
    if (saved) [alert addButtonWithTitle:@"Remove Key"];
    [alert addButtonWithTitle:@"Cancel"];
    NSSecureTextField *field = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(0, 0, 360, 26)];
    field.placeholderString = @"Raw Firecrawl API key";
    alert.accessoryView = field;
    const NSModalResponse choice = [alert runModal];
    if (saved && choice == NSAlertSecondButtonReturn) {
        const OSStatus status = SecItemDelete((__bridge CFDictionaryRef)iTermFirecrawlKeychainQuery());
        if (status != errSecSuccess && status != errSecItemNotFound) {
            [self showFirecrawlConnectionError:@"Keychain could not remove the credential. Check that your login Keychain is unlocked."];
        }
        [self invalidateMcpInventory];
        [self pushSidebarState];
        return;
    }
    if (choice != NSAlertFirstButtonReturn) return;
    NSString *rawKey = field.stringValue ?: @"";
    if (!rawKey.length || [rawKey hasPrefix:@"Bearer "] ||
        [rawKey rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) {
        [self showFirecrawlConnectionError:@"Enter only the raw API key, without spaces, line breaks, or Bearer."];
        return;
    }
    NSData *data = [rawKey dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length || data.length > 4096) {
        [self showFirecrawlConnectionError:@"The API key must be nonempty and at most 4096 bytes."];
        return;
    }
    const OSStatus status = iTermFirecrawlKeychainSave(data);
    if (status != errSecSuccess) {
        [self showFirecrawlConnectionError:@"Keychain could not save the credential. Check that your login Keychain is unlocked."];
    }
    [self invalidateMcpInventory];
    [self pushSidebarState];
}

- (void)selectSidebarFacet:(NSString *)facet {
    if (![facet isEqualToString:@"workspace"] &&
        ![facet isEqualToString:@"operator"]) {
        return;
    }
    [[iTermUserDefaults userDefaults] setObject:facet forKey:kAurelianRailFacetKey];
    [self pushSidebarState];
}

- (NSString *)sidebarSelectedFacet {
    return iTermSidebarCurrentFacet();
}

// Every tab event (a title, an icon, output starting or stopping) asks for a
// push, and several callers ask per event. Pushes coalesce into one per
// run-loop turn, at most ten a second, and an unchanged state is not resent:
// each push serialises every row and wakes the web page.
static const CFTimeInterval kSidebarPushMinimumInterval = 0.1;

- (void)pushSidebarState {
    if (self.sidebarPushScheduled) {
        return;
    }
    self.sidebarPushScheduled = YES;
    const CFTimeInterval since = CACurrentMediaTime() - self.lastSidebarPushTime;
    const CFTimeInterval delay = MAX(0, kSidebarPushMinimumInterval - since);
    __weak __typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf flushSidebarState];
    });
}

// Delivers a scheduled push now, for callers that act on the page right after.
- (void)flushSidebarState {
    if (!self.sidebarPushScheduled) {
        return;
    }
    self.sidebarPushScheduled = NO;
    self.lastSidebarPushTime = CACurrentMediaTime();
    [self pushSidebarStateNow];
}

- (void)pushSidebarStateNow {
    if (!self.filesRailReady || !self.filesWebView) {
        return;
    }
    NSMutableArray<NSDictionary *> *projects = [NSMutableArray array];
    for (NSDictionary *item in self.sidebarProjectItems) {
        if (![item isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSMutableDictionary *project = [item mutableCopy];
        project[@"items"] = [self sidebarNormalizedItems:item[@"items"]];
        if (self.sidebarEditingProjectIdentifier.length &&
            [item[@"id"] isEqual:self.sidebarEditingProjectIdentifier]) {
            project[@"editing"] = @YES;
        }
        [projects addObject:project];
    }
    NSString *workspaceName = self.sidebarWorkspaceName.length ? self.sidebarWorkspaceName
        : (self.sidebarProfileName.length ? self.sidebarProfileName : @"Aurelian");
    NSDictionary *content = @{
        @"theme": [self filesRailThemeToken],
        @"workspaceName": workspaceName,
        @"profileName": workspaceName,
        @"facet": iTermSidebarCurrentFacet(),
        @"projects": projects,
        @"unfiled": [self sidebarNormalizedItems:self.sidebarUnfiledItems],
        @"operators": [self sidebarDerivedOperators],
        @"nodesFilter": self.sidebarNodesFilter ?: @"all",
        @"emptyProjectsHint": self.sidebarEmptyProjectsHint ?: @"Add a project to keep it here.",
        @"zoom": @(iTermWorkspaceChromeScale()),
        @"hairlines": @(iTermWorkspaceChromeShowsHairlines()),
        @"rooms": self.sidebarRoomItems ?: @[],
        @"threads": self.sidebarThreadItems ?: @[],
        // What the New chat row says ⌘T does: nothing when ⌘T opens terminals.
        @"newChatShortcut": [iTermNewTabKind opensChats] ? @"⌘T" : @"",
        // While Settings is open the sidebar is its index.
        @"settings": self.sidebarSettings ?: @{},
        @"createOpen": @([self.delegate respondsToSelector:@selector(workspaceRailViewCreateVisible:)] &&
                         [self.delegate workspaceRailViewCreateVisible:self]),
    };
    if ([content isEqualToDictionary:self.lastPushedSidebarContent]) {
        return;
    }
    self.lastPushedSidebarContent = content;
    const NSUInteger revision = ++self.sidebarStateRevision;
    NSMutableDictionary *state = [content mutableCopy];
    state[@"revision"] = @(revision);
    NSError *error = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:state options:0 error:&error];
    if (!data || error) {
        return;
    }
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    // atob gives one character per byte: the bytes are decoded as UTF-8, or
    // every non-ASCII character (a room's "·", "é" in a project's name)
    // arrives as Latin-1 mojibake.
    NSString *js = [NSString stringWithFormat:
                    @"try{var s=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('%@'),function(c){return c.charCodeAt(0);})));if(window.AurelianSidebar){window.AurelianSidebar.setState(s);}}catch(e){throw e;}",
                    b64];
    [self.filesWebView evaluateJavaScript:js completionHandler:^(__unused id result, NSError *error) {
        if (error) {
            // This bridge is the sidebar's only native-to-WebKit state path.
            // Keep delivery failures visible even when debug logging is off;
            // otherwise stale editing UI can survive with no actionable trace.
            XLog(@"Sidebar state revision %@ failed: %@", @(revision), error);
        }
    }];
}

// Convert a sidebar CSS viewport rect to screen coordinates.
// Do not use JS keys x/y: WKScriptMessage promotes {x,y} to CGPoint and drops the rest.
// The page reports an order after a drag. Web input is untrusted: accept only
// a known section and a bounded list of distinct, non-empty strings.
- (void)handleSidebarReorderMessage:(NSDictionary *)msg {
    static const NSUInteger kMaxReorderIdentifiers = 500;
    NSString *section = [msg[@"section"] isKindOfClass:NSString.class] ? msg[@"section"] : @"";
    if (![section isEqualToString:@"projects"] &&
        ![section isEqualToString:@"recents"] &&
        ![section isEqualToString:@"rooms"]) {
        return;
    }
    NSArray *ids = [msg[@"ids"] isKindOfClass:NSArray.class] ? msg[@"ids"] : nil;
    if (ids.count < 2 || ids.count > kMaxReorderIdentifiers) {
        return;
    }
    NSMutableOrderedSet<NSString *> *identifiers = [NSMutableOrderedSet orderedSet];
    for (id value in ids) {
        if (![value isKindOfClass:NSString.class] || ![(NSString *)value length]) {
            return;
        }
        [identifiers addObject:value];
    }
    if (identifiers.count != ids.count) {
        return;
    }
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didReorderSidebarSection:identifiers:)]) {
        [self.delegate workspaceRailView:self didReorderSidebarSection:section identifiers:identifiers.array];
    }
}

- (NSRect)sidebarScreenRectForWebRect:(id)rectObj {
    if (!self.window || !self.filesWebView) {
        return NSZeroRect;
    }
    CGFloat cssX = 0;
    CGFloat cssY = 0;
    CGFloat cssW = 0;
    CGFloat cssH = 0;
    CGFloat cssVH = 0;
    if ([rectObj isKindOfClass:NSDictionary.class]) {
        NSDictionary *r = rectObj;
        cssX = [r[@"left"] doubleValue];
        cssY = [r[@"top"] doubleValue];
        cssW = [r[@"width"] doubleValue];
        cssH = [r[@"height"] doubleValue];
        cssVH = [r[@"innerHeight"] doubleValue];
        if (cssW <= 0) {
            cssW = [r[@"w"] doubleValue];
        }
        if (cssH <= 0) {
            cssH = [r[@"h"] doubleValue];
        }
        if (cssX == 0 && r[@"x"] != nil) {
            cssX = [r[@"x"] doubleValue];
        }
        if (cssY == 0 && r[@"top"] == nil && r[@"y"] != nil) {
            cssY = [r[@"y"] doubleValue];
        }
    } else if ([rectObj isKindOfClass:NSValue.class]) {
        const NSPoint point = ((NSValue *)rectObj).pointValue;
        cssX = point.x;
        cssY = point.y;
        cssW = 16;
        cssH = 16;
    }
    if (cssW <= 0) {
        cssW = 16;
    }
    if (cssH <= 0) {
        cssH = 16;
    }
    const CGFloat webH = cssVH > 1 ? cssVH : NSHeight(self.filesWebView.bounds);
    NSRect inWeb;
    if (self.filesWebView.isFlipped) {
        inWeb = NSMakeRect(cssX, cssY, cssW, cssH);
    } else {
        inWeb = NSMakeRect(cssX, webH - cssY - cssH, cssW, cssH);
    }
    NSRect inWindow = [self.filesWebView convertRect:inWeb toView:nil];
    NSRect inScreen = [self.window convertRectToScreen:inWindow];
    NSEvent *event = NSApp.currentEvent;
    if (event && event.window == self.window) {
        const NSPoint mouse = [self.window convertPointToScreen:event.locationInWindow];
        if (fabs(NSMidY(inScreen) - mouse.y) > 64) {
            inScreen.origin.x = mouse.x - cssW / 2.0;
            inScreen.origin.y = mouse.y - cssH / 2.0;
            inScreen.size = NSMakeSize(cssW, cssH);
        }
    }
    return inScreen;
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.name isEqualToString:@"sidebar"]) {
        return;
    }
    id body = message.body;
    if (![body isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary *msg = (NSDictionary *)body;
    NSString *action = [msg[@"action"] isKindOfClass:NSString.class] ? msg[@"action"] : @"";
    NSString *section = [msg[@"section"] isKindOfClass:NSString.class] ? msg[@"section"] : @"";
    NSString *identifier = [msg[@"id"] isKindOfClass:NSString.class] ? msg[@"id"] : @"";

    if ([action isEqualToString:@"ready"]) {
        self.filesRailReady = YES;
        self.lastPushedSidebarContent = nil;
        [self pushSidebarState];
        return;
    }
    if ([action isEqualToString:@"toggleCollapse"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestCollapse:)]) {
            [self.delegate workspaceRailViewDidRequestCollapse:self];
        }
        return;
    }
    if ([action isEqualToString:@"identityClick"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestIdentityClick:)]) {
            [self.delegate workspaceRailViewDidRequestIdentityClick:self];
        }
        return;
    }
    if ([action isEqualToString:@"profileClick"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestProfileClick:)]) {
            [self.delegate workspaceRailViewDidRequestProfileClick:self];
        }
        return;
    }
    if ([action isEqualToString:@"openSearch"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestSearch:)]) {
            [self.delegate workspaceRailViewDidRequestSearch:self];
        }
        return;
    }
    if ([action isEqualToString:@"newRoom"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewRoom:)]) {
            [self.delegate workspaceRailViewDidRequestNewRoom:self];
        }
        return;
    }
    if ([action isEqualToString:@"jumpDone"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidFinishJump:)]) {
            [self.delegate workspaceRailViewDidFinishJump:self];
        }
        return;
    }
    if ([action isEqualToString:@"newChat"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewChat:)]) {
            [self.delegate workspaceRailViewDidRequestNewChat:self];
        }
        return;
    }
    if ([action isEqualToString:@"openThread"]) {
        NSString *chatID = [msg[@"id"] isKindOfClass:NSString.class] ? msg[@"id"] : nil;
        if (chatID.length && [self.delegate respondsToSelector:@selector(workspaceRailView:didRequestOpenThread:)]) {
            [self.delegate workspaceRailView:self didRequestOpenThread:chatID];
        }
        return;
    }
    if ([action isEqualToString:@"openCreate"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestCreate:)]) {
            [self.delegate workspaceRailViewDidRequestCreate:self];
        }
        return;
    }
    if ([action isEqualToString:@"toggleFiles"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestToggleFiles:)]) {
            [self.delegate workspaceRailViewDidRequestToggleFiles:self];
        }
        return;
    }
    if ([action isEqualToString:@"setFacet"]) {
        NSString *facet = [msg[@"facet"] isKindOfClass:NSString.class] ? msg[@"facet"] : @"";
        if ([facet isEqualToString:@"workspace"] ||
            [facet isEqualToString:@"operator"]) {
            [[iTermUserDefaults userDefaults] setObject:facet forKey:kAurelianRailFacetKey];
        }
        return;
    }
    if ([action isEqualToString:@"settingsShowPage"]) {
        // The index asks; the host checks the page is one of Settings' own.
        NSString *page = [msg[@"page"] isKindOfClass:NSString.class] ? msg[@"page"] : @"";
        if (page.length && page.length <= 300) {
            [self.settingsDelegate workspaceRailView:self didRequestSettingsPage:page];
        }
        return;
    }
    if ([action isEqualToString:@"settingsSearch"]) {
        NSString *query = [msg[@"query"] isKindOfClass:NSString.class] ? msg[@"query"] : @"";
        if (query.length > 200) {
            query = [query substringToIndex:200];
        }
        [self.settingsDelegate workspaceRailView:self didSearchSettings:query];
        return;
    }
    if ([action isEqualToString:@"settingsClose"]) {
        [self.settingsDelegate workspaceRailViewDidRequestSettingsClose:self];
        return;
    }
    if ([action isEqualToString:@"primaryAction"]) {
        // Only "newSession" for now — present the existing New menu, anchored at
        // the reported row rect (replaces the removed native + button).
        [self presentNewMenuAtScreenRect:[self sidebarScreenRectForWebRect:msg[@"rect"]]];
        return;
    }
    if ([action isEqualToString:@"addProject"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestAddProjectMenuAtScreenRect:)]) {
            [self.delegate workspaceRailView:self
        didRequestAddProjectMenuAtScreenRect:[self sidebarScreenRectForWebRect:msg[@"rect"]]];
        }
        return;
    }
    if ([action isEqualToString:@"projectPrimaryAction"]) {
        // A project header's own "+". Let the delegate point session creation
        // at this project BEFORE presenting the (unmodified) New menu, so
        // whichever kind gets picked auto-joins this specific project.
        if (identifier.length &&
            [self.delegate respondsToSelector:@selector(workspaceRailViewWillPresentNewMenuForProjectWithIdentifier:)]) {
            [self.delegate workspaceRailViewWillPresentNewMenuForProjectWithIdentifier:identifier];
        }
        [self presentNewMenuAtScreenRect:[self sidebarScreenRectForWebRect:msg[@"rect"]]];
        return;
    }
    if ([action isEqualToString:@"toggleProjectCollapse"]) {
        if (identifier.length &&
            [self.delegate respondsToSelector:@selector(workspaceRailView:didRequestToggleProjectCollapse:)]) {
            [self.delegate workspaceRailView:self didRequestToggleProjectCollapse:identifier];
        }
        return;
    }
    if ([action isEqualToString:@"reorderSidebar"]) {
        [self handleSidebarReorderMessage:msg];
        return;
    }
    if ([action isEqualToString:@"rowClick"]) {
        if (identifier.length &&
            [self.delegate respondsToSelector:@selector(workspaceRailView:didClickSidebarRowInSection:identifier:)]) {
            [self.delegate workspaceRailView:self didClickSidebarRowInSection:section identifier:identifier];
        }
        return;
    }
    if ([action isEqualToString:@"rowMenu"]) {
        if (identifier.length &&
            [self.delegate respondsToSelector:@selector(workspaceRailView:didRequestSidebarMenuInSection:identifier:screenRect:)]) {
            [self.delegate workspaceRailView:self
              didRequestSidebarMenuInSection:section
                                  identifier:identifier
                                  screenRect:[self sidebarScreenRectForWebRect:msg[@"rect"]]];
        }
        return;
    }
    const BOOL renameAndCreateSession = [action isEqualToString:@"renameCommitAndNewSession"];
    if ([action isEqualToString:@"renameCommit"] || renameAndCreateSession) {
        if (renameAndCreateSession) {
            self.sidebarRenameShortcutPending = NO;
        }
        NSString *title = [msg[@"title"] isKindOfClass:NSString.class] ? msg[@"title"] : @"";
        // Clear editing without invoking the property setters' intermediate
        // bridge push. The delegate updates the authoritative model first, so
        // every subsequent push publishes a coherent post-rename snapshot.
        if ([section isEqualToString:@"project"]) {
            _sidebarEditingProjectIdentifier = nil;
        } else {
            _sidebarEditingNodeIdentifier = nil;
        }
        if (identifier.length &&
            [self.delegate respondsToSelector:@selector(workspaceRailView:didCommitSidebarRename:inSection:newTitle:)]) {
            [self.delegate workspaceRailView:self didCommitSidebarRename:identifier inSection:section newTitle:title];
        }
        [self pushSidebarState];
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidFinishSidebarRename:)]) {
            [self.delegate workspaceRailViewDidFinishSidebarRename:self];
        }
        if (renameAndCreateSession &&
            [self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewSessionShortcut:)]) {
            [self.delegate workspaceRailViewDidRequestNewSessionShortcut:self];
        }
        return;
    }
    if ([action isEqualToString:@"renameCancel"]) {
        if ([section isEqualToString:@"project"]) {
            _sidebarEditingProjectIdentifier = nil;
        } else {
            _sidebarEditingNodeIdentifier = nil;
        }
        [self pushSidebarState];
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidFinishSidebarRename:)]) {
            [self.delegate workspaceRailViewDidFinishSidebarRename:self];
        }
        return;
    }
    if ([action isEqualToString:@"newSessionShortcut"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewSessionShortcut:)]) {
            [self.delegate workspaceRailViewDidRequestNewSessionShortcut:self];
        }
        return;
    }
    if ([action isEqualToString:@"nodesFilter"]) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestNodesFilterMenuAtScreenRect:)]) {
            [self.delegate workspaceRailView:self
         didRequestNodesFilterMenuAtScreenRect:[self sidebarScreenRectForWebRect:msg[@"rect"]]];
        }
        return;
    }
    // searchChanged is handled entirely client-side (filtering); nothing to do.
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    self.filesRailReady = YES;
    self.lastPushedSidebarContent = nil;
    [self pushSidebarState];
}

- (void)setWorkspaces:(NSArray<iTermWorkspace *> *)workspaces {
    _workspaces = [workspaces copy] ?: @[];
}

- (void)setBranches:(NSArray<iTermWorkspaceBranchItem *> *)branches {
    _branches = [branches copy] ?: @[];
}

- (void)setSelectedWorkspaceIdentifier:(NSString *)selectedWorkspaceIdentifier {
    _selectedWorkspaceIdentifier = [selectedWorkspaceIdentifier copy];
}

- (void)setSelectedBranchIdentifier:(NSString *)selectedBranchIdentifier {
    _selectedBranchIdentifier = [selectedBranchIdentifier copy];
}

- (void)setFileItems:(NSArray<NSDictionary *> *)fileItems {
    _fileItems = [fileItems copy] ?: @[];
}

- (void)setOpenEditorItems:(NSArray<NSDictionary *> *)openEditorItems {
    _openEditorItems = [openEditorItems copy] ?: @[];
}

- (void)setSelectedFilePath:(NSString *)selectedFilePath {
    _selectedFilePath = [selectedFilePath copy];
}

- (void)setEmptyDetail:(NSString *)emptyDetail {
    _emptyDetail = [emptyDetail copy];
}

- (void)setContentTopInset:(CGFloat)contentTopInset {
    if (_contentTopInset == contentTopInset) {
        return;
    }
    _contentTopInset = contentTopInset;
    [self updateSidebarWebViewFrame];
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)setSidebarProjectItems:(NSArray<NSDictionary *> *)sidebarProjectItems {
    _sidebarProjectItems = [sidebarProjectItems copy] ?: @[];
    [self pushSidebarState];
}

- (void)setSidebarUnfiledItems:(NSArray<NSDictionary *> *)sidebarUnfiledItems {
    _sidebarUnfiledItems = [sidebarUnfiledItems copy] ?: @[];
    [self pushSidebarState];
}

- (void)setSidebarNodesFilter:(NSString *)sidebarNodesFilter {
    _sidebarNodesFilter = [sidebarNodesFilter copy] ?: @"all";
    [self pushSidebarState];
}

- (void)setSidebarEmptyProjectsHint:(NSString *)sidebarEmptyProjectsHint {
    _sidebarEmptyProjectsHint = [sidebarEmptyProjectsHint copy];
    [self pushSidebarState];
}

- (void)setSidebarEditingProjectIdentifier:(NSString *)sidebarEditingProjectIdentifier {
    _sidebarEditingProjectIdentifier = [sidebarEditingProjectIdentifier copy];
    [self pushSidebarState];
}

- (void)setSidebarEditingNodeIdentifier:(NSString *)sidebarEditingNodeIdentifier {
    _sidebarEditingNodeIdentifier = [sidebarEditingNodeIdentifier copy];
    [self pushSidebarState];
}

- (void)setSidebarProfileName:(NSString *)sidebarProfileName {
    _sidebarProfileName = [sidebarProfileName copy];
    [self pushSidebarState];
}

- (void)setSidebarWorkspaceName:(NSString *)sidebarWorkspaceName {
    _sidebarWorkspaceName = [sidebarWorkspaceName copy];
    [self pushSidebarState];
}

- (void)setSidebarMcpDirectory:(NSString *)sidebarMcpDirectory {
    NSString *directory = [[sidebarMcpDirectory stringByExpandingTildeInPath] stringByStandardizingPath];
    if ((_sidebarMcpDirectory == nil && directory == nil) ||
        [_sidebarMcpDirectory isEqualToString:directory]) return;
    _sidebarMcpDirectory = [directory copy];
    [self invalidateMcpInventory];
    [self pushSidebarState];
}

- (void)setSidebarProjectItems:(NSArray<NSDictionary *> *)projectItems
                 unfiledItems:(NSArray<NSDictionary *> *)unfiledItems
                  nodesFilter:(NSString *)nodesFilter
                  profileName:(NSString *)profileName {
    _sidebarProjectItems = [projectItems copy] ?: @[];
    _sidebarUnfiledItems = [unfiledItems copy] ?: @[];
    _sidebarNodesFilter = [nodesFilter copy] ?: @"all";
    _sidebarProfileName = [profileName copy];
    if (!_sidebarWorkspaceName.length) {
        _sidebarWorkspaceName = [profileName copy];
    }
    [self pushSidebarState];
}

- (void)reloadData {
    [self pushSidebarState];
    [self setNeedsDisplay:YES];
}

- (void)focusSidebarRenameField {
    if (!self.filesWebView) {
        return;
    }
    // Menu dismissal often leaves the terminal session as first responder.
    // Push focus into the rail webview, then focus the inline rename input,
    // which the pending state push (editing: YES) has to render first.
    [self flushSidebarState];
    NSWindow *window = self.window;
    if (window) {
        [window makeFirstResponder:self.filesWebView];
    }
    // Two-step: immediate attempt + short delayed retry after menu teardown.
    void (^focusJS)(void) = ^{
        NSString *js =
            @"try{"
             "var el=document.querySelector('input.rename');"
             "if(el){el.focus();el.select();}"
             "}catch(e){}";
        [self.filesWebView evaluateJavaScript:js completionHandler:nil];
    };
    focusJS();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), focusJS);
}

- (BOOL)commitActiveSidebarRenameAndRequestNewSession {
    const BOOL hasActiveRename = (_sidebarEditingProjectIdentifier.length > 0 ||
                                  _sidebarEditingNodeIdentifier.length > 0);
    if (!hasActiveRename) {
        return NO;
    }
    // Consume key-repeat while one bridge round-trip owns the transaction.
    if (self.sidebarRenameShortcutPending) {
        return YES;
    }
    self.sidebarRenameShortcutPending = YES;
    NSString *js =
        @"Boolean(window.AurelianSidebar && "
         "window.AurelianSidebar.commitActiveRenameAndNewSession && "
         "window.AurelianSidebar.commitActiveRenameAndNewSession())";
    __weak __typeof(self) weakSelf = self;
    [self.filesWebView evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || (!error && [result respondsToSelector:@selector(boolValue)] && [result boolValue])) {
            return;
        }
        // If the web process cannot supply the draft, do not leave the UI in a
        // permanent edit transaction or drop the requested New Tab. This rare
        // fallback cancels the inaccessible draft and preserves canonical motion.
        XLog(@"Sidebar Command-T rename handoff failed: %@", error ?: @"no active web rename");
        strongSelf.sidebarRenameShortcutPending = NO;
        strongSelf->_sidebarEditingProjectIdentifier = nil;
        strongSelf->_sidebarEditingNodeIdentifier = nil;
        [strongSelf pushSidebarState];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailViewDidFinishSidebarRename:)]) {
            [strongSelf.delegate workspaceRailViewDidFinishSidebarRename:strongSelf];
        }
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailViewDidRequestNewSessionShortcut:)]) {
            [strongSelf.delegate workspaceRailViewDidRequestNewSessionShortcut:strongSelf];
        }
    }];
    return YES;
}

- (NSDictionary *)sectionHeaderItemWithTitle:(NSString *)title
                                  sectionKey:(NSString *)sectionKey
                                    expanded:(BOOL)expanded {
    return @{
        kFileItemNameKey: title ?: @"",
        kFileItemPathKey: @"",
        kFileItemIsDirectoryKey: @NO,
        kFileItemDepthKey: @0,
        kFileItemExpandedKey: @(expanded),
        kFileItemInertKey: @NO, // clickable to toggle
        kFileItemSectionHeaderKey: @YES,
        kFileItemSectionKey: sectionKey ?: @"",
    };
}

- (void)rebuildRows {
    // Rendering lives in the TypeScript surface (WKWebView); the sidebar
    // state push carries everything it shows.
}

- (void)fileRowDidClick:(iTermFilesRailRow *)sender {
    // Legacy path kept for context-menu proxy only.
    if (sender.inert || !sender.path.length) {
        return;
    }
    self.selectedFilePath = sender.path;
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didClickFileWithPath:isDirectory:)]) {
        [self.delegate workspaceRailView:self didClickFileWithPath:sender.path isDirectory:sender.directory];
    }
}

- (NSMenu *)filesRailRow:(iTermFilesRailRow *)row menuForEvent:(NSEvent *)event {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@""];
    if (!row.directory && row.path.length) {
        NSMenuItem *openItem = [[NSMenuItem alloc] initWithTitle:@"Open" action:@selector(openFileFromMenu:) keyEquivalent:@""];
        openItem.target = self;
        openItem.representedObject = row.path;
        [menu addItem:openItem];
    }
    if (row.path.length) {
        NSMenuItem *promote = [[NSMenuItem alloc] initWithTitle:@"Promote to Canvas" action:@selector(menuActionPromote:) keyEquivalent:@""];
        promote.target = self;
        promote.representedObject = row.path;
        [menu addItem:promote];
        [menu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *reveal = [[NSMenuItem alloc] initWithTitle:@"Reveal in Finder" action:@selector(revealFromMenu:) keyEquivalent:@""];
        reveal.target = self;
        reveal.representedObject = row.path;
        [menu addItem:reveal];
        NSMenuItem *copyPath = [[NSMenuItem alloc] initWithTitle:@"Copy Path" action:@selector(copyPathFromMenu:) keyEquivalent:@""];
        copyPath.target = self;
        copyPath.representedObject = row.path;
        [menu addItem:copyPath];
        NSMenuItem *insert = [[NSMenuItem alloc] initWithTitle:@"Insert Path" action:@selector(menuActionInsertPath:) keyEquivalent:@""];
        insert.target = self;
        insert.representedObject = row.path;
        [menu addItem:insert];
    }
    return menu;
}

- (void)openFileFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    if (path.length) {
        [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:path]];
    }
}

- (void)revealFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    if (path.length) {
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:path]]];
    }
}

- (void)copyPathFromMenu:(NSMenuItem *)sender {
    NSString *path = sender.representedObject;
    if (!path.length) {
        return;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    [pb setString:path forType:NSPasteboardTypeString];
}

- (void)menuActionPromote:(NSMenuItem *)sender {
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestMenuAction:path:isDirectory:)]) {
        [self.delegate workspaceRailView:self
                   didRequestMenuAction:@"newCanvasArtifact"
                                   path:sender.representedObject ?: @""
                            isDirectory:NO];
    }
}

- (void)menuActionInsertPath:(NSMenuItem *)sender {
    if ([self.delegate respondsToSelector:@selector(workspaceRailView:didRequestMenuAction:path:isDirectory:)]) {
        [self.delegate workspaceRailView:self
                   didRequestMenuAction:@"insertPath"
                                   path:sender.representedObject ?: @""
                            isDirectory:NO];
    }
}

- (NSRect)headerFrame {
    return NSMakeRect(0, self.contentTopInset, NSWidth(self.bounds), iTermWorkspaceRailHeaderHeight);
}

- (NSRect)newMenuButtonFrame {
    NSRect header = [self headerFrame];
    const CGFloat size = 20;
    return NSMakeRect(NSWidth(self.bounds) - iTermWorkspaceRailHorizontalPadding - size,
                      NSMinY(header) + floor((NSHeight(header) - size) / 2.0),
                      size,
                      size);
}

- (NSRect)footerIconFrameAtTrailingIndex:(NSInteger)index {
    const CGFloat size = iTermWorkspaceChromeSize(iTermWorkspaceRailSettingsButtonHeight);
    const CGFloat gap = 2;
    const CGFloat x = NSWidth(self.bounds)
        - iTermWorkspaceRailSettingsButtonHorizontalMargin
        - size
        - (CGFloat)index * (size + gap);
    return NSMakeRect(x,
                      NSHeight(self.bounds) - iTermWorkspaceRailSettingsButtonBottomMargin - size,
                      size,
                      size);
}

- (NSRect)voiceButtonFrame {
    return [self footerIconFrameAtTrailingIndex:0];
}

- (NSRect)settingsButtonFrame {
    return [self footerIconFrameAtTrailingIndex:1];
}

- (NSRect)scrollContentFrame {
    const CGFloat top = NSMaxY([self headerFrame]) + 4;
    const CGFloat bottom = NSMinY([self settingsButtonFrame]) - 8;
    return NSMakeRect(0, top, NSWidth(self.bounds), MAX(0, bottom - top));
}

- (void)updateSidebarWebViewFrame {
    // Keep WebKit's viewport synchronous with the native rail. Root-terminal
    // relayouts such as ⌘T and live rail resizing can run while AppKit has
    // autoresizesSubviews disabled, so waiting for a deferred -layout pass
    // temporarily leaves the web content at the old dimensions.
    const CGFloat top = self.contentTopInset;
    const CGFloat bottom = NSMinY([self settingsButtonFrame]) - 8;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.filesWebView.frame = NSMakeRect(0,
                                        top,
                                        NSWidth(self.bounds),
                                        MAX(0, bottom - top));
    // WKWebView is a nested layer-backed hierarchy. A frame assignment updates
    // its AppKit shell immediately but can leave the CSS viewport on the prior
    // dimensions until a later transaction; force that nested layout now so
    // flex children anchored to the top and bottom cannot temporarily collide.
    [self.filesWebView setNeedsLayout:YES];
    [self.filesWebView layoutSubtreeIfNeeded];
    [CATransaction commit];
}

- (void)setFrameSize:(NSSize)newSize {
    const BOOL sizeChanged = !NSEqualSizes(self.frame.size, newSize);
    [super setFrameSize:newSize];
    [self updateSidebarWebViewFrame];
    if (sizeChanged) {
        // Settings and its separator are drawn from current bounds rather than
        // represented by a child view. Explicitly invalidate the newly exposed
        // fullscreen region so stale backing-store content cannot survive.
        [self setNeedsDisplay:YES];
    }
}

- (void)layout {
    [super layout];
    // Web content owns the rail above the native, bottom-anchored Settings
    // control. Keep their boundary exact on every AppKit layout pass.
    [self updateSidebarWebViewFrame];
    [self removeAllToolTips];
    [self addToolTipRect:[self settingsButtonFrame] owner:self userData:NULL];
    [self addToolTipRect:[self voiceButtonFrame] owner:self userData:NULL];
}

- (NSString *)view:(NSView *)view stringForToolTip:(NSToolTipTag)tag point:(NSPoint)point userData:(void *)data {
    (void)view;
    (void)tag;
    (void)data;
    if (NSPointInRect(point, [self settingsButtonFrame])) {
        return @"Appearance";
    }
    if (NSPointInRect(point, [self voiceButtonFrame])) {
        return @"Voice";
    }
    return nil;
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    [iTermWorkspaceChromeBackgroundColorForView(self, iTermWorkspaceAlphaForBaseAlpha(self, lightTheme ? 0.98 : 1.0)) setFill];
    NSRectFill(self.bounds);

    if (iTermWorkspaceChromeShowsHairlines()) {
        const CGFloat scale = MAX(1, self.window.backingScaleFactor);
        const CGFloat hairlineWidth = 1.0 / scale;
        NSColor *seamColor = lightTheme ? [NSColor colorWithCalibratedWhite:0 alpha:0.060]
                                        : [NSColor colorWithCalibratedRed:54.0 / 255.0 green:52.0 / 255.0 blue:47.0 / 255.0 alpha:0.46];
        [seamColor setFill];
        NSRectFill(NSMakeRect(NSMaxX(self.bounds) - hairlineWidth, 0, hairlineWidth, NSHeight(self.bounds)));

        // The line above Settings, which is native, bottom-anchored chrome.
        // Keeping it outside WebKit prevents an intrinsic-height sidebar
        // document from pushing it below the visible rail during fullscreen
        // and live-resize transitions.
        const CGFloat separatorY = NSMinY([self settingsButtonFrame]) - 7;
        NSRectFill(NSMakeRect(0, separatorY, NSWidth(self.bounds), hairlineWidth));
    }
    [self drawSettingsButton];
}

- (void)drawNewMenuButtonLightTheme:(BOOL)lightTheme {
    // Monochrome instrument control — same ink family as Settings (Hara / shibui).
    NSRect frame = [self newMenuButtonFrame];
    NSColor *fill = lightTheme
        ? [NSColor colorWithCalibratedWhite:0 alpha:0.045]
        : [NSColor colorWithCalibratedWhite:1 alpha:0.055];
    [fill setFill];
    [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:4 yRadius:4] fill];
    NSColor *hairline = lightTheme
        ? [NSColor colorWithCalibratedWhite:0 alpha:0.08]
        : [NSColor colorWithCalibratedWhite:1 alpha:0.08];
    [hairline setStroke];
    NSBezierPath *stroke = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame, 0.5, 0.5) xRadius:4 yRadius:4];
    stroke.lineWidth = 1.0 / MAX(1, self.window.backingScaleFactor);
    [stroke stroke];

    NSImage *image = [NSImage imageWithSystemSymbolName:@"plus" accessibilityDescription:@"New"];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:iTermWorkspaceChromeSize(11)
                                                                                                weight:NSFontWeightMedium
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    NSColor *plusColor = lightTheme
        ? [NSColor colorWithCalibratedWhite:0.24 alpha:0.68]
        : [NSColor colorWithCalibratedWhite:1 alpha:0.58];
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

- (void)drawFooterSymbolNamed:(NSString *)symbolName
                  description:(NSString *)description
                      inFrame:(NSRect)buttonFrame
                        color:(NSColor *)contentColor {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:description];
    const CGFloat mark = iTermWorkspaceChromeSize(12);
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:mark
                                                                                                weight:NSFontWeightLight
                                                                                                 scale:NSImageSymbolScaleSmall];
    image = [image imageWithSymbolConfiguration:configuration] ?: image;
    if (!image) {
        return;
    }
    iTermTintedImage *tintedImage = [[iTermTintedImage alloc] initWithImage:image];
    NSRect iconFrame = NSMakeRect(NSMidX(buttonFrame) - mark / 2.0,
                                  NSMidY(buttonFrame) - mark / 2.0,
                                  mark,
                                  mark);
    [[tintedImage imageTintedWithColor:contentColor size:iconFrame.size] drawInRect:iconFrame
                                                                           fromRect:NSZeroRect
                                                                          operation:NSCompositingOperationSourceOver
                                                                           fraction:1
                                                                     respectFlipped:YES
                                                                              hints:nil];
}

- (void)drawSettingsButton {
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSColor *contentColor = lightTheme
        ? [NSColor colorWithCalibratedWhite:0.24 alpha:0.62]
        : [NSColor colorWithCalibratedWhite:1 alpha:0.52];
    [self drawFooterSymbolNamed:@"gearshape"
                    description:@"Appearance"
                        inFrame:[self settingsButtonFrame]
                          color:contentColor];
    [self drawFooterSymbolNamed:@"waveform"
                    description:@"Voice"
                        inFrame:[self voiceButtonFrame]
                          color:contentColor];
}

#pragma mark - New menu

- (void)toggleNewMenu {
    if (self.menuHostWindow) {
        [self dismissNewMenu];
    } else {
        [self presentNewMenu];
    }
}

- (void)presentNewMenuAtScreenRect:(NSRect)screenRect {
    self.sidebarNewMenuAnchorScreenRect = screenRect;
    self.sidebarNewMenuHasAnchor = !NSIsEmptyRect(screenRect);
    [self toggleNewMenu];
}

- (void)repositionNewMenuWindow {
    if (!self.menuHostWindow || !self.window) {
        return;
    }
    NSSize size = self.menuHostWindow.frame.size;
    NSRect anchorInScreen;
    if (self.sidebarNewMenuHasAnchor && !NSIsEmptyRect(self.sidebarNewMenuAnchorScreenRect)) {
        anchorInScreen = self.sidebarNewMenuAnchorScreenRect;
    } else {
        NSRect buttonInWindow = [self convertRect:[self newMenuButtonFrame] toView:nil];
        anchorInScreen = [self.window convertRectToScreen:buttonInWindow];
    }
    const CGFloat gap = 4;
    NSRect parent = self.window.frame;
    CGFloat x = NSMinX(anchorInScreen);
    CGFloat y = NSMinY(anchorInScreen) - size.height - gap;
    if (y < NSMinY(parent) + gap) {
        y = NSMaxY(anchorInScreen) + gap;
    }
    if (x + size.width > NSMaxX(parent) - gap) {
        x = NSMaxX(parent) - size.width - gap;
    }
    if (x < NSMinX(parent) + gap) {
        x = NSMinX(parent) + gap;
    }
    [self.menuHostWindow setFrameOrigin:NSMakePoint(x, y)];
}

- (void)presentNewMenu {
    [self dismissNewMenu];
    const BOOL lightTheme = iTermWorkspaceChromeUsesLightThemeForView(self);
    NSArray<NSDictionary *> *directories = @[];
    if ([self.delegate respondsToSelector:@selector(workspaceRailViewSuggestedLaunchDirectories:)]) {
        directories = [self.delegate workspaceRailViewSuggestedLaunchDirectories:self] ?: @[];
    }
    iTermWorkspaceNewMenuView *menuView = [[iTermWorkspaceNewMenuView alloc] initWithLightTheme:lightTheme
                                                                                    directories:directories];
    __weak __typeof(self) weakSelf = self;
    menuView.onPickKind = ^(iTermWorkspaceBranchKind kind) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf dismissNewMenu];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailView:didRequestNewBranchOfKind:)]) {
            [strongSelf.delegate workspaceRailView:strongSelf didRequestNewBranchOfKind:kind];
        }
    };
    menuView.onPickShellDirectory = ^(NSString *directory) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf dismissNewMenu];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailView:didRequestNewShellInDirectory:)]) {
            [strongSelf.delegate workspaceRailView:strongSelf didRequestNewShellInDirectory:directory];
        }
    };
    menuView.onPickChat = ^(NSString *agent, NSString *directory) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf dismissNewMenu];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailView:didRequestNewChatWithAgent:inDirectory:)]) {
            [strongSelf.delegate workspaceRailView:strongSelf didRequestNewChatWithAgent:agent inDirectory:directory];
        }
    };
    menuView.onPickAgent = ^(NSString *agentID, NSString *directory) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        [strongSelf dismissNewMenu];
        if ([strongSelf.delegate respondsToSelector:@selector(workspaceRailView:didRequestNewAgentWithIdentifier:inDirectory:)]) {
            [strongSelf.delegate workspaceRailView:strongSelf
                 didRequestNewAgentWithIdentifier:agentID
                                      inDirectory:directory];
        }
    };
    menuView.onRequestResize = ^(NSSize size) {
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf.menuHostWindow) {
            return;
        }
        NSRect frame = strongSelf.menuHostWindow.frame;
        frame.size = size;
        [strongSelf.menuHostWindow setFrame:frame display:YES];
        [strongSelf repositionNewMenuWindow];
    };

    const NSSize size = menuView.frame.size;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, size.width, size.height)
                                                   styleMask:NSWindowStyleMaskBorderless
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    // Opaque instrument plate — no SaaS float shadow / glass host (japanese-design).
    window.opaque = YES;
    window.backgroundColor = NSColor.clearColor; // content view paints the solid plate
    window.hasShadow = NO;
    window.contentView = menuView;

    self.menuHostWindow = window;
    [self repositionNewMenuWindow];
    [self.window addChildWindow:window ordered:NSWindowAbove];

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
    self.sidebarNewMenuHasAnchor = NO;
    [self setNeedsDisplay:YES];
}

#pragma mark - Mouse

- (void)rightMouseDown:(NSEvent *)event {
    const NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(point, [self settingsButtonFrame])) {
        [self showWorkspaceSettingsMenu];
        return;
    }
    [super rightMouseDown:event];
}

- (void)mouseDown:(NSEvent *)event {
    const NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(point, [self settingsButtonFrame])) {
        if (event.modifierFlags & NSEventModifierFlagControl) {
            [self showWorkspaceSettingsMenu];
        } else {
            // Settings is a place (⌘,); the window's controller opens it.
            [NSApp sendAction:@selector(showWorkspaceSettings:) to:nil from:self];
        }
        return;
    }
    if (NSPointInRect(point, [self voiceButtonFrame])) {
        if ([self.delegate respondsToSelector:@selector(workspaceRailViewDidRequestVoice:)]) {
            [self.delegate workspaceRailViewDidRequestVoice:self];
        }
        return;
    }
    [super mouseDown:event];
}

#pragma mark - Settings

// The gear's right-click menu: the two settings reached for most, the whole
// window's look and App zoom. Everything else is in Settings (⌘,).
- (NSMenuItem *)workspaceLookMenuItemWithLook:(NSString *)look {
    NSString *title = iTermWorkspaceThemeIsSumi(look) ? @"Sumi"
        : ([look isEqualToString:@"light"] ? @"Light" : iTermWorkspacePairedThemeTitle(look));
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                  action:@selector(workspaceLookMenuItemDidClick:)
                                           keyEquivalent:@""];
    item.target = self;
    item.representedObject = look;
    item.state = [iTermWorkspaceSettingsWindowLook() isEqualToString:look] ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}

- (void)workspaceLookMenuItemDidClick:(NSMenuItem *)sender {
    if ([sender.representedObject isKindOfClass:NSString.class]) {
        iTermWorkspaceSettingsSetWindowLook(sender.representedObject);
    }
}

- (NSMenuItem *)workspaceChromeZoomMenuItem {
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 260, 54)];
    NSTextField *label = [NSTextField newLabelStyledTextField];
    label.frame = NSMakeRect(14, 31, 154, 17);
    label.stringValue = @"App zoom";
    label.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    [view addSubview:label];
    NSTextField *valueLabel = [NSTextField newLabelStyledTextField];
    valueLabel.frame = NSMakeRect(206, 31, 42, 17);
    valueLabel.alignment = NSTextAlignmentRight;
    valueLabel.stringValue = [NSString stringWithFormat:@"%.0f%%", iTermWorkspaceChromeZoomPercent()];
    valueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    valueLabel.textColor = NSColor.secondaryLabelColor;
    valueLabel.tag = 1;
    [view addSubview:valueLabel];
    NSSlider *slider = [[NSSlider alloc] initWithFrame:NSMakeRect(12, 7, 236, 22)];
    slider.minValue = 80;
    slider.maxValue = 140;
    slider.doubleValue = iTermWorkspaceChromeZoomPercent();
    slider.continuous = YES;
    slider.target = self;
    slider.action = @selector(workspaceChromeZoomSliderDidChange:);
    [view addSubview:slider];
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@"App zoom" action:nil keyEquivalent:@""];
    item.view = view;
    return item;
}

- (void)workspaceChromeZoomSliderDidChange:(NSSlider *)sender {
    iTermWorkspaceSetChromeZoomPercent(sender.doubleValue);
    for (NSView *subview in sender.superview.subviews) {
        if ([subview isKindOfClass:NSTextField.class] && subview.tag == 1) {
            ((NSTextField *)subview).stringValue = [NSString stringWithFormat:@"%.0f%%", iTermWorkspaceChromeZoomPercent()];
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
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Settings"];
    [menu addItem:[self workspaceSettingsSectionItemWithTitle:@"Theme"]];
    for (NSString *look in iTermWorkspaceSettingsWindowLooks()) {
        [menu addItem:[self workspaceLookMenuItemWithLook:look]];
    }
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItem:[self workspaceChromeZoomMenuItem]];
    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *settings = [[NSMenuItem alloc] initWithTitle:@"Settings…"
                                                      action:@selector(showWorkspaceSettings:)
                                               keyEquivalent:@","];
    settings.target = nil;
    [menu addItem:settings];
    return menu;
}

- (void)popUpWorkspaceSettingsMenuWithEvent:(NSEvent *)event {
    [NSMenu popUpContextMenu:[self workspaceSettingsMenu] withEvent:event forView:self];
}

- (void)showWorkspaceSettingsMenu {
    NSRect buttonFrame = [self settingsButtonFrame];
    [[self workspaceSettingsMenu] popUpMenuPositioningItem:nil
                                                atLocation:NSMakePoint(NSMinX(buttonFrame), NSMinY(buttonFrame))
                                                    inView:self];
}

- (void)showWorkspaceSettingsMenuFromView:(NSView *)view {
    if (!view) {
        [self showWorkspaceSettingsMenu];
        return;
    }
    [[self workspaceSettingsMenu] popUpMenuPositioningItem:nil
                                                atLocation:NSMakePoint(0, 0)
                                                    inView:view];
}

#pragma mark - Settings (plan 2026-12-15, Phase 3)

- (void)setSidebarSettings:(NSDictionary *)sidebarSettings {
    if ((!_sidebarSettings && !sidebarSettings) || [_sidebarSettings isEqualToDictionary:sidebarSettings]) {
        return;
    }
    _sidebarSettings = [sidebarSettings copy];
    [self pushSidebarState];
}

- (void)focusSidebarSettingsSearch {
    [self flushSidebarState];
    [self.window makeFirstResponder:self.filesWebView];
    [self.filesWebView evaluateJavaScript:@"window.AurelianSidebar && window.AurelianSidebar.focusSettingsSearch()"
                        completionHandler:nil];
}

- (void)focusSidebarJump {
    [self flushSidebarState];
    [self.window makeFirstResponder:self.filesWebView];
    [self.filesWebView evaluateJavaScript:@"window.AurelianSidebar && window.AurelianSidebar.focusJump()"
                        completionHandler:nil];
}

- (NSArray<NSDictionary *> *)settingsMcpConnections {
    return [self sidebarMcpConnections];
}

- (NSString *)settingsMcpIssue {
    [self sidebarMcpConnections];
    return self.mcpInventoryIssue ?: @"";
}

- (BOOL)settingsMcpDirectoryAvailable {
    return self.sidebarMcpDirectory.length > 0;
}

- (NSString *)settingsMcpDirectory {
    return self.sidebarMcpDirectory.length ? self.sidebarMcpDirectory : nil;
}

- (NSArray<NSDictionary *> *)settingsScriptPlugins {
    return [self sidebarDerivedPlugins];
}

- (void)settingsRefreshMcpConnections {
    [self invalidateMcpInventory];
}

- (void)settingsEditFirecrawlConnection {
    [self editFirecrawlConnection];
}

- (void)settingsRunScriptAtPath:(NSString *)path {
    // Only a script the inventory lists, by its own path.
    for (NSDictionary *plugin in [self sidebarDerivedPlugins]) {
        if ([plugin[@"id"] isEqual:path] && [plugin[@"kind"] isEqual:@"script"]) {
            [[[[iTermApplication sharedApplication] delegate] scriptsMenuController] launchScriptWithAbsolutePath:path
                                                                                                         arguments:@[]
                                                                                                explicitUserAction:YES];
            return;
        }
    }
}

@end

#pragma mark - Settings access (iTermWorkspaceSettingsAccess.h)

// The Settings page reaches the menu's own functions through these, so every
// value keeps one owner and one set of rules.

NSArray<NSString *> *iTermWorkspaceSettingsAppearanceThemes(void) {
    return [@[ iTermWorkspaceThemeSumi,
               iTermWorkspaceChromeThemeAuto,
               iTermWorkspaceChromeThemeLight,
               iTermWorkspaceChromeThemeDark,
               iTermWorkspaceChromeThemeMaterialLight,
               iTermWorkspaceChromeThemeMaterialDark ] arrayByAddingObjectsFromArray:iTermWorkspacePairedThemeNames()];
}

NSString *iTermWorkspaceSettingsAppearanceTheme(void) {
    return iTermWorkspaceChromeCurrentTheme();
}

void iTermWorkspaceSettingsSetAppearanceTheme(NSString *theme) {
    iTermWorkspaceChromeSetCurrentTheme(theme);
}

NSString *iTermWorkspaceSettingsPageTheme(void) {
    return iTermWorkspacePageThemeToken(iTermWorkspaceChromeCurrentTheme(), iTermWorkspaceChromeUsesLightThemeForView(nil));
}

// Sumi first: the default.
NSArray<NSString *> *iTermWorkspaceSettingsWindowLooks(void) {
    return [@[ iTermWorkspaceThemeSumi, @"light" ] arrayByAddingObjectsFromArray:iTermWorkspacePairedThemeNames()];
}

// As the menu's check: a look is current only while the sidebar and the
// terminal both show it.
NSString *iTermWorkspaceSettingsWindowLook(void) {
    NSString *appearance = iTermWorkspaceChromeCurrentTheme();
    NSString *terminal = iTermWorkspaceMainViewCurrentTheme();
    if (iTermWorkspaceThemeIsSumi(appearance) && [terminal isEqualToString:iTermWorkspaceMainViewThemePaper]) {
        return iTermWorkspaceThemeSumi;
    }
    if ([appearance isEqualToString:iTermWorkspaceChromeThemeMaterialLight] &&
        [terminal isEqualToString:iTermWorkspaceMainViewThemeWhite]) {
        return @"light";
    }
    if (iTermWorkspaceThemeIsPaired(appearance) && [terminal isEqualToString:appearance]) {
        return appearance;
    }
    return @"";
}

// Light is Material Light with the terminal matching it (White), set the way a
// paired theme is: both keys, one change notification.
void iTermWorkspaceSettingsSetWindowLook(NSString *look) {
    if (iTermWorkspaceThemeIsPaired(look)) {
        iTermWorkspaceSetPairedTheme(look);
        return;
    }
    if (![look isEqualToString:@"light"] && !iTermWorkspaceThemeIsSumi(look)) {
        return;
    }
    // Sumi is itself with its terminal on paper; Light is Material Light with White.
    [[iTermUserDefaults userDefaults] setObject:(iTermWorkspaceThemeIsSumi(look) ? iTermWorkspaceThemeSumi : iTermWorkspaceChromeThemeMaterialLight)
                                            forKey:iTermWorkspaceChromeThemePreferenceKey];
    [[iTermUserDefaults userDefaults] setObject:iTermWorkspaceMainViewThemeMatchAppearance
                                            forKey:iTermWorkspaceMainViewThemePreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceChromeThemeDidChangeNotification object:nil];
}

NSArray<NSString *> *iTermWorkspaceSettingsMainViewThemes(void) {
    return [@[ iTermWorkspaceMainViewThemeMatchAppearance,
               iTermWorkspaceMainViewThemePaper,
               iTermWorkspaceMainViewThemeWhite,
               iTermWorkspaceMainViewThemePorcelain,
               iTermWorkspaceMainViewThemeMercury,
               iTermWorkspaceMainViewThemeSilver,
               iTermWorkspaceMainViewThemeTungsten,
               iTermWorkspaceMainViewThemeBlack ] arrayByAddingObjectsFromArray:iTermWorkspacePairedThemeNames()];
}

NSString *iTermWorkspaceSettingsMainViewTheme(void) {
    return iTermWorkspaceMainViewThemeChoice();
}

void iTermWorkspaceSettingsSetMainViewTheme(NSString *theme) {
    iTermWorkspaceMainViewSetCurrentTheme(theme);
}

NSArray<NSString *> *iTermWorkspaceSettingsTerminalFonts(void) {
    return iTermWorkspaceTerminalFontChoices();
}

NSString *iTermWorkspaceSettingsTerminalFont(void) {
    return iTermWorkspaceTerminalFontFamily();
}

void iTermWorkspaceSettingsSetTerminalFont(NSString *name) {
    iTermWorkspaceSetTerminalFontFamily(name);
}

NSString *iTermWorkspaceSettingsCursorStyle(void) {
    return iTermWorkspaceCursorStyleCurrent();
}

void iTermWorkspaceSettingsSetCursorStyle(NSString *style) {
    iTermWorkspaceSetCurrentCursorStyle(style);
}

NSInteger iTermWorkspaceSettingsScrollLines(void) {
    return iTermWorkspaceScrollLines();
}

void iTermWorkspaceSettingsSetScrollLines(NSInteger lines) {
    iTermWorkspaceSetScrollLines(lines);
}
