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
        opt = [[KyoSCAppIconOption alloc] initWithIconName:nil
                                               displayName:@"SoundCloud"
                                                  subtitle:@"Original app icon"
                                           bundleImageName:@"AppIcon60x60"
                                                 isDefault:YES];
    });
    return opt;
}

+ (NSArray<KyoSCAppIconOption *> *)kyocloudOptions {
    static NSArray<KyoSCAppIconOption *> *opts = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        opts = @[
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Classic"
                                             displayName:@"Classic"
                                                subtitle:@"Signature KyoCloud dark"
                                         bundleImageName:@"KyoCloud-Classic"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-OLED"
                                             displayName:@"OLED"
                                                subtitle:@"Pure black monochrome"
                                         bundleImageName:@"KyoCloud-OLED"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Sunset"
                                             displayName:@"Sunset"
                                                subtitle:@"Warm dusk gradient"
                                         bundleImageName:@"KyoCloud-Sunset"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Frost"
                                             displayName:@"Frost"
                                                subtitle:@"Crisp winter snowflakes"
                                         bundleImageName:@"KyoCloud-Frost"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Spring"
                                             displayName:@"Spring"
                                                subtitle:@"Soft sakura blossoms"
                                         bundleImageName:@"KyoCloud-Spring"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Summer"
                                             displayName:@"Summer"
                                                subtitle:@"Teal waves and sun"
                                         bundleImageName:@"KyoCloud-Summer"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Autumn"
                                             displayName:@"Autumn"
                                                subtitle:@"Amber falling leaves"
                                         bundleImageName:@"KyoCloud-Autumn"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Halloween"
                                             displayName:@"Halloween"
                                                subtitle:@"Spooky night edition"
                                         bundleImageName:@"KyoCloud-Halloween"
                                               isDefault:NO],
            [[KyoSCAppIconOption alloc] initWithIconName:@"KyoCloud-Christmas"
                                             displayName:@"Christmas"
                                                subtitle:@"Holiday snow edition"
                                         bundleImageName:@"KyoCloud-Christmas"
                                               isDefault:NO],
        ];
    });
    return opts;
}

+ (NSArray<KyoSCAppIconOption *> *)allOptions {
    NSMutableArray<KyoSCAppIconOption *> *all = [NSMutableArray arrayWithObject:[self defaultOption]];
    [all addObjectsFromArray:[self kyocloudOptions]];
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
        return [self defaultOption];
    }
    for (KyoSCAppIconOption *opt in [self kyocloudOptions]) {
        if ([opt.iconName isEqualToString:active]) {
            return opt;
        }
    }
    return [self defaultOption];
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
