//
//  iTermWorkspaceFileViewerView.h
//  iTerm2
//
//  Sidecar document reader: Preview | Raw. Raw is an editor for textual files
//  (including Markdown). Occupies the sidecar body while a document is held.
//

#import <Cocoa/Cocoa.h>

@class iTermWorkspaceFileViewerView;

NS_ASSUME_NONNULL_BEGIN

@protocol iTermWorkspaceFileViewerViewDelegate<NSObject>
- (void)fileViewerViewDidRequestClose:(iTermWorkspaceFileViewerView *)view;
- (void)fileViewerViewDidRequestToggleFullscreen:(iTermWorkspaceFileViewerView *)view;
- (void)fileViewerView:(iTermWorkspaceFileViewerView *)view didRequestSavePath:(NSString *)path contents:(NSString *)contents;
- (void)fileViewerView:(iTermWorkspaceFileViewerView *)view didRequestOpenInSidecar:(NSString *)path;
@end

@interface iTermWorkspaceFileViewerView : NSView

@property(nonatomic, weak, nullable) id<iTermWorkspaceFileViewerViewDelegate> delegate;
@property(nonatomic, copy, readonly, nullable) NSString *path;
@property(nonatomic, readonly) BOOL isDirty;
@property(nonatomic) BOOL previewExpanded;

- (void)openPath:(NSString *)path;
- (void)reset;
- (BOOL)commitIfDirtyOrCancel;

@end

NS_ASSUME_NONNULL_END
