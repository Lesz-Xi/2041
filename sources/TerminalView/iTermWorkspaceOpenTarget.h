//
//  iTermWorkspaceOpenTarget.h
//  iTerm2
//
//  Where 2041 opens a local file or folder. The "Open in" split button in the
//  main header and ⌘-click on paths in the terminal share this one choice:
//  Finder, Xcode, Antigravity, or 2041's own Preview.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString *iTermWorkspaceOpenTarget NS_TYPED_EXTENSIBLE_ENUM;

extern iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetFinder;
extern iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetXcode;
extern iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetAntigravity;
extern iTermWorkspaceOpenTarget const iTermWorkspaceOpenTargetPreview;

// Posted when the chosen target changes, so every window's button follows.
extern NSString *const iTermWorkspaceOpenTargetDidChangeNotification;

// Implemented by the window that owns a terminal (PseudoTerminal).
@protocol iTermWorkspaceOpenTargetHost<NSObject>
// Shows a file in 2041's own preview: images, Markdown and text, HTML.
- (void)workspaceOpenTargetPreviewFileAtPath:(NSString *)path;
// The folder the header button acts on: the current session's directory.
- (nullable NSString *)workspaceOpenTargetCurrentDirectory;
@end

// Menu order.
NSArray<iTermWorkspaceOpenTarget> *iTermWorkspaceOpenTargetAll(void);
// Preview when nothing (or something unknown) has been chosen.
iTermWorkspaceOpenTarget iTermWorkspaceOpenTargetCurrent(void);
void iTermWorkspaceOpenTargetSetCurrent(iTermWorkspaceOpenTarget target);
BOOL iTermWorkspaceOpenTargetIsKnown(NSString * _Nullable value);

NSString *iTermWorkspaceOpenTargetTitle(iTermWorkspaceOpenTarget target);
// Finder and Preview always are; Xcode and Antigravity need the app installed.
BOOL iTermWorkspaceOpenTargetIsAvailable(iTermWorkspaceOpenTarget target);
NSImage *iTermWorkspaceOpenTargetIcon(iTermWorkspaceOpenTarget target);

// Opens an absolute local path with `target`. Preview cannot show a folder, so
// a folder goes to Finder. Returns NO without side effects when the path is
// missing, the app is not installed, or Preview has no host, so the caller can
// fall back to its own behaviour.
BOOL iTermWorkspaceOpenTargetOpenPath(iTermWorkspaceOpenTarget target,
                                      NSString *path,
                                      id<iTermWorkspaceOpenTargetHost> _Nullable host);

NS_ASSUME_NONNULL_END
