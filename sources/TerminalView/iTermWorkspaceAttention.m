//
//  iTermWorkspaceAttention.m
//  iTerm2
//

#import "iTermWorkspaceAttention.h"

NSString *iTermWorkspaceAttentionStateName(iTermWorkspaceAttentionState state) {
    switch (state) {
        case iTermWorkspaceAttentionStateNone:
            return nil;
        case iTermWorkspaceAttentionStateWorking:
            return @"working";
        case iTermWorkspaceAttentionStateWaiting:
            return @"waiting";
        case iTermWorkspaceAttentionStateDone:
            return @"done";
        case iTermWorkspaceAttentionStateFailed:
            return @"failed";
    }
    return nil;
}

// A word in the text starts with one of the stems ("waiting" has "wait"), so
// "truncated" never reads as "run".
static BOOL iTermWorkspaceAttentionTextHasAny(NSString *text, NSArray<NSString *> *stems) {
    for (NSString *word in [text componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]) {
        for (NSString *stem in stems) {
            if ([word hasPrefix:stem]) {
                return YES;
            }
        }
    }
    return NO;
}

iTermWorkspaceAttentionState iTermWorkspaceAttentionStateForStatusText(NSString *statusText) {
    NSString *text = [[statusText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if (!text.length) {
        return iTermWorkspaceAttentionStateNone;
    }
    // Most specific first: "error while waiting" is a failure, and the
    // Session Status tool's "wait" and "work" patterns come before done.
    if (iTermWorkspaceAttentionTextHasAny(text, @[ @"fail", @"error", @"crash" ])) {
        return iTermWorkspaceAttentionStateFailed;
    }
    if (iTermWorkspaceAttentionTextHasAny(text, @[ @"wait", @"permission", @"approv", @"input", @"question" ])) {
        return iTermWorkspaceAttentionStateWaiting;
    }
    if (iTermWorkspaceAttentionTextHasAny(text, @[ @"work", @"run", @"think", @"busy" ])) {
        return iTermWorkspaceAttentionStateWorking;
    }
    if (iTermWorkspaceAttentionTextHasAny(text, @[ @"done", @"finish", @"complete", @"success" ])) {
        return iTermWorkspaceAttentionStateDone;
    }
    return iTermWorkspaceAttentionStateNone;
}

// "idle" is the only report that turns work into done. A cleared status
// means the reporter went away (it crashed, was killed, or a new shell prompt
// cleared it), and an unrecognised one says nothing about finishing.
static BOOL iTermWorkspaceAttentionTextSaysIdle(NSString *statusText) {
    NSString *text = [[statusText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    return text.length > 0 && iTermWorkspaceAttentionTextHasAny(text, @[ @"idle" ]);
}

// The reason is a single sidebar line from any program in the terminal, so
// it is bounded, and never cut through a composed character.
static NSString *iTermWorkspaceAttentionBoundedReason(NSString *reason) {
    static const NSUInteger kLimit = 200;
    if (reason.length <= kLimit) {
        return reason;
    }
    NSRange keep = [reason rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, kLimit - 1)];
    if (NSMaxRange(keep) > kLimit - 1) {
        keep = [reason rangeOfComposedCharacterSequenceAtIndex:kLimit - 1];
        keep = NSMakeRange(0, keep.location);
    }
    NSString *head = [[reason substringWithRange:keep] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return [head stringByAppendingString:@"\u2026"];
}

@interface iTermWorkspaceAttentionEntry : NSObject
@property(nonatomic) iTermWorkspaceAttentionState state;
// What the agent last said, before focus and history were applied.
@property(nonatomic) iTermWorkspaceAttentionState reported;
@property(nonatomic, copy, nullable) NSString *reason;
@property(nonatomic, strong) NSDate *since;
@end

@implementation iTermWorkspaceAttentionEntry
@end

@implementation iTermWorkspaceAttention {
    NSMutableDictionary<NSString *, iTermWorkspaceAttentionEntry *> *_entries;
}

+ (instancetype)sharedInstance {
    static iTermWorkspaceAttention *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[iTermWorkspaceAttention alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _entries = [NSMutableDictionary dictionary];
    }
    return self;
}

static BOOL iTermWorkspaceAttentionNeedsYou(iTermWorkspaceAttentionState state) {
    return (state == iTermWorkspaceAttentionStateWaiting ||
            state == iTermWorkspaceAttentionStateDone ||
            state == iTermWorkspaceAttentionStateFailed);
}

- (BOOL)updateSessionID:(NSString *)sessionID
             statusText:(NSString *)statusText
                 detail:(NSString *)detail
                focused:(BOOL)focused {
    if (!sessionID.length) {
        return NO;
    }
    iTermWorkspaceAttentionEntry *entry = _entries[sessionID];
    const iTermWorkspaceAttentionState reported = iTermWorkspaceAttentionStateForStatusText(statusText);
    if (!entry && reported == iTermWorkspaceAttentionStateNone) {
        // A session that has never reported anything stays unmarked and untracked.
        return NO;
    }
    if (!entry) {
        entry = [[iTermWorkspaceAttentionEntry alloc] init];
        entry.since = [NSDate date];
        _entries[sessionID] = entry;
    }

    iTermWorkspaceAttentionState state = reported;
    switch (reported) {
        case iTermWorkspaceAttentionStateWaiting:
        case iTermWorkspaceAttentionStateWorking:
            break;
        case iTermWorkspaceAttentionStateDone:
        case iTermWorkspaceAttentionStateFailed:
            // Finishing or failing in front of you needs no mark.
            if (focused) {
                state = iTermWorkspaceAttentionStateNone;
            }
            break;
        case iTermWorkspaceAttentionStateNone:
            if (entry.reported == iTermWorkspaceAttentionStateWorking && !focused &&
                iTermWorkspaceAttentionTextSaysIdle(statusText)) {
                // The agent said it is idle while you were elsewhere: it finished.
                state = iTermWorkspaceAttentionStateDone;
            } else if ((entry.state == iTermWorkspaceAttentionStateDone ||
                        entry.state == iTermWorkspaceAttentionStateFailed) && !focused) {
                // An unseen result stays until you look.
                state = entry.state;
            }
            break;
    }

    NSString *trimmed = [detail stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *reason = nil;
    if (iTermWorkspaceAttentionNeedsYou(state)) {
        reason = trimmed.length ? iTermWorkspaceAttentionBoundedReason(trimmed) : (state == entry.state ? entry.reason : nil);
    }

    entry.reported = reported;
    const BOOL changed = (state != entry.state ||
                          !(reason == entry.reason || [reason isEqualToString:entry.reason]));
    if (state != entry.state) {
        entry.since = [NSDate date];
    }
    entry.state = state;
    entry.reason = reason;
    return changed;
}

- (BOOL)noteSessionSeen:(NSString *)sessionID {
    if (!sessionID.length) {
        return NO;
    }
    iTermWorkspaceAttentionEntry *entry = _entries[sessionID];
    if (entry.state != iTermWorkspaceAttentionStateDone &&
        entry.state != iTermWorkspaceAttentionStateFailed) {
        return NO;
    }
    entry.state = iTermWorkspaceAttentionStateNone;
    entry.reason = nil;
    entry.since = [NSDate date];
    return YES;
}

- (void)forgetSessionID:(NSString *)sessionID {
    if (sessionID.length) {
        [_entries removeObjectForKey:sessionID];
    }
}

- (iTermWorkspaceAttentionState)stateForSessionID:(NSString *)sessionID {
    return sessionID.length ? _entries[sessionID].state : iTermWorkspaceAttentionStateNone;
}

- (NSString *)reasonForSessionID:(NSString *)sessionID {
    return sessionID.length ? _entries[sessionID].reason : nil;
}

- (NSDate *)sinceForSessionID:(NSString *)sessionID {
    return sessionID.length ? _entries[sessionID].since : nil;
}

// Waiting comes first: it is blocked on you. A failure next, then a result.
static NSInteger iTermWorkspaceAttentionJumpRank(iTermWorkspaceAttentionState state) {
    switch (state) {
        case iTermWorkspaceAttentionStateWaiting:
            return 0;
        case iTermWorkspaceAttentionStateFailed:
            return 1;
        case iTermWorkspaceAttentionStateDone:
            return 2;
        case iTermWorkspaceAttentionStateNone:
        case iTermWorkspaceAttentionStateWorking:
            return NSNotFound;
    }
    return NSNotFound;
}

- (NSArray<NSString *> *)jumpOrderForSessionIDs:(NSArray<NSString *> *)sessionIDs {
    NSMutableArray<NSString *> *needing = [NSMutableArray array];
    for (NSString *sessionID in sessionIDs) {
        if (iTermWorkspaceAttentionJumpRank([self stateForSessionID:sessionID]) != NSNotFound) {
            [needing addObject:sessionID];
        }
    }
    [needing sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        const NSInteger rankA = iTermWorkspaceAttentionJumpRank(self->_entries[a].state);
        const NSInteger rankB = iTermWorkspaceAttentionJumpRank(self->_entries[b].state);
        if (rankA != rankB) {
            return rankA < rankB ? NSOrderedAscending : NSOrderedDescending;
        }
        return [self->_entries[a].since compare:self->_entries[b].since];
    }];
    return needing;
}

- (NSUInteger)needsYouCountForSessionIDs:(NSArray<NSString *> *)sessionIDs {
    NSUInteger count = 0;
    for (NSString *sessionID in sessionIDs) {
        if (iTermWorkspaceAttentionJumpRank([self stateForSessionID:sessionID]) != NSNotFound) {
            count += 1;
        }
    }
    return count;
}

@end
