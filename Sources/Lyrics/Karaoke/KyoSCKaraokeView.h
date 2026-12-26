// Word-by-word karaoke lyrics view (Apple Music-style).
#import <UIKit/UIKit.h>
#import "KyoSCLyrics.h"

NS_ASSUME_NONNULL_BEGIN

@interface KyoSCKaraokeView : UIView
@property (nonatomic, assign) BOOL pausedForTransition;
@property (nonatomic, copy, nullable) void (^onSeek)(NSTimeInterval seconds);
- (void)reloadCurrentTrack;
- (void)resetTrack;
@end

NS_ASSUME_NONNULL_END
