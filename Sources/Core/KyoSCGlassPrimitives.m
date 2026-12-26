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

