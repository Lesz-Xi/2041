#import <XCTest/XCTest.h>
#import "../sources/Aurelian/iTermAurelianProjectsModel.h"

@interface iTermAurelianProjectIdentityTests : XCTestCase
@end

@implementation iTermAurelianProjectIdentityTests

- (void)testSerializedProjectIdentitySurvivesReconstruction {
    NSString *identifier = NSUUID.UUID.UUIDString;
    iTermAurelianProject *first = [iTermAurelianProject fromDictionary:@{@"path": @"/fixture/project", @"identifier": identifier}];
    iTermAurelianProject *restored = [iTermAurelianProject fromDictionary:first.dictionaryValue];
    XCTAssertEqualObjects(first.identifier, identifier);
    XCTAssertEqualObjects(restored.identifier, identifier);
}

- (void)testLegacyDisplayIdentityIsNotDurableUntilExplicitlySaved {
    NSDictionary *legacy = @{@"path": @"/fixture/legacy"};
    iTermAurelianProject *first = [iTermAurelianProject fromDictionary:legacy];
    iTermAurelianProject *second = [iTermAurelianProject fromDictionary:legacy];
    XCTAssertNotEqualObjects(first.identifier, second.identifier);
    XCTAssertNil(legacy[@"identifier"]);
    iTermAurelianProject *restored = [iTermAurelianProject fromDictionary:first.dictionaryValue];
    XCTAssertEqualObjects(first.identifier, restored.identifier);
}

- (void)testPersistedSnapshotExcludesGeneratedAndMalformedIdentitiesWithoutMigration {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSDictionary *oldArguments = [defaults volatileDomainForName:NSArgumentDomain] ?: @{};
    NSString *identifier = NSUUID.UUID.UUIDString;
    NSArray *records = @[
        @{@"path": @"/fixture/current", @"identifier": identifier},
        @{@"path": @"/fixture/current", @"identifier": identifier},
        @{@"path": @"/fixture/legacy"},
        @{@"path": @"/fixture/blank", @"identifier": @""},
        @{@"identifier": NSUUID.UUID.UUIDString},
        @{@"path": @"/fixture/bad", @"identifier": @123},
        @"invalid-record"
    ];
    NSMutableDictionary *arguments = [oldArguments mutableCopy];
    arguments[@"NoSyncAurelianPinnedProjects"] = records;
    [defaults setVolatileDomain:arguments forName:NSArgumentDomain];
    @try {
        iTermAurelianProjectsModel *model = [[iTermAurelianProjectsModel alloc] init];
        XCTAssertEqualObjects(model.persistedProjectIdentifiers, (@[identifier]));
        XCTAssertEqualObjects([defaults objectForKey:@"NoSyncAurelianPinnedProjects"], records);
        iTermAurelianProjectsModel *recreated = [[iTermAurelianProjectsModel alloc] init];
        XCTAssertEqualObjects(recreated.persistedProjectIdentifiers, model.persistedProjectIdentifiers);
    } @finally {
        [defaults setVolatileDomain:oldArguments forName:NSArgumentDomain];
    }
}
@end
