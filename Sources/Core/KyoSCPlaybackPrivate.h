#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface KyoSCPlaybackServiceAPI : NSObject
+ (nullable id)sharedInstance;
- (nullable id)currentPlayQueueItem;
- (nullable id)currentPlayQueueItemTrack;
- (nullable id)playerLayer;
- (BOOL)isItemPlaying:(id)urn;
- (NSInteger)currentPlayState;
- (nullable NSString *)playbackItemDidChangeNotificationName;
- (double)progressDuration;
- (double)playableDuration;
- (BOOL)shuffled;
- (void)shuffleWithForce:(BOOL)force;
- (void)unshuffle;
- (NSInteger)repeatMode;
- (void)toggleRepeatMode;
- (void)play;
- (void)pause;
- (void)seekToTime:(double)time;
- (void)moveToNextItemWithInteraction:(NSUInteger)interaction;
- (void)moveToPreviousItemWithInteraction:(NSUInteger)interaction;
@end

@interface KyoSCPlayQueueItemAPI : NSObject
- (nullable id)urn;
- (nullable id)artistUrn;
- (nullable id)userUrn;
- (nullable NSURL *)permalinkURL;
- (nullable NSString *)title;
- (nullable NSString *)artistName;
- (nullable NSString *)albumTitle;
- (nullable NSString *)albumName;
- (nullable NSString *)releaseTitle;
- (nullable NSURL *)artworkURL;
- (nullable NSString *)imageUrlTemplate;
- (double)playableDuration;
- (double)fullDuration;
- (BOOL)isExplicit;
- (BOOL)explicit;
- (nullable id)track;
- (nullable NSArray *)transcodings;
- (nullable NSURL *)streamURL;
@end

@interface KyoSCUrnCompat : NSObject
- (nullable NSString *)stringValue;
- (nullable NSString *)urnString;
- (nullable NSString *)stringRepresentation;
@end

NS_ASSUME_NONNULL_END
