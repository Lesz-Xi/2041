#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspaceChromeMetrics.h"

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
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    _savedWell = [defaults objectForKey:kWellKey];
    _savedZoom = [defaults objectForKey:kZoomKey];
    [defaults removeObjectForKey:kZoomKey];
}

- (void)tearDown {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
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
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kWellKey];
    XCTAssertTrue(iTermWorkspaceChromeShowsTerminalWell());
    XCTAssertFalse(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900)), NSEdgeInsetsZero));
}

- (void)testOffLeavesTheWholeSpace {
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:kWellKey];
    XCTAssertFalse(iTermWorkspaceChromeShowsTerminalWell());
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900)), NSEdgeInsetsZero));
}

- (void)testOnInsetsByMarginAndPaddingWithHalfAMarginOnTop {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:kWellKey];
    const NSEdgeInsets insets = iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900));
    XCTAssertEqual(insets.left, 18);
    XCTAssertEqual(insets.right, 18);
    XCTAssertEqual(insets.bottom, 18);
    XCTAssertEqual(insets.top, 13);
}

- (void)testThePaddingClearsTheRoundedCornersAtEveryZoom {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:kWellKey];
    for (NSNumber *zoom in @[ @80, @100, @120, @140 ]) {
        [NSUserDefaults.standardUserDefaults setObject:zoom forKey:kZoomKey];
        XCTAssertGreaterThanOrEqual(iTermWorkspaceTerminalWellPadding(),
                                    0.3 * iTermWorkspaceTerminalWellRadius(),
                                    @"zoom %@", zoom);
    }
}

- (void)testTheInsetsFollowAppZoom {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:kWellKey];
    [NSUserDefaults.standardUserDefaults setObject:@140 forKey:kZoomKey];
    const NSEdgeInsets insets = iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 900));
    XCTAssertEqual(insets.left, 25);
    XCTAssertEqual(insets.top, 18);
    XCTAssertEqual(iTermWorkspaceTerminalWellRadius(), 20);
}

- (void)testASmallWindowKeepsTheWholeSpace {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:kWellKey];
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(639, 900)), NSEdgeInsetsZero));
    XCTAssertTrue(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(1440, 359)), NSEdgeInsetsZero));
    XCTAssertFalse(NSEdgeInsetsEqual(iTermWorkspaceTerminalWellInsets(NSMakeSize(640, 360)), NSEdgeInsetsZero));
}

@end
