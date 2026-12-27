#import "KyoSCAppIconManager.h"

NSNotificationName const KyoSCAppIconDidChangeNotification = @"kyosc.appIcon.didChange";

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
    UIApplication *app = [UIApplication sharedApplication];
    if (!app.supportsAlternateIcons) {
        NSError *err = [NSError errorWithDomain:@"KyoSCAppIcon"
                                           code:1
                                       userInfo:@{NSLocalizedDescriptionKey: @"This device does not support alternate app icons."}];
        if (completion) completion(err);
        return;
    }
    NSString *target = option.isDefault ? nil : option.iconName;
    NSString *current = app.alternateIconName;
    if ((target == nil && current == nil) || (target != nil && [target isEqualToString:current])) {
        if (completion) completion(nil);
        return;
    }
    [app setAlternateIconName:target completionHandler:^(NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!error) {
                [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCAppIconDidChangeNotification object:nil];
            }
            if (completion) completion(error);
        });
    }];
}

@end
