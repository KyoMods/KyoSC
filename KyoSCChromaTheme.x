%config(generator=internal);

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <math.h>
#import <string.h>
#import "KyoSCChromaTheme.h"
#import "KyoSCGlass.h"
#import "KyoSCSettings.h"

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

static BOOL KyoSCShouldPreserveLayerColor(CALayer *layer);

static BOOL KyoSCIsCoverBorderOverlay(CALayer *layer) {
    if (!layer || KyoSCShouldPreserveLayerColor(layer)) return NO;
    CGRect b = layer.bounds;
    CGFloat w = b.size.width;
    CGFloat h = b.size.height;
    if (w < 34.0 || w > 260.0 || h < 34.0 || h > 260.0) return NO;
    if (layer.cornerRadius >= h * 0.42 && w <= 58.0) return NO; // keep 40pt circles / avatars
    if (w >= 42.0 && h >= 26.0 && h <= 46.0 && layer.cornerRadius >= h * 0.35) return NO; // keep pill chips
    if (KyoSCIsExcludedArtworkLayer(layer)) return NO;
    BOOL squareLike = (fabs(w - h) <= 4.0);
    BOOL shelfCard = (w >= 120.0 && w <= 190.0 && h >= 140.0 && h <= 240.0);
    return (squareLike || shelfCard) && (layer.contents == nil || w >= 56.0);
}

static void KyoSCRoundArtworkLayerIfNeeded(CALayer *layer, id contents) {
    if (!layer || !contents) return;
    CGSize sz = layer.bounds.size;
    if (sz.width < 56.0 || sz.width > 260.0 || sz.height < 56.0 || sz.height > 260.0) return;

    const char *clsName = class_getName(object_getClass(layer));
    BOOL isCGImage = (CFGetTypeID((__bridge CFTypeRef)contents) == CGImageGetTypeID());
    BOOL isSwiftUIImage = (clsName && strstr(clsName, "ImageLayer") != NULL);
    if (!isCGImage && !isSwiftUIImage) return;
    if (fabs(sz.width - sz.height) > 4.0) return;
    if (isCGImage) {
        CGImageRef img = (__bridge CGImageRef)contents;
        if (CGImageGetWidth(img) < 80 || CGImageGetHeight(img) < 80) return;
    }
    if (KyoSCIsExcludedArtworkLayer(layer)) return;
    if (!isSwiftUIImage && !KyoSCIsInsideHostingScroll(layer)) return;

    CGFloat radius = (sz.width >= 165.0) ? 16.0 : ((sz.width >= 100.0) ? 14.0 : ((sz.width >= 50.0) ? 10.0 : 9.0));
    if (layer.cornerRadius < 2.0 || fabs(layer.cornerRadius - radius) > 0.5) {
        layer.cornerRadius = radius;
        layer.cornerCurve = kCACornerCurveContinuous;
    }
    layer.masksToBounds = YES;
    layer.borderWidth = 0.0;
    layer.borderColor = NULL;

    // Strip SoundCloud's own sharp square border overlay layers sitting on top of the cover!
    CALayer *sup = layer.superlayer;
    if (sup) {
        if (fabs(sup.bounds.size.width - sz.width) <= 6.0 && sup.bounds.size.height <= sz.height + 80.0) {
            sup.borderWidth = 0.0;
            sup.borderColor = NULL;
        }
        for (CALayer *sib in sup.sublayers) {
            if (sib == layer || KyoSCShouldPreserveLayerColor(sib)) continue;
            if (fabs(sib.frame.origin.x - layer.frame.origin.x) <= 3.0 &&
                fabs(sib.frame.origin.y - layer.frame.origin.y) <= 3.0 &&
                fabs(sib.frame.size.width - sz.width) <= 4.0 &&
                sib.frame.size.height <= sz.height + 80.0 &&
                sib.borderWidth > 0.0) {
                sib.borderWidth = 0.0;
                sib.borderColor = NULL;
            }
        }
        CALayer *grand = sup.superlayer;
        if (grand) {
            for (CALayer *uncle in grand.sublayers) {
                if (uncle == sup || KyoSCShouldPreserveLayerColor(uncle)) continue;
                if (fabs(uncle.frame.size.width - sup.frame.size.width) <= 4.0 &&
                    fabs(uncle.frame.origin.x - sup.frame.origin.x) <= 3.0 &&
                    fabs(uncle.frame.origin.y - sup.frame.origin.y) <= 3.0 &&
                    uncle.borderWidth > 0.0) {
                    uncle.borderWidth = 0.0;
                    uncle.borderColor = NULL;
                }
            }
        }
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

    // 3. Elevated dark cards (#1C1C1E..#383838) — NEVER add thin white borders around artwork wrappers!
    if (w >= 140.0 && w <= 376.0 && h >= 64.0 && h <= 460.0) {
        if (r >= 6.0 && r <= 9.0 && w >= 280.0 && h >= 72.0 && h <= 160.0 && layer.masksToBounds) {
            layer.cornerRadius = 16.0;
            layer.cornerCurve = kCACornerCurveContinuous;
        }
        if (color && KyoSCIsDarkSurfaceGrey(color) && !layer.contents && layer.sublayers.count == 0) {
            return KyoSCGlassFillSubtle();
        }
    }
    return NULL;
}

static BOOL KyoSCIsArtistProText(NSString * _Nullable text) {
    if (![KyoSCSettings hideUpsells] || !text.length) return NO;
    NSString *low = text.lowercaseString;
    return [low containsString:@"get artist pro"] ||
           [low containsString:@"try artist pro"] ||
           [low containsString:@"listen ad-free"] ||
           [low containsString:@"go ad-free"] ||
           [low containsString:@"try go"] ||
           [low containsString:@"get go+"] ||
           [low containsString:@"try go+"] ||
           [low containsString:@"upgrade now"] ||
           [low containsString:@"only available to subscribers"] ||
           [low containsString:@"filters are only available"] ||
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

- (void)setBorderWidth:(CGFloat)borderWidth {
    if (borderWidth > 0.0 && borderWidth <= 2.0 && KyoSCIsCoverBorderOverlay(self)) {
        %orig(0.0);
        return;
    }
    %orig;
}

- (void)setBounds:(CGRect)bounds {
    CGSize prevSize = self.bounds.size;
    %orig;
    if (prevSize.width == bounds.size.width && prevSize.height == bounds.size.height) {
        return;
    }
    if (self.borderWidth > 0.0 && self.borderWidth <= 2.0 && KyoSCIsCoverBorderOverlay(self)) {
        self.borderWidth = 0.0;
        self.borderColor = NULL;
    }
    if (self.contents && bounds.size.width >= 56.0 && bounds.size.width <= 260.0) {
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

static void KyoSCApplyNativeSheetGlass(UIViewController *vc) {
    // Keep SoundCloud's native dark track action sheet clean (no broken grey glass behind black rows).
    UIView *v = vc.viewIfLoaded;
    if (!v) return;
    UIVisualEffectView *old = objc_getAssociatedObject(v, kKyoSCSheetGlassKey);
    if (old) {
        [old removeFromSuperview];
        objc_setAssociatedObject(v, kKyoSCSheetGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%group ChromaBottomSheetGlassHooks
%hook _TtC4SCUI28BottomSheetWrapperController

- (void)viewDidLayoutSubviews {
    %orig;
    KyoSCApplyNativeSheetGlass(self);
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
static const void *kKyoSCContainerRoleKey = &kKyoSCContainerRoleKey; // 1=Detail, 2=Home, 3=Library
static const void *kKyoSCHomeLikesGlassKey = &kKyoSCHomeLikesGlassKey;
static const void *kKyoSCHomeLikesShuffleGlassKey = &kKyoSCHomeLikesShuffleGlassKey;
static const void *kKyoSCHomeTilesGlassKey = &kKyoSCHomeTilesGlassKey;
static const void *kKyoSCHomeHotCardGlassKey = &kKyoSCHomeHotCardGlassKey;
static const void *kKyoSCLibraryTransferGlassKey = &kKyoSCLibraryTransferGlassKey;
static const void *kKyoSCLibraryCardGlassKey = &kKyoSCLibraryCardGlassKey;
static const void *kKyoSCLibrarySettingsBtnKey = &kKyoSCLibrarySettingsBtnKey;
static const void *kKyoSCNavSearchGlassKey = &kKyoSCNavSearchGlassKey;
static const void *kKyoSCNavBackGlassKey = &kKyoSCNavBackGlassKey;
static const void *kKyoSCChipGlassPoolKey = &kKyoSCChipGlassPoolKey;

// Native Apple Liquid Glass (UIGlassEffect inside UIVisualEffectView) attached properly to the UIView
// hierarchy (addSubview:, NEVER orphaned insertSublayer:below: — that was what broke origin to {0,0}!).
// CoreAnimation zPosition strictly orders bg artwork (0.0) < glass (0.25) < icons/text/Play (2.0).
static UIVisualEffectView *KyoSCMakeNativeOverlayGlass(UIColor * _Nullable tint, BOOL addGlowShadow, BOOL capsule) {
    UIVisualEffectView *glass = KyoSCMakeGlassView(20.0, capsule, YES, tint);
    glass.userInteractionEnabled = NO;
    glass.accessibilityElementsHidden = YES;
    glass.translatesAutoresizingMaskIntoConstraints = YES;
    glass.autoresizingMask = UIViewAutoresizingNone;
    glass.layer.name = @"KyoSCGlass";
    glass.layer.zPosition = 0.25;
    if (addGlowShadow) {
        glass.layer.shadowColor = [UIColor colorWithWhite:1.0 alpha:0.42].CGColor;
        glass.layer.shadowOpacity = 0.45;
        glass.layer.shadowRadius = 10.0;
        glass.layer.shadowOffset = CGSizeZero;
    }
    return glass;
}

static void KyoSCLayoutNativeOverlayGlass(UIView *pg, UIVisualEffectView *glass, CGRect frame, CGFloat radius, BOOL capsule) {
    if (!pg || !glass) return;
    if (glass.superview != pg) {
        // Proper UIView attachment gives UIGlassEffect its window, traitCollection, and coordinate origin.
        [pg addSubview:glass];
    }
    glass.layer.zPosition = 0.25;
    if (!CGRectEqualToRect(glass.frame, frame) || fabs(glass.layer.cornerRadius - radius) > 0.2) {
        glass.frame = frame;
        KyoSCShapeGlass(glass, radius, capsule);
    }
}

static void KyoSCCollectPlatformGroupContainers(UIView *root, NSUInteger depth, NSMutableArray<UIView *> *out) {
    if (!root || depth > 16 || out.count >= 12) return;
    const char *cname = class_getName(object_getClass(root));
    if (cname && strstr(cname, "PlatformGroupContainer") != NULL && root.bounds.size.width >= 300.0 && root.bounds.size.height >= 260.0) {
        [out addObject:root];
        return;
    }
    for (UIView *sub in root.subviews) {
        KyoSCCollectPlatformGroupContainers(sub, depth + 1, out);
    }
}

static UIView * _Nullable KyoSCFindPlatformGroupContainer(UIView *root, NSUInteger depth) {
    if (!root || depth > 16) return nil;
    const char *cname = class_getName(object_getClass(root));
    if (cname && strstr(cname, "PlatformGroupContainer") != NULL && root.bounds.size.width >= 300.0 && root.bounds.size.height >= 260.0) {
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
    if (layer.name && [layer.name hasPrefix:@"KyoSCGlass"]) return YES;
    id del = layer.delegate;
    if (del && [del isKindOfClass:[UIVisualEffectView class]] && layer.zPosition > 0.1 && layer.zPosition < 0.5) {
        return YES;
    }
    return NO;
}

static void KyoSCFindPlayCircleRecursive(CALayer *parent, CALayer *root, CGFloat pgW, NSUInteger depth, CALayer * _Nullable *outLayer, CGRect *outFrame) {
    if (!parent || depth > 4 || *outLayer) return;
    for (CALayer *sub in parent.sublayers) {
        if (sub.hidden || sub.opacity < 0.05) continue;
        if (sub.name && [sub.name hasPrefix:@"KyoSCGlass"]) continue;
        CGRect f = [sub convertRect:sub.bounds toLayer:root];
        const char *lcls = class_getName(object_getClass(sub));
        if (f.origin.y >= 60.0 && f.origin.y <= 680.0 && f.origin.x >= pgW * 0.62 &&
            f.size.width >= 40.0 && f.size.width <= 68.0 && fabs(f.size.width - f.size.height) <= 5.0) {
            BOOL isRBPlay = (lcls && strstr(lcls, "RBDrawingLayer") != NULL);
            BOOL isCALayerPlay = (sub.cornerRadius >= f.size.width * 0.40 && sub.backgroundColor &&
                                  (KyoSCIsBrightWhite(sub.backgroundColor) || sub.backgroundColor == KyoSCGlassFillWhitePlay()));
            if (isRBPlay || isCALayerPlay) {
                *outLayer = sub;
                *outFrame = f;
                return;
            }
        }
        if (sub.sublayers.count > 0 && (!lcls || strstr(lcls, "ImageLayer") == NULL)) {
            KyoSCFindPlayCircleRecursive(sub, root, pgW, depth + 1, outLayer, outFrame);
        }
    }
}

static void KyoSCCollectRowIconsRecursive(CALayer *parent, CALayer *root, CALayer *playCircle, CGRect playFrame, CGFloat rowMidY, CGFloat pgW, NSUInteger depth, NSMutableArray<NSValue *> *leftRects, CGRect *shuffleRect) {
    if (!parent || depth > 4) return;
    for (CALayer *sub in parent.sublayers) {
        if (sub == playCircle || sub.hidden || sub.opacity < 0.05) continue;
        if (sub.name && [sub.name hasPrefix:@"KyoSCGlass"]) continue;
        const char *lcls = class_getName(object_getClass(sub));
        CGRect f = [sub convertRect:sub.bounds toLayer:root];
        if (lcls && (strstr(lcls, "ImageLayer") != NULL || strstr(lcls, "CGDrawingLayer") != NULL)) {
            if (fabs(CGRectGetMidY(f) - rowMidY) <= 22.0 &&
                f.size.width >= 10.0 && f.size.width <= 130.0 &&
                f.size.height >= 8.0 && f.size.height <= 44.0 &&
                !CGRectIntersectsRect(f, playFrame)) {
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
                if (parent != root && parent.zPosition < 2.0) parent.zPosition = 2.0;
                if (CGRectGetMidX(f) > pgW * 0.58 && CGRectGetMaxX(f) < CGRectGetMinX(playFrame) + 2.0) {
                    *shuffleRect = CGRectIsNull(*shuffleRect) ? f : CGRectUnion(*shuffleRect, f);
                } else if (CGRectGetMidX(f) < pgW * 0.58) {
                    [leftRects addObject:[NSValue valueWithCGRect:f]];
                }
            }
            continue;
        }
        if (sub.sublayers.count > 0 && f.size.height <= 120.0) {
            KyoSCCollectRowIconsRecursive(sub, root, playCircle, playFrame, rowMidY, pgW, depth + 1, leftRects, shuffleRect);
        }
    }
}

static void KyoSCApplyHeroActionRowGlassToContainer(UIView *pg) {
    if (!pg || !pg.window) return;

    // 1. Genuine Apple UIGlassEffect behind the top Search pill inside Playlist / Album / Mix pages.
    //    Explicit zPosition separation (bg=0.0, glass=0.25, icons/text=2.0) keeps icons crisp with zero flicker.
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
    UIVisualEffectView *searchGlass = objc_getAssociatedObject(pg, kKyoSCSearchGlassKey);
    if (searchPill) {
        objc_setAssociatedObject(searchPill, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        searchPill.backgroundColor = NULL;
        searchPill.borderWidth = 0.0;
        if (!searchGlass) {
            searchGlass = KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, YES);
            objc_setAssociatedObject(pg, kKyoSCSearchGlassKey, searchGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        searchGlass.hidden = NO;
        searchGlass.alpha = searchPill.opacity;
        KyoSCLayoutNativeOverlayGlass(pg, searchGlass, searchPill.frame, searchPill.frame.size.height * 0.5, YES);
        // Keep magnifying glass, placeholder text, text field, and Cancel button strictly above the glass.
        CGFloat sMidY = CGRectGetMidY(searchPill.frame);
        for (CALayer *sub in pg.layer.sublayers) {
            if (sub == searchGlass.layer || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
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
        node.cornerRadius = 16.0;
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

    // 3. Locate the circular Play button recursively up to depth 4 (covers Playlists, Mixes, Albums, AND Your likes!).
    CALayer *playCircle = nil;
    CGRect playFrame = CGRectZero;
    KyoSCFindPlayCircleRecursive(pg.layer, pg.layer, pgW, 0, &playCircle, &playFrame);
    if (!playCircle) return;

    CGFloat rowMidY = CGRectGetMidY(playFrame);

    // 4. Collect action icons/counters recursively on the Play button's row and keep them strictly above glass (z=2.0).
    NSMutableArray<NSValue *> *leftRects = [NSMutableArray array];
    CGRect shuffleRect = CGRectNull;
    KyoSCCollectRowIconsRecursive(pg.layer, pg.layer, playCircle, playFrame, rowMidY, pgW, 0, leftRects, &shuffleRect);

    // Group adjacent left controls (e.g. ♡ + ..., or ♡ 185K + ...) into one cohesive Liquid Glass capsule.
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

    NSMutableArray<UIVisualEffectView *> *pool = objc_getAssociatedObject(pg, kKyoSCActionGlassTagKey);
    if (!pool) {
        pool = [NSMutableArray array];
        objc_setAssociatedObject(pg, kKyoSCActionGlassTagKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (pool.count < targets.count) {
        UIVisualEffectView *g = KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.08], NO, YES);
        [pool addObject:g];
    }
    for (NSUInteger i = 0; i < pool.count; i++) {
        UIVisualEffectView *g = pool[i];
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
        KyoSCLayoutNativeOverlayGlass(pg, g, frame, h * 0.5, YES);
    }

    // 5. Genuine luminous Apple UIGlassEffect behind the circular Play button + crisp Play/Pause icon on top (z=2.0).
    UIVisualEffectView *playGlass = objc_getAssociatedObject(pg, kKyoSCPlayGlassKey);
    if (!playGlass) {
        playGlass = KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.28], YES, YES);
        objc_setAssociatedObject(pg, kKyoSCPlayGlassKey, playGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    playGlass.hidden = NO;
    CGRect pgFrame = CGRectInset(playFrame, -1.5, -1.5);
    KyoSCLayoutNativeOverlayGlass(pg, playGlass, pgFrame, pgFrame.size.height * 0.5, YES);
    if (playCircle.superlayer && playCircle.superlayer != pg.layer && playCircle.superlayer.zPosition < 2.0) {
        playCircle.superlayer.zPosition = 2.0;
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
        os_log(OS_LOG_DEFAULT, "KyoSCHeroNativeGlass[%lu]: play=%{public}s %@ glassFrame=%@ superOk=%d z=%.2f/%.2f capsules=%lu search=%{public}@",
               (unsigned long)gHeroLogCount, pcls ?: "?", NSStringFromCGRect(playFrame),
               NSStringFromCGRect(playGlass.frame), playGlass.superview == pg,
               playGlass.layer.zPosition, playCircle.zPosition,
               (unsigned long)targets.count, searchGlass ? NSStringFromCGRect(searchGlass.frame) : @"none");
    }
}

static void KyoSCApplyHorizontalChipGlassInTree(UIView *root, NSUInteger depth) {
    if (!root || depth > 14 || !root.window) return;
    const char *cname = class_getName(object_getClass(root));
    if (cname && strstr(cname, "PlatformGroupContainer") != NULL &&
        root.bounds.size.height >= 28.0 && root.bounds.size.height <= 64.0 && root.bounds.size.width >= 260.0) {
        NSMutableArray<NSValue *> *chips = [NSMutableArray array];
        for (CALayer *sub in root.layer.sublayers) {
            if (sub.hidden || KyoSCIsInjectedGlassLayer(sub, root)) continue;
            const char *lcls = class_getName(object_getClass(sub));
            if (lcls && (strstr(lcls, "DrawingLayer") != NULL || strstr(lcls, "ImageLayer") != NULL)) {
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
                continue;
            }
            CGRect f = sub.frame;
            if (f.size.height >= 24.0 && f.size.height <= 44.0 && f.size.width >= 34.0 && f.size.width <= 220.0 &&
                (sub.cornerRadius >= f.size.height * 0.35 || sub.borderWidth > 0.2)) {
                objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                sub.backgroundColor = NULL;
                sub.borderWidth = 0.0;
                [chips addObject:[NSValue valueWithCGRect:f]];
            }
        }
        NSMutableArray<UIVisualEffectView *> *pool = objc_getAssociatedObject(root, kKyoSCChipGlassPoolKey);
        if (!pool && chips.count) {
            pool = [NSMutableArray array];
            objc_setAssociatedObject(root, kKyoSCChipGlassPoolKey, pool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        while (pool.count < chips.count) {
            [pool addObject:KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, YES)];
        }
        for (NSUInteger i = 0; i < pool.count; i++) {
            UIVisualEffectView *g = pool[i];
            if (i >= chips.count) { g.hidden = YES; continue; }
            g.hidden = NO;
            CGRect cf = chips[i].CGRectValue;
            KyoSCLayoutNativeOverlayGlass(root, g, cf, cf.size.height * 0.5, YES);
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        KyoSCApplyHorizontalChipGlassInTree(sub, depth + 1);
    }
}

// Upgrade Home's "Your likes" banner, shuffle circle, 4 shortcut tiles, and chip strip to genuine Apple UIGlassEffect.
static void KyoSCApplyHomeGlassToContainer(UIView *pg) {
    if (!pg || !pg.window || ![KyoSCSettings glassEnabled] || ![KyoSCSettings homeGlassEnabled]) return;
    CGFloat pgW = pg.bounds.size.width;
    if (pgW < 300.0) return;

    CGRect likesRect = CGRectNull;
    CGRect shuffleRect = CGRectNull;
    NSMutableArray<NSValue *> *tileRects = [NSMutableArray array];

    for (CALayer *sub in pg.layer.sublayers) {
        if (sub.hidden || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        CGRect f = sub.frame;
        // 1. "Your likes" banner ({16,24 358x64}) — exact r=18 continuous match (no mismatched capsule crescent stripes!).
        if (f.origin.y >= 8.0 && f.origin.y <= 56.0 && f.size.width >= pgW - 48.0 && f.size.height >= 54.0 && f.size.height <= 90.0) {
            const char *lcls = class_getName(object_getClass(sub));
            if (lcls && strstr(lcls, "GradientLayer") != NULL) {
                sub.cornerRadius = 18.0;
                sub.cornerCurve = kCACornerCurveContinuous;
                sub.masksToBounds = YES;
                sub.borderWidth = 0.0;
                sub.opacity = 0.62f;
                sub.zPosition = 0.6;
                for (CALayer *inner in sub.sublayers) {
                    inner.cornerRadius = 18.0;
                    inner.cornerCurve = kCACornerCurveContinuous;
                    inner.masksToBounds = YES;
                    inner.borderWidth = 0.0;
                }
                likesRect = f;
            } else if (lcls && strcmp(lcls, "CALayer") == 0) {
                sub.cornerRadius = 18.0;
                sub.cornerCurve = kCACornerCurveContinuous;
                sub.masksToBounds = YES;
                sub.borderWidth = 0.0;
                if (sub.sublayers.count == 0) {
                    objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    sub.backgroundColor = NULL;
                } else {
                    sub.zPosition = 2.0; // heart graphic clipped cleanly inside r=18
                }
                if (CGRectIsNull(likesRect)) likesRect = f;
            }
        }
        // "Your likes" title text & shuffle circle
        if (!CGRectIsNull(likesRect) && CGRectGetMidY(f) >= CGRectGetMinY(likesRect) && CGRectGetMidY(f) <= CGRectGetMaxY(likesRect)) {
            const char *lcls = class_getName(object_getClass(sub));
            if (lcls && strstr(lcls, "CGDrawingLayer") != NULL) {
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
            } else if (f.origin.x > pgW * 0.72 && f.size.width >= 34.0 && f.size.width <= 46.0 && fabs(f.size.width - f.size.height) <= 3.0) {
                objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                sub.backgroundColor = NULL;
                sub.borderWidth = 0.0;
                shuffleRect = f;
            } else if (lcls && strstr(lcls, "ImageLayer") != NULL && f.origin.x > pgW * 0.72) {
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
            }
        }
        // 2. Shortcut tiles ({16,100 173x52}, {201,100 173x52}, {16,164 173x52}, {201,164 173x52})
        //    Exact rounded rect r=16.0 (NOT capsule r=26!) + mini cover rounded to r=10.0 continuous.
        if (f.origin.y >= 80.0 && f.origin.y <= 240.0 && f.size.width >= 140.0 && f.size.width <= 200.0 &&
            f.size.height >= 44.0 && f.size.height <= 68.0) {
            const char *lcls = class_getName(object_getClass(sub));
            [tileRects addObject:[NSValue valueWithCGRect:f]];
            if (lcls && strcmp(lcls, "CALayer") == 0 && sub.sublayers.count == 0 && !sub.contents) {
                objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                sub.backgroundColor = NULL;
                sub.borderWidth = 0.0;
                sub.cornerRadius = 16.0;
                sub.cornerCurve = kCACornerCurveContinuous;
                sub.masksToBounds = YES;
            } else {
                for (CALayer *inner in sub.sublayers) {
                    const char *icls = class_getName(object_getClass(inner));
                    if (icls && strcmp(icls, "CALayer") == 0 && fabs(inner.bounds.size.width - f.size.width) <= 2.0 &&
                        inner.sublayers.count == 0 && !inner.contents) {
                        objc_setAssociatedObject(inner, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        inner.backgroundColor = NULL;
                        inner.borderWidth = 0.0;
                        inner.cornerRadius = 16.0;
                        inner.cornerCurve = kCACornerCurveContinuous;
                        inner.masksToBounds = YES;
                    } else {
                        if (inner.zPosition < 2.0) inner.zPosition = 2.0;
                        if (inner.bounds.size.width >= 30.0 && inner.bounds.size.width <= 44.0 &&
                            fabs(inner.bounds.size.width - inner.bounds.size.height) <= 3.0) {
                            inner.cornerRadius = 10.0;
                            inner.cornerCurve = kCACornerCurveContinuous;
                            inner.masksToBounds = YES;
                            inner.borderWidth = 0.0;
                            for (CALayer *leaf in inner.sublayers) {
                                leaf.cornerRadius = 10.0;
                                leaf.cornerCurve = kCACornerCurveContinuous;
                                leaf.masksToBounds = YES;
                            }
                        }
                    }
                }
                if (sub.zPosition < 2.0) sub.zPosition = 2.0;
            }
        }
    }

    // Ensure sibling content layers (artwork/text) belonging to leaf-background shortcut tiles sit ABOVE the glass (z=2.0)
    if (tileRects.count) {
        for (CALayer *sib in pg.layer.sublayers) {
            if (sib.hidden || KyoSCIsInjectedGlassLayer(sib, pg)) continue;
            if (objc_getAssociatedObject(sib, kKyoSCReplacedByRealGlassKey)) continue;
            CGRect sf = sib.frame;
            if (sf.size.width >= 140.0) continue; // skip tile containers themselves
            CGPoint mid = CGPointMake(CGRectGetMidX(sf), CGRectGetMidY(sf));
            for (NSValue *tv in tileRects) {
                if (CGRectContainsPoint(tv.CGRectValue, mid)) {
                    if (sib.zPosition < 2.0) sib.zPosition = 2.0;
                    if (sf.size.width >= 30.0 && sf.size.width <= 44.0 && fabs(sf.size.width - sf.size.height) <= 3.0) {
                        sib.cornerRadius = 10.0;
                        sib.cornerCurve = kCACornerCurveContinuous;
                        sib.masksToBounds = YES;
                        sib.borderWidth = 0.0;
                    }
                    break;
                }
            }
        }
    }

    // Place real native UIGlassEffect behind "Your likes" (uniform r=18.0, NO capsule!).
    UIVisualEffectView *likesGlass = objc_getAssociatedObject(pg, kKyoSCHomeLikesGlassKey);
    if (!CGRectIsNull(likesRect)) {
        if (!likesGlass) {
            likesGlass = KyoSCMakeNativeOverlayGlass([UIColor colorWithRed:0.95 green:0.26 blue:0.06 alpha:0.14], NO, NO);
            objc_setAssociatedObject(pg, kKyoSCHomeLikesGlassKey, likesGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        likesGlass.hidden = NO;
        KyoSCLayoutNativeOverlayGlass(pg, likesGlass, likesRect, 18.0, NO);
    } else if (likesGlass) {
        likesGlass.hidden = YES;
    }

    // Place real native UIGlassEffect circle behind shuffle icon inside "Your likes"
    UIVisualEffectView *shufGlass = objc_getAssociatedObject(pg, kKyoSCHomeLikesShuffleGlassKey);
    if (!CGRectIsNull(shuffleRect)) {
        if (!shufGlass) {
            shufGlass = KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.12], NO, YES);
            objc_setAssociatedObject(pg, kKyoSCHomeLikesShuffleGlassKey, shufGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        shufGlass.hidden = NO;
        KyoSCLayoutNativeOverlayGlass(pg, shufGlass, shuffleRect, shuffleRect.size.height * 0.5, YES);
        shufGlass.layer.zPosition = 1.2;
    } else if (shufGlass) {
        shufGlass.hidden = YES;
    }

    // Place 4 real native UIGlassEffect rounded-rect cards (r=16.0, NO capsule!) behind the shortcut tiles
    NSMutableArray<UIVisualEffectView *> *tilePool = objc_getAssociatedObject(pg, kKyoSCHomeTilesGlassKey);
    if (!tilePool && tileRects.count) {
        tilePool = [NSMutableArray array];
        objc_setAssociatedObject(pg, kKyoSCHomeTilesGlassKey, tilePool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (tilePool.count < tileRects.count) {
        [tilePool addObject:KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, NO)];
    }
    for (NSUInteger i = 0; i < tilePool.count; i++) {
        UIVisualEffectView *g = tilePool[i];
        if (i >= tileRects.count) { g.hidden = YES; continue; }
        g.hidden = NO;
        KyoSCLayoutNativeOverlayGlass(pg, g, tileRects[i].CGRectValue, 16.0, NO);
    }

    // Also upgrade Home's horizontal genre/mood chips strip to native glass
    KyoSCApplyHorizontalChipGlassInTree(pg, 0);

    // Upgrade full-width "Hot For You" banner card on Home to native Liquid Glass with r=18 continuous corners
    NSMutableArray<NSValue *> *hotRects = [NSMutableArray array];
    for (CALayer *sub in pg.layer.sublayers) {
        if (sub.hidden || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        CGRect f = sub.frame;
        if (f.origin.y >= 260.0 && f.size.width >= pgW - 48.0 && f.size.height >= 100.0 && f.size.height <= 165.0) {
            const char *lcls = class_getName(object_getClass(sub));
            BOOL isCardBg = (lcls && (strstr(lcls, "GradientLayer") != NULL || strcmp(lcls, "CALayer") == 0));
            if (isCardBg) {
                sub.cornerRadius = 18.0;
                sub.cornerCurve = kCACornerCurveContinuous;
                sub.masksToBounds = YES;
                sub.borderWidth = 0.0;
                if (strstr(lcls, "GradientLayer") != NULL) {
                    sub.opacity = 0.55f;
                    sub.zPosition = 0.6;
                } else if (sub.sublayers.count == 0 && !sub.contents) {
                    objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    sub.backgroundColor = NULL;
                } else {
                    sub.zPosition = 2.0;
                }
                for (CALayer *inner in sub.sublayers) {
                    inner.cornerRadius = 18.0;
                    inner.cornerCurve = kCACornerCurveContinuous;
                    inner.masksToBounds = YES;
                    inner.borderWidth = 0.0;
                }
                [hotRects addObject:[NSValue valueWithCGRect:f]];
            }
        }
    }
    NSMutableArray<UIVisualEffectView *> *hotPool = objc_getAssociatedObject(pg, kKyoSCHomeHotCardGlassKey);
    if (!hotPool && hotRects.count) {
        hotPool = [NSMutableArray array];
        objc_setAssociatedObject(pg, kKyoSCHomeHotCardGlassKey, hotPool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (hotPool.count < hotRects.count) {
        [hotPool addObject:KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, NO)];
    }
    for (NSUInteger i = 0; i < hotPool.count; i++) {
        UIVisualEffectView *g = hotPool[i];
        if (i >= hotRects.count) { g.hidden = YES; continue; }
        g.hidden = NO;
        KyoSCLayoutNativeOverlayGlass(pg, g, hotRects[i].CGRectValue, 18.0, NO);
    }
}

// Keep Library clean pure OLED #000000 (no glass slabs or row pills);
// keep only the crisp native UIGlassEffect settings button beside the gear in the top bar.
static const void *kKyoSCLibraryRowPillsKey = &kKyoSCLibraryRowPillsKey;
static const void *kLibLinesKey = &kLibLinesKey;

static void KyoSCApplyLibraryGlassToContainer(UIView *pg) {
    if (!pg) return;
    UIVisualEffectView *oldCard = objc_getAssociatedObject(pg, kKyoSCLibraryCardGlassKey);
    if (oldCard) {
        [oldCard removeFromSuperview];
        objc_setAssociatedObject(pg, kKyoSCLibraryCardGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSMutableArray<CALayer *> *oldLines = objc_getAssociatedObject(pg, kLibLinesKey);
    if (oldLines) {
        for (CALayer *ln in oldLines) ln.hidden = YES;
    }
    NSMutableArray<UIVisualEffectView *> *pills = objc_getAssociatedObject(pg, kKyoSCLibraryRowPillsKey);
    if (pills) {
        for (UIVisualEffectView *p in pills) {
            [p removeFromSuperview];
        }
        objc_setAssociatedObject(pg, kKyoSCLibraryRowPillsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Upgrade ONLY the "Transfer your faves" card on Library (height 88..135pt; skips ~74pt Listening history rows).
    // Insert UIGlassEffect strictly BEHIND the card content so text and the Import button stay crisp on top.
    NSMutableArray<UIVisualEffectView *> *transferPool = objc_getAssociatedObject(pg, kKyoSCLibraryTransferGlassKey);
    if (![KyoSCSettings glassEnabled] || ![KyoSCSettings libraryGlassEnabled] || pg.bounds.size.width < 300.0) {
        if (transferPool) {
            for (UIVisualEffectView *g in transferPool) [g removeFromSuperview];
            objc_setAssociatedObject(pg, kKyoSCLibraryTransferGlassKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    CGFloat pgW = pg.bounds.size.width;
    NSMutableArray<NSValue *> *transferRects = [NSMutableArray array];
    for (CALayer *sub in pg.layer.sublayers) {
        if (sub.hidden || KyoSCIsInjectedGlassLayer(sub, pg)) continue;
        CGRect f = sub.frame;
        if (f.origin.y >= 160.0 && f.size.width >= pgW - 48.0 && f.size.height >= 88.0 && f.size.height <= 135.0) {
            const char *lcls = class_getName(object_getClass(sub));
            if (lcls && (strcmp(lcls, "CALayer") == 0 || strstr(lcls, "GradientLayer") != NULL) &&
                sub.sublayers.count == 0 && !sub.contents) {
                objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                sub.backgroundColor = NULL;
                sub.borderWidth = 0.0;
                sub.cornerRadius = 18.0;
                sub.cornerCurve = kCACornerCurveContinuous;
                sub.masksToBounds = YES;
                [transferRects addObject:[NSValue valueWithCGRect:f]];
            }
        }
    }
    if (!transferPool && transferRects.count) {
        transferPool = [NSMutableArray array];
        objc_setAssociatedObject(pg, kKyoSCLibraryTransferGlassKey, transferPool, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    while (transferPool.count < transferRects.count) {
        [transferPool addObject:KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, NO)];
    }
    for (NSUInteger i = 0; i < transferPool.count; i++) {
        UIVisualEffectView *g = transferPool[i];
        if (i >= transferRects.count) { g.hidden = YES; continue; }
        CGRect rect = transferRects[i].CGRectValue;
        g.hidden = NO;
        KyoSCLayoutNativeOverlayGlass(pg, g, rect, 18.0, NO);
        for (CALayer *sib in pg.layer.sublayers) {
            if (sib.hidden || KyoSCIsInjectedGlassLayer(sib, pg)) continue;
            if (objc_getAssociatedObject(sib, kKyoSCReplacedByRealGlassKey)) continue;
            CGRect sf = sib.frame;
            if (CGRectEqualToRect(sf, rect)) continue;
            CGPoint mid = CGPointMake(CGRectGetMidX(sf), CGRectGetMidY(sf));
            if (CGRectContainsPoint(rect, mid)) {
                if (sib.zPosition < 2.0) sib.zPosition = 2.0;
            }
        }
    }
}

static void KyoSCApplyHeroActionRowGlass(UIViewController *vc) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    NSMutableArray<UIView *> *pgs = [NSMutableArray array];
    KyoSCCollectPlatformGroupContainers(root, 0, pgs);
    for (UIView *pg in pgs) {
        objc_setAssociatedObject(pg, kKyoSCIsDetailContainerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(pg, kKyoSCContainerRoleKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if ([KyoSCSettings glassEnabled]) {
            KyoSCApplyHeroActionRowGlassToContainer(pg);
            KyoSCApplyHorizontalChipGlassInTree(pg, 0);
        }
    }
    if (!pgs.count && [KyoSCSettings glassEnabled]) {
        KyoSCApplyHorizontalChipGlassInTree(root, 0);
    }
}

static void KyoSCApplyHomeGlass(UIViewController *vc) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    UIView *pg = KyoSCFindPlatformGroupContainer(root, 0);
    if (!pg) return;
    objc_setAssociatedObject(pg, kKyoSCContainerRoleKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    KyoSCApplyHomeGlassToContainer(pg);
}

static void KyoSCApplyLibraryGlass(UIViewController *vc) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    UIView *pg = KyoSCFindPlatformGroupContainer(root, 0);
    if (!pg) return;
    objc_setAssociatedObject(pg, kKyoSCContainerRoleKey, @3, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    KyoSCApplyLibraryGlassToContainer(pg);
}

static void KyoSCDumpDetailLayersOnce(UIViewController *vc, const char *cname) {
    if (!cname || !vc.viewIfLoaded) return;
    BOOL isPushed = (vc.navigationController && vc.navigationController.viewControllers.count > 1);
    if (!isPushed || vc.viewIfLoaded.bounds.size.height < 400.0) return;
    static BOOL dumpedPushedReal = NO;
    if (dumpedPushedReal) return;
    dumpedPushedReal = YES;
    NSMutableArray<UIView *> *pgs = [NSMutableArray array];
    KyoSCCollectPlatformGroupContainers(vc.viewIfLoaded, 0, pgs);
    NSMutableString *out = [NSMutableString stringWithFormat:@"=== likes_real (%s) pgs=%lu ===\n", cname, (unsigned long)pgs.count];
    for (UIView *pg in pgs) {
        [out appendFormat:@"-- PG %@ --\n", NSStringFromCGRect(pg.bounds)];
        NSUInteger count = 0;
        for (CALayer *sub in pg.layer.sublayers) {
            if (++count > 80) break;
            const char *lcls = class_getName(object_getClass(sub));
            CGRect f = sub.frame;
            [out appendFormat:@"  %@ {%.0f,%.0f %.0fx%.0f} r=%.1f bw=%.1f\n",
             lcls ? @(lcls) : @"?", f.origin.x, f.origin.y, f.size.width, f.size.height, sub.cornerRadius, sub.borderWidth];
        }
    }
    UIView *navHost = KyoSCFindNavBarHostInView(vc.viewIfLoaded, 0);
    if (navHost) {
        [out appendFormat:@"-- NAV %@ --\n", NSStringFromCGRect(navHost.bounds)];
        for (CALayer *sub in navHost.layer.sublayers) {
            const char *lcls = class_getName(object_getClass(sub));
            CGRect f = sub.frame;
            [out appendFormat:@"  %@ {%.0f,%.0f %.0fx%.0f} r=%.1f bw=%.1f z=%.1f\n",
             lcls ? @(lcls) : @"?", f.origin.x, f.origin.y, f.size.width, f.size.height, sub.cornerRadius, sub.borderWidth, sub.zPosition];
        }
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs) {
        [out writeToFile:[docs stringByAppendingPathComponent:@"kyosc_likes_real.txt"]
              atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

static void KyoSCFindTrailingIconsRecursive(CALayer *parent, CALayer *navRoot, CGFloat hostW, NSUInteger depth, CGRect *unionRect, NSUInteger *count) {
    if (!parent || depth > 5) return;
    for (CALayer *sub in parent.sublayers) {
        if (sub.hidden || sub.opacity < 0.05) continue;
        if (sub.name && [sub.name hasPrefix:@"KyoSCGlass"]) continue;
        id del = sub.delegate;
        if (del && ([del isKindOfClass:[UIVisualEffectView class]] || [del isKindOfClass:[UIControl class]])) continue;
        const char *lcls = class_getName(object_getClass(sub));
        CGRect f = [sub convertRect:sub.bounds toLayer:navRoot];
        if (lcls && strstr(lcls, "ImageLayer") != NULL &&
            f.origin.x > hostW * 0.65 &&
            f.size.width >= 14.0 && f.size.width <= 36.0 &&
            f.size.height >= 14.0 && f.size.height <= 36.0) {
            *unionRect = CGRectIsNull(*unionRect) ? f : CGRectUnion(*unionRect, f);
            (*count)++;
            if (sub.zPosition < 2.0) sub.zPosition = 2.0;
            continue;
        }
        if (sub.sublayers.count > 0 && f.size.height <= 140.0) {
            KyoSCFindTrailingIconsRecursive(sub, navRoot, hostW, depth + 1, unionRect, count);
        }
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
        } else if (strstr(lcls, "ImageLayer") == NULL &&
                   f.origin.x > hostW * 0.55 &&
                   f.size.width >= 28.0 && f.size.width <= 48.0 &&
                   f.size.height >= 28.0 && f.size.height <= 48.0 &&
                   sub.cornerRadius >= 12.0) {
            // Strip SoundCloud's opaque dark circular backdrop so only our Liquid Glass circle sits behind the icon.
            sub.backgroundColor = NULL;
            sub.borderWidth = 0.0;
        }
    }
    KyoSCFindTrailingIconsRecursive(navHost.layer, navHost.layer, hostW, 0, &trailingUnion, &trailingIconCount);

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
        if ([fallbackTitle isEqualToString:@"Home"] && !CGRectIsEmpty(avatarRect)) {
            CGFloat studioMaxX = 0.0;
            for (CALayer *sub in navHost.layer.sublayers) {
                if (sub.hidden || sub.opacity < 0.05) continue;
                if (sub == titleLbl.layer || (existingPill && sub == existingPill.layer)) continue;
                if (KyoSCIsInjectedGlassLayer(sub, navHost)) continue;
                CGRect f = sub.frame;
                if (f.size.width >= 36.0 && f.size.width <= 180.0 &&
                    f.size.height >= 24.0 && f.size.height <= 46.0 &&
                    CGRectGetMinX(f) >= CGRectGetMaxX(avatarRect) - 4.0 &&
                    CGRectGetMaxX(f) <= hostW * 0.62 &&
                    fabs(CGRectGetMidY(f) - avatarMidY) <= 14.0) {
                    studioMaxX = MAX(studioMaxX, CGRectGetMaxX(f));
                }
            }
            if (studioMaxX > 0.0) {
                titleX = MAX(titleX, studioMaxX + 12.0);
            }
        }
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

    // Native Liquid Glass capsule behind navbar Search bar (e.g. "Search 10 tracks" on Your likes)
    CALayer *navSearchPill = nil;
    for (CALayer *sub in navHost.layer.sublayers) {
        if (sub.hidden || sub.opacity < 0.05) continue;
        if (existingPill && sub == existingPill.layer) continue;
        const char *lcls = class_getName(object_getClass(sub));
        if (lcls && (strstr(lcls, "ImageLayer") != NULL || strstr(lcls, "DrawingLayer") != NULL)) continue;
        CGRect f = sub.frame;
        if (f.size.width >= 160.0 && f.size.width <= 320.0 && f.size.height >= 30.0 && f.size.height <= 46.0 &&
            sub.cornerRadius >= f.size.height * 0.35) {
            navSearchPill = sub;
            break;
        }
    }
    UIVisualEffectView *navSearchGlass = objc_getAssociatedObject(navHost, kKyoSCNavSearchGlassKey);
    if (navSearchPill && [KyoSCSettings glassEnabled]) {
        objc_setAssociatedObject(navSearchPill, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        navSearchPill.backgroundColor = NULL;
        navSearchPill.borderWidth = 0.0;
        if (!navSearchGlass) {
            navSearchGlass = KyoSCMakeNativeOverlayGlass([UIColor colorWithWhite:1.0 alpha:0.06], NO, YES);
            navSearchGlass.layer.zPosition = -1.0;
            objc_setAssociatedObject(navHost, kKyoSCNavSearchGlassKey, navSearchGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (navSearchGlass.superview != navHost) [navHost insertSubview:navSearchGlass atIndex:0];
        navSearchGlass.hidden = NO;
        if (!CGRectEqualToRect(navSearchGlass.frame, navSearchPill.frame)) {
            navSearchGlass.frame = navSearchPill.frame;
            KyoSCShapeGlass(navSearchGlass, navSearchPill.frame.size.height * 0.5, YES);
        }
        // Replace SoundCloud's flat 32x32 leading Back circle ({{16,65},{32,32}}) with the EXACT same
        // 40x40 native UIGlassEffect (white@0.06) used by Search and Filter!
        CGRect backIconRect = CGRectNull;
        for (CALayer *sub in navHost.layer.sublayers) {
            if (sub.hidden || sub.opacity < 0.05) continue;
            CGRect f = sub.frame;
            if (f.origin.x <= 26.0 && f.size.width >= 26.0 && f.size.width <= 42.0 &&
                fabs(f.size.width - f.size.height) <= 3.0 && sub.cornerRadius >= f.size.width * 0.40) {
                const char *lcls = class_getName(object_getClass(sub));
                if (lcls && strcmp(lcls, "CALayer") == 0) {
                    objc_setAssociatedObject(sub, kKyoSCReplacedByRealGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    sub.backgroundColor = NULL;
                    sub.borderWidth = 0.0;
                    backIconRect = f;
                    if (sub.sublayers.count > 0 && sub.zPosition < 2.0) sub.zPosition = 2.0;
                }
            }
        }
        UIVisualEffectView *backGlass = objc_getAssociatedObject(navHost, kKyoSCNavBackGlassKey);
        if (!CGRectIsNull(backIconRect)) {
            if (!backGlass) {
                backGlass = KyoSCMakeGlassView(20.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.06]);
                backGlass.userInteractionEnabled = NO;
                backGlass.layer.zPosition = -1.0;
                objc_setAssociatedObject(navHost, kKyoSCNavBackGlassKey, backGlass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (backGlass.superview != navHost) [navHost insertSubview:backGlass atIndex:0];
            backGlass.hidden = NO;
            CGFloat bh = 40.0;
            CGRect bf = CGRectMake(round(CGRectGetMidX(backIconRect) - bh * 0.5),
                                   round(CGRectGetMidY(navSearchPill.frame) - bh * 0.5),
                                   bh, bh);
            if (!CGRectEqualToRect(backGlass.frame, bf)) {
                backGlass.frame = bf;
                KyoSCShapeGlass(backGlass, bh * 0.5, YES);
            }
        } else if (backGlass) {
            backGlass.hidden = YES;
        }
        // Fallback: if trailing filter icon (≡) on Your likes wasn't matched recursively,
        // center its 40x40 native UIGlassEffect circle right in the gap to the right of the Search bar!
        if (!canPlaceGlass && (hostW - CGRectGetMaxX(navSearchPill.frame)) >= 44.0) {
            UIVisualEffectView *pill = existingPill;
            if (!pill) {
                pill = KyoSCMakeGlassView(20.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.06]);
                pill.userInteractionEnabled = NO;
                pill.layer.zPosition = -1.0;
                objc_setAssociatedObject(navHost, kKyoSCTabGlassPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (pill.superview != navHost) [navHost insertSubview:pill atIndex:0];
            pill.hidden = NO;
            CGFloat pillH = 40.0;
            CGFloat cx = (CGRectGetMaxX(navSearchPill.frame) + (hostW - 8.0)) * 0.5;
            CGFloat cy = CGRectGetMidY(navSearchPill.frame);
            CGRect pf = CGRectMake(round(cx - pillH * 0.5), round(cy - pillH * 0.5), pillH, pillH);
            if (!CGRectEqualToRect(pill.frame, pf)) {
                pill.frame = pf;
                KyoSCShapeGlass(pill, pillH * 0.5, YES);
            }
            static BOOL dumpedNavOnce = NO;
            if (!dumpedNavOnce) {
                dumpedNavOnce = YES;
                NSMutableString *nout = [NSMutableString stringWithFormat:@"navHost=%@ search=%@ gap=%.0f\n", NSStringFromCGRect(navHost.bounds), NSStringFromCGRect(navSearchPill.frame), hostW - CGRectGetMaxX(navSearchPill.frame)];
                for (CALayer *s in navHost.layer.sublayers) {
                    const char *sc = class_getName(object_getClass(s));
                    [nout appendFormat:@"  %@ %@ r=%.1f subs=%lu\n", sc ? @(sc) : @"?", NSStringFromCGRect(s.frame), s.cornerRadius, (unsigned long)s.sublayers.count];
                }
                NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
                if (docs) [nout writeToFile:[docs stringByAppendingPathComponent:@"kyosc_likes_nav.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
            }
        }
    } else if (navSearchGlass) {
        navSearchGlass.hidden = YES;
    }

    // 1-tap native Liquid Glass "KyoSC Settings" circle button on Library right beside the native gear icon!
    // Use plain UIControl + non-autoresizing UIGlassEffect (avoids CGRectZero FlexibleWidth doubling to 80x80!).
    UIControl *settingsBtn = objc_getAssociatedObject(navHost, kKyoSCLibrarySettingsBtnKey);
    if ([fallbackTitle isEqualToString:@"Library"]) {
        if (!settingsBtn) {
            settingsBtn = [[UIControl alloc] initWithFrame:CGRectMake(0.0, 0.0, 40.0, 40.0)];
            UIVisualEffectView *bg = KyoSCMakeGlassView(20.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.06]);
            bg.userInteractionEnabled = NO;
            bg.tag = 9921;
            bg.autoresizingMask = UIViewAutoresizingNone;
            bg.frame = CGRectMake(0.0, 0.0, 40.0, 40.0);
            [settingsBtn insertSubview:bg atIndex:0];

            UIImageSymbolConfiguration *ic = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightMedium];
            UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3" withConfiguration:ic]];
            icon.tintColor = [UIColor whiteColor];
            icon.contentMode = UIViewContentModeCenter;
            icon.userInteractionEnabled = NO;
            icon.tag = 9922;
            icon.frame = CGRectMake(0.0, 0.0, 40.0, 40.0);
            [settingsBtn addSubview:icon];

            settingsBtn.layer.zPosition = 10.0;
            [settingsBtn addAction:[UIAction actionWithHandler:^(UIAction *action) {
                [KyoSCSettings presentFromViewController:vc];
            }] forControlEvents:UIControlEventTouchUpInside];
            objc_setAssociatedObject(navHost, kKyoSCLibrarySettingsBtnKey, settingsBtn, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (settingsBtn.superview != navHost) [navHost addSubview:settingsBtn];
        [navHost bringSubviewToFront:settingsBtn];
        settingsBtn.hidden = NO;
        CGFloat btnY = CGRectIsEmpty(avatarRect) ? 55.0 : round(avatarMidY - 20.0);
        CGFloat rightGearLeft = CGRectIsNull(trailingUnion) ? (hostW - 56.0) : (CGRectGetMidX(trailingUnion) - 20.0);
        CGRect btnFrame = CGRectMake(round(rightGearLeft - 48.0), btnY, 40.0, 40.0);
        if (!CGRectEqualToRect(settingsBtn.frame, btnFrame)) {
            settingsBtn.frame = btnFrame;
        }
        UIView *bg = [settingsBtn viewWithTag:9921];
        if (bg) {
            bg.frame = settingsBtn.bounds;
            KyoSCShapeGlass(bg, 20.0, YES);
        }
        UIView *icon = [settingsBtn viewWithTag:9922];
        if (icon) icon.frame = settingsBtn.bounds;
    } else if (settingsBtn) {
        settingsBtn.hidden = YES;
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

static const void *kKyoSCLastLayoutTimeKey = &kKyoSCLastLayoutTimeKey;
static const void *kKyoSCLastSublayerCountKey = &kKyoSCLastSublayerCountKey;

static BOOL KyoSCIsEnclosingScrollViewScrolling(UIView *view) {
    UIView *v = view.superview;
    for (int i = 0; i < 6 && v; i++, v = v.superview) {
        if ([v isKindOfClass:[UIScrollView class]]) {
            UIScrollView *sv = (UIScrollView *)v;
            if (sv.isDragging || sv.isDecelerating || sv.isTracking) return YES;
        }
    }
    return NO;
}

%group ChromaPlatformContainerHooks
%hook _TtCC7SwiftUI17HostingScrollView22PlatformGroupContainer

- (void)layoutSubviews {
    %orig;
    UIView *selfView = (UIView *)self;
    if (!selfView.window || ![KyoSCSettings glassEnabled]) return;
    NSNumber *role = objc_getAssociatedObject(selfView, kKyoSCContainerRoleKey);
    if (!role) return;

    // Never run expensive layer-tree glass sweeps on every scroll frame (critical in Low Power Mode).
    NSUInteger subCount = selfView.layer.sublayers.count;
    NSNumber *lastCount = objc_getAssociatedObject(selfView, kKyoSCLastSublayerCountKey);
    CFTimeInterval now = CACurrentMediaTime();
    NSNumber *lastTime = objc_getAssociatedObject(selfView, kKyoSCLastLayoutTimeKey);
    BOOL lowPower = [NSProcessInfo processInfo].lowPowerModeEnabled;
    CFTimeInterval minInterval = lowPower ? 0.45 : 0.20;
    BOOL scrolling = KyoSCIsEnclosingScrollViewScrolling(selfView);
    if (scrolling && lastTime && (now - lastTime.doubleValue) < (lowPower ? 0.60 : 0.30)) {
        return;
    }
    if (lastCount && lastCount.unsignedIntegerValue == subCount && lastTime && (now - lastTime.doubleValue) < minInterval) {
        return;
    }
    objc_setAssociatedObject(selfView, kKyoSCLastLayoutTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(selfView, kKyoSCLastSublayerCountKey, @(subCount), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (role.integerValue == 1) {
        KyoSCApplyHeroActionRowGlassToContainer(selfView);
        KyoSCApplyHorizontalChipGlassInTree(selfView, 0);
    } else if (role.integerValue == 2) {
        KyoSCApplyHomeGlassToContainer(selfView);
    } else if (role.integerValue == 3) {
        KyoSCApplyLibraryGlassToContainer(selfView);
    }
    [CATransaction commit];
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
        CFTimeInterval now = CACurrentMediaTime();
        NSNumber *lastVC = objc_getAssociatedObject(self, kKyoSCLastLayoutTimeKey);
        CFTimeInterval minGap = [NSProcessInfo processInfo].lowPowerModeEnabled ? 0.30 : 0.12;
        if (lastVC && (now - lastVC.doubleValue) < minGap) {
            return;
        }
        objc_setAssociatedObject(self, kKyoSCLastLayoutTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        KyoSCApplyTabHeaderGlass(self, title);
        if ([title isEqualToString:@"Home"]) {
            KyoSCApplyHomeGlass(self);
        } else if ([title isEqualToString:@"Library"]) {
            KyoSCApplyLibraryGlass(self);
        } else if (isPushed || strstr(cname, "Playlist") != NULL || strstr(cname, "Detail") != NULL ||
                   strstr(cname, "Album") != NULL || strstr(cname, "LikedTracks") != NULL) {
            KyoSCApplyHeroActionRowGlass(self);
        }
        [CATransaction commit];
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
