//
//  iTermWorkspaceArtifact.m
//  iTerm2
//

#import "iTermWorkspaceArtifact.h"

@implementation iTermWorkspaceArtifactApproval
@end

@implementation iTermWorkspaceArtifact

- (NSString *)digestShort {
    if (self.currentDigest.length < 8) {
        return self.currentDigest ?: @"";
    }
    return [self.currentDigest substringToIndex:8];
}

- (iTermWorkspaceArtifactGate)gate {
    // No Evaluation step exists in v1 (see header note), so nothing here can
    // ever return iTermWorkspaceArtifactGateBlocked — that state is reserved
    // for a future evaluator's failure signal, not reachable today.
    if (!self.currentDigest.length) {
        return iTermWorkspaceArtifactGateLocked;
    }
    if (!self.approval) {
        return iTermWorkspaceArtifactGateLocked;
    }
    if (![self.approval.approvedDigest isEqualToString:self.currentDigest]) {
        return iTermWorkspaceArtifactGateStale;
    }
    return iTermWorkspaceArtifactGateReady;
}

@end
