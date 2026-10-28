//
//  iTermAurelianProjectsModel.h
//  iTerm2
//
//  Persisted registry of registered Projects (folders, optionally GitHub
//  repos) shown in the sidebar's "Projects" section. Ordered = display order.
//  Durable across relaunch (plain NSUserDefaults, unlike the per-window,
//  non-durable iTermWorkspaceController). Modeled on iTermSnippetsModel.
//
//  Formerly iTermAurelianPinnedProjectsModel; extended in place when Pinned
//  was folded into Projects. The storage key is kept unchanged so every
//  previously-pinned path becomes a Project automatically.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const iTermAurelianProjectsDidChangeNotification;

@interface iTermAurelianProject : NSObject
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *path;             // standardized absolute dir
@property(nonatomic, copy, nullable) NSString *title;  // nil → lastPathComponent
@property(nonatomic, copy, nullable) NSString *colorHex; // independent Project mark color, #rrggbb
@property(nonatomic) NSTimeInterval createdAt;
@property(nonatomic, copy) NSString *kind;              // @"local" | @"github" | @"quickstart"
@property(nonatomic, copy, nullable) NSString *githubOwner;
@property(nonatomic, copy, nullable) NSString *githubRepo;
@property(nonatomic) BOOL collapsed;
@property(nonatomic) BOOL pinned;
@property(nonatomic, readonly) NSString *displayTitle;
@property(nonatomic, readonly) NSDictionary *dictionaryValue;
+ (nullable instancetype)fromDictionary:(NSDictionary *)dict;
@end

@interface iTermAurelianProjectsModel : NSObject

+ (instancetype)sharedInstance;

@property(nonatomic, readonly) NSArray<iTermAurelianProject *> *orderedProjects;
// Only identities already present in persisted registry records. Legacy rows may
// have transient display IDs; those must not be used for durable authorship.
@property(nonatomic, readonly) NSArray<NSString *> *persistedProjectIdentifiers;

- (nullable iTermAurelianProject *)projectForPath:(NSString *)path;
- (nullable iTermAurelianProject *)projectForIdentifier:(NSString *)identifier;
- (BOOL)isRegisteredPath:(NSString *)path;

// Registers a directory as a Project. No-op if already registered or the
// soft cap is reached. Returns the new (or existing) Project.
- (nullable iTermAurelianProject *)addProjectAtPath:(NSString *)path
                                                kind:(nullable NSString *)kind
                                         githubOwner:(nullable NSString *)githubOwner
                                          githubRepo:(nullable NSString *)githubRepo;
- (void)removeProjectWithIdentifier:(NSString *)identifier;
- (void)setTitle:(nullable NSString *)title forIdentifier:(NSString *)identifier;
- (void)setColorHex:(nullable NSString *)colorHex forIdentifier:(NSString *)identifier;
- (void)setCollapsed:(BOOL)collapsed forIdentifier:(NSString *)identifier;
- (void)setPinned:(BOOL)pinned forIdentifier:(NSString *)identifier;
// Moves a project up (delta<0) or down (delta>0) past projects in the same
// sidebar list: pinned projects step past pinned ones, unpinned past unpinned.
- (void)moveIdentifier:(NSString *)identifier by:(NSInteger)delta;
// Applies an order the user dragged in one sidebar list. Projects absent from
// `identifiers` (the other list, or unknown) keep their positions.
- (void)reorderProjectsWithIdentifiers:(NSArray<NSString *> *)identifiers;

@end

// Sidebar ordering shared by Projects and Recents. The identifiers of
// `current` that also appear in `placed` are rearranged into `placed`'s order,
// filling only the slots they already occupy; every other identifier keeps its
// index. Unknown and repeated entries in `placed` are ignored; `current` must
// not repeat an identifier. Pure.
NSArray<NSString *> *iTermAurelianSidebarOrderByPlacing(NSArray<NSString *> *placed,
                                                        NSArray<NSString *> *current);

NS_ASSUME_NONNULL_END
