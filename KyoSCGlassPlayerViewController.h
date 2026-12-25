#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface KyoSCGlassPlayerViewController : UIViewController
@property (nonatomic, assign) CGRect sourceMiniFrameInWindow;
@property (nonatomic, assign) CGRect sourceArtworkFrameInWindow;
@property (nonatomic, strong, nullable) UIImage *sourceArtworkImage;
@property (nonatomic, copy, nullable) void (^onBeginDismiss)(void);
@property (nonatomic, copy, nullable) void (^onMorphProgress)(CGFloat progress); // 0 = mini card, 1 = full player
@property (nonatomic, copy, nullable) void (^onDismiss)(void);
@property (nonatomic, copy, nullable) void (^onRequestNativePlayer)(void);
@property (nonatomic, copy, nullable) void (^onRequestNativeComments)(void);
@property (nonatomic, copy, nullable) void (^onRequestArtistProfile)(void);
@end

NS_ASSUME_NONNULL_END
