//
//  iTermWorkspaceAttention.h
//  iTerm2
//
//  Who needs you. Each session's agent reports its state through the tab
//  status (OSC 21337, or the Claude Code cc-status hook); this turns that
//  report, and whether you have looked since, into the one mark its sidebar
//  row shows: waiting for you, working, done or failed. A session that
//  reports nothing gets no mark: waiting is never guessed from output.
//  Main thread only; no I/O.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, iTermWorkspaceAttentionState) {
    iTermWorkspaceAttentionStateNone = 0,
    iTermWorkspaceAttentionStateWorking,
    iTermWorkspaceAttentionStateWaiting,
    iTermWorkspaceAttentionStateDone,
    iTermWorkspaceAttentionStateFailed,
};

// The sidebar's name for a state ("waiting", "done", ...), or nil for none.
NSString * _Nullable iTermWorkspaceAttentionStateName(iTermWorkspaceAttentionState state);

// What a reported status text says, read the way the Session Status tool
// reads it (by word, ignoring case). Idle, empty and unrecognised text are
// none.
iTermWorkspaceAttentionState iTermWorkspaceAttentionStateForStatusText(NSString * _Nullable statusText);

@interface iTermWorkspaceAttention : NSObject

+ (instancetype)sharedInstance;

// Records a session's latest report. `focused` is YES while you are looking
// at that session, so it finishing or failing in front of you leaves no mark.
// Working followed by an explicit "idle" while you are elsewhere becomes done;
// a cleared status (the reporter went away) never does. Returns YES when the
// session's state or reason changed.
- (BOOL)updateSessionID:(NSString *)sessionID
             statusText:(nullable NSString *)statusText
                 detail:(nullable NSString *)detail
                focused:(BOOL)focused;

// You looked at the session: done and failed clear. Waiting stays until the
// agent itself moves on. Returns YES when the mark changed.
- (BOOL)noteSessionSeen:(NSString *)sessionID;

// The session closed.
- (void)forgetSessionID:(NSString *)sessionID;

- (iTermWorkspaceAttentionState)stateForSessionID:(NSString *)sessionID;

// The agent's one-line reason (its status detail), kept only while the
// session needs you: waiting, done or failed.
- (nullable NSString *)reasonForSessionID:(NSString *)sessionID;

// When the session entered its current state; orders the jump queue, oldest
// waiting first.
- (nullable NSDate *)sinceForSessionID:(NSString *)sessionID;

// The sessions among `sessionIDs` that need you, in the order the jump key
// visits them: waiting, then failed, then done, each oldest first.
- (NSArray<NSString *> *)jumpOrderForSessionIDs:(NSArray<NSString *> *)sessionIDs;

// How many of `sessionIDs` need you: waiting, failed or done, exactly the
// sessions the jump visits. The header's count.
- (NSUInteger)needsYouCountForSessionIDs:(NSArray<NSString *> *)sessionIDs;

@end

NS_ASSUME_NONNULL_END
