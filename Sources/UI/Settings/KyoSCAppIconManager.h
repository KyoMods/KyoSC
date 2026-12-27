#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const KyoSCAppIconDidChangeNotification;

@interface KyoSCAppIconOption : NSObject
@property (nonatomic, copy, readonly, nullable) NSString *iconName; // nil for default SoundCloud icon
@property (nonatomic, copy, readonly) NSString *displayName;
@property (nonatomic, copy, readonly) NSString *subtitle;
@property (nonatomic, copy, readonly) NSString *bundleImageName;
@property (nonatomic, assign, readonly) BOOL isDefault;
@end

@interface KyoSCAppIconManager : NSObject
+ (NSArray<KyoSCAppIconOption *> *)kyocloudOptions;
+ (KyoSCAppIconOption *)defaultOption;
+ (NSArray<KyoSCAppIconOption *> *)allOptions;
+ (BOOL)supportsAlternateIcons;
+ (nullable NSString *)currentIconName;
+ (KyoSCAppIconOption *)currentOption;
+ (nullable UIImage *)previewImageForOption:(KyoSCAppIconOption *)option;
+ (void)applyOption:(KyoSCAppIconOption *)option completion:(void (^ _Nullable)(NSError * _Nullable error))completion;
@end

NS_ASSUME_NONNULL_END
