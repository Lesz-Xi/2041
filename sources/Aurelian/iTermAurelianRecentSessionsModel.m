//
//  iTermAurelianRecentSessionsModel.m
//  iTerm2
//

#import "iTermAurelianRecentSessionsModel.h"
#import "PTYSession.h"

NSString *const iTermAurelianRecentSessionsDidChangeNotification =
    @"iTermAurelianRecentSessionsDidChangeNotification";

static NSString *const kRecentSessionsDefaultsKey = @"NoSyncAurelianRecentSessions";
static const NSUInteger kRecentSessionsCap = 30;

@implementation iTermAurelianRecentSession

+ (nullable instancetype)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSString *guid = [dict[@"guid"] isKindOfClass:NSString.class] ? dict[@"guid"] : nil;
    if (!guid.length) {
        return nil;
    }
    iTermAurelianRecentSession *record = [[iTermAurelianRecentSession alloc] init];
    record.guid = guid;
    record.title = [dict[@"title"] isKindOfClass:NSString.class] ? dict[@"title"] : @"Session";
    record.kind = [dict[@"kind"] isKindOfClass:NSString.class] ? dict[@"kind"] : @"shell";
    record.command = [dict[@"command"] isKindOfClass:NSString.class] ? dict[@"command"] : nil;
    record.cwd = [dict[@"cwd"] isKindOfClass:NSString.class] ? dict[@"cwd"] : nil;
    record.lastActive = [dict[@"lastActive"] isKindOfClass:NSNumber.class] ? [dict[@"lastActive"] doubleValue] : 0;
    record.ended = [dict[@"ended"] boolValue];
    return record;
}

- (NSDictionary *)dictionaryValue {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"guid"] = self.guid ?: @"";
    dict[@"title"] = self.title ?: @"Session";
    dict[@"kind"] = self.kind ?: @"shell";
    if (self.command.length) {
        dict[@"command"] = self.command;
    }
    if (self.cwd.length) {
        dict[@"cwd"] = self.cwd;
    }
    dict[@"lastActive"] = @(self.lastActive);
    dict[@"ended"] = @(self.ended);
    return dict;
}

@end

@implementation iTermAurelianRecentSessionsModel {
    NSMutableArray<iTermAurelianRecentSession *> *_records;
}

+ (instancetype)sharedInstance {
    static iTermAurelianRecentSessionsModel *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[iTermAurelianRecentSessionsModel alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _records = [NSMutableArray array];
        [self load];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(sessionDidGetCreated:) name:PTYSessionCreatedNotification object:nil];
        [center addObserver:self selector:@selector(sessionWillTerminate:) name:iTermSessionWillTerminateNotification object:nil];
        [center addObserver:self selector:@selector(sessionDidRevive:) name:PTYSessionRevivedNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSArray<iTermAurelianRecentSession *> *)orderedRecords {
    return [_records sortedArrayUsingComparator:^NSComparisonResult(iTermAurelianRecentSession *a,
                                                                    iTermAurelianRecentSession *b) {
        if (a.lastActive > b.lastActive) return NSOrderedAscending;
        if (a.lastActive < b.lastActive) return NSOrderedDescending;
        return NSOrderedSame;
    }];
}

- (nullable iTermAurelianRecentSession *)recordForGUID:(NSString *)guid {
    for (iTermAurelianRecentSession *record in _records) {
        if ([record.guid isEqualToString:guid]) {
            return record;
        }
    }
    return nil;
}

- (void)recordLaunchWithGUID:(NSString *)guid
                        kind:(NSString *)kind
                     command:(nullable NSString *)command
                         cwd:(nullable NSString *)cwd
                       title:(nullable NSString *)title {
    if (!guid.length) {
        return;
    }
    iTermAurelianRecentSession *record = [self recordForGUID:guid];
    if (!record) {
        record = [[iTermAurelianRecentSession alloc] init];
        record.guid = guid;
        [_records addObject:record];
    }
    record.kind = kind.length ? kind : @"shell";
    if (command.length) {
        record.command = command;
    }
    if (cwd.length) {
        record.cwd = cwd;
    }
    if (title.length) {
        record.title = title;
    }
    record.ended = NO;
    record.lastActive = [NSDate timeIntervalSinceReferenceDate];
    [self save];
}

- (void)touchGUID:(NSString *)guid
            title:(nullable NSString *)title
              cwd:(nullable NSString *)cwd {
    if (!guid.length) {
        return;
    }
    iTermAurelianRecentSession *record = [self recordForGUID:guid];
    BOOL changed = NO;
    if (!record) {
        record = [[iTermAurelianRecentSession alloc] init];
        record.guid = guid;
        record.kind = @"shell";
        [_records addObject:record];
        changed = YES;
    }
    if (title.length && ![title isEqualToString:record.title]) {
        record.title = title;
        changed = YES;
    }
    if (cwd.length && ![cwd isEqualToString:record.cwd]) {
        record.cwd = cwd;
        changed = YES;
    }
    if (record.ended) {
        record.ended = NO;
        changed = YES;
    }
    // lastActive updates in memory every touch (MRU) but does not force a disk
    // write on its own — only structural changes persist, avoiding save-storms.
    record.lastActive = [NSDate timeIntervalSinceReferenceDate];
    if (changed) {
        [self save];
    }
}

- (void)removeGUID:(NSString *)guid {
    iTermAurelianRecentSession *record = [self recordForGUID:guid];
    if (!record) {
        return;
    }
    [_records removeObject:record];
    [self save];
}

#pragma mark - Notifications

- (void)sessionDidGetCreated:(NSNotification *)notification {
    PTYSession *session = notification.object;
    if (![session isKindOfClass:PTYSession.class]) {
        return;
    }
    [self touchGUID:session.guid title:session.name cwd:session.currentLocalWorkingDirectory];
}

- (void)sessionWillTerminate:(NSNotification *)notification {
    PTYSession *session = notification.object;
    if (![session isKindOfClass:PTYSession.class]) {
        return;
    }
    NSString *guid = session.guid;
    iTermAurelianRecentSession *record = [self recordForGUID:guid];
    if (!record) {
        return;
    }
    // Snapshot title/cwd while the session is still valid.
    if (session.name.length) {
        record.title = session.name;
    }
    NSString *cwd = session.currentLocalWorkingDirectory;
    if (cwd.length) {
        record.cwd = cwd;
    }
    record.ended = YES;
    [self save];
}

- (void)sessionDidRevive:(NSNotification *)notification {
    PTYSession *session = notification.object;
    if (![session isKindOfClass:PTYSession.class]) {
        return;
    }
    iTermAurelianRecentSession *record = [self recordForGUID:session.guid];
    if (!record) {
        return;
    }
    record.ended = NO;
    record.lastActive = [NSDate timeIntervalSinceReferenceDate];
    [self save];
}

#pragma mark - Persistence

- (void)load {
    [_records removeAllObjects];
    NSArray *stored = [[NSUserDefaults standardUserDefaults] objectForKey:kRecentSessionsDefaultsKey];
    if (![stored isKindOfClass:NSArray.class]) {
        return;
    }
    for (NSDictionary *dict in stored) {
        iTermAurelianRecentSession *record = [iTermAurelianRecentSession fromDictionary:dict];
        if (record) {
            [_records addObject:record];
        }
    }
}

- (void)trimToCap {
    if (_records.count <= kRecentSessionsCap) {
        return;
    }
    NSArray<iTermAurelianRecentSession *> *ordered = [self orderedRecords];
    [_records setArray:[ordered subarrayWithRange:NSMakeRange(0, kRecentSessionsCap)]];
}

- (void)saveWithoutTrim {
    NSMutableArray<NSDictionary *> *dicts = [NSMutableArray array];
    for (iTermAurelianRecentSession *record in _records) {
        [dicts addObject:record.dictionaryValue];
    }
    [[NSUserDefaults standardUserDefaults] setObject:dicts forKey:kRecentSessionsDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:iTermAurelianRecentSessionsDidChangeNotification
                                                        object:self];
}

- (void)save {
    [self trimToCap];
    [self saveWithoutTrim];
}

@end
