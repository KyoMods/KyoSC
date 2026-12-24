#import "KyoSCGlass.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <CoreText/SFNTLayoutTypes.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <math.h>
#import <string.h>

const CGFloat kKyoSCRadiusArtwork = 12.0;
const CGFloat kKyoSCGlassCircleSize = 44.0;

@interface KyoSCUIGlassEffectCompat : UIVisualEffect
+ (instancetype)effectWithStyle:(NSInteger)style;
- (void)setInteractive:(BOOL)interactive;
- (void)setTintColor:(UIColor *)color;
@end

@interface KyoSCUICornerRadiusCompat : NSObject
+ (instancetype)fixedRadius:(CGFloat)radius;
@end

@interface KyoSCUICornerConfigurationCompat : NSObject
+ (instancetype)capsuleConfiguration;
+ (instancetype)configurationWithUniformRadius:(id)radius;
@end

@interface UIView (KyoSCCornerConfigCompat)
- (void)setCornerConfiguration:(id)config;
@end

@interface KyoSCPlaybackServiceAPI : NSObject
+ (id)sharedInstance;
- (id)currentPlayQueueItem;
- (id)currentPlayQueueItemTrack;
- (id)playerLayer;
- (BOOL)isItemPlaying:(id)urn;
- (NSInteger)currentPlayState;
- (NSString *)playbackItemDidChangeNotificationName;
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
- (id)urn;
- (id)artistUrn;
- (id)userUrn;
- (NSURL *)permalinkURL;
- (NSString *)title;
- (NSString *)artistName;
- (NSString *)albumTitle;
- (NSString *)albumName;
- (NSString *)releaseTitle;
- (NSURL *)artworkURL;
- (NSString *)imageUrlTemplate;
- (double)playableDuration;
- (double)fullDuration;
- (BOOL)isExplicit;
- (BOOL)explicit;
- (id)track;
@end

@interface KyoSCUrnCompat : NSObject
- (NSString *)stringValue;
- (NSString *)urnString;
- (NSString *)stringRepresentation;
@end

UIColor *KyoSCAccentColor(void) {
    return [UIColor colorWithRed:1.0 green:0.333 blue:0.0 alpha:1.0]; // #FF5500
}

// Glass surface primitives:
// +effectWithStyle:0 is the only initializer UIGlassEffect exposes.
UIVisualEffect * _Nullable KyoSCCreateGlassEffect(BOOL interactive, UIColor * _Nullable tintColor) {
    if (UIAccessibilityIsReduceTransparencyEnabled()) {
        return nil;
    }
    Class glassClass = NSClassFromString(@"UIGlassEffect");
    if (glassClass && [glassClass respondsToSelector:@selector(effectWithStyle:)]) {
        KyoSCUIGlassEffectCompat *effect = (KyoSCUIGlassEffectCompat *)[(id)glassClass effectWithStyle:0];
        if (effect) {
            if ([effect respondsToSelector:@selector(setInteractive:)]) {
                [effect setInteractive:interactive];
            }
            if (tintColor && [effect respondsToSelector:@selector(setTintColor:)]) {
                [effect setTintColor:tintColor];
            }
            return effect;
        }
    }
    return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
}

// Glass shape helper:
// Use UICornerConfiguration on iOS 26/27 with clipsToBounds = NO so Liquid Glass
// renders its native specular rim, shadow, and refraction unclipped.
void KyoSCShapeGlass(UIView *glass, CGFloat radius, BOOL capsule) {
    Class config = NSClassFromString(@"UICornerConfiguration");
    Class cornerRadius = NSClassFromString(@"UICornerRadius");
    id shape = nil;
    if (config && [glass respondsToSelector:@selector(setCornerConfiguration:)]) {
        if (capsule && [config respondsToSelector:@selector(capsuleConfiguration)]) {
            shape = [(Class)config capsuleConfiguration];
        } else if ([config respondsToSelector:@selector(configurationWithUniformRadius:)] &&
                   cornerRadius && [cornerRadius respondsToSelector:@selector(fixedRadius:)]) {
            shape = [(Class)config configurationWithUniformRadius:[(Class)cornerRadius fixedRadius:radius]];
        }
    }
    if (shape) {
        [glass setCornerConfiguration:shape];
        glass.clipsToBounds = NO;
    } else {
        glass.layer.cornerRadius = capsule ? MIN(glass.bounds.size.width, glass.bounds.size.height) * 0.5 : radius;
        glass.layer.cornerCurve = kCACornerCurveContinuous;
        glass.clipsToBounds = YES;
    }
}

void KyoSCUpdateGlassTint(UIVisualEffectView *view, BOOL interactive, UIColor * _Nullable tintColor) {
    UIVisualEffect *effect = KyoSCCreateGlassEffect(interactive, tintColor);
    view.effect = effect;
    if (!effect) {
        view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    } else if (!NSClassFromString(@"UIGlassEffect")) {
        view.contentView.backgroundColor = tintColor
            ? [tintColor colorWithAlphaComponent:0.20]
            : [UIColor colorWithWhite:0.10 alpha:0.32];
    }
}

UIVisualEffectView *KyoSCMakeGlassView(CGFloat cornerRadius, BOOL capsule, BOOL interactive, UIColor * _Nullable tintColor) {
    UIVisualEffect *effect = KyoSCCreateGlassEffect(interactive, tintColor);
    UIVisualEffectView *view = [[UIVisualEffectView alloc] initWithEffect:effect];
    view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    if (!effect) {
        view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    } else if (!NSClassFromString(@"UIGlassEffect")) {
        view.contentView.backgroundColor = tintColor
            ? [tintColor colorWithAlphaComponent:0.20]
            : [UIColor colorWithWhite:0.10 alpha:0.32];
        KyoSCApplyGlassBorder(view, 0.16);
    }
    KyoSCShapeGlass(view, cornerRadius, capsule);
    return view;
}

void KyoSCApplyGlassBorder(UIView *view, CGFloat alpha) {
    view.layer.borderWidth = 0.5;
    view.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:alpha].CGColor;
}

void KyoSCSpringAnimate(CGFloat damping, NSTimeInterval duration, void (^animations)(void), void (^ _Nullable completion)(BOOL finished)) {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView performWithoutAnimation:animations];
        if (completion) {
            completion(YES);
        }
        return;
    }
    [UIView animateWithDuration:duration
                          delay:0.0
         usingSpringWithDamping:damping
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:animations
                     completion:completion];
}

void KyoSCApplyPressScale(UIView *view, BOOL pressed, CGFloat scale) {
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.10
                              delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            view.alpha = pressed ? 0.60 : 1.0;
        } completion:nil];
        return;
    }
    [UIView animateWithDuration:(pressed ? 0.11 : 0.30)
                          delay:0.0
         usingSpringWithDamping:(pressed ? 1.0 : 0.68)
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        view.transform = pressed ? CGAffineTransformMakeScale(scale, scale) : CGAffineTransformIdentity;
    } completion:nil];
}

NSString *KyoSCFormatDuration(NSTimeInterval seconds) {
    if (!isfinite(seconds) || seconds < 0.0) {
        seconds = 0.0;
    }
    NSInteger total = (NSInteger)llround(seconds);
    NSInteger hours = total / 3600;
    NSInteger mins = (total % 3600) / 60;
    NSInteger secs = total % 60;
    if (hours > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hours, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)mins, (long)secs];
}

CGFloat KyoSCProjectMomentum(CGFloat velocity, CGFloat decelerationRate) {
    return (velocity / 1000.0) * decelerationRate / (1.0 - decelerationRate);
}

CGFloat KyoSCScreenCornerRadius(void) {
    static CGFloat radius = 0.0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        radius = 55.0;
        @try {
            id value = [[UIScreen mainScreen] valueForKey:@"_displayCornerRadius"];
            if ([value respondsToSelector:@selector(doubleValue)] && [value doubleValue] > 0.0) {
                radius = (CGFloat)[value doubleValue];
            }
        } @catch (__unused NSException *e) {}
    });
    return radius;
}

UIFont *KyoSCMonospacedDigitsFont(UIFont *font) {
    if (!font) {
        return nil;
    }
    NSArray *features = @[
        @{
            UIFontFeatureTypeIdentifierKey: @(kNumberSpacingType),
            UIFontFeatureSelectorIdentifierKey: @(kMonospacedNumbersSelector),
        }
    ];
    UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorByAddingAttributes:@{
        UIFontDescriptorFeatureSettingsAttribute: features
    }];
    return [UIFont fontWithDescriptor:descriptor size:font.pointSize];
}

#pragma mark - KyoSCFlowLayer (animated artwork color field)

enum { kFlowDiscs = 5 };

typedef struct {
    CGFloat x, y, diameter, driftX, driftY;
    CFTimeInterval loop;
    BOOL clockwise;
    CFTimeInterval breath;
} KyoSCFlowDisc;

static const KyoSCFlowDisc kFlowDisc[kFlowDiscs] = {
    {0.22, 0.20, 0.80, 0.26, 0.10, 29, YES, 13},
    {0.80, 0.28, 0.75, 0.22, 0.12, 37, NO,  17},
    {0.20, 0.74, 0.78, 0.24, 0.11, 31, NO,  19},
    {0.78, 0.84, 0.80, 0.26, 0.09, 41, YES, 11},
    {0.50, 0.50, 0.75, 0.18, 0.14, 53, YES, 23},
};

static const CGFloat kFlowBreathSmall = 0.85;
static const CGFloat kFlowBreathLarge = 1.18;
static const CFTimeInterval kFlowRecolorDuration = 1.2;
static const CGFloat kFlowBaseShade = 0.64;
static const CGFloat kFlowShadeFrom = 0.45;
static const CGFloat kFlowShadeBottom = 0.26;

static NSDictionary *KyoSCNoLayerActions(void) {
    static NSDictionary *none = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSNull *off = [NSNull null];
        none = @{
            @"bounds": off, @"position": off, @"frame": off, @"transform": off,
            @"backgroundColor": off, @"colors": off, @"hidden": off, @"opacity": off
        };
    });
    return none;
}

static UIColor *KyoSCShadeColor(UIColor *color, CGFloat share) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        return color;
    }
    return [UIColor colorWithRed:r * share green:g * share blue:b * share alpha:1.0];
}

static NSArray *KyoSCDiscColors(UIColor *color) {
    return @[
        (id)color.CGColor,
        (id)[color colorWithAlphaComponent:0.55].CGColor,
        (id)[color colorWithAlphaComponent:0.0].CGColor
    ];
}

@implementation KyoSCFlowLayer {
    CALayer *_base;
    CAGradientLayer *_discs[kFlowDiscs];
    CAGradientLayer *_shade;
    CGSize _laidOutFor;
    CFTimeInterval _elapsed;
    CFTimeInterval _since;
    BOOL _moving;
    UIColor *_baseColor;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    self.actions = KyoSCNoLayerActions();
    _base = [CALayer layer];
    _base.actions = KyoSCNoLayerActions();
    _base.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1.0].CGColor;
    [self addSublayer:_base];

    for (int i = 0; i < kFlowDiscs; i++) {
        CAGradientLayer *disc = [CAGradientLayer layer];
        disc.actions = KyoSCNoLayerActions();
        disc.type = kCAGradientLayerRadial;
        disc.startPoint = CGPointMake(0.5, 0.5);
        disc.endPoint = CGPointMake(1.0, 1.0);
        disc.locations = @[@0.0, @0.45, @1.0];
        disc.colors = KyoSCDiscColors([UIColor clearColor]);
        if (i == kFlowDiscs - 1) {
            [self insertSublayer:disc above:_base];
        } else {
            [self addSublayer:disc];
        }
        _discs[i] = disc;
    }

    _shade = [CAGradientLayer layer];
    _shade.actions = KyoSCNoLayerActions();
    _shade.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:kFlowShadeBottom].CGColor
    ];
    _shade.locations = @[@(kFlowShadeFrom), @1.0];
    [self addSublayer:_shade];
    return self;
}

- (UIColor *)baseColor {
    return _baseColor;
}

- (BOOL)moving {
    return _moving;
}

- (void)layoutSublayers {
    [super layoutSublayers];
    CGRect bounds = self.bounds;
    _base.frame = bounds;
    _shade.frame = bounds;
    if (CGSizeEqualToSize(bounds.size, _laidOutFor) || bounds.size.width < 1.0 || bounds.size.height < 1.0) {
        return;
    }
    _laidOutFor = bounds.size;
    BOOL wasMoving = _moving;
    if (wasMoving) [self stop];
    CGFloat side = MAX(bounds.size.width, bounds.size.height);
    for (int i = 0; i < kFlowDiscs; i++) {
        CGFloat diameter = round(side * kFlowDisc[i].diameter);
        _discs[i].bounds = CGRectMake(0.0, 0.0, diameter, diameter);
        _discs[i].position = [self restOf:i];
        _discs[i].transform = CATransform3DIdentity;
    }
    if (wasMoving) [self start];
}

- (CGPoint)restOf:(int)i {
    CGSize sz = self.bounds.size;
    return CGPointMake(sz.width * kFlowDisc[i].x, sz.height * kFlowDisc[i].y);
}

- (CGPathRef)newLoopOf:(int)i {
    CGSize sz = self.bounds.size;
    CGPoint rest = [self restOf:i];
    CGFloat rx = sz.width * kFlowDisc[i].driftX;
    CGFloat ry = sz.height * kFlowDisc[i].driftY;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddArc(path, NULL, 0.0, 0.0, 1.0, M_PI, M_PI + (kFlowDisc[i].clockwise ? -2.0 : 2.0) * M_PI, kFlowDisc[i].clockwise);
    CGAffineTransform place = CGAffineTransformMake(rx, 0.0, 0.0, ry, rest.x + rx, rest.y);
    CGPathRef loop = CGPathCreateCopyByTransformingPath(path, &place);
    CGPathRelease(path);
    return loop;
}

- (void)setMoving:(BOOL)moving {
    if (moving == _moving) return;
    _moving = moving;
    if (moving) [self start];
    else [self stop];
}

- (void)start {
    if (self.bounds.size.width < 1.0) return;
    _since = CACurrentMediaTime();
    CAFrameRateRange rate = CAFrameRateRangeMake(15, 60, 30);
    for (int i = 0; i < kFlowDiscs; i++) {
        CAGradientLayer *disc = _discs[i];
        CGPathRef loop = [self newLoopOf:i];
        CAKeyframeAnimation *drift = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        drift.path = loop;
        CGPathRelease(loop);
        drift.calculationMode = kCAAnimationPaced;
        drift.duration = kFlowDisc[i].loop;
        drift.repeatCount = HUGE_VALF;
        drift.timeOffset = fmod(_elapsed, kFlowDisc[i].loop);
        drift.preferredFrameRateRange = rate;
        [disc addAnimation:drift forKey:@"drift"];

        CABasicAnimation *breath = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        breath.fromValue = @(kFlowBreathSmall);
        breath.toValue = @(kFlowBreathLarge);
        breath.duration = kFlowDisc[i].breath;
        breath.autoreverses = YES;
        breath.repeatCount = HUGE_VALF;
        breath.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        breath.timeOffset = fmod(_elapsed, 2.0 * kFlowDisc[i].breath);
        breath.preferredFrameRateRange = rate;
        [disc addAnimation:breath forKey:@"breath"];
    }
}

- (void)stop {
    if (_since > 0.0) _elapsed += CACurrentMediaTime() - _since;
    _since = 0.0;
    for (int i = 0; i < kFlowDiscs; i++) {
        CAGradientLayer *disc = _discs[i];
        CALayer *shown = disc.presentationLayer;
        if (shown) {
            disc.position = shown.position;
            disc.transform = shown.transform;
        }
        [disc removeAnimationForKey:@"drift"];
        [disc removeAnimationForKey:@"breath"];
    }
}

- (void)setColors:(NSArray<UIColor *> *)colors animated:(BOOL)animated {
    if (colors.count < kFlowDiscs) return;
    _baseColor = KyoSCShadeColor(colors[4], kFlowBaseShade);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self recolor:_base key:@"backgroundColor" to:(__bridge id)_baseColor.CGColor animated:animated];
    for (int i = 0; i < kFlowDiscs; i++) {
        [self recolor:_discs[i] key:@"colors" to:KyoSCDiscColors(colors[i]) animated:animated];
    }
    [CATransaction commit];
}

- (void)recolor:(CALayer *)layer key:(NSString *)key to:(id)value animated:(BOOL)animated {
    id from = [(layer.presentationLayer ?: layer) valueForKey:key];
    [layer setValue:value forKey:key];
    if (!animated || !from) return;
    CABasicAnimation *blend = [CABasicAnimation animationWithKeyPath:key];
    blend.fromValue = from;
    blend.toValue = value;
    blend.duration = kFlowRecolorDuration;
    blend.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:blend forKey:key];
}

@end

#pragma mark - KyoSCArtworkPalette & KyoSCArtworkLoader (dominant color extraction)

static const size_t kPaletteSample = 64;
static const CGFloat kFlowLuminanceMin = 0.05;
static const CGFloat kFlowLuminanceMax = 0.17;
static const CGFloat kFlowContrastMax = 0.09;
static const CGFloat kFlowSaturationLift = 1.35;
static const CGFloat kFlowSaturationMax = 0.90;
static const CGFloat kFlowMaxLift = 6.5;

static CGFloat KyoSCToLinear(CGFloat c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static CGFloat KyoSCToEncoded(CGFloat c) {
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

static BOOL KyoSCDominantInRegion(const uint8_t *px, size_t x0, size_t y0, size_t x1, size_t y1, CGFloat out[3]) {
    enum { kBins = 512 };
    double sums[kBins][3];
    double scores[kBins];
    size_t counts[kBins];
    memset(sums, 0, sizeof(sums));
    memset(scores, 0, sizeof(scores));
    memset(counts, 0, sizeof(counts));

    for (size_t i = 0; px && i < kPaletteSample * kPaletteSample; i++) {
        size_t x = i % kPaletteSample;
        size_t y = i / kPaletteSample;
        if (x < x0 || x >= x1 || y < y0 || y >= y1) continue;
        const uint8_t *p = px + i * 4;
        if (p[3] < 128) continue;
        int bin = ((p[0] >> 5) << 6) | ((p[1] >> 5) << 3) | (p[2] >> 5);
        CGFloat high = MAX(p[0], MAX(p[1], p[2])) / 255.0;
        CGFloat low = MIN(p[0], MIN(p[1], p[2])) / 255.0;
        CGFloat sat = high > 0.0 ? (high - low) / high : 0.0;
        scores[bin] += (0.25 + sat) * (high < 0.12 ? 0.3 : 1.0) * (low > 0.88 ? 0.3 : 1.0);
        counts[bin]++;
        sums[bin][0] += KyoSCToLinear(p[0] / 255.0);
        sums[bin][1] += KyoSCToLinear(p[1] / 255.0);
        sums[bin][2] += KyoSCToLinear(p[2] / 255.0);
    }

    int best = 0;
    for (int i = 1; i < kBins; i++) {
        if (scores[i] > scores[best]) best = i;
    }
    if (!counts[best]) return NO;
    for (int k = 0; k < 3; k++) {
        out[k] = sums[best][k] / (double)counts[best];
    }
    return YES;
}

static UIColor *KyoSCFlowColorForLinear(const CGFloat linear[3], CGFloat ceiling) {
    CGFloat r = KyoSCToEncoded(linear[0]);
    CGFloat g = KyoSCToEncoded(linear[1]);
    CGFloat b = KyoSCToEncoded(linear[2]);
    CGFloat h = 0, s = 0, v = 0, a = 1;
    [[UIColor colorWithRed:r green:g blue:b alpha:1.0] getHue:&h saturation:&s brightness:&v alpha:&a];
    [[UIColor colorWithHue:h saturation:MIN(kFlowSaturationMax, MAX(s, s * kFlowSaturationLift)) brightness:v alpha:1.0] getRed:&r green:&g blue:&b alpha:&a];
    CGFloat lr = KyoSCToLinear(r);
    CGFloat lg = KyoSCToLinear(g);
    CGFloat lb = KyoSCToLinear(b);
    CGFloat lum = 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
    CGFloat k = 1.0;
    if (lum > ceiling) {
        k = ceiling / lum;
    } else if (lum > 0.0 && lum < kFlowLuminanceMin) {
        k = MIN(kFlowMaxLift, kFlowLuminanceMin / lum);
    }
    return [UIColor colorWithRed:KyoSCToEncoded(MIN(1.0, lr * k))
                           green:KyoSCToEncoded(MIN(1.0, lg * k))
                            blue:KyoSCToEncoded(MIN(1.0, lb * k))
                           alpha:1.0];
}

@implementation KyoSCArtworkPalette
@end

@interface KyoSCArtworkLoader ()
@property (nonatomic, strong) NSCache<NSURL *, UIImage *> *imageCache;
@property (nonatomic, strong) NSCache<NSURL *, KyoSCArtworkPalette *> *paletteCache;
@property (nonatomic, strong) NSMutableDictionary<NSURL *, NSMutableArray<void (^)(UIImage *, KyoSCArtworkPalette *)> *> *pending;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) dispatch_queue_t paletteQueue;
@end

@implementation KyoSCArtworkLoader

+ (instancetype)sharedLoader {
    static KyoSCArtworkLoader *loader = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        loader = [[KyoSCArtworkLoader alloc] init];
    });
    return loader;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _imageCache = [[NSCache alloc] init];
        _imageCache.countLimit = 64;
        _paletteCache = [[NSCache alloc] init];
        _paletteCache.countLimit = 64;
        _pending = [NSMutableDictionary dictionary];
        _paletteQueue = dispatch_queue_create("kyosc.glass.palette", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        config.requestCachePolicy = NSURLRequestReturnCacheDataElseLoad;
        _session = [NSURLSession sessionWithConfiguration:config];
    }
    return self;
}

- (nullable NSURL *)artworkURLForItem:(nullable id)item {
    if (!item) return nil;
    if ([item respondsToSelector:@selector(imageUrlTemplate)]) {
        NSString *tmpl = [(KyoSCPlayQueueItemAPI *)item imageUrlTemplate];
        if ([tmpl isKindOfClass:[NSString class]] && tmpl.length > 0) {
            NSString *resolved = [tmpl stringByReplacingOccurrencesOfString:@"{size}" withString:@"t500x500"];
            NSURL *url = [NSURL URLWithString:resolved];
            if (url) return url;
        }
    }
    if ([item respondsToSelector:@selector(artworkURL)]) {
        NSURL *url = [(KyoSCPlayQueueItemAPI *)item artworkURL];
        if ([url isKindOfClass:[NSURL class]]) {
            NSString *str = url.absoluteString;
            if ([str containsString:@"-large."]) {
                str = [str stringByReplacingOccurrencesOfString:@"-large." withString:@"-t500x500."];
            } else if ([str containsString:@"-t120x120."]) {
                str = [str stringByReplacingOccurrencesOfString:@"-t120x120." withString:@"-t500x500."];
            }
            return [NSURL URLWithString:str] ?: url;
        }
    }
    return nil;
}

- (nullable UIImage *)cachedImageForURL:(NSURL *)url {
    return url ? [self.imageCache objectForKey:url] : nil;
}

- (nullable KyoSCArtworkPalette *)cachedPaletteForURL:(NSURL *)url {
    return url ? [self.paletteCache objectForKey:url] : nil;
}

- (void)loadImageForURL:(NSURL *)url completion:(void (^)(UIImage * _Nullable, KyoSCArtworkPalette * _Nullable))completion {
    if (!url) {
        if (completion) completion(nil, nil);
        return;
    }
    UIImage *cached = [self.imageCache objectForKey:url];
    if (cached) {
        KyoSCArtworkPalette *palette = [self.paletteCache objectForKey:url];
        if (palette) {
            if (completion) completion(cached, palette);
            return;
        }
        dispatch_async(self.paletteQueue, ^{
            KyoSCArtworkPalette *computed = [self paletteForImage:cached];
            [self.paletteCache setObject:computed forKey:url];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(cached, computed);
            });
        });
        return;
    }
    @synchronized(self.pending) {
        NSMutableArray *list = self.pending[url];
        if (list) {
            if (completion) [list addObject:[completion copy]];
            return;
        }
        list = [NSMutableArray array];
        if (completion) [list addObject:[completion copy]];
        self.pending[url] = list;
    }
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = (!error && data.length > 0) ? [UIImage imageWithData:data] : nil;
        KyoSCArtworkPalette *palette = nil;
        if (image) {
            palette = [self paletteForImage:image];
            [self.imageCache setObject:image forKey:url];
            [self.paletteCache setObject:palette forKey:url];
        }
        NSArray *callbacks = nil;
        @synchronized(self.pending) {
            callbacks = [self.pending[url] copy];
            [self.pending removeObjectForKey:url];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            for (void (^cb)(UIImage *, KyoSCArtworkPalette *) in callbacks) {
                cb(image, palette);
            }
        });
    }];
    [task resume];
}

- (KyoSCArtworkPalette *)paletteForImage:(UIImage *)image {
    KyoSCArtworkPalette *palette = [[KyoSCArtworkPalette alloc] init];
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, kPaletteSample, kPaletteSample, 8, kPaletteSample * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);

    UIColor *fallbackMain = [UIColor colorWithRed:0.18 green:0.15 blue:0.14 alpha:1.0];
    UIColor *fallbackDark = [UIColor colorWithRed:0.08 green:0.08 blue:0.09 alpha:1.0];

    if (!ctx || !image.CGImage) {
        if (ctx) CGContextRelease(ctx);
        palette.primaryColor = KyoSCAccentColor();
        palette.secondaryColor = fallbackDark;
        palette.flowColors = @[fallbackMain, fallbackDark, fallbackMain, fallbackDark, fallbackMain];
        return palette;
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, kPaletteSample, kPaletteSample), image.CGImage);
    const uint8_t *px = (const uint8_t *)CGBitmapContextGetData(ctx);

    CGFloat ceiling = UIAccessibilityDarkerSystemColorsEnabled() ? kFlowContrastMax : kFlowLuminanceMax;
    size_t half = kPaletteSample / 2;
    size_t regions[5][4] = {
        {0,    0,    half,           half},
        {half, 0,    kPaletteSample, half},
        {0,    half, half,           kPaletteSample},
        {half, half, kPaletteSample, kPaletteSample},
        {0,    0,    kPaletteSample, kPaletteSample}
    };
    NSMutableArray<UIColor *> *flowColors = [NSMutableArray arrayWithCapacity:5];
    CGFloat linear[3];
    for (int i = 0; i < 5; i++) {
        if (KyoSCDominantInRegion(px, regions[i][0], regions[i][1], regions[i][2], regions[i][3], linear)) {
            [flowColors addObject:KyoSCFlowColorForLinear(linear, ceiling)];
        } else {
            [flowColors addObject:fallbackMain];
        }
    }
    // Derive a vibrant accent color from the whole artwork for the mini-player progress bar.
    UIColor *accent = KyoSCAccentColor();
    if (KyoSCDominantInRegion(px, 0, 0, kPaletteSample, kPaletteSample, linear)) {
        CGFloat r = KyoSCToEncoded(linear[0]);
        CGFloat g = KyoSCToEncoded(linear[1]);
        CGFloat b = KyoSCToEncoded(linear[2]);
        CGFloat h = 0, s = 0, v = 0, a = 1;
        [[UIColor colorWithRed:r green:g blue:b alpha:1.0] getHue:&h saturation:&s brightness:&v alpha:&a];
        if (s > 0.12) {
            accent = [UIColor colorWithHue:h saturation:MAX(0.55, MIN(0.95, s * 1.2)) brightness:MAX(0.72, MIN(1.0, v * 1.25)) alpha:1.0];
        } else {
            accent = [UIColor colorWithWhite:0.92 alpha:1.0];
        }
    }
    CGContextRelease(ctx);

    palette.flowColors = flowColors;
    palette.primaryColor = accent;
    palette.secondaryColor = flowColors[4];
    return palette;
}

@end

#pragma mark - KyoSCPlaybackBridge

@implementation KyoSCPlaybackBridge

+ (instancetype)shared {
    static KyoSCPlaybackBridge *bridge = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        bridge = [[KyoSCPlaybackBridge alloc] init];
    });
    return bridge;
}

- (nullable id)playbackService {
    Class cls = NSClassFromString(@"_TtC8Playback15PlaybackService");
    if (cls && [cls respondsToSelector:@selector(sharedInstance)]) {
        return [cls sharedInstance];
    }
    return nil;
}

- (nullable id)currentItem {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(currentPlayQueueItem)]) {
        return [service currentPlayQueueItem];
    }
    return nil;
}

- (BOOL)hasActiveTrack {
    return [self currentItem] != nil;
}

- (BOOL)isPlaying {
    id service = [self playbackService];
    id item = [self currentItem];
    if (!service || !item) return NO;

    // IMPORTANT: Do NOT access -[PlaybackService playerLayer] here!
    // Accessing SoundCloud's AVPlayerLayer repeatedly (especially during 120Hz karaoke ticks)
    // races with MediaToolbox's figlayersync_setLayerArrays background queue and crashes in
    // -[CALayer superlayer] (AVPlayerLayerIntermediateLayer).
    // Read MPNowPlayingInfoCenter playback rate + SoundCloud's currentPlayState instead.
    double mpRate = -1.0;
    NSDictionary *info = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo;
    id rateObj = info[MPNowPlayingInfoPropertyPlaybackRate];
    if ([rateObj respondsToSelector:@selector(doubleValue)]) {
        mpRate = [rateObj doubleValue];
    }

    NSInteger playState = -1;
    if ([service respondsToSelector:@selector(currentPlayState)]) {
        playState = [service currentPlayState];
    }

    BOOL result = NO;
    if (playState == 2) {
        result = NO;
    } else if (mpRate >= 0.0) {
        result = (mpRate > 0.01);
    } else {
        result = (playState > 0);
    }

    static NSInteger sLastState = -99;
    static NSInteger sLastResult = -1;
    static NSInteger sLastMp = -99;
    NSInteger mpInt = (NSInteger)llround(mpRate * 100.0);
    if (playState != sLastState || (NSInteger)result != sLastResult || mpInt != sLastMp) {
        sLastState = playState;
        sLastResult = (NSInteger)result;
        sLastMp = mpInt;
        os_log(OS_LOG_DEFAULT, "KyoSC PlayState: result=%{public}d mpRate=%.2f scState=%{public}ld",
               result, mpRate, (long)playState);
    }
    return result;
}

- (NSTimeInterval)progressDuration {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(progressDuration)]) {
        double v = [service progressDuration];
        return isfinite(v) && v >= 0.0 ? v : 0.0;
    }
    return 0.0;
}

- (NSTimeInterval)playableDuration {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(playableDuration)]) {
        double v = [service playableDuration];
        if (isfinite(v) && v > 0.0) return v;
    }
    id item = [self currentItem];
    if (item && [item respondsToSelector:@selector(playableDuration)]) {
        double v = [(KyoSCPlayQueueItemAPI *)item playableDuration];
        return isfinite(v) && v > 0.0 ? v : 0.0;
    }
    return 0.0;
}

- (NSInteger)positionMs {
    id service = [self playbackService];
    if (!service || ![self currentItem]) return -1;
    // Use SoundCloud's progressDuration directly (zero AVPlayerLayer access on 120Hz loop).
    // KyoSCKaraokeView smooths between progress updates using its display-link predictor.
    NSTimeInterval prog = [self progressDuration];
    return isfinite(prog) && prog >= 0.0 ? (NSInteger)llround(prog * 1000.0) : -1;
}

- (NSInteger)durationSeconds {
    NSTimeInterval dur = [self playableDuration];
    if (dur <= 0.0) {
        id item = [self currentItem];
        if (item && [item respondsToSelector:@selector(fullDuration)]) {
            double v = [(KyoSCPlayQueueItemAPI *)item fullDuration];
            if (isfinite(v) && v > 0.0) dur = v;
        }
    }
    return dur > 0.0 ? (NSInteger)llround(dur) : 0;
}

- (BOOL)isShuffled {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(shuffled)]) {
        return [service shuffled];
    }
    return NO;
}

- (NSInteger)repeatMode {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(repeatMode)]) {
        return [service repeatMode];
    }
    return 0;
}

- (NSString *)currentTrackKey {
    id item = [self currentItem];
    if (!item) return @"";
    if ([item respondsToSelector:@selector(urn)]) {
        NSString *urnStr = KyoSCStringFromUrn([(KyoSCPlayQueueItemAPI *)item urn]);
        if (urnStr.length > 0) return urnStr;
    }
    if ([item respondsToSelector:@selector(permalinkURL)]) {
        NSURL *url = [(KyoSCPlayQueueItemAPI *)item permalinkURL];
        if ([url isKindOfClass:[NSURL class]] && url.absoluteString.length > 0) return url.absoluteString;
    }
    NSString *title = [self currentTitle];
    NSString *artist = [self currentArtist];
    return [NSString stringWithFormat:@"%@|%@", title ?: @"", artist ?: @""];
}

- (NSString *)currentTitle {
    id item = [self currentItem];
    if (item && [item respondsToSelector:@selector(title)]) {
        NSString *title = [(KyoSCPlayQueueItemAPI *)item title];
        if ([title isKindOfClass:[NSString class]] && title.length > 0) return title;
    }
    return @"SoundCloud";
}

- (NSString *)currentArtist {
    id item = [self currentItem];
    if (item && [item respondsToSelector:@selector(artistName)]) {
        NSString *artist = [(KyoSCPlayQueueItemAPI *)item artistName];
        if ([artist isKindOfClass:[NSString class]] && artist.length > 0) return artist;
    }
    return @"";
}

- (nullable NSString *)currentAlbum {
    id item = [self currentItem];
    if (!item) return nil;
    NSArray *candidates = @[item];
    if ([item respondsToSelector:@selector(track)]) {
        id track = [(KyoSCPlayQueueItemAPI *)item track];
        if (track) candidates = @[item, track];
    }
    SEL sels[3] = {@selector(albumTitle), @selector(albumName), @selector(releaseTitle)};
    for (id obj in candidates) {
        for (int i = 0; i < 3; i++) {
            SEL sel = sels[i];
            if ([obj respondsToSelector:sel]) {
                NSString *val = nil;
                if (i == 0) val = [(KyoSCPlayQueueItemAPI *)obj albumTitle];
                else if (i == 1) val = [(KyoSCPlayQueueItemAPI *)obj albumName];
                else val = [(KyoSCPlayQueueItemAPI *)obj releaseTitle];
                if ([val isKindOfClass:[NSString class]] && val.length > 0) return val;
            }
        }
    }
    return nil;
}

- (BOOL)isCurrentTrackExplicit {
    id item = [self currentItem];
    if (!item) return NO;
    BOOL hasSel = NO;
    BOOL result = NO;
    if ([item respondsToSelector:@selector(isExplicit)]) {
        hasSel = YES;
        result = [(KyoSCPlayQueueItemAPI *)item isExplicit];
    } else if ([item respondsToSelector:@selector(explicit)]) {
        hasSel = YES;
        result = [(KyoSCPlayQueueItemAPI *)item explicit];
    } else if ([item respondsToSelector:@selector(track)]) {
        id track = [(KyoSCPlayQueueItemAPI *)item track];
        if (track && [track respondsToSelector:@selector(isExplicit)]) {
            hasSel = YES;
            result = [(KyoSCPlayQueueItemAPI *)track isExplicit];
        } else if (track && [track respondsToSelector:@selector(explicit)]) {
            hasSel = YES;
            result = [(KyoSCPlayQueueItemAPI *)track explicit];
        }
    }
    id service = [self playbackService];
    if (!hasSel && service && [service respondsToSelector:@selector(currentPlayQueueItemTrack)]) {
        id track = [(KyoSCPlaybackServiceAPI *)service currentPlayQueueItemTrack];
        if (track && [track respondsToSelector:@selector(isExplicit)]) {
            hasSel = YES;
            result = [(KyoSCPlayQueueItemAPI *)track isExplicit];
        } else if (track && [track respondsToSelector:@selector(explicit)]) {
            hasSel = YES;
            result = [(KyoSCPlayQueueItemAPI *)track explicit];
        }
    }
    static NSString *sLastTitle = nil;
    NSString *title = [self currentTitle];
    if (![title isEqualToString:sLastTitle]) {
        sLastTitle = [title copy];
        os_log(OS_LOG_DEFAULT, "KyoSC Explicit: title=%{public}@ item=%{public}@ hasSel=%{public}d isExplicit=%{public}d",
               title, NSStringFromClass([item class]), hasSel, result);
    }
    return result;
}

- (void)togglePlayPause {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    if ([self isPlaying]) {
        if ([service respondsToSelector:@selector(pause)]) [service pause];
    } else {
        if ([service respondsToSelector:@selector(play)]) [service play];
    }
}

- (void)playNext {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (service && [service respondsToSelector:@selector(moveToNextItemWithInteraction:)]) {
        [service moveToNextItemWithInteraction:0];
    }
}

- (void)playPrevious {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    if ([self progressDuration] > 3.0 && [service respondsToSelector:@selector(seekToTime:)]) {
        [service seekToTime:0.0];
        return;
    }
    if ([service respondsToSelector:@selector(moveToPreviousItemWithInteraction:)]) {
        [service moveToPreviousItemWithInteraction:0];
    }
}

- (void)seekToTime:(NSTimeInterval)seconds {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    NSTimeInterval dur = [self playableDuration];
    double clamped = fmax(0.0, dur > 0.0 ? fmin(seconds, dur) : seconds);
    os_log(OS_LOG_DEFAULT, "KyoSC seekToTime: target=%.2f dur=%.2f hasSel=%{public}d",
           clamped, dur, [service respondsToSelector:@selector(seekToTime:)]);
    if ([service respondsToSelector:@selector(seekToTime:)]) {
        [service seekToTime:clamped];
    }
}

- (void)toggleShuffle {
    id service = [self playbackService];
    if (!service) return;
    if ([self isShuffled]) {
        if ([service respondsToSelector:@selector(unshuffle)]) [service unshuffle];
    } else {
        if ([service respondsToSelector:@selector(shuffleWithForce:)]) [service shuffleWithForce:YES];
    }
}

- (void)toggleRepeatMode {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(toggleRepeatMode)]) {
        [service toggleRepeatMode];
    }
}

- (nullable NSString *)itemChangedNotificationName {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(playbackItemDidChangeNotificationName)]) {
        NSString *name = [service playbackItemDidChangeNotificationName];
        if ([name isKindOfClass:[NSString class]] && name.length > 0) {
            return name;
        }
    }
    return nil;
}

static NSString *KyoSCStringFromUrn(id urn) {
    if (!urn) return nil;
    if ([urn isKindOfClass:[NSString class]]) return (NSString *)urn;
    if ([urn respondsToSelector:@selector(stringValue)]) {
        id v = [(KyoSCUrnCompat *)urn stringValue];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    }
    if ([urn respondsToSelector:@selector(urnString)]) {
        id v = [(KyoSCUrnCompat *)urn urnString];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    }
    if ([urn respondsToSelector:@selector(stringRepresentation)]) {
        id v = [(KyoSCUrnCompat *)urn stringRepresentation];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return v;
    }
    NSString *desc = [urn description];
    return [desc isKindOfClass:[NSString class]] ? desc : nil;
}

static BOOL KyoSCDispatchInAppURL(NSURL *url) {
    if (!url) return NO;
    UIApplication *app = [UIApplication sharedApplication];
    id<UIApplicationDelegate> delegate = app.delegate;
    if ([url.scheme isEqualToString:@"soundcloud"] &&
        delegate && [delegate respondsToSelector:@selector(application:openURL:options:)]) {
        BOOL handled = [delegate application:app openURL:url options:@{}];
        os_log(OS_LOG_DEFAULT, "KyoSC openArtist delegate openURL %{public}@ -> %{public}d", url.absoluteString, handled);
        if (handled) return YES;
    }
    if ([url.scheme isEqualToString:@"https"] &&
        delegate && [delegate respondsToSelector:@selector(application:continueUserActivity:restorationHandler:)]) {
        NSUserActivity *activity = [[NSUserActivity alloc] initWithActivityType:NSUserActivityTypeBrowsingWeb];
        activity.webpageURL = url;
        BOOL handled = [delegate application:app continueUserActivity:activity restorationHandler:^(NSArray<id<UIUserActivityRestoring>> *restorableObjects) {}];
        os_log(OS_LOG_DEFAULT, "KyoSC openArtist continueUserActivity %{public}@ -> %{public}d", url.absoluteString, handled);
        if (handled) return YES;
    }
    return NO;
}

- (BOOL)openArtistProfile {
    id item = [self currentItem];
    if (!item) return NO;

    id artistUrnObj = nil;
    if ([item respondsToSelector:@selector(artistUrn)]) {
        artistUrnObj = [(KyoSCPlayQueueItemAPI *)item artistUrn];
    }
    if (!artistUrnObj && [item respondsToSelector:@selector(userUrn)]) {
        artistUrnObj = [(KyoSCPlayQueueItemAPI *)item userUrn];
    }
    NSString *artistUrnStr = KyoSCStringFromUrn(artistUrnObj);
    NSURL *permalink = [item respondsToSelector:@selector(permalinkURL)] ? [(KyoSCPlayQueueItemAPI *)item permalinkURL] : nil;
    NSString *artistName = [self currentArtist];

    os_log(OS_LOG_DEFAULT, "KyoSC openArtist item=%{public}@ artistUrn=%{public}@ permalink=%{public}@ name=%{public}@",
           NSStringFromClass([item class]),
           artistUrnStr ?: @"nil",
           permalink.absoluteString ?: @"nil",
           artistName ?: @"nil");

    // 1. Prefer artist permalink (https://soundcloud.com/<slug>) via SoundCloud's universal link handler.
    if ([permalink isKindOfClass:[NSURL class]] && [permalink.host containsString:@"soundcloud.com"]) {
        NSArray<NSString *> *parts = permalink.pathComponents;
        if (parts.count >= 2 && parts[1].length > 0 && ![parts[1] isEqualToString:@"/"]) {
            NSString *slug = parts[1];
            NSURL *profileWebURL = [NSURL URLWithString:[NSString stringWithFormat:@"https://soundcloud.com/%@", slug]];
            if (KyoSCDispatchInAppURL(profileWebURL)) return YES;
            NSURL *deepURL = [NSURL URLWithString:[NSString stringWithFormat:@"soundcloud://%@", slug]];
            if (KyoSCDispatchInAppURL(deepURL)) return YES;
        }
    }

    // 2. Try artistUrn numeric id (soundcloud:users:123456).
    if (artistUrnStr.length > 0) {
        NSRange usersRange = [artistUrnStr rangeOfString:@"users:"];
        if (usersRange.location != NSNotFound) {
            NSString *rest = [artistUrnStr substringFromIndex:NSMaxRange(usersRange)];
            NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
            NSRange end = [rest rangeOfCharacterFromSet:nonDigits];
            NSString *uid = (end.location == NSNotFound) ? rest : [rest substringToIndex:end.location];
            if (uid.length > 0) {
                for (NSString *fmt in @[@"soundcloud://users:%@", @"soundcloud://users/%@"]) {
                    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:fmt, uid]];
                    if (KyoSCDispatchInAppURL(u)) return YES;
                }
                NSURL *fallbackOpen = [NSURL URLWithString:[NSString stringWithFormat:@"soundcloud://users:%@", uid]];
                if (fallbackOpen) {
                    [[UIApplication sharedApplication] openURL:fallbackOpen options:@{} completionHandler:nil];
                    return YES;
                }
            }
        }
    }

    // 3. Fallback: search for artist inside SoundCloud.
    if (artistName.length > 0) {
        NSString *encoded = [artistName stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        NSURL *searchURL = [NSURL URLWithString:[NSString stringWithFormat:@"soundcloud://search?q=%@", encoded ?: @""]];
        if (searchURL) {
            if (KyoSCDispatchInAppURL(searchURL)) return YES;
            [[UIApplication sharedApplication] openURL:searchURL options:@{} completionHandler:nil];
            return YES;
        }
    }
    return NO;
}

@end
