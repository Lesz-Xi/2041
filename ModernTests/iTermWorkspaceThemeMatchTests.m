#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspacePairedTheme.h"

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
    _savedMainView = [NSUserDefaults.standardUserDefaults objectForKey:kMainViewKey];
    _savedAppearance = [NSUserDefaults.standardUserDefaults objectForKey:kAppearanceKey];
}

- (void)tearDown {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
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
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
    [NSUserDefaults.standardUserDefaults setObject:@"sepia" forKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
    [NSUserDefaults.standardUserDefaults setObject:@"match" forKey:kMainViewKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), iTermWorkspaceMainViewThemeMatchAppearance);
}

- (void)testMatchingResolvesToTheAppearancesTerminal {
    [NSUserDefaults.standardUserDefaults setObject:@"match" forKey:kMainViewKey];
    [NSUserDefaults.standardUserDefaults setObject:@"material-dark" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"black");
    [NSUserDefaults.standardUserDefaults setObject:@"carbon" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"carbon");
}

- (void)testOnlyAnAppearanceWithNoLookOfItsOwnFollowsTheSystem {
    for (NSString *named in @[ @"light", @"material-light", @"dark", @"material-dark", @"graphite", @"carbon" ]) {
        XCTAssertFalse(iTermWorkspaceAppearanceFollowsSystem(named), @"%@", named);
    }
    XCTAssertTrue(iTermWorkspaceAppearanceFollowsSystem(@"auto"));
    XCTAssertTrue(iTermWorkspaceAppearanceFollowsSystem(@"sepia"));
    XCTAssertTrue(iTermWorkspaceAppearanceFollowsSystem(nil));
}

- (void)testFollowingTheSystemIsExactlyWhenTheMatchingTerminalDependsOnIt {
    // A macOS light/dark flip reposts the theme only when the Appearance
    // follows the system; that must be exactly when the Appearance's own
    // terminal changes with the system's look, or a flip is missed or wasted.
    for (NSString *appearance in @[ @"light", @"material-light", @"dark", @"material-dark",
                                    @"graphite", @"carbon", @"auto", @"sepia" ]) {
        const BOOL depends = ![iTermWorkspaceMainViewThemeForAppearance(appearance, YES)
                                  isEqualToString:iTermWorkspaceMainViewThemeForAppearance(appearance, NO)];
        XCTAssertEqual(iTermWorkspaceAppearanceFollowsSystem(appearance), depends, @"%@", appearance);
    }
}

- (void)testAnExplicitTerminalOverridesTheAppearance {
    // How a light sheet keeps a dark well: choose the terminal yourself.
    [NSUserDefaults.standardUserDefaults setObject:@"carbon" forKey:kMainViewKey];
    [NSUserDefaults.standardUserDefaults setObject:@"material-light" forKey:kAppearanceKey];
    XCTAssertEqualObjects(iTermWorkspaceMainViewThemeChoice(), @"carbon");
    XCTAssertEqualObjects(iTermWorkspaceMainViewResolvedTheme(), @"carbon");
}

@end
