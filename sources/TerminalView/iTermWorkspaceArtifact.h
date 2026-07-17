//
//  iTermWorkspaceArtifact.h
//  iTerm2
//
//  Shared typed model for the sidecar Context panel's Artifacts list. An
//  Artifact is a produced, digest-identified thing (the live code-change
//  working set, or a .aurelian/ledger/*.md doc). Approval is a human
//  admit/revoke decision bound to one exact digest, never to "the artifact"
//  in the abstract; Gate is derived from the two, never set directly.
//
//  Deliberately keeps a fourth, distinct concept out of this model:
//  Evaluation. v1 has no automated evaluator, so every artifact is always
//  "not evaluated" — that string lives in the renderer, not here, so an
//  admitted artifact can never be mistaken for a verified one.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, iTermWorkspaceArtifactKind) {
    iTermWorkspaceArtifactKindCodeChange,
    iTermWorkspaceArtifactKindPlan,
    iTermWorkspaceArtifactKindDebug,
    iTermWorkspaceArtifactKindLearn,
    iTermWorkspaceArtifactKindResearch,
    iTermWorkspaceArtifactKindLedgerOther,  // recognized ledger doc, unrecognized artifact_type
};

// Derived, never stored independently of (currentDigest, approval).
//
// Locked and Blocked are deliberately distinct, matching the Twin-Sparrow
// coding-agent's reviewable-artifact-contract state diagram: Locked means "no
// verdict yet" (nothing has run), Blocked means "a required check ran against
// this exact digest and failed." v1 has no Evaluation step (see the header
// note above), so nothing can ever produce a failure — every artifact that
// isn't Stale or Ready is Locked, never Blocked. iTermWorkspaceArtifactGateBlocked
// is reserved for when an evaluator is added; it has no producer today and
// -gate below never returns it. Kept in the vocabulary now so a future
// evaluator doesn't require a gate-state renumbering or a UI-copy remap.
typedef NS_ENUM(NSInteger, iTermWorkspaceArtifactGate) {
    iTermWorkspaceArtifactGateLocked,   // no digest yet, or produced but never admitted — no verdict yet
    iTermWorkspaceArtifactGateBlocked,  // reserved: a required evaluation ran against the current digest and failed
    iTermWorkspaceArtifactGateStale,    // admitted a prior digest; content has since changed
    iTermWorkspaceArtifactGateReady,    // admitted at the current digest
};

// A human admit decision bound to one exact digest.
@interface iTermWorkspaceArtifactApproval : NSObject
@property(nonatomic, copy) NSString *approvedDigest;
@property(nonatomic) NSTimeInterval approvedAt;
@end

@interface iTermWorkspaceArtifact : NSObject
// "codechange:<repoRoot>" for the synthetic code-change artifact, or the
// ledger file's absolute path — stable, unique per artifact identity.
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic) iTermWorkspaceArtifactKind kind;
@property(nonatomic, copy) NSString *title;
// Full hex SHA-256 over the artifact's canonical current content.
@property(nonatomic, copy, nullable) NSString *currentDigest;
@property(nonatomic, readonly) NSString *digestShort;  // first 8 hex chars, "" if no digest
@property(nonatomic, copy, nullable) NSString *path;   // nil for the code-change artifact
@property(nonatomic, copy, nullable) NSString *summary;  // e.g. "12 changed", or a ledger doc title
// Full body, ledger artifacts only (nil for the code-change artifact, whose
// expansion reuses the existing git-Changes file list instead). Carried
// inline rather than fetched on demand: this is native view-model memory,
// not an LLM prompt window, and ledger markdown docs are small.
@property(nonatomic, copy, nullable) NSString *contents;
@property(nonatomic, nullable) iTermWorkspaceArtifactApproval *approval;  // nil = never admitted
@property(nonatomic, readonly) iTermWorkspaceArtifactGate gate;
@end

NS_ASSUME_NONNULL_END
