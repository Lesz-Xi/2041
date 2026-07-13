//
//  iTermAurelianRecentSessionsModel.h
//  iTerm2
//
//  Persisted MRU of terminal sessions (shell + agent) for the Claude-style
//  sidebar's "Recents" section. Records survive session end so a dead row can
//  be relaunched. Live/attention status is computed at read time, not stored.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const iTermAurelianRecentSessionsDidChangeNotification;

@interface iTermAurelianRecentSession : NSObject
@property(nonatomic, copy) NSString *guid;
@property(nonatomic, copy) NSString *title;
@property(nonatomic, copy) NSString *kind;              // @"shell" | @"agent"
@property(nonatomic, copy, nullable) NSString *command; // agent relaunch command
@property(nonatomic, copy, nullable) NSString *cwd;
@property(nonatomic) NSTimeInterval lastActive;
@property(nonatomic) BOOL ended;
@property(nonatomic, readonly) NSDictionary *dictionaryValue;
+ (nullable instancetype)fromDictionary:(NSDictionary *)dict;
@end

@interface iTermAurelianRecentSessionsModel : NSObject

+ (instancetype)sharedInstance;

// MRU order (most-recently-active first).
@property(nonatomic, readonly) NSArray<iTermAurelianRecentSession *> *orderedRecords;

- (nullable iTermAurelianRecentSession *)recordForGUID:(NSString *)guid;

// Explicit launch record (kind known: shell vs agent). command is the agent
// command line to re-run on relaunch (nil for shell).
- (void)recordLaunchWithGUID:(NSString *)guid
                        kind:(NSString *)kind
                     command:(nullable NSString *)command
                         cwd:(nullable NSString *)cwd
                       title:(nullable NSString *)title;

// Keep an existing (live) session's title/cwd/lastActive fresh; inserts as a
// shell record if unseen.
- (void)touchGUID:(NSString *)guid
            title:(nullable NSString *)title
              cwd:(nullable NSString *)cwd;

- (void)removeGUID:(NSString *)guid;

@end

NS_ASSUME_NONNULL_END
