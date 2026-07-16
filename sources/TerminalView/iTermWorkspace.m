//
//  iTermWorkspace.m
//  iTerm2
//

#import "iTermWorkspace.h"

static NSString *const iTermWorkspaceKeyIdentifier = @"Workspace ID";
static NSString *const iTermWorkspaceKeyName = @"Name";
static NSString *const iTermWorkspaceKeyTabs = @"Tabs";
static NSString *const iTermWorkspaceKeyLastSelectedTab = @"Selected Tab";
static NSString *const iTermWorkspaceKeyGoalSummary = @"Goal Summary";
static NSString *const iTermWorkspaceKeyNextMoveSummary = @"Next Move Summary";
static NSString *const iTermWorkspaceKeyContextSummary = @"Context Summary";
static NSString *const iTermWorkspaceKeyOutputsSummary = @"Outputs Summary";
static NSString *const iTermWorkspaceKeyCollapsed = @"Sidebar Collapsed";

static NSString *iTermWorkspaceOptionalSummaryFromObject(id object) {
    if (![object isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *trimmed = [object stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length ? trimmed : nil;
}

@implementation iTermWorkspace

- (instancetype)initWithIdentifier:(NSString *)identifier
                              name:(NSString *)name
                    orderedTabGUIDs:(NSArray<NSString *> *)orderedTabGUIDs
                lastSelectedTabGUID:(NSString *)lastSelectedTabGUID
                        goalSummary:(NSString *)goalSummary
                     nextMoveSummary:(NSString *)nextMoveSummary
                      contextSummary:(NSString *)contextSummary
                      outputsSummary:(NSString *)outputsSummary {
    self = [super init];
    if (self) {
        _identifier = [identifier copy];
        _name = [name copy];
        _orderedTabGUIDs = [orderedTabGUIDs copy];
        _lastSelectedTabGUID = [lastSelectedTabGUID copy];
        _goalSummary = [goalSummary copy];
        _nextMoveSummary = [nextMoveSummary copy];
        _contextSummary = [contextSummary copy];
        _outputsSummary = [outputsSummary copy];
    }
    return self;
}

+ (instancetype)workspaceWithName:(NSString *)name {
    return [[self alloc] initWithIdentifier:[[NSUUID UUID] UUIDString]
                                      name:name
                            orderedTabGUIDs:@[]
                        lastSelectedTabGUID:nil
                                goalSummary:nil
                             nextMoveSummary:nil
                              contextSummary:nil
                              outputsSummary:nil];
}

+ (instancetype)workspaceWithDictionary:(NSDictionary *)dictionary {
    NSString *identifier = dictionary[iTermWorkspaceKeyIdentifier];
    NSString *name = dictionary[iTermWorkspaceKeyName];
    NSArray *tabs = dictionary[iTermWorkspaceKeyTabs];
    NSString *lastSelectedTab = dictionary[iTermWorkspaceKeyLastSelectedTab];
    NSString *goalSummary = iTermWorkspaceOptionalSummaryFromObject(dictionary[iTermWorkspaceKeyGoalSummary]);
    NSString *nextMoveSummary = iTermWorkspaceOptionalSummaryFromObject(dictionary[iTermWorkspaceKeyNextMoveSummary]);
    NSString *contextSummary = iTermWorkspaceOptionalSummaryFromObject(dictionary[iTermWorkspaceKeyContextSummary]);
    NSString *outputsSummary = iTermWorkspaceOptionalSummaryFromObject(dictionary[iTermWorkspaceKeyOutputsSummary]);
    if (![identifier isKindOfClass:[NSString class]] || identifier.length == 0) {
        return nil;
    }
    if (![name isKindOfClass:[NSString class]] || name.length == 0) {
        return nil;
    }
    if (![tabs isKindOfClass:[NSArray class]]) {
        tabs = @[];
    }
    NSMutableArray<NSString *> *validTabs = [NSMutableArray array];
    for (id candidate in tabs) {
        if ([candidate isKindOfClass:[NSString class]] && [candidate length] > 0) {
            [validTabs addObject:candidate];
        }
    }
    if (![lastSelectedTab isKindOfClass:[NSString class]] || lastSelectedTab.length == 0) {
        lastSelectedTab = nil;
    }
    iTermWorkspace *workspace = [[self alloc] initWithIdentifier:identifier
                                                              name:name
                                                    orderedTabGUIDs:validTabs
                                                lastSelectedTabGUID:lastSelectedTab
                                                        goalSummary:goalSummary
                                                     nextMoveSummary:nextMoveSummary
                                                      contextSummary:contextSummary
                                                      outputsSummary:outputsSummary];
    workspace.collapsed = [dictionary[iTermWorkspaceKeyCollapsed] boolValue];
    return workspace;
}

- (id)copyWithZone:(NSZone *)zone {
    iTermWorkspace *copy = [[[self class] allocWithZone:zone] initWithIdentifier:self.identifier
                                                                           name:self.name
                                                                 orderedTabGUIDs:self.orderedTabGUIDs
                                                             lastSelectedTabGUID:self.lastSelectedTabGUID
                                                                     goalSummary:self.goalSummary
                                                                  nextMoveSummary:self.nextMoveSummary
                                                                   contextSummary:self.contextSummary
                                                                   outputsSummary:self.outputsSummary];
    copy.collapsed = self.collapsed;
    return copy;
}

- (NSDictionary *)dictionaryValue {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[iTermWorkspaceKeyIdentifier] = self.identifier;
    dictionary[iTermWorkspaceKeyName] = self.name;
    dictionary[iTermWorkspaceKeyTabs] = self.orderedTabGUIDs ?: @[];
    if (self.lastSelectedTabGUID) {
        dictionary[iTermWorkspaceKeyLastSelectedTab] = self.lastSelectedTabGUID;
    }
    if (self.goalSummary) {
        dictionary[iTermWorkspaceKeyGoalSummary] = self.goalSummary;
    }
    if (self.nextMoveSummary) {
        dictionary[iTermWorkspaceKeyNextMoveSummary] = self.nextMoveSummary;
    }
    if (self.contextSummary) {
        dictionary[iTermWorkspaceKeyContextSummary] = self.contextSummary;
    }
    if (self.outputsSummary) {
        dictionary[iTermWorkspaceKeyOutputsSummary] = self.outputsSummary;
    }
    if (self.collapsed) {
        dictionary[iTermWorkspaceKeyCollapsed] = @YES;
    }
    return dictionary;
}

- (BOOL)containsTabGUID:(NSString *)tabGUID {
    return [self.orderedTabGUIDs containsObject:tabGUID];
}

- (void)addTabGUIDIfAbsent:(NSString *)tabGUID {
    if (tabGUID.length == 0 || [self containsTabGUID:tabGUID]) {
        return;
    }
    self.orderedTabGUIDs = [self.orderedTabGUIDs arrayByAddingObject:tabGUID];
    if (!self.lastSelectedTabGUID) {
        self.lastSelectedTabGUID = tabGUID;
    }
}

- (void)removeTabGUID:(NSString *)tabGUID {
    if (tabGUID.length == 0 || ![self containsTabGUID:tabGUID]) {
        return;
    }
    NSMutableArray<NSString *> *tabGUIDs = [self.orderedTabGUIDs mutableCopy];
    [tabGUIDs removeObject:tabGUID];
    self.orderedTabGUIDs = tabGUIDs;
    if ([self.lastSelectedTabGUID isEqualToString:tabGUID]) {
        self.lastSelectedTabGUID = self.orderedTabGUIDs.firstObject;
    }
}

- (void)filterTabGUIDsToAllowedSet:(NSSet<NSString *> *)allowedTabGUIDs {
    NSMutableArray<NSString *> *filtered = [NSMutableArray array];
    for (NSString *tabGUID in self.orderedTabGUIDs) {
        if ([allowedTabGUIDs containsObject:tabGUID] && ![filtered containsObject:tabGUID]) {
            [filtered addObject:tabGUID];
        }
    }
    self.orderedTabGUIDs = filtered;
    if (self.lastSelectedTabGUID && ![allowedTabGUIDs containsObject:self.lastSelectedTabGUID]) {
        self.lastSelectedTabGUID = self.orderedTabGUIDs.firstObject;
    }
}

- (void)orderTabGUIDsLikeTabs:(NSArray<NSString *> *)orderedLiveTabGUIDs {
    NSSet<NSString *> *workspaceTabGUIDs = [NSSet setWithArray:self.orderedTabGUIDs];
    NSMutableArray<NSString *> *ordered = [NSMutableArray array];
    for (NSString *tabGUID in orderedLiveTabGUIDs) {
        if ([workspaceTabGUIDs containsObject:tabGUID]) {
            [ordered addObject:tabGUID];
        }
    }
    self.orderedTabGUIDs = ordered;
}

@end
