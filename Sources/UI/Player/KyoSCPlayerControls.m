#import "KyoSCPlayerControls.h"
#import "KyoSCGlass.h"
#import <math.h>

const CGFloat kKyoSCPlayerHeaderButtonSize = 44.0;
static const CGFloat kHeaderButtonSize = 44.0;

@interface KyoSCGlassScrubber ()
@property (nonatomic, strong) UIView *trackView;
@property (nonatomic, strong) UIView *fillView;
@property (nonatomic, assign, readwrite) BOOL scrubbing;
@property (nonatomic, assign) CGFloat trackHeight;
@end

@implementation KyoSCGlassScrubber

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        _trackHeight = 7.0;

        _trackView = [[UIView alloc] init];
        _trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
        _trackView.layer.cornerCurve = kCACornerCurveContinuous;
        _trackView.clipsToBounds = YES;
        _trackView.userInteractionEnabled = NO;
        [self addSubview:_trackView];

        _fillView = [[UIView alloc] init];
        _fillView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.94];
        _fillView.userInteractionEnabled = NO;
        [_trackView addSubview:_fillView];
    }
    return self;
}

- (void)setValue:(CGFloat)value {
    _value = fmax(0.0, fmin(1.0, value));
    [self updateFillLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.trackView.frame = CGRectMake(0.0, (h - self.trackHeight) * 0.5, w, self.trackHeight);
    self.trackView.layer.cornerRadius = self.trackHeight * 0.5;
    [self updateFillLayout];
}

- (void)updateFillLayout {
    CGRect tb = self.trackView.bounds;
    self.fillView.frame = CGRectMake(0.0, 0.0, tb.size.width * self.value, tb.size.height);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    self.scrubbing = YES;
    [self updateValueForTouch:touch];
    KyoSCSpringAnimate(0.84, 0.24, ^{
        self.trackHeight = 12.0;
        self.trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.30];
        self.fillView.backgroundColor = [UIColor whiteColor];
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchDown];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateValueForTouch:touch];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (touch) [self updateValueForTouch:touch];
    self.scrubbing = NO;
    KyoSCSpringAnimate(0.90, 0.30, ^{
        self.trackHeight = 7.0;
        self.trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
        self.fillView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.94];
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    self.scrubbing = NO;
    KyoSCSpringAnimate(0.90, 0.30, ^{
        self.trackHeight = 7.0;
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchCancel];
}

- (void)updateValueForTouch:(UITouch *)touch {
    CGFloat w = MAX(1.0, self.bounds.size.width);
    self.value = [touch locationInView:self].x / w;
}

@end

// Circular Liquid Glass button (Apple Music-style player header):
// glass view lives at subview index 0 (never zPosition = -1) so UIKit does not refract
// the button glyph into its own backdrop on iOS 26/27.
@implementation KyoSCGlassCircleButton

- (instancetype)initWithSymbol:(NSString *)symbol pointSize:(CGFloat)pointSize {
    self = [super initWithFrame:CGRectMake(0.0, 0.0, kHeaderButtonSize, kHeaderButtonSize)];
    if (self) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _glassView = KyoSCMakeGlassView(kHeaderButtonSize * 0.5, YES, YES, nil);
        _glassView.userInteractionEnabled = NO;
        _glassView.accessibilityElementsHidden = YES;
        [self insertSubview:_glassView atIndex:0];

        _glyphView = [[UIImageView alloc] init];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightRegular];
        _glyphView.image = [UIImage systemImageNamed:symbol withConfiguration:cfg];
        _glyphView.tintColor = [UIColor whiteColor];
        _glyphView.contentMode = UIViewContentModeCenter;
        _glyphView.userInteractionEnabled = NO;
        [self addSubview:_glyphView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.subviews.firstObject != self.glassView) {
        [self insertSubview:self.glassView atIndex:0];
    }
    self.glassView.frame = self.bounds;
    KyoSCShapeGlass(self.glassView, self.bounds.size.height * 0.5, YES);
    self.glyphView.frame = self.bounds;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    KyoSCApplyPressScale(self, highlighted, 0.90);
}

@end

// Weak trampoline so CADisplayLink never retains KyoSCGlassPlayerViewController.
@implementation KyoSCMorphLinkProxy
- (instancetype)initWithTarget:(id)target selector:(SEL)selector {
    self = [super init];
    if (self) {
        _target = target;
        _selector = selector;
    }
    return self;
}
- (void)step:(CADisplayLink *)link {
    id strongTarget = self.target;
    if (!strongTarget) {
        [link invalidate];
        return;
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [strongTarget performSelector:self.selector withObject:link];
#pragma clang diagnostic pop
}
@end

