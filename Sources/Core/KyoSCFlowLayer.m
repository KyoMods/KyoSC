#import "KyoSCGlass.h"
#import <math.h>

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

