%config(generator=internal);

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <math.h>
#import <string.h>
#import "KyoSCChromaTheme.h"

// Chroma AMOLED palette and edge glow effect (Apple Music-style).
// Turns SoundCloud's dark grey base canvas (#121212..#1A1A1A) into pure OLED black (#000000),
// applies soft fading top scroll edge effects on iOS 26/27, uses continuous curves on cards,
// and hides distracting "Get Artist Pro" upsell pills in navigation chrome.

@interface KyoSCEdgeEffectStyleCompat : NSObject
+ (id)softStyle;
@end

@interface KyoSCEdgeEffectCompat : NSObject
- (id)style;
- (void)setStyle:(id)style;
@end

@interface UIScrollView (KyoSCEdgeEffectCompat)
- (id)topEdgeEffect;
@end

static BOOL KyoSCIsBaseGrey(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    CGFloat alpha = CGColorGetAlpha(color);
    if (alpha < 0.90) return NO;
    if (n == 2) return c[0] > 0.01 && c[0] <= 0.105;
    if (n < 3) return NO;
    return c[0] > 0.01 && c[0] <= 0.105 && fabs(c[0] - c[1]) < 0.022 && fabs(c[1] - c[2]) < 0.022;
}

static CGColorRef KyoSCCopyBlack(CGColorRef color) {
    return CGColorCreateGenericGray(0.0, CGColorGetAlpha(color));
}

static BOOL KyoSCShouldPreserveLayerColor(CALayer *layer) {
    id delegate = layer.delegate;
    if (!delegate) return NO;
    const char *cname = class_getName(object_getClass(delegate));
    if (!cname) return NO;
    return (strncmp(cname, "KyoSC", 5) == 0) ||
           (strncmp(cname, "UIVisualEffect", 14) == 0) ||
           (strncmp(cname, "_UIVisualEffect", 15) == 0) ||
           (strncmp(cname, "_UIGlass", 8) == 0) ||
           (strncmp(cname, "UIGlass", 7) == 0);
}

static BOOL KyoSCIsArtistProText(NSString * _Nullable text) {
    if (!text.length) return NO;
    NSString *low = text.lowercaseString;
    return [low containsString:@"get artist pro"] ||
           [low containsString:@"try artist pro"] ||
           [low containsString:@"get go+"] ||
           [low containsString:@"try go+"] ||
           [low containsString:@"upgrade now"];
}

static void KyoSCSoftenTopEdge(UIScrollView *scrollView) {
    if (!scrollView || ![scrollView respondsToSelector:@selector(topEdgeEffect)]) return;
    static Class styleCls = Nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        styleCls = NSClassFromString(@"UIScrollEdgeEffectStyle");
    });
    if (!styleCls || ![styleCls respondsToSelector:@selector(softStyle)]) return;

    KyoSCEdgeEffectCompat *top = (KyoSCEdgeEffectCompat *)[scrollView topEdgeEffect];
    if (!top || ![top respondsToSelector:@selector(setStyle:)] || ![top respondsToSelector:@selector(style)]) return;
    static const void *kSetKey = &kSetKey;
    id current = [top style];
    if (current && current == objc_getAssociatedObject(scrollView, kSetKey)) return;
    id soft = [(Class)styleCls softStyle];
    if (soft) {
        [top setStyle:soft];
        objc_setAssociatedObject(scrollView, kSetKey, [top style], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%group ChromaAmoledHooks
%hook CALayer

- (void)setBackgroundColor:(CGColorRef)color {
    if (!KyoSCIsBaseGrey(color) || KyoSCShouldPreserveLayerColor(self)) {
        %orig;
        return;
    }
    CGColorRef black = KyoSCCopyBlack(color);
    %orig(black);
    CGColorRelease(black);
}

%end

%hook CAGradientLayer

- (void)setColors:(NSArray *)colors {
    if (!colors.count || KyoSCShouldPreserveLayerColor(self)) {
        %orig;
        return;
    }
    BOOL changed = NO;
    NSMutableArray *mapped = [[NSMutableArray alloc] initWithCapacity:colors.count];
    for (id entry in colors) {
        CGColorRef color = (__bridge CGColorRef)entry;
        if (!KyoSCIsBaseGrey(color)) {
            [mapped addObject:entry];
            continue;
        }
        changed = YES;
        CGColorRef black = KyoSCCopyBlack(color);
        [mapped addObject:(__bridge id)black];
        CGColorRelease(black);
    }
    %orig(changed ? mapped : colors);
}

%end
%end

%group ChromaEdgeEffectHooks
%hook UIScrollView

- (void)didMoveToWindow {
    %orig;
    if (self.window) KyoSCSoftenTopEdge(self);
}

- (void)layoutSubviews {
    %orig;
    if (self.window) KyoSCSoftenTopEdge(self);
}

%end
%end

%group ChromaCleanChromeHooks
// Hide glaring orange "Get Artist Pro" upsell pills in navigation bars & top headers.
%hook UIButton

- (void)layoutSubviews {
    %orig;
    if (!self.hidden && self.bounds.size.height > 18.0 && self.bounds.size.height < 48.0 &&
        self.bounds.size.width > 60.0 && self.bounds.size.width < 220.0) {
        NSString *t = [self titleForState:UIControlStateNormal];
        if (!t.length) t = self.titleLabel.text;
        if (!t.length) t = self.accessibilityLabel;
        if (KyoSCIsArtistProText(t)) {
            self.hidden = YES;
            self.alpha = 0.0;
            self.userInteractionEnabled = NO;
        }
    }
}

%end

// Continuous squircle corners on artwork cards & containers (matching Chroma SGRTokens.m).
%hook UICollectionViewCell

- (void)layoutSubviews {
    %orig;
    if (self.contentView.layer.cornerRadius >= 4.0) {
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    }
}

%end
%end

void KyoSCInitChromaTheme(void) {
    %init(ChromaAmoledHooks);
    %init(ChromaEdgeEffectHooks);
    %init(ChromaCleanChromeHooks);
    os_log(OS_LOG_DEFAULT, "KyoSC Chroma Theme initialized (AMOLED + SoftEdge + CleanChrome)");
}
