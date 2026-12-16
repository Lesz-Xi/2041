//
//  iTermWorkspaceRailView.h
//  iTerm2
//
//  Left-rail Files instrument. Workspace ownership remains in iTermWorkspaceController;
//  this view is the project explorer (+ new-branch menu), not a session list.
//

#import <Cocoa/Cocoa.h>

@class iTermWorkspace;
@class iTermWorkspaceBranchItem;
@class iTermWorkspaceRailView;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, iTermWorkspaceBranchKind) {
    iTermWorkspaceBranchKindShell,
    iTermWorkspaceBranchKindNode,
    iTermWorkspaceBranchKindAgent,
    iTermWorkspaceBranchKindBrowser,
    iTermWorkspaceBranchKindPreview,
    iTermWorkspaceBranchKindCanvas
};

typedef NS_ENUM(NSInteger, iTermWorkspaceBranchState) {
    iTermWorkspaceBranchStateIdle,
    iTermWorkspaceBranchStateActive,
    iTermWorkspaceBranchStateRunning,
    iTermWorkspaceBranchStateNeedsAttention,
    iTermWorkspaceBranchStateEnded
};

// Kept for PseudoTerminal / branch-create plumbing. Not shown in the Files rail UI.
@interface iTermWorkspaceBranchItem : NSObject
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *subtitle;
@property(nonatomic, strong, nullable) NSColor *color;
@property(nonatomic) NSInteger ordinal;
@property(nonatomic) iTermWorkspaceBranchKind kind;
@property(nonatomic) iTermWorkspaceBranchState state;
@property(nonatomic) BOOL selected;
@property(nonatomic) BOOL pinned;
@end

// The sidebar's Settings index asks; the host shows the page (plan 2026-12-15, Phase 3).
@protocol iTermWorkspaceRailSettingsDelegate<NSObject>
- (void)workspaceRailViewDidRequestSettingsClose:(iTermWorkspaceRailView *)railView;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didRequestSettingsPage:(NSString *)page;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didSearchSettings:(NSString *)query;
@end

@protocol iTermWorkspaceRailViewDelegate<NSObject>
@optional
- (void)workspaceRailViewDidRequestNewWorkspace:(iTermWorkspaceRailView *)railView;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestMoveCurrentTabToWorkspaceWithIdentifier:(NSString *)identifier;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestRenameWorkspaceWithIdentifier:(NSString *)identifier;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestDeleteWorkspaceWithIdentifier:(NSString *)identifier;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didSelectBranchWithIdentifier:(NSString *)identifier;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestDeleteBranchWithIdentifier:(NSString *)identifier;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestNewBranchOfKind:(iTermWorkspaceBranchKind)kind;
// Shell / Agent launches with a chosen working directory (habit-aware picker).
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestNewShellInDirectory:(NSString *)directory;
// A new chat with Twin-Sparrow in `directory` (plan 2026-12-15-chat-mode, Phase 3).
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestNewChatWithAgent:(NSString *)agent
                   inDirectory:(NSString *)directory;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestNewAgentWithIdentifier:(NSString *)agentIdentifier
                         inDirectory:(NSString *)directory;
// Habit-aware folder rows: @{ @"path", @"title", @"subtitle" } plus optional choose-folder sentinel.
- (NSArray<NSDictionary *> *)workspaceRailViewSuggestedLaunchDirectories:(iTermWorkspaceRailView *)railView;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didClickFileWithPath:(NSString *)path
             isDirectory:(BOOL)isDirectory;
// Files open-with destinations: @"card" | @"browser" | @"tab"
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestOpenPath:(NSString *)path
            withTarget:(NSString *)target;
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestMenuAction:(NSString *)action
                    path:(NSString *)path
             isDirectory:(BOOL)isDirectory;

// ── Projects sidebar (Create, then the Workspace / Operator facets) ──
// Collapse toggle in the sidebar top bar (mirrors ⌘B).
- (void)workspaceRailViewDidRequestCollapse:(iTermWorkspaceRailView *)railView;
// The identity row was clicked (workspace switcher).
- (void)workspaceRailViewDidRequestIdentityClick:(iTermWorkspaceRailView *)railView;
// Search trigger — present Open Quickly.
- (void)workspaceRailViewDidRequestSearch:(iTermWorkspaceRailView *)railView;
- (void)workspaceRailViewDidRequestToggleFiles:(iTermWorkspaceRailView *)railView;
// The Create row: open or close the brief. Its row shows pressed while it is open.
- (void)workspaceRailViewDidRequestCreate:(iTermWorkspaceRailView *)railView;
// The sidebar's New chat row (plan 2026-12-15-chat-mode, Phase 5b): as ⌘T's New Chat.
- (void)workspaceRailViewDidRequestNewChat:(iTermWorkspaceRailView *)railView;
// A thread's row: bring its chat forward, or reopen it here.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView didRequestOpenThread:(NSString *)chatID;
- (BOOL)workspaceRailViewCreateVisible:(iTermWorkspaceRailView *)railView;
// The Rooms header's +: open the brief in Room mode.
- (void)workspaceRailViewDidRequestNewRoom:(iTermWorkspaceRailView *)railView;
// Legacy Profile click (opens Preferences). Kept so older call sites compile.
- (void)workspaceRailViewDidRequestProfileClick:(iTermWorkspaceRailView *)railView;
// A Project or Terminal-node row was clicked. section is @"project" | @"node".
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didClickSidebarRowInSection:(NSString *)section
                     identifier:(NSString *)identifier;
// Right-click or hover-⋮ on a row: build+present the native NSMenu. screenRect
// anchors the menu (row or kebab bounds in screen coordinates).
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestSidebarMenuInSection:(NSString *)section
                        identifier:(NSString *)identifier
                        screenRect:(NSRect)screenRect;
// Inline rename committed on a Project header or Terminal-node row.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didCommitSidebarRename:(NSString *)identifier
                 inSection:(NSString *)section
                  newTitle:(NSString *)title;
// Rename ended by commit or cancel. The owner should return keyboard focus to
// the active terminal session so subsequent shortcuts cannot stay in WKWebView.
- (void)workspaceRailViewDidFinishSidebarRename:(iTermWorkspaceRailView *)railView;
// ⎋ in Search or jump to (⇧⌘O): focus goes back to the session.
- (void)workspaceRailViewDidFinishJump:(iTermWorkspaceRailView *)railView;
// Plain Command-T received while the inline rename field owns WebKit focus.
// Routes to the app's canonical New Tab action after committing the draft.
- (void)workspaceRailViewDidRequestNewSessionShortcut:(iTermWorkspaceRailView *)railView;
// Node-kind filter chip tapped; present the filter menu anchored at screenRect.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestNodesFilterMenuAtScreenRect:(NSRect)screenRect;
// Add Project ("+") tapped in the Projects header; present Open/GitHub/Quickstart.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestAddProjectMenuAtScreenRect:(NSRect)screenRect;
// Engine facet row: jump to a live session of this runtime, or launch it.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestEngineWithIdentifier:(NSString *)identifier;
// Footer voice control (right of Appearance). Feature lands later; the
// control is present so the chrome is already reserved.
- (void)workspaceRailViewDidRequestVoice:(iTermWorkspaceRailView *)railView;

// ── Projects (named containers of terminal nodes, folded in from Groups) ──
// A project header's "+" was clicked. Called synchronously BEFORE the rail
// presents the existing New-session menu, so the delegate can point session
// creation at this specific project (any tab created next auto-joins it).
- (void)workspaceRailViewWillPresentNewMenuForProjectWithIdentifier:(NSString *)identifier;
// Collapse chevron on a project header was clicked.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestToggleProjectCollapse:(NSString *)identifier;
// A drag ended with a new visible order. section is @"projects" (unpinned
// project identifiers) or @"recents" (session GUIDs). Only the rows the page
// showed are listed; the owner merges them with rows it cannot see.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didReorderSidebarSection:(NSString *)section
                 identifiers:(NSArray<NSString *> *)identifiers;
@end

// Sentinel path for "Choose folder…" in suggested directories.
FOUNDATION_EXPORT NSString * const iTermWorkspaceRailChooseFolderPath;

@interface iTermWorkspaceRailView : NSView

// Weak: the rail outlives its window controller. Its web view's content
// controller retains it as the "sidebar" message handler, so a push the rail
// scheduled can still run after ⌘W closed the window and freed the
// controller; with `assign` that push read a dangling pointer (2026-12-15).
@property(nonatomic, weak, nullable) id<iTermWorkspaceRailViewDelegate> delegate;
// Legacy no-ops kept so existing PseudoTerminal assignments compile without churn.
@property(nonatomic, copy) NSArray<iTermWorkspace *> *workspaces;
@property(nonatomic, copy) NSArray<iTermWorkspaceBranchItem *> *branches;
@property(nonatomic, copy, nullable) NSString *selectedWorkspaceIdentifier;
@property(nonatomic, copy, nullable) NSString *selectedBranchIdentifier;

// Legacy Files explorer model (unused by the sidebar surface; kept until the
// files-rail prune phase so rollback is a one-line content swap).
@property(nonatomic, copy) NSArray<NSDictionary *> *fileItems;
@property(nonatomic, copy) NSArray<NSDictionary *> *openEditorItems;
@property(nonatomic, copy, nullable) NSString *selectedFilePath;
@property(nonatomic, copy, nullable) NSString *emptyDetail;
@property(nonatomic) CGFloat contentTopInset;
@property(nonatomic, readonly) CGFloat preferredWidth;

// Projects-hierarchy sidebar model. Each item is a normalized NSDictionary:
//   project: @{ @"id", @"title", @"collapsed", @"kind" (@"local"|@"github"|@"quickstart"),
//              @"subtitle"? (path, or "owner/repo" when kind is github),
//              @"items": [node-shaped rows], @"editing"? }
//   node:    @{ @"id", @"title", @"subtitle"?, @"live"?, @"attention"?,
//              @"active"?, @"color"? (hex, overrides the live/attention dot),
//              @"attentionState"? (@"waiting"|@"working"|@"done"|@"failed"),
//              @"attentionReason"? (the agent's one line, while it needs you) }
// sidebarUnfiledItems holds node-shaped rows for sessions with no Project
// association, rendered as a fixed, undeletable trailing section.
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarProjectItems;
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarUnfiledItems;
// Rooms (iTermRoomsStore's sidebar rows): set before the projects push, which carries them.
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarRoomItems;
// Threads (Phase 5b): Sumi's chats, most recently active first. Set before the
// projects push, which carries them: { id, title, subtitle, updated (ms),
// open, active, projectId?, attentionState?, attentionReason? }
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarThreadItems;
@property(nonatomic, copy) NSString *sidebarNodesFilter; // @"all"|@"shell"|@"agent"
@property(nonatomic, copy, nullable) NSString *sidebarEmptyProjectsHint;
// Set to a project id to render its header title as an inline rename field.
@property(nonatomic, copy, nullable) NSString *sidebarEditingProjectIdentifier;
// Set to a node id to render its row as an inline rename field on next push.
@property(nonatomic, copy, nullable) NSString *sidebarEditingNodeIdentifier;
// Display name for the identity row (current workspace). Legacy name kept.
@property(nonatomic, copy, nullable) NSString *sidebarProfileName;
@property(nonatomic, copy, nullable) NSString *sidebarWorkspaceName;
// Directory of this window's active session; only used to read its .mcp.json.
@property(nonatomic, copy, nullable) NSString *sidebarMcpDirectory;

// Replaces the complete dynamic sidebar model and performs one bridge push.
// Prefer this over independent property assignment when all values are known.
- (void)setSidebarProjectItems:(NSArray<NSDictionary *> *)projectItems
                 unfiledItems:(NSArray<NSDictionary *> *)unfiledItems
                  nodesFilter:(NSString *)nodesFilter
                  profileName:(nullable NSString *)profileName;
- (void)reloadData;
- (void)showWorkspaceSettingsMenu;
- (void)showWorkspaceSettingsMenuFromView:(NSView *)view;
// After a native Rename menu action, hand keyboard focus to the WKWebView and
// focus the inline rename field (menu dismissal otherwise steals first responder).
- (void)focusSidebarRenameField;
// AppKit resolves Command-T as a menu key equivalent before WKWebView emits a
// DOM keydown. If a rename is active, defer New Tab until the current web draft
// has committed through the normal sidebar bridge. Returns YES when deferred.
- (BOOL)commitActiveSidebarRenameAndRequestNewSession;

// Compact icon-strip: select a facet, then the labeled rail can expand onto
// that index.
- (void)selectSidebarFacet:(NSString *)facet;
- (NSString *)sidebarSelectedFacet;

// Settings (plan 2026-12-15, Phase 3): while it is open the sidebar is its
// index. {open: YES, page, pages}; nil while Settings is closed.
@property(nonatomic, copy, nullable) NSDictionary *sidebarSettings;
@property(nonatomic, weak, nullable) id<iTermWorkspaceRailSettingsDelegate> settingsDelegate;
- (void)focusSidebarSettingsSearch;
// ⇧⌘O: the cursor into the sidebar's Search or jump to.
- (void)focusSidebarJump;
// Plugins & MCP, as Settings shows them (iTermWorkspaceSettingsPluginSource).
- (NSArray<NSDictionary *> *)settingsMcpConnections;
- (NSString *)settingsMcpIssue;
- (BOOL)settingsMcpDirectoryAvailable;
- (nullable NSString *)settingsMcpDirectory;
- (NSArray<NSDictionary *> *)settingsScriptPlugins;
- (void)settingsRefreshMcpConnections;
- (void)settingsEditFirecrawlConnection;
- (void)settingsRunScriptAtPath:(NSString *)path;

@end

NS_ASSUME_NONNULL_END
