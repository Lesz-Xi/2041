//
//  iTermWorkspaceController.m
//  iTerm2
//

#import "iTermWorkspaceController.h"

#import "iTermWorkspace.h"

@protocol iTermWorkspaceTabIdentity<NSObject>
@property(nonatomic, readonly) NSString *stringUniqueIdentifier;
@end

static NSString *const iTermWorkspacesKeySelectedWorkspace = @"Selected Workspace";
static NSString *const iTermWorkspacesKeyItems = @"Items";
static NSString *const iTermDefaultWorkspaceName = @"Workspace";

static NSString *iTermWorkspaceControllerNormalizedSummary(NSString *summary) {
    NSString *trimmed = [summary stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length ? trimmed : nil;
}

@interface iTermWorkspaceController ()
@property(nonatomic, retain) NSMutableArray<iTermWorkspace *> *mutableWorkspaces;
@end

@implementation iTermWorkspaceController

- (instancetype)initWithTabs:(NSArray<PTYTab *> *)tabs {
    self = [super init];
    if (self) {
        _mutableWorkspaces = [[NSMutableArray alloc] init];
        [self ensureDefaultWorkspaceForTabs:tabs];
    }
    return self;
}

- (NSArray<iTermWorkspace *> *)workspaces {
    return [_mutableWorkspaces copy];
}

- (iTermWorkspace *)currentWorkspace {
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        if ([workspace.identifier isEqualToString:self.currentWorkspaceIdentifier]) {
            return workspace;
        }
    }
    return _mutableWorkspaces.firstObject;
}

- (void)restoreFromArrangementDictionary:(NSDictionary *)dictionary
                                    tabs:(NSArray<PTYTab *> *)tabs {
    [_mutableWorkspaces removeAllObjects];

    NSArray *workspaceDictionaries = dictionary[iTermWorkspacesKeyItems];
    if ([workspaceDictionaries isKindOfClass:[NSArray class]]) {
        for (id candidate in workspaceDictionaries) {
            if (![candidate isKindOfClass:[NSDictionary class]]) {
                continue;
            }
            iTermWorkspace *workspace = [iTermWorkspace workspaceWithDictionary:candidate];
            if (workspace) {
                [_mutableWorkspaces addObject:workspace];
            }
        }
    }

    NSString *selectedWorkspace = dictionary[iTermWorkspacesKeySelectedWorkspace];
    if ([selectedWorkspace isKindOfClass:[NSString class]] && selectedWorkspace.length > 0) {
        self.currentWorkspaceIdentifier = selectedWorkspace;
    } else {
        self.currentWorkspaceIdentifier = nil;
    }
    [self reconcileWithTabs:tabs preservingEmptyWorkspaces:YES];
    // The saved selection may have contained only tmux tabs, which are excluded
    // from window restoration. Keep its empty workspace, but reveal a restored
    // tab instead of projecting every tab out of the window.
    if (self.currentWorkspace.orderedTabGUIDs.count == 0) {
        for (iTermWorkspace *workspace in _mutableWorkspaces) {
            if (workspace.orderedTabGUIDs.count > 0) {
                self.currentWorkspaceIdentifier = workspace.identifier;
                break;
            }
        }
    }
}

- (NSDictionary *)arrangementDictionaryForTabs:(NSArray<PTYTab *> *)tabs {
    if (_mutableWorkspaces.count == 0) {
        return nil;
    }
    NSArray<NSString *> *liveTabGUIDs = [self tabGUIDsFromTabs:tabs];
    NSSet<NSString *> *liveTabGUIDSet = [NSSet setWithArray:liveTabGUIDs];
    NSMutableArray<NSDictionary *> *workspaceDictionaries = [NSMutableArray array];
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        iTermWorkspace *copy = [workspace copy];
        [copy filterTabGUIDsToAllowedSet:liveTabGUIDSet];
        [copy orderTabGUIDsLikeTabs:liveTabGUIDs];
        [workspaceDictionaries addObject:copy.dictionaryValue];
    }
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[iTermWorkspacesKeyItems] = workspaceDictionaries;
    if (self.currentWorkspaceIdentifier) {
        dictionary[iTermWorkspacesKeySelectedWorkspace] = self.currentWorkspaceIdentifier;
    }
    return dictionary;
}

- (iTermWorkspace *)createWorkspaceNamed:(NSString *)name {
    NSString *workspaceName = name.length > 0 ? name : [self nextDefaultWorkspaceName];
    iTermWorkspace *workspace = [iTermWorkspace workspaceWithName:workspaceName];
    [_mutableWorkspaces addObject:workspace];
    self.currentWorkspaceIdentifier = workspace.identifier;
    return workspace;
}

- (BOOL)renameWorkspaceWithIdentifier:(NSString *)identifier
                                  name:(NSString *)name {
    iTermWorkspace *workspace = [self workspaceWithIdentifier:identifier];
    if (!workspace || name.length == 0) {
        return NO;
    }
    workspace.name = name;
    return YES;
}

- (BOOL)deleteWorkspaceWithIdentifier:(NSString *)identifier
                                  tabs:(NSArray<PTYTab *> *)tabs {
    if (_mutableWorkspaces.count <= 1) {
        return NO;
    }
    iTermWorkspace *workspace = [self workspaceWithIdentifier:identifier];
    if (!workspace) {
        return NO;
    }
    iTermWorkspace *destination = nil;
    for (iTermWorkspace *candidate in _mutableWorkspaces) {
        if (candidate != workspace) {
            destination = candidate;
            break;
        }
    }
    for (NSString *tabGUID in workspace.orderedTabGUIDs) {
        [destination addTabGUIDIfAbsent:tabGUID];
    }
    [_mutableWorkspaces removeObject:workspace];
    if ([self.currentWorkspaceIdentifier isEqualToString:identifier]) {
        self.currentWorkspaceIdentifier = destination.identifier;
    }
    [self reconcileWithTabs:tabs preservingEmptyWorkspaces:NO];
    return YES;
}

- (NSString *)selectWorkspaceWithIdentifier:(NSString *)identifier {
    iTermWorkspace *workspace = [self workspaceWithIdentifier:identifier];
    if (!workspace) {
        return nil;
    }
    self.currentWorkspaceIdentifier = workspace.identifier;
    return workspace.lastSelectedTabGUID ?: workspace.orderedTabGUIDs.firstObject;
}

- (BOOL)moveTab:(PTYTab *)tab toWorkspaceWithIdentifier:(NSString *)identifier {
    NSString *tabGUID = [self tabGUIDForTab:tab];
    if (tabGUID.length == 0) {
        return NO;
    }
    iTermWorkspace *destination = [self workspaceWithIdentifier:identifier];
    if (!destination) {
        return NO;
    }
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        [workspace removeTabGUID:tabGUID];
    }
    [destination addTabGUIDIfAbsent:tabGUID];
    destination.lastSelectedTabGUID = tabGUID;
    self.currentWorkspaceIdentifier = destination.identifier;
    return YES;
}

- (BOOL)updateWorkspaceWithIdentifier:(NSString *)identifier
                          goalSummary:(NSString *)goalSummary
                       nextMoveSummary:(NSString *)nextMoveSummary
                        contextSummary:(NSString *)contextSummary
                        outputsSummary:(NSString *)outputsSummary {
    iTermWorkspace *workspace = [self workspaceWithIdentifier:identifier];
    if (!workspace) {
        return NO;
    }
    workspace.goalSummary = iTermWorkspaceControllerNormalizedSummary(goalSummary);
    workspace.nextMoveSummary = iTermWorkspaceControllerNormalizedSummary(nextMoveSummary);
    workspace.contextSummary = iTermWorkspaceControllerNormalizedSummary(contextSummary);
    workspace.outputsSummary = iTermWorkspaceControllerNormalizedSummary(outputsSummary);
    return YES;
}

- (void)noteTabInserted:(PTYTab *)tab {
    if (!tab) {
        return;
    }
    [self ensureDefaultWorkspaceForTabs:@[ tab ]];
    if ([self workspaceContainingTab:tab]) {
        return;
    }
    [self.currentWorkspace addTabGUIDIfAbsent:[self tabGUIDForTab:tab]];
}

- (void)noteTabRemoved:(PTYTab *)tab {
    NSString *tabGUID = [self tabGUIDForTab:tab];
    if (tabGUID.length == 0) {
        return;
    }
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        [workspace removeTabGUID:tabGUID];
    }
}

- (void)noteTabSelected:(PTYTab *)tab {
    iTermWorkspace *workspace = [self workspaceContainingTab:tab];
    if (!workspace) {
        [self noteTabInserted:tab];
        workspace = [self workspaceContainingTab:tab];
    }
    workspace.lastSelectedTabGUID = [self tabGUIDForTab:tab];
    self.currentWorkspaceIdentifier = workspace.identifier;
}

- (void)noteTabsReordered:(NSArray<PTYTab *> *)tabs {
    NSArray<NSString *> *orderedLiveTabGUIDs = [self tabGUIDsFromTabs:tabs];
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        [workspace orderTabGUIDsLikeTabs:orderedLiveTabGUIDs];
    }
}

- (iTermWorkspace *)workspaceContainingTab:(PTYTab *)tab {
    NSString *tabGUID = [self tabGUIDForTab:tab];
    if (tabGUID.length == 0) {
        return nil;
    }
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        if ([workspace containsTabGUID:tabGUID]) {
            return workspace;
        }
    }
    return nil;
}

#pragma mark - Private

- (void)ensureDefaultWorkspaceForTabs:(NSArray<PTYTab *> *)tabs {
    if (_mutableWorkspaces.count == 0) {
        iTermWorkspace *workspace = [iTermWorkspace workspaceWithName:iTermDefaultWorkspaceName];
        [_mutableWorkspaces addObject:workspace];
        self.currentWorkspaceIdentifier = workspace.identifier;
    }
    iTermWorkspace *workspace = self.currentWorkspace ?: _mutableWorkspaces.firstObject;
    for (PTYTab *tab in tabs) {
        if (![self workspaceContainingTab:tab]) {
            [workspace addTabGUIDIfAbsent:[self tabGUIDForTab:tab]];
        }
    }
}

- (void)reconcileWithTabs:(NSArray<PTYTab *> *)tabs preservingEmptyWorkspaces:(BOOL)preservingEmptyWorkspaces {
    NSArray<NSString *> *liveTabGUIDs = [self tabGUIDsFromTabs:tabs];
    NSSet<NSString *> *liveTabGUIDSet = [NSSet setWithArray:liveTabGUIDs];
    NSMutableSet<NSString *> *assignedTabGUIDs = [NSMutableSet set];
    NSMutableArray<iTermWorkspace *> *workspacesToRemove = [NSMutableArray array];

    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        [workspace filterTabGUIDsToAllowedSet:liveTabGUIDSet];
        NSMutableArray<NSString *> *deduped = [NSMutableArray array];
        for (NSString *tabGUID in workspace.orderedTabGUIDs) {
            if (![assignedTabGUIDs containsObject:tabGUID]) {
                [deduped addObject:tabGUID];
                [assignedTabGUIDs addObject:tabGUID];
            }
        }
        workspace.orderedTabGUIDs = deduped;
        if (!preservingEmptyWorkspaces && workspace.orderedTabGUIDs.count == 0 && _mutableWorkspaces.count > 1) {
            [workspacesToRemove addObject:workspace];
        }
    }
    [_mutableWorkspaces removeObjectsInArray:workspacesToRemove];
    [self ensureDefaultWorkspaceForTabs:@[]];

    iTermWorkspace *destination = self.currentWorkspace ?: _mutableWorkspaces.firstObject;
    for (NSString *tabGUID in liveTabGUIDs) {
        if (![assignedTabGUIDs containsObject:tabGUID]) {
            [destination addTabGUIDIfAbsent:tabGUID];
        }
    }
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        [workspace orderTabGUIDsLikeTabs:liveTabGUIDs];
    }
    if (![self workspaceWithIdentifier:self.currentWorkspaceIdentifier]) {
        self.currentWorkspaceIdentifier = _mutableWorkspaces.firstObject.identifier;
    }
}

- (NSString *)tabGUIDForTab:(PTYTab *)tab {
    return [(id<iTermWorkspaceTabIdentity>)tab stringUniqueIdentifier];
}

- (NSArray<NSString *> *)tabGUIDsFromTabs:(NSArray<PTYTab *> *)tabs {
    NSMutableArray<NSString *> *tabGUIDs = [NSMutableArray array];
    for (PTYTab *tab in tabs) {
        NSString *tabGUID = [self tabGUIDForTab:tab];
        if (tabGUID.length > 0) {
            [tabGUIDs addObject:tabGUID];
        }
    }
    return tabGUIDs;
}

- (iTermWorkspace *)workspaceWithIdentifier:(NSString *)identifier {
    if (identifier.length == 0) {
        return nil;
    }
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        if ([workspace.identifier isEqualToString:identifier]) {
            return workspace;
        }
    }
    return nil;
}

- (NSString *)nextDefaultWorkspaceName {
    if (![self workspaceNameExists:iTermDefaultWorkspaceName]) {
        return iTermDefaultWorkspaceName;
    }
    NSInteger index = 2;
    while (1) {
        NSString *name = [NSString stringWithFormat:@"Workspace %@", @(index)];
        if (![self workspaceNameExists:name]) {
            return name;
        }
        index++;
    }
}

- (BOOL)workspaceNameExists:(NSString *)name {
    for (iTermWorkspace *workspace in _mutableWorkspaces) {
        if ([workspace.name isEqualToString:name]) {
            return YES;
        }
    }
    return NO;
}

@end
