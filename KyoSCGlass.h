#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT UIVisualEffect * _Nullable KyoSCCreateGlassEffect(BOOL interactive, UIColor * _Nullable tintColor);
FOUNDATION_EXPORT UIVisualEffectView *KyoSCMakeGlassView(CGFloat cornerRadius, BOOL capsule, BOOL interactive, UIColor * _Nullable tintColor);
FOUNDATION_EXPORT void KyoSCShapeGlass(UIView *glass, CGFloat radius, BOOL capsule);
FOUNDATION_EXPORT void KyoSCUpdateGlassTint(UIVisualEffectView *view, BOOL interactive, UIColor * _Nullable tintColor);
FOUNDATION_EXPORT void KyoSCApplyGlassBorder(UIView *view, CGFloat alpha);
FOUNDATION_EXPORT void KyoSCSpringAnimate(CGFloat damping, NSTimeInterval duration, void (^animations)(void), void (^ _Nullable completion)(BOOL finished));
FOUNDATION_EXPORT void KyoSCApplyPressScale(UIView *view, BOOL pressed, CGFloat scale);
FOUNDATION_EXPORT NSString *KyoSCFormatDuration(NSTimeInterval seconds);
FOUNDATION_EXPORT CGFloat KyoSCProjectMomentum(CGFloat velocity, CGFloat decelerationRate);
FOUNDATION_EXPORT CGFloat KyoSCScreenCornerRadius(void);
FOUNDATION_EXPORT UIFont *KyoSCMonospacedDigitsFont(UIFont *font);

// Chroma design tokens (Apple Music-style palette).
FOUNDATION_EXPORT const CGFloat kKyoSCRadiusArtwork; // 12
FOUNDATION_EXPORT const CGFloat kKyoSCGlassCircleSize; // 44
FOUNDATION_EXPORT UIColor *KyoSCAccentColor(void); // SoundCloud orange #FF5500

// Animated artwork color field (Apple Music-style flowing backdrop).
@interface KyoSCFlowLayer : CALayer
@property (nonatomic, assign) BOOL moving;
@property (nonatomic, strong, readonly, nullable) UIColor *baseColor;
- (void)setColors:(NSArray<UIColor *> *)colors animated:(BOOL)animated;
@end

// Palette result: flow colors + dominant artwork colors.
@interface KyoSCArtworkPalette : NSObject
@property (nonatomic, strong) UIColor *primaryColor;
@property (nonatomic, strong) UIColor *secondaryColor;
@property (nonatomic, strong) NSArray<UIColor *> *flowColors; // 4 quadrants + whole image (5 colors)
@end

@interface KyoSCArtworkLoader : NSObject
+ (instancetype)sharedLoader;
- (nullable NSURL *)artworkURLForItem:(nullable id)item;
- (nullable UIImage *)cachedImageForURL:(NSURL *)url;
- (nullable KyoSCArtworkPalette *)cachedPaletteForURL:(NSURL *)url;
- (void)loadImageForURL:(NSURL *)url completion:(void (^)(UIImage * _Nullable image, KyoSCArtworkPalette * _Nullable palette))completion;
- (KyoSCArtworkPalette *)paletteForImage:(UIImage *)image;
@end

@interface KyoSCPlaybackBridge : NSObject
+ (instancetype)shared;
- (nullable id)playbackService;
- (nullable id)currentItem;
- (BOOL)hasActiveTrack;
- (BOOL)isPlaying;
- (NSTimeInterval)progressDuration;
- (NSTimeInterval)playableDuration;
- (NSInteger)positionMs;
- (NSInteger)durationSeconds;
- (BOOL)isShuffled;
- (NSInteger)repeatMode; // 0 = off, 1 = one, 2 = all
- (NSString *)currentTrackKey;
- (NSString *)currentTitle;
- (NSString *)currentArtist;
- (nullable NSString *)currentAlbum;
- (BOOL)isCurrentTrackExplicit;
- (void)togglePlayPause;
- (void)playNext;
- (void)playPrevious;
- (void)seekToTime:(NSTimeInterval)seconds;
- (void)toggleShuffle;
- (void)toggleRepeatMode;
- (nullable NSString *)itemChangedNotificationName;
- (BOOL)openArtistProfile;
@end

NS_ASSUME_NONNULL_END
