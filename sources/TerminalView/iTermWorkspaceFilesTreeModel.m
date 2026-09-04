//
//  iTermWorkspaceFilesTreeModel.m
//  iTerm2
//

#import "iTermWorkspaceFilesTreeModel.h"

#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>

@implementation iTermWorkspaceFilesNode

- (instancetype)initWithPath:(NSString *)path name:(NSString *)name directory:(BOOL)directory {
    self = [super init];
    if (self) {
        _path = [path copy];
        _name = [name copy];
        _directory = directory;
        _children = [NSMutableArray array];
    }
    return self;
}

@end

@interface iTermWorkspaceFilesTreeModel ()
@property(nonatomic, strong) NSMutableArray<iTermWorkspaceFilesNode *> *mutableChangeNodes;
@property(nonatomic, strong) NSMutableDictionary<NSString *, iTermWorkspaceFilesNode *> *nodesByPath;
@end

@implementation iTermWorkspaceFilesTreeModel {
    FSEventStreamRef _eventStream;
    NSTimer *_debounceTimer;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableChangeNodes = [NSMutableArray array];
        _nodesByPath = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)dealloc {
    [self stopWatching];
}

- (NSArray<iTermWorkspaceFilesNode *> *)changeNodes {
    return [_mutableChangeNodes copy];
}

- (void)setRootPath:(NSString *)rootPath {
    NSString *standardized = rootPath.length ? rootPath.stringByStandardizingPath : nil;
    if ([_rootPath isEqualToString:standardized]) {
        return;
    }
    _rootPath = [standardized copy];
    [self reload];
}

- (void)reload {
    [self stopWatching];
    [_nodesByPath removeAllObjects];
    [_mutableChangeNodes removeAllObjects];
    _rootNode = nil;
    if (!_rootPath.length) {
        [self.delegate filesTreeModelDidReload:self];
        return;
    }
    BOOL isDir = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:_rootPath isDirectory:&isDir] || !isDir) {
        [self.delegate filesTreeModelDidReload:self];
        return;
    }
    _rootNode = [[iTermWorkspaceFilesNode alloc] initWithPath:_rootPath
                                                         name:_rootPath.lastPathComponent
                                                    directory:YES];
    _rootNode.expanded = YES;
    _nodesByPath[_rootPath] = _rootNode;
    [self loadChildrenOfNode:_rootNode];
    [self reloadGitChanges];
    [self startWatching];
    [self.delegate filesTreeModelDidReload:self];
}

- (BOOL)shouldSkipName:(NSString *)name {
    if ([name isEqualToString:@".git"]) {
        return YES;
    }
    return NO;
}

- (void)loadChildrenOfNode:(iTermWorkspaceFilesNode *)node {
    if (!node.directory || node.childrenLoaded) {
        return;
    }
    NSError *error = nil;
    NSArray<NSString *> *names = [NSFileManager.defaultManager contentsOfDirectoryAtPath:node.path error:&error];
    if (!names) {
        node.childrenLoaded = YES;
        return;
    }
    NSMutableArray<NSString *> *dirs = [NSMutableArray array];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSString *name in names) {
        if ([self shouldSkipName:name]) {
            continue;
        }
        NSString *path = [node.path stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDir];
        if (isDir) {
            [dirs addObject:name];
        } else {
            [files addObject:name];
        }
    }
    NSArray<NSString *> *sorted = [[dirs sortedArrayUsingSelector:@selector(localizedStandardCompare:)]
                                   arrayByAddingObjectsFromArray:[files sortedArrayUsingSelector:@selector(localizedStandardCompare:)]];
    [node.children removeAllObjects];
    for (NSString *name in sorted) {
        NSString *path = [node.path stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDir];
        iTermWorkspaceFilesNode *child = [[iTermWorkspaceFilesNode alloc] initWithPath:path
                                                                                  name:name
                                                                             directory:isDir];
        child.parent = node;
        [node.children addObject:child];
        _nodesByPath[path] = child;
    }
    node.childrenLoaded = YES;
}

- (iTermWorkspaceFilesNode *)nodeForPath:(NSString *)path {
    if (!path.length) {
        return nil;
    }
    return _nodesByPath[path.stringByStandardizingPath] ?: _nodesByPath[path];
}

- (NSString *)relativePathForPath:(NSString *)path {
    if (!_rootPath.length || !path.length) {
        return path.lastPathComponent ?: @"";
    }
    NSString *root = _rootPath.stringByStandardizingPath;
    NSString *full = path.stringByStandardizingPath;
    if ([full isEqualToString:root]) {
        return full.lastPathComponent ?: @".";
    }
    NSString *prefix = [root hasSuffix:@"/"] ? root : [root stringByAppendingString:@"/"];
    if ([full hasPrefix:prefix]) {
        return [full substringFromIndex:prefix.length];
    }
    return full;
}

- (BOOL)pathIsInsideRoot:(NSString *)path {
    if (!_rootPath.length || !path.length) {
        return NO;
    }
    NSString *root = _rootPath.stringByStandardizingPath;
    NSString *full = path.stringByStandardizingPath;
    if ([full isEqualToString:root]) {
        return YES;
    }
    NSString *prefix = [root hasSuffix:@"/"] ? root : [root stringByAppendingString:@"/"];
    if (![full hasPrefix:prefix]) {
        return NO;
    }
    // Reject symlink escape: resolving the path must still sit under root.
    NSString *resolved = full.stringByResolvingSymlinksInPath;
    NSString *resolvedRoot = root.stringByResolvingSymlinksInPath;
    if ([resolved isEqualToString:resolvedRoot]) {
        return YES;
    }
    NSString *resolvedPrefix = [resolvedRoot hasSuffix:@"/"] ? resolvedRoot : [resolvedRoot stringByAppendingString:@"/"];
    return [resolved hasPrefix:resolvedPrefix];
}

- (NSString *)pasteDestinationDirectoryForSelectedPath {
    if (!_selectedPath.length) {
        return _rootPath;
    }
    BOOL isDir = NO;
    if ([NSFileManager.defaultManager fileExistsAtPath:_selectedPath isDirectory:&isDir] && isDir) {
        return _selectedPath;
    }
    return _selectedPath.stringByDeletingLastPathComponent;
}

- (NSString *)uniqueName:(NSString *)name inDirectory:(NSString *)directory {
    NSString *base = name.stringByDeletingPathExtension;
    NSString *ext = name.pathExtension;
    NSString *candidate = name;
    NSInteger n = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:[directory stringByAppendingPathComponent:candidate]]) {
        if (ext.length) {
            candidate = [NSString stringWithFormat:@"%@ %ld.%@", base, (long)n, ext];
        } else {
            candidate = [NSString stringWithFormat:@"%@ %ld", base, (long)n];
        }
        n++;
    }
    return candidate;
}

- (BOOL)pasteURLs:(NSArray<NSURL *> *)URLs
    intoDirectory:(NSString *)directory
            error:(NSError **)error {
    if (![self pathIsInsideRoot:directory]) {
        if (error) {
            *error = [NSError errorWithDomain:@"AurelianFiles" code:1 userInfo:@{
                NSLocalizedDescriptionKey: @"Paste destination is outside the Files root."
            }];
        }
        return NO;
    }
    BOOL isDir = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:directory isDirectory:&isDir] || !isDir) {
        if (error) {
            *error = [NSError errorWithDomain:@"AurelianFiles" code:2 userInfo:@{
                NSLocalizedDescriptionKey: @"Paste destination is not a folder."
            }];
        }
        return NO;
    }
    NSError *firstError = nil;
    for (NSURL *URL in URLs) {
        NSString *source = URL.path;
        if (!source.length) {
            continue;
        }
        NSString *name = [self uniqueName:source.lastPathComponent inDirectory:directory];
        NSString *dest = [directory stringByAppendingPathComponent:name];
        NSError *copyError = nil;
        if (![NSFileManager.defaultManager copyItemAtPath:source toPath:dest error:&copyError] && !firstError) {
            firstError = copyError;
        }
    }
    if (firstError) {
        if (error) {
            *error = firstError;
        }
        [self.delegate filesTreeModel:self didFailWithMessage:firstError.localizedDescription ?: @"Some items could not be pasted."];
        [self reload];
        return NO;
    }
    [self reload];
    return YES;
}

- (BOOL)pasteImage:(NSImage *)image
     intoDirectory:(NSString *)directory
             error:(NSError **)error {
    if (!image) {
        return NO;
    }
    NSBitmapImageRep *rep = (NSBitmapImageRep *)[image representations].firstObject;
    if (![rep isKindOfClass:NSBitmapImageRep.class]) {
        NSRect rect = NSMakeRect(0, 0, image.size.width, image.size.height);
        NSImage *raster = [[NSImage alloc] initWithSize:image.size];
        [raster lockFocus];
        [image drawInRect:rect];
        [raster unlockFocus];
        rep = [[NSBitmapImageRep alloc] initWithData:raster.TIFFRepresentation];
    }
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (!png) {
        if (error) {
            *error = [NSError errorWithDomain:@"AurelianFiles" code:3 userInfo:@{
                NSLocalizedDescriptionKey: @"Could not encode the clipboard image."
            }];
        }
        return NO;
    }
    NSString *name = [self uniqueName:@"pasted-image.png" inDirectory:directory];
    NSString *dest = [directory stringByAppendingPathComponent:name];
    if (![self pathIsInsideRoot:dest]) {
        return NO;
    }
    BOOL ok = [png writeToFile:dest atomically:YES];
    [self reload];
    return ok;
}

#pragma mark - Git

- (NSData *)gitDataWithArguments:(NSArray<NSString *> *)arguments {
    if (![NSFileManager.defaultManager isExecutableFileAtPath:@"/usr/bin/git"]) {
        return nil;
    }
    NSTask *task = [[NSTask alloc] init];
    task.launchPath = @"/usr/bin/git";
    task.arguments = arguments;
    NSPipe *outPipe = [NSPipe pipe];
    task.standardOutput = outPipe;
    task.standardError = [NSPipe pipe];
    task.standardInput = [NSPipe pipe];
    NSMutableDictionary *env = [NSProcessInfo.processInfo.environment mutableCopy] ?: [NSMutableDictionary dictionary];
    env[@"GIT_TERMINAL_PROMPT"] = @"0";
    env[@"GIT_OPTIONAL_LOCKS"] = @"0";
    task.environment = env;
    @try {
        [task launch];
    } @catch (__unused NSException *ex) {
        return nil;
    }
    NSData *data = [outPipe.fileHandleForReading readDataToEndOfFile];
    [task waitUntilExit];
    if (task.terminationStatus != 0) {
        return nil;
    }
    return data;
}

- (NSString *)gitStatusFromXY:(NSString *)xy {
    if (xy.length == 0) {
        return @"modified";
    }
    unichar x = [xy characterAtIndex:0];
    unichar y = xy.length > 1 ? [xy characterAtIndex:1] : ' ';
    if (x == '?' || y == '?') {
        return @"untracked";
    }
    if (x == 'A' || y == 'A') {
        return @"added";
    }
    if (x == 'D' || y == 'D') {
        return @"deleted";
    }
    return @"modified";
}

- (void)reloadGitChanges {
    [_mutableChangeNodes removeAllObjects];
    if (!_rootPath.length) {
        return;
    }
    NSData *topData = [self gitDataWithArguments:@[ @"-C", _rootPath, @"rev-parse", @"--show-toplevel" ]];
    if (!topData.length) {
        return;
    }
    NSString *root = [[[NSString alloc] initWithData:topData encoding:NSUTF8StringEncoding]
                      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!root.length) {
        return;
    }
    NSData *statusData = [self gitDataWithArguments:@[ @"-C", root, @"status",
                                                       @"--porcelain=v1", @"-uall",
                                                       @"--no-renames", @"-z" ]];
    if (!statusData.length) {
        return;
    }
    const char nul = 0;
    NSData *separator = [NSData dataWithBytes:&nul length:1];
    NSString *dirPrefix = [_rootPath hasSuffix:@"/"] ? _rootPath : [_rootPath stringByAppendingString:@"/"];
    NSUInteger location = 0;
    while (location < statusData.length) {
        NSRange searchRange = NSMakeRange(location, statusData.length - location);
        NSRange nulRange = [statusData rangeOfData:separator options:0 range:searchRange];
        NSUInteger tokenEnd = (nulRange.location == NSNotFound) ? statusData.length : nulRange.location;
        NSData *tokenData = [statusData subdataWithRange:NSMakeRange(location, tokenEnd - location)];
        location = (nulRange.location == NSNotFound) ? statusData.length : NSMaxRange(nulRange);
        NSString *token = [[NSString alloc] initWithData:tokenData encoding:NSUTF8StringEncoding];
        if (token.length < 4) {
            continue;
        }
        NSString *xy = [token substringToIndex:2];
        NSString *relative = [token substringFromIndex:3];
        if (!relative.length) {
            continue;
        }
        NSString *absolute = [root stringByAppendingPathComponent:relative];
        if (![absolute isEqualToString:_rootPath] && ![absolute hasPrefix:dirPrefix]) {
            continue;
        }
        BOOL isDir = NO;
        [NSFileManager.defaultManager fileExistsAtPath:absolute isDirectory:&isDir];
        iTermWorkspaceFilesNode *node = [[iTermWorkspaceFilesNode alloc] initWithPath:absolute
                                                                                 name:absolute.lastPathComponent
                                                                            directory:isDir];
        node.gitStatus = [self gitStatusFromXY:xy];
        [_mutableChangeNodes addObject:node];
        iTermWorkspaceFilesNode *treeNode = _nodesByPath[absolute];
        if (treeNode) {
            treeNode.gitStatus = node.gitStatus;
        }
    }
}

#pragma mark - FSEvents

static void iTermWorkspaceFilesTreeFSCallback(ConstFSEventStreamRef streamRef,
                                              void *clientCallBackInfo,
                                              size_t numEvents,
                                              void *eventPaths,
                                              const FSEventStreamEventFlags eventFlags[],
                                              const FSEventStreamEventId eventIds[]) {
    (void)streamRef;
    (void)numEvents;
    (void)eventPaths;
    (void)eventFlags;
    (void)eventIds;
    iTermWorkspaceFilesTreeModel *model = (__bridge iTermWorkspaceFilesTreeModel *)clientCallBackInfo;
    [model scheduleReload];
}

- (void)scheduleReload {
    [_debounceTimer invalidate];
    __weak typeof(self) weakSelf = self;
    _debounceTimer = [NSTimer scheduledTimerWithTimeInterval:0.15
                                                     repeats:NO
                                                       block:^(__unused NSTimer *timer) {
        [weakSelf reload];
    }];
}

- (void)startWatching {
    [self stopWatching];
    if (!_rootPath.length) {
        return;
    }
    FSEventStreamContext ctx = {0, (__bridge void *)self, NULL, NULL, NULL};
    CFArrayRef paths = (__bridge CFArrayRef)@[ _rootPath ];
    _eventStream = FSEventStreamCreate(kCFAllocatorDefault,
                                       iTermWorkspaceFilesTreeFSCallback,
                                       &ctx,
                                       paths,
                                       kFSEventStreamEventIdSinceNow,
                                       0.2,
                                       kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents);
    if (!_eventStream) {
        return;
    }
    FSEventStreamScheduleWithRunLoop(_eventStream, CFRunLoopGetMain(), kCFRunLoopDefaultMode);
    FSEventStreamStart(_eventStream);
}

- (void)stopWatching {
    [_debounceTimer invalidate];
    _debounceTimer = nil;
    if (_eventStream) {
        FSEventStreamStop(_eventStream);
        FSEventStreamInvalidate(_eventStream);
        FSEventStreamRelease(_eventStream);
        _eventStream = NULL;
    }
}

@end
