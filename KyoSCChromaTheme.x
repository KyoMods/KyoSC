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
    if (sz.width < 56.0 || sz.width > 220.0 || sz.height < 56.0 || sz.height > 220.0) return;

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

    CGFloat radius = (sz.width >= 100.0) ? 10.0 : 6.0;
    layer.cornerRadius = radius;
    layer.cornerCurve = kCACornerCurveContinuous;
    layer.masksToBounds = YES;

    if (gKyoSCArtLogCount < 10 && sz.width >= 120.0) {
        gKyoSCArtLogCount++;
        CALayer *sup = layer.superlayer;
        os_log(OS_LOG_DEFAULT, "KyoSCArt ROUNDED[%d]: %{public}s sz=%.0fx%.0f -> r=%.1f sup=%.0fx%.0f supR=%.1f",
               gKyoSCArtLogCount, clsName ?: "?", sz.width, sz.height, radius,
               sup ? sup.bounds.size.width : 0.0, sup ? sup.bounds.size.height : 0.0, sup ? sup.cornerRadius : 0.0);
    }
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

static const void *kKyoSCTabTitleKey = &kKyoSCTabTitleKey;
static const void *kKyoSCTabGlassPillKey = &kKyoSCTabGlassPillKey;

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

static NSString * _Nullable KyoSCTabTitleForVCClass(const char *cname) {
    if (!cname) return nil;
    if (strstr(cname, "SDUIHomeHostingController") != NULL) return @"Home";
    if (strstr(cname, "FeedView") != NULL) return @"Feed";
    if (strstr(cname, "LibraryHostingController") != NULL) return @"Library";
    if (strstr(cname, "SearchView") != NULL) return @"Search";
    return nil;
}

static void KyoSCApplyTabHeaderGlass(UIViewController *vc, NSString *fallbackTitle) {
    UIView *root = vc.viewIfLoaded;
    if (!root || !root.window) return;
    UIView *navHost = KyoSCFindNavBarHostInView(root, 0);
    if (!navHost) return;

    // Ensure top bar wrapper is transparent so scrolling artwork refracts cleanly behind glass.
    navHost.backgroundColor = [UIColor clearColor];
    if (navHost.superview && navHost.superview.bounds.size.height < 160.0) {
        navHost.superview.backgroundColor = [UIColor clearColor];
    }

    CGFloat hostW = navHost.bounds.size.width;
    CGFloat midY = 75.0;
    CGRect avatarRect = CGRectZero;
    CGRect trailingUnion = CGRectNull;
    NSUInteger trailingCount = 0;
    BOOL hasCenterTextOrSearch = NO;

    for (CALayer *sub in navHost.layer.sublayers) {
        const char *lcls = class_getName(object_getClass(sub));
        if (!lcls || sub.hidden || sub.opacity < 0.05) continue;
        // Skip our own injected subviews.
        if (sub.delegate && strncmp(class_getName(object_getClass(sub.delegate)), "UI", 2) == 0 && sub.zPosition < 0) continue;

        CGRect f = sub.frame;
        if (strstr(lcls, "CGDrawingLayer") != NULL && f.origin.x < hostW * 0.72 && f.size.width > 24.0) {
            hasCenterTextOrSearch = YES;
        } else if (f.size.width >= 26.0 && f.size.width <= 44.0 && f.origin.x < 60.0 && f.size.height >= 26.0) {
            avatarRect = f;
            midY = CGRectGetMidY(f);
            if (sub.cornerRadius >= 12.0 && strstr(lcls, "ImageLayer") == NULL) {
                sub.borderWidth = 0.75;
                sub.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
            }
        } else if (f.origin.x > hostW * 0.55 && f.size.width >= 18.0 && f.size.width <= 40.0 && f.size.height >= 18.0 && f.size.height <= 40.0) {
            trailingUnion = CGRectIsNull(trailingUnion) ? f : CGRectUnion(trailingUnion, f);
            trailingCount++;
            if (CGRectIsEmpty(avatarRect)) {
                midY = CGRectGetMidY(f);
            }
        }
    }

    // Add Apple Music bold title only when SoundCloud isn't already drawing text/search there.
    UILabel *titleLbl = objc_getAssociatedObject(navHost, kKyoSCTabTitleKey);
    if (!hasCenterTextOrSearch && ![fallbackTitle isEqualToString:@"Search"]) {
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
        CGRect titleFrame = CGRectMake(titleX, round(midY - titleH * 0.5), titleW, titleH);
        if (!CGRectEqualToRect(titleLbl.frame, titleFrame)) {
            titleLbl.frame = titleFrame;
        }
    } else if (titleLbl) {
        titleLbl.hidden = YES;
    }

    // Shared Liquid Glass capsule (or circle for a single icon) behind trailing navbar icons.
    if (!CGRectIsNull(trailingUnion) && trailingCount > 0) {
        UIVisualEffectView *pill = objc_getAssociatedObject(navHost, kKyoSCTabGlassPillKey);
        if (!pill) {
            pill = KyoSCMakeGlassView(20.0, YES, YES, nil);
            pill.userInteractionEnabled = NO;
            pill.layer.zPosition = -1.0;
            objc_setAssociatedObject(navHost, kKyoSCTabGlassPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (pill.superview != navHost) {
            [navHost insertSubview:pill atIndex:0];
        }
        CGFloat pillH = 40.0;
        CGRect pillFrame;
        if (trailingCount == 1) {
            CGFloat cx = CGRectGetMidX(trailingUnion);
            pillFrame = CGRectMake(round(cx - pillH * 0.5), round(midY - pillH * 0.5), pillH, pillH);
        } else {
            CGFloat padX = 12.0;
            pillFrame = CGRectMake(floor(CGRectGetMinX(trailingUnion) - padX),
                                   round(midY - pillH * 0.5),
                                   ceil(CGRectGetWidth(trailingUnion) + padX * 2.0),
                                   pillH);
        }
        if (!CGRectEqualToRect(pill.frame, pillFrame)) {
            pill.frame = pillFrame;
            KyoSCShapeGlass(pill, pillH * 0.5, YES);
        }
    }
}

%group ChromaHomeHeaderHooks
%hook UIViewController

- (void)viewDidLayoutSubviews {
    %orig;
    const char *cname = class_getName(object_getClass(self));
    NSString *title = KyoSCTabTitleForVCClass(cname);
    if (title) {
        KyoSCApplyTabHeaderGlass(self, title);
    }
}

%end
%end

void KyoSCInitChromaTheme(void) {
    %init(ChromaAmoledHooks);
    %init(ChromaEdgeEffectHooks);
    %init(ChromaCleanChromeHooks);
    %init(ChromaHomeHeaderHooks);
    os_log(OS_LOG_DEFAULT, "KyoSC Chroma Theme initialized (AMOLED + SoftEdge + CleanChrome + TabGlassHeaders)");
}
