//
//  iTermWorkspaceRepoStatus.m
//  iTerm2
//

#import "iTermWorkspaceRepoStatus.h"

#import <CoreServices/CoreServices.h>
#import <signal.h>
#import <sys/mount.h>

NSString *const iTermWorkspaceRepoMonitorDidChangeNotification = @"iTermWorkspaceRepoMonitorDidChangeNotification";

static BOOL iTermWorkspaceRepoSame(id a, id b) {
    return a == b || [a isEqual:b];
}

#pragma mark - Status

@implementation iTermWorkspaceRepoStatus

- (instancetype)initWithRootPath:(NSString *)rootPath
                          branch:(NSString *)branch
                       headShort:(NSString *)headShort
                        upstream:(NSString *)upstream
                           ahead:(NSInteger)ahead
                          behind:(NSInteger)behind
                    changedCount:(NSInteger)changedCount
                 conflictedCount:(NSInteger)conflictedCount
                          webURL:(NSURL *)webURL {
    self = [super init];
    if (self) {
        _rootPath = [rootPath copy];
        _name = [rootPath.lastPathComponent copy];
        _branch = [branch copy];
        _headShort = [headShort copy];
        _upstream = [upstream copy];
        _ahead = ahead;
        _behind = behind;
        _changedCount = changedCount;
        _conflictedCount = conflictedCount;
        _webURL = [webURL copy];
    }
    return self;
}

- (BOOL)isEqualToStatus:(iTermWorkspaceRepoStatus *)other {
    return (other != nil &&
            [_rootPath isEqualToString:other.rootPath] &&
            iTermWorkspaceRepoSame(_branch, other.branch) &&
            iTermWorkspaceRepoSame(_headShort, other.headShort) &&
            iTermWorkspaceRepoSame(_upstream, other.upstream) &&
            _ahead == other.ahead &&
            _behind == other.behind &&
            _changedCount == other.changedCount &&
            _conflictedCount == other.conflictedCount &&
            iTermWorkspaceRepoSame(_webURL, other.webURL));
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@ %@ +%ld -%ld changed=%ld conflicted=%ld>",
            self.class, _name, _branch ?: _headShort, (long)_ahead, (long)_behind,
            (long)_changedCount, (long)_conflictedCount];
}

@end

iTermWorkspaceRepoStatus *iTermWorkspaceRepoStatusFromPorcelainV2(NSData *output, NSString *rootPath, NSURL *webURL) {
    if (!rootPath.length || !output) {
        return nil;
    }
    // Paths are raw bytes; only the ASCII headers and record kinds matter, so
    // Latin-1 (which maps every byte) is enough when UTF-8 fails.
    NSString *text = [[NSString alloc] initWithData:output encoding:NSUTF8StringEncoding] ?:
                     [[NSString alloc] initWithData:output encoding:NSISOLatin1StringEncoding];
    NSString *oid = nil;
    NSString *head = nil;
    NSString *upstream = nil;
    NSInteger ahead = 0;
    NSInteger behind = 0;
    NSInteger changed = 0;
    NSInteger conflicted = 0;
    NSArray<NSString *> *records = [text componentsSeparatedByString:@"\0"];
    for (NSUInteger i = 0; i < records.count; i++) {
        NSString *record = records[i];
        if (record.length == 0) {
            continue;
        }
        if ([record hasPrefix:@"# branch.oid "]) {
            oid = [record substringFromIndex:13];
        } else if ([record hasPrefix:@"# branch.head "]) {
            head = [record substringFromIndex:14];
        } else if ([record hasPrefix:@"# branch.upstream "]) {
            upstream = [record substringFromIndex:18];
        } else if ([record hasPrefix:@"# branch.ab "]) {
            for (NSString *part in [[record substringFromIndex:12] componentsSeparatedByString:@" "]) {
                if ([part hasPrefix:@"+"]) {
                    ahead = [part substringFromIndex:1].integerValue;
                } else if ([part hasPrefix:@"-"]) {
                    behind = [part substringFromIndex:1].integerValue;
                }
            }
        } else if ([record hasPrefix:@"#"]) {
            continue;
        } else {
            switch ([record characterAtIndex:0]) {
                case '1':
                case '?':
                    changed++;
                    break;
                case '2':
                    // A rename or copy record is followed by its original path.
                    changed++;
                    i++;
                    break;
                case 'u':
                    changed++;
                    conflicted++;
                    break;
                default:
                    break;
            }
        }
    }
    if (!head.length) {
        return nil;
    }
    const BOOL detached = [head isEqualToString:@"(detached)"];
    NSString *headShort = (oid.length >= 7 && ![oid isEqualToString:@"(initial)"]) ? [oid substringToIndex:7] : nil;
    return [[iTermWorkspaceRepoStatus alloc] initWithRootPath:rootPath
                                                       branch:detached ? nil : head
                                                    headShort:headShort
                                                     upstream:upstream
                                                        ahead:ahead
                                                       behind:behind
                                                 changedCount:changed
                                              conflictedCount:conflicted
                                                       webURL:webURL];
}

NSURL *iTermWorkspaceRepoWebURLForRemote(NSString *remote) {
    NSString *trimmed = [remote stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!trimmed.length) {
        return nil;
    }
    NSString *host = nil;
    NSString *path = nil;
    if ([trimmed containsString:@"://"]) {
        NSURLComponents *components = [NSURLComponents componentsWithString:trimmed];
        NSString *scheme = components.scheme.lowercaseString;
        if (![@[ @"https", @"http", @"ssh", @"git", @"git+ssh", @"ssh+git" ] containsObject:scheme ?: @""]) {
            return nil;
        }
        // Only host and path survive: never a user name, token or port.
        host = components.host;
        path = components.path;
    } else {
        // scp form: [user@]host:path. A slash before the colon means a local path.
        const NSRange colon = [trimmed rangeOfString:@":"];
        if (colon.location == NSNotFound) {
            return nil;
        }
        NSString *before = [trimmed substringToIndex:colon.location];
        if ([before containsString:@"/"]) {
            return nil;
        }
        const NSRange at = [before rangeOfString:@"@" options:NSBackwardsSearch];
        host = at.location == NSNotFound ? before : [before substringFromIndex:NSMaxRange(at)];
        path = [trimmed substringFromIndex:NSMaxRange(colon)];
    }
    while ([path hasPrefix:@"/"]) {
        path = [path substringFromIndex:1];
    }
    while ([path hasSuffix:@"/"]) {
        path = [path substringToIndex:path.length - 1];
    }
    if ([path hasSuffix:@".git"]) {
        path = [path substringToIndex:path.length - 4];
    }
    if (!host.length || !path.length) {
        return nil;
    }
    NSURLComponents *web = [[NSURLComponents alloc] init];
    web.scheme = @"https";
    web.host = host.lowercaseString;
    web.path = [@"/" stringByAppendingString:path];
    return web.URL;
}

NSString *iTermWorkspaceRepoHostName(iTermWorkspaceRepoStatus *status) {
    NSString *host = status.webURL.host.lowercaseString;
    if ([host isEqualToString:@"github.com"] || [host hasSuffix:@".github.com"]) {
        return @"GitHub";
    }
    if ([host containsString:@"gitlab"]) {
        return @"GitLab";
    }
    if ([host containsString:@"bitbucket"]) {
        return @"Bitbucket";
    }
    return nil;
}

NSURL *iTermWorkspaceRepoWebURLForBranch(iTermWorkspaceRepoStatus *status) {
    if (!status.webURL || !status.branch.length) {
        return nil;
    }
    NSString *host = iTermWorkspaceRepoHostName(status);
    NSString *infix = nil;
    if ([host isEqualToString:@"GitHub"]) {
        infix = @"/tree/";
    } else if ([host isEqualToString:@"GitLab"]) {
        infix = @"/-/tree/";
    } else {
        return nil;
    }
    // Branch names may hold slashes; keep them, escape everything else.
    NSMutableCharacterSet *allowed = [NSCharacterSet.URLPathAllowedCharacterSet mutableCopy];
    NSString *branch = [status.branch stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    NSURLComponents *components = [NSURLComponents componentsWithURL:status.webURL resolvingAgainstBaseURL:NO];
    components.percentEncodedPath = [components.percentEncodedPath stringByAppendingFormat:@"%@%@", infix, branch];
    return components.URL;
}

#pragma mark - Running git

// A real git, never the /usr/bin/git stub: without developer tools installed
// the stub asks to install them, which a background refresh must not do.
static NSString *iTermWorkspaceRepoGitPath(void) {
    static NSString *path;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *candidate in @[ @"/opt/homebrew/bin/git",
                                       @"/usr/local/bin/git",
                                       @"/Library/Developer/CommandLineTools/usr/bin/git",
                                       @"/Applications/Xcode.app/Contents/Developer/usr/bin/git" ]) {
            if ([NSFileManager.defaultManager isExecutableFileAtPath:candidate]) {
                path = candidate;
                break;
            }
        }
    });
    return path;
}

// Runs git in `directory` and returns its stdout, or nil on failure or after
// `timeout`. `exitStatus` (optional) receives git's exit status, or -1 when
// there is no definite answer (git missing, not launched, or killed). No
// optional locks (the user's own git never finds the index locked by us) and
// no fsmonitor; repository-configured filters are checked separately
// (iTermWorkspaceRepoConfiguresFilters), since no flag turns them off.
static NSData *iTermWorkspaceRunGit(NSString *directory, NSArray<NSString *> *arguments, NSTimeInterval timeout, int *exitStatus) {
    // Waiting on git blocks the calling thread for up to `timeout`; on the main
    // thread that froze every window (a 26,000-entry status took 1.25 s).
    NSCAssert(!NSThread.isMainThread, @"git must not run on the main thread");
    if (exitStatus) {
        *exitStatus = -1;
    }
    NSString *git = iTermWorkspaceRepoGitPath();
    if (!git || !directory.length) {
        return nil;
    }
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:git];
    NSMutableArray<NSString *> *args = [@[ @"--no-optional-locks", @"-c", @"core.fsmonitor=false", @"-C", directory ] mutableCopy];
    [args addObjectsFromArray:arguments];
    task.arguments = args;
    NSDictionary<NSString *, NSString *> *inherited = NSProcessInfo.processInfo.environment;
    NSMutableDictionary<NSString *, NSString *> *environment = [NSMutableDictionary dictionary];
    for (NSString *key in @[ @"HOME", @"PATH", @"USER", @"TMPDIR" ]) {
        if (inherited[key]) {
            environment[key] = inherited[key];
        }
    }
    environment[@"GIT_TERMINAL_PROMPT"] = @"0";
    environment[@"GIT_OPTIONAL_LOCKS"] = @"0";
    environment[@"LC_ALL"] = @"C";
    task.environment = environment;
    NSPipe *pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = [NSFileHandle fileHandleWithNullDevice];
    task.standardInput = [NSFileHandle fileHandleWithNullDevice];
    if (![task launchAndReturnError:nil]) {
        return nil;
    }
    // SIGTERM first, then SIGKILL: a git that ignores the first must not hold
    // the monitor's queue, which every later refresh waits behind.
    const pid_t pid = task.processIdentifier;
    dispatch_queue_t killQueue = dispatch_get_global_queue(QOS_CLASS_UTILITY, 0);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), killQueue, ^{
        if (!task.isRunning) {
            return;
        }
        [task terminate];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), killQueue, ^{
            if (task.isRunning) {
                kill(pid, SIGKILL);
            }
        });
    });
    NSData *data = [pipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (task.terminationReason != NSTaskTerminationReasonExit) {
        return nil;
    }
    if (exitStatus) {
        *exitStatus = task.terminationStatus;
    }
    return task.terminationStatus == 0 ? data : nil;
}

static NSArray<NSString *> *iTermWorkspaceGitLines(NSData *data) {
    NSString *text = [[NSString alloc] initWithData:data ?: [NSData data] encoding:NSUTF8StringEncoding];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (line.length) {
            [lines addObject:line];
        }
    }
    return lines;
}

#pragma mark - Monitor

// FSEvents holds this box, never the monitor: a callback that lands after the
// monitor is gone finds nil and does nothing.
@interface iTermWorkspaceRepoMonitorBox : NSObject
@property(nonatomic, weak) iTermWorkspaceRepoMonitor *monitor;
@end

@implementation iTermWorkspaceRepoMonitorBox
@end

@interface iTermWorkspaceRepoMonitor ()
- (void)queue_fileSystemDidChange;
@end

static void iTermWorkspaceRepoFSEventsCallback(ConstFSEventStreamRef stream,
                                               void *info,
                                               size_t count,
                                               void *paths,
                                               const FSEventStreamEventFlags flags[],
                                               const FSEventStreamEventId ids[]) {
    iTermWorkspaceRepoMonitorBox *box = (__bridge iTermWorkspaceRepoMonitorBox *)info;
    [box.monitor queue_fileSystemDidChange];
}

static const NSTimeInterval kRepoGitTimeout = 2.0;
static const NSTimeInterval kRepoRefreshDebounce = 0.35;
static const NSTimeInterval kRepoRefreshMinimumInterval = 1.0;
static const NSTimeInterval kRepoSafetyPollInterval = 15.0;
// A repository whose status takes 0.5 s is refreshed at most every 5 s, so a
// stream of file changes costs a tenth of a core, not all of one.
static const NSTimeInterval kRepoRefreshCostMultiple = 10.0;

// A clean, smudge or process filter is a command `git status` runs on files
// whose stat data changed, and no flag turns filters off. Filters from the
// user's own (global) or the system config are trusted, as the user's git
// runs them anyway; one the repository configures for itself (local or
// worktree scope, includes too) is not, so status never runs there. Reading
// config runs nothing. Fails closed: no definite answer counts as configured.
static BOOL iTermWorkspaceRepoConfiguresFilters(NSString *root) {
    int status = -1;
    NSData *data = iTermWorkspaceRunGit(root,
                                        @[ @"config", @"--show-scope", @"--get-regexp", @"^filter\\..*\\.(clean|smudge|process)$" ],
                                        kRepoGitTimeout,
                                        &status);
    if (status == 1) {
        // No filter configured anywhere.
        return NO;
    }
    if (status != 0) {
        return YES;
    }
    for (NSString *line in iTermWorkspaceGitLines(data)) {
        NSString *scope = [line componentsSeparatedByString:@"\t"].firstObject;
        if (![scope isEqualToString:@"global"] && ![scope isEqualToString:@"system"]) {
            return YES;
        }
    }
    return NO;
}

// git on a network volume can block in the kernel past any signal, holding the
// monitor's queue; the line stays off for directories there.
static BOOL iTermWorkspaceRepoDirectoryIsLocal(NSString *directory) {
    struct statfs info;
    if (statfs(directory.fileSystemRepresentation, &info) != 0) {
        return NO;
    }
    return (info.f_flags & MNT_LOCAL) != 0;
}

@implementation iTermWorkspaceRepoMonitor {
    dispatch_queue_t _queue;
    // Confined to _queue.
    NSString *_directory;
    NSString *_rootPath;
    NSURL *_webURL;
    FSEventStreamRef _stream;
    dispatch_source_t _pollTimer;
    BOOL _refreshScheduled;
    CFAbsoluteTime _lastRefresh;
    NSTimeInterval _lastRefreshDuration;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("com.aurelian.workspace-repo-monitor", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)dealloc {
    FSEventStreamRef stream = _stream;
    dispatch_source_t timer = _pollTimer;
    dispatch_async(_queue, ^{
        if (stream) {
            FSEventStreamStop(stream);
            FSEventStreamInvalidate(stream);
            FSEventStreamRelease(stream);
        }
        if (timer) {
            dispatch_source_cancel(timer);
        }
    });
}

- (void)followDirectory:(NSString *)directory {
    NSString *copy = [directory copy];
    dispatch_async(_queue, ^{
        [self queue_followDirectory:copy];
    });
}

- (void)refreshSoon {
    dispatch_async(_queue, ^{
        [self queue_scheduleRefresh];
    });
}

- (void)stop {
    [self followDirectory:nil];
}

#pragma mark Queue

- (void)queue_followDirectory:(NSString *)directory {
    if (iTermWorkspaceRepoSame(directory, _directory)) {
        return;
    }
    NSArray<NSString *> *lines = @[];
    if (directory && iTermWorkspaceRepoDirectoryIsLocal(directory)) {
        int status = -1;
        lines = iTermWorkspaceGitLines(iTermWorkspaceRunGit(directory,
                                                            @[ @"rev-parse", @"--show-toplevel", @"--absolute-git-dir" ],
                                                            kRepoGitTimeout,
                                                            &status));
        if (status != 0 && status != 128) {
            // No definite answer (a timeout, or git missing or broken): show
            // nothing for now and leave the directory unrecorded, so the next
            // tick asks again instead of treating it as no repository until
            // the shell moves.
            _directory = nil;
            [self queue_stopWatching];
            _rootPath = nil;
            _webURL = nil;
            [self queue_publish:nil];
            return;
        }
    }
    _directory = directory;
    NSString *root = lines.count >= 1 ? lines[0] : nil;
    if (iTermWorkspaceRepoSame(root, _rootPath)) {
        // Another folder of the same repository: nothing to re-read.
        return;
    }
    [self queue_stopWatching];
    _rootPath = root;
    if (!root) {
        _webURL = nil;
        [self queue_publish:nil];
        return;
    }
    NSString *remote = iTermWorkspaceGitLines(iTermWorkspaceRunGit(root,
                                                                   @[ @"config", @"--get", @"remote.origin.url" ],
                                                                   kRepoGitTimeout,
                                                                   NULL)).firstObject;
    _webURL = iTermWorkspaceRepoWebURLForRemote(remote);
    NSMutableArray<NSString *> *watched = [NSMutableArray arrayWithObject:root];
    NSString *gitDir = lines.count >= 2 ? lines[1] : nil;
    // A linked worktree keeps HEAD and its index outside the working tree.
    if (gitDir.length && ![gitDir hasPrefix:[root stringByAppendingString:@"/"]]) {
        [watched addObject:gitDir];
    }
    [self queue_startWatching:watched];
    [self queue_refresh];
}

- (void)queue_fileSystemDidChange {
    [self queue_scheduleRefresh];
}

- (void)queue_scheduleRefresh {
    if (!_rootPath || _refreshScheduled) {
        return;
    }
    _refreshScheduled = YES;
    const NSTimeInterval sinceLast = CFAbsoluteTimeGetCurrent() - _lastRefresh;
    const NSTimeInterval spacing = MAX(kRepoRefreshMinimumInterval, kRepoRefreshCostMultiple * _lastRefreshDuration);
    const NSTimeInterval delay = MAX(kRepoRefreshDebounce, spacing - sinceLast);
    __weak __typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), _queue, ^{
        __strong __typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf->_refreshScheduled = NO;
        [strongSelf queue_refresh];
    });
}

- (void)queue_refresh {
    NSString *root = _rootPath;
    if (!root) {
        return;
    }
    _lastRefresh = CFAbsoluteTimeGetCurrent();
    // Checked before every status, since the repository's config can change
    // while it is followed. No line beats a line that ran the repository's
    // command to draw itself.
    if (iTermWorkspaceRepoConfiguresFilters(root)) {
        [self queue_publish:nil];
        return;
    }
    NSArray<NSString *> *base = @[ @"status", @"--porcelain=v2", @"--branch", @"-z", @"--ignore-submodules=all" ];
    NSData *output = iTermWorkspaceRunGit(root, [base arrayByAddingObject:@"--untracked-files=normal"], kRepoGitTimeout, NULL);
    if (!output) {
        // Very large trees: try again without scanning for untracked files.
        output = iTermWorkspaceRunGit(root, [base arrayByAddingObject:@"--untracked-files=no"], kRepoGitTimeout, NULL);
    }
    _lastRefreshDuration = CFAbsoluteTimeGetCurrent() - _lastRefresh;
    [self queue_publish:output ? iTermWorkspaceRepoStatusFromPorcelainV2(output, root, _webURL) : nil];
}

- (void)queue_publish:(iTermWorkspaceRepoStatus *)status {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (status == self->_status || [status isEqualToStatus:self->_status]) {
            return;
        }
        self->_status = status;
        [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceRepoMonitorDidChangeNotification
                                                          object:self];
    });
}

- (void)queue_startWatching:(NSArray<NSString *> *)paths {
    iTermWorkspaceRepoMonitorBox *box = [[iTermWorkspaceRepoMonitorBox alloc] init];
    box.monitor = self;
    FSEventStreamContext context = {
        .version = 0,
        .info = (__bridge_retained void *)box,
        .retain = NULL,
        .release = CFRelease,
        .copyDescription = NULL,
    };
    _stream = FSEventStreamCreate(kCFAllocatorDefault,
                                  iTermWorkspaceRepoFSEventsCallback,
                                  &context,
                                  (__bridge CFArrayRef)paths,
                                  kFSEventStreamEventIdSinceNow,
                                  0.3,
                                  kFSEventStreamCreateFlagNone);
    if (_stream) {
        FSEventStreamSetDispatchQueue(_stream, _queue);
        if (!FSEventStreamStart(_stream)) {
            FSEventStreamInvalidate(_stream);
            FSEventStreamRelease(_stream);
            _stream = NULL;
        }
    } else {
        CFRelease(context.info);
    }
    // Some changes never reach FSEvents (a network volume, a fetch that only
    // moves a remote ref); a slow poll keeps the line honest anyway.
    _pollTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _queue);
    dispatch_source_set_timer(_pollTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kRepoSafetyPollInterval * NSEC_PER_SEC)),
                              (uint64_t)(kRepoSafetyPollInterval * NSEC_PER_SEC),
                              (uint64_t)(3 * NSEC_PER_SEC));
    __weak __typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(_pollTimer, ^{
        [weakSelf queue_scheduleRefresh];
    });
    dispatch_resume(_pollTimer);
}

- (void)queue_stopWatching {
    if (_stream) {
        FSEventStreamStop(_stream);
        FSEventStreamInvalidate(_stream);
        FSEventStreamRelease(_stream);
        _stream = NULL;
    }
    if (_pollTimer) {
        dispatch_source_cancel(_pollTimer);
        _pollTimer = nil;
    }
}

@end

#pragma mark - Status cache for the Files rail and tree

NSString *const iTermWorkspaceGitStatusCacheDidChangeNotification = @"iTermWorkspaceGitStatusCacheDidChangeNotification";
NSString *const iTermWorkspaceGitStatusRootKey = @"root";

static const NSTimeInterval kGitStatusTimeout = 4.0;
static const NSTimeInterval kGitStatusMinimumInterval = 2.0;
static const NSTimeInterval kGitStatusCostMultiple = 10.0;
// Without a change on disk, a read refreshes an answer older than this.
static const NSTimeInterval kGitStatusMaximumAge = 15.0;
// How soon to ask again whether a directory is in a repository.
static const NSTimeInterval kGitStatusNotARepositoryRecheck = 30.0;
static const NSTimeInterval kGitStatusNoAnswerRecheck = 5.0;

// The caller's spelling, without a trailing slash; never resolved, so the
// answer comes back in the same spelling.
static NSString *iTermWorkspaceGitStatusKey(NSString *directory) {
    if (directory.length > 1 && [directory hasSuffix:@"/"]) {
        return [directory substringToIndex:directory.length - 1];
    }
    return directory;
}

BOOL iTermWorkspacePathIsInside(NSString *path, NSString *directory) {
    if (!path.length || !directory.length) {
        return NO;
    }
    if ([path isEqualToString:directory]) {
        return YES;
    }
    NSString *prefix = [directory hasSuffix:@"/"] ? directory : [directory stringByAppendingString:@"/"];
    return [path hasPrefix:prefix];
}

// `git status --porcelain=v1 --no-renames -z`: NUL-separated "XY PATH"
// records, PATH relative to the root; an untracked directory ends in "/".
static NSArray<NSDictionary<NSString *, id> *> *iTermWorkspaceGitStatusEntries(NSData *data, NSString *root) {
    NSMutableArray<NSDictionary<NSString *, id> *> *entries = [NSMutableArray array];
    const char *bytes = data.bytes;
    const NSUInteger length = data.length;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i <= length; i++) {
        if (i < length && bytes[i] != 0) {
            continue;
        }
        if (i - start >= 4) {
            NSString *token = [[NSString alloc] initWithBytes:bytes + start length:i - start encoding:NSUTF8StringEncoding];
            NSString *relative = token.length >= 4 ? [token substringFromIndex:3] : nil;
            if (relative.length) {
                [entries addObject:@{ @"path": [root stringByAppendingPathComponent:relative],
                                      @"xy": [token substringToIndex:2],
                                      @"directory": @([relative hasSuffix:@"/"]) }];
            }
        }
        start = i + 1;
    }
    return entries;
}

@interface iTermWorkspaceGitStatusRecord : NSObject
// nil until git answers: unknown, never "nothing changed". It can stay nil in
// a repository that configures its own filters, where status never runs.
@property(nonatomic, copy, nullable) NSArray<NSDictionary<NSString *, id> *> *entries;
// A refresh finished at least once, with or without an answer; spaces the next.
@property(nonatomic) BOOL refreshed;
@property(nonatomic) NSTimeInterval refreshedAt;
@property(nonatomic) NSTimeInterval lastDuration;
@property(nonatomic) BOOL stale;
@property(nonatomic) BOOL inFlight;
@end

@implementation iTermWorkspaceGitStatusRecord
@end

@implementation iTermWorkspaceGitStatusCache {
    dispatch_queue_t _queue;
    // All of the below are confined to the main thread.
    NSMutableDictionary<NSString *, id> *_rootForDirectory;  // root, or NSNull: not in a repository
    // git reports real paths; a directory can be spelled otherwise.
    NSMutableDictionary<NSString *, NSString *> *_realPathForDirectory;
    NSMutableDictionary<NSString *, NSNumber *> *_retryRootAt;
    NSMutableSet<NSString *> *_resolving;
    NSMutableDictionary<NSString *, iTermWorkspaceGitStatusRecord *> *_records;
}

+ (instancetype)sharedInstance {
    static iTermWorkspaceGitStatusCache *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _queue = dispatch_queue_create("com.aurelian.workspace-git-status",
                                       dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
        _rootForDirectory = [NSMutableDictionary dictionary];
        _realPathForDirectory = [NSMutableDictionary dictionary];
        _retryRootAt = [NSMutableDictionary dictionary];
        _resolving = [NSMutableSet set];
        _records = [NSMutableDictionary dictionary];
    }
    return self;
}

- (nullable NSArray<NSDictionary<NSString *, id> *> *)entriesUnderDirectory:(NSString *)directory
                                                                    repoRoot:(NSString * _Nullable * _Nullable)repoRoot {
    NSAssert(NSThread.isMainThread, @"main thread only");
    if (repoRoot) {
        *repoRoot = nil;
    }
    NSString *key = iTermWorkspaceGitStatusKey(directory);
    if (!key.length) {
        return nil;
    }
    id root = _rootForDirectory[key];
    if (!root || ([root isKindOfClass:NSNull.class] &&
                  NSDate.timeIntervalSinceReferenceDate >= _retryRootAt[key].doubleValue)) {
        [self resolveDirectory:key];
    }
    if (![root isKindOfClass:NSString.class]) {
        return nil;
    }
    if (repoRoot) {
        *repoRoot = root;
    }
    iTermWorkspaceGitStatusRecord *record = [self recordForRoot:root];
    [self refreshRootIfDue:root];
    if (!record.entries) {
        return nil;
    }
    NSString *real = _realPathForDirectory[key] ?: key;
    NSMutableArray<NSDictionary<NSString *, id> *> *under = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *entry in record.entries) {
        NSString *path = entry[@"path"];
        if (!iTermWorkspacePathIsInside(path, real)) {
            continue;
        }
        if ([real isEqualToString:key]) {
            [under addObject:entry];
        } else {
            NSMutableDictionary<NSString *, id> *respelled = [entry mutableCopy];
            respelled[@"path"] = [key stringByAppendingString:[path substringFromIndex:real.length]];
            [under addObject:respelled];
        }
    }
    return under;
}

- (nullable NSString *)repositoryRootForDirectory:(NSString *)directory {
    NSAssert(NSThread.isMainThread, @"main thread only");
    id root = _rootForDirectory[iTermWorkspaceGitStatusKey(directory) ?: @""];
    return [root isKindOfClass:NSString.class] ? root : nil;
}

- (void)invalidateDirectory:(NSString *)directory {
    NSAssert(NSThread.isMainThread, @"main thread only");
    id root = _rootForDirectory[iTermWorkspaceGitStatusKey(directory) ?: @""];
    if ([root isKindOfClass:NSString.class]) {
        [self recordForRoot:root].stale = YES;
    }
}

- (iTermWorkspaceGitStatusRecord *)recordForRoot:(NSString *)root {
    iTermWorkspaceGitStatusRecord *record = _records[root];
    if (!record) {
        record = [[iTermWorkspaceGitStatusRecord alloc] init];
        _records[root] = record;
    }
    return record;
}

- (void)resolveDirectory:(NSString *)directory {
    if ([_resolving containsObject:directory]) {
        return;
    }
    [_resolving addObject:directory];
    dispatch_async(_queue, ^{
        NSString *root = nil;
        int status = -1;
        char real[PATH_MAX];
        NSString *realDirectory = realpath(directory.fileSystemRepresentation, real) ? @(real) : directory;
        if (iTermWorkspaceRepoDirectoryIsLocal(directory)) {
            root = iTermWorkspaceGitLines(iTermWorkspaceRunGit(directory,
                                                               @[ @"rev-parse", @"--show-toplevel" ],
                                                               kRepoGitTimeout,
                                                               &status)).firstObject;
        } else {
            status = 128;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_resolving removeObject:directory];
            if (root.length) {
                self->_rootForDirectory[directory] = root;
                self->_realPathForDirectory[directory] = realDirectory;
                [self refreshRootIfDue:root];
                return;
            }
            // 128 is git's definite "not a repository"; anything else (a
            // timeout, no git) is asked again sooner.
            self->_rootForDirectory[directory] = NSNull.null;
            const NSTimeInterval recheck = status == 128 ? kGitStatusNotARepositoryRecheck : kGitStatusNoAnswerRecheck;
            self->_retryRootAt[directory] = @(NSDate.timeIntervalSinceReferenceDate + recheck);
        });
    });
}

- (void)refreshRootIfDue:(NSString *)root {
    iTermWorkspaceGitStatusRecord *record = [self recordForRoot:root];
    if (record.inFlight) {
        return;
    }
    const NSTimeInterval now = NSDate.timeIntervalSinceReferenceDate;
    const NSTimeInterval age = now - record.refreshedAt;
    if (record.refreshed && !record.stale && age < kGitStatusMaximumAge) {
        return;
    }
    const NSTimeInterval spacing = MAX(kGitStatusMinimumInterval, kGitStatusCostMultiple * record.lastDuration);
    const NSTimeInterval wait = record.refreshed ? MAX(0, spacing - age) : 0;
    record.inFlight = YES;
    record.stale = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), _queue, ^{
        const CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
        NSArray<NSDictionary<NSString *, id> *> *entries = nil;
        // Same rules as the repository line: no status where the repository
        // configures its own filters, which `git status` would run.
        if (iTermWorkspaceRepoDirectoryIsLocal(root) && !iTermWorkspaceRepoConfiguresFilters(root)) {
            NSData *data = iTermWorkspaceRunGit(root,
                                                @[ @"status", @"--porcelain=v1", @"--untracked-files=normal",
                                                   @"--no-renames", @"--ignore-submodules=all", @"-z" ],
                                                kGitStatusTimeout,
                                                NULL);
            if (data) {
                entries = iTermWorkspaceGitStatusEntries(data, root);
            }
        }
        const NSTimeInterval duration = CFAbsoluteTimeGetCurrent() - start;
        dispatch_async(dispatch_get_main_queue(), ^{
            iTermWorkspaceGitStatusRecord *current = [self recordForRoot:root];
            current.inFlight = NO;
            current.refreshed = YES;
            current.refreshedAt = NSDate.timeIntervalSinceReferenceDate;
            current.lastDuration = duration;
            // No answer (a timeout, or a repository we will not run status
            // in) keeps what was shown; the first time, the answer stays
            // unknown rather than becoming an empty "nothing changed".
            if (entries && ![entries isEqualToArray:current.entries]) {
                current.entries = entries;
                [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceGitStatusCacheDidChangeNotification
                                                                  object:self
                                                                userInfo:@{ iTermWorkspaceGitStatusRootKey: root }];
            }
            // Files changed while git ran: this answer may predate them.
            if (current.stale) {
                [self refreshRootIfDue:root];
            }
        });
    });
}

@end
