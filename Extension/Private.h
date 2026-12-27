// Apple's private wallpaper interface (WallpaperExtensionKit), as documented by the MIT-licensed
// Phosphene project (c) 2026 kageroumado, https://github.com/kageroumado/phosphene. See LICENSES.txt.
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
NS_ASSUME_NONNULL_BEGIN

@interface CAContext : NSObject
@property (readonly) unsigned int contextId;
@property (retain) CALayer *layer;
+ (nullable CAContext *)remoteContextWithOptions:(nullable NSDictionary *)options;
@end

typedef void (^Done)(NSError *_Nullable);
typedef void (^Answer)(id _Nullable, NSError *_Nullable);

@protocol WallpaperHost <NSObject>
- (void)pingWithId:(nullable id)anId;
- (void)updateSettingsViewModels:(nullable id)models reply:(Done)reply;
- (void)requestReadOnlyAccessTo:(nullable id)url reply:(void (^)(id _Nullable))reply;
- (void)invalidateSnapshotsWithReply:(Done)reply;
@end

@protocol WallpaperProvider <NSObject>
- (void)acquireWithId:(nullable id)anId request:(nullable id)request reply:(Answer)reply;
- (void)updateWithId:(nullable id)anId request:(nullable id)request reply:(Done)reply;
- (void)invalidateWithId:(nullable id)anId reply:(Done)reply;
- (void)snapshotWithId:(nullable id)anId reply:(Answer)reply;
- (void)provideSettingsViewModelsWithContentTypes:(nullable id)types reply:(Answer)reply;
- (void)addChoiceRequestWithChoiceRequest:(nullable id)request onBehalfOfProcess:(nullable id)process reply:(Answer)reply;
- (void)removeChoiceRequestWithChoiceRequest:(nullable id)request reply:(Done)reply;
- (void)selectedChoicesDidChangeFor:(nullable id)anId reply:(Done)reply;
- (void)invokeContextMenuActionWithMenuItemID:(nullable id)menuItemID groupItemID:(nullable id)groupItemID reply:(Done)reply;
- (void)isChoiceDownloadedWith:(nullable id)choiceID reply:(void (^)(NSNumber *_Nullable, NSError *_Nullable))reply;
- (nullable id)downloadWithChoiceID:(nullable id)choiceID reply:(Done)reply;
- (void)pauseDownloadFor:(nullable id)choiceID reply:(Done)reply;
- (void)cancelDownloadFor:(nullable id)choiceID reply:(Done)reply;
- (void)resumeDownloadFor:(nullable id)choiceID reply:(Done)reply;
- (void)removeDownloadFor:(nullable id)choiceID reply:(Done)reply;
- (void)migrateSelectedChoiceFor:(nullable id)anId reply:(Answer)reply;
- (void)migrateFrom:(nullable id)from to:(nullable id)to reply:(Done)reply;
- (void)skipShuffledContentWithId:(nullable id)anId reply:(Done)reply;
- (void)canSkipShuffledContentWithId:(nullable id)anId reply:(void (^)(BOOL, NSError *_Nullable))reply;
- (void)handleDebugRequestFor:(nullable id)request reply:(Answer)reply;
- (void)handleNotificationWithNamed:(nullable id)name reply:(Done)reply;
@end
NS_ASSUME_NONNULL_END
