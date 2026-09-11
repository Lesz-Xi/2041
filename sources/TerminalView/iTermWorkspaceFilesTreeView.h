//
//  iTermWorkspaceFilesTreeView.h
//  iTerm2
//
//  Native Files column: All files / Changes outline, menus, drop, paste.
//

#import <Cocoa/Cocoa.h>

@class iTermWorkspaceFilesNode;
@class iTermWorkspaceFilesTreeModel;
@class iTermWorkspaceFilesTreeView;

NS_ASSUME_NONNULL_BEGIN

@protocol iTermWorkspaceFilesTreeViewDelegate<NSObject>
- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didSelectNode:(iTermWorkspaceFilesNode *)node;
- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didOpenNode:(iTermWorkspaceFilesNode *)node;
- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didRequestViewNode:(iTermWorkspaceFilesNode *)node;
- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view didRequestAttachNode:(iTermWorkspaceFilesNode *)node;
- (void)filesTreeView:(iTermWorkspaceFilesTreeView *)view
 didRequestOpenNode:(iTermWorkspaceFilesNode *)node
           inTarget:(NSString *)target; // finder|xcode|warp|terminal|default|sidecar
- (void)filesTreeViewDidRequestCloseViewer:(iTermWorkspaceFilesTreeView *)view;
@end

@interface iTermWorkspaceFilesTreeView : NSView

@property(nonatomic, weak, nullable) id<iTermWorkspaceFilesTreeViewDelegate> delegate;
@property(nonatomic, strong, readonly) iTermWorkspaceFilesTreeModel *model;
@property(nonatomic) CGFloat contentTopInset;

- (void)setRootPath:(nullable NSString *)rootPath;
- (void)reload;
- (IBAction)paste:(nullable id)sender;
- (IBAction)delete:(nullable id)sender;
- (BOOL)validateMenuItem:(NSMenuItem *)menuItem;
- (BOOL)performPaste:(id)sender;

@end

NS_ASSUME_NONNULL_END
