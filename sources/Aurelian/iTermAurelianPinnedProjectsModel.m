//
//  iTermAurelianPinnedProjectsModel.m
//  iTerm2
//

#import "iTermAurelianPinnedProjectsModel.h"

NSString *const iTermAurelianPinnedProjectsDidChangeNotification =
    @"iTermAurelianPinnedProjectsDidChangeNotification";

static NSString *const kPinnedProjectsDefaultsKey = @"NoSyncAurelianPinnedProjects";
static const NSUInteger kPinnedProjectsSoftCap = 50;

@implementation iTermAurelianPinnedProject

+ (nullable instancetype)fromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    NSString *path = [dict[@"path"] isKindOfClass:NSString.class] ? dict[@"path"] : nil;
    if (!path.length) {
        return nil;
    }
    iTermAurelianPinnedProject *project = [[iTermAurelianPinnedProject alloc] init];
    project.path = path;
    project.identifier = [dict[@"identifier"] isKindOfClass:NSString.class] ? dict[@"identifier"] : [[NSUUID UUID] UUIDString];
    project.title = [dict[@"title"] isKindOfClass:NSString.class] ? dict[@"title"] : nil;
    project.pinnedAt = [dict[@"pinnedAt"] isKindOfClass:NSNumber.class] ? [dict[@"pinnedAt"] doubleValue] : 0;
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
    dict[@"pinnedAt"] = @(self.pinnedAt);
    return dict;
}

@end

@implementation iTermAurelianPinnedProjectsModel {
    NSMutableArray<iTermAurelianPinnedProject *> *_pins;
}

+ (instancetype)sharedInstance {
    static iTermAurelianPinnedProjectsModel *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[iTermAurelianPinnedProjectsModel alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _pins = [NSMutableArray array];
        [self load];
    }
    return self;
}

- (NSArray<iTermAurelianPinnedProject *> *)orderedPins {
    return [_pins copy];
}

- (NSString *)standardizedPath:(NSString *)path {
    return [[path stringByExpandingTildeInPath] stringByStandardizingPath];
}

- (nullable iTermAurelianPinnedProject *)pinForPath:(NSString *)path {
    NSString *needle = [self standardizedPath:path];
    for (iTermAurelianPinnedProject *pin in _pins) {
        if ([[self standardizedPath:pin.path] isEqualToString:needle]) {
            return pin;
        }
    }
    return nil;
}

- (nullable iTermAurelianPinnedProject *)pinForIdentifier:(NSString *)identifier {
    for (iTermAurelianPinnedProject *pin in _pins) {
        if ([pin.identifier isEqualToString:identifier]) {
            return pin;
        }
    }
    return nil;
}

- (BOOL)isPinnedPath:(NSString *)path {
    return [self pinForPath:path] != nil;
}

- (void)pinPath:(NSString *)path {
    NSString *standardized = [self standardizedPath:path];
    if (!standardized.length || [self pinForPath:standardized]) {
        return;
    }
    if (_pins.count >= kPinnedProjectsSoftCap) {
        return;
    }
    iTermAurelianPinnedProject *pin = [[iTermAurelianPinnedProject alloc] init];
    pin.identifier = [[NSUUID UUID] UUIDString];
    pin.path = standardized;
    pin.pinnedAt = [NSDate timeIntervalSinceReferenceDate];
    [_pins addObject:pin];
    [self save];
}

- (void)unpinIdentifier:(NSString *)identifier {
    iTermAurelianPinnedProject *pin = [self pinForIdentifier:identifier];
    if (!pin) {
        return;
    }
    [_pins removeObject:pin];
    [self save];
}

- (void)setTitle:(nullable NSString *)title forIdentifier:(NSString *)identifier {
    iTermAurelianPinnedProject *pin = [self pinForIdentifier:identifier];
    if (!pin) {
        return;
    }
    NSString *trimmed = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    pin.title = trimmed.length ? trimmed : nil;
    [self save];
}

- (void)moveIdentifier:(NSString *)identifier by:(NSInteger)delta {
    iTermAurelianPinnedProject *pin = [self pinForIdentifier:identifier];
    if (!pin || delta == 0) {
        return;
    }
    NSInteger index = [_pins indexOfObject:pin];
    NSInteger target = index + delta;
    if (target < 0 || target >= (NSInteger)_pins.count) {
        return;
    }
    [_pins removeObjectAtIndex:index];
    [_pins insertObject:pin atIndex:target];
    [self save];
}

#pragma mark - Persistence

- (void)load {
    [_pins removeAllObjects];
    NSArray *stored = [[NSUserDefaults standardUserDefaults] objectForKey:kPinnedProjectsDefaultsKey];
    if (![stored isKindOfClass:NSArray.class]) {
        return;
    }
    for (NSDictionary *dict in stored) {
        iTermAurelianPinnedProject *pin = [iTermAurelianPinnedProject fromDictionary:dict];
        if (pin) {
            [_pins addObject:pin];
        }
    }
}

- (void)save {
    NSMutableArray<NSDictionary *> *dicts = [NSMutableArray array];
    for (iTermAurelianPinnedProject *pin in _pins) {
        [dicts addObject:pin.dictionaryValue];
    }
    [[NSUserDefaults standardUserDefaults] setObject:dicts forKey:kPinnedProjectsDefaultsKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:iTermAurelianPinnedProjectsDidChangeNotification
                                                        object:self];
}

@end
