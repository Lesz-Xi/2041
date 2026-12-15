#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspaceRailView.h"

// The rail outlives its window controller (its web view retains it as a
// message handler), and pushes sidebar state a moment after it is asked to.
// Closing a window's last tab freed the controller while a push was pending;
// the push then read the rail's `assign` delegate and crashed (EXC_BAD_ACCESS
// in -pushSidebarStateNow, found in the Phase 4 live check, 2026-12-15).
@interface iTermWorkspaceRailViewDelegateTests : XCTestCase
@end

@interface iTermWorkspaceRailViewDelegateStandIn : NSObject <iTermWorkspaceRailViewDelegate>
@end

@implementation iTermWorkspaceRailViewDelegateStandIn
@end

@implementation iTermWorkspaceRailViewDelegateTests

- (void)testTheRailDoesNotKeepItsDelegatePastItsLife {
    iTermWorkspaceRailView *rail = [[iTermWorkspaceRailView alloc] initWithFrame:NSMakeRect(0, 0, 240, 600)];
    @autoreleasepool {
        iTermWorkspaceRailViewDelegateStandIn *controller = [[iTermWorkspaceRailViewDelegateStandIn alloc] init];
        rail.delegate = controller;
        XCTAssertEqual(rail.delegate, controller);
    }
    // The window controller is gone; the rail, still alive, must see nil.
    XCTAssertNil(rail.delegate);
}

- (void)testTheRailIsFreedWhenNothingHoldsIt {
    // Its web view's content controller kept the rail as the "sidebar" message
    // handler, and the rail kept the web view: each closed window kept its rail.
    __weak iTermWorkspaceRailView *weakRail = nil;
    @autoreleasepool {
        iTermWorkspaceRailView *rail = [[iTermWorkspaceRailView alloc] initWithFrame:NSMakeRect(0, 0, 240, 600)];
        weakRail = rail;
    }
    // WebKit may let go on a later turn of the run loop.
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:3];
    while (weakRail && limit.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    XCTAssertNil(weakRail, @"Nothing holds the rail, so it is freed");
}

@end
