//
//  iTermWorkspaceFileViewerView.m
//  iTerm2
//

#import "iTermWorkspaceFileViewerView.h"

#import "NSAppearance+iTerm.h"
#import "iTermWorkspaceChromeMetrics.h"

#import <PDFKit/PDFKit.h>
#import <Quartz/Quartz.h>
#import <WebKit/WebKit.h>

@interface iTermWorkspaceFileViewerMicroScroller : NSScroller
@end

@implementation iTermWorkspaceFileViewerMicroScroller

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
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    [[NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:0.28] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:thin
                                     xRadius:NSWidth(thin) / 2.0
                                     yRadius:NSWidth(thin) / 2.0] fill];
}

@end

@class iTermWorkspaceFileViewerView;

@interface iTermWorkspaceFileEditorTextView : NSTextView
@property(nonatomic, weak) iTermWorkspaceFileViewerView *owner;
@end

@interface iTermWorkspaceFileViewerView () <WKNavigationDelegate>
- (void)commitSave;
@end

static BOOL iTermFileViewerIsImageExtension(NSString *ext) {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[ @"png", @"jpg", @"jpeg", @"gif", @"webp", @"tif", @"tiff", @"bmp", @"heic", @"heif", @"icns" ]];
    });
    return [set containsObject:ext];
}

@implementation iTermWorkspaceFileViewerView {
    NSTextField *_nameLabel;
    NSButton *_previewTab;
    NSButton *_rawTab;
    NSButton *_closeButton;
    NSButton *_backButton;
    NSButton *_forwardButton;
    NSButton *_zoomOutButton;
    NSButton *_zoomInButton;
    NSButton *_fullscreenButton;
    NSImageView *_imageView;
    WKWebView *_webView;
    PDFView *_pdfView;
    QLPreviewView *_quickLookView;
    NSScrollView *_textScroll;
    NSTextView *_textView;
    NSString *_path;
    NSString *_originalText;
    BOOL _isDirty;
    BOOL _showingRaw;
    BOOL _pdfUserScaled;
    BOOL _applyingPDFScale;
    BOOL _previewExpanded;
    NSMutableArray<NSString *> *_history;
    NSInteger _historyIndex;
    NSInteger _scrollerGeneration;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _nameLabel = [self makeLabel];
        _previewTab = [self makeTextTab:@"Preview" action:@selector(showPreviewMode:)];
        _rawTab = [self makeTextTab:@"Raw" action:@selector(showRawMode:)];
        _closeButton = [self makeButton:@"✕" action:@selector(closeViewer:)];
        _closeButton.bezelStyle = NSBezelStyleInline;
        _closeButton.bordered = NO;
        _backButton = [self makeHistoryButton:@"←" action:@selector(goBack:)];
        _forwardButton = [self makeHistoryButton:@"→" action:@selector(goForward:)];
        _zoomOutButton = [self makeChromeIcon:@"minus.magnifyingglass"
                                       action:@selector(zoomOut:)
                                      tooltip:@"Zoom out"];
        _zoomInButton = [self makeChromeIcon:@"plus.magnifyingglass"
                                      action:@selector(zoomIn:)
                                     tooltip:@"Zoom in"];
        _fullscreenButton = [self makeChromeIcon:@"arrow.up.left.and.arrow.down.right"
                                          action:@selector(toggleFullscreen:)
                                         tooltip:@"Full screen"];
        _history = [NSMutableArray array];
        _historyIndex = -1;

        [self addSubview:_nameLabel];
        [self addSubview:_backButton];
        [self addSubview:_forwardButton];
        [self addSubview:_previewTab];
        [self addSubview:_rawTab];
        [self addSubview:_zoomOutButton];
        [self addSubview:_zoomInButton];
        [self addSubview:_fullscreenButton];
        [self addSubview:_closeButton];

        _imageView = [[NSImageView alloc] initWithFrame:NSZeroRect];
        _imageView.imageScaling = NSImageScaleProportionallyDown;
        _imageView.hidden = YES;
        [self addSubview:_imageView];

        _webView = [self makeWebView];
        [self addSubview:_webView];

        iTermWorkspaceFileEditorTextView *editor = [[iTermWorkspaceFileEditorTextView alloc] initWithFrame:NSZeroRect];
        editor.owner = self;
        editor.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
        editor.richText = NO;
        editor.importsGraphics = NO;
        editor.allowsUndo = YES;
        editor.automaticQuoteSubstitutionEnabled = NO;
        editor.automaticDashSubstitutionEnabled = NO;
        editor.automaticTextReplacementEnabled = NO;
        editor.automaticSpellingCorrectionEnabled = NO;
        editor.continuousSpellCheckingEnabled = NO;
        editor.smartInsertDeleteEnabled = NO;
        editor.horizontallyResizable = NO;
        editor.verticallyResizable = YES;
        editor.autoresizingMask = NSViewWidthSizable;
        editor.textContainer.widthTracksTextView = YES;
        editor.textContainer.lineFragmentPadding = 8;
        editor.textContainerInset = NSMakeSize(8, 8);
        _textView = editor;
        _textScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _textScroll.hasVerticalScroller = YES;
        _textScroll.hasHorizontalScroller = NO;
        _textScroll.autohidesScrollers = YES;
        _textScroll.borderType = NSNoBorder;
        _textScroll.drawsBackground = NO;
        _textScroll.verticalScroller = [[iTermWorkspaceFileViewerMicroScroller alloc] initWithFrame:NSZeroRect];
        _textScroll.scrollerStyle = NSScrollerStyleOverlay;
        _textScroll.documentView = _textView;
        _textScroll.hidden = YES;
        [self addSubview:_textScroll];

        _pdfView = [[PDFView alloc] initWithFrame:NSZeroRect];
        _pdfView.autoScales = NO;
        _pdfView.displayMode = kPDFDisplaySinglePageContinuous;
        _pdfView.displayDirection = kPDFDisplayDirectionVertical;
        _pdfView.pageShadowsEnabled = NO;
        _pdfView.minScaleFactor = 0.35;
        _pdfView.maxScaleFactor = 4.0;
        _pdfView.hidden = YES;
        [self addSubview:_pdfView];

        _quickLookView = [[QLPreviewView alloc] initWithFrame:NSZeroRect style:QLPreviewViewStyleCompact];
        _quickLookView.autostarts = YES;
        _quickLookView.hidden = YES;
        [self addSubview:_quickLookView];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pdfViewDidChange:)
                                                     name:PDFViewDocumentChangedNotification
                                                   object:_pdfView];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pdfViewDidChange:)
                                                     name:PDFViewScaleChangedNotification
                                                   object:_pdfView];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(pdfViewDidChange:)
                                                     name:PDFViewVisiblePagesChangedNotification
                                                   object:_pdfView];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(textDidChange:)
                                                     name:NSTextDidChangeNotification
                                                   object:_textView];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(chromeZoomDidChange:)
                                                     name:iTermWorkspaceChromeZoomDidChangeNotification
                                                   object:nil];
        [self applyChromeZoomFonts];
    }
    return self;
}

- (void)chromeZoomDidChange:(NSNotification *)notification {
    (void)notification;
    [self applyChromeZoomFonts];
    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)applyChromeZoomFonts {
    _nameLabel.font = [NSFont systemFontOfSize:iTermWorkspaceChromeSize(11) weight:NSFontWeightMedium];
    _backButton.font = [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular];
    _forwardButton.font = [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular];
}

- (NSTextField *)makeLabel {
    NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
    label.bezeled = NO;
    label.editable = NO;
    label.drawsBackground = NO;
    label.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    label.lineBreakMode = NSLineBreakByTruncatingMiddle;
    return label;
}

- (NSButton *)makeButton:(NSString *)title action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bezelStyle = NSBezelStyleRounded;
    button.title = title;
    button.target = self;
    button.action = action;
    button.font = [NSFont systemFontOfSize:11];
    return button;
}

- (NSButton *)makeTextTab:(NSString *)title action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.title = title;
    button.target = self;
    button.action = action;
    return button;
}

- (NSButton *)makeChromeIcon:(NSString *)symbol action:(SEL)action tooltip:(NSString *)tooltip {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.bezelStyle = NSBezelStyleInline;
    button.imagePosition = NSImageOnly;
    button.refusesFirstResponder = YES;
    button.target = self;
    button.action = action;
    button.toolTip = tooltip;
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tooltip];
    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightMedium];
    button.image = [image imageWithSymbolConfiguration:config];
    button.contentTintColor = [NSColor secondaryLabelColor];
    return button;
}

- (NSButton *)makeHistoryButton:(NSString *)title action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
    button.bordered = NO;
    button.title = title;
    button.target = self;
    button.action = action;
    button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightRegular];
    button.refusesFirstResponder = YES;
    button.toolTip = [title isEqualToString:@"←"] ? @"Back" : @"Forward";
    return button;
}

- (WKWebView *)makeWebView {
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    WKUserScript *thinScroll = [[WKUserScript alloc] initWithSource:
        @"document.documentElement.style.setProperty('scrollbar-width','thin');"
        @"var s=document.createElement('style');s.textContent='::-webkit-scrollbar{width:6px;height:6px}::-webkit-scrollbar-thumb{background:rgba(255,255,255,.22);border-radius:3px}::-webkit-scrollbar-track{background:transparent}';"
        @"document.documentElement.appendChild(s);"
                                                        injectionTime:WKUserScriptInjectionTimeAtDocumentEnd
                                                     forMainFrameOnly:YES];
    [config.userContentController addUserScript:thinScroll];
    WKWebView *web = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:config];
    web.navigationDelegate = self;
    web.allowsBackForwardNavigationGestures = YES;
    web.hidden = YES;
    return web;
}

- (void)rebuildWebView {
    NSRect frame = _webView.frame;
    [_webView stopLoading];
    _webView.navigationDelegate = nil;
    [_webView removeFromSuperview];
    _webView = [self makeWebView];
    _webView.frame = frame;
    [self addSubview:_webView positioned:NSWindowAbove relativeTo:_imageView];
}

- (void)styleModeTab:(NSButton *)button selected:(BOOL)selected {
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    NSColor *color = selected
        ? [NSColor colorWithCalibratedWhite:(light ? 0.12 : 0.92) alpha:0.92]
        : [NSColor colorWithCalibratedWhite:(light ? 0.30 : 0.62) alpha:0.72];
    button.attributedTitle = [[NSAttributedString alloc] initWithString:button.title ?: @""
                                                             attributes:@{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:iTermWorkspaceChromeSize(9) weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: color,
        NSKernAttributeName: @0.8,
    }];
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (NSString *)path { return _path; }
- (BOOL)isDirty { return _isDirty; }

- (void)layout {
    [super layout];
    const CGFloat barH = iTermWorkspaceChromeSize(32);
    const CGFloat mid = NSWidth(self.bounds) * 0.5;
    const CGFloat btn = iTermWorkspaceChromeSize(18);
    _backButton.frame = NSMakeRect(mid - btn - 2, iTermWorkspaceChromeSize(6), btn, btn);
    _forwardButton.frame = NSMakeRect(mid + 2, iTermWorkspaceChromeSize(6), btn, btn);
    const BOOL pdfChrome = [self isPDF] && !_showingRaw;
    const CGFloat icon = iTermWorkspaceChromeSize(22);
    const CGFloat tabY = iTermWorkspaceChromeSize(7);
    CGFloat right = NSWidth(self.bounds) - iTermWorkspaceChromeSize(8);
    _closeButton.frame = NSMakeRect(right - iTermWorkspaceChromeSize(24), iTermWorkspaceChromeSize(4), iTermWorkspaceChromeSize(24), iTermWorkspaceChromeSize(24));
    right -= iTermWorkspaceChromeSize(28);
    _fullscreenButton.frame = NSMakeRect(right - icon, iTermWorkspaceChromeSize(5), icon, icon);
    right -= icon + 2;
    _zoomInButton.hidden = !pdfChrome;
    _zoomOutButton.hidden = !pdfChrome;
    if (pdfChrome) {
        _zoomInButton.frame = NSMakeRect(right - icon, iTermWorkspaceChromeSize(5), icon, icon);
        right -= icon + 2;
        _zoomOutButton.frame = NSMakeRect(right - icon, iTermWorkspaceChromeSize(5), icon, icon);
        right -= icon + 6;
    }
    _rawTab.frame = NSMakeRect(right - iTermWorkspaceChromeSize(36), tabY, iTermWorkspaceChromeSize(36), iTermWorkspaceChromeSize(16));
    right -= iTermWorkspaceChromeSize(40);
    _previewTab.frame = NSMakeRect(right - iTermWorkspaceChromeSize(58), tabY, iTermWorkspaceChromeSize(58), iTermWorkspaceChromeSize(16));
    _nameLabel.frame = NSMakeRect(12, iTermWorkspaceChromeSize(8), MAX(48, mid - 36), iTermWorkspaceChromeSize(16));
    [self styleModeTab:_previewTab selected:!_showingRaw];
    [self styleModeTab:_rawTab selected:_showingRaw];
    [self updateHistoryButtons];
    [self refreshFullscreenButton];
    NSRect body = NSMakeRect(0, barH, NSWidth(self.bounds), MAX(0, NSHeight(self.bounds) - barH));
    _imageView.frame = NSInsetRect(body, 12, 12);
    _webView.frame = body;
    _pdfView.frame = body;
    _quickLookView.frame = body;
    if (!_pdfView.hidden) {
        [self applyDefaultPDFScaleIfNeeded];
        [self applyMicroScrollersToPDFView];
    }
    if (!_quickLookView.hidden) {
        [self applyMicroScrollersToView:_quickLookView];
    }
    _textScroll.frame = body;
    const CGFloat editorW = MAX(1, NSWidth(_textScroll.contentView.bounds));
    _textView.minSize = NSMakeSize(0, NSHeight(body));
    _textView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    _textView.horizontallyResizable = NO;
    _textView.verticallyResizable = YES;
    _textView.textContainer.widthTracksTextView = YES;
    _textView.textContainer.containerSize = NSMakeSize(editorW, CGFLOAT_MAX);
    _textView.frame = NSMakeRect(0, 0, editorW, MAX(NSHeight(body), _textView.frame.size.height));
}

- (void)drawRect:(NSRect)dirtyRect {
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    [[NSColor colorWithCalibratedWhite:(light ? 0.97 : 0.10) alpha:1] setFill];
    NSRectFill(self.bounds);
    [[NSColor colorWithCalibratedWhite:(light ? 0 : 1) alpha:(light ? 0.10 : 0.12)] setStroke];
    NSBezierPath *line = [NSBezierPath bezierPath];
    const CGFloat barY = iTermWorkspaceChromeSize(32);
    [line moveToPoint:NSMakePoint(0, barY)];
    [line lineToPoint:NSMakePoint(NSWidth(self.bounds), barY)];
    line.lineWidth = 1;
    [line stroke];
}

- (void)openPath:(NSString *)path {
    if (_isDirty && ![self commitIfDirtyOrCancel]) {
        return;
    }
    const BOOL replacing = _path.length && ![_path isEqualToString:path];
    if (replacing) {
        [_history removeAllObjects];
        _historyIndex = -1;
        [self rebuildWebView];
        _pdfView.document = nil;
        _quickLookView.previewItem = nil;
        _imageView.image = nil;
    }
    [self recordHistoryPath:path];
    [self loadPath:path];
}

- (void)loadPath:(NSString *)path {
    _path = [path copy];
    _originalText = nil;
    _isDirty = NO;
    _showingRaw = NO;
    _nameLabel.stringValue = _path.lastPathComponent ?: @"";
    [self showPreview];
    [self refreshName];
    [self updateHistoryButtons];
}

- (void)reset {
    _scrollerGeneration += 1;
    [_history removeAllObjects];
    _historyIndex = -1;
    _path = nil;
    _originalText = nil;
    _isDirty = NO;
    _showingRaw = NO;
    _pdfUserScaled = NO;
    [self rebuildWebView];
    _pdfView.document = nil;
    _quickLookView.previewItem = nil;
    _imageView.image = nil;
    _webView.hidden = YES;
    _pdfView.hidden = YES;
    _quickLookView.hidden = YES;
    _imageView.hidden = YES;
    _textScroll.hidden = YES;
    _nameLabel.stringValue = @"";
    [self updateHistoryButtons];
}

- (void)recordHistoryPath:(NSString *)path {
    if (!path.length) {
        return;
    }
    if (_historyIndex >= 0 &&
        _historyIndex < (NSInteger)_history.count &&
        [_history[_historyIndex] isEqualToString:path]) {
        return;
    }
    if (_historyIndex + 1 < (NSInteger)_history.count) {
        [_history removeObjectsInRange:NSMakeRange((NSUInteger)_historyIndex + 1,
                                                   _history.count - (NSUInteger)_historyIndex - 1)];
    }
    [_history addObject:path];
    if (_history.count > 32) {
        [_history removeObjectAtIndex:0];
    }
    _historyIndex = (NSInteger)_history.count - 1;
}

- (void)goBack:(id)sender {
    (void)sender;
    if ([self webPreviewIsShowing] && _webView.canGoBack) {
        [_webView goBack];
        return;
    }
    if (_historyIndex <= 0) {
        return;
    }
    if (_isDirty && ![self commitIfDirtyOrCancel]) {
        return;
    }
    _historyIndex -= 1;
    [self loadPath:_history[_historyIndex]];
}

- (void)goForward:(id)sender {
    (void)sender;
    if ([self webPreviewIsShowing] && _webView.canGoForward) {
        [_webView goForward];
        return;
    }
    if (_historyIndex + 1 >= (NSInteger)_history.count) {
        return;
    }
    if (_isDirty && ![self commitIfDirtyOrCancel]) {
        return;
    }
    _historyIndex += 1;
    [self loadPath:_history[_historyIndex]];
}

- (void)updateHistoryButtons {
    const BOOL webBack = [self webPreviewIsShowing] && _webView.canGoBack;
    const BOOL webForward = [self webPreviewIsShowing] && _webView.canGoForward;
    _backButton.enabled = webBack || _historyIndex > 0;
    _forwardButton.enabled = webForward || (_historyIndex + 1 < (NSInteger)_history.count);
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    NSColor *on = [NSColor colorWithCalibratedWhite:(light ? 0.12 : 0.92) alpha:0.88];
    NSColor *off = [NSColor colorWithCalibratedWhite:(light ? 0.30 : 0.62) alpha:0.38];
    _backButton.attributedTitle = [[NSAttributedString alloc] initWithString:@"←"
                                                                  attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: _backButton.enabled ? on : off,
    }];
    _forwardButton.attributedTitle = [[NSAttributedString alloc] initWithString:@"→"
                                                                     attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:iTermWorkspaceChromeSize(13) weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: _forwardButton.enabled ? on : off,
    }];
}

- (NSString *)extension {
    return _path.pathExtension.lowercaseString;
}

- (BOOL)isSVG {
    return [[self extension] isEqualToString:@"svg"];
}

- (BOOL)isHTML {
    NSString *ext = [self extension];
    return [ext isEqualToString:@"html"] || [ext isEqualToString:@"htm"];
}

- (BOOL)isRaster {
    return iTermFileViewerIsImageExtension([self extension]);
}

- (BOOL)isTextual {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[
            @"txt", @"md", @"markdown", @"json", @"yml", @"yaml", @"xml", @"css", @"js", @"ts",
            @"tsx", @"jsx", @"swift", @"m", @"h", @"c", @"cpp", @"py", @"rs", @"go", @"rb",
            @"sh", @"zsh", @"html", @"htm", @"svg", @"toml", @"ini", @"cfg", @"log"
        ]];
    });
    return [set containsObject:[self extension]] || ![self extension].length;
}

- (BOOL)isMarkdown {
    NSString *ext = [self extension];
    return [ext isEqualToString:@"md"] || [ext isEqualToString:@"markdown"];
}

- (BOOL)isPDF {
    return [[self extension] isEqualToString:@"pdf"];
}

- (BOOL)isDocumentPreview {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[ @"pdf", @"docx", @"doc", @"rtf", @"rtfd" ]];
    });
    return [set containsObject:[self extension]];
}

- (BOOL)webPreviewIsShowing {
    return !_webView.hidden && ([self isHTML] || [self isSVG] || [self isMarkdown]);
}

- (void)showPreviewMode:(id)sender {
    (void)sender;
    _showingRaw = NO;
    [self showPreview];
    [self setNeedsLayout:YES];
}

- (void)showRawMode:(id)sender {
    (void)sender;
    if ([self isRaster] || [self isDocumentPreview]) {
        return;
    }
    _showingRaw = YES;
    [self showRaw];
    [self setNeedsLayout:YES];
}

- (void)showPreview {
    _imageView.hidden = YES;
    _webView.hidden = YES;
    _pdfView.hidden = YES;
    _quickLookView.hidden = YES;
    _textScroll.hidden = YES;
    _rawTab.enabled = !([self isRaster] || [self isDocumentPreview]);
    [self updateHistoryButtons];
    if ([self isDocumentPreview] || [self isRaster]) {
        [self rebuildWebView];
    }
    if ([self isPDF]) {
        const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
        _pdfView.backgroundColor = [NSColor colorWithCalibratedWhite:(light ? 0.97 : 0.10) alpha:1];
        _pdfView.autoScales = NO;
        _pdfUserScaled = NO;
        _pdfView.document = [[PDFDocument alloc] initWithURL:[NSURL fileURLWithPath:_path]];
        [_pdfView layoutDocumentView];
        _pdfView.hidden = NO;
        [self applyDefaultPDFScaleIfNeeded];
        [self applyMicroScrollersToPDFView];
        [self scheduleMicroScrollersForView:_pdfView];
        [self setNeedsLayout:YES];
        return;
    }
    if ([self isDocumentPreview]) {
        _quickLookView.previewItem = [NSURL fileURLWithPath:_path];
        _quickLookView.hidden = NO;
        [self scheduleMicroScrollersForView:_quickLookView];
        return;
    }
    if ([self isRaster]) {
        _imageView.image = [[NSImage alloc] initWithContentsOfFile:_path];
        _imageView.hidden = NO;
        return;
    }
    if ([self isMarkdown]) {
        NSString *source = nil;
        if (_isDirty) {
            source = _textView.string ?: @"";
        } else if (_originalText) {
            source = _originalText;
        } else {
            source = [NSString stringWithContentsOfFile:_path encoding:NSUTF8StringEncoding error:nil] ?: @"";
            _originalText = [source copy];
        }
        [_webView loadHTMLString:[self renderedMarkdownHTML:source] baseURL:[NSURL fileURLWithPath:_path.stringByDeletingLastPathComponent isDirectory:YES]];
        _webView.hidden = NO;
        return;
    }
    if ([self isSVG] || [self isHTML]) {
        NSURL *fileURL = [NSURL fileURLWithPath:_path];
        [_webView loadFileURL:fileURL allowingReadAccessToURL:fileURL.URLByDeletingLastPathComponent];
        _webView.hidden = NO;
        return;
    }
    [self loadTextIntoEditorEditable:NO];
    _textScroll.hidden = NO;
}

- (void)showRaw {
    _imageView.hidden = YES;
    _webView.hidden = YES;
    _pdfView.hidden = YES;
    _quickLookView.hidden = YES;
    const BOOL editable = [self isTextual] || [self isMarkdown] || [self isSVG] || [self isHTML];
    [self loadTextIntoEditorEditable:editable];
    _textScroll.hidden = NO;
    [self updateHistoryButtons];
    if (editable && self.window) {
        [self.window makeFirstResponder:_textView];
    }
}

- (NSString *)renderedMarkdownHTML:(NSString *)source {
    NSString *escaped = [[source stringByReplacingOccurrencesOfString:@"&" withString:@"&amp;"]
                         stringByReplacingOccurrencesOfString:@"<" withString:@"&lt;"];
    escaped = [escaped stringByReplacingOccurrencesOfString:@">" withString:@"&gt;"];
    NSMutableString *html = [escaped mutableCopy];
    NSRegularExpression *code = [NSRegularExpression regularExpressionWithPattern:@"```([\\s\\S]*?)```" options:0 error:nil];
    html = [[code stringByReplacingMatchesInString:html options:0 range:NSMakeRange(0, html.length) withTemplate:@"<pre><code>$1</code></pre>"] mutableCopy];
    NSRegularExpression *heading = [NSRegularExpression regularExpressionWithPattern:@"(?m)^(#{1,6})\\s+(.+)$" options:0 error:nil];
    [heading enumerateMatchesInString:html options:0 range:NSMakeRange(0, html.length) usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags flags, BOOL *stop) {
        (void)flags; (void)stop;
    }];
    NSArray<NSString *> *lines = [html componentsSeparatedByString:@"\n"];
    NSMutableString *body = [NSMutableString string];
    BOOL inList = NO;
    for (NSString *line in lines) {
        if ([line hasPrefix:@"<pre>"]) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendFormat:@"%@\n", line];
            continue;
        }
        NSRange hRange = [line rangeOfString:@"^#{1,6} " options:NSRegularExpressionSearch];
        if ([line hasPrefix:@"### "]) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendFormat:@"<h3>%@</h3>\n", [line substringFromIndex:4]];
        } else if ([line hasPrefix:@"## "]) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendFormat:@"<h2>%@</h2>\n", [line substringFromIndex:3]];
        } else if ([line hasPrefix:@"# "]) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendFormat:@"<h1>%@</h1>\n", [line substringFromIndex:2]];
        } else if ([line hasPrefix:@"- "] || [line hasPrefix:@"* "]) {
            if (!inList) { [body appendString:@"<ul>"]; inList = YES; }
            [body appendFormat:@"<li>%@</li>\n", [line substringFromIndex:2]];
        } else if ([line hasPrefix:@"---"]) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendString:@"<hr/>\n"];
        } else if (line.length == 0) {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            [body appendString:@"<p></p>\n"];
        } else {
            if (inList) { [body appendString:@"</ul>"]; inList = NO; }
            NSString *p = line;
            p = [p stringByReplacingOccurrencesOfString:@"`([^`]+)`" withString:@"<code>$1</code>" options:NSRegularExpressionSearch range:NSMakeRange(0, p.length)];
            p = [p stringByReplacingOccurrencesOfString:@"\\*\\*([^*]+)\\*\\*" withString:@"<strong>$1</strong>" options:NSRegularExpressionSearch range:NSMakeRange(0, p.length)];
            [body appendFormat:@"<p>%@</p>\n", p];
        }
        (void)hRange;
    }
    if (inList) {
        [body appendString:@"</ul>"];
    }
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    NSString *bg = light ? @"#f6f6f4" : @"#18181b";
    NSString *fg = light ? @"#1c1c1a" : @"#e9e5d8";
    NSString *dim = light ? @"#6a675e" : @"#8a8578";
    NSString *codeBg = light ? @"#eceae4" : @"#101010";
    return [NSString stringWithFormat:
            @"<!doctype html><html><head><meta charset='utf-8'>"
            @"<style>html,body{margin:0;padding:16px 18px 32px;background:%@;color:%@;"
            @"font:13px/1.55 -apple-system,BlinkMacSystemFont,sans-serif;}"
            @"h1,h2,h3{font-weight:600;letter-spacing:-0.02em;margin:1.2em 0 0.4em;}"
            @"h1{font-size:22px;}h2{font-size:16px;}h3{font-size:13px;color:%@;}"
            @"p{margin:0 0 0.7em;}ul{margin:0 0 0.8em;padding-left:1.2em;}"
            @"code{font:12px ui-monospace,SF Mono,Menlo,monospace;background:%@;padding:1px 4px;border-radius:3px;}"
            @"pre{background:%@;padding:12px;border-radius:6px;overflow:auto;}"
            @"pre code{background:none;padding:0;}hr{border:none;border-top:1px solid %@;margin:16px 0;}"
            @"::-webkit-scrollbar{width:6px;height:6px;}::-webkit-scrollbar-thumb{background:%@;border-radius:3px;}"
            @"::-webkit-scrollbar-track{background:transparent;}"
            @"</style></head><body>%@</body></html>",
            bg, fg, dim, codeBg, codeBg, dim, dim, body];
}

- (void)loadTextIntoEditorEditable:(BOOL)editable {
    NSString *fromDisk = [NSString stringWithContentsOfFile:_path encoding:NSUTF8StringEncoding error:nil];
    if (!fromDisk) {
        fromDisk = [NSString stringWithFormat:@"Binary file · %@", _path.lastPathComponent ?: @""];
        editable = NO;
        _isDirty = NO;
    }
    if (!_originalText) {
        _originalText = [fromDisk copy];
    }
    if (!_isDirty) {
        _textView.string = _originalText;
    }
    _textView.editable = editable;
    _textView.selectable = YES;
    const BOOL light = !(self.effectiveAppearance ?: NSApp.effectiveAppearance).it_isDark;
    _textView.textColor = [NSColor colorWithCalibratedWhite:(light ? 0.12 : 0.92) alpha:1];
    _textView.insertionPointColor = _textView.textColor;
    _textView.backgroundColor = [NSColor colorWithCalibratedWhite:(light ? 0.99 : 0.08) alpha:1];
    [self refreshName];
}

- (void)refreshName {
    NSString *name = _path.lastPathComponent ?: @"";
    if ([self webPreviewIsShowing] && _webView.URL) {
        NSURL *url = _webView.URL;
        if (url.isFileURL) {
            name = url.path.lastPathComponent.length ? url.path.lastPathComponent : name;
        } else if (url.host.length) {
            name = url.host;
        }
    }
    _nameLabel.stringValue = _isDirty && name.length ? [name stringByAppendingString:@" ·"] : name;
}

- (void)applyMicroScrollerToScrollView:(NSScrollView *)scroll {
    if (!scroll) {
        return;
    }
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    if (![scroll.verticalScroller isKindOfClass:[iTermWorkspaceFileViewerMicroScroller class]]) {
        scroll.verticalScroller = [[iTermWorkspaceFileViewerMicroScroller alloc] initWithFrame:NSZeroRect];
    }
    if (![scroll.horizontalScroller isKindOfClass:[iTermWorkspaceFileViewerMicroScroller class]]) {
        scroll.horizontalScroller = [[iTermWorkspaceFileViewerMicroScroller alloc] initWithFrame:NSZeroRect];
    }
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.verticalScroller.knobStyle = NSScrollerKnobStyleDefault;
}

- (void)applyMicroScrollersToView:(NSView *)view {
    if ([view isKindOfClass:[NSScrollView class]]) {
        [self applyMicroScrollerToScrollView:(NSScrollView *)view];
    }
    for (NSView *child in view.subviews) {
        [self applyMicroScrollersToView:child];
    }
}

- (void)applyMicroScrollersToPDFView {
    [self applyMicroScrollerToScrollView:_pdfView.documentView.enclosingScrollView];
    [self applyMicroScrollersToView:_pdfView];
}

- (void)scheduleMicroScrollersForView:(NSView *)view {
    const NSInteger generation = ++_scrollerGeneration;
    void (^apply)(void) = ^{
        if (generation != self->_scrollerGeneration || view.hidden) {
            return;
        }
        if (view == self->_pdfView) {
            [self applyMicroScrollersToPDFView];
        } else {
            [self applyMicroScrollersToView:view];
        }
    };
    apply();
    dispatch_async(dispatch_get_main_queue(), apply);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(),
                   apply);
}

- (void)pdfViewDidChange:(NSNotification *)notification {
    if (_pdfView.hidden) {
        return;
    }
    if (!_applyingPDFScale && [notification.name isEqualToString:PDFViewScaleChangedNotification]) {
        _pdfUserScaled = YES;
    }
    [self applyMicroScrollersToPDFView];
}

- (void)applyDefaultPDFScaleIfNeeded {
    if (_pdfUserScaled || _pdfView.hidden || _pdfView.document.pageCount < 1) {
        return;
    }
    PDFPage *page = [_pdfView.document pageAtIndex:0];
    if (!page) {
        return;
    }
    const NSRect box = [page boundsForBox:kPDFDisplayBoxMediaBox];
    const CGFloat pageW = MAX(1, NSWidth(box));
    const CGFloat viewW = MAX(1, NSWidth(_pdfView.bounds) - 20);
    // Fit width, then bump so body text isn't the squeezed fit-page default.
    CGFloat scale = (viewW / pageW) * 1.18;
    scale = MIN(MAX(scale, 0.7), 2.2);
    if (fabs(_pdfView.scaleFactor - scale) < 0.02) {
        return;
    }
    _applyingPDFScale = YES;
    _pdfView.scaleFactor = scale;
    _applyingPDFScale = NO;
}

- (void)zoomIn:(id)sender {
    (void)sender;
    if (_pdfView.hidden) {
        return;
    }
    _pdfUserScaled = YES;
    [_pdfView zoomIn:nil];
}

- (void)zoomOut:(id)sender {
    (void)sender;
    if (_pdfView.hidden) {
        return;
    }
    _pdfUserScaled = YES;
    [_pdfView zoomOut:nil];
}

- (void)toggleFullscreen:(id)sender {
    (void)sender;
    [self.delegate fileViewerViewDidRequestToggleFullscreen:self];
}

- (BOOL)previewExpanded {
    return _previewExpanded;
}

- (void)setPreviewExpanded:(BOOL)previewExpanded {
    if (_previewExpanded == previewExpanded) {
        return;
    }
    _previewExpanded = previewExpanded;
    [self refreshFullscreenButton];
}

- (void)refreshFullscreenButton {
    NSString *symbol = _previewExpanded
        ? @"arrow.down.right.and.arrow.up.left"
        : @"arrow.up.left.and.arrow.down.right";
    NSString *tooltip = _previewExpanded ? @"Exit full screen" : @"Full screen";
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tooltip];
    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightMedium];
    _fullscreenButton.image = [image imageWithSymbolConfiguration:config];
    _fullscreenButton.toolTip = tooltip;
    _fullscreenButton.contentTintColor = [NSColor secondaryLabelColor];
}

- (void)textDidChange:(NSNotification *)notification {
    (void)notification;
    const BOOL dirty = ![_textView.string isEqualToString:_originalText ?: @""];
    if (dirty != _isDirty) {
        _isDirty = dirty;
        [self refreshName];
    } else {
        _isDirty = dirty;
    }
}

- (void)commitSave {
    if (!_path.length || !_textView.editable) {
        return;
    }
    [self.delegate fileViewerView:self didRequestSavePath:_path contents:_textView.string];
    _originalText = [_textView.string copy];
    _isDirty = NO;
    [self refreshName];
}

- (void)copyDocument:(id)sender {
    (void)sender;
    if (!_path.length) {
        return;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    if ([self isRaster] && _imageView.image) {
        [pb writeObjects:@[ _imageView.image, [NSURL fileURLWithPath:_path] ]];
        return;
    }
    [pb setString:_path forType:NSPasteboardTypeString];
    [pb writeObjects:@[ [NSURL fileURLWithPath:_path] ]];
}

- (void)closeViewer:(id)sender {
    (void)sender;
    if (_isDirty && ![self commitIfDirtyOrCancel]) {
        return;
    }
    [self.delegate fileViewerViewDidRequestClose:self];
}

- (BOOL)commitIfDirtyOrCancel {
    if (!_isDirty) {
        return YES;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Save changes?";
    alert.informativeText = _path.lastPathComponent ?: @"";
    [alert addButtonWithTitle:@"Save"];
    [alert addButtonWithTitle:@"Discard"];
    [alert addButtonWithTitle:@"Cancel"];
    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn) {
        [self commitSave];
        if (!_showingRaw && [self isMarkdown]) {
            [self showPreview];
        }
        return YES;
    }
    if (response == NSAlertSecondButtonReturn) {
        _isDirty = NO;
        return YES;
    }
    return NO;
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) {
        [self closeViewer:nil];
        return;
    }
    const NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    const BOOL command = (mods & NSEventModifierFlagCommand) != 0;
    NSString *chars = [event.charactersIgnoringModifiers lowercaseString];
    if (command && [chars isEqualToString:@"s"]) {
        [self commitSave];
        return;
    }
    if (command && !_pdfView.hidden && ([chars isEqualToString:@"="] || [chars isEqualToString:@"+"])) {
        [self zoomIn:nil];
        return;
    }
    if (command && !_pdfView.hidden && [chars isEqualToString:@"-"]) {
        [self zoomOut:nil];
        return;
    }
    [super keyDown:event];
}

#pragma mark - WKNavigationDelegate

- (void)webView:(WKWebView *)webView didCommitNavigation:(WKNavigation *)navigation {
    (void)webView;
    (void)navigation;
    [self refreshName];
    [self updateHistoryButtons];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    (void)webView;
    (void)navigation;
    [self refreshName];
    [self updateHistoryButtons];
}

- (void)webView:(WKWebView *)webView didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)webView;
    (void)navigation;
    (void)error;
    [self updateHistoryButtons];
}

@end

@implementation iTermWorkspaceFileEditorTextView

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    const NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    const BOOL command = (mods & NSEventModifierFlagCommand) != 0;
    const BOOL extras = (mods & (NSEventModifierFlagShift | NSEventModifierFlagOption | NSEventModifierFlagControl)) != 0;
    if (command && !extras && [[event.charactersIgnoringModifiers lowercaseString] isEqualToString:@"s"]) {
        [self.owner commitSave];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

- (void)saveDocumentAs:(id)sender {
    (void)sender;
    [self.owner commitSave];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action == @selector(saveDocumentAs:)) {
        return self.editable;
    }
    return [super validateMenuItem:item];
}

@end
