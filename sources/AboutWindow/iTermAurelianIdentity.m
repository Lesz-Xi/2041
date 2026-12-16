//
//  iTermAurelianIdentity.m
//  2O41
//

#import "iTermAurelianIdentity.h"

static NSString *const kRepositoryURL = @"https://github.com/Lesz-Xi/2041";
static NSString *const kIssuesURL = @"https://github.com/Lesz-Xi/2041/issues";
static NSString *const kLicenseURL = @"https://www.gnu.org/licenses/old-licenses/gpl-2.0.html";
static NSString *const kDescription = @"A workspace terminal for long-running agent work.";

#pragma mark - Build info

@implementation iTermAurelianBuildInfo

+ (NSDictionary *)info {
    return NSBundle.mainBundle.infoDictionary ?: @{};
}

+ (NSString *)appName {
    NSString *name = [self info][@"CFBundleName"];
    return [name isKindOfClass:NSString.class] && name.length ? name : @"2O41";
}

+ (nullable NSString *)commit {
    NSString *commit = [self info][@"AurelianBuildCommit"];
    return [commit isKindOfClass:NSString.class] && commit.length ? commit : nil;
}

+ (BOOL)hasLocalChanges {
    id value = [self info][@"AurelianBuildHasLocalChanges"];
    return [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

+ (nullable NSDate *)buildDate {
    NSString *string = [self info][@"AurelianBuildDate"];
    if (![string isKindOfClass:NSString.class]) {
        return nil;
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd";
    return [formatter dateFromString:string];
}

+ (NSString *)buildLine {
    NSString *commit = [self commit];
    NSMutableString *line = commit ? [NSMutableString stringWithFormat:@"Built from %@", commit]
                                   : [NSMutableString stringWithString:@"Built from source"];
    if (commit && [self hasLocalChanges]) {
        [line appendString:@" with local changes"];
    }
    NSDate *date = [self buildDate];
    if (date) {
        [line appendFormat:@" · %@", [NSDateFormatter localizedStringFromDate:date
                                                                         dateStyle:NSDateFormatterMediumStyle
                                                                         timeStyle:NSDateFormatterNoStyle]];
    }
    return line;
}

+ (NSString *)upstreamVersion {
    // CFBundleShortVersionString is iTerm2's own (e.g. "3.7.dev"); keep the
    // numeric release and drop the channel suffix.
    NSString *version = [self info][@"CFBundleShortVersionString"];
    if (![version isKindOfClass:NSString.class]) {
        return @"";
    }
    NSMutableArray<NSString *> *numeric = [NSMutableArray array];
    NSCharacterSet *nonDigits = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
    for (NSString *part in [version componentsSeparatedByString:@"."]) {
        if (!part.length || [part rangeOfCharacterFromSet:nonDigits].location != NSNotFound || numeric.count == 2) {
            break;
        }
        [numeric addObject:part];
    }
    return numeric.count ? [numeric componentsJoinedByString:@"."] : version;
}

@end

#pragma mark - Shared pieces

// A borderless window that closes on Escape, for the About card and the
// Field Guide.
@interface iTermAurelianCardWindow : NSWindow
@end

@implementation iTermAurelianCardWindow

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (void)cancelOperation:(id)sender {
    [self performClose:sender];
}

@end

@interface iTermAurelianLinkButton : NSButton
@property(nonatomic, strong) NSURL *url;
@end

@implementation iTermAurelianLinkButton

- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}

- (void)openURL:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:self.url];
}

@end

static NSTextField *iTermAurelianLabel(NSString *string, NSFont *font, NSColor *color) {
    NSTextField *label = [NSTextField wrappingLabelWithString:string];
    label.font = font;
    label.textColor = color;
    label.selectable = NO;
    return label;
}

static NSButton *iTermAurelianLink(NSString *title, NSURL *url, CGFloat size) {
    iTermAurelianLinkButton *button = [[iTermAurelianLinkButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    [button setButtonType:NSButtonTypeMomentaryChange];
    button.url = url;
    button.target = button;
    button.action = @selector(openURL:);
    button.attributedTitle = [[NSAttributedString alloc] initWithString:title
                                                             attributes:@{ NSFontAttributeName: [NSFont systemFontOfSize:size],
                                                                           NSForegroundColorAttributeName: NSColor.linkColor }];
    button.toolTip = url.isFileURL ? url.lastPathComponent : url.absoluteString;
    return button;
}

static NSStackView *iTermAurelianRow(NSArray<NSView *> *views, CGFloat size) {
    NSMutableArray<NSView *> *row = [NSMutableArray array];
    for (NSView *view in views) {
        if (row.count) {
            [row addObject:iTermAurelianLabel(@"·", [NSFont systemFontOfSize:size], NSColor.tertiaryLabelColor)];
        }
        [row addObject:view];
    }
    NSStackView *stack = [NSStackView stackViewWithViews:row];
    stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    stack.spacing = 5;
    return stack;
}

static iTermAurelianCardWindow *iTermAurelianMakeWindow(NSString *title, NSStackView *stack, NSEdgeInsets insets) {
    iTermAurelianCardWindow *window =
        [[iTermAurelianCardWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                   styleMask:(NSWindowStyleMaskTitled |
                                                              NSWindowStyleMaskClosable |
                                                              NSWindowStyleMaskFullSizeContentView)
                                                     backing:NSBackingStoreBuffered
                                                       defer:YES];
    window.title = title;
    window.titleVisibility = NSWindowTitleHidden;
    window.titlebarAppearsTransparent = YES;
    window.movableByWindowBackground = YES;
    window.releasedWhenClosed = NO;
    [window standardWindowButton:NSWindowMiniaturizeButton].hidden = YES;
    [window standardWindowButton:NSWindowZoomButton].hidden = YES;

    NSView *content = [[NSView alloc] initWithFrame:NSZeroRect];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:insets.top],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:insets.left],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-insets.right],
        [stack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-insets.bottom],
    ]];
    window.contentView = content;
    [window setContentSize:content.fittingSize];
    [window center];
    return window;
}

#pragma mark - About

@implementation iTermAurelianAboutWindowController

+ (instancetype)sharedInstance {
    static iTermAurelianAboutWindowController *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    // Wide enough that the description and the credit each sit on one line.
    static const CGFloat kWidth = 320;
    NSString *name = iTermAurelianBuildInfo.appName;

    NSImageView *icon = [NSImageView imageViewWithImage:NSApp.applicationIconImage];
    [NSLayoutConstraint activateConstraints:@[ [icon.widthAnchor constraintEqualToConstant:96],
                                               [icon.heightAnchor constraintEqualToConstant:96] ]];
    NSTextField *title = iTermAurelianLabel(name, [NSFont systemFontOfSize:20 weight:NSFontWeightSemibold], NSColor.labelColor);
    NSTextField *build = iTermAurelianLabel(iTermAurelianBuildInfo.buildLine,
                                            [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular],
                                            NSColor.secondaryLabelColor);
    build.selectable = YES;
    NSTextField *summary = iTermAurelianLabel(kDescription, [NSFont systemFontOfSize:13], NSColor.secondaryLabelColor);
    summary.alignment = NSTextAlignmentCenter;
    summary.preferredMaxLayoutWidth = kWidth;
    [summary.widthAnchor constraintEqualToConstant:kWidth].active = YES;
    NSStackView *links = iTermAurelianRow(@[ iTermAurelianLink(@"Repository", [NSURL URLWithString:kRepositoryURL], 13),
                                             iTermAurelianLink(@"Report an Issue", [NSURL URLWithString:kIssuesURL], 13) ], 13);

    NSBox *rule = [[NSBox alloc] initWithFrame:NSZeroRect];
    rule.boxType = NSBoxSeparator;
    [rule.widthAnchor constraintEqualToConstant:kWidth].active = YES;

    // The one place 2O41 names where it comes from: iTerm2's copyright and
    // license travel with the code (GPL v2).
    NSString *lineage = [NSString stringWithFormat:@"Based on iTerm2 %@ by George Nachman and contributors.",
                         iTermAurelianBuildInfo.upstreamVersion];
    NSTextField *credit = iTermAurelianLabel(lineage, [NSFont systemFontOfSize:11], NSColor.secondaryLabelColor);
    credit.alignment = NSTextAlignmentCenter;
    credit.preferredMaxLayoutWidth = kWidth;
    [credit.widthAnchor constraintEqualToConstant:kWidth].active = YES;
    NSMutableArray<NSView *> *licenseLinks = [NSMutableArray arrayWithObject:iTermAurelianLink(@"GNU GPL v2", [NSURL URLWithString:kLicenseURL], 11)];
    NSURL *thirdParty = [NSBundle.mainBundle URLForResource:@"Licenses" withExtension:@"txt"];
    if (thirdParty) {
        [licenseLinks addObject:iTermAurelianLink(@"Third-Party Licenses", thirdParty, 11)];
    }

    NSStackView *stack = [NSStackView stackViewWithViews:@[ icon, title, build, summary, links, rule, credit,
                                                            iTermAurelianRow(licenseLinks, 11) ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeCenterX;
    stack.spacing = 4;
    [stack setCustomSpacing:12 afterView:icon];
    [stack setCustomSpacing:14 afterView:build];
    [stack setCustomSpacing:10 afterView:summary];
    [stack setCustomSpacing:18 afterView:links];
    [stack setCustomSpacing:14 afterView:rule];

    NSString *windowTitle = [NSString stringWithFormat:@"About %@", name];
    return [super initWithWindow:iTermAurelianMakeWindow(windowTitle, stack, NSEdgeInsetsMake(36, 30, 22, 30))];
}

@end

#pragma mark - Field Guide

// One gesture 2O41 adds and what it does. tests/aurelian_identity_test.mjs ties
// every entry to the code that implements it, so the guide cannot outlive a
// gesture.
static NSArray<NSString *> *iTermFieldGuideEntry(NSString *gesture, NSString *meaning) {
    return @[ gesture, meaning ];
}

static NSArray *iTermFieldGuideSections(void) {
    return @[
        @[ @"Workspace", @[
            iTermFieldGuideEntry(@"⌘B", @"Show or hide the sidebar."),
            iTermFieldGuideEntry(@"⌃⌘S", @"Show or hide the sidecar."),
            iTermFieldGuideEntry(@"⌘\\", @"Show or hide Files."),
            iTermFieldGuideEntry(@"Drag a project or recent", @"Reorder the sidebar. The order is kept."),
        ] ],
        @[ @"Repository line", @[
            iTermFieldGuideEntry(@"Hover the mark", @"Show the repository name and branch."),
            iTermFieldGuideEntry(@"Click the line", @"Open the repository or the branch on its host, or copy the branch name."),
            iTermFieldGuideEntry(@"• 12   ↑ 2", @"Changed files, then commits ahead of and behind the upstream."),
        ] ],
        @[ @"Open in", @[
            iTermFieldGuideEntry(@"Click the app icon", @"Open the current folder in that app."),
            iTermFieldGuideEntry(@"Click the chevron", @"Choose the app. Nothing opens until you click the icon."),
        ] ],
        @[ @"Look", @[
            iTermFieldGuideEntry(@"⌘, › Appearance › Theme", @"Sumi, Light, Graphite or Carbon dresses the sidebar and the main view together."),
        ] ],
        @[ @"Terminal", @[
            iTermFieldGuideEntry(@"⌘-click a path or URL", @"Open it."),
        ] ],
    ];
}

@implementation iTermAurelianFieldGuideWindowController

+ (instancetype)sharedInstance {
    static iTermAurelianFieldGuideWindowController *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    static const CGFloat kGestureWidth = 156;
    static const CGFloat kMeaningWidth = 250;

    NSTextField *title = iTermAurelianLabel(@"Field Guide", [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold], NSColor.labelColor);
    NSString *intro = [NSString stringWithFormat:@"What %@ adds on top of the terminal.", iTermAurelianBuildInfo.appName];
    NSTextField *subtitle = iTermAurelianLabel(intro, [NSFont systemFontOfSize:12], NSColor.secondaryLabelColor);

    NSMutableArray<NSView *> *views = [NSMutableArray arrayWithObjects:title, subtitle, nil];
    NSMutableArray<NSView *> *sectionEnds = [NSMutableArray arrayWithObject:subtitle];
    for (NSArray *section in iTermFieldGuideSections()) {
        NSString *heading = [section[0] uppercaseString];
        NSTextField *header = iTermAurelianLabel(@"", [NSFont systemFontOfSize:10 weight:NSFontWeightSemibold], NSColor.secondaryLabelColor);
        header.attributedStringValue = [[NSAttributedString alloc] initWithString:heading
                                                                       attributes:@{ NSFontAttributeName: header.font,
                                                                                     NSForegroundColorAttributeName: NSColor.secondaryLabelColor,
                                                                                     NSKernAttributeName: @0.8 }];
        NSMutableArray<NSArray<NSView *> *> *rows = [NSMutableArray array];
        for (NSArray<NSString *> *entry in section[1]) {
            NSTextField *gesture = iTermAurelianLabel(entry[0], [NSFont systemFontOfSize:12 weight:NSFontWeightMedium], NSColor.labelColor);
            gesture.preferredMaxLayoutWidth = kGestureWidth;
            NSTextField *meaning = iTermAurelianLabel(entry[1], [NSFont systemFontOfSize:12], NSColor.secondaryLabelColor);
            meaning.preferredMaxLayoutWidth = kMeaningWidth;
            [rows addObject:@[ gesture, meaning ]];
        }
        NSGridView *grid = [NSGridView gridViewWithViews:rows];
        grid.rowSpacing = 7;
        grid.columnSpacing = 14;
        [grid columnAtIndex:0].width = kGestureWidth;
        [grid columnAtIndex:1].width = kMeaningWidth;
        [views addObject:header];
        [views addObject:grid];
        [sectionEnds addObject:grid];
    }

    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 8;
    [stack setCustomSpacing:2 afterView:title];
    for (NSView *view in sectionEnds) {
        [stack setCustomSpacing:20 afterView:view];
    }
    return [super initWithWindow:iTermAurelianMakeWindow(@"Field Guide", stack, NSEdgeInsetsMake(38, 28, 24, 28))];
}

@end
