//
//  iTermWorkspaceRailView.h
//  iTerm2
//
//  Lightweight left-rail view for workspace selection. The rail is intentionally
//  view-only: workspace ownership remains in iTermWorkspaceController.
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
- (void)workspaceRailView:(iTermWorkspaceRailView *)railView
    didSelectWorkspaceWithIdentifier:(NSString *)identifier;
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
@end

@interface iTermWorkspaceRailView : NSView

@property(nonatomic, assign, nullable) id<iTermWorkspaceRailViewDelegate> delegate;
@property(nonatomic, copy) NSArray<iTermWorkspace *> *workspaces;
@property(nonatomic, copy) NSArray<iTermWorkspaceBranchItem *> *branches;
@property(nonatomic, copy, nullable) NSString *selectedWorkspaceIdentifier;
@property(nonatomic, copy, nullable) NSString *selectedBranchIdentifier;
@property(nonatomic) CGFloat contentTopInset;
@property(nonatomic, readonly) CGFloat preferredWidth;

- (void)reloadData;
- (void)showWorkspaceSettingsMenu;

@end

NS_ASSUME_NONNULL_END
