#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@class KyoSCGlassDockView;

@protocol KyoSCGlassDockDelegate <NSObject>
- (void)glassDock:(KyoSCGlassDockView *)dock didSelectTabAtIndex:(NSUInteger)index;
- (void)glassDockDidTapMiniPlayer:(KyoSCGlassDockView *)dock
             sourceFrameInWindow:(CGRect)frame
            artworkFrameInWindow:(CGRect)artworkFrame
                         artwork:(nullable UIImage *)artwork;
@end

@interface KyoSCGlassDockView : UIView
@property (nonatomic, weak, nullable) id<KyoSCGlassDockDelegate> delegate;
@property (nonatomic, assign) BOOL tabBarVisible;
@property (nonatomic, assign) BOOL miniPlayerVisible;
@property (nonatomic, assign) NSUInteger selectedIndex;
@property (nonatomic, strong, readonly) UIView *miniPlayerView;

- (void)updateWithTabItems:(NSArray<UITabBarItem *> *)items selectedIndex:(NSUInteger)selectedIndex animated:(BOOL)animated;
- (void)setTabBarVisible:(BOOL)visible animated:(BOOL)animated;
- (void)setMiniPlayerVisible:(BOOL)visible animated:(BOOL)animated;
- (void)refreshPlaybackState;
- (CGRect)miniPlayerFrameInWindow;
- (CGRect)miniArtworkFrameInWindow;
- (nullable UIImage *)currentArtworkImage;
- (void)setMiniPlayerContentHidden:(BOOL)hidden;
- (void)setMiniPlayerMorphAlpha:(CGFloat)alpha;
@end

NS_ASSUME_NONNULL_END
