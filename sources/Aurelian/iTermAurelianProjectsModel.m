//
//  iTermAurelianProjectsModel.m
//  iTerm2
//

#import "iTermAurelianProjectsModel.h"
#import "iTermUserDefaults.h"

NSString *const iTermAurelianProjectsDidChangeNotification =
    @"iTermAurelianProjectsDidChangeNotification";

// Deliberately unchanged from the Pinned-projects era: every previously
// pinned path parses as a valid Project via the defensive optional reads
// below, with kind/githubOwner/githubRepo/collapsed defaulting to
// local/nil/nil/NO. No migration code needed.
static NSString *const kProjectsDefaultsKey = @"NoSyncAurelianPinnedProjects";
static const NSUInteger kProjectsSoftCap = 50;

static BOOL iTermAurelianValidColorHex(NSString *value) {
    if (value.length != 7 || ![value hasPrefix:@"#"]) {
        return NO;
    }
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    return [[value substringFromIndex:1] rangeOfCharacterFromSet:nonHex].location == NSNotFound;
}

@implementation iTermAurelianProject

+ (nullable instancetype)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSString *path = [dict[@"path"] isKindOfClass:NSString.class] ? dict[@"path"] : nil;
    if (!path.length) {
        return nil;
    }
    iTermAurelianProject *project = [[iTermAurelianProject alloc] init];
    project.path = path;
    project.identifier = [dict[@"identifier"] isKindOfClass:NSString.class] ? dict[@"identifier"] : [[NSUUID UUID] UUIDString];
    project.title = [dict[@"title"] isKindOfClass:NSString.class] ? dict[@"title"] : nil;
    NSString *colorHex = [dict[@"colorHex"] isKindOfClass:NSString.class] ? dict[@"colorHex"] : nil;
    project.colorHex = iTermAurelianValidColorHex(colorHex) ? colorHex.lowercaseString : nil;
    project.createdAt = [dict[@"pinnedAt"] isKindOfClass:NSNumber.class] ? [dict[@"pinnedAt"] doubleValue] : 0;
    project.kind = [dict[@"kind"] isKindOfClass:NSString.class] ? dict[@"kind"] : @"local";
    project.githubOwner = [dict[@"githubOwner"] isKindOfClass:NSString.class] ? dict[@"githubOwner"] : nil;
    project.githubRepo = [dict[@"githubRepo"] isKindOfClass:NSString.class] ? dict[@"githubRepo"] : nil;
    project.collapsed = [dict[@"collapsed"] isKindOfClass:NSNumber.class] ? [dict[@"collapsed"] boolValue] : NO;
    project.pinned = [dict[@"pinned"] isKindOfClass:NSNumber.class] ? [dict[@"pinned"] boolValue] : NO;
    return project;
}

- (NSString *)displayTitle {
    if (self.title.length) {
        return self.title;
    }
    NSString *base = self.path.lastPathComponent;
    return base.length ? base : self.path;
}

- (NSDictionary *)dictionaryValue {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"identifier"] = self.identifier ?: [[NSUUID UUID] UUIDString];
    dict[@"path"] = self.path ?: @"";
    if (self.title.length) {
        dict[@"title"] = self.title;
    }
    if (self.colorHex.length) {
        dict[@"colorHex"] = self.colorHex;
    }
    dict[@"pinnedAt"] = @(self.createdAt);
    dict[@"kind"] = self.kind.length ? self.kind : @"local";
    if (self.githubOwner.length) {
        dict[@"githubOwner"] = self.githubOwner;
    }
    if (self.githubRepo.length) {
        dict[@"githubRepo"] = self.githubRepo;
    }
    if (self.collapsed) {
        dict[@"collapsed"] = @YES;
    }
    if (self.pinned) {
        dict[@"pinned"] = @YES;
    }
    return dict;
}

@end

@implementation iTermAurelianProjectsModel {
    NSMutableArray<iTermAurelianProject *> *_projects;
}

+ (instancetype)sharedInstance {
    static iTermAurelianProjectsModel *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[iTermAurelianProjectsModel alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _projects = [NSMutableArray array];
        [self load];
    }
    return self;
}

- (NSArray<iTermAurelianProject *> *)orderedProjects {
    return [_projects copy];
}

- (NSString *)standardizedPath:(NSString *)path {
    return [[path stringByExpandingTildeInPath] stringByStandardizingPath];
}

- (nullable iTermAurelianProject *)projectForPath:(NSString *)path {
    NSString *needle = [self standardizedPath:path];
    for (iTermAurelianProject *project in _projects) {
        if ([[self standardizedPath:project.path] isEqualToString:needle]) {
            return project;
        }
    }
    return nil;
}

- (nullable iTermAurelianProject *)projectForIdentifier:(NSString *)identifier {
    for (iTermAurelianProject *project in _projects) {
        if ([project.identifier isEqualToString:identifier]) {
            return project;
        }
    }
    return nil;
}

- (BOOL)isRegisteredPath:(NSString *)path {
    return [self projectForPath:path] != nil;
}

- (nullable iTermAurelianProject *)addProjectAtPath:(NSString *)path
                                                kind:(nullable NSString *)kind
                                         githubOwner:(nullable NSString *)githubOwner
                                          githubRepo:(nullable NSString *)githubRepo {
    NSString *standardized = [self standardizedPath:path];
    if (!standardized.length) {
        return nil;
    }
    iTermAurelianProject *existing = [self projectForPath:standardized];
    if (existing) {
        return existing;
    }
    if (_projects.count >= kProjectsSoftCap) {
        return nil;
    }
    iTermAurelianProject *project = [[iTermAurelianProject alloc] init];
    project.identifier = [[NSUUID UUID] UUIDString];
    project.path = standardized;
    project.createdAt = [NSDate timeIntervalSinceReferenceDate];
    project.kind = kind.length ? kind : @"local";
    project.githubOwner = githubOwner;
    project.githubRepo = githubRepo;
    [_projects addObject:project];
    [self save];
    return project;
}

- (void)removeProjectWithIdentifier:(NSString *)identifier {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project) {
        return;
    }
    [_projects removeObject:project];
    [self save];
}

- (void)setTitle:(nullable NSString *)title forIdentifier:(NSString *)identifier {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project) {
        return;
    }
    NSString *trimmed = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    project.title = trimmed.length ? trimmed : nil;
    [self save];
}

- (void)setColorHex:(nullable NSString *)colorHex forIdentifier:(NSString *)identifier {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project || (colorHex && !iTermAurelianValidColorHex(colorHex))) {
        return;
    }
    NSString *normalized = colorHex.lowercaseString;
    if (project.colorHex == normalized || [project.colorHex isEqualToString:normalized]) {
        return;
    }
    project.colorHex = normalized;
    [self save];
}

- (void)setCollapsed:(BOOL)collapsed forIdentifier:(NSString *)identifier {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project || project.collapsed == collapsed) {
        return;
    }
    project.collapsed = collapsed;
    [self save];
}

- (void)setPinned:(BOOL)pinned forIdentifier:(NSString *)identifier {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project || project.pinned == pinned) {
        return;
    }
    project.pinned = pinned;
    [self save];
}

- (void)moveIdentifier:(NSString *)identifier by:(NSInteger)delta {
    iTermAurelianProject *project = [self projectForIdentifier:identifier];
    if (!project || delta == 0) {
        return;
    }
    // Pinned and unpinned projects render as separate lists, so a step that
    // landed on a project from the other list would look like no move at all.
    const NSInteger index = [_projects indexOfObject:project];
    const NSInteger step = delta > 0 ? 1 : -1;
    NSInteger remaining = labs(delta);
    NSInteger target = index;
    for (NSInteger i = index + step; remaining > 0 && i >= 0 && i < (NSInteger)_projects.count; i += step) {
        if (_projects[i].pinned == project.pinned) {
            target = i;
            remaining--;
        }
    }
    if (target == index) {
        return;
    }
    [_projects removeObjectAtIndex:index];
    [_projects insertObject:project atIndex:target];
    [self save];
}

- (void)reorderProjectsWithIdentifiers:(NSArray<NSString *> *)identifiers {
    NSMutableArray<NSString *> *current = [NSMutableArray arrayWithCapacity:_projects.count];
    NSMutableDictionary<NSString *, iTermAurelianProject *> *byIdentifier = [NSMutableDictionary dictionary];
    for (iTermAurelianProject *project in _projects) {
        [current addObject:project.identifier];
        byIdentifier[project.identifier] = project;
    }
    if (byIdentifier.count != current.count) {
        // Duplicate identities: rebuilding by identifier would drop a project.
        return;
    }
    NSArray<NSString *> *ordered = iTermAurelianSidebarOrderByPlacing(identifiers, current);
    if ([ordered isEqualToArray:current]) {
        return;
    }
    [_projects removeAllObjects];
    for (NSString *identifier in ordered) {
        [_projects addObject:byIdentifier[identifier]];
    }
    [self save];
}

#pragma mark - Persistence

- (NSArray<NSString *> *)persistedProjectIdentifiers {
    NSArray *stored = [[iTermUserDefaults userDefaults] objectForKey:kProjectsDefaultsKey];
    if (![stored isKindOfClass:NSArray.class]) {
        return @[];
    }
    NSMutableOrderedSet<NSString *> *identifiers = [NSMutableOrderedSet orderedSet];
    for (id value in stored) {
        if (![value isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSDictionary *dict = value;
        NSString *identifier = [dict[@"identifier"] isKindOfClass:NSString.class] ? dict[@"identifier"] : nil;
        NSString *path = [dict[@"path"] isKindOfClass:NSString.class] ? dict[@"path"] : nil;
        if (identifier.length && path.length) {
            [identifiers addObject:identifier];
        }
    }
    return identifiers.array;
}

- (void)load {
    [_projects removeAllObjects];
    NSArray *stored = [[iTermUserDefaults userDefaults] objectForKey:kProjectsDefaultsKey];
    if (![stored isKindOfClass:NSArray.class]) {
        return;
    }
    for (NSDictionary *dict in stored) {
        iTermAurelianProject *project = [iTermAurelianProject fromDictionary:dict];
        if (project) {
            [_projects addObject:project];
        }
    }
}

- (void)save {
    NSMutableArray<NSDictionary *> *dicts = [NSMutableArray array];
    for (iTermAurelianProject *project in _projects) {
        [dicts addObject:project.dictionaryValue];
    }
    [[iTermUserDefaults userDefaults] setObject:dicts forKey:kProjectsDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:iTermAurelianProjectsDidChangeNotification
                                                        object:self];
}

@end

NSArray<NSString *> *iTermAurelianSidebarOrderByPlacing(NSArray<NSString *> *placed,
                                                        NSArray<NSString *> *current) {
    NSSet<NSString *> *currentSet = [NSSet setWithArray:current];
    NSMutableOrderedSet<NSString *> *incoming = [NSMutableOrderedSet orderedSet];
    for (NSString *identifier in placed) {
        if ([currentSet containsObject:identifier]) {
            [incoming addObject:identifier];
        }
    }
    NSMutableArray<NSString *> *result = [current mutableCopy];
    NSUInteger next = 0;
    for (NSUInteger i = 0; i < result.count && next < incoming.count; i++) {
        if ([incoming containsObject:result[i]]) {
            result[i] = incoming[next++];
        }
    }
    return result;
}
