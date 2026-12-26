#import "KyoSCKaraokeView.h"

NS_ASSUME_NONNULL_BEGIN

static const CGFloat kFontSize = 30, kMargin = 24, kLineGap = 24, kRowTighten = 2;
static const CGFloat kDimAlpha = 0.3, kFillEdge = 22, kLift = 2.5, kDimScale = 0.97;
static const CGFloat kAnchor = 0.28;
static const CGFloat kEdgeFade = 0.1;
static const CGFloat kBlurPerLine = 1.4, kMaxBlur = 6;
static const CGFloat kBackingScale = 0.62, kBackingAlpha = 0.8, kBackingGap = 4;
static const CGFloat kCreditSize = 12, kCreditAlpha = 0.4, kCreditBottom = 10;
static const CGFloat kExtrasSide = 44, kExtrasBottom = 12, kExtrasGlyph = 17, kExtrasCreditGap = 12;
static const NSTimeInterval kRestyleFade = 0.3;
static const NSTimeInterval kBrowseHold = 3;
static const double kFloatMinMs = 700, kFloatLeadMs = 80;
static const NSTimeInterval kWholeFade = 0.35;
static const double kWholeRiseMs = 900;
static const double kClockSnapMs = 250, kClockPull = 0.08;
static const CGFloat kSightBehind = 0.5, kSightAhead = 0.5, kSightSlack = 0.25;
static NSString *const kBlurPath = @"filters.gaussianBlur.inputRadius";
enum { kMostSung = 6 };
static const NSInteger kBreakMinMs = 7000;
static const CGFloat kDotShare = 0.5, kDotGapShare = 0.27;
static const double kBreakWait = 0.25, kBreakIn = 0.4, kBreakFadeIn = 0.16, kBreathHalf = 4, kBreathLow = 0.85, kBreathHigh = 1.12;
static const double kBreakOut = 0.35, kBreakSwell = 1.2, kBreakSwellShare = 0.35, kBreakCollapse = 0.5;
static const double kBreakSlack = 0.03;
static const CFTimeInterval kStillFor = 0.1;
static const NSUInteger kLinesPerFrame = 4;
static const CGFloat kSecondShare = 0.67, kThirdShare = 0.54;
static const CGFloat kPairTighten = 2, kPairGap = 4, kPartGap = 6;
static const CGFloat kTranslationLit = 0.6;
static const CFTimeInterval kBreakEpoch = 1.0;

@interface KyoSCCAFilterCompat : NSObject
+ (instancetype)filterWithType:(NSString *)type;
@end

@interface UIButtonConfiguration (KyoSCGlassButtonConfigCompat)
+ (instancetype)glassButtonConfiguration;
@end

FOUNDATION_EXPORT BOOL KyoSCKaraokeReadsRightToLeft(NSString *text);
FOUNDATION_EXPORT BOOL KyoSCKaraokeAlignsRight(KyoSCKaraokeLine *line);

@interface KyoSCKaraokeStyle : NSObject
@property (nonatomic, readonly) NSArray<NSNumber *> *order;
@property (nonatomic, readonly, nullable) UIFont *lyrics;
@property (nonatomic, readonly, nullable) UIFont *pronunciation;
@property (nonatomic, readonly, nullable) UIFont *translation;
@property (nonatomic, readonly) KyoSCKaraokeStyle *backing;
- (instancetype)initWithSize:(CGFloat)size order:(NSArray<NSNumber *> *)order pronunciation:(BOOL)pronunciation translation:(BOOL)translation;
@end

FOUNDATION_EXPORT NSArray<NSNumber *> *KyoSCKaraokeTopsOf(NSArray<KyoSCKaraokeLine *> *lines, CGFloat width, KyoSCKaraokeStyle *style, CGFloat gap);

@interface KyoSCKaraokeLineView : UIView
@property (nonatomic, readonly) KyoSCKaraokeLine *line;
@property (nonatomic, readonly) BOOL right;
@property (nonatomic) BOOL active;
@property (nonatomic) CGFloat blur;
- (instancetype)initWithLine:(KyoSCKaraokeLine *)line width:(CGFloat)width style:(KyoSCKaraokeStyle *)style
                       under:(nullable KyoSCKaraokeLineView *)under blurred:(BOOL)blurred sweepsEstimates:(BOOL)sweepsEstimates;
- (void)showTime:(double)ms;
- (void)showPlain;
@end

@interface KyoSCKaraokeBreakView : UIView
@property (nonatomic) BOOL right;
@property (nonatomic) BOOL rightToLeft;
- (instancetype)initWithFont:(UIFont *)font;
- (void)playFrom:(NSInteger)start to:(NSInteger)end;
- (void)showTime:(double)ms running:(BOOL)running at:(CFTimeInterval)shown;
@end

NS_ASSUME_NONNULL_END
