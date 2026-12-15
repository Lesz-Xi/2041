//
//  iTermWeakScriptMessageHandler.h
//  2041
//
//  WKUserContentController keeps its script message handlers strongly. A view
//  that owns a web view and handles its messages itself is then kept alive by
//  its own web view, and never freed. Register one of these instead: it
//  forwards each message to a delegate it holds weakly.
//

#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface iTermWeakScriptMessageHandler : NSObject<WKScriptMessageHandler>
- (instancetype)initWithDelegate:(id<WKScriptMessageHandler>)delegate NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
