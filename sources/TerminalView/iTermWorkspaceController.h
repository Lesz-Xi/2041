//
//  iTermWorkspaceController.h
//  iTerm2
//
//  Owns workspace metadata for a terminal window. This class deliberately
//  groups existing PTYTab instances by GUID instead of owning sessions.
//

#import <Foundation/Foundation.h>

@class PTYTab;
@class iTermWorkspace;

NS_ASSUME_NONNULL_BEGIN

@interface iTermWorkspaceController : NSObject

@property(nonatomic, readonly) NSArray<iTermWorkspace *> *workspaces;
@property(nonatomic, readonly, nullable) iTermWorkspace *currentWorkspace;
@property(nonatomic, copy, nullable) NSString *currentWorkspaceIdentifier;

- (instancetype)initWithTabs:(NSArray<PTYTab *> *)tabs NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

- (void)restoreFromArrangementDictionary:(nullable NSDictionary *)dictionary
                                    tabs:(NSArray<PTYTab *> *)tabs;
- (nullable NSDictionary *)arrangementDictionaryForTabs:(NSArray<PTYTab *> *)tabs;

- (iTermWorkspace *)createWorkspaceNamed:(nullable NSString *)name;
- (BOOL)renameWorkspaceWithIdentifier:(NSString *)identifier
                                  name:(NSString *)name;
- (BOOL)deleteWorkspaceWithIdentifier:(NSString *)identifier
                                  tabs:(NSArray<PTYTab *> *)tabs;
- (nullable NSString *)selectWorkspaceWithIdentifier:(NSString *)identifier;
- (BOOL)moveTab:(PTYTab *)tab toWorkspaceWithIdentifier:(NSString *)identifier;
- (BOOL)updateWorkspaceWithIdentifier:(NSString *)identifier
                           goalSummary:(nullable NSString *)goalSummary
                        nextMoveSummary:(nullable NSString *)nextMoveSummary
                         contextSummary:(nullable NSString *)contextSummary
                         outputsSummary:(nullable NSString *)outputsSummary;

- (void)noteTabInserted:(PTYTab *)tab;
- (void)noteTabRemoved:(PTYTab *)tab;
- (void)noteTabSelected:(PTYTab *)tab;
- (void)noteTabsReordered:(NSArray<PTYTab *> *)tabs;

- (nullable iTermWorkspace *)workspaceContainingTab:(PTYTab *)tab;

@end

NS_ASSUME_NONNULL_END
