//
//  NSThread+iTerm.h
//  iTerm2SharedARC
//
//  Created by George Nachman on 4/15/18.
//

#import <Foundation/Foundation.h>

@interface NSThread (iTerm)

// Only iTerm2 frames
+ (NSArray<NSString *> *)trimCallStackSymbols;

// The caller's return addresses in hex, for a log that's read only if
// something goes wrong. Unlike callStackSymbols it names no symbols, which
// costs tens of milliseconds per call: a crash report's binary images give
// each image's load address, and atos names the frames afterwards.
+ (NSString *)it_callStackAddresses;

@end
