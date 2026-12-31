#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const KyoSCDownloadDidChangeNotification;

typedef NS_ENUM(NSInteger, KyoSCDownloadState) {
    KyoSCDownloadStateIdle = 0,
    KyoSCDownloadStateResolving,
    KyoSCDownloadStateDownloading,
    KyoSCDownloadStateFinished,
    KyoSCDownloadStateFailed,
};

@interface KyoSCDownloader : NSObject
+ (instancetype)sharedDownloader;

@property (nonatomic, assign, readonly) KyoSCDownloadState state;
@property (nonatomic, assign, readonly) CGFloat progress; // 0..1
@property (nonatomic, copy, readonly, nullable) NSString *currentTitle;
@property (nonatomic, copy, readonly, nullable) NSString *lastSavedPath;
@property (nonatomic, copy, readonly, nullable) NSString *lastError;

// Download the currently playing track as MP3 into the Documents folder.
- (void)downloadCurrentTrack;

// Download a specific SoundCloud play queue item.
- (void)downloadItem:(nullable id)item;

- (void)cancel;

// Captured from the app's own AVURLAsset requests (fallback stream source).
- (void)noteStreamingURL:(nullable NSURL *)url headers:(nullable NSDictionary<NSString *, NSString *> *)headers;
@end

NS_ASSUME_NONNULL_END
