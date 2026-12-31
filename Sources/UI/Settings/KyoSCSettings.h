#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const KyoSCSettingsDidChangeNotification;
FOUNDATION_EXPORT NSString * const KyoSCVersion;

FOUNDATION_EXPORT NSString * const KyoSCKeyGlassEnabled;
FOUNDATION_EXPORT NSString * const KyoSCKeyHomeGlassEnabled;
FOUNDATION_EXPORT NSString * const KyoSCKeyLibraryGlassEnabled;
FOUNDATION_EXPORT NSString * const KyoSCKeyHideUpsells;
FOUNDATION_EXPORT NSString * const KyoSCKeyShowExplicitBadge;

@interface KyoSCSettings : NSObject
+ (BOOL)glassEnabled;
+ (BOOL)homeGlassEnabled;
+ (BOOL)libraryGlassEnabled;
+ (BOOL)hideUpsells;
+ (BOOL)showExplicitBadge;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;
+ (void)presentFromViewController:(nullable UIViewController *)presenter;
@end

@interface KyoSCSettingsViewController : UIViewController
@end

NS_ASSUME_NONNULL_END
