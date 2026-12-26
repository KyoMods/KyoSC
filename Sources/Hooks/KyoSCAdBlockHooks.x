%config(generator=internal);

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCHooks.h"
#import "KyoSCSoundCloudPrivate.h"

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

void KyoSCInitAdBlockHooks(void) {
    NSUInteger installed = 0;
    if (objc_getClass("_TtC10SoundCloud19AdsRequestPermitter")) { %init(AdsRequestPermitterHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud27StartupDisplayAdInitializer")) { %init(StartupDisplayAdHooks); installed++; }
    if (objc_getClass("AdPlayQueueManager")) { %init(AdPlayQueueManagerHooks); installed++; }
    if (objc_getClass("_TtC3Ads16AdSelectionLogic")) { %init(AdSelectionLogicHooks); installed++; }
    if (objc_getClass("_TtC3Ads19PlayQueueAdsAdTimer")) { %init(PlayQueueAdTimerHooks); installed++; }
    if (objc_getClass("_TtC3Ads22QueueStartAdRepository")) { %init(QueueStartAdRepositoryHooks); installed++; }
    if (objc_getClass("_TtC3Ads24ErrorAdPlayQueueObserver")) { %init(ErrorAdObserverHooks); installed++; }
    if (objc_getClass("_TtC3Ads28AdPlayQueueObservationBridge")) { %init(AdQueueBridgeHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud20PromotedTrackChecker")) { %init(PromotedTrackHooks); installed++; }
    if (objc_getClass("_TtC3Ads34HtmlAudioCompanionAdViewController")) { %init(HtmlCompanionViewHooks); installed++; }
    if (objc_getClass("_TtC3Ads30DisplayAdBannerFeatureProvider")) { %init(DisplayAdBannerFeatureHooks); installed++; }
    if (objc_getClass("_TtC3Ads26DisplayAdBannerViewFactory")) { %init(DisplayAdBannerFactoryHooks); installed++; }
    if (objc_getClass("_TtC3Ads29DisplayAdInterstitialProvider")) { %init(DisplayAdInterstitialHooks); installed++; }
    if (objc_getClass("_TtC3Ads41DisplayAdInterstitialForceTestingProvider")) { %init(DisplayAdInterstitialTestHooks); installed++; }
    if (objc_getClass("_TtC3Ads20DisplayAdConfigStore")) { %init(DisplayAdConfigStoreHooks); installed++; }
    if (objc_getClass("TrackPlayerViewController")) { %init(TrackPlayerBannerHooks); installed++; }
    if (objc_getClass("_TtC4Tude12BannerAdView")) { %init(TudeBannerViewHooks); installed++; }
    if (objc_getClass("_TtC4Tude14InterstitialAd")) { %init(TudeInterstitialHooks); installed++; }
    if (objc_getClass("_TtC10Middleware36SponsoredPlaylistsExperimentProvider")) { %init(SponsoredPlaylistsHooks); installed++; }
    os_log(OS_LOG_DEFAULT, "KyoSC adblock hooks initialized (installed=%{public}lu)", (unsigned long)installed);
}
