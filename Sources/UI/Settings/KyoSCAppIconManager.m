#import "KyoSCAppIconManager.h"
#import <os/log.h>

NSNotificationName const KyoSCAppIconDidChangeNotification = @"kyosc.appIcon.didChange";

@interface KyoSCLSBundleProxyCompat : NSObject
+ (nullable instancetype)bundleProxyForCurrentProcess;
- (void)setAlternateIconName:(nullable NSString *)name withResult:(void (^)(BOOL success, NSError * _Nullable error))result;
@end

static BOOL gKyoSCHasAppliedIcon = NO;
static NSString * _Nullable gKyoSCAppliedIconName = nil;

static NSError *KyoSCFormatIconError(NSError *error, NSString *stage) {
    if (!error) {
        return [NSError errorWithDomain:@"KyoSCAppIcon"
                                   code:-1
                               userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"%@ failed without an error object.", stage]}];
    }
    NSMutableString *detail = [NSMutableString stringWithFormat:@"%@\n(%@ #%ld via %@)",
                               error.localizedDescription ?: @"Unknown error",
                               error.domain ?: @"unknown",
                               (long)error.code,
                               stage];
    NSDictionary *ui = error.userInfo;
    NSString *lsFn = ui[@"_LSFunction"];
    NSString *lsFile = ui[@"_LSFile"];
    id lsLine = ui[@"_LSLine"];
    if (lsFn.length || lsFile.length) {
        [detail appendFormat:@"\n%@ (%@:%@)", lsFn ?: @"", lsFile ?: @"", lsLine ?: @""];
    }
    NSError *underlying = ui[NSUnderlyingErrorKey];
    if ([underlying isKindOfClass:[NSError class]]) {
        [detail appendFormat:@"\nCause: %@ (%@ #%ld)",
         underlying.localizedDescription ?: @"", underlying.domain ?: @"", (long)underlying.code];
    }
    return [NSError errorWithDomain:error.domain ?: @"KyoSCAppIcon"
                               code:error.code
                           userInfo:@{NSLocalizedDescriptionKey: detail}];
}

static void KyoSCTryLSApplicationProxyIcon(NSString * _Nullable target,
                                           NSError * _Nullable publicError,
                                           void (^completion)(BOOL success, NSError * _Nullable error)) {
    Class lsProxyClass = NSClassFromString(@"LSApplicationProxy") ?: NSClassFromString(@"LSBundleProxy");
    if (!lsProxyClass || ![lsProxyClass respondsToSelector:@selector(bundleProxyForCurrentProcess)]) {
        os_log_error(OS_LOG_DEFAULT, "KyoSC icon fallback unavailable: LSApplicationProxy missing");
        completion(NO, KyoSCFormatIconError(publicError, @"UIApplication"));
        return;
    }
    KyoSCLSBundleProxyCompat *proxy = (KyoSCLSBundleProxyCompat *)[(Class)lsProxyClass bundleProxyForCurrentProcess];
    if (!proxy || ![proxy respondsToSelector:@selector(setAlternateIconName:withResult:)]) {
        os_log_error(OS_LOG_DEFAULT, "KyoSC icon fallback unavailable: proxy=%{public}@", proxy);
        completion(NO, KyoSCFormatIconError(publicError, @"UIApplication"));
        return;
    }
    os_log(OS_LOG_DEFAULT, "KyoSC trying LSApplicationProxy setAlternateIconName:%{public}@", target ?: @"<primary>");
    [proxy setAlternateIconName:target withResult:^(BOOL success, NSError * _Nullable proxyError) {
        if (success && !proxyError) {
            os_log(OS_LOG_DEFAULT, "KyoSC LSApplicationProxy icon switch succeeded: %{public}@", target ?: @"<primary>");
            completion(YES, nil);
            return;
        }
        os_log_error(OS_LOG_DEFAULT, "KyoSC LSApplicationProxy icon switch failed: %{public}@ (%{public}@ #%ld, info=%{public}@)",
                     proxyError.localizedDescription, proxyError.domain, (long)proxyError.code, proxyError.userInfo);
        NSError *chosen = proxyError ?: publicError;
        completion(NO, KyoSCFormatIconError(chosen, @"LSApplicationProxy"));
    }];
}

@interface KyoSCAppIconOption ()
- (instancetype)initWithIconName:(nullable NSString *)iconName
                     displayName:(NSString *)displayName
                        subtitle:(NSString *)subtitle
                 bundleImageName:(NSString *)bundleImageName
                       isDefault:(BOOL)isDefault;
@end

@implementation KyoSCAppIconOption

- (instancetype)initWithIconName:(nullable NSString *)iconName
                     displayName:(NSString *)displayName
                        subtitle:(NSString *)subtitle
                 bundleImageName:(NSString *)bundleImageName
                       isDefault:(BOOL)isDefault {
    self = [super init];
    if (self) {
        _iconName = [iconName copy];
        _displayName = [displayName copy];
        _subtitle = [subtitle copy];
        _bundleImageName = [bundleImageName copy];
        _isDefault = isDefault;
    }
    return self;
}

@end

@implementation KyoSCAppIconManager

+ (KyoSCAppIconOption *)defaultOption {
    static KyoSCAppIconOption *opt = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        opt = [[KyoSCAppIconOption alloc] initWithIconName:@"SoundCloudOriginal"
                                               displayName:@"SoundCloud"
                                                  subtitle:@"Original app icon"
                                           bundleImageName:@"SoundCloudOriginal60x60"
                                                 isDefault:NO];
    });
    return opt;
}

+ (NSArray<KyoSCAppIconOption *> *)kyocloudOptions {
    static NSArray<KyoSCAppIconOption *> *opts = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        opts = @[
            [[KyoSCAppIconOption alloc] initWithIconName:nil
                                             displayName:@"Classic"
                                                subtitle:@"Signature KyoCloud dark"
                                         bundleImageName:@"KyoCloudPrimary60x60"
                                               isDefault:YES],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudOLED"
                                             displayName:@"OLED"
                                                subtitle:@"Pure black monochrome"
                                         bundleImageName:@"KyoCloudOLED60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudSunset"
                                             displayName:@"Sunset"
                                                subtitle:@"Warm dusk gradient"
                                         bundleImageName:@"KyoCloudSunset60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudFrost"
                                             displayName:@"Frost"
                                                subtitle:@"Crisp winter snowflakes"
                                         bundleImageName:@"KyoCloudFrost60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudSpring"
                                             displayName:@"Spring"
                                                subtitle:@"Soft sakura blossoms"
                                         bundleImageName:@"KyoCloudSpring60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudSummer"
                                             displayName:@"Summer"
                                                subtitle:@"Teal waves and sun"
                                         bundleImageName:@"KyoCloudSummer60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudAutumn"
                                             displayName:@"Autumn"
                                                subtitle:@"Amber falling leaves"
                                         bundleImageName:@"KyoCloudAutumn60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudHalloween"
                                             displayName:@"Halloween"
                                                subtitle:@"Spooky night edition"
                                         bundleImageName:@"KyoCloudHalloween60x60"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloudChristmas"
                                             displayName:@"Christmas"
                                                subtitle:@"Holiday snow edition"
                                         bundleImageName:@"KyoCloudChristmas60x60"
                                               isDefault:NO],
        ];
    });
    return opts;
}

+ (NSArray<KyoSCAppIconOption *> *)allOptions {
    NSMutableArray<KyoSCAppIconOption *> *all = [NSMutableArray arrayWithArray:[self kyocloudOptions]];
    [all addObject:[self defaultOption]];
    return all;
}

+ (BOOL)supportsAlternateIcons {
    return [UIApplication sharedApplication].supportsAlternateIcons;
}

+ (nullable NSString *)currentIconName {
    if (gKyoSCHasAppliedIcon) {
        return gKyoSCAppliedIconName;
    }
    return [UIApplication sharedApplication].alternateIconName;
}

+ (KyoSCAppIconOption *)currentOption {
    NSString *active = [self currentIconName];
    if (!active.length) {
        return [self kyocloudOptions].firstObject; // Classic primary icon
    }
    for (KyoSCAppIconOption *opt in [self allOptions]) {
        if (opt.iconName && [opt.iconName isEqualToString:active]) {
            return opt;
        }
    }
    return [self kyocloudOptions].firstObject;
}

+ (nullable UIImage *)previewImageForOption:(KyoSCAppIconOption *)option {
    if (!option) return nil;
    NSBundle *bundle = [NSBundle mainBundle];
    NSString *name = option.bundleImageName;
    // Prefer explicit @3x / @2x loose PNGs in the app bundle so thumbnails are always razor-sharp.
    NSArray<NSString *> *candidates = @[
        [name stringByAppendingString:@"@3x"],
        [name stringByAppendingString:@"@2x"],
        [name stringByAppendingString:@"@2x~ipad"],
        name,
    ];
    for (NSString *res in candidates) {
        NSString *path = [bundle pathForResource:res ofType:@"png"];
        if (path.length) {
            UIImage *img = [UIImage imageWithContentsOfFile:path];
            if (img) return img;
        }
    }
    return [UIImage imageNamed:name inBundle:bundle compatibleWithTraitCollection:nil];
}

+ (void)applyOption:(KyoSCAppIconOption *)option completion:(void (^ _Nullable)(NSError * _Nullable error))completion {
    dispatch_block_t work = ^{
        UIApplication *app = [UIApplication sharedApplication];
        if (!app.supportsAlternateIcons) {
            NSError *err = [NSError errorWithDomain:@"KyoSCAppIcon"
                                               code:1
                                           userInfo:@{NSLocalizedDescriptionKey: @"This device does not support alternate app icons."}];
            if (completion) completion(err);
            return;
        }
        NSString *target = option.isDefault ? nil : option.iconName;
        NSString *current = [self currentIconName];
        if ((target == nil && current == nil) || (target != nil && [target isEqualToString:current])) {
            if (completion) completion(nil);
            return;
        }

        void (^finish)(BOOL, NSError * _Nullable) = ^(BOOL ok, NSError * _Nullable finalError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok && !finalError) {
                    gKyoSCHasAppliedIcon = YES;
                    gKyoSCAppliedIconName = [target copy];
                    [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCAppIconDidChangeNotification object:nil];
                }
                if (completion) completion(ok ? nil : finalError);
            });
        };

        os_log(OS_LOG_DEFAULT, "KyoSC setAlternateIconName:%{public}@ (current=%{public}@, sys=%{public}@, state=%ld)",
               target ?: @"<primary>", current ?: @"<primary>", app.alternateIconName ?: @"<primary>", (long)app.applicationState);

        [app setAlternateIconName:target completionHandler:^(NSError * _Nullable error) {
            if (!error) {
                os_log(OS_LOG_DEFAULT, "KyoSC UIApplication icon switch succeeded: %{public}@", target ?: @"<primary>");
                finish(YES, nil);
                return;
            }
            os_log_error(OS_LOG_DEFAULT, "KyoSC UIApplication icon switch failed: %{public}@ (%{public}@ #%ld, info=%{public}@)",
                         error.localizedDescription, error.domain, (long)error.code, error.userInfo);
            // Fallback directly to LSApplicationProxy to bypass LSIconAlertManager EAGAIN (#35)
            // and stuck confirmation alert tokens on iOS 26/27.
            KyoSCTryLSApplicationProxyIcon(target, error, ^(BOOL ok, NSError * _Nullable proxyErr) {
                finish(ok, proxyErr);
            });
        }];
    };
    if ([NSThread isMainThread]) {
        work();
    } else {
        dispatch_async(dispatch_get_main_queue(), work);
    }
}

@end
