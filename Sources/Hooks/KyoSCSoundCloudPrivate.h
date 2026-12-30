#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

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

@interface _TtC12SCCollection13AppIconHelper : NSObject
- (void)resetAppIconIfNeeded;
- (void)resetAppIconIfPremium;
- (void)resetAppIcon;
@end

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

