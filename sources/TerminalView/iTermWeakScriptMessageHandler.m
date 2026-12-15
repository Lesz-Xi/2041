//
//  iTermWeakScriptMessageHandler.m
//  2041
//

#import "iTermWeakScriptMessageHandler.h"

@implementation iTermWeakScriptMessageHandler {
    __weak id<WKScriptMessageHandler> _delegate;
}

- (instancetype)initWithDelegate:(id<WKScriptMessageHandler>)delegate {
    self = [super init];
    if (self) {
        _delegate = delegate;
    }
    return self;
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    [_delegate userContentController:userContentController didReceiveScriptMessage:message];
}

@end
