//
//  iTermWorkspaceOpenTarget.m
//  iTerm2
//

#import "iTermWorkspaceOpenTarget.h"
#import "iTermUserDefaults.h"

iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetFinder = @"finder";
iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetXcode = @"xcode";
iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetAntigravity = @"antigravity";
iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetPreview = @"preview";

NSString *const iTermWorkspaceOpenTargetDidChangeNotification = @"iTermWorkspaceOpenTargetDidChangeNotification";

static NSString *const iTermWorkspaceOpenTargetPreferenceKey = @"NoSyncWorkspaceOpenTarget";
static NSString *const iTermWorkspaceOpenTargetFinderPath = @"/System/Library/CoreServices/Finder.app";

NSArray<iTermWorkspaceOpenTarget> *iTermWorkspaceOpenTargetAll(void) {
    return @[ iTermWorkspaceOpenTargetFinder,
              iTermWorkspaceOpenTargetXcode,
              iTermWorkspaceOpenTargetAntigravity,
              iTermWorkspaceOpenTargetPreview ];
}

BOOL iTermWorkspaceOpenTargetIsKnown(NSString *value) {
    return [value isKindOfClass:NSString.class] && [iTermWorkspaceOpenTargetAll() containsObject:value];
}

iTermWorkspaceOpenTarget iTermWorkspaceOpenTargetCurrent(void) {
    NSString *stored = [[iTermUserDefaults userDefaults] stringForKey:iTermWorkspaceOpenTargetPreferenceKey];
    return iTermWorkspaceOpenTargetIsKnown(stored) ? stored : iTermWorkspaceOpenTargetPreview;
}

void iTermWorkspaceOpenTargetSetCurrent(iTermWorkspaceOpenTarget target) {
    if (!iTermWorkspaceOpenTargetIsKnown(target) ||
        [target isEqualToString:iTermWorkspaceOpenTargetCurrent()]) {
        return;
    }
    [[iTermUserDefaults userDefaults] setObject:target forKey:iTermWorkspaceOpenTargetPreferenceKey];
    [NSNotificationCenter.defaultCenter postNotificationName:iTermWorkspaceOpenTargetDidChangeNotification object:nil];
}

NSString *iTermWorkspaceOpenTargetTitle(iTermWorkspaceOpenTarget target) {
    if ([target isEqualToString:iTermWorkspaceOpenTargetFinder]) {
        return @"Finder";
    }
    if ([target isEqualToString:iTermWorkspaceOpenTargetXcode]) {
        return @"Xcode";
    }
    if ([target isEqualToString:iTermWorkspaceOpenTargetAntigravity]) {
        return @"Antigravity";
    }
    return @"Preview";
}

static NSString *iTermWorkspaceOpenTargetBundleIdentifier(iTermWorkspaceOpenTarget target) {
    if ([target isEqualToString:iTermWorkspaceOpenTargetXcode]) {
        return @"com.apple.dt.Xcode";
    }
    if ([target isEqualToString:iTermWorkspaceOpenTargetAntigravity]) {
        return @"com.google.antigravity";
    }
    return nil;
}

static NSURL *iTermWorkspaceOpenTargetApplicationURL(iTermWorkspaceOpenTarget target) {
    NSString *bundleIdentifier = iTermWorkspaceOpenTargetBundleIdentifier(target);
    return bundleIdentifier ? [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:bundleIdentifier] : nil;
}

BOOL iTermWorkspaceOpenTargetIsAvailable(iTermWorkspaceOpenTarget target) {
    if ([target isEqualToString:iTermWorkspaceOpenTargetFinder] ||
        [target isEqualToString:iTermWorkspaceOpenTargetPreview]) {
        return YES;
    }
    return iTermWorkspaceOpenTargetApplicationURL(target) != nil;
}

NSImage *iTermWorkspaceOpenTargetIcon(iTermWorkspaceOpenTarget target) {
    NSImage *icon = nil;
    if ([target isEqualToString:iTermWorkspaceOpenTargetPreview]) {
        icon = [NSApp.applicationIconImage copy];
    } else if ([target isEqualToString:iTermWorkspaceOpenTargetFinder]) {
        icon = [NSWorkspace.sharedWorkspace iconForFile:iTermWorkspaceOpenTargetFinderPath];
    } else {
        NSURL *applicationURL = iTermWorkspaceOpenTargetApplicationURL(target);
        icon = applicationURL ? [NSWorkspace.sharedWorkspace iconForFile:applicationURL.path] : nil;
    }
    if (!icon) {
        icon = [NSImage imageWithSystemSymbolName:@"app" accessibilityDescription:iTermWorkspaceOpenTargetTitle(target)];
    }
    icon = [icon copy];
    icon.size = NSMakeSize(16, 16);
    return icon;
}

BOOL iTermWorkspaceOpenTargetOpenPath(iTermWorkspaceOpenTarget target,
                                      NSString *path,
                                      id<iTermWorkspaceOpenTargetHost> host) {
    if (!path.length || !path.isAbsolutePath) {
        return NO;
    }
    BOOL isDirectory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDirectory]) {
        return NO;
    }
    NSURL *url = [NSURL fileURLWithPath:path isDirectory:isDirectory];
    iTermWorkspaceOpenTarget effective = target;
    if ([effective isEqualToString:iTermWorkspaceOpenTargetPreview] && isDirectory) {
        effective = iTermWorkspaceOpenTargetFinder;
    }

    if ([effective isEqualToString:iTermWorkspaceOpenTargetPreview]) {
        if (!host) {
            return NO;
        }
        [host workspaceOpenTargetPreviewFileAtPath:path];
        return YES;
    }
    if ([effective isEqualToString:iTermWorkspaceOpenTargetFinder]) {
        if (isDirectory) {
            return [NSWorkspace.sharedWorkspace openURL:url];
        }
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[ url ]];
        return YES;
    }
    NSURL *applicationURL = iTermWorkspaceOpenTargetApplicationURL(effective);
    if (!applicationURL) {
        return NO;
    }
    [NSWorkspace.sharedWorkspace openURLs:@[ url ]
                     withApplicationAtURL:applicationURL
                            configuration:[NSWorkspaceOpenConfiguration configuration]
                        completionHandler:nil];
    return YES;
}
