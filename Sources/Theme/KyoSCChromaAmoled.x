%config(generator=internal);

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <math.h>
#import <string.h>
#import "KyoSCChromaTheme.h"
#import "KyoSCChromaInternal.h"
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

BOOL KyoSCIsBrightWhite(CGColorRef color) {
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

CGColorRef KyoSCGlassFillWhitePlay(void) {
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

static const char kKyoSCReplacedByRealGlassTag = 0;
const void * const kKyoSCReplacedByRealGlassKey = &kKyoSCReplacedByRealGlassTag;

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


void KyoSCInitChromaAmoledHooks(void) {
    %init(ChromaAmoledHooks);
    %init(ChromaEdgeEffectHooks);
    %init(ChromaCleanChromeHooks);
    if (objc_getClass("_TtC4SCUI28BottomSheetWrapperController")) {
        %init(ChromaBottomSheetGlassHooks);
    }
}

void KyoSCInitChromaTheme(void) {
    KyoSCInitChromaAmoledHooks();
    KyoSCInitChromaOverlayHooks();
    os_log(OS_LOG_DEFAULT, "KyoSC Chroma Theme initialized (AMOLED + LiquidGlass + Overlays)");
}
