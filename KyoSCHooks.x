%config(generator=internal);

#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCHooks.h"

#pragma mark - SoundCloud 9.3.0 forward declarations

@interface _TtC10SoundCloud19AdsRequestPermitter : NSObject
- (BOOL)shouldRequestAds;
@end

@interface _TtC10SoundCloud27StartupDisplayAdInitializer : NSObject
- (void)executeWithCompletionBlock:(void (^)(void))completion;
@end

@interface AdPlayQueueManager : NSObject
- (BOOL)isQueueStartAdEligibleForItem:(id)item interaction:(NSUInteger)interaction taggingContext:(id)context;
- (BOOL)shouldShowQueueStartVideoAdForItem:(id)item interaction:(NSUInteger)interaction taggingContext:(id)context;
- (BOOL)isTrackEligibleToServeAd:(id)track for:(NSInteger)arg;
- (BOOL)shouldFetchQueueStartVideoAd:(NSUInteger)arg;
- (BOOL)isPlaylistSponsoredFor:(id)playlist;
- (id)queueStartVideoAdForItem:(id)item interaction:(NSUInteger)interaction withTaggingContext:(id)context;
- (void)fetchAdsForItemAfter:(id)item;
- (void)fetchAdsForTrack:(id)track;
- (void)startObservingForErrorAdIfRequiredWithTrack:(id)track;
@end

@interface _TtC3Ads16AdSelectionLogic : NSObject
- (id)adForTrack:(id)track;
- (id)errorAdFor:(id)track;
- (id)playableAdForTrack:(id)track;
@end

@interface _TtC3Ads19PlayQueueAdsAdTimer : NSObject
- (BOOL)isAdTimerActive;
- (void)startTimerForAd:(id)ad track:(id)track;
- (void)startDefaultAdTimer;
@end

@interface _TtC3Ads22QueueStartAdRepository : NSObject
- (BOOL)isStorageEmpty;
@end

@interface _TtC3Ads24ErrorAdPlayQueueObserver : NSObject
- (void)startObservingFor:(id)track at:(NSInteger)index;
@end

@interface _TtC3Ads28AdPlayQueueObservationBridge : NSObject
- (void)startObservingFor:(id)track at:(NSInteger)index;
@end

@interface _TtC10SoundCloud20PromotedTrackChecker : NSObject
- (BOOL)isPromotedTrackFor:(id)track with:(id)context;
@end

@interface _TtC3Ads34HtmlAudioCompanionAdViewController : UIViewController
@end

@interface _TtC3Ads30DisplayAdBannerFeatureProvider : NSObject
- (BOOL)canRequestAdBanner;
@end

@interface _TtC3Ads26DisplayAdBannerViewFactory : NSObject
- (UIView *)makeUIViewFor:(NSInteger)placement at:(NSInteger)source playlistUrn:(NSString *)playlistUrn;
@end

@interface _TtC3Ads29DisplayAdInterstitialProvider : NSObject
- (BOOL)canRequestCustomNativeAd;
- (BOOL)canRequestNativeAd;
- (BOOL)canRequestMultiformatAd;
- (BOOL)canRequestStandardInterstitialAd;
@end

@interface _TtC3Ads41DisplayAdInterstitialForceTestingProvider : NSObject
- (BOOL)canRequestCustomNativeAd;
- (BOOL)canRequestNativeAd;
- (BOOL)canRequestMultiformatAd;
- (BOOL)canRequestStandardInterstitialAd;
@end

@interface _TtC3Ads20DisplayAdConfigStore : NSObject
- (BOOL)isCustomInterstitialAdEnabled;
- (BOOL)isNativeInterstitialAdEnabled;
- (BOOL)isMultiFormatInterstitialAdEnabled;
- (BOOL)isStandardInterstitialAdEnabled;
- (BOOL)isLongFormEnabledForQueueStart;
- (BOOL)isLongFormEnabledForMidQueue;
- (BOOL)isPlaylistSponsoredWithPlaylistUrn:(NSString *)playlistUrn;
@end

@interface TrackPlayerViewController : UIViewController
@property (nonatomic, weak) UIView *adBannerViewContainer;
@property (nonatomic, weak) NSLayoutConstraint *adBannerViewContainerHeightConstraint;
@property (nonatomic, weak) NSLayoutConstraint *adBannerViewContainerBottomMarginConstraint;
- (void)setupAdBanner;
- (void)showAdBannerInContainer:(id)banner;
- (void)hideAdBannerViewContainer;
@end

@interface _TtC4Tude12BannerAdView : UIView
- (void)load:(id)request;
@end

@interface _TtC4Tude14InterstitialAd : NSObject
- (void)load:(id)request;
- (void)preload:(id)completion;
@end

@interface _TtC10Middleware36SponsoredPlaylistsExperimentProvider : NSObject
- (BOOL)isEnabled;
@end

@interface _TtC18SCStreamFoundation14UpsellInjector : NSObject
- (NSArray *)injectUpsellWithItems:(NSArray *)items transformSubHighTier:(BOOL (^)(id))transform;
@end

@interface UpsellFrequencyManager : NSObject
- (BOOL)shouldShowUpgrade;
@end

@interface _TtC10SoundCloud13UpsellManager : NSObject
- (BOOL)shouldShowTabBarUpsell;
- (BOOL)shouldUpsell;
- (BOOL)shouldUpsellForPlaylist:(id)playlist;
- (BOOL)shouldUpsellForTrack:(id)track;
- (BOOL)shouldUpsellGoLite;
- (BOOL)shouldUpsellCreator;
- (BOOL)isEligibleForTrial;
- (NSString *)navBarUpsellTitle;
@end

@interface _TtC10SoundCloud14UpsellLauncher : NSObject
- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion;
- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated context:(NSInteger)context completion:(void (^)(void))completion;
@end

@interface _TtC10SoundCloud22UpsellDeeplinkLauncher : NSObject
- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion;
@end

@interface _TtC10SoundCloud26GoOnboardingViewController : UIViewController
@end

@interface SubscriptionOnboardingPresenter : NSObject
- (void)presentViewWithIsShinyOnboardingActive:(BOOL)active;
@end

static void KyoSCCollapsePlayerBanner(TrackPlayerViewController *controller) {
    [controller hideAdBannerViewContainer];
    if (controller.adBannerViewContainer) {
        controller.adBannerViewContainer.hidden = YES;
    }
    if (controller.adBannerViewContainerHeightConstraint) {
        controller.adBannerViewContainerHeightConstraint.constant = 0.0;
    }
    if (controller.adBannerViewContainerBottomMarginConstraint) {
        controller.adBannerViewContainerBottomMarginConstraint.constant = 0.0;
    }
}

@interface _TtC12SCFoundation8Keychain : NSObject
- (BOOL)hasCredential;
- (id)credential;
- (BOOL)storeWithCredentials:(id)credentials error:(NSError **)error;
- (BOOL)deleteCredentialsAndReturnError:(NSError **)error;
- (id)refreshToken;
- (BOOL)storeWithRefreshToken:(id)token error:(NSError **)error;
- (id)tokenExpirationDate;
- (BOOL)storeWithTokenExpirationDate:(id)date error:(NSError **)error;
- (id)deviceId;
- (BOOL)deleteDeviceIdAndReturnError:(NSError **)error;
- (BOOL)storeWithDeviceIdentifier:(id)identifier error:(NSError **)error;
- (id)cryptoKey;
- (BOOL)storeWithCryptoKey:(id)key error:(NSError **)error;
- (id)cryptoIV;
- (void)setCryptoIV:(id)iv;
- (id)appleUserId;
- (id)racCredential;
- (id)racCryptoKey;
- (id)racStoreWithCredentials:(id)credentials;
- (id)racStoreWithCryptoKey:(id)key;
@end

@interface KeyMinister : NSObject
- (id)initWithKeychain:(id)keychain;
- (id)initWithKeychain:(id)keychain crypto:(id)crypto cryptoHelper:(id)cryptoHelper;
@end

static const char *KyoSCAppIdentifierUTF8(void) {
    static const char *cached = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *provPath = [[NSBundle mainBundle] pathForResource:@"embedded" ofType:@"mobileprovision"];
        NSData *provData = provPath ? [NSData dataWithContentsOfFile:provPath] : nil;
        if (!provData) {
            return;
        }
        NSData *startTag = [@"<plist" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *endTag = [@"</plist>" dataUsingEncoding:NSUTF8StringEncoding];
        NSRange startRange = [provData rangeOfData:startTag options:0 range:NSMakeRange(0, provData.length)];
        if (startRange.location == NSNotFound) {
            return;
        }
        NSRange searchRange = NSMakeRange(startRange.location, provData.length - startRange.location);
        NSRange endRange = [provData rangeOfData:endTag options:0 range:searchRange];
        if (endRange.location == NSNotFound) {
            return;
        }
        NSUInteger plistLen = (endRange.location + endRange.length) - startRange.location;
        NSData *plistData = [provData subdataWithRange:NSMakeRange(startRange.location, plistLen)];
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:plistData options:NSPropertyListImmutable format:NULL error:nil];
        if (![plist isKindOfClass:[NSDictionary class]]) {
            return;
        }
        NSDictionary *entitlements = plist[@"Entitlements"];
        NSString *appID = [entitlements isKindOfClass:[NSDictionary class]] ? entitlements[@"application-identifier"] : nil;
        if ([appID isKindOfClass:[NSString class]] && appID.length > 15 && appID.length < 200) {
            cached = strdup(appID.UTF8String);
        }
    });
    return cached;
}

static void KyoSCRemapSCKeychainGroup(id keychain) {
    if (!keychain) {
        return;
    }
    static const char *kOriginalGroup = "group.com.soundcloud.ios";
    const char *appID = KyoSCAppIdentifierUTF8();
    if (!appID) {
        return;
    }
    Class cls = object_getClass(keychain);
    Ivar ivar = class_getInstanceVariable(cls, "keychainGroup");
    if (!ivar) {
        return;
    }
    uint64_t *slot = (uint64_t *)((uint8_t *)(__bridge void *)keychain + ivar_getOffset(ivar));
    uint64_t w0 = slot[0];
    uint64_t w1 = slot[1];
    // Already remapped to this process's own application-identifier.
    uint64_t expectedW0 = 0xD000000000000000ULL | (uint64_t)strlen(appID);
    uint64_t expectedW1 = 0x8000000000000000ULL | ((uintptr_t)appID - 32);
    if (w0 == expectedW0 && w1 == expectedW1) {
        return;
    }
    // Only replace the vendor's non-small UTF-8 string "group.com.soundcloud.ios".
    BOOL matchesVendor = NO;
    size_t len = (size_t)(w0 & 0x0000FFFFFFFFFFFFULL);
    if ((w0 >> 48) == 0xD000 && len == strlen(kOriginalGroup) && (w1 & 0x8000000000000000ULL)) {
        const char *strPtr = (const char *)((w1 & 0x7FFFFFFFFFFFFFFFULL) + 32);
        if (memcmp(strPtr, kOriginalGroup, len) == 0) {
            matchesVendor = YES;
        }
    }
    if (!matchesVendor) {
        os_log(OS_LOG_DEFAULT, "KyoSC keychainGroup unchanged (w0=0x%llx, len=%lu)", (unsigned long long)w0, (unsigned long)len);
        return;
    }
    // Point Swift.String to this app's own entitled application-identifier (immortal UTF-8 storage).
    slot[0] = expectedW0;
    slot[1] = expectedW1;
    os_log(OS_LOG_DEFAULT, "KyoSC remapped keychainGroup to %{public}s", appID);
    // Clear any lazily cached query dictionaries so they rebuild with the updated group.
    static const char *const kQueryIvars[] = {
        "$__lazy_storage_$_genericPasswordQueryBase",
        "$__lazy_storage_$_credentialsQuery",
        "$__lazy_storage_$_itemsQuery",
        "$__lazy_storage_$_refreshTokenQuery",
        "$__lazy_storage_$_tokenExpirationQuery",
        "$__lazy_storage_$_deviceIdQuery",
        "$__lazy_storage_$_appleUserIdQuery",
        "$__lazy_storage_$_cryptoIVQuery",
        "$__lazy_storage_$_cryptoKeyLegacyFindQuery",
        "$__lazy_storage_$_cryptoKeyFindQuery",
        "$__lazy_storage_$_cryptoKeyUpdateQuery",
    };
    for (size_t i = 0; i < sizeof(kQueryIvars) / sizeof(kQueryIvars[0]); i++) {
        Ivar qIvar = class_getInstanceVariable(cls, kQueryIvars[i]);
        if (!qIvar) {
            continue;
        }
        ptrdiff_t qOff = ivar_getOffset(qIvar);
        uint8_t *base = (uint8_t *)(__bridge void *)keychain + qOff;
        void **ptr = (void **)base;
        if (*ptr) {
            *ptr = NULL;
        }
    }
}

#pragma mark - Sideload App Group container fallback

%group AppGroupFallbackHooks
%hook NSFileManager

- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier {
    NSURL *url = %orig;
    if (url || !groupIdentifier.length) {
        return url;
    }
    if (![groupIdentifier hasPrefix:@"group.com.soundcloud"] ||
        [groupIdentifier containsString:@"/"] ||
        [groupIdentifier containsString:@".."]) {
        return nil;
    }
    NSURL *appSupport = [[self URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
    if (!appSupport) {
        return nil;
    }
    NSURL *fallback = [[appSupport URLByAppendingPathComponent:@"KyoSCAppGroups" isDirectory:YES]
                       URLByAppendingPathComponent:groupIdentifier isDirectory:YES];
    NSError *error = nil;
    if (![self createDirectoryAtURL:fallback withIntermediateDirectories:YES attributes:nil error:&error]) {
        os_log(OS_LOG_DEFAULT, "KyoSC failed to create App Group fallback dir for %{public}@: %{public}@", groupIdentifier, error);
        return nil;
    }
    return fallback;
}

%end
%end

%group CoreDataStoreFallbackHooks
%hook NSPersistentStoreCoordinator

- (NSPersistentStore *)addPersistentStoreWithType:(NSString *)storeType
                                    configuration:(NSString *)configuration
                                              URL:(NSURL *)storeURL
                                          options:(NSDictionary *)options
                                            error:(NSError **)error {
    NSString *path = storeURL.path;
    if (path && [path containsString:@"/KyoSCAppGroups/group.com.soundcloud.ios/"]) {
        // When re-signed with a different bundle ID, SCData misidentifies the main app
        // as an extension and opens store.sqlite read-only without automatic migration.
        NSMutableDictionary *mutableOptions = options ? [options mutableCopy] : [NSMutableDictionary dictionary];
        mutableOptions[NSReadOnlyPersistentStoreOption] = @NO;
        mutableOptions[NSMigratePersistentStoresAutomaticallyOption] = @YES;
        mutableOptions[NSInferMappingModelAutomaticallyOption] = @YES;
        return %orig(storeType, configuration, storeURL, mutableOptions, error);
    }
    return %orig;
}

%end
%end

%group SCKeychainGroupHooks
%hook KeyMinister

- (id)initWithKeychain:(id)keychain {
    KyoSCRemapSCKeychainGroup(keychain);
    return %orig;
}

- (id)initWithKeychain:(id)keychain crypto:(id)crypto cryptoHelper:(id)cryptoHelper {
    KyoSCRemapSCKeychainGroup(keychain);
    return %orig;
}

%end

%hook _TtC12SCFoundation8Keychain

- (BOOL)hasCredential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)credential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithCredentials:(id)credentials error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)deleteCredentialsAndReturnError:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)refreshToken {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithRefreshToken:(id)token error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)tokenExpirationDate {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithTokenExpirationDate:(id)date error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)deviceId {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)deleteDeviceIdAndReturnError:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithDeviceIdentifier:(id)identifier error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)cryptoKey {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithCryptoKey:(id)key error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)cryptoIV {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (void)setCryptoIV:(id)iv {
    KyoSCRemapSCKeychainGroup(self);
    %orig;
}

- (id)appleUserId {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racCredential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racCryptoKey {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racStoreWithCredentials:(id)credentials {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racStoreWithCryptoKey:(id)key {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

%end
%end

#pragma mark - Player audio/video/companion ad hooks

%group AdsRequestPermitterHooks
%hook _TtC10SoundCloud19AdsRequestPermitter

- (BOOL)shouldRequestAds {
    return NO;
}

%end
%end

%group StartupDisplayAdHooks
%hook _TtC10SoundCloud27StartupDisplayAdInitializer

- (void)executeWithCompletionBlock:(void (^)(void))completion {
    if (completion) {
        completion();
    }
}

%end
%end

%group AdPlayQueueManagerHooks
%hook AdPlayQueueManager

- (BOOL)isQueueStartAdEligibleForItem:(id)item interaction:(NSUInteger)interaction taggingContext:(id)context {
    return NO;
}

- (BOOL)shouldShowQueueStartVideoAdForItem:(id)item interaction:(NSUInteger)interaction taggingContext:(id)context {
    return NO;
}

- (BOOL)isTrackEligibleToServeAd:(id)track for:(NSInteger)arg {
    return NO;
}

- (BOOL)shouldFetchQueueStartVideoAd:(NSUInteger)arg {
    return NO;
}

- (BOOL)isPlaylistSponsoredFor:(id)playlist {
    return NO;
}

- (id)queueStartVideoAdForItem:(id)item interaction:(NSUInteger)interaction withTaggingContext:(id)context {
    return nil;
}

- (void)fetchAdsForItemAfter:(id)item {
}

- (void)fetchAdsForTrack:(id)track {
}

- (void)startObservingForErrorAdIfRequiredWithTrack:(id)track {
}

%end
%end

%group AdSelectionLogicHooks
%hook _TtC3Ads16AdSelectionLogic

- (id)adForTrack:(id)track {
    return nil;
}

- (id)errorAdFor:(id)track {
    return nil;
}

- (id)playableAdForTrack:(id)track {
    return nil;
}

%end
%end

%group PlayQueueAdTimerHooks
%hook _TtC3Ads19PlayQueueAdsAdTimer

- (BOOL)isAdTimerActive {
    return NO;
}

- (void)startTimerForAd:(id)ad track:(id)track {
}

- (void)startDefaultAdTimer {
}

%end
%end

%group QueueStartAdRepositoryHooks
%hook _TtC3Ads22QueueStartAdRepository

- (BOOL)isStorageEmpty {
    return YES;
}

%end
%end

%group ErrorAdObserverHooks
%hook _TtC3Ads24ErrorAdPlayQueueObserver

- (void)startObservingFor:(id)track at:(NSInteger)index {
}

%end
%end

%group AdQueueBridgeHooks
%hook _TtC3Ads28AdPlayQueueObservationBridge

- (void)startObservingFor:(id)track at:(NSInteger)index {
}

%end
%end

%group PromotedTrackHooks
%hook _TtC10SoundCloud20PromotedTrackChecker

- (BOOL)isPromotedTrackFor:(id)track with:(id)context {
    return NO;
}

%end
%end

%group HtmlCompanionViewHooks
%hook _TtC3Ads34HtmlAudioCompanionAdViewController

- (void)viewDidLoad {
    %orig;
    self.view.hidden = YES;
}

%end
%end

#pragma mark - Display banner & interstitial ad hooks

%group DisplayAdBannerFeatureHooks
%hook _TtC3Ads30DisplayAdBannerFeatureProvider

- (BOOL)canRequestAdBanner {
    return NO;
}

%end
%end

%group DisplayAdBannerFactoryHooks
%hook _TtC3Ads26DisplayAdBannerViewFactory

- (UIView *)makeUIViewFor:(NSInteger)placement at:(NSInteger)source playlistUrn:(NSString *)playlistUrn {
    return nil;
}

%end
%end

%group DisplayAdInterstitialHooks
%hook _TtC3Ads29DisplayAdInterstitialProvider

- (BOOL)canRequestCustomNativeAd {
    return NO;
}

- (BOOL)canRequestNativeAd {
    return NO;
}

- (BOOL)canRequestMultiformatAd {
    return NO;
}

- (BOOL)canRequestStandardInterstitialAd {
    return NO;
}

%end
%end

%group DisplayAdInterstitialTestHooks
%hook _TtC3Ads41DisplayAdInterstitialForceTestingProvider

- (BOOL)canRequestCustomNativeAd {
    return NO;
}

- (BOOL)canRequestNativeAd {
    return NO;
}

- (BOOL)canRequestMultiformatAd {
    return NO;
}

- (BOOL)canRequestStandardInterstitialAd {
    return NO;
}

%end
%end

%group DisplayAdConfigStoreHooks
%hook _TtC3Ads20DisplayAdConfigStore

- (BOOL)isCustomInterstitialAdEnabled {
    return NO;
}

- (BOOL)isNativeInterstitialAdEnabled {
    return NO;
}

- (BOOL)isMultiFormatInterstitialAdEnabled {
    return NO;
}

- (BOOL)isStandardInterstitialAdEnabled {
    return NO;
}

- (BOOL)isLongFormEnabledForQueueStart {
    return NO;
}

- (BOOL)isLongFormEnabledForMidQueue {
    return NO;
}

- (BOOL)isPlaylistSponsoredWithPlaylistUrn:(NSString *)playlistUrn {
    return NO;
}

%end
%end

%group TrackPlayerBannerHooks
%hook TrackPlayerViewController

- (void)setupAdBanner {
    KyoSCCollapsePlayerBanner(self);
}

- (void)showAdBannerInContainer:(id)banner {
    KyoSCCollapsePlayerBanner(self);
}

%end
%end

%group TudeBannerViewHooks
%hook _TtC4Tude12BannerAdView

- (void)load:(id)request {
    self.hidden = YES;
}

%end
%end

%group TudeInterstitialHooks
%hook _TtC4Tude14InterstitialAd

- (void)load:(id)request {
}

- (void)preload:(id)completion {
}

%end
%end

%group SponsoredPlaylistsHooks
%hook _TtC10Middleware36SponsoredPlaylistsExperimentProvider

- (BOOL)isEnabled {
    return NO;
}

%end
%end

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

void KyoSCInitFeatureHooks(void) {
    NSUInteger installed = 0;
    NSUInteger missing = 0;

    if (objc_getClass("NSFileManager")) { %init(AppGroupFallbackHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: NSFileManager"); missing++; }
    if (objc_getClass("NSPersistentStoreCoordinator")) { %init(CoreDataStoreFallbackHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: NSPersistentStoreCoordinator"); missing++; }
    if (objc_getClass("KeyMinister") && objc_getClass("_TtC12SCFoundation8Keychain")) { %init(SCKeychainGroupHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: KeyMinister/_TtC12SCFoundation8Keychain"); missing++; }
    if (objc_getClass("_TtC10SoundCloud19AdsRequestPermitter")) { %init(AdsRequestPermitterHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud19AdsRequestPermitter"); missing++; }
    if (objc_getClass("_TtC10SoundCloud27StartupDisplayAdInitializer")) { %init(StartupDisplayAdHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud27StartupDisplayAdInitializer"); missing++; }
    if (objc_getClass("AdPlayQueueManager")) { %init(AdPlayQueueManagerHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: AdPlayQueueManager"); missing++; }
    if (objc_getClass("_TtC3Ads16AdSelectionLogic")) { %init(AdSelectionLogicHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads16AdSelectionLogic"); missing++; }
    if (objc_getClass("_TtC3Ads19PlayQueueAdsAdTimer")) { %init(PlayQueueAdTimerHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads19PlayQueueAdsAdTimer"); missing++; }
    if (objc_getClass("_TtC3Ads22QueueStartAdRepository")) { %init(QueueStartAdRepositoryHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads22QueueStartAdRepository"); missing++; }
    if (objc_getClass("_TtC3Ads24ErrorAdPlayQueueObserver")) { %init(ErrorAdObserverHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads24ErrorAdPlayQueueObserver"); missing++; }
    if (objc_getClass("_TtC3Ads28AdPlayQueueObservationBridge")) { %init(AdQueueBridgeHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads28AdPlayQueueObservationBridge"); missing++; }
    if (objc_getClass("_TtC10SoundCloud20PromotedTrackChecker")) { %init(PromotedTrackHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud20PromotedTrackChecker"); missing++; }
    if (objc_getClass("_TtC3Ads34HtmlAudioCompanionAdViewController")) { %init(HtmlCompanionViewHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads34HtmlAudioCompanionAdViewController"); missing++; }
    if (objc_getClass("_TtC3Ads30DisplayAdBannerFeatureProvider")) { %init(DisplayAdBannerFeatureHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads30DisplayAdBannerFeatureProvider"); missing++; }
    if (objc_getClass("_TtC3Ads26DisplayAdBannerViewFactory")) { %init(DisplayAdBannerFactoryHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads26DisplayAdBannerViewFactory"); missing++; }
    if (objc_getClass("_TtC3Ads29DisplayAdInterstitialProvider")) { %init(DisplayAdInterstitialHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads29DisplayAdInterstitialProvider"); missing++; }
    if (objc_getClass("_TtC3Ads41DisplayAdInterstitialForceTestingProvider")) { %init(DisplayAdInterstitialTestHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads41DisplayAdInterstitialForceTestingProvider"); missing++; }
    if (objc_getClass("_TtC3Ads20DisplayAdConfigStore")) { %init(DisplayAdConfigStoreHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC3Ads20DisplayAdConfigStore"); missing++; }
    if (objc_getClass("TrackPlayerViewController")) { %init(TrackPlayerBannerHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: TrackPlayerViewController"); missing++; }
    if (objc_getClass("_TtC4Tude12BannerAdView")) { %init(TudeBannerViewHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC4Tude12BannerAdView"); missing++; }
    if (objc_getClass("_TtC4Tude14InterstitialAd")) { %init(TudeInterstitialHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC4Tude14InterstitialAd"); missing++; }
    if (objc_getClass("_TtC10Middleware36SponsoredPlaylistsExperimentProvider")) { %init(SponsoredPlaylistsHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10Middleware36SponsoredPlaylistsExperimentProvider"); missing++; }
    if (objc_getClass("_TtC18SCStreamFoundation14UpsellInjector")) { %init(UpsellInjectorHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC18SCStreamFoundation14UpsellInjector"); missing++; }
    if (objc_getClass("UpsellFrequencyManager")) { %init(UpsellFrequencyHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: UpsellFrequencyManager"); missing++; }
    if (objc_getClass("_TtC10SoundCloud13UpsellManager")) { %init(UpsellManagerHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud13UpsellManager"); missing++; }
    if (objc_getClass("_TtC10SoundCloud14UpsellLauncher")) { %init(UpsellLauncherHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud14UpsellLauncher"); missing++; }
    if (objc_getClass("_TtC10SoundCloud22UpsellDeeplinkLauncher")) { %init(UpsellDeeplinkLauncherHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud22UpsellDeeplinkLauncher"); missing++; }
    if (objc_getClass("_TtC10SoundCloud26GoOnboardingViewController")) { %init(GoOnboardingHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: _TtC10SoundCloud26GoOnboardingViewController"); missing++; }
    if (objc_getClass("SubscriptionOnboardingPresenter")) { %init(SubscriptionOnboardingHooks); installed++; } else { os_log(OS_LOG_DEFAULT, "KyoSC missing class: SubscriptionOnboardingPresenter"); missing++; }
    if (objc_getClass("UIViewController")) { %init(UpsellHostingDismissHooks); installed++; }

    // Keep app-start subscription trial prompt in cooldown.
    [[NSUserDefaults standardUserDefaults] setObject:[NSDate date] forKey:@"AppStartUpsellLastSeenDateKey"];

    os_log(OS_LOG_DEFAULT, "KyoSC hooks initialized (installed=%{public}lu, missing=%{public}lu)", (unsigned long)installed, (unsigned long)missing);
}
