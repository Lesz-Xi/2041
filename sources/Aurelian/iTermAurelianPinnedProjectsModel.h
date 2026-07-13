//
//  iTermAurelianPinnedProjectsModel.h
//  iTerm2
//
//  Persisted list of pinned project folders shown in the Claude-style sidebar's
//  "Pinned" section. Ordered = display order. Modeled on iTermSnippetsModel.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const iTermAurelianPinnedProjectsDidChangeNotification;

@interface iTermAurelianPinnedProject : NSObject
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *path;             // standardized absolute dir
@property(nonatomic, copy, nullable) NSString *title;  // nil → lastPathComponent
@property(nonatomic) NSTimeInterval pinnedAt;
@property(nonatomic, readonly) NSString *displayTitle;
@property(nonatomic, readonly) NSDictionary *dictionaryValue;
+ (nullable instancetype)fromDictionary:(NSDictionary *)dict;
@end

@interface iTermAurelianPinnedProjectsModel : NSObject

+ (instancetype)sharedInstance;

@property(nonatomic, readonly) NSArray<iTermAurelianPinnedProject *> *orderedPins;

- (nullable iTermAurelianPinnedProject *)pinForPath:(NSString *)path;
- (nullable iTermAurelianPinnedProject *)pinForIdentifier:(NSString *)identifier;
- (BOOL)isPinnedPath:(NSString *)path;

// Pins a directory. No-op if already pinned or if the soft cap is reached.
- (void)pinPath:(NSString *)path;
- (void)unpinIdentifier:(NSString *)identifier;
- (void)setTitle:(nullable NSString *)title forIdentifier:(NSString *)identifier;
// Moves a pin up (delta<0) or down (delta>0) within the ordered list.
- (void)moveIdentifier:(NSString *)identifier by:(NSInteger)delta;

@end

NS_ASSUME_NONNULL_END
