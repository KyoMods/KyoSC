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

NSNotificationName const KyoSCPlaybackStateDidChangeNotification = @"kyosc.playback.stateDidChange";

@interface KyoSCNativePlayerAPI : NSObject
- (BOOL)isPlaying;
@end

@interface KyoSCLikeCommandAPI : NSObject
- (nullable instancetype)initWithUrn:(id)urn shouldLike:(BOOL)shouldLike;
- (void)execute;
@end

@interface KyoSCMiniplayerPageAPI : NSObject
- (nullable NSArray<UIViewController *> *)viewControllers;
@end

@interface KyoSCMiniplayerItemAPI : NSObject
- (nullable UIButton *)likeButton;
- (void)didPressLikeButton:(nullable id)sender;
- (nullable id)track;
- (nullable id)item;
- (nullable id)playQueueItem;
- (nullable id)urn;
@end

@interface KyoSCItemLikeCompat : NSObject
- (BOOL)isLiked;
- (BOOL)liked;
- (BOOL)userFavorite;
@end

static NSInteger KyoSCNextRepeatMode(NSInteger current) {
    // Verified from PlaybackService.toggleRepeatMode (0x39d20):
    // 0 (off) -> 2 (all) -> 1 (one) -> 0 (off).
    if (current == 0) return 2;
    if (current == 2) return 1;
    return 0;
}

@implementation KyoSCPlaybackBridge {
    __weak id _nativePlayer;
    __weak id _miniplayerPageVC;
    __weak id _miniplayerItemVC;
    NSHashTable *_miniplayerItemVCs;
    NSMutableDictionary<NSString *, NSNumber *> *_likedByTrackKey;
    id _transitionItem;
    CFTimeInterval _transitionItemUntil;

    NSInteger _lastTransitionState;
    NSUInteger _lastTransitionReason;
    BOOL _hasTransitionState;

    NSTimeInterval _liveProgress;
    CFTimeInterval _liveProgressAt;
    BOOL _hasLiveProgress;

    BOOL _playIntent;
    CFTimeInterval _playIntentUntil;
    BOOL _shuffleIntent;
    CFTimeInterval _shuffleIntentUntil;
    NSInteger _repeatIntent;
    CFTimeInterval _repeatIntentUntil;
    BOOL _likeIntent;
    CFTimeInterval _likeIntentUntil;
    NSString *_likeIntentTrackKey;
    NSTimeInterval _seekIntent;
    CFTimeInterval _seekIntentUntil;
    NSString *_lastObservedTrackKey;
    BOOL _loggedLikeButtonMeta;
}

+ (instancetype)shared {
    static KyoSCPlaybackBridge *bridge = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        bridge = [[KyoSCPlaybackBridge alloc] init];
    });
    return bridge;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lastTransitionState = -1;
        _repeatIntent = -1;
        _miniplayerItemVCs = [NSHashTable weakObjectsHashTable];
        _likedByTrackKey = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)postStateChanged {
    if ([NSThread isMainThread]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCPlaybackStateDidChangeNotification object:self];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCPlaybackStateDidChangeNotification object:self];
        });
    }
}

- (void)registerNativePlayer:(nullable id)nativePlayer {
    if (!nativePlayer) return;
    _nativePlayer = nativePlayer;
}

- (void)noteTransitionState:(NSInteger)state reason:(NSUInteger)reason item:(nullable id)item {
    void (^apply)(void) = ^{
        self->_lastTransitionState = state;
        self->_lastTransitionReason = reason;
        self->_hasTransitionState = YES;
        BOOL itemSwitched = NO;
        if (item && [item respondsToSelector:@selector(title)]) {
            NSString *newKey = [self trackKeyForItem:item];
            if (newKey.length > 0 && ![newKey isEqualToString:self->_lastObservedTrackKey]) {
                self->_lastObservedTrackKey = [newKey copy];
                self->_transitionItem = item;
                self->_transitionItemUntil = CACurrentMediaTime() + 1.25;
                [self clearTransientIntentsForTrackChange];
                itemSwitched = YES;
            } else {
                self->_transitionItem = item;
                self->_transitionItemUntil = CACurrentMediaTime() + 0.5;
            }
        }
        // Keep brief intent window only while SoundCloud/NativeFader completes the command.
        if (state == 1 && self->_playIntent) {
            self->_playIntentUntil = 0.0;
        } else if ((state == 2 || state == 0 || state == 4) && !self->_playIntent) {
            self->_playIntentUntil = 0.0;
        }
        os_log(OS_LOG_DEFAULT, "KyoSC Transition: state=%{public}ld reason=%{public}lu native=%{public}d switched=%{public}d",
               (long)state, (unsigned long)reason, [self rawNativeIsPlaying], itemSwitched);
        [self postStateChanged];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)noteProgressDuration:(NSTimeInterval)duration {
    if (!isfinite(duration) || duration < 0.0) return;
    void (^apply)(void) = ^{
        self->_liveProgress = duration;
        self->_liveProgressAt = CACurrentMediaTime();
        self->_hasLiveProgress = YES;
        if (self->_seekIntentUntil > 0.0 && fabs(duration - self->_seekIntent) < 1.5) {
            self->_seekIntentUntil = 0.0;
        }
        NSString *tk = [self currentTrackKey];
        if (tk.length > 0 && ![tk isEqualToString:self->_lastObservedTrackKey]) {
            self->_lastObservedTrackKey = [tk copy];
            [self clearTransientIntentsForTrackChange];
            [self postStateChanged];
        }
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)noteExternalPlayCommand:(BOOL)playing {
    void (^apply)(void) = ^{
        CFTimeInterval now = CACurrentMediaTime();
        BOOL alreadySame = (now < self->_playIntentUntil && self->_playIntent == playing);
        self->_playIntent = playing;
        self->_playIntentUntil = now + 0.65;
        if (!alreadySame) {
            [self postStateChanged];
        }
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)noteRepeatModeChanged:(NSInteger)mode {
    void (^apply)(void) = ^{
        if (self->_repeatIntentUntil > 0.0 && mode == self->_repeatIntent) {
            self->_repeatIntentUntil = 0.0;
        } else if (self->_repeatIntentUntil <= CACurrentMediaTime()) {
            self->_repeatIntentUntil = 0.0;
        }
        os_log(OS_LOG_DEFAULT, "KyoSC RepeatMode: %{public}ld", (long)mode);
        [self postStateChanged];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)noteShuffledChanged:(BOOL)shuffled {
    void (^apply)(void) = ^{
        if (self->_shuffleIntentUntil > 0.0 && shuffled == self->_shuffleIntent) {
            self->_shuffleIntentUntil = 0.0;
        }
        os_log(OS_LOG_DEFAULT, "KyoSC Shuffled: %{public}d", shuffled);
        [self postStateChanged];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)clearTransientIntentsForTrackChange {
    _playIntentUntil = 0.0;
    _seekIntentUntil = 0.0;
    _likeIntentUntil = 0.0;
    _likeIntentTrackKey = nil;
    _hasLiveProgress = NO;
    _liveProgress = 0.0;
    _liveProgressAt = 0.0;
}

- (void)registerMiniplayerPageVC:(nullable id)pageVC {
    if (!pageVC) return;
    _miniplayerPageVC = pageVC;
}

- (nullable NSNumber *)readLikeStateFromButton:(nullable UIButton *)btn {
    if (!btn) return nil;
    if (btn.isSelected) return @YES;
    NSString *lbl = (btn.accessibilityLabel ?: @"").lowercaseString;
    NSString *val = (btn.accessibilityValue ?: @"").lowercaseString;
    if ([lbl containsString:@"unlike"] || [lbl containsString:@"remove like"] || [lbl containsString:@"liked"] ||
        [val isEqualToString:@"liked"] || [val isEqualToString:@"selected"] || [val isEqualToString:@"1"]) {
        return @YES;
    }
    if ([lbl containsString:@"like"]) {
        return @NO;
    }
    return @NO;
}

- (nullable NSString *)trackKeyForItem:(nullable id)item {
    if (!item) return @"";
    if ([item respondsToSelector:@selector(urn)]) {
        NSString *urnStr = KyoSCStringFromUrn([(KyoSCPlayQueueItemAPI *)item urn]);
        if (urnStr.length > 0) return urnStr;
    }
    if ([item respondsToSelector:@selector(permalinkURL)]) {
        NSURL *url = [(KyoSCPlayQueueItemAPI *)item permalinkURL];
        if ([url isKindOfClass:[NSURL class]] && url.absoluteString.length > 0) return url.absoluteString;
    }
    NSString *title = [item respondsToSelector:@selector(title)] ? [(KyoSCPlayQueueItemAPI *)item title] : @"";
    NSString *artist = [item respondsToSelector:@selector(artistName)] ? [(KyoSCPlayQueueItemAPI *)item artistName] : @"";
    if (![title isKindOfClass:[NSString class]]) title = @"";
    if (![artist isKindOfClass:[NSString class]]) artist = @"";
    if (title.length == 0 && artist.length == 0) return @"";
    return [NSString stringWithFormat:@"%@|%@", title, artist];
}

- (nullable id)itemForMiniplayerItemVC:(id)itemVC {
    if (!itemVC) return nil;
    if ([itemVC respondsToSelector:@selector(playQueueItem)]) {
        id q = [(KyoSCMiniplayerItemAPI *)itemVC playQueueItem];
        if (q) return q;
    }
    if ([itemVC respondsToSelector:@selector(item)]) {
        id q = [(KyoSCMiniplayerItemAPI *)itemVC item];
        if (q) return q;
    }
    if ([itemVC respondsToSelector:@selector(track)]) {
        id q = [(KyoSCMiniplayerItemAPI *)itemVC track];
        if (q) return q;
    }
    return nil;
}

- (nullable id)matchingMiniplayerItemVCForTrackKey:(NSString *)trackKey {
    if (trackKey.length > 0) {
        for (id vc in _miniplayerItemVCs.allObjects) {
            id item = [self itemForMiniplayerItemVC:vc];
            if (item && [[self trackKeyForItem:item] isEqualToString:trackKey]) {
                return vc;
            }
            if ([vc respondsToSelector:@selector(urn)]) {
                NSString *u = KyoSCStringFromUrn([(KyoSCMiniplayerItemAPI *)vc urn]);
                if (u.length > 0 && [u isEqualToString:trackKey]) return vc;
            }
        }
    }
    id pageVC = _miniplayerPageVC;
    if (pageVC && [pageVC respondsToSelector:@selector(viewControllers)]) {
        NSArray *vcs = [(KyoSCMiniplayerPageAPI *)pageVC viewControllers];
        if ([vcs isKindOfClass:[NSArray class]] && vcs.count > 0) {
            return vcs.firstObject;
        }
    }
    return _miniplayerItemVC;
}

- (void)registerMiniplayerItemVC:(nullable id)itemVC {
    if (!itemVC) return;
    _miniplayerItemVC = itemVC;
    [_miniplayerItemVCs addObject:itemVC];
    if ([itemVC respondsToSelector:@selector(likeButton)]) {
        UIButton *btn = [(KyoSCMiniplayerItemAPI *)itemVC likeButton];
        if ([btn isKindOfClass:[UIButton class]]) {
            if (!_loggedLikeButtonMeta) {
                _loggedLikeButtonMeta = YES;
                os_log(OS_LOG_DEFAULT, "KyoSC LikeBtn: selected=%d label=%{public}@ val=%{public}@ hasAction=%d hasLikeCmd=%d",
                       btn.isSelected, btn.accessibilityLabel ?: @"", btn.accessibilityValue ?: @"",
                       [itemVC respondsToSelector:@selector(didPressLikeButton:)],
                       NSClassFromString(@"LikeCommand") != nil);
            }
            NSNumber *state = [self readLikeStateFromButton:btn];
            id item = [self itemForMiniplayerItemVC:itemVC];
            NSString *tk = item ? [self trackKeyForItem:item] : [self currentTrackKey];
            if (state && tk.length > 0) {
                NSNumber *prev = _likedByTrackKey[tk];
                if (!prev || prev.boolValue != state.boolValue) {
                    _likedByTrackKey[tk] = state;
                    [self postStateChanged];
                }
            }
        }
    }
}

- (void)noteLikedState:(BOOL)liked forTrackKey:(nullable NSString *)trackKey {
    void (^apply)(void) = ^{
        NSString *tk = (trackKey.length > 0) ? trackKey : [self currentTrackKey];
        if (tk.length == 0) return;
        self->_likedByTrackKey[tk] = @(liked);
        if ([tk isEqualToString:self->_likeIntentTrackKey] && liked == self->_likeIntent) {
            self->_likeIntentUntil = 0.0;
        }
        [self postStateChanged];
    };
    if ([NSThread isMainThread]) apply();
    else dispatch_async(dispatch_get_main_queue(), apply);
}

- (void)noteMiniplayerLikeTapped:(nullable id)itemVC {
    if (!itemVC) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self registerMiniplayerItemVC:itemVC];
        [self postStateChanged];
    });
}

- (int)rawNativeIsPlaying {
    id np = _nativePlayer;
    if (np && [np respondsToSelector:@selector(isPlaying)]) {
        return [(KyoSCNativePlayerAPI *)np isPlaying] ? 1 : 0;
    }
    return -1;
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
    id svcItem = nil;
    if (service && [service respondsToSelector:@selector(currentPlayQueueItem)]) {
        svcItem = [service currentPlayQueueItem];
    }
    if (svcItem) {
        NSString *svcKey = [self trackKeyForItem:svcItem];
        if (_transitionItem && CACurrentMediaTime() < _transitionItemUntil) {
            NSString *txKey = [self trackKeyForItem:_transitionItem];
            if (txKey.length > 0 && [txKey isEqualToString:svcKey]) {
                _transitionItem = nil;
                _transitionItemUntil = 0.0;
            }
        }
        return svcItem;
    }
    if (_transitionItem && CACurrentMediaTime() < _transitionItemUntil) {
        return _transitionItem;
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

    // Reset stale intents automatically if track changed externally.
    NSString *tk = [self currentTrackKey];
    if (tk.length > 0 && ![tk isEqualToString:_lastObservedTrackKey]) {
        _lastObservedTrackKey = [tk copy];
        [self clearTransientIntentsForTrackChange];
    }

    // IMPORTANT: Never call -[PlaybackService playerLayer] here (races with MediaToolbox
    // figlayersync_setLayerArrays on 120Hz loop).
    // NativeQueuePlayer.isPlaying directly reads self._avPlayer.rate > 0.0 (verified at 0x80d1c).
    int native = [NSThread isMainThread] ? [self rawNativeIsPlaying] : -1;

    NSInteger scState = -1;
    if ([service respondsToSelector:@selector(currentPlayState)]) {
        scState = [service currentPlayState];
    }
    // currentPlayState reads NativeQueuePlayer.currentPlayStateTransition.state directly,
    // which updates before delegate.playerDidTransitionToState: runs.
    NSInteger state = (scState >= 0) ? scState : (_hasTransitionState ? _lastTransitionState : -1);

    double mpRate = -1.0;
    NSDictionary *info = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo;
    id rateObj = info[MPNowPlayingInfoPropertyPlaybackRate];
    if ([rateObj respondsToSelector:@selector(doubleValue)]) {
        mpRate = [rateObj doubleValue];
    }

    BOOL result = NO;
    if (native >= 0) {
        if (native == 1) {
            result = YES;
        } else if (state == 3 && _playIntentUntil > CACurrentMediaTime()) {
            result = _playIntent;
        } else if (state == 3 && mpRate > 0.01) {
            result = YES;
        } else {
            // avPlayer.rate == 0: trust SoundCloud only if actively playing/buffering AND rate isn't stale?
            // Actually if avPlayer.rate == 0 while state == 1 (e.g. AirPlay startup or buffering),
            // wait: during AirPlay/route switch avPlayer.rate can be 0 briefly while SoundCloud state == 1.
            result = (state == 1) && (mpRate < 0.0 || mpRate > 0.01);
        }
    } else if (state == 1) {
        result = YES;
    } else if (state == 2 || state == 0 || state == 4) {
        result = NO;
    } else if (mpRate >= 0.0) {
        result = (mpRate > 0.01);
    } else {
        result = (scState == 1);
    }

    static NSInteger sLastState = -99;
    static NSInteger sLastScState = -99;
    static int sLastNative = -9;
    static NSInteger sLastResult = -1;
    static NSInteger sLastMp = -99;
    NSInteger mpInt = (NSInteger)llround(mpRate * 100.0);
    if (state != sLastState || scState != sLastScState || native != sLastNative || (NSInteger)result != sLastResult || mpInt != sLastMp) {
        sLastState = state;
        sLastScState = scState;
        sLastNative = native;
        sLastResult = (NSInteger)result;
        sLastMp = mpInt;
        os_log(OS_LOG_DEFAULT, "KyoSC PlayState: result=%{public}d native=%{public}d state=%{public}ld scState=%{public}ld mpRate=%.2f",
               result, native, (long)state, (long)scState, mpRate);
    }
    return result;
}

- (BOOL)effectiveIsPlaying {
    BOOL actual = [self isPlaying];
    CFTimeInterval now = CACurrentMediaTime();
    if (now < _playIntentUntil) {
        if (actual == _playIntent) {
            _playIntentUntil = 0.0;
            return actual;
        }
        return _playIntent;
    }
    return actual;
}

- (NSTimeInterval)progressDuration {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(progressDuration)]) {
        double v = [service progressDuration];
        if (isfinite(v) && v >= 0.0) {
            return v;
        }
    }
    if (_hasLiveProgress && isfinite(_liveProgress) && _liveProgress >= 0.0) {
        return _liveProgress;
    }
    return 0.0;
}

- (NSTimeInterval)effectiveProgressDuration {
    NSTimeInterval prog = [self progressDuration];
    if (CACurrentMediaTime() < _seekIntentUntil) {
        if (fabs(prog - _seekIntent) < 1.5) {
            _seekIntentUntil = 0.0;
        } else {
            return _seekIntent;
        }
    }
    return prog;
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

- (BOOL)effectiveShuffled {
    BOOL actual = [self isShuffled];
    if (CACurrentMediaTime() < _shuffleIntentUntil) {
        if (actual == _shuffleIntent) {
            _shuffleIntentUntil = 0.0;
            return actual;
        }
        return _shuffleIntent;
    }
    return actual;
}

- (NSInteger)repeatMode {
    id service = [self playbackService];
    if (service && [service respondsToSelector:@selector(repeatMode)]) {
        return [service repeatMode];
    }
    return 0;
}

- (NSInteger)effectiveRepeatMode {
    NSInteger actual = [self repeatMode];
    if (CACurrentMediaTime() < _repeatIntentUntil) {
        if (actual == _repeatIntent) {
            _repeatIntentUntil = 0.0;
            return actual;
        }
        return _repeatIntent;
    }
    return actual;
}

- (NSString *)currentTrackKey {
    return [self trackKeyForItem:[self currentItem]] ?: @"";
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

- (BOOL)isCurrentTrackLiked {
    id item = [self currentItem];
    if (!item) return NO;
    NSString *tk = [self trackKeyForItem:item];

    if ([item respondsToSelector:@selector(isLiked)]) {
        return [(KyoSCItemLikeCompat *)item isLiked];
    }
    if ([item respondsToSelector:@selector(liked)]) {
        return [(KyoSCItemLikeCompat *)item liked];
    }
    if ([item respondsToSelector:@selector(userFavorite)]) {
        return [(KyoSCItemLikeCompat *)item userFavorite];
    }
    id itemVC = [self matchingMiniplayerItemVCForTrackKey:tk];
    if (itemVC && [itemVC respondsToSelector:@selector(likeButton)]) {
        UIButton *btn = [(KyoSCMiniplayerItemAPI *)itemVC likeButton];
        if ([btn isKindOfClass:[UIButton class]]) {
            NSNumber *state = [self readLikeStateFromButton:btn];
            if (state && tk.length > 0) {
                // Only overwrite cache from button if the button belongs to this exact track (or no track ref exists).
                id vcItem = [self itemForMiniplayerItemVC:itemVC];
                if (!vcItem || [[self trackKeyForItem:vcItem] isEqualToString:tk]) {
                    _likedByTrackKey[tk] = state;
                    return state.boolValue;
                }
            }
        }
    }
    if (tk.length > 0 && _likedByTrackKey[tk]) {
        return _likedByTrackKey[tk].boolValue;
    }
    return NO;
}

- (BOOL)effectiveIsLiked {
    NSString *tk = [self currentTrackKey];
    BOOL actual = [self isCurrentTrackLiked];
    if (CACurrentMediaTime() < _likeIntentUntil && tk.length > 0 && [tk isEqualToString:_likeIntentTrackKey]) {
        if (actual == _likeIntent) {
            _likeIntentUntil = 0.0;
            return actual;
        }
        return _likeIntent;
    }
    return actual;
}

- (void)toggleLike {
    id item = [self currentItem];
    if (!item) return;
    NSString *tk = [self trackKeyForItem:item];
    BOOL next = ![self effectiveIsLiked];
    _likeIntent = next;
    _likeIntentTrackKey = [tk copy];
    _likeIntentUntil = CACurrentMediaTime() + 2.5;
    if (tk.length > 0) {
        _likedByTrackKey[tk] = @(next);
    }
    [self postStateChanged];

    BOOL dispatched = NO;
    id urn = [item respondsToSelector:@selector(urn)] ? [(KyoSCPlayQueueItemAPI *)item urn] : nil;
    Class cmdCls = NSClassFromString(@"LikeCommand");
    if (urn && cmdCls && [cmdCls instancesRespondToSelector:@selector(initWithUrn:shouldLike:)] &&
        [cmdCls instancesRespondToSelector:@selector(execute)]) {
        id cmd = [[cmdCls alloc] initWithUrn:urn shouldLike:next];
        if (cmd) {
            [(KyoSCLikeCommandAPI *)cmd execute];
            dispatched = YES;
            os_log(OS_LOG_DEFAULT, "KyoSC Like toggle via LikeCommand: next=%d tk=%{public}@", next, tk ?: @"");
        }
    }
    if (!dispatched) {
        id itemVC = [self matchingMiniplayerItemVCForTrackKey:tk];
        if (itemVC && [itemVC respondsToSelector:@selector(didPressLikeButton:)]) {
            UIButton *btn = [itemVC respondsToSelector:@selector(likeButton)] ? [(KyoSCMiniplayerItemAPI *)itemVC likeButton] : nil;
            [(KyoSCMiniplayerItemAPI *)itemVC didPressLikeButton:btn];
            dispatched = YES;
            os_log(OS_LOG_DEFAULT, "KyoSC Like toggle via MiniplayerItemVC: next=%d tk=%{public}@", next, tk ?: @"");
        }
    }
    if (!dispatched) {
        os_log(OS_LOG_DEFAULT, "KyoSC Like toggle FAILED (no LikeCommand or MiniplayerItemVC) tk=%{public}@", tk ?: @"");
    }
}

- (void)setPlaying:(BOOL)playing {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    _playIntent = playing;
    _playIntentUntil = CACurrentMediaTime() + 0.65;
    [self postStateChanged];
    if (playing) {
        if ([service respondsToSelector:@selector(play)]) [service play];
    } else {
        if ([service respondsToSelector:@selector(pause)]) [service pause];
    }
}

- (void)togglePlayPause {
    [self setPlaying:![self effectiveIsPlaying]];
}

- (void)playNext {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (service && [service respondsToSelector:@selector(moveToNextItemWithInteraction:)]) {
        _transitionItem = nil;
        _transitionItemUntil = 0.0;
        [self clearTransientIntentsForTrackChange];
        [service moveToNextItemWithInteraction:0];
        [self postStateChanged];
    }
}

- (void)playPrevious {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    if ([self progressDuration] > 3.0 && [service respondsToSelector:@selector(seekToTime:)]) {
        [self seekToTime:0.0];
        return;
    }
    if ([service respondsToSelector:@selector(moveToPreviousItemWithInteraction:)]) {
        _transitionItem = nil;
        _transitionItemUntil = 0.0;
        [self clearTransientIntentsForTrackChange];
        [service moveToPreviousItemWithInteraction:0];
        [self postStateChanged];
    }
}

- (void)seekToTime:(NSTimeInterval)seconds {
    KyoSCPlaybackServiceAPI *service = (KyoSCPlaybackServiceAPI *)[self playbackService];
    if (!service) return;
    NSTimeInterval dur = [self playableDuration];
    double clamped = fmax(0.0, dur > 0.0 ? fmin(seconds, dur) : seconds);
    _seekIntent = clamped;
    _seekIntentUntil = CACurrentMediaTime() + 1.2;
    os_log(OS_LOG_DEFAULT, "KyoSC seekToTime: target=%.2f dur=%.2f hasSel=%{public}d",
           clamped, dur, [service respondsToSelector:@selector(seekToTime:)]);
    if ([service respondsToSelector:@selector(seekToTime:)]) {
        [service seekToTime:clamped];
    }
    [self postStateChanged];
}

- (void)toggleShuffle {
    id service = [self playbackService];
    if (!service) return;
    BOOL next = ![self effectiveShuffled];
    _shuffleIntent = next;
    _shuffleIntentUntil = CACurrentMediaTime() + 1.2;
    [self postStateChanged];
    if (!next) {
        if ([service respondsToSelector:@selector(unshuffle)]) [service unshuffle];
    } else {
        if ([service respondsToSelector:@selector(shuffleWithForce:)]) [service shuffleWithForce:YES];
    }
}

- (void)toggleRepeatMode {
    id service = [self playbackService];
    if (!service || ![service respondsToSelector:@selector(toggleRepeatMode)]) return;
    NSInteger next = KyoSCNextRepeatMode([self effectiveRepeatMode]);
    _repeatIntent = next;
    _repeatIntentUntil = CACurrentMediaTime() + 1.2;
    [self postStateChanged];
    [service toggleRepeatMode];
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
