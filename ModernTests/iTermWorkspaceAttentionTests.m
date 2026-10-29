#import <XCTest/XCTest.h>
#import "../sources/TerminalView/iTermWorkspaceAttention.h"

// Who needs you: how a session's reported status, and whether you looked,
// becomes its sidebar mark.
@interface iTermWorkspaceAttentionTests : XCTestCase
@end

@implementation iTermWorkspaceAttentionTests {
    iTermWorkspaceAttention *_attention;
}

- (void)setUp {
    [super setUp];
    _attention = [[iTermWorkspaceAttention alloc] init];
}

- (void)testStatusTextReadsByWordAndNeverGuessesWaiting {
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"waiting"), iTermWorkspaceAttentionStateWaiting);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"needs approval"), iTermWorkspaceAttentionStateWaiting);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@" Working "), iTermWorkspaceAttentionStateWorking);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"finished"), iTermWorkspaceAttentionStateDone);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"error while waiting"), iTermWorkspaceAttentionStateFailed);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"idle"), iTermWorkspaceAttentionStateNone);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(nil), iTermWorkspaceAttentionStateNone);
    XCTAssertEqual(iTermWorkspaceAttentionStateForStatusText(@"truncated"), iTermWorkspaceAttentionStateNone);
    XCTAssertEqualObjects(iTermWorkspaceAttentionStateName(iTermWorkspaceAttentionStateWaiting), @"waiting");
    XCTAssertNil(iTermWorkspaceAttentionStateName(iTermWorkspaceAttentionStateNone));
}

- (void)testSilentSessionIsNeverMarked {
    XCTAssertFalse([_attention updateSessionID:@"s" statusText:nil detail:nil focused:NO]);
    XCTAssertFalse([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
    XCTAssertNil([_attention sinceForSessionID:@"s"]);
}

- (void)testWaitingKeepsItsReasonAndOnlyTheAgentClearsIt {
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"waiting" detail:@"approve: push PR #14" focused:NO]);
    XCTAssertEqualObjects([_attention reasonForSessionID:@"s"], @"approve: push PR #14");
    XCTAssertFalse([_attention noteSessionSeen:@"s"]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateWaiting);
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"working" detail:nil focused:NO]);
    XCTAssertNil([_attention reasonForSessionID:@"s"]);
}

- (void)testWorkThatGoesQuietWhileYouAreElsewhereIsDoneUntilYouLook {
    [_attention updateSessionID:@"s" statusText:@"working" detail:nil focused:NO];
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateDone);
    XCTAssertFalse([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO]);
    XCTAssertTrue([_attention noteSessionSeen:@"s"]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
}

- (void)testOnlyAnExplicitIdleTurnsWorkIntoDone {
    // A cleared status means the reporter went away (a crash, a kill, a new
    // shell prompt), not that the work finished.
    [_attention updateSessionID:@"s" statusText:@"working" detail:nil focused:NO];
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:nil detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);

    [_attention updateSessionID:@"u" statusText:@"working" detail:nil focused:NO];
    XCTAssertTrue([_attention updateSessionID:@"u" statusText:@"reading files" detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"u"], iTermWorkspaceAttentionStateNone);
}

- (void)testAClearedStatusKeepsAnUnseenResult {
    [_attention updateSessionID:@"s" statusText:@"working" detail:nil focused:NO];
    [_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO];
    XCTAssertFalse([_attention updateSessionID:@"s" statusText:nil detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateDone);
}

- (void)testAReasonIsBoundedWithoutSplittingACharacter {
    NSString *flood = [[@"" stringByPaddingToLength:500 withString:@"a" startingAtIndex:0] stringByAppendingString:@"👋🏽"];
    [_attention updateSessionID:@"s" statusText:@"waiting" detail:flood focused:NO];
    NSString *reason = [_attention reasonForSessionID:@"s"];
    XCTAssertLessThanOrEqual(reason.length, 200u);
    XCTAssertTrue([reason hasSuffix:@"…"]);
    NSString *edge = [[@"" stringByPaddingToLength:198 withString:@"a" startingAtIndex:0] stringByAppendingString:@"👋🏽 tail"];
    [_attention updateSessionID:@"e" statusText:@"waiting" detail:edge focused:NO];
    NSString *cut = [_attention reasonForSessionID:@"e"];
    XCTAssertNotNil([cut dataUsingEncoding:NSUTF8StringEncoding]);
    XCTAssertFalse([cut containsString:@"\uFFFD"]);
}

- (void)testFinishingInFrontOfYouLeavesNoMark {
    [_attention updateSessionID:@"s" statusText:@"working" detail:nil focused:YES];
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:YES]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
}

- (void)testAnUnseenFailureOutlastsIdleAndClearsWhenSeen {
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"failed" detail:@"npm test, 3 failing" focused:NO]);
    XCTAssertFalse([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateFailed);
    XCTAssertEqualObjects([_attention reasonForSessionID:@"s"], @"npm test, 3 failing");
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:YES]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
}

- (void)testAnAnsweredQuestionIsNotDone {
    [_attention updateSessionID:@"s" statusText:@"waiting" detail:@"pick A or B" focused:NO];
    XCTAssertTrue([_attention updateSessionID:@"s" statusText:@"idle" detail:nil focused:NO]);
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
}

- (void)testTheJumpVisitsWaitingThenFailedThenDoneEachOldestFirst {
    [_attention updateSessionID:@"done" statusText:@"working" detail:nil focused:NO];
    [_attention updateSessionID:@"done" statusText:@"idle" detail:nil focused:NO];
    [_attention updateSessionID:@"wait-old" statusText:@"waiting" detail:@"first" focused:NO];
    [_attention updateSessionID:@"failed" statusText:@"failed" detail:nil focused:NO];
    [_attention updateSessionID:@"busy" statusText:@"working" detail:nil focused:NO];
    [NSThread sleepForTimeInterval:0.002];
    [_attention updateSessionID:@"wait-new" statusText:@"waiting" detail:@"second" focused:NO];
    NSArray<NSString *> *all = @[ @"busy", @"wait-new", @"done", @"failed", @"wait-old", @"silent" ];
    XCTAssertEqualObjects([_attention jumpOrderForSessionIDs:all],
                          (@[ @"wait-old", @"wait-new", @"failed", @"done" ]));
    // Only the given sessions count: another window's are not this header's.
    XCTAssertEqualObjects(([_attention jumpOrderForSessionIDs:@[ @"done", @"busy" ]]), @[ @"done" ]);
    // The header counts exactly what the jump visits, so a turn that finished
    // while you were elsewhere counts as well as a question.
    XCTAssertEqual([_attention needsYouCountForSessionIDs:all], 4u);
    XCTAssertEqual(([_attention needsYouCountForSessionIDs:@[ @"done", @"busy" ]]), 1u);
}

- (void)testForgettingAClosedSessionDropsItsEntry {
    [_attention updateSessionID:@"s" statusText:@"waiting" detail:nil focused:NO];
    XCTAssertNotNil([_attention sinceForSessionID:@"s"]);
    [_attention forgetSessionID:@"s"];
    XCTAssertEqual([_attention stateForSessionID:@"s"], iTermWorkspaceAttentionStateNone);
    XCTAssertNil([_attention sinceForSessionID:@"s"]);
}

@end
