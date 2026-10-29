//
//  iTermWorkspaceFilesTreeModel.h
//  iTerm2
//
//  Lazy filesystem tree for the Files column. Root is a Project path or cwd.
//  All files / Changes (git porcelain). Paste/copy stay under the root.
//

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class iTermWorkspaceFilesNode;

typedef NS_ENUM(NSInteger, iTermWorkspaceFilesTreeTab) {
    iTermWorkspaceFilesTreeTabAll = 0,
    iTermWorkspaceFilesTreeTabChanges
};

@interface iTermWorkspaceFilesNode : NSObject
@property(nonatomic, copy) NSString *path;
@property(nonatomic, copy) NSString *name;
@property(nonatomic) BOOL directory;
@property(nonatomic, copy, nullable) NSString *gitStatus; // @"modified"|@"added"|@"untracked"|@"deleted"
@property(nonatomic, weak, nullable) iTermWorkspaceFilesNode *parent;
@property(nonatomic, strong, readonly) NSMutableArray<iTermWorkspaceFilesNode *> *children;
@property(nonatomic) BOOL childrenLoaded;
@property(nonatomic) BOOL expanded;
- (instancetype)initWithPath:(NSString *)path name:(NSString *)name directory:(BOOL)directory;
@end

@protocol iTermWorkspaceFilesTreeModelDelegate<NSObject>
- (void)filesTreeModelDidReload:(id)model;
- (void)filesTreeModel:(id)model didFailWithMessage:(NSString *)message;
@end

@interface iTermWorkspaceFilesTreeModel : NSObject

@property(nonatomic, weak, nullable) id<iTermWorkspaceFilesTreeModelDelegate> delegate;
@property(nonatomic, copy, nullable) NSString *rootPath;
@property(nonatomic, strong, nullable) iTermWorkspaceFilesNode *rootNode;
@property(nonatomic) iTermWorkspaceFilesTreeTab tab;
@property(nonatomic, copy, nullable) NSString *selectedPath;
@property(nonatomic) CGFloat scrollOffset;
@property(nonatomic, readonly) NSArray<NSString *> *expandedPaths;
@property(nonatomic, readonly) NSArray<iTermWorkspaceFilesNode *> *changeNodes;
// Whether file changes under the root reload the tree. The view turns this
// off while it is hidden, so a hidden tree costs nothing when files change.
@property(nonatomic) BOOL watching;

- (void)setRootPath:(nullable NSString *)rootPath;
- (void)reload;
- (void)loadChildrenOfNode:(iTermWorkspaceFilesNode *)node;
- (nullable iTermWorkspaceFilesNode *)nodeForPath:(NSString *)path;
- (NSString *)relativePathForPath:(NSString *)path;
- (BOOL)pathIsInsideRoot:(NSString *)path;
- (void)markPathExpanded:(nullable NSString *)path;
- (void)markPathCollapsed:(nullable NSString *)path;
- (void)replaceExpandedPaths:(NSArray<NSString *> *)paths;
- (void)persistUIState;
- (nullable NSString *)pasteDestinationDirectoryForSelectedPath;
- (nullable NSString *)pasteDestinationDirectoryForPath:(nullable NSString *)path;
+ (BOOL)pasteboardHasFiles:(NSPasteboard *)pasteboard;
+ (BOOL)pasteboardHasImage:(NSPasteboard *)pasteboard;
+ (BOOL)pasteboardHasPasteableContent:(NSPasteboard *)pasteboard;
- (NSString *)uniqueName:(NSString *)name inDirectory:(NSString *)directory;
- (BOOL)pasteURLs:(NSArray<NSURL *> *)URLs
    intoDirectory:(NSString *)directory
            error:(NSError * _Nullable * _Nullable)error;
- (BOOL)pasteImage:(NSImage *)image
     intoDirectory:(NSString *)directory
             error:(NSError * _Nullable * _Nullable)error;
- (BOOL)canMovePathToTrash:(NSString *)path;
- (BOOL)movePathToTrash:(NSString *)path
                  error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
