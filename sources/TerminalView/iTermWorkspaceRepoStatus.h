//
//  iTermWorkspaceRepoStatus.h
//  iTerm2
//
//  The state of the git repository the current shell is standing in: its
//  name, branch, how far it is from its upstream and how many paths have
//  changed. The main header shows it as one quiet line; nothing here writes
//  to a repository or talks to the network.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// An immutable snapshot, as `git status` sees the repository.
@interface iTermWorkspaceRepoStatus : NSObject
@property(nonatomic, readonly, copy) NSString *rootPath;
// The root folder's name.
@property(nonatomic, readonly, copy) NSString *name;
// Nil while HEAD is detached; headShort then names the commit.
@property(nonatomic, readonly, copy, nullable) NSString *branch;
@property(nonatomic, readonly, copy, nullable) NSString *headShort;
@property(nonatomic, readonly, copy, nullable) NSString *upstream;
@property(nonatomic, readonly) NSInteger ahead;
@property(nonatomic, readonly) NSInteger behind;
// Staged, unstaged and untracked paths, each counted once.
@property(nonatomic, readonly) NSInteger changedCount;
@property(nonatomic, readonly) NSInteger conflictedCount;
// The repository's web page, derived from its remote. Nil for local-only
// repositories and remotes whose form is not recognised.
@property(nonatomic, readonly, copy, nullable) NSURL *webURL;

- (BOOL)isEqualToStatus:(nullable iTermWorkspaceRepoStatus *)other;
@end

// Pure. Parses `git status --porcelain=v2 --branch -z`.
iTermWorkspaceRepoStatus * _Nullable iTermWorkspaceRepoStatusFromPorcelainV2(NSData *output,
                                                                             NSString *rootPath,
                                                                             NSURL * _Nullable webURL);

// Pure. The https page for a remote in scp form (git@host:owner/repo.git),
// ssh:// or https:// form, without credentials. Nil for local paths.
NSURL * _Nullable iTermWorkspaceRepoWebURLForRemote(NSString * _Nullable remote);

// The branch's page on GitHub or GitLab; nil elsewhere or when detached.
NSURL * _Nullable iTermWorkspaceRepoWebURLForBranch(iTermWorkspaceRepoStatus *status);

// "GitHub", "GitLab", "Bitbucket" or nil, from the web URL's host.
NSString * _Nullable iTermWorkspaceRepoHostName(iTermWorkspaceRepoStatus *status);

// Posted on the main thread when a monitor's status changes; object is the monitor.
extern NSString *const iTermWorkspaceRepoMonitorDidChangeNotification;

// Follows the repository of one directory at a time. git runs on a private
// queue when the directory moves to another repository, when files under the
// repository change (FSEvents, debounced) and on a slow safety poll. It runs
// with optional locks and fsmonitor disabled, so it never holds the index lock
// against the user. `git status` would still run a clean or process filter the
// repository configures for itself, so a repository whose own config defines
// one gets no line; neither does a directory on a network volume.
@interface iTermWorkspaceRepoMonitor : NSObject
@property(nonatomic, readonly, nullable) iTermWorkspaceRepoStatus *status;

// Starts following the repository that contains `directory`; nil stops.
// Cheap to call repeatedly with the same directory.
- (void)followDirectory:(nullable NSString *)directory;
// Re-reads the status soon (e.g. when the window becomes key).
- (void)refreshSoon;
- (void)stop;
@end

// Posted on the main thread when a repository's cached status changes;
// userInfo[iTermWorkspaceGitStatusRootKey] is the repository root.
extern NSString *const iTermWorkspaceGitStatusCacheDidChangeNotification;
extern NSString *const iTermWorkspaceGitStatusRootKey;

// git status for the Files rail and the Files tree, which read it on the main
// thread. A read never runs git: it answers from the cache and, when the
// answer is missing or stale, asks for a refresh on a background queue; a
// refresh that changes the answer posts the notification above. One refresh
// per repository at a time, spaced by at least ten times its last duration and
// bounded by a timeout. None in a repository that configures its own filters or
// on a network volume. Untracked directories are listed once, not file by file.
@interface iTermWorkspaceGitStatusCache : NSObject
+ (instancetype)sharedInstance;
// Main thread. Entries under `directory` from the last refresh of its
// repository, each {"path": absolute path, "xy": porcelain v1 code,
// "directory": YES for an untracked directory}, paths spelled under
// `directory` as the caller spelled it; nil while not known yet (for good in a
// repository where status never runs) or when `directory` is not in a
// repository, so an empty array always means git answered "nothing changed".
// `repoRoot` receives the root when known, even while the entries are not.
- (nullable NSArray<NSDictionary<NSString *, id> *> *)entriesUnderDirectory:(NSString *)directory
                                                                    repoRoot:(NSString * _Nullable * _Nullable)repoRoot;
// Main thread. Files under `directory` changed: its repository's next read
// refreshes it, still spaced as above.
- (void)invalidateDirectory:(NSString *)directory;
// Main thread. The root of the repository containing `directory`, once known.
// A change notification's root is compared against this, not against the
// directory's spelling, which can differ (/tmp and /private/tmp, symlinks).
- (nullable NSString *)repositoryRootForDirectory:(NSString *)directory;
@end

// YES when `path` is `directory` or lies inside it.
BOOL iTermWorkspacePathIsInside(NSString *path, NSString *directory);

NS_ASSUME_NONNULL_END
