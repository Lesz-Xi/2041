#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspaceChromeMetrics.h"
#import "../sources/Settings/iTermUserDefaults.h"

// Minimal's terminal well: how far the terminal sits in from the space
// reserved for it, and that the square terminal never shows past the well's
// rounded corners.
@interface iTermWorkspaceTerminalWellTests : XCTestCase
@end

static NSString *const kWellKey = @"NoSyncWorkspaceTerminalWell";
static NSString *const kZoomKey = @"NoSyncWorkspaceChromeZoomPercent";

@implementation iTermWorkspaceTerminalWellTests {
    id _savedWell;
    id _savedZoom;
}

- (void)setUp {
    [super setUp];
    NSUserDefaults *defaults = [iTermUserDefaults userDefaults];
    _savedWell = [defaults objectForKey:kWellKey];
    _savedZoom = [defaults objectForKey:kZoomKey];
    [defaults removeObjectForKey:kZoomKey];
}

- (void)tearDown {
    NSUserDefaults *defaults = [iTermUserDefaults userDefaults];
    for (NSString *key in @[ kWellKey, kZoomKey ]) {
        id saved = [key isEqualToString:kWellKey] ? _savedWell : _savedZoom;
        if (saved) {
            [defaults setObject:saved forKey:key];
        } else {
            [defaults removeObjectForKey:key];
        }
    }
    [super tearDown];
}

- (void)testOnByDefault {
    [[iTermUserDefaults userDefaults] removeObjectForKey:kWellKey];
    XCTAssertTrue(iTermWorkspaceChromeShowsTerminalWell());
    XCTAssertFalse(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900)), NSEdgeInsetsZero));
}

- (void)testOffLeavesTheWholeSpace {
    [[iTermUserDefaults userDefaults] setBool:NO forKey:kWellKey];
    XCTAssertFalse(iTermWorkspaceChromeShowsTerminalWell());
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900)), NSEdgeInsetsZero));
}

- (void)testOnInsetsByMarginAndPaddingWithHalfAMarginOnTop {
    [[iTermUserDefaults userDefaults] setBool:YES forKey:kWellKey];
    const NSEdgeInsets insets = iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900));
    XCTAssertEqual(insets.left, 18);
    XCTAssertEqual(insets.right, 18);
    XCTAssertEqual(insets.bottom, 18);
    XCTAssertEqual(insets.top, 13);
}

- (void)testThePaddingClearsTheRoundedCornersAtEveryZoom {
    [[iTermUserDefaults userDefaults] setBool:YES forKey:kWellKey];
    for (NSNumber *zoom in @[ @80, @100, @120, @140 ]) {
        [[iTermUserDefaults userDefaults] setObject:zoom forKey:kZoomKey];
        XCTAssertGreaterThanOrEqual(iTermWorkspaceTerminalWellPadding(),
                                    0.3 * iTermWorkspaceTerminalWellRadius(),
                                    @"zoom %@", zoom);
    }
}

- (void)testTheInsetsFollowAppZoom {
    [[iTermUserDefaults userDefaults] setBool:YES forKey:kWellKey];
    [[iTermUserDefaults userDefaults] setObject:@140 forKey:kZoomKey];
    const NSEdgeInsets insets = iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900));
    XCTAssertEqual(insets.left, 25);
    XCTAssertEqual(insets.top, 18);
    XCTAssertEqual(iTermWorkspaceTerminalWellRadius(), 20);
}

- (void)testASmallWindowKeepsTheWholeSpace {
    [[iTermUserDefaults userDefaults] setBool:YES forKey:kWellKey];
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(639, 900)), NSEdgeInsetsZero));
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 359)), NSEdgeInsetsZero));
    XCTAssertFalse(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(640, 360)), NSEdgeInsetsZero));
}

@end
