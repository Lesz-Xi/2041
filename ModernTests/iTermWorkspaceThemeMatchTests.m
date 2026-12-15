#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspacePairedTheme.h"
#import "../sources/Settings/iTermUserDefaults.h"

// The terminal main view follows the Appearance unless a terminal theme is
// chosen: each Appearance's own terminal, one tonal step from its sheet.
@interface iTermWorkspaceThemeMatchTests : XCTestCase
@end

static NSString *const kMainViewKey = @"NoSyncWorkspaceMainViewTheme";
static NSString *const kAppearanceKey = @"NoSyncWorkspaceChromeTheme";

@implementation iTermWorkspaceThemeMatchTests {
    id _savedMainView;
    id _savedAppearance;
}

- (void)setUp {
    [super setUp];
    _savedMainView = [[iTermUserDefaults userDefaults] objectForKey:kMainViewKey];
    _savedAppearance = [[iTermUserDefaults userDefaults] objectForKey:kAppearanceKey];
}

- (void)tearDown {
    NSUserDefaults *defaults = [iTermUserDefaults userDefaults];
    if (_savedMainView) {
        [defaults setObject:_savedMainView forKey:kMainViewKey];
    } else {
        [defaults removeObjectForKey:kMainViewKey];
    }
    if (_savedAppearance) {
        [defaults setObject:_savedAppearance forKey:kAppearanceKey];
    } else {
        [defaults removeObjectForKey:kAppearanceKey];
    }
    [super tearDown];
}

- (void)testEachAppearanceHasItsOwnTerminal {
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"material-light", YES), @"white");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"light", YES), @"white");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"material-dark", NO), @"black");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"dark", NO), @"black");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"graphite", NO), @"graphite");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"carbon", NO), @"carbon");
}

- (void)testAutoAndUnknownFollowTheSystemsLook {
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"auto", YES), @"black");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"auto", NO), @"white");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(nil, NO), @"white");
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeForAppearance(@"sepia", YES), @"black");
}

- (void)testUnsetOrUnknownMeansMatchAppearance {
    [[iTermUserDefaults userDefaults] removeObjectForKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
    [[iTermUserDefaults userDefaults] setObject:@"sepia" forKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
    [[iTermUserDefaults userDefaults] setObject:@"match" forKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
}

- (void)testMatchingResolvesToTheAppearancesTerminal {
    [[iTermUserDefaults userDefaults] setObject:@"match" forKey:kMainViewKey];
    [[iTermUserDefaults userDefaults] setObject:@"material-dark" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"black");
    [[iTermUserDefaults userDefaults] setObject:@"carbon" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"carbon");
}

- (void)testAnExplicitTerminalOverridesTheAppearance {
    // How a light sheet keeps a dark well: choose the terminal yourself.
    [[iTermUserDefaults userDefaults] setObject:@"carbon" forKey:kMainViewKey];
    [[iTermUserDefaults userDefaults] setObject:@"material-light" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), @"carbon");
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"carbon");
}

@end
