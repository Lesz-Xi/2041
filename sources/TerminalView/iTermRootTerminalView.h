//
//  iTermRootTerminalView.h
//  iTerm2
//
//  Created by George Nachman on 7/3/15.
//
//

#import <Cocoa/Cocoa.h>
#import "SolidColorView.h"
#import "VT100GridTypes.h"

@class iTermImageView;
@class iTermRootTerminalView;
@class iTermStatusBarViewController;
@protocol iTermSwipeHandler;
@class iTermTabBarControlView;
@protocol iTermTabBarControlViewDelegate;
@class iTermToolbeltView;
@class iTermWorkspaceArtifact;
@class iTermContextSnapshot;
@class iTermWorkspaceRailView;
@class iTermWorkspaceFilesTreeView;
@class iTermWorkspaceFileViewerView;
@class iTermWorkspaceSidecarView;
@protocol iTermToolbeltViewDelegate;
@protocol PSMTabBarControlDelegate;
@protocol PSMPUAFontProvider;
@class PTYTabView;

@protocol iTermRootTerminalViewDelegate<iTermTabBarControlViewDelegate, iTermSwipeHandler>
- (void)repositionWidgets;
- (void)rootTerminalViewDidResizeContentArea;
- (BOOL)haveTopBorder;
- (BOOL)haveBottomBorder;
- (BOOL)haveLeftBorder;
- (BOOL)haveRightBorder;
- (BOOL)haveRightBorderRegardlessOfScrollBar;
- (BOOL)anyFullScreen;
- (BOOL)tabBarAlwaysVisible;
- (NSEdgeInsets)tabBarInsets;
- (BOOL)exitingLionFullscreen;
- (BOOL)enteringLionFullscreen;
- (BOOL)lionFullScreen;
- (BOOL)fullScreen;  // non-native full screen
- (BOOL)divisionViewShouldBeVisible;
- (NSWindow *)window;
- (BOOL)enableStoplightHotbox;
- (void)rootTerminalViewDidChangeEffectiveAppearance;
- (CGFloat)rootTerminalViewHeightOfTabBar:(iTermRootTerminalView *)sender;
- (CGFloat)rootTerminalViewStoplightButtonsOffset:(iTermRootTerminalView *)sender;
- (NSColor *)rootTerminalViewTabBarTextColorForTitle;
- (NSColor *)rootTerminalViewTabBarTextColorForWindowNumber;
- (NSColor *)rootTerminalViewTabBarBackgroundColorIgnoringTabColor:(BOOL)ignoreTabColor;
- (BOOL)rootTerminalViewWindowNumberLabelShouldBeVisible;
- (BOOL)rootTerminalViewShouldDrawWindowTitleInPlaceOfTabBar;
// Overlay-titlebar mode: no reserved top strip; chrome lives in a floating
// hover overlay. Mutually exclusive with ShouldDrawWindowTitleInPlaceOfTabBar.
- (BOOL)rootTerminalViewShouldUseOverlayTitlebar;
- (NSImage *)rootTerminalViewCurrentTabIcon;
- (BOOL)rootTerminalViewShouldDrawStoplightButtons;
- (BOOL)rootTerminalViewShouldRevealStandardWindowButtons;
- (iTermStatusBarViewController *)rootTerminalViewSharedStatusBarViewController;

// Returns YES when the tab bar is a titlebar accessory in fullscreen AND the window
// uses NSWindowStyleMaskFullSizeContentView, meaning the content view extends under
// the title bar. In this case, the tab bar accessory overlaps the content area and
// we must shrink frames to compensate.
- (BOOL)rootTerminalViewFullScreenTabBarAccessoryOverlapsContent;

// Returns YES when we should leave empty space at the top of the content area for
// where the tab bar WILL be, even though it's not currently visible or positioned there.
// This handles the transitional state when the tab bar is "on loan" to the titlebar
// accessory system but hasn't yet been positioned as an accessory.
- (BOOL)rootTerminalViewShouldLeaveEmptyAreaAtTop;
- (BOOL)rootTerminalViewShouldHideTabBarBackingWhenTabBarIsHidden;
- (VT100GridSize)rootTerminalViewCurrentSessionSize;
- (NSString *)rootTerminalViewWindowSizeViewDetailString;
- (void)rootTerminalViewWillLayoutSubviews;
- (void)rootTerminalViewDidLayoutSubviews;
- (void)rootTerminalViewDidRequestToggleWorkspaceSidecar:(iTermRootTerminalView *)sender;
- (void)rootTerminalViewDidRequestToggleWorkspaceFilesTree:(iTermRootTerminalView *)sender;
- (nullable NSString *)rootTerminalViewFilesTreeRootPath:(iTermRootTerminalView *)sender;
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestOpenFilesPath:(NSString *)path isDirectory:(BOOL)isDirectory;
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestAttachFilesPath:(NSString *)path;
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestOpenFilesPath:(NSString *)path inTarget:(NSString *)target;
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestSaveFilesPath:(NSString *)path contents:(NSString *)contents;
// The Library's Resume: go to the arc's tab when one has it open, else resume
// it in a new tab. `path` is a checked session file in the sessions folder.
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestResumeArcAtPath:(NSString *)path;
// Create: the agent's command as set in 2041 (nil for its plain name), and a
// sealed brief to start in a new tab. `command` is complete and quoted;
// `directory` exists. `agent` is tws, claude or codex.
- (nullable NSString *)rootTerminalView:(iTermRootTerminalView *)sender commandForBriefAgent:(NSString *)agent;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
   didSubmitBriefCommand:(NSString *)command
             inDirectory:(NSString *)directory
                   agent:(NSString *)agent;
- (NSString *)rootTerminalViewCurrentTabSubtitle;
- (id<PSMPUAFontProvider>)rootTerminalViewPUAFontProvider;
@optional
// A Markdown file from the file tree opens as a Document tab in the main view.
- (void)rootTerminalView:(iTermRootTerminalView *)sender didRequestOpenDocumentAtPath:(NSString *)path;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
    didRequestOpenWorkspaceSidecarPath:(NSString *)path
                            isDirectory:(BOOL)isDirectory;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
    didRequestWorkspaceSidecarMenuAction:(NSString *)action
                                    path:(NSString *)path;
- (void)rootTerminalViewDidChangeWorkspaceSidecarMode:(iTermRootTerminalView *)sender;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
    didRequestSaveWorkspaceSidecarFileAtPath:(NSString *)path
                                    contents:(NSString *)contents;
// Context panel Artifact admit/revoke. Digest is the artifact's currentDigest
// as reported by the row at click time, so the approval binds to an exact
// version — see iTermWorkspaceArtifact.h.
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestAdmitArtifactWithIdentifier:(NSString *)identifier
                   digest:(NSString *)digest;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestRevokeArtifactWithIdentifier:(NSString *)identifier;
- (void)rootTerminalViewDidRequestImportWorkRecord:(iTermRootTerminalView *)sender;
- (void)rootTerminalViewDidRequestResetWorkRecord:(iTermRootTerminalView *)sender;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestRunWorkspaceScript:(NSString *)kind;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestPromptCompanion:(NSString *)kind;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestSaveWorkspaceScript:(NSString *)kind
                    body:(NSString *)body;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
         didSelectWorkID:(NSString *)workID;
- (void)rootTerminalView:(iTermRootTerminalView *)sender
didRequestInspectWorkLocator:(NSString *)locator;
@end

extern const NSInteger iTermRootTerminalViewWindowNumberLabelMargin;
extern const NSInteger iTermRootTerminalViewWindowNumberLabelWidth;

@interface iTermRootTerminalView : SolidColorView

// TODO: Get rid of this
@property(nonatomic, weak) id<iTermRootTerminalViewDelegate> delegate;

// The tabview occupies almost the entire window. Each tab has an identifier
// which is a PTYTab.
@property(nonatomic, readonly) PTYTabView *tabView;

// This is a sometimes-visible control that shows the tabs and lets the user
// change which is visible.
@property(nonatomic, readonly) iTermTabBarControlView *tabBarControl;

// Gray line dividing tab/title bar from content. Will be nil if a division
// view isn't needed such as for fullscreen windows or windows without a
// title bar (e.g., top-of-screen).
@property(nonatomic, readonly) NSView<iTermSolidColorView> *divisionView;

// Toolbelt view. Goes on the right side of the terminal window, if visible.
@property(nonatomic, readonly) iTermToolbeltView *toolbelt;

// Optional left-side Files rail (project explorer + new-branch menu).
@property(nonatomic, readonly) iTermWorkspaceRailView *workspaceRailView;
@property(nonatomic) BOOL shouldShowWorkspaceRail;
@property(nonatomic, readonly) iTermWorkspaceFilesTreeView *workspaceFilesTreeView;
@property(nonatomic) BOOL shouldShowWorkspaceFilesTree;

// Optional right-side workspace sidecar for contextual workspace support.
@property(nonatomic, readonly) iTermWorkspaceSidecarView *workspaceSidecarView;
@property(nonatomic) BOOL shouldShowWorkspaceSidecar;

// The Library (the sidebar's history icon): Twin-Sparrow's arcs, shown right
// of the rail in its own child window. It opens on `directory` (the active
// tab's folder; nil for every project) with `activeArc` (that tab's session
// file, when it is a Twin-Sparrow session) selected; `liveArcs` are the
// arcs open in a tab, in any window. Esc, the icon again, Resume, or
// selecting a terminal tab closes it.
@property(nonatomic, readonly) BOOL workspaceLibraryVisible;
- (void)toggleWorkspaceLibraryInDirectory:(nullable NSString *)directory
                                activeArc:(nullable NSString *)activeArc
                                 liveArcs:(NSArray<NSString *> *)liveArcs;
- (void)hideWorkspaceLibrary;

// Create (the rail's Create row, ⇧⌘N): the brief, right of the rail in its own
// child window, as the Library is; the two never show at once. `projects` are
// {title, path} for the registered projects; `activeFolder` is the active
// tab's. Esc, Create again, or selecting a terminal tab closes it.
@property(nonatomic, readonly) BOOL workspaceCreateVisible;
- (void)toggleWorkspaceCreateWithProjects:(NSArray<NSDictionary<NSString *, NSString *> *> *)projects
                             activeFolder:(nullable NSString *)activeFolder;
- (void)hideWorkspaceCreate;
// Shows the brief in Room mode (the sidebar's Rooms +); an open one switches to it.
- (void)showWorkspaceCreateForRoomWithProjects:(NSArray<NSDictionary<NSString *, NSString *> *> *)projects
                                  activeFolder:(nullable NSString *)activeFolder;

// Settings (⌘, and the gear; plan 2026-12-15, Phase 3): the sidebar becomes
// its index and the page shows right of the rail, as the Library and the brief
// do; the three never show at once. `page` is one of Settings' own (nil: the
// last one shown, else Appearance). Back to work, Esc, ⌘, again or selecting
// a terminal tab closes it.
@property(nonatomic, readonly) BOOL workspaceSettingsVisible;
- (void)toggleWorkspaceSettingsAtPage:(nullable NSString *)page;
- (void)showWorkspaceSettingsAtPage:(nullable NSString *)page;
- (void)hideWorkspaceSettings;

// Expand the sidecar (if collapsed), switch it to Web mode, and spawn a new
// blank browser tab inside it. Called by the workspace rail's "+ Browser"
// action so browsing lives in the Aurelian sidecar, not a main-view tab.
- (void)openBlankBrowserTabInSidecar;
// Open a local HTML file in the Sidecar browser surface (Files open-with).
- (void)openHTMLFileInBrowserAtPath:(NSString *)path;
- (void)openWorkspaceFileViewerAtPath:(NSString *)path;
- (void)closeWorkspaceFileViewer;

// Should the toolbelt be visible?
@property(nonatomic) BOOL shouldShowToolbelt;

// How wide the toolbelt should be. User may drag it to change.
// ALWAYS USE THE FLOOR OF THIS VALUE!
@property(nonatomic) CGFloat toolbeltWidth;

@property(nonatomic, readonly) BOOL scrollbarShouldBeVisible;

@property(nonatomic, readonly) BOOL tabBarShouldBeVisible;
@property(nonatomic, readonly) BOOL tabBarShouldBeVisibleEvenWhenOnLoan;
// YES when the workspace rail (sidebar) replaces the tab strip as the tab
// navigation surface. Consulted by PseudoTerminal to enter overlay-titlebar mode.
@property(nonatomic, readonly) BOOL workspaceRailOwnsTabBarNavigation;

@property(nonatomic, readonly) CGFloat leftTabBarWidth;
@property(nonatomic, readonly) CGFloat leftTabBarPreferredWidth;

@property(nonatomic) BOOL useMetal;
@property(nonatomic, readonly) BOOL tabBarControlOnLoan NS_AVAILABLE_MAC(10_14);
@property(nonatomic, strong, readonly) iTermStatusBarViewController *statusBarViewController;
@property(nonatomic, readonly) iTermImageView *backgroundImage NS_AVAILABLE_MAC(10_14);
// Excludes the window number
@property(nonatomic, readonly) NSString *windowTitle;

- (instancetype)initWithFrame:(NSRect)frame
                        color:(NSColor *)color
               tabBarDelegate:(id<iTermTabBarControlViewDelegate, PSMTabBarControlDelegate>)tabBarDelegate
                     delegate:(id<iTermRootTerminalViewDelegate, iTermToolbeltViewDelegate>)delegate;  // TODO: This should hopefully go away

// Update the division view's frame and set it visible/hidden per |shouldBeVisible|.
- (void)updateDivisionViewAndWindowNumberLabel;

// Apply a tab or window backing color without masking the terminal's transparency.
- (void)setWorkspaceBackingColor:(NSColor *)color;
// How many of this window's sessions are waiting for you, and the key that
// jumps to the next; the main header shows both. Kept until the header exists.
- (void)setWorkspaceNeedsYouCount:(NSUInteger)count keyHint:(NSString *)keyHint;

// Whether the terminal sits in Minimal's rounded well. The backing around it is
// then the window's sheet, which -setWorkspaceBackingColor: keeps.
- (BOOL)workspaceTerminalWellIsActive;

// Perform a layout pass on the toolbelt, and hide/show it as needed.
- (void)updateToolbeltFrameForWindow:(NSWindow *)thisWindow;
- (void)updateToolbeltForWindow:(NSWindow *)thisWindow;

// TODO: Don't expose this
- (void)constrainToolbeltWidth;

- (void)shutdown;

- (void)layoutSubviews;
- (void)layoutIfStatusBarChanged;

- (BOOL)tabBarShouldBeVisibleWithAdditionalTabs:(int)numberOfAdditionalTabs;

- (void)willShowTabBar;

- (void)didChangeCompactness;

- (void)windowTitleDidChangeTo:(NSString *)title;
- (void)workspaceSidecarWorkspaceNameDidChangeTo:(NSString *)workspaceName;
- (void)workspaceSidecarDirectoryDidChangeTo:(NSString *)directory fileItems:(NSArray<NSDictionary *> *)fileItems;
// Push the newest work-mode artifact into the Sidecar Console (mode 0). Nil path
// clears it so the Console falls back to the provenance empty state.
- (void)workspaceSidecarDidChangeActiveArtifactPath:(NSString *)path
                                           contents:(NSString *)contents
                                               type:(NSString *)type
                                             status:(NSString *)status
                                              title:(NSString *)title;
// Pushes the full Context panel Artifacts list (the code-change artifact +
// every ledger doc) into the sidecar. See iTermWorkspaceArtifact.h.
- (void)workspaceSidecarDidChangeArtifacts:(NSArray<iTermWorkspaceArtifact *> *)artifacts;
- (void)workspaceSidecarDidChangeContextSnapshot:(iTermContextSnapshot *)snapshot;
- (BOOL)workspaceSidecarCanUseChosenSource;
- (void)workspaceSidecarPreviewMarkdownFileAtPath:(NSString *)path
                                            title:(NSString *)title
                                         contents:(NSString *)contents;
- (void)workspaceSidecarPreviewCanvasArtifactAtPath:(NSString *)path
                                              title:(NSString *)title
                                           contents:(NSString *)contents;
- (void)workspaceSidecarPreviewDesignModelAtPath:(NSString *)path
                                           title:(NSString *)title
                                        contents:(NSString *)contents
                             relatedArtifactPath:(NSString *)relatedArtifactPath;
- (void)workspaceSidecarOpenDesignLabApplication;
- (NSString *)workspaceSidecarPreviewPath;
- (void)workspaceSidecarPreviewImageFileAtPath:(NSString *)path
                                         title:(NSString *)title
                                         image:(NSImage *)image;
- (void)workspaceSidecarClosePreviewIfShowingPath:(NSString *)path;
- (void)restoreWorkspaceSidecarFromExpandedModeForTerminalTabSelection;
- (void)windowNumberDidChangeTo:(NSNumber *)number;
- (void)setWindowTitleIcon:(NSImage *)icon;
- (iTermTabBarControlView *)borrowTabBarControl NS_AVAILABLE_MAC(10_14);
- (void)returnTabBarControlView:(iTermTabBarControlView *)tabBarControl NS_AVAILABLE_MAC(10_14);
- (CGFloat)maximumToolbeltWidthForViewWidth:(CGFloat)viewWidth;
- (CGFloat)workspaceChromeReservedWidthForWindowSizing;
// The header strip above the terminal column, plus the well's top and bottom
// insets. Window sizing must count them as decoration, or fitting the window
// to the terminal would shrink it by them on every pass.
- (CGFloat)workspaceChromeReservedHeightForWindowSizing;
- (void)updateToolbeltProportionsIfNeeded;
- (void)setToolbeltProportions:(NSDictionary *)proportions;
- (void)invalidateAutomaticTabBarBackingHiding;
- (void)setShowsWindowSize:(BOOL)showsWindowSize NS_AVAILABLE_MAC(10_14);
- (void)windowDidResize;
- (CGFloat)leftTabBarWidthForPreferredWidth:(CGFloat)preferredWidth contentWidth:(CGFloat)contentWidth;
- (void)updateTitleAndBorderViews NS_AVAILABLE_MAC(10_14);
- (void)setSubtitle:(NSString *)subtitle;
- (void)setCurrentSessionAlpha:(CGFloat)alpha;
- (void)updateProxyIcon;
- (CGFloat)compactProxyIconWidthIncludingMargin;

@end
