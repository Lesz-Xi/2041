//
//  iTermWorkspace.h
//  iTerm2
//
//  Workspace metadata for grouping terminal tabs without changing the
//  tab/session ownership model.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface iTermWorkspace : NSObject<NSCopying>

@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSArray<NSString *> *orderedTabGUIDs;
@property(nonatomic, copy, nullable) NSString *lastSelectedTabGUID;
@property(nonatomic, copy, nullable) NSString *goalSummary;
@property(nonatomic, copy, nullable) NSString *nextMoveSummary;
@property(nonatomic, copy, nullable) NSString *contextSummary;
@property(nonatomic, copy, nullable) NSString *outputsSummary;
// Sidebar Groups section collapse state. Not part of the designated
// initializer (mutable UI state, like the summary fields below it) — defaults
// to NO for freshly-created workspaces.
@property(nonatomic) BOOL collapsed;

- (instancetype)initWithIdentifier:(NSString *)identifier
                              name:(NSString *)name
                    orderedTabGUIDs:(NSArray<NSString *> *)orderedTabGUIDs
                lastSelectedTabGUID:(nullable NSString *)lastSelectedTabGUID
                        goalSummary:(nullable NSString *)goalSummary
                     nextMoveSummary:(nullable NSString *)nextMoveSummary
                      contextSummary:(nullable NSString *)contextSummary
                      outputsSummary:(nullable NSString *)outputsSummary NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

+ (instancetype)workspaceWithName:(NSString *)name;
+ (nullable instancetype)workspaceWithDictionary:(NSDictionary *)dictionary;

- (NSDictionary *)dictionaryValue;
- (BOOL)containsTabGUID:(NSString *)tabGUID;
- (void)addTabGUIDIfAbsent:(NSString *)tabGUID;
- (void)removeTabGUID:(NSString *)tabGUID;
- (void)filterTabGUIDsToAllowedSet:(NSSet<NSString *> *)allowedTabGUIDs;
- (void)orderTabGUIDsLikeTabs:(NSArray<NSString *> *)orderedLiveTabGUIDs;

@end

NS_ASSUME_NONNULL_END
