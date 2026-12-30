%config(generator=internal);

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCHooks.h"
#import "KyoSCSoundCloudPrivate.h"

#pragma mark - In-app promo / upsell banner hooks

%group UpsellInjectorHooks
%hook _TtC18SCStreamFoundation14UpsellInjector

- (NSArray *)injectUpsellWithItems:(NSArray *)items transformSubHighTier:(BOOL (^)(id))transform {
    return items ?: @[];
}

%end
%end

%group UpsellFrequencyHooks
%hook UpsellFrequencyManager

- (BOOL)shouldShowUpgrade {
    return NO;
}

%end
%end

%group UpsellManagerHooks
%hook _TtC10SoundCloud13UpsellManager

- (BOOL)shouldShowTabBarUpsell {
    return NO;
}

- (BOOL)shouldUpsell {
    return NO;
}

- (BOOL)shouldUpsellForPlaylist:(id)playlist {
    return NO;
}

- (BOOL)shouldUpsellForTrack:(id)track {
    return NO;
}

- (BOOL)shouldUpsellGoLite {
    return NO;
}

- (BOOL)shouldUpsellCreator {
    return NO;
}

- (BOOL)isEligibleForTrial {
    return NO;
}

- (NSString *)navBarUpsellTitle {
    return nil;
}

%end
%end

%group UpsellLauncherHooks
%hook _TtC10SoundCloud14UpsellLauncher

- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked UpsellLauncher launch");
    if (completion) completion();
}

- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated context:(NSInteger)context completion:(void (^)(void))completion {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked UpsellLauncher launch (context=%ld)", (long)context);
    if (completion) completion();
}

%end
%end

%group UpsellDeeplinkLauncherHooks
%hook _TtC10SoundCloud22UpsellDeeplinkLauncher

- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked UpsellDeeplinkLauncher launch");
    if (completion) completion();
}

%end
%end

%group GoOnboardingHooks
%hook _TtC10SoundCloud26GoOnboardingViewController

- (void)viewDidLoad {
    %orig;
    self.view.hidden = YES;
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    os_log(OS_LOG_DEFAULT, "KyoSC dismissing GoOnboardingViewController");
    dispatch_async(dispatch_get_main_queue(), ^{
        [self dismissViewControllerAnimated:NO completion:nil];
    });
}

%end
%end

%group SubscriptionOnboardingHooks
%hook SubscriptionOnboardingPresenter

- (void)presentViewWithIsShinyOnboardingActive:(BOOL)active {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked SubscriptionOnboardingPresenter");
}

%end
%end

%group SCAppIconHelperHooks
%hook _TtC12SCCollection13AppIconHelper

- (void)resetAppIconIfNeeded {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked AppIconHelper.resetAppIconIfNeeded");
}

- (void)resetAppIconIfPremium {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked AppIconHelper.resetAppIconIfPremium");
}

- (void)resetAppIcon {
    os_log(OS_LOG_DEFAULT, "KyoSC blocked AppIconHelper.resetAppIcon");
}

%end
%end

%group UpsellHostingDismissHooks
%hook UIViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    const char *cname = class_getName(object_getClass(self));
    if (cname && strstr(cname, "UpsellViewHostingController") != NULL) {
        os_log(OS_LOG_DEFAULT, "KyoSC dismissing %{public}s", cname);
        self.view.hidden = YES;
        if (self.presentingViewController) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self dismissViewControllerAnimated:NO completion:nil];
            });
        }
    }
}

%end
%end

void KyoSCInitUpsellHooks(void) {
    NSUInteger installed = 0;
    if (objc_getClass("_TtC18SCStreamFoundation14UpsellInjector")) { %init(UpsellInjectorHooks); installed++; }
    if (objc_getClass("UpsellFrequencyManager")) { %init(UpsellFrequencyHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud13UpsellManager")) { %init(UpsellManagerHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud14UpsellLauncher")) { %init(UpsellLauncherHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud22UpsellDeeplinkLauncher")) { %init(UpsellDeeplinkLauncherHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud26GoOnboardingViewController")) { %init(GoOnboardingHooks); installed++; }
    if (objc_getClass("SubscriptionOnboardingPresenter")) { %init(SubscriptionOnboardingHooks); installed++; }
    if (objc_getClass("_TtC12SCCollection13AppIconHelper")) { %init(SCAppIconHelperHooks); installed++; }
    if (objc_getClass("UIViewController")) { %init(UpsellHostingDismissHooks); installed++; }
    [[NSUserDefaults standardUserDefaults] setObject:[NSDate date] forKey:@"AppStartUpsellLastSeenDateKey"];
    os_log(OS_LOG_DEFAULT, "KyoSC upsell hooks initialized (installed=%{public}lu)", (unsigned long)installed);
}
