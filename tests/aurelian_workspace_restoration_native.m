// Run from the repo root:
// xcrun clang -fobjc-arc -isysroot "$(xcrun --sdk macosx --show-sdk-path)" \
//   -framework Foundation -I sources/TerminalView \
//   sources/TerminalView/iTermWorkspace.m sources/TerminalView/iTermWorkspaceController.m \
//   tests/aurelian_workspace_restoration_native.m -o /tmp/aurelian-workspace-restoration-test \
//   && /tmp/aurelian-workspace-restoration-test
#import <Foundation/Foundation.h>
#import "iTermWorkspace.h"
#import "iTermWorkspaceController.h"

@interface RestorationTestTab : NSObject
@property(nonatomic, copy, readonly) NSString *stringUniqueIdentifier;
- (instancetype)initWithGUID:(NSString *)guid;
@end

@implementation RestorationTestTab
- (instancetype)initWithGUID:(NSString *)guid {
    self = [super init];
    if (self) {
        _stringUniqueIdentifier = [guid copy];
    }
    return self;
}
@end

static void Require(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "%s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        RestorationTestTab *tmuxTab = [[RestorationTestTab alloc] initWithGUID:@"tmux-tab"];
        RestorationTestTab *shellTab = [[RestorationTestTab alloc] initWithGUID:@"shell-tab"];
        NSArray<PTYTab *> *bothTabs = (NSArray<PTYTab *> *)@[ tmuxTab, shellTab ];
        NSArray<PTYTab *> *restorableTabs = (NSArray<PTYTab *> *)@[ shellTab ];

        iTermWorkspaceController *original = [[iTermWorkspaceController alloc] initWithTabs:bothTabs];
        NSString *tmuxWorkspaceID = original.currentWorkspace.identifier;
        iTermWorkspace *shellWorkspace = [original createWorkspaceNamed:@"Shell"];
        [original moveTab:(PTYTab *)shellTab toWorkspaceWithIdentifier:shellWorkspace.identifier];
        [original selectWorkspaceWithIdentifier:tmuxWorkspaceID];

        // The window encoder excludes native tmux tabs but retains empty workspace metadata.
        NSDictionary *saved = [original arrangementDictionaryForTabs:restorableTabs];
        iTermWorkspaceController *restored = [[iTermWorkspaceController alloc] initWithTabs:@[]];
        [restored restoreFromArrangementDictionary:saved tabs:restorableTabs];
        Require([restored.currentWorkspaceIdentifier isEqualToString:shellWorkspace.identifier],
                @"A tmux-only selected workspace must not hide every restored tab");
        Require(restored.workspaces.count == 2 &&
                [restored.workspaces.firstObject.identifier isEqualToString:tmuxWorkspaceID] &&
                restored.workspaces.firstObject.orderedTabGUIDs.count == 0,
                @"Keep the original empty workspace available for later selection");
        Require([restored.currentWorkspace.orderedTabGUIDs isEqualToArray:@[ @"shell-tab" ]],
                @"The restorable shell must remain assigned to its workspace");

        // A selected workspace that still has a restorable tab must stay selected.
        [original selectWorkspaceWithIdentifier:shellWorkspace.identifier];
        [restored restoreFromArrangementDictionary:[original arrangementDictionaryForTabs:restorableTabs]
                                            tabs:restorableTabs];
        Require([restored.currentWorkspaceIdentifier isEqualToString:shellWorkspace.identifier],
                @"Do not change a valid saved selection");

        // With no restorable tabs, don't invent a different selected workspace.
        [original selectWorkspaceWithIdentifier:tmuxWorkspaceID];
        [restored restoreFromArrangementDictionary:[original arrangementDictionaryForTabs:@[]]
                                            tabs:@[]];
        Require([restored.currentWorkspaceIdentifier isEqualToString:tmuxWorkspaceID],
                @"An all-tmux window has no fallback workspace");
    }
    return 0;
}
