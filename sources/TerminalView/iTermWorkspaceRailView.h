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

// ── Claude-style sidebar (Pinned projects + Recent sessions) ──
// Collapse toggle in the sidebar top bar (mirrors ⌘B).
- (void)workspaceRailViewDidRequestCollapse:(iTermWorkspaceRailView *)railView;
// A Pinned/Recents row was clicked. section is @"pinned" | @"recents".
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didClickSidebarRowInSection:(NSString *)section
                     identifier:(NSString *)identifier;
// Right-click or hover-⋮ on a row: build+present the native NSMenu. screenRect
// anchors the menu (row or kebab bounds in screen coordinates).
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestSidebarMenuInSection:(NSString *)section
                        identifier:(NSString *)identifier
                        screenRect:(NSRect)screenRect;
// Inline rename committed on a Pinned row.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didCommitSidebarRename:(NSString *)identifier
                 inSection:(NSString *)section
                  newTitle:(NSString *)title;
// Recents filter chip tapped; present the filter menu anchored at screenRect.
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didRequestRecentsFilterMenuAtScreenRect:(NSRect)screenRect;
@end

// Sentinel path for "Choose folder…" in suggested directories.
FOUNDATION_EXPORT NSString * const iTermWorkspaceRailChooseFolderPath;

@interface iTermWorkspaceRailView : NSView

@property(nonatomic, assign, nullable) id<iTermWorkspaceRailViewDelegate> delegate;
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

// Claude-style sidebar model. Each item is a normalized NSDictionary:
//   pinned:  @{ @"id", @"title", @"path"?, @"active"?, @"editing"? }
//   recents: @{ @"id", @"title", @"subtitle"?, @"kind" (@"shell"|@"agent"),
//              @"live"?, @"attention"?, @"active"? }
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarPinnedItems;
@property(nonatomic, copy) NSArray<NSDictionary *> *sidebarRecentItems;
@property(nonatomic, copy) NSString *sidebarRecentsFilter; // @"all"|@"shell"|@"agent"
@property(nonatomic, copy, nullable) NSString *sidebarPinnedEmptyHint;
@property(nonatomic, copy, nullable) NSString *sidebarRecentsEmptyHint;
// Set to a pinned id to render its row as an inline rename field on next push.
@property(nonatomic, copy, nullable) NSString *sidebarEditingPinnedIdentifier;

- (void)reloadData;
- (void)showWorkspaceSettingsMenu;

@end

NS_ASSUME_NONNULL_END
