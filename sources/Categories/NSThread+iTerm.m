//
//  NSThread+iTerm.m
//  iTerm2SharedARC
//
//  Created by George Nachman on 4/15/18.
//

#import "NSThread+iTerm.h"
#import "NSArray+iTerm.h"

@implementation NSThread (iTerm)

+ (NSArray<NSString *> *)trimCallStackSymbols {
    return [[self callStackSymbols] filteredArrayUsingBlock:^BOOL(NSString *anObject) {
        return [anObject containsString:@" iTerm2 "];
    }];
}

+ (NSString *)it_callStackAddresses {
    NSArray<NSNumber *> *addresses = [self callStackReturnAddresses];
    NSMutableString *result = [NSMutableString stringWithCapacity:addresses.count * 13 + 40];
    [result appendString:@"Return addresses (symbolicate with atos):"];
    // Skip this method's own frame.
    for (NSUInteger i = 1; i < addresses.count; i++) {
        [result appendFormat:@" 0x%llx", addresses[i].unsignedLongLongValue];
    }
    return result;
}

@end
