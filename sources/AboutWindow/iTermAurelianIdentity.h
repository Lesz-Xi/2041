//
//  iTermAurelianIdentity.h
//  2O41
//
//  The app speaking for itself: which build is running, its About card, and
//  its Field Guide. Everything here is true of this build; the iTerm2 lineage
//  is credited once, on the About card.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// What this build was made from. The Makefile stamps it into the Info.plist
// (tools/stamp-build-identity); a build made some other way has no commit.
@interface iTermAurelianBuildInfo : NSObject
@property(class, nonatomic, readonly) NSString *appName;
// Short commit hash, or nil when the build was not stamped.
@property(class, nonatomic, readonly, nullable) NSString *commit;
@property(class, nonatomic, readonly) BOOL hasLocalChanges;
@property(class, nonatomic, readonly, nullable) NSDate *buildDate;
// "Built from a540849 with local changes · Oct 29, 2026".
@property(class, nonatomic, readonly) NSString *buildLine;
// The iTerm2 release this fork is based on, e.g. "3.7".
@property(class, nonatomic, readonly) NSString *upstreamVersion;
@end

@interface iTermAurelianAboutWindowController : NSWindowController
+ (instancetype)sharedInstance;
@end

@interface iTermAurelianFieldGuideWindowController : NSWindowController
+ (instancetype)sharedInstance;
@end

NS_ASSUME_NONNULL_END
