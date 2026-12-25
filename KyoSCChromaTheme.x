%config(generator=internal);

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <math.h>
#import <string.h>
#import "KyoSCChromaTheme.h"
#import "KyoSCGlass.h"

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
- (id)bottomEdgeEffect;
@end

@interface _TtC4SCUI28BottomSheetWrapperController : UIViewController
@end

@interface _TtCC7SwiftUI17HostingScrollView22PlatformGroupContainer : UIView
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

static BOOL KyoSCIsDarkSurfaceGrey(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    CGFloat alpha = CGColorGetAlpha(color);
    if (alpha < 0.45) return NO;
    if (n == 2) return c[0] >= 0.06 && c[0] <= 0.38;
    if (n < 3) return NO;
    CGFloat lum = (c[0] + c[1] + c[2]) / 3.0;
    return lum >= 0.06 && lum <= 0.38 && fabs(c[0] - c[1]) < 0.036 && fabs(c[1] - c[2]) < 0.036;
}

static BOOL KyoSCIsDarkOrBlack(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    CGFloat alpha = CGColorGetAlpha(color);
    if (alpha < 0.65) return NO;
    if (n == 2) return c[0] <= 0.32;
    if (n < 3) return NO;
    CGFloat lum = (c[0] + c[1] + c[2]) / 3.0;
    return lum <= 0.32 && fabs(c[0] - c[1]) < 0.032 && fabs(c[1] - c[2]) < 0.032;
}

static BOOL KyoSCIsBrightWhite(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (CGColorGetAlpha(color) < 0.85) return NO;
    if (n == 2) return c[0] > 0.88;
    if (n < 3) return NO;
    return c[0] > 0.88 && c[1] > 0.88 && c[2] > 0.88;
}

static BOOL KyoSCIsColoredFill(CGColorRef color) {
    if (!color || CFGetTypeID(color) != CGColorGetTypeID()) return NO;
    if (CGColorGetAlpha(color) < 0.15) return NO;
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n < 3) return NO;
    return fabs(c[0] - c[1]) >= 0.05 || fabs(c[1] - c[2]) >= 0.05 || fabs(c[0] - c[2]) >= 0.05;
}

static CGColorRef KyoSCGlassFillSubtle(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.09); });
    return c;
}

static CGColorRef KyoSCGlassFillPill(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.13); });
    return c;
}

static CGColorRef KyoSCGlassFillCircle(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.16); });
    return c;
}

static CGColorRef KyoSCGlassFillWhitePlay(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.78); });
    return c;
}

static CGColorRef KyoSCGlassRimSubtle(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.22); });
    return c;
}

static CGColorRef KyoSCGlassRimPill(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.30); });
    return c;
}

static CGColorRef KyoSCGlassRimCircle(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.36); });
    return c;
}

static CGColorRef KyoSCGlassRimBright(void) {
    static CGColorRef c = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ c = CGColorCreateGenericGray(1.0, 0.94); });
    return c;
}

static BOOL KyoSCIsInsideNavBarWrapper(CALayer *layer) {
    CALayer *cur = layer;
    for (int i = 0; i < 6 && cur; i++) {
        id del = cur.delegate;
        if (del) {
            const char *cname = class_getName(object_getClass(del));
            if (cname && (strstr(cname, "NavigationBarContentWrapper") != NULL ||
                          strstr(cname, "UINavigationBar") != NULL ||
                          strstr(cname, "BarBackgroundView") != NULL)) {
                return YES;
            }
        }
        cur = cur.superlayer;
    }
    return NO;
}

static CGColorRef KyoSCCopyBlack(CGColorRef color) {
    return CGColorCreateGenericGray(0.0, CGColorGetAlpha(color));
}

static BOOL KyoSCIsExcludedArtworkLayer(CALayer *layer) {
    CALayer *cur = layer;
    for (int i = 0; i < 16 && cur; i++) {
        id del = cur.delegate;
        if (del) {
            const char *cname = class_getName(object_getClass(del));
            if (cname) {
                if (strncmp(cname, "KyoSC", 5) == 0 ||
                    strncmp(cname, "_UITab", 6) == 0 ||
                    strncmp(cname, "UITab", 5) == 0 ||
                    strncmp(cname, "_UILiquid", 9) == 0 ||
                    strncmp(cname, "UIVisualEffect", 14) == 0 ||
                    strncmp(cname, "_UIVisualEffect", 15) == 0 ||
                    strncmp(cname, "_UIGlass", 8) == 0 ||
                    strncmp(cname, "UIGlass", 7) == 0 ||
                    strncmp(cname, "AV", 2) == 0 ||
                    strstr(cname, "TrackPlayer") != NULL ||
                    strstr(cname, "ArtworkView") != NULL ||
                    strstr(cname, "FullScreenPlayer") != NULL) {
                    return YES;
                }
            }
        }
        cur = cur.superlayer;
    }
    return NO;
}

static BOOL KyoSCIsInsideHostingScroll(CALayer *layer) {
    CALayer *cur = layer.superlayer;
    for (int i = 0; i < 10 && cur; i++) {
        id del = cur.delegate;
        if (del) {
            const char *cname = class_getName(object_getClass(del));
            if (cname && (strstr(cname, "HostingScrollView") != NULL ||
                          strstr(cname, "PlatformGroupContainer") != NULL ||
                          strstr(cname, "UICollectionView") != NULL)) {
                return YES;
            }
        }
        cur = cur.superlayer;
    }
    return NO;
}

static int gKyoSCArtLogCount = 0;

static void KyoSCRoundArtworkLayerIfNeeded(CALayer *layer, id contents) {
    if (!layer || !contents) return;
    CGSize sz = layer.bounds.size;
    if (sz.width < 56.0 || sz.width > 260.0 || sz.height < 56.0 || sz.height > 260.0) return;

    const char *clsName = class_getName(object_getClass(layer));
    BOOL isCGImage = (CFGetTypeID((__bridge CFTypeRef)contents) == CGImageGetTypeID());
    BOOL isSwiftUIImage = (clsName && strstr(clsName, "ImageLayer") != NULL);
    if (!isCGImage && !isSwiftUIImage) return;
    if (fabs(sz.width - sz.height) > 4.0) return;
    if (layer.cornerRadius >= 2.0) return; // keep existing circles / pre-rounded images
    if (isCGImage) {
        CGImageRef img = (__bridge CGImageRef)contents;
        if (CGImageGetWidth(img) < 80 || CGImageGetHeight(img) < 80) return;
    }
    if (KyoSCIsExcludedArtworkLayer(layer)) return;
    if (!isSwiftUIImage && !KyoSCIsInsideHostingScroll(layer)) return;

    CGFloat radius = (sz.width >= 165.0) ? 12.0 : ((sz.width >= 100.0) ? 10.0 : 6.0);
    layer.cornerRadius = radius;
    layer.cornerCurve = kCACornerCurveContinuous;
    layer.masksToBounds = YES;

    if (gKyoSCArtLogCount < 14 && sz.width >= 150.0) {
        gKyoSCArtLogCount++;
        CALayer *sup = layer.superlayer;
        os_log(OS_LOG_DEFAULT, "KyoSCArt ROUNDED[%d]: %{public}s sz=%.0fx%.0f -> r=%.1f sup=%.0fx%.0f supR=%.1f",
               gKyoSCArtLogCount, clsName ?: "?", sz.width, sz.height, radius,
               sup ? sup.bounds.size.width : 0.0, sup ? sup.bounds.size.height : 0.0, sup ? sup.cornerRadius : 0.0);
    }
}

static BOOL KyoSCShouldPreserveLayerColor(CALayer *layer) {
    if (layer.name && [layer.name hasPrefix:@"KyoSC"]) return YES;
    id delegate = layer.delegate;
    if (!delegate) return NO;
    const char *cname = class_getName(object_getClass(delegate));
    if (!cname) return NO;
    return (strncmp(cname, "KyoSC", 5) == 0) ||
           (strncmp(cname, "UIVisualEffect", 14) == 0) ||
           (strncmp(cname, "_UIVisualEffect", 15) == 0) ||
           (strncmp(cname, "_UIGlass", 8) == 0) ||
           (strncmp(cname, "UIGlass", 7) == 0) ||
           (strncmp(cname, "_UITab", 6) == 0) ||
           (strncmp(cname, "_UILiquid", 9) == 0) ||
           (strncmp(cname, "AV", 2) == 0);
}

static BOOL KyoSCIsOurGlassColor(CGColorRef color) {
    return color == KyoSCGlassFillSubtle() ||
           color == KyoSCGlassFillPill() ||
           color == KyoSCGlassFillCircle() ||
           color == KyoSCGlassFillWhitePlay();
}

static const void *kKyoSCReplacedByRealGlassKey = &kKyoSCReplacedByRealGlassKey;

static CGColorRef _Nullable KyoSCMapLayerGlassIfNeeded(CALayer *layer, CGColorRef color) {
    if (!layer || KyoSCShouldPreserveLayerColor(layer)) return NULL;
    if (objc_getAssociatedObject(layer, kKyoSCReplacedByRealGlassKey)) return NULL;
    if (color && KyoSCIsOurGlassColor(color)) return NULL;
    CGSize sz = layer.bounds.size;
    CGFloat w = sz.width;
    CGFloat h = sz.height;
    if (w < 28.0 || h < 24.0) return NULL;
    if (w >= 360.0 && h >= 480.0) return NULL; // never glaze full-screen OLED canvas
    if (color && KyoSCIsColoredFill(color)) return NULL;
    const char *lcls = class_getName(object_getClass(layer));
    if (lcls && (strstr(lcls, "ImageLayer") != NULL || strstr(lcls, "CGDrawingLayer") != NULL || strstr(lcls, "Backdrop") != NULL || strstr(lcls, "SDF") != NULL)) {
        return NULL;
    }
    if (KyoSCIsExcludedArtworkLayer(layer) || KyoSCIsInsideNavBarWrapper(layer)) return NULL;

    CGFloat r = layer.cornerRadius;

    // 0. Luminous frosted white circular Play button (e.g., 48..60pt hero Play circle on Playlists/Albums)
    if (w >= 44.0 && w <= 62.0 && fabs(w - h) <= 4.0 && r >= w * 0.42 && color && KyoSCIsBrightWhite(color)) {
        layer.cornerCurve = kCACornerCurveContinuous;
        layer.borderWidth = 0.75;
        layer.borderColor = KyoSCGlassRimBright();
        layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.45].CGColor;
        layer.shadowOpacity = 0.55;
        layer.shadowRadius = 10.0;
        layer.shadowOffset = CGSizeZero;
        return KyoSCGlassFillWhitePlay();
    }

    if (color && KyoSCIsBrightWhite(color)) return NULL;

    // 1. Small circular action buttons (e.g., 40x40 card play/like/more buttons)
    if (w >= 30.0 && w <= 56.0 && fabs(w - h) <= 4.0 && r >= w * 0.42 && color && KyoSCIsDarkOrBlack(color)) {
        layer.cornerCurve = kCACornerCurveContinuous;
        layer.borderWidth = 0.6;
        layer.borderColor = KyoSCGlassRimCircle();
        return KyoSCGlassFillCircle();
    }

    // 2. Pill chips, mood tags, rounded buttons, search capsules (h 28..54)
    if (h >= 28.0 && h <= 54.0 && w >= 42.0 && w <= 374.0 && r >= h * 0.35) {
        BOOL darkPill = (color && KyoSCIsDarkSurfaceGrey(color));
        BOOL emptyChip = (!layer.contents && (!color || CGColorGetAlpha(color) < 0.04) &&
                          layer.sublayers.count == 0 && w <= 220.0 && h <= 40.0);
        if (darkPill || emptyChip) {
            layer.cornerCurve = kCACornerCurveContinuous;
            layer.borderWidth = 0.55;
            layer.borderColor = KyoSCGlassRimPill();
            return KyoSCGlassFillPill();
        }
    }

    // 3. Elevated dark cards & feature card halves (#1C1C1E..#383838)
    if (w >= 140.0 && w <= 376.0 && h >= 64.0 && h <= 460.0) {
        if (r >= 6.0 && r <= 9.0 && w >= 280.0 && h >= 72.0 && h <= 160.0 && layer.masksToBounds) {
            layer.cornerRadius = 16.0;
            layer.cornerCurve = kCACornerCurveContinuous;
            r = 16.0;
        }
        if (r >= 8.0 && layer.masksToBounds && !layer.contents) {
            layer.cornerCurve = kCACornerCurveContinuous;
            if (!layer.borderWidth || layer.borderWidth < 0.4) {
                layer.borderWidth = 0.5;
                layer.borderColor = KyoSCGlassRimSubtle();
            }
        }
        if (color && KyoSCIsDarkSurfaceGrey(color)) {
            return KyoSCGlassFillSubtle();
        }
    }
    return NULL;
}

static BOOL KyoSCIsArtistProText(NSString * _Nullable text) {
    if (!text.length) return NO;
    NSString *low = text.lowercaseString;
    return [low containsString:@"get artist pro"] ||
           [low containsString:@"try artist pro"] ||
           [low containsString:@"listen ad-free"] ||
           [low containsString:@"go ad-free"] ||
           [low containsString:@"try go"] ||
           [low containsString:@"get go+"] ||
           [low containsString:@"try go+"] ||
           [low containsString:@"upgrade now"] ||
           [low containsString:@"7 days free"] ||
           [low containsString:@"days free"];
}

static void KyoSCHideUpsellPillContainer(UIView *view) {
    if (!view || !view.window) return;
    UIView *target = view;
    UIView *cur = view;
    for (int i = 0; i < 6 && cur; i++) {
        CGRect b = cur.bounds;
        if (b.size.height >= 16.0 && b.size.height <= 46.0 && b.size.width >= 50.0 && b.size.width <= 220.0) {
            target = cur;
        }
        cur = cur.superview;
    }
    if (!target.hidden || target.alpha > 0.01) {
        target.hidden = YES;
        target.alpha = 0.0;
        target.userInteractionEnabled = NO;
        target.accessibilityElementsHidden = YES;
        os_log(OS_LOG_DEFAULT, "KyoSC hid upsell pill: %{public}@ frame=%{public}@",
               NSStringFromClass(target.class), NSStringFromCGRect(target.frame));
    }
}

static void KyoSCSweepUpsellPillsInView(UIView *root, NSUInteger depth) {
    if (!root || depth > 12 || root.hidden || root.alpha < 0.01) return;
    if ([root isKindOfClass:[UILabel class]]) {
        UILabel *lbl = (UILabel *)root;
        if (KyoSCIsArtistProText(lbl.text)) {
            CGRect r = [lbl convertRect:lbl.bounds toView:lbl.window];
            if (r.origin.y < 150.0 && r.size.height < 48.0 && r.size.width < 220.0) {
                KyoSCHideUpsellPillContainer(lbl);
            }
        }
        return;
    }
    if (KyoSCIsArtistProText(root.accessibilityLabel)) {
        CGRect r = [root convertRect:root.bounds toView:root.window];
        if (r.origin.y < 150.0 && r.size.height < 48.0 && r.size.width < 220.0) {
            KyoSCHideUpsellPillContainer(root);
            return;
        }
    }
    for (UIView *sub in root.subviews) {
        KyoSCSweepUpsellPillsInView(sub, depth + 1);
    }
}

static void KyoSCSoftenOneEdge(UIScrollView *scrollView, KyoSCEdgeEffectCompat *edge, const void *key, id soft) {
    if (!edge || !soft || ![edge respondsToSelector:@selector(setStyle:)] || ![edge respondsToSelector:@selector(style)]) return;
    id current = [edge style];
    if (current && current == objc_getAssociatedObject(scrollView, key)) return;
    [edge setStyle:soft];
    objc_setAssociatedObject(scrollView, key, [edge style], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void KyoSCSoftenScrollEdges(UIScrollView *scrollView) {
    if (!scrollView) return;
    static Class styleCls = Nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        styleCls = NSClassFromString(@"UIScrollEdgeEffectStyle");
    });
    if (!styleCls || ![styleCls respondsToSelector:@selector(softStyle)]) return;
    id soft = [(Class)styleCls softStyle];
    if (!soft) return;

    if ([scrollView respondsToSelector:@selector(topEdgeEffect)]) {
        static const void *kTopKey = &kTopKey;
        KyoSCSoftenOneEdge(scrollView, (KyoSCEdgeEffectCompat *)[scrollView topEdgeEffect], kTopKey, soft);
    }
    if ([scrollView respondsToSelector:@selector(bottomEdgeEffect)]) {
        static const void *kBottomKey = &kBottomKey;
        KyoSCSoftenOneEdge(scrollView, (KyoSCEdgeEffectCompat *)[scrollView bottomEdgeEffect], kBottomKey, soft);
    }
}

%group ChromaAmoledHooks
%hook CALayer

- (void)setBackgroundColor:(CGColorRef)color {
    if (KyoSCShouldPreserveLayerColor(self)) {
        %orig;
        return;
    }
    CGColorRef glassFill = KyoSCMapLayerGlassIfNeeded(self, color);
    if (glassFill) {
        %orig(glassFill);
        return;
    }
    if (!KyoSCIsBaseGrey(color)) {
        %orig;
        return;
    }
    CGColorRef black = KyoSCCopyBlack(color);
    %orig(black);
    CGColorRelease(black);
}

- (void)setCornerRadius:(CGFloat)radius {
    %orig;
    if (radius >= 4.0 && !KyoSCShouldPreserveLayerColor(self)) {
        self.cornerCurve = kCACornerCurveContinuous;
        if (self.bounds.size.width >= 42.0 && self.bounds.size.height >= 28.0) {
            CGColorRef glassFill = KyoSCMapLayerGlassIfNeeded(self, self.backgroundColor);
            if (glassFill && self.backgroundColor != glassFill) {
                self.backgroundColor = glassFill;
            }
        }
    }
}

- (void)setContents:(id)contents {
    %orig;
    if (contents) {
        KyoSCRoundArtworkLayerIfNeeded(self, contents);
    }
}

- (void)setBounds:(CGRect)bounds {
    %orig;
    if (self.contents && bounds.size.width >= 56.0 && bounds.size.width <= 240.0) {
        KyoSCRoundArtworkLayerIfNeeded(self, self.contents);
    }
    if (bounds.size.width >= 30.0 && bounds.size.height >= 28.0 && bounds.size.width <= 376.0 && bounds.size.height <= 460.0) {
        CGColorRef glassFill = KyoSCMapLayerGlassIfNeeded(self, self.backgroundColor);
        if (glassFill && self.backgroundColor != glassFill) {
            self.backgroundColor = glassFill;
        }
    }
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
    if (self.window) KyoSCSoftenScrollEdges(self);
}

- (void)layoutSubviews {
    %orig;
    if (self.window) KyoSCSoftenScrollEdges(self);
}

%end
%end

%group ChromaCleanChromeHooks
// Hide glaring orange/purple "Listen Ad-Free" / "Get Artist Pro" upsell pills in navigation bars & top headers.
%hook UIButton

- (void)layoutSubviews {
    %orig;
    if (!self.hidden && self.bounds.size.height > 18.0 && self.bounds.size.height < 48.0 &&
        self.bounds.size.width > 60.0 && self.bounds.size.width < 220.0) {
        NSString *t = [self titleForState:UIControlStateNormal];
        if (!t.length) t = self.titleLabel.text;
        if (!t.length) t = self.accessibilityLabel;
        if (KyoSCIsArtistProText(t)) {
            KyoSCHideUpsellPillContainer(self);
        }
    }
}

%end

// Also catch SwiftUI-backed top navbar pills inside UINavigationBar and apply transparent appearance.
%hook UINavigationBar

- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithTransparentBackground];
    appearance.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
    appearance.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};
    self.standardAppearance = appearance;
    self.scrollEdgeAppearance = appearance;
    self.compactAppearance = appearance;
    self.tintColor = [UIColor whiteColor];
}

- (void)layoutSubviews {
    %orig;
    if (self.window) {
        KyoSCSweepUpsellPillsInView(self, 0);
    }
}

%end

// Catch top-header pills rendered directly in UILabel or SwiftUI hosting containers.
%hook UILabel

- (void)didMoveToWindow {
    %orig;
    if (!self.window || !self.text.length || self.text.length > 48) return;
    if (!KyoSCIsArtistProText(self.text)) return;
    CGRect r = [self convertRect:self.bounds toView:self.window];
    if (r.origin.y < 150.0 && r.size.height < 48.0 && r.size.width < 220.0) {
        KyoSCHideUpsellPillContainer(self);
    }
}

- (void)setText:(NSString *)text {
    %orig;
    if (!self.window || !text.length || text.length > 48) return;
    if (!KyoSCIsArtistProText(text)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.window) return;
        CGRect r = [self convertRect:self.bounds toView:self.window];
        if (r.origin.y < 150.0 && r.size.height < 48.0 && r.size.width < 220.0) {
            KyoSCHideUpsellPillContainer(self);
        }
    });
}

- (void)setAttributedText:(NSAttributedString *)attributedText {
    %orig;
    NSString *text = attributedText.string;
    if (!self.window || !text.length || text.length > 48) return;
    if (!KyoSCIsArtistProText(text)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.window) return;
        CGRect r = [self convertRect:self.bounds toView:self.window];
        if (r.origin.y < 150.0 && r.size.height < 48.0 && r.size.width < 220.0) {
            KyoSCHideUpsellPillContainer(self);
        }
    });
}

%end

// Continuous squircle corners & frosted glass on rounded buttons, search fields, cells, and bottom sheets.
%hook UICollectionViewCell

- (void)layoutSubviews {
    %orig;
    if (self.contentView.layer.cornerRadius >= 4.0) {
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    }
}

%end

%hook UITableViewCell

- (void)layoutSubviews {
    %orig;
    if (self.backgroundColor && KyoSCIsDarkSurfaceGrey(self.backgroundColor.CGColor)) {
        self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    }
    if (self.contentView.backgroundColor && KyoSCIsDarkSurfaceGrey(self.contentView.backgroundColor.CGColor)) {
        self.contentView.backgroundColor = [UIColor clearColor];
    }
}

%end

%hook UISearchTextField

- (void)layoutSubviews {
    %orig;
    CGFloat h = self.bounds.size.height;
    if (h >= 28.0 && h <= 56.0) {
        self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
        self.layer.cornerRadius = h * 0.5;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 0.6;
        self.layer.borderColor = KyoSCGlassRimPill();
        self.layer.masksToBounds = YES;
    }
}

%end
%end

static const void *kKyoSCSheetGlassKey = &kKyoSCSheetGlassKey;

%group ChromaBottomSheetGlassHooks
%hook _TtC4SCUI28BottomSheetWrapperController

- (void)viewDidLayoutSubviews {
    %orig;
    UIView *v = self.viewIfLoaded;
    if (!v || !v.window) return;
    UIVisualEffectView *glass = objc_getAssociatedObject(v, kKyoSCSheetGlassKey);
    if (!glass) {
        glass = KyoSCMakeGlassView(32.0, NO, NO, [UIColor colorWithRed:0.06 green:0.06 blue:0.08 alpha:0.32]);
        glass.userInteractionEnabled = NO;
        objc_setAssociatedObject(v, kKyoSCSheetGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (glass.superview != v) {
        [v insertSubview:glass atIndex:0];
    }
    if (!CGRectEqualToRect(glass.frame, v.bounds)) {
        glass.frame = v.bounds;
        KyoSCShapeGlass(glass, 32.0, NO);
    }
    if (v.backgroundColor && KyoSCIsDarkOrBlack(v.backgroundColor.CGColor)) {
        v.backgroundColor = [UIColor clearColor];
    }
}

%end
%end

static const void *kKyoSCTabTitleKey = &kKyoSCTabTitleKey;
static const void *kKyoSCTabGlassPillKey = &kKyoSCTabGlassPillKey;

@interface _TtC4SCUI17BarBackgroundView : UIView
@end

static void KyoSCSuppressBarBackground(UIView *view) {
    if (!view) return;
    if (!view.hidden || view.alpha > 0.01) {
        view.hidden = YES;
        view.alpha = 0.0;
        view.userInteractionEnabled = NO;
    }
}

static UIView *KyoSCFindNavBarHostInView(UIView *root, NSUInteger depth) {
    if (!root || depth > 8) return nil;
    const char *cname = class_getName(object_getClass(root));
    if (cname && strstr(cname, "NavigationBarContentWrapper") != NULL &&
        root.bounds.size.width > 250.0 && root.bounds.size.height > 40.0 && root.bounds.size.height < 160.0) {
        return root;
    }
    for (UIView *sub in root.subviews) {
        UIView *found = KyoSCFindNavBarHostInView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static BOOL KyoSCShouldStyleHeaderForVCClass(UIViewController *vc, const char *cname, NSString * _Nullable *outTitle) {
    if (!cname) return NO;
    BOOL isRootTab = (!vc.navigationController || vc.navigationController.viewControllers.count <= 1);
    BOOL isDetail = (strstr(cname, "Playlist") != NULL ||
                     strstr(cname, "Detail") != NULL ||
                     strstr(cname, "Profile") != NULL ||
                     strstr(cname, "Track") != NULL ||
                     strstr(cname, "Album") != NULL ||
                     strstr(cname, "Station") != NULL);

    if (outTitle) *outTitle = nil;
    if (strstr(cname, "SDUIHomeHostingController") != NULL) {
        if (isRootTab && !isDetail && outTitle) *outTitle = @"Home";
        return YES;
    }
    if (strstr(cname, "FeedView") != NULL) {
        if (isRootTab && !isDetail && outTitle) *outTitle = @"Feed";
        return YES;
    }
    if (strstr(cname, "LibraryHostingController") != NULL) {
        if (isRootTab && !isDetail && outTitle) *outTitle = @"Library";
        return YES;
    }
    if (strstr(cname, "SearchView") != NULL) {
        if (isRootTab && !isDetail && outTitle) *outTitle = @"Search";
        return YES;
    }
    if (isDetail) {
        return YES;
    }
    return NO;
}

static const void *kKyoSCActionGlassTagKey = &kKyoSCActionGlassTagKey;
static const void *kKyoSCPlayGlassKey = &kKyoSCPlayGlassKey;
static const void *kKyoSCSearchGlassKey = &kKyoSCSearchGlassKey;
static const void *kKyoSCIsDetailContainerKey = &kKyoSCIsDetailContainerKey;

@interface KyoSCCAFilterCompat : NSObject
+ (nullable id)filterWithType:(NSString *)type;
@end

@interface KyoSCBackdropLayerCompat : CALayer
- (void)setScale:(double)scale;
- (void)setGroupName:(NSString *)name;
@end

static CALayer *KyoSCMakeFrostedGlassLayer(CGFloat blurRadius, CGFloat saturation, CGFloat tintAlpha, CGFloat rimAlpha, BOOL addGlowShadow) {
    // Non-clipping outer container holds optional ambient glow shadow; inner clipping layer holds real CABackdropLayer blur + sheen + rim.
    // zPosition = 0.25 keeps glass strictly above SwiftUI background artwork/gradients (z=0) and below icons/glyphs (z=2).
    CALayer *root = [CALayer layer];
    root.name = @"KyoSCGlass";
    root.zPosition = 0.25;
    root.masksToBounds = NO;
    if (addGlowShadow) {
        root.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.42].CGColor;
        root.shadowOpacity = 0.45;
        root.shadowRadius = 10.0;
        root.shadowOffset = CGSizeZero;
    }

    CALayer *clip = [CALayer layer];
    clip.name = @"KyoSCGlassClip";
    clip.masksToBounds = YES;
    clip.cornerCurve = kCACornerCurveContinuous;
    [root addSublayer:clip];

    Class backdropCls = NSClassFromString(@"CABackdropLayer");
    Class filterCls = NSClassFromString(@"CAFilter");
    CALayer *backdrop = nil;
    if (backdropCls && filterCls && [filterCls respondsToSelector:@selector(filterWithType:)]) {
        backdrop = [backdropCls layer];
        backdrop.name = @"KyoSCGlassBackdrop";
        if ([backdrop respondsToSelector:@selector(setScale:)]) {
            [(KyoSCBackdropLayerCompat *)backdrop setScale:0.5];
        }
        NSMutableArray *filters = [NSMutableArray array];
        id blur = [(Class)filterCls filterWithType:@"gaussianBlur"];
        if (blur) {
            [blur setValue:@(blurRadius) forKey:@"inputRadius"];
            [blur setValue:@YES forKey:@"inputNormalizeEdges"];
            [filters addObject:blur];
        }
        id sat = [(Class)filterCls filterWithType:@"colorSaturate"];
        if (sat) {
            [sat setValue:@(saturation) forKey:@"inputAmount"];
            [filters addObject:sat];
        }
        if (filters.count) {
            backdrop.filters = filters;
        }
        [clip addSublayer:backdrop];
    }

    // Subtle frosted translucent sheen (vertical top catchlight -> clear middle -> soft bottom bounce).
    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.name = @"KyoSCGlassSheen";
    sheen.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:MIN(0.55, tintAlpha + 0.14)].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:tintAlpha].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:MAX(0.02, tintAlpha - 0.03)].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:tintAlpha + 0.06].CGColor,
    ];
    sheen.locations = @[@0.0, @0.30, @0.72, @1.0];
    sheen.startPoint = CGPointMake(0.2, 0.0);
    sheen.endPoint = CGPointMake(0.8, 1.0);
    [clip addSublayer:sheen];

    // Crisp specular edge highlight matching Apple Music Liquid Glass.
    CAShapeLayer *rim = [CAShapeLayer layer];
    rim.name = @"KyoSCGlassRim";
    rim.fillColor = NULL;
    rim.strokeColor = [UIColor colorWithWhite:1.0 alpha:rimAlpha].CGColor;
    rim.lineWidth = 0.85;
    [clip addSublayer:rim];

    return root;
}

static void KyoSCLayoutFrostedGlassLayer(CALayer *root, CGRect frame, CGFloat radius) {
    if (!root) return;
    if (CGRectEqualToRect(root.frame, frame) && fabs(root.cornerRadius - radius) < 0.1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    root.frame = frame;
    root.cornerRadius = radius;
    root.cornerCurve = kCACornerCurveContinuous;
    CGRect bounds = root.bounds;
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(bounds, 0.45, 0.45) cornerRadius:MAX(0.0, radius - 0.45)];
    root.shadowPath = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:radius].CGPath;
    for (CALayer *sub in root.sublayers) {
        if ([sub.name isEqualToString:@"KyoSCGlassClip"]) {
            sub.frame = bounds;
            sub.cornerRadius = radius;
            sub.cornerCurve = kCACornerCurveContinuous;
            for (CALayer *inner in sub.sublayers) {
                inner.frame = bounds;
                if ([inner isKindOfClass:[CAShapeLayer class]]) {
                    ((CAShapeLayer *)inner).path = path.CGPath;
                }
            }
        }
    }
    [CATransaction commit];
}

static UIView * _Nullable KyoSCFindPlatformGroupContainer(UIView *root, NSUInteger depth) {
    if (!root || depth > 10) return nil;
    const char *cname = class_getName(object_getClass(root));
    if (cname && strstr(cname, "PlatformGroupContainer") != NULL && root.bounds.size.width >= 300.0 && root.bounds.size.height >= 400.0) {
        return root;
    }
    for (UIView *sub in root.subviews) {
        UIView *found = KyoSCFindPlatformGroupContainer(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static BOOL KyoSCIsInjectedGlassLayer(CALayer *layer, UIView *pg) {
    (void)pg;
    return layer.name && [layer.name hasPrefix:@"KyoSCGlass"];
}

static void KyoSCPlaceRawGlassBelowLayer(CALayer *parent, CALayer *glass, CALayer *anchor) {
    if (!parent || !glass || !anchor || anchor.superlayer != parent) return;
    if (glass.superlayer != parent) {
        [parent insertSublayer:glass below:anchor];
        return;
    }
    NSArray<CALayer *> *subs = parent.sublayers;
    NSUInteger gIdx = [subs indexOfObjectIdenticalTo:glass];
    NSUInteger aIdx = [subs indexOfObjectIdenticalTo:anchor];
    if (gIdx == NSNotFound || aIdx == NSNotFound || gIdx >= aIdx) {
        [parent insertSublayer:glass below:anchor];
    }
}

static void KyoSCApplyHeroActionRowGlassToContainer(UIView *pg) {
    if (!pg || !pg.window) return;

    // 1. Pure CALayer + CABackdropLayer frosted glass behind the top Search pill inside Playlist / Album / Mix pages.
    //    Explicit zPosition separation (glass=0.25, icons/text=2.0) guarantees SwiftUI re-layout can NEVER cover icons or flicker.
    CALayer *searchPill = nil;
    for (CALayer *sub in pg.layer.sublayers) {
        if (sub.hidden || sub.opacity < 0.05 || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        const char *lcls = class_getName(object_getClass(sub));
        if (!lcls || strstr(lcls, "ImageLayer") != NULL || strstr(lcls, "DrawingLayer") != NULL || strstr(lcls, "GradientLayer") != NULL) continue;
        CGRect f = sub.frame;
        if (f.origin.y >= -4.0 && f.origin.y <= 90.0 &&
            f.size.width >= 240.0 && f.size.width <= 380.0 &&
            f.size.height >= 32.0 && f.size.height <= 46.0 &&
            sub.cornerRadius >= f.size.height * 0.40) {
            searchPill = sub;
            break;
        }
    }
    CALayer *searchGlass = objc_getAssociatedObject(pg, kKyoSCSearchGlassKey);
    if (searchPill) {
        objc_setAssociatedObject(searchPill, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        searchPill.backgroundColor = NULL;
        searchPill.borderWidth = 0.0;
        if (!searchGlass) {
            searchGlass = KyoSCMakeFrostedGlassLayer(14.0, 1.5, 0.09, 0.30, NO);
            objc_setAssociatedObject(pg, kKyoSCSearchGlassKey, searchGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        searchGlass.hidden = NO;
        searchGlass.opacity = searchPill.opacity;
        searchGlass.zPosition = 0.25;
        KyoSCLayoutFrostedGlassLayer(searchGlass, searchPill.frame, searchPill.frame.size.height * 0.5);
        if (searchGlass.superlayer != pg.layer) {
            KyoSCPlaceRawGlassBelowLayer(pg.layer, searchGlass, searchPill);
        }
        // Keep magnifying glass, placeholder text, text field, and Cancel button strictly above the glass.
        CGFloat sMidY = CGRectGetMidY(searchPill.frame);
        for (CALayer *sub in pg.layer.sublayers) {
            if (sub == searchGlass || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
            if (fabs(CGRectGetMidY(sub.frame) - sMidY) <= 20.0 && sub.frame.size.height <= 44.0) {
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
            }
        }
    } else if (searchGlass) {
        searchGlass.hidden = YES;
    }

    // 2. Round the centered hero playlist/mix artwork square (150..220pt) recursively with continuous Apple Music squircle corners.
    CGFloat pgW = pg.bounds.size.width;
    void (^__block roundTree)(CALayer *, NSUInteger) = nil;
    __weak __block void (^weakRoundTree)(CALayer *, NSUInteger) = nil;
    roundTree = ^(CALayer *node, NSUInteger depth) {
        if (!node || depth > 4) return;
        node.cornerRadius = 12.0;
        node.cornerCurve = kCACornerCurveContinuous;
        node.masksToBounds = YES;
        for (CALayer *child in node.sublayers) {
            if (child.bounds.size.width >= 140.0 && child.bounds.size.height >= 140.0) {
                weakRoundTree(child, depth + 1);
            }
        }
    };
    weakRoundTree = roundTree;
    for (CALayer *sub in pg.layer.sublayers) {
        if (KyoSCIsInjectedGlassLayer(sub, pg) || sub.hidden) continue;
        CGRect f = sub.frame;
        if (f.origin.y >= 40.0 && f.origin.y <= 150.0 &&
            f.size.width >= 150.0 && f.size.width <= 220.0 &&
            fabs(f.size.width - f.size.height) <= 4.0 &&
            fabs(CGRectGetMidX(f) - pgW * 0.5) < 16.0) {
            roundTree(sub, 0);
            break;
        }
    }

    // 3. Locate the circular Play button (RenderBox RBDrawingLayer on iOS 27 SwiftUI, or white CALayer fallback).
    CALayer *playCircle = nil;
    for (CALayer *sub in pg.layer.sublayers) {
        if (sub.hidden || sub.opacity < 0.05 || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        CGRect f = sub.frame;
        if (f.origin.y < 180.0 || f.origin.y > 620.0) continue;
        if (f.origin.x < pgW * 0.65) continue;
        if (f.size.width < 44.0 || f.size.width > 64.0 || fabs(f.size.width - f.size.height) > 4.0) continue;
        const char *lcls = class_getName(object_getClass(sub));
        BOOL isRBPlay = (lcls && strstr(lcls, "RBDrawingLayer") != NULL);
        BOOL isCALayerPlay = (sub.cornerRadius >= f.size.width * 0.42 && sub.backgroundColor &&
                              (KyoSCIsBrightWhite(sub.backgroundColor) || sub.backgroundColor == KyoSCGlassFillWhitePlay()));
        if (isRBPlay || isCALayerPlay) {
            playCircle = sub;
            break;
        }
    }
    if (!playCircle) return;

    CGFloat rowMidY = CGRectGetMidY(playCircle.frame);
    CGRect playFrame = playCircle.frame;

    // 4. Collect action icons/counters strictly on the Play button's row and force them to zPosition = 2.0
    //    so they stay razor-sharp above our frosted glass (zPosition = 0.25) with zero flicker.
    NSMutableArray<NSValue *> *leftRects = [NSMutableArray array];
    CGRect shuffleRect = CGRectNull;
    CALayer *firstActionLayer = playCircle;
    NSArray<CALayer *> *allSubs = pg.layer.sublayers;
    NSUInteger firstIdx = [allSubs indexOfObjectIdenticalTo:playCircle];

    for (NSUInteger idx = 0; idx < allSubs.count; idx++) {
        CALayer *sub = allSubs[idx];
        if (sub == playCircle || sub.hidden || sub.opacity < 0.05 || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        const char *lcls = class_getName(object_getClass(sub));
        if (!lcls || (strstr(lcls, "ImageLayer") == NULL && strstr(lcls, "CGDrawingLayer") == NULL)) continue;
        CGRect f = sub.frame;
        if (fabs(CGRectGetMidY(f) - rowMidY) > 20.0) continue;
        if (f.size.width < 10.0 || f.size.width > 130.0 || f.size.height < 8.0 || f.size.height > 44.0) continue;
        if (CGRectIntersectsRect(f, playFrame)) continue;

        if (sub.zPosition < 2.0) sub.zPosition = 2.0;
        if (idx < firstIdx) {
            firstIdx = idx;
            firstActionLayer = sub;
        }
        if (CGRectGetMidX(f) > pgW * 0.58 && CGRectGetMaxX(f) < CGRectGetMinX(playFrame) + 2.0) {
            shuffleRect = CGRectIsNull(shuffleRect) ? f : CGRectUnion(shuffleRect, f);
        } else if (CGRectGetMidX(f) < pgW * 0.58) {
            [leftRects addObject:[NSValue valueWithCGRect:f]];
        }
    }

    // Group adjacent left controls (e.g. ♡ + ..., or ♡ 185K + ...) into one cohesive frosted Liquid Glass capsule.
    [leftRects sortUsingComparator:^NSComparisonResult(NSValue *a, NSValue *b) {
        CGFloat ax = a.CGRectValue.origin.x, bx = b.CGRectValue.origin.x;
        return ax < bx ? NSOrderedAscending : (ax > bx ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableArray<NSValue *> *targets = [NSMutableArray array];
    for (NSValue *v in leftRects) {
        CGRect r = v.CGRectValue;
        if (targets.count) {
            CGRect prev = targets.lastObject.CGRectValue;
            if (r.origin.x - CGRectGetMaxX(prev) <= 24.0) {
                targets[targets.count - 1] = [NSValue valueWithCGRect:CGRectUnion(prev, r)];
                continue;
            }
        }
        [targets addObject:v];
    }
    if (!CGRectIsNull(shuffleRect)) {
        [targets addObject:[NSValue valueWithCGRect:shuffleRect]];
    }

    NSMutableArray<CALayer *> *pool = objc_getAssociatedObject(pg, kKyoSCActionGlassTagKey);
    if (!pool) {
        pool = [NSMutableArray array];
        objc_setAssociatedObject(pg, kKyoSCActionGlassTagKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (pool.count < targets.count) {
        CALayer *g = KyoSCMakeFrostedGlassLayer(16.0, 1.55, 0.11, 0.34, NO);
        [pool addObject:g];
    }
    for (NSUInteger i = 0; i < pool.count; i++) {
        CALayer *g = pool[i];
        if (i >= targets.count) {
            g.hidden = YES;
            continue;
        }
        CGRect r = targets[i].CGRectValue;
        CGFloat h = 40.0;
        CGRect frame;
        if (r.size.width <= 30.0) {
            frame = CGRectMake(round(CGRectGetMidX(r) - h * 0.5), round(rowMidY - h * 0.5), h, h);
        } else {
            CGFloat padX = 13.0;
            frame = CGRectMake(floor(r.origin.x - padX), round(rowMidY - h * 0.5), ceil(r.size.width + padX * 2.0), h);
        }
        g.hidden = NO;
        g.zPosition = 0.25;
        KyoSCLayoutFrostedGlassLayer(g, frame, h * 0.5);
        if (g.superlayer != pg.layer) {
            KyoSCPlaceRawGlassBelowLayer(pg.layer, g, firstActionLayer);
        }
    }

    // 5. Frosted luminous glass halo behind the circular Play button + crisp Play/Pause icon strictly on top (z=2.0).
    CALayer *playGlass = objc_getAssociatedObject(pg, kKyoSCPlayGlassKey);
    if (!playGlass) {
        playGlass = KyoSCMakeFrostedGlassLayer(18.0, 1.6, 0.30, 0.75, YES);
        objc_setAssociatedObject(pg, kKyoSCPlayGlassKey, playGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    playGlass.hidden = NO;
    playGlass.zPosition = 0.25;
    CGRect pgFrame = CGRectInset(playFrame, -1.5, -1.5);
    KyoSCLayoutFrostedGlassLayer(playGlass, pgFrame, pgFrame.size.height * 0.5);
    if (playGlass.superlayer != pg.layer) {
        KyoSCPlaceRawGlassBelowLayer(pg.layer, playGlass, playCircle);
    }
    if (playCircle.zPosition < 2.0) {
        playCircle.zPosition = 2.0;
    }
    if (fabs(playCircle.opacity - 0.84f) > 0.02f) {
        playCircle.opacity = 0.84f;
    }

    static NSUInteger gHeroLogCount = 0;
    if (gHeroLogCount < 4) {
        gHeroLogCount++;
        const char *pcls = class_getName(object_getClass(playCircle));
        os_log(OS_LOG_DEFAULT, "KyoSCHeroGlass[%lu]: play=%{public}s %@ z=%.1f capsules=%lu search=%{public}@",
               (unsigned long)gHeroLogCount, pcls ?: "?", NSStringFromCGRect(playFrame), playCircle.zPosition,
               (unsigned long)targets.count, searchPill ? NSStringFromCGRect(searchPill.frame) : @"none");
    }
}

static void KyoSCApplyHeroActionRowGlass(UIViewController *vc) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    UIView *pg = KyoSCFindPlatformGroupContainer(root, 0);
    if (!pg) return;
    objc_setAssociatedObject(pg, kKyoSCIsDetailContainerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    KyoSCApplyHeroActionRowGlassToContainer(pg);
}

static void KyoSCDumpDetailLayersOnce(UIViewController *vc, const char *cname) {
    if (!cname || !vc.viewIfLoaded) return;
    static NSMutableSet<NSString *> *dumped = nil;
    if (!dumped) dumped = [NSMutableSet set];
    NSString *tag = (vc.navigationController && vc.navigationController.viewControllers.count > 1) ? @"pushed"
                  : (strstr(cname, "Playlist") ? @"playlist" : (strstr(cname, "Profile") ? @"profile" : nil));
    if (!tag || [dumped containsObject:tag]) return;
    [dumped addObject:tag];
    UIView *pg = KyoSCFindPlatformGroupContainer(vc.viewIfLoaded, 0) ?: vc.viewIfLoaded;
    NSMutableString *out = [NSMutableString stringWithFormat:@"=== %@ (%s) ===\n", tag, cname];
    NSUInteger count = 0;
    for (CALayer *sub in pg.layer.sublayers) {
        if (++count > 120) break;
        const char *lcls = class_getName(object_getClass(sub));
        CGRect f = sub.frame;
        [out appendFormat:@"%@ {%.0f,%.0f %.0fx%.0f} r=%.1f clip=%d\n",
         lcls ? @(lcls) : @"?", f.origin.x, f.origin.y, f.size.width, f.size.height, sub.cornerRadius, sub.masksToBounds];
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs) {
        [out writeToFile:[docs stringByAppendingPathComponent:[NSString stringWithFormat:@"kyosc_%@_layers.txt", tag]]
              atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

static void KyoSCApplyTabHeaderGlass(UIViewController *vc, NSString * _Nullable fallbackTitle) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    UIView *navHost = KyoSCFindNavBarHostInView(root, 0);
    if (!navHost) return;

    // Ensure top bar wrapper is transparent and SoundCloud's muddy BarBackgroundView is hidden
    // so scrolling artwork refracts cleanly behind Liquid Glass.
    navHost.backgroundColor = [UIColor clearColor];
    UIView *barWrapper = navHost.superview;
    if (barWrapper && barWrapper.bounds.size.height < 160.0) {
        barWrapper.backgroundColor = [UIColor clearColor];
        for (UIView *sib in barWrapper.subviews) {
            if (sib == navHost) continue;
            const char *sname = class_getName(object_getClass(sib));
            if (sname && strstr(sname, "BarBackgroundView") != NULL) {
                KyoSCSuppressBarBackground(sib);
            }
        }
    }

    UIVisualEffectView *existingPill = objc_getAssociatedObject(navHost, kKyoSCTabGlassPillKey);
    CGFloat hostW = navHost.bounds.size.width;
    CGFloat avatarMidY = 75.0;
    CGRect avatarRect = CGRectZero;
    CGRect trailingUnion = CGRectNull;
    NSUInteger trailingIconCount = 0;
    BOOL hasCenterTextOrSearch = NO;

    for (CALayer *sub in navHost.layer.sublayers) {
        const char *lcls = class_getName(object_getClass(sub));
        if (!lcls || sub.hidden || sub.opacity < 0.05) continue;
        if (existingPill && sub == existingPill.layer) continue;
        if (sub.delegate && strncmp(class_getName(object_getClass(sub.delegate)), "UI", 2) == 0 && sub.zPosition < 0) continue;

        CGRect f = sub.frame;
        if (strstr(lcls, "CGDrawingLayer") != NULL && f.origin.x < hostW * 0.72 && f.size.width > 24.0) {
            hasCenterTextOrSearch = YES;
        } else if (f.size.width >= 26.0 && f.size.width <= 44.0 && f.origin.x < 60.0 && f.size.height >= 26.0) {
            avatarRect = f;
            avatarMidY = CGRectGetMidY(f);
            if (sub.cornerRadius >= 12.0 && strstr(lcls, "ImageLayer") == NULL) {
                sub.borderWidth = 0.75;
                sub.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
            }
        } else if (strstr(lcls, "ImageLayer") != NULL &&
                   f.origin.x > hostW * 0.55 &&
                   f.size.width >= 16.0 && f.size.width <= 32.0 &&
                   f.size.height >= 16.0 && f.size.height <= 32.0) {
            // Only count actual icon image layers (never circular backdrops, which stretched single icons into ovals).
            trailingUnion = CGRectIsNull(trailingUnion) ? f : CGRectUnion(trailingUnion, f);
            trailingIconCount++;
        } else if (strstr(lcls, "ImageLayer") == NULL &&
                   f.origin.x > hostW * 0.55 &&
                   f.size.width >= 28.0 && f.size.width <= 46.0 &&
                   f.size.height >= 28.0 && f.size.height <= 46.0 &&
                   sub.cornerRadius >= 12.0) {
            // Strip SoundCloud's opaque dark circular backdrop so only our Liquid Glass circle sits behind the icon.
            sub.backgroundColor = NULL;
            sub.borderWidth = 0.0;
        }
    }

    // Add Apple Music bold title only when SoundCloud isn't already drawing text/search there.
    UILabel *titleLbl = objc_getAssociatedObject(navHost, kKyoSCTabTitleKey);
    if (fallbackTitle.length && !hasCenterTextOrSearch && ![fallbackTitle isEqualToString:@"Search"]) {
        if (!titleLbl) {
            titleLbl = [[UILabel alloc] init];
            titleLbl.userInteractionEnabled = NO;
            titleLbl.accessibilityElementsHidden = YES;
            NSDictionary *attrs = @{
                NSFontAttributeName: [UIFont systemFontOfSize:26.0 weight:UIFontWeightBold],
                NSForegroundColorAttributeName: [UIColor whiteColor],
                NSKernAttributeName: @(-0.4),
            };
            titleLbl.attributedText = [[NSAttributedString alloc] initWithString:fallbackTitle attributes:attrs];
            [titleLbl sizeToFit];
            objc_setAssociatedObject(navHost, kKyoSCTabTitleKey, titleLbl, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (titleLbl.superview != navHost) {
            [navHost addSubview:titleLbl];
        }
        titleLbl.hidden = NO;
        CGFloat titleX = CGRectIsEmpty(avatarRect) ? 16.0 : CGRectGetMaxX(avatarRect) + 12.0;
        CGFloat titleW = titleLbl.bounds.size.width;
        CGFloat titleH = titleLbl.bounds.size.height;
        CGRect titleFrame = CGRectMake(titleX, round(avatarMidY - titleH * 0.5), titleW, titleH);
        if (!CGRectEqualToRect(titleLbl.frame, titleFrame)) {
            titleLbl.frame = titleFrame;
        }
    } else if (titleLbl) {
        titleLbl.hidden = YES;
    }

    // Shared Liquid Glass capsule (or exact 40x40 circle for a single icon) centered strictly on the icon(s).
    BOOL canPlaceGlass = (!CGRectIsNull(trailingUnion) && trailingIconCount > 0 && CGRectGetWidth(trailingUnion) <= 96.0);
    if (canPlaceGlass) {
        UIVisualEffectView *pill = existingPill;
        if (!pill) {
            pill = KyoSCMakeGlassView(20.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.06]);
            pill.userInteractionEnabled = NO;
            pill.layer.zPosition = -1.0;
            objc_setAssociatedObject(navHost, kKyoSCTabGlassPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (pill.superview != navHost) {
            [navHost insertSubview:pill atIndex:0];
        }
        pill.hidden = NO;
        CGFloat pillH = 40.0;
        CGFloat iconMidY = CGRectGetMidY(trailingUnion);
        if (!CGRectIsEmpty(avatarRect) && fabs(iconMidY - avatarMidY) <= 4.0) {
            iconMidY = avatarMidY;
        }
        CGRect pillFrame;
        if (trailingIconCount == 1) {
            CGFloat cx = CGRectGetMidX(trailingUnion);
            pillFrame = CGRectMake(round(cx - pillH * 0.5), round(iconMidY - pillH * 0.5), pillH, pillH);
        } else {
            CGFloat padX = 12.0;
            pillFrame = CGRectMake(floor(CGRectGetMinX(trailingUnion) - padX),
                                   round(iconMidY - pillH * 0.5),
                                   ceil(CGRectGetWidth(trailingUnion) + padX * 2.0),
                                   pillH);
        }
        if (!CGRectEqualToRect(pill.frame, pillFrame)) {
            pill.frame = pillFrame;
            KyoSCShapeGlass(pill, pillH * 0.5, YES);
        }
    } else if (existingPill) {
        existingPill.hidden = YES;
    }
}

%group ChromaBarBackgroundHooks
%hook _TtC4SCUI17BarBackgroundView

- (void)didMoveToWindow {
    %orig;
    KyoSCSuppressBarBackground(self);
}

- (void)layoutSubviews {
    %orig;
    KyoSCSuppressBarBackground(self);
}

%end
%end

%group ChromaPlatformContainerHooks
%hook _TtCC7SwiftUI17HostingScrollView22PlatformGroupContainer

- (void)layoutSubviews {
    %orig;
    UIView *selfView = (UIView *)self;
    if (selfView.window && objc_getAssociatedObject(selfView, kKyoSCIsDetailContainerKey)) {
        KyoSCApplyHeroActionRowGlassToContainer(selfView);
    }
}

%end
%end

%group ChromaHomeHeaderHooks
%hook UIViewController

- (void)viewDidLayoutSubviews {
    %orig;
    if (self.sheetPresentationController && self.presentingViewController) {
        if (@available(iOS 16.0, *)) {
            if (self.sheetPresentationController.preferredCornerRadius < 28.0) {
                self.sheetPresentationController.preferredCornerRadius = 32.0;
            }
        }
    }
    const char *cname = class_getName(object_getClass(self));
    BOOL isPushed = (self.navigationController && self.navigationController.viewControllers.count > 1);
    NSString *title = nil;
    if (KyoSCShouldStyleHeaderForVCClass(self, cname, &title) || isPushed) {
        KyoSCApplyTabHeaderGlass(self, title);
        if (isPushed || strstr(cname, "Playlist") != NULL || strstr(cname, "Detail") != NULL || strstr(cname, "Album") != NULL) {
            KyoSCApplyHeroActionRowGlass(self);
        }
        KyoSCDumpDetailLayersOnce(self, cname);
    }
}

%end
%end

void KyoSCInitChromaTheme(void) {
    %init(ChromaAmoledHooks);
    %init(ChromaEdgeEffectHooks);
    %init(ChromaCleanChromeHooks);
    %init(ChromaHomeHeaderHooks);
    if (objc_getClass("_TtC4SCUI17BarBackgroundView")) {
        %init(ChromaBarBackgroundHooks);
    }
    if (objc_getClass("_TtC4SCUI28BottomSheetWrapperController")) {
        %init(ChromaBottomSheetGlassHooks);
    }
    if (objc_getClass("_TtCC7SwiftUI17HostingScrollView22PlatformGroupContainer")) {
        %init(ChromaPlatformContainerHooks);
    }
    os_log(OS_LOG_DEFAULT, "KyoSC Chroma Theme initialized (AMOLED + FullLiquidGlass + SoftEdges + CleanChrome + TabGlassHeaders + ClearBarBG)");
}
