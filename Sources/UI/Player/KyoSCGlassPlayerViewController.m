#import "KyoSCGlassPlayerViewController.h"
#import "KyoSCPlayerControls.h"
#import "KyoSCGlass.h"
#import "KyoSCLyrics.h"
#import "KyoSCKaraokeView.h"
#import "KyoSCSettings.h"
#import "KyoSCDownloader.h"
#import <AVKit/AVKit.h>
#import <math.h>

static const CGFloat kPausedArtworkScale = 0.84;
static const CGFloat kPausedArtworkScaleReduceMotion = 0.92;
static const CGFloat kHeaderButtonSize = 44.0;
static const CGFloat kFooterAboveSafeArea = 20.0;
static const CGFloat kFooterMinBottom = 34.0;
static const CGFloat kLyricsThumbSide = 72.0;
static const CGFloat kLyricsThumbGap = 16.0;
static const CGFloat kLyricsTitleFade = 20.0;
static const CGFloat kLyricsThumbTop = 14.0;
static const CGFloat kLyricsTop = 20.0;
static const CGFloat kLyricsBottom = 8.0;
static const CGFloat kLyricsEnterScale = 0.96;
static const CGFloat kLyricsThumbRadius = 8.0;
static const NSTimeInterval kLyricsIn = 0.30;
static const NSTimeInterval kLyricsInDelay = 0.12;
static const NSTimeInterval kLyricsOut = 0.16;

@interface KyoSCPlaySymbolTransitionCompat : NSObject
+ (id)transition;
+ (id)optionsWithSpeed:(double)speed;
@end

@interface UIImageView (KyoSCSymbolEffectCompat)
- (void)setSymbolImage:(UIImage *)symbolImage withContentTransition:(id)transition options:(id)options;
@end

@interface KyoSCGlassPlayerViewController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UIView *sheetView;
@property (nonatomic, strong) KyoSCFlowLayer *flowLayer;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) UIPanGestureRecognizer *dismissPan;
@property (nonatomic, strong) UIPanGestureRecognizer *artworkPan;
@property (nonatomic, strong) UIImageView *morphFlyingCover;
@property (nonatomic, assign) CGRect morphCardFrame;
@property (nonatomic, assign) CGRect morphFromArtFrame;
@property (nonatomic, assign) CGRect morphToArtFrame;
@property (nonatomic, assign) CGFloat morphEndArtCornerRadius;
@property (nonatomic, assign) CGFloat morphCurrentProgress;
@property (nonatomic, assign) CGFloat morphTargetProgress;
@property (nonatomic, assign) CGFloat morphVelocity;
@property (nonatomic, assign) CGFloat morphOmega;
@property (nonatomic, assign) CGFloat morphDragStartProgress;
@property (nonatomic, assign) BOOL morphFromOpenCover;
@property (nonatomic, strong, nullable) CADisplayLink *morphLink;
@property (nonatomic, assign) CFTimeInterval morphLinkLastTime;
@property (nonatomic, copy, nullable) void (^morphCompletion)(BOOL finished);

// Header (Chroma PlayerHeader.x: glass close, context title, glass more)
@property (nonatomic, strong) KyoSCGlassCircleButton *closeButton;
@property (nonatomic, strong) UILabel *contextLabel;
@property (nonatomic, strong) KyoSCGlassCircleButton *moreButton;
@property (nonatomic, strong) UIButton *moreMenuButton;

// Hero artwork + dedicated shadow plate (Chroma PlayerArtwork.x: r=12, paused shrink 0.84)
@property (nonatomic, strong) UIView *artworkShadowPlate;
@property (nonatomic, strong) UIImageView *artworkImageView;

// In-player lyrics overlay (Chroma PlayerLyrics.x + SGRKaraokeView)
@property (nonatomic, strong) UIView *lyricsStageView;
@property (nonatomic, strong) KyoSCKaraokeView *karaokeView;
@property (nonatomic, assign) BOOL lyricsOpen;
@property (nonatomic, assign) BOOL lyricsAnimating;
@property (nonatomic, copy) NSString *currentTrackKey;
@property (nonatomic, assign) CGRect baseArtworkFrame;
@property (nonatomic, assign) CGRect baseTitleFrame;
@property (nonatomic, assign) CGRect baseArtistFrame;
@property (nonatomic, assign) CGRect compactThumbFrame;
@property (nonatomic, assign) CGRect lyricsStageFrame;
@property (nonatomic, assign) CGFloat lyricsTitleShiftX;
@property (nonatomic, assign) CGFloat lyricsTitleShiftY;

// Metadata + scrubber
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *artistButton;
@property (nonatomic, strong) UIImageView *explicitBadgeView;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIControl *likeButton;
@property (nonatomic, strong) UIVisualEffectView *likeGlassView;
@property (nonatomic, strong) UIImageView *likeGlyphView;
@property (nonatomic, strong) UIControl *downloadButton;
@property (nonatomic, strong) UIVisualEffectView *downloadGlassView;
@property (nonatomic, strong) UIImageView *downloadGlyphView;
@property (nonatomic, strong) CAShapeLayer *downloadProgressLayer;
@property (nonatomic, strong) UILabel *toastLabel;
@property (nonatomic, strong) KyoSCGlassScrubber *scrubber;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;

// 5-icon bare transport row (Chroma photo 4: shuffle, prev, play/pause, next, repeat)
@property (nonatomic, strong) UIButton *shuffleButton;
@property (nonatomic, strong) UIView *shuffleDot;
@property (nonatomic, strong) UIButton *prevButton;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UIImageView *playGlyphView;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UIButton *repeatButton;
@property (nonatomic, strong) UIView *repeatDot;

// 3-icon bare footer row (Chroma PlayerFooter.x: comments/lyrics, AirPlay/devices, queue/native)
@property (nonatomic, strong) UIButton *commentsButton;
@property (nonatomic, strong) AVRoutePickerView *routePickerView;
@property (nonatomic, strong) UIButton *queueButton;

@property (nonatomic, strong) NSURL *currentArtworkURL;
@property (nonatomic, strong) NSTimer *updateTimer;
@property (nonatomic, strong) UIImpactFeedbackGenerator *impactHaptic;
@property (nonatomic, strong) UISelectionFeedbackGenerator *selectionHaptic;
@property (nonatomic, assign) BOOL isShowing;
@property (nonatomic, assign) BOOL isDismissing;
@property (nonatomic, assign) BOOL isTransitioning;
@property (nonatomic, assign) BOOL hasAnimatedArtworkScale;
@property (nonatomic, assign) BOOL currentArtworkPlayingState;
@property (nonatomic, assign) BOOL currentLikedState;
@property (nonatomic, assign) BOOL registeredItemObserver;
@property (nonatomic, assign) BOOL inRefreshNowPlaying;
@property (nonatomic, assign) BOOL didInvokeDismiss;
@property (nonatomic, assign) CGFloat lyricsLikeShiftY;
@property (nonatomic, copy) NSString *currentPlaySymbol;
@end

@implementation KyoSCGlassPlayerViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _impactHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        _selectionHaptic = [[UISelectionFeedbackGenerator alloc] init];
    }
    return self;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)dealloc {
    [_updateTimer invalidate];
    [_morphLink invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    _dimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.32];
    _dimView.alpha = 0.0;
    [self.view addSubview:_dimView];

    _sheetView = [[UIView alloc] initWithFrame:self.view.bounds];
    _sheetView.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1.0];
    _sheetView.clipsToBounds = YES;
    _sheetView.alpha = 0.0;
    _sheetView.layer.cornerCurve = kCACornerCurveContinuous;
    _sheetView.layer.cornerRadius = KyoSCScreenCornerRadius();
    [self.view addSubview:_sheetView];

    // Animated fluid artwork field (Apple Music-style flowing artwork backdrop).
    _flowLayer = [KyoSCFlowLayer layer];
    [_sheetView.layer addSublayer:_flowLayer];

    _contentView = [[UIView alloc] initWithFrame:_sheetView.bounds];
    _contentView.backgroundColor = [UIColor clearColor];
    _contentView.alpha = 0.0;
    [_sheetView addSubview:_contentView];

    [self setupHeader];
    [self setupArtwork];
    [self setupMetadataAndScrubber];
    [self setupLyricsStage];
    [self setupTransport];
    [self setupFooter];
    [self setupGestures];

    if (self.sourceArtworkImage) {
        _artworkImageView.image = self.sourceArtworkImage;
        KyoSCArtworkPalette *palette = [[KyoSCArtworkLoader sharedLoader] paletteForImage:self.sourceArtworkImage];
        [self applyFlowPalette:palette animated:NO];
    }

    [self setupDownloadInitialState];
    [self refreshNowPlaying:NO];

    [self ensureItemChangedObserver];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleDownloadStateChanged:) name:KyoSCDownloadDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLyricsUpdated:) name:KyoSCLyricsDidUpdateNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handlePlaybackStateChanged:) name:KyoSCPlaybackStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIApplicationWillResignActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
}

- (void)setupDownloadInitialState {
    [self updateDownloadButtonState];
}

- (void)setupHeader {
    _closeButton = [[KyoSCGlassCircleButton alloc] initWithSymbol:@"chevron.down" pointSize:16.0];
    [_closeButton addTarget:self action:@selector(handleCloseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_contentView addSubview:_closeButton];

    _contextLabel = [[UILabel alloc] init];
    _contextLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    _contextLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.90];
    _contextLabel.textAlignment = NSTextAlignmentCenter;
    _contextLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _contextLabel.text = @"Now Playing";
    _contextLabel.userInteractionEnabled = YES;
    UITapGestureRecognizer *ctxTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtistTapped:)];
    [_contextLabel addGestureRecognizer:ctxTap];
    [_contentView addSubview:_contextLabel];

    _moreButton = [[KyoSCGlassCircleButton alloc] initWithSymbol:@"ellipsis" pointSize:16.0];
    [_contentView addSubview:_moreButton];

    _moreMenuButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _moreMenuButton.backgroundColor = [UIColor clearColor];
    _moreMenuButton.showsMenuAsPrimaryAction = YES;
    _moreMenuButton.menu = [self buildMoreMenu];
    [_moreMenuButton addTarget:self action:@selector(handleMoreMenuDown:) forControlEvents:UIControlEventTouchDown];
    [_moreMenuButton addTarget:self action:@selector(handleMoreMenuUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_moreButton addSubview:_moreMenuButton];
}

- (void)setupLyricsStage {
    _lyricsStageView = [[UIView alloc] init];
    _lyricsStageView.backgroundColor = [UIColor clearColor];
    _lyricsStageView.alpha = 0.0;
    _lyricsStageView.hidden = YES;
    [_contentView addSubview:_lyricsStageView];

    _karaokeView = [[KyoSCKaraokeView alloc] initWithFrame:CGRectZero];
    _karaokeView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _karaokeView.hidden = YES;
    __weak typeof(self) weakSelf = self;
    _karaokeView.onSeek = ^(NSTimeInterval targetSec) {
        NSTimeInterval dur = [[KyoSCPlaybackBridge shared] playableDuration];
        weakSelf.elapsedLabel.text = KyoSCFormatDuration(targetSec);
        weakSelf.remainingLabel.text = [NSString stringWithFormat:@"-%@", KyoSCFormatDuration(MAX(0.0, dur - targetSec))];
    };
    [_lyricsStageView addSubview:_karaokeView];
}

- (void)setupArtwork {
    _artworkShadowPlate = [[UIView alloc] init];
    _artworkShadowPlate.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    _artworkShadowPlate.layer.cornerRadius = kKyoSCRadiusArtwork;
    _artworkShadowPlate.layer.cornerCurve = kCACornerCurveContinuous;
    _artworkShadowPlate.layer.shadowColor = [UIColor blackColor].CGColor;
    _artworkShadowPlate.layer.shadowOpacity = 0.48;
    _artworkShadowPlate.layer.shadowRadius = 26.0;
    _artworkShadowPlate.layer.shadowOffset = CGSizeMake(0.0, 14.0);
    _artworkShadowPlate.userInteractionEnabled = NO;
    [_contentView addSubview:_artworkShadowPlate];

    _artworkImageView = [[UIImageView alloc] init];
    _artworkImageView.contentMode = UIViewContentModeScaleAspectFill;
    _artworkImageView.clipsToBounds = YES;
    _artworkImageView.layer.cornerRadius = kKyoSCRadiusArtwork;
    _artworkImageView.layer.cornerCurve = kCACornerCurveContinuous;
    _artworkImageView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    _artworkImageView.userInteractionEnabled = YES;
    [_contentView addSubview:_artworkImageView];
}

- (void)setupMetadataAndScrubber {
    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = [UIFont systemFontOfSize:19.5 weight:UIFontWeightBold];
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_contentView addSubview:_titleLabel];

    _artistButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_artistButton addTarget:self action:@selector(handleArtistDown:) forControlEvents:UIControlEventTouchDown];
    [_artistButton addTarget:self action:@selector(handleArtistCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_artistButton addTarget:self action:@selector(handleArtistTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_contentView addSubview:_artistButton];

    UIImageSymbolConfiguration *expCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.5 weight:UIImageSymbolWeightMedium];
    _explicitBadgeView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"e.square.fill" withConfiguration:expCfg]];
    _explicitBadgeView.tintColor = [UIColor colorWithWhite:1.0 alpha:(UIAccessibilityDarkerSystemColorsEnabled() ? 0.78 : 0.62)];
    _explicitBadgeView.contentMode = UIViewContentModeScaleAspectFit;
    _explicitBadgeView.hidden = YES;
    _explicitBadgeView.userInteractionEnabled = NO;
    [_artistButton addSubview:_explicitBadgeView];

    _artistLabel = [[UILabel alloc] init];
    _artistLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
    _artistLabel.textColor = [UIColor colorWithWhite:1.0 alpha:(UIAccessibilityDarkerSystemColorsEnabled() ? 0.80 : 0.68)];
    _artistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _artistLabel.userInteractionEnabled = NO;
    [_artistButton addSubview:_artistLabel];

    // Plain UIControl matching KyoSCGlassCircleButton so iOS 27 UIGlassEffect never hides/refracts the heart glyph.
    _likeButton = [[UIControl alloc] initWithFrame:CGRectMake(0.0, 0.0, 36.0, 36.0)];
    _likeButton.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _likeGlassView = KyoSCMakeGlassView(18.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.08]);
    _likeGlassView.userInteractionEnabled = NO;
    _likeGlassView.accessibilityElementsHidden = YES;
    _likeGlassView.autoresizingMask = UIViewAutoresizingNone;
    _likeGlassView.frame = CGRectMake(0.0, 0.0, 36.0, 36.0);
    [_likeButton insertSubview:_likeGlassView atIndex:0];

    UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.5 weight:UIImageSymbolWeightMedium];
    _likeGlyphView = [[UIImageView alloc] initWithImage:[[UIImage systemImageNamed:@"heart" withConfiguration:likeCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    _likeGlyphView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    _likeGlyphView.contentMode = UIViewContentModeCenter;
    _likeGlyphView.userInteractionEnabled = NO;
    _likeGlyphView.frame = CGRectMake(0.0, 0.0, 36.0, 36.0);
    _likeGlyphView.layer.zPosition = 2.0;
    [_likeButton addSubview:_likeGlyphView];

    [_likeButton addTarget:self action:@selector(handleLikeDown:) forControlEvents:UIControlEventTouchDown];
    [_likeButton addTarget:self action:@selector(handleLikeCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_likeButton addTarget:self action:@selector(handleLikeTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_contentView addSubview:_likeButton];

    // Download MP3 button stacked under the like button (same glass circle style).
    _downloadButton = [[UIControl alloc] initWithFrame:CGRectMake(0.0, 0.0, 36.0, 36.0)];
    _downloadButton.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _downloadButton.accessibilityLabel = @"Download MP3";
    _downloadGlassView = KyoSCMakeGlassView(18.0, YES, YES, [UIColor colorWithWhite:1.0 alpha:0.08]);
    _downloadGlassView.userInteractionEnabled = NO;
    _downloadGlassView.accessibilityElementsHidden = YES;
    _downloadGlassView.autoresizingMask = UIViewAutoresizingNone;
    _downloadGlassView.frame = CGRectMake(0.0, 0.0, 36.0, 36.0);
    [_downloadButton insertSubview:_downloadGlassView atIndex:0];

    UIImageSymbolConfiguration *dlCfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightMedium];
    _downloadGlyphView = [[UIImageView alloc] initWithImage:[[UIImage systemImageNamed:@"arrow.down.circle" withConfiguration:dlCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
    _downloadGlyphView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    _downloadGlyphView.contentMode = UIViewContentModeCenter;
    _downloadGlyphView.userInteractionEnabled = NO;
    _downloadGlyphView.frame = CGRectMake(0.0, 0.0, 36.0, 36.0);
    _downloadGlyphView.layer.zPosition = 2.0;
    [_downloadButton addSubview:_downloadGlyphView];

    _downloadProgressLayer = [CAShapeLayer layer];
    _downloadProgressLayer.fillColor = [UIColor clearColor].CGColor;
    _downloadProgressLayer.strokeColor = KyoSCAccentColor().CGColor;
    _downloadProgressLayer.lineWidth = 2.0;
    _downloadProgressLayer.lineCap = kCALineCapRound;
    _downloadProgressLayer.strokeEnd = 0.0;
    _downloadProgressLayer.hidden = YES;
    [_downloadButton.layer addSublayer:_downloadProgressLayer];

    [_downloadButton addTarget:self action:@selector(handleDownloadDown:) forControlEvents:UIControlEventTouchDown];
    [_downloadButton addTarget:self action:@selector(handleDownloadCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_downloadButton addTarget:self action:@selector(handleDownloadTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_contentView addSubview:_downloadButton];

    _toastLabel = [[UILabel alloc] init];
    _toastLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    _toastLabel.textColor = [UIColor whiteColor];
    _toastLabel.textAlignment = NSTextAlignmentCenter;
    _toastLabel.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.62];
    _toastLabel.layer.cornerRadius = 12.0;
    _toastLabel.clipsToBounds = YES;
    _toastLabel.alpha = 0.0;
    _toastLabel.userInteractionEnabled = NO;
    _toastLabel.numberOfLines = 1;
    [_contentView addSubview:_toastLabel];

    _scrubber = [[KyoSCGlassScrubber alloc] init];
    _scrubber.exclusiveTouch = YES;
    [_scrubber addTarget:self action:@selector(handleScrubberChanged:) forControlEvents:UIControlEventValueChanged];
    [_scrubber addTarget:self action:@selector(handleScrubberEnded:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_contentView addSubview:_scrubber];

    UIFont *timeFont = KyoSCMonospacedDigitsFont([UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium]);
    _elapsedLabel = [[UILabel alloc] init];
    _elapsedLabel.font = timeFont;
    _elapsedLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.60];
    _elapsedLabel.text = @"0:00";
    [_contentView addSubview:_elapsedLabel];

    _remainingLabel = [[UILabel alloc] init];
    _remainingLabel.font = timeFont;
    _remainingLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.60];
    _remainingLabel.textAlignment = NSTextAlignmentRight;
    _remainingLabel.text = @"-0:00";
    [_contentView addSubview:_remainingLabel];
}

// Pixel-calibrated against Chroma 1170x2532 (cmp-footer-exact.png):
// LEFT quote.bubble = 22.0x20.7pt (66x62px), MID device/AirPlay = 19.0x16.3pt (57x49px),
// RIGHT queue = 15.3x14.7pt (46x44px), bright crisp white bars.
- (UIImage *)makeChromaQueueIcon {
    CGSize sz = CGSizeMake(16.0, 16.0);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor whiteColor] setStroke];
        [[UIColor whiteColor] setFill];
        UIBezierPath *top = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.1, 1.4, 13.8, 4.4) cornerRadius:2.2];
        top.lineWidth = 1.65;
        [top stroke];
        UIBezierPath *mid = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.4, 8.6, 15.2, 1.85) cornerRadius:0.92];
        [mid fill];
        UIBezierPath *bot = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.4, 13.1, 15.2, 1.85) cornerRadius:0.92];
        [bot fill];
    }];
    return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

- (UIImageSymbolConfiguration *)lyricsSymbolConfiguration {
    return [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightMedium];
}

- (void)setupTransport {
    UIImageSymbolConfiguration *shuffleCfg = [UIImageSymbolConfiguration configurationWithPointSize:15.5 weight:UIImageSymbolWeightRegular];
    UIImageSymbolConfiguration *repeatCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightRegular];
    UIImageSymbolConfiguration *skipCfg = [UIImageSymbolConfiguration configurationWithPointSize:24.0 weight:UIImageSymbolWeightRegular];

    _shuffleButton = [self makeBareButtonWithSymbol:@"shuffle" config:shuffleCfg action:@selector(handleShuffleTapped:)];
    _repeatButton = [self makeBareButtonWithSymbol:@"repeat" config:repeatCfg action:@selector(handleRepeatTapped:)];
    _prevButton = [self makeBareButtonWithSymbol:@"backward.fill" config:skipCfg action:@selector(handlePrevTapped:)];
    _nextButton = [self makeBareButtonWithSymbol:@"forward.fill" config:skipCfg action:@selector(handleNextTapped:)];

    _playPauseButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_playPauseButton addTarget:self action:@selector(handleButtonDown:) forControlEvents:UIControlEventTouchDown];
    [_playPauseButton addTarget:self action:@selector(handleButtonCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_playPauseButton addTarget:self action:@selector(handlePlayPauseTapped:) forControlEvents:UIControlEventTouchUpInside];

    _playGlyphView = [[UIImageView alloc] init];
    _playGlyphView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:43.0 weight:UIImageSymbolWeightRegular];
    _playGlyphView.image = [UIImage systemImageNamed:@"play.fill"];
    _playGlyphView.tintColor = [UIColor whiteColor];
    _playGlyphView.contentMode = UIViewContentModeCenter;
    _playGlyphView.userInteractionEnabled = NO;
    _currentPlaySymbol = @"play.fill";
    [_playPauseButton addSubview:_playGlyphView];

    _shuffleDot = [self makeIndicatorDot];
    _repeatDot = [self makeIndicatorDot];

    [_contentView addSubview:_shuffleButton];
    [_contentView addSubview:_shuffleDot];
    [_contentView addSubview:_prevButton];
    [_contentView addSubview:_playPauseButton];
    [_contentView addSubview:_nextButton];
    [_contentView addSubview:_repeatButton];
    [_contentView addSubview:_repeatDot];
}

- (UIView *)makeIndicatorDot {
    UIView *dot = [[UIView alloc] init];
    dot.backgroundColor = KyoSCAccentColor();
    dot.layer.cornerRadius = 2.0;
    dot.hidden = YES;
    dot.userInteractionEnabled = NO;
    return dot;
}

- (void)setupFooter {
    _commentsButton = [self makeBareButtonWithSymbol:@"quote.bubble" config:[self lyricsSymbolConfiguration] action:@selector(handleCommentsTapped:)];
    _commentsButton.tintColor = [UIColor colorWithWhite:1.0 alpha:0.65];

    _routePickerView = [[AVRoutePickerView alloc] init];
    _routePickerView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.65];
    _routePickerView.activeTintColor = KyoSCAccentColor();
    _routePickerView.prioritizesVideoDevices = NO;
    // Full 1.0x scale matches Chroma's middle device icon width/height (~18.2x17.0pt vs 19.0x16.3pt).
    _routePickerView.transform = CGAffineTransformIdentity;

    _queueButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _queueButton.tintColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    [_queueButton setImage:[self makeChromaQueueIcon] forState:UIControlStateNormal];
    [_queueButton addTarget:self action:@selector(handleButtonDown:) forControlEvents:UIControlEventTouchDown];
    [_queueButton addTarget:self action:@selector(handleButtonCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_queueButton addTarget:self action:@selector(handleQueueTapped:) forControlEvents:UIControlEventTouchUpInside];

    [_contentView addSubview:_commentsButton];
    [_contentView addSubview:_routePickerView];
    [_contentView addSubview:_queueButton];
}

- (UIButton *)makeBareButtonWithSymbol:(NSString *)symbol config:(UIImageSymbolConfiguration *)cfg action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tintColor = [UIColor whiteColor];
    [btn setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(handleButtonDown:) forControlEvents:UIControlEventTouchDown];
    [btn addTarget:self action:@selector(handleButtonCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)setupGestures {
    // Chroma-style conflict-free gestures:
    // Vertical swipe ANYWHERE (including over artwork!) dismisses interactively into the mini-player card;
    // Horizontal swipe on the artwork skips tracks with directional slide.
    self.dismissPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDismissPan:)];
    self.dismissPan.delegate = self;
    [_sheetView addGestureRecognizer:self.dismissPan];

    self.artworkPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtworkPan:)];
    self.artworkPan.delegate = self;
    [_artworkImageView addGestureRecognizer:self.artworkPan];

    UITapGestureRecognizer *artTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtworkTapped:)];
    [_artworkImageView addGestureRecognizer:artTap];
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.dismissPan) {
        if (self.isDismissing) return NO;
        CGPoint vel = [self.dismissPan velocityInView:self.view];
        if (self.isTransitioning) {
            return fabs(vel.y) >= fabs(vel.x) * 0.9;
        }
        return vel.y > 0.0 && fabs(vel.y) >= fabs(vel.x) * 0.9;
    }
    if (gestureRecognizer == self.artworkPan) {
        if (self.lyricsOpen || self.lyricsAnimating || self.isTransitioning || self.isDismissing) return NO;
        CGPoint vel = [self.artworkPan velocityInView:self.view];
        return fabs(vel.x) > fabs(vel.y) * 1.1;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.dismissPan) {
        // Artwork IS draggable down to dismiss (only block controls, scrubber, artist, and open lyrics).
        if ([touch.view isDescendantOfView:self.scrubber] ||
            [touch.view isDescendantOfView:self.artistButton] ||
            [touch.view isKindOfClass:[UIControl class]] ||
            (self.lyricsOpen && [touch.view isDescendantOfView:self.lyricsStageView])) {
            return NO;
        }
    }
    return YES;
}

#pragma mark - Lifecycle & Morph Transition (Apple Music-style morph transition)

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.isShowing) {
        self.isShowing = YES;
        [self animateMorphIn];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopMorphDisplayLink];
    [self.updateTimer invalidate];
    self.updateTimer = nil;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if ((self.isDismissing || self.isBeingDismissed || !self.presentingViewController) && !self.didInvokeDismiss) {
        self.didInvokeDismiss = YES;
        if (self.onDismiss) self.onDismiss();
    }
}

- (void)startTimer {
    [self.updateTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.updateTimer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        [weakSelf updateProgressUI];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.updateTimer forMode:NSRunLoopCommonModes];
}

- (BOOL)effectiveIsPlaying {
    return [[KyoSCPlaybackBridge shared] effectiveIsPlaying];
}

- (void)ensureItemChangedObserver {
    if (self.registeredItemObserver) return;
    NSString *noteName = [[KyoSCPlaybackBridge shared] itemChangedNotificationName];
    if (noteName.length > 0) {
        self.registeredItemObserver = YES;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleTrackChanged:) name:noteName object:nil];
    }
}

- (void)handlePlaybackStateChanged:(NSNotification *)note {
    if (!self.viewIfLoaded) return;
    if (self.isTransitioning || self.isDismissing) return;
    NSString *tk = [[KyoSCPlaybackBridge shared] currentTrackKey];
    if (tk.length > 0 && ![tk isEqualToString:self.currentTrackKey]) {
        [self refreshNowPlaying:YES];
        return;
    }
    [self updateLikeButtonState:[[KyoSCPlaybackBridge shared] effectiveIsLiked] animated:YES];
    [self updateUtilityState];
    [self updateProgressUI];
    [self updateFlowMotion];
}

- (void)updateFlowMotion {
    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL front = (UIApplication.sharedApplication.applicationState == UIApplicationStateActive);
        BOOL playing = [self effectiveIsPlaying];
        BOOL moving = self.view.window != nil && front && playing &&
                      !self.isTransitioning && !self.isDismissing &&
                      !UIAccessibilityIsReduceMotionEnabled() &&
                      !NSProcessInfo.processInfo.lowPowerModeEnabled;
        self.flowLayer.moving = moving;
    });
}

// Exact Chroma PlayerMorph.x interpolation helpers (t = 0 mini card, t = 1 full player).
static CGFloat KyoSCLerp(CGFloat a, CGFloat b, CGFloat t) {
    return a + (b - a) * t;
}

static CGRect KyoSCLerpRect(CGRect a, CGRect b, CGFloat t) {
    return CGRectMake(KyoSCLerp(a.origin.x, b.origin.x, t), KyoSCLerp(a.origin.y, b.origin.y, t),
                      KyoSCLerp(a.size.width, b.size.width, t), KyoSCLerp(a.size.height, b.size.height, t));
}

static CGFloat KyoSCRamp(CGFloat from, CGFloat to, CGFloat t) {
    CGFloat x = fmin(1.0, fmax(0.0, (t - from) / (to - from)));
    return x * x * (3.0 - 2.0 * x);
}

- (CGFloat)restingArtworkScale {
    if ([self effectiveIsPlaying]) return 1.0;
    return UIAccessibilityIsReduceMotionEnabled() ? kPausedArtworkScaleReduceMotion : kPausedArtworkScale;
}

- (void)stopMorphDisplayLink {
    [self.morphLink invalidate];
    self.morphLink = nil;
    self.morphLinkLastTime = 0.0;
    self.morphCompletion = nil;
}

- (void)measureMorphEndpointsForOpen:(BOOL)isOpen {
    self.morphCardFrame = CGRectIsEmpty(self.sourceMiniFrameInWindow)
        ? CGRectMake(8.0, self.view.bounds.size.height - 140.0, self.view.bounds.size.width - 16.0, 56.0)
        : [self.view convertRect:self.sourceMiniFrameInWindow fromView:nil];
    self.morphFromArtFrame = CGRectIsEmpty(self.sourceArtworkFrameInWindow)
        ? CGRectMake(self.morphCardFrame.origin.x + 8.0, self.morphCardFrame.origin.y + 8.0, 40.0, 40.0)
        : [self.view convertRect:self.sourceArtworkFrameInWindow fromView:nil];

    if (isOpen && !CGRectIsEmpty(self.baseArtworkFrame)) {
        CGFloat s = [self restingArtworkScale];
        CGFloat w = self.baseArtworkFrame.size.width * s;
        CGFloat h = self.baseArtworkFrame.size.height * s;
        self.morphToArtFrame = CGRectMake(CGRectGetMidX(self.baseArtworkFrame) - w * 0.5,
                                          CGRectGetMidY(self.baseArtworkFrame) - h * 0.5,
                                          w, h);
        self.morphEndArtCornerRadius = kKyoSCRadiusArtwork * s;
    } else {
        // Preserve the artwork's actual rendered transform (paused 0.84, playing 1.0, or mid-spring)
        // so dismissing never snaps size on frame 0.
        self.morphToArtFrame = [self.view convertRect:self.artworkImageView.bounds fromView:self.artworkImageView];
        CGFloat sx = hypot(self.artworkImageView.transform.a, self.artworkImageView.transform.c);
        self.morphEndArtCornerRadius = self.artworkImageView.layer.cornerRadius * (sx > 0.01 ? sx : 1.0);
    }
}

- (void)prepareInteractiveMorphForOpen:(BOOL)isOpen {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:^{
        [self.view layoutIfNeeded];
        self.morphFromOpenCover = isOpen;
        [self measureMorphEndpointsForOpen:isOpen];

        if (!self.morphFlyingCover && self.artworkImageView.image && !self.lyricsOpen) {
            UIImageView *fly = [[UIImageView alloc] initWithImage:self.artworkImageView.image];
            fly.contentMode = UIViewContentModeScaleAspectFill;
            fly.clipsToBounds = YES;
            fly.layer.cornerCurve = kCACornerCurveContinuous;
            fly.userInteractionEnabled = NO;
            [self.view addSubview:fly];
            self.morphFlyingCover = fly;
            self.artworkImageView.alpha = 0.0;
        }
    }];
    [CATransaction commit];
}

- (void)finishInteractiveMorphAtFull:(BOOL)atFull {
    [self stopMorphDisplayLink];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:^{
        self.artworkImageView.alpha = 1.0;
        self.artworkShadowPlate.alpha = 1.0;
        if (self.morphFlyingCover) {
            [self.morphFlyingCover removeFromSuperview];
            self.morphFlyingCover = nil;
        }
        self.contentView.layer.sublayerTransform = CATransform3DIdentity;
        self.sheetView.layer.sublayerTransform = CATransform3DIdentity;
        self.morphFromOpenCover = NO;
        if (atFull) {
            self.morphCurrentProgress = 1.0;
            self.sheetView.frame = self.view.bounds;
            self.sheetView.layer.cornerRadius = 0.0;
            self.sheetView.alpha = 1.0;
            self.contentView.alpha = 1.0;
            self.dimView.alpha = 1.0;
            if (!self.lyricsOpen) {
                BOOL playing = [self effectiveIsPlaying];
                CGFloat s = playing ? 1.0 : (UIAccessibilityIsReduceMotionEnabled() ? kPausedArtworkScaleReduceMotion : kPausedArtworkScale);
                CGAffineTransform rest = CGAffineTransformMakeScale(s, s);
                self.artworkImageView.transform = rest;
                self.artworkShadowPlate.transform = rest;
                self.artworkShadowPlate.layer.shadowOpacity = playing ? 0.50f : 0.28f;
                self.artworkShadowPlate.layer.shadowRadius = playing ? 26.0 : 14.0;
                self.currentArtworkPlayingState = playing;
                self.hasAnimatedArtworkScale = YES;
            }
        } else {
            self.morphCurrentProgress = 0.0;
            self.sheetView.alpha = 0.0;
            self.contentView.alpha = 0.0;
            self.dimView.alpha = 0.0;
            if (self.onMorphProgress) {
                self.onMorphProgress(0.0);
            }
        }
    }];
    [CATransaction commit];
}

// Frame-locked morph (Apple Music-style): always disables implicit Core Animation
// actions so sublayerTransform, cornerRadius, sheetView, flying cover, and mini-player fade stay in sync.
- (void)applyMorphProgress:(CGFloat)rawT {
    CGFloat t = fmin(1.0, fmax(0.0, rawT));
    self.morphCurrentProgress = t;
    CGRect full = self.view.bounds;
    CGRect sheet = KyoSCLerpRect(self.morphCardFrame, full, t);
    CGFloat cardR = MIN(28.0, self.morphCardFrame.size.height * 0.5);
    CGFloat radius = KyoSCLerp(cardR, KyoSCScreenCornerRadius(), t);
    CGFloat scale = full.size.width > 0.0 ? sheet.size.width / full.size.width : 1.0;

    // Top-center anchor inside sheetView keeps content centered horizontally and pinned to top edge.
    CGSize sz = sheet.size;
    CGPoint fullMid = CGPointMake(full.size.width * 0.5, full.size.height * 0.5);
    CGPoint sheetMid = CGPointMake(sz.width * 0.5, sz.height * 0.5);
    CGFloat tx = sheetMid.x - fullMid.x;
    CGFloat ty = fullMid.y * (scale - 1.0);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [UIView performWithoutAnimation:^{
        self.sheetView.frame = sheet;
        self.sheetView.layer.cornerRadius = radius;
        self.sheetView.alpha = KyoSCRamp(0.0, 0.08, t);
        self.contentView.alpha = KyoSCRamp(0.08, 0.55, t);
        self.dimView.alpha = t;
        self.contentView.layer.sublayerTransform = CATransform3DScale(CATransform3DMakeTranslation(tx, ty, 0.0), scale, scale, 1.0);

        if (self.morphFlyingCover) {
            self.artworkImageView.alpha = 0.0;
            self.artworkShadowPlate.alpha = KyoSCRamp(0.60, 1.0, t);
            self.morphFlyingCover.frame = KyoSCLerpRect(self.morphFromArtFrame, self.morphToArtFrame, t);
            self.morphFlyingCover.layer.cornerRadius = KyoSCLerp(self.morphFromArtFrame.size.width * 0.5, self.morphEndArtCornerRadius, t);
        }
        if (self.onMorphProgress) {
            self.onMorphProgress(t);
        }
    }];
    [CATransaction commit];
}

// Analytical critically-damped spring (zeta = 1.0) driven frame-by-frame via CADisplayLink.
// Keeps sublayerTransform, cornerRadius, cover, and mini-player in sync.
- (void)animateMorphToProgress:(CGFloat)target
               initialVelocity:(CGFloat)velocity
                      duration:(NSTimeInterval)duration
                    completion:(void (^ _Nullable)(BOOL finished))completion {
    [self stopMorphDisplayLink];
    self.morphTargetProgress = fmin(1.0, fmax(0.0, target));
    self.morphVelocity = fmax(-4.5, fmin(4.5, velocity));
    self.morphOmega = (CGFloat)(6.6 / MAX(0.18, duration));
    self.morphCompletion = completion;
    self.morphLinkLastTime = CACurrentMediaTime();

    KyoSCMorphLinkProxy *proxy = [[KyoSCMorphLinkProxy alloc] initWithTarget:self selector:@selector(handleMorphDisplayLink:)];
    CADisplayLink *link = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(step:)];
    if (@available(iOS 15.0, *)) {
        link.preferredFrameRateRange = CAFrameRateRangeMake(60, 120, 120);
    }
    [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    self.morphLink = link;
}

- (void)handleMorphDisplayLink:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp > 0.0 ? link.timestamp : CACurrentMediaTime();
    CFTimeInterval rawDt = self.morphLinkLastTime > 0.0 ? (now - self.morphLinkLastTime) : (1.0 / 60.0);
    self.morphLinkLastTime = now;
    CGFloat dt = (CGFloat)fmax(1.0 / 240.0, fmin(1.0 / 30.0, rawDt));

    CGFloat w = self.morphOmega;
    CGFloat x0 = self.morphCurrentProgress - self.morphTargetProgress;
    CGFloat v0 = self.morphVelocity;
    CGFloat e = exp(-w * dt);
    CGFloat c = v0 + w * x0;
    CGFloat x = (x0 + c * dt) * e;
    CGFloat v = (v0 - w * c * dt) * e;
    CGFloat nextP = self.morphTargetProgress + x;

    BOOL closeDone = (self.morphTargetProgress <= 0.0001 && nextP <= 0.002 && v <= 0.02);
    BOOL settled = (fabs(x) < 0.0012 && fabs(v) < 0.015);
    if (closeDone || settled) {
        CGFloat finalT = self.morphTargetProgress;
        void (^done)(BOOL) = self.morphCompletion;
        [self stopMorphDisplayLink];
        [self applyMorphProgress:finalT];
        if (done) done(YES);
        return;
    }

    self.morphVelocity = v;
    [self applyMorphProgress:nextP];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self startTimer];
    [self refreshNowPlaying:NO];
    if (!self.isShowing && !UIAccessibilityIsReduceMotionEnabled() && !CGRectIsEmpty(self.sourceMiniFrameInWindow)) {
        // Lock isTransitioning BEFORE the first layout pass so viewDidLayoutSubviews never snaps
        // sheetView to full screen between viewWillAppear: and viewDidAppear:.
        self.isTransitioning = YES;
        self.morphCurrentProgress = 0.0;
        BOOL playing = [self effectiveIsPlaying];
        self.currentArtworkPlayingState = playing;
        self.hasAnimatedArtworkScale = YES;
        CGFloat s = playing ? 1.0 : kPausedArtworkScale;
        self.artworkImageView.transform = CGAffineTransformMakeScale(s, s);
        self.artworkShadowPlate.transform = CGAffineTransformMakeScale(s, s);
        [self prepareInteractiveMorphForOpen:YES];
        [self applyMorphProgress:0.0];
    }
    [self updateFlowMotion];
}

- (void)animateMorphIn {
    if (self.isDismissing) return;
    CGRect fullBounds = self.view.bounds;
    [self.view layoutIfNeeded];

    if (UIAccessibilityIsReduceMotionEnabled() || CGRectIsEmpty(self.sourceMiniFrameInWindow)) {
        self.isTransitioning = NO;
        self.sheetView.frame = fullBounds;
        self.sheetView.layer.cornerRadius = 0.0;
        self.sheetView.alpha = 0.0;
        self.contentView.alpha = 1.0;
        self.dimView.alpha = 0.0;
        [UIView animateWithDuration:0.26 animations:^{
            self.sheetView.alpha = 1.0;
            self.dimView.alpha = 1.0;
        } completion:^(BOOL finished) {
            if (self.onMorphProgress) self.onMorphProgress(1.0);
            [self updateFlowMotion];
        }];
        return;
    }

    self.isTransitioning = YES;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;

    // Re-measure now that self.view.window and real safeAreaInsets are attached!
    [self prepareInteractiveMorphForOpen:YES];
    [self applyMorphProgress:0.0];

    __weak typeof(self) weakSelf = self;
    [self animateMorphToProgress:1.0 initialVelocity:0.0 duration:0.45 completion:^(BOOL finished) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self finishInteractiveMorphAtFull:YES];
        self.isTransitioning = NO;
        self.karaokeView.pausedForTransition = NO;
        [self updateProgressUI];
        [self updateFlowMotion];
    }];
}

- (void)dismissPlayerWithVelocity:(CGFloat)velocity completion:(void (^ _Nullable)(void))completion {
    if (self.isDismissing) return;
    self.isDismissing = YES;
    self.isTransitioning = YES;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;
    [self.updateTimer invalidate];
    self.updateTimer = nil;
    [self stopMorphDisplayLink];
    // Cancel active pan recognizers so no trailing Changed/Ended events race with dismissal.
    self.dismissPan.enabled = NO;
    self.dismissPan.enabled = YES;
    self.artworkPan.enabled = NO;
    self.artworkPan.enabled = YES;

    if (self.onBeginDismiss) self.onBeginDismiss();

    __weak typeof(self) weakSelf = self;
    void (^notifyDone)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self && !self.didInvokeDismiss) {
            self.didInvokeDismiss = YES;
            if (self.onDismiss) self.onDismiss();
        }
        if (completion) completion();
    };

    void (^finish)(void) = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self finishInteractiveMorphAtFull:NO];
        UIViewController *presenter = self.presentingViewController;
        if (presenter) {
            // Dismiss from presenter so any child menu/alert presented by self cannot swallow the dismiss.
            [presenter dismissViewControllerAnimated:NO completion:notifyDone];
        } else {
            notifyDone();
        }
    };

    if (UIAccessibilityIsReduceMotionEnabled() || CGRectIsEmpty(self.sourceMiniFrameInWindow)) {
        [UIView animateWithDuration:0.20 animations:^{
            self.sheetView.alpha = 0.0;
            self.dimView.alpha = 0.0;
        } completion:^(BOOL finished) {
            if (self.onMorphProgress) self.onMorphProgress(0.0);
            finish();
        }];
        return;
    }

    BOOL alreadyStarted = (self.morphFlyingCover != nil || self.morphCurrentProgress < 0.999);
    if (!alreadyStarted) {
        [self prepareInteractiveMorphForOpen:NO];
        [self applyMorphProgress:1.0];
    }

    CGFloat h = MAX(1.0, self.view.bounds.size.height);
    // Clamp <= 0 so dismissing never briefly bounces back upward if the user flicks slightly up on release.
    CGFloat initVelT = fmin(0.0, -(velocity / (h * 0.78)));
    [self animateMorphToProgress:0.0 initialVelocity:initVelT duration:0.42 completion:^(BOOL finished) {
        finish();
    }];
}

#pragma mark - Layout

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    self.dimView.frame = bounds;
    if (!self.isDismissing && !self.isTransitioning) {
        self.sheetView.frame = bounds;
    }
    // Keep contentView and flowLayer at full screen bounds; sheetView.clipsToBounds masks them during morph.
    self.contentView.frame = bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.flowLayer.frame = bounds;
    [CATransaction commit];

    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    CGFloat padX = 24.0;
    CGFloat contentW = w - padX * 2.0;

    // Header row matching Chroma ref4: 44pt Liquid Glass circles left & right, centered context.
    CGFloat headerY = safe.top + 4.0;
    self.closeButton.frame = CGRectMake(16.0, headerY, kHeaderButtonSize, kHeaderButtonSize);
    self.moreButton.frame = CGRectMake(w - 16.0 - kHeaderButtonSize, headerY, kHeaderButtonSize, kHeaderButtonSize);
    self.moreMenuButton.frame = self.moreButton.bounds;
    CGFloat ctxX = CGRectGetMaxX(self.closeButton.frame) + 12.0;
    CGFloat ctxW = MAX(0.0, CGRectGetMinX(self.moreButton.frame) - ctxX - 12.0);
    self.contextLabel.frame = CGRectMake(ctxX, headerY + (kHeaderButtonSize - 18.0) * 0.5, ctxW, 18.0);

    // Footer row matching Chroma PlayerFooter.x: 3 subtle bare glyphs at 0.2, 0.5, 0.8 width.
    CGFloat footerCenterY = h - MAX(safe.bottom + kFooterAboveSafeArea + 1.0, kFooterMinBottom);
    CGFloat footSize = 44.0;
    self.commentsButton.frame = CGRectMake(round(w * 0.20) - footSize * 0.5, footerCenterY - footSize * 0.5, footSize, footSize);
    self.routePickerView.bounds = CGRectMake(0.0, 0.0, footSize, footSize);
    self.routePickerView.center = CGPointMake(round(w * 0.50), footerCenterY);
    self.queueButton.frame = CGRectMake(round(w * 0.80) - footSize * 0.5, footerCenterY - footSize * 0.5, footSize, footSize);

    // Transport row matching Chroma Toromi Hearts 2 (prev/next at centerX +/- 82pt).
    CGFloat transportCenterY = footerCenterY - 82.0;
    CGFloat transportH = 68.0;
    CGFloat transportY = transportCenterY - transportH * 0.5;
    CGFloat centerX = w * 0.5;
    self.playPauseButton.frame = CGRectMake(centerX - 38.0, transportY, 76.0, transportH);
    self.playGlyphView.frame = self.playPauseButton.bounds;
    self.prevButton.frame = CGRectMake(centerX - 82.0 - 28.0, transportY, 56.0, transportH);
    self.nextButton.frame = CGRectMake(centerX + 82.0 - 28.0, transportY, 56.0, transportH);
    self.shuffleButton.frame = CGRectMake(padX - 11.0, transportCenterY - 22.0, 44.0, 44.0);
    self.repeatButton.frame = CGRectMake(w - padX - 33.0, transportCenterY - 22.0, 44.0, 44.0);
    self.shuffleDot.frame = CGRectMake(CGRectGetMidX(self.shuffleButton.frame) - 2.0, CGRectGetMaxY(self.shuffleButton.frame) - 5.0, 4.0, 4.0);
    self.repeatDot.frame = CGRectMake(CGRectGetMidX(self.repeatButton.frame) - 2.0, CGRectGetMaxY(self.repeatButton.frame) - 5.0, 4.0, 4.0);

    // Scrubber + monospaced timestamps (generous 40pt vertical touch height so dragging never misses).
    CGFloat scrubCenterY = transportCenterY - 76.0;
    self.scrubber.frame = CGRectMake(padX, scrubCenterY - 20.0, contentW, 40.0);
    CGFloat timeY = scrubCenterY + 9.0;
    self.elapsedLabel.frame = CGRectMake(padX, timeY, 76.0, 15.0);
    self.remainingLabel.frame = CGRectMake(w - padX - 76.0, timeY, 76.0, 15.0);

    // Title, tappable artist row, and trailing Download + Like circle buttons (Chroma/Apple Music placement).
    CGFloat infoY = scrubCenterY - 70.0;
    CGFloat likeSide = 36.0;
    CGFloat likeCenterX = w - padX - likeSide * 0.5;
    CGFloat likeGap = 10.0;
    CGFloat downloadCenterX = likeCenterX - likeSide - likeGap;
    CGFloat infoTextW = MAX(0.0, contentW - (likeSide * 2.0 + likeGap) - 12.0);
    self.baseTitleFrame = CGRectMake(padX, infoY, infoTextW, 26.0);
    self.baseArtistFrame = CGRectMake(padX, infoY + 24.0, infoTextW, 28.0);
    self.titleLabel.bounds = CGRectMake(0.0, 0.0, infoTextW, 26.0);
    self.titleLabel.center = CGPointMake(CGRectGetMidX(self.baseTitleFrame), CGRectGetMidY(self.baseTitleFrame));
    self.artistButton.bounds = CGRectMake(0.0, 0.0, infoTextW, 28.0);
    self.artistButton.center = CGPointMake(CGRectGetMidX(self.baseArtistFrame), CGRectGetMidY(self.baseArtistFrame));
    self.likeButton.bounds = CGRectMake(0.0, 0.0, likeSide, likeSide);
    self.likeButton.center = CGPointMake(likeCenterX, infoY + 26.0);
    if (self.likeButton.subviews.firstObject != self.likeGlassView) {
        [self.likeButton insertSubview:self.likeGlassView atIndex:0];
    }
    self.likeGlassView.frame = self.likeButton.bounds;
    KyoSCShapeGlass(self.likeGlassView, likeSide * 0.5, YES);
    self.likeGlyphView.frame = self.likeButton.bounds;

    self.downloadButton.bounds = CGRectMake(0.0, 0.0, likeSide, likeSide);
    self.downloadButton.center = CGPointMake(downloadCenterX, infoY + 26.0);
    if (self.downloadButton.subviews.firstObject != self.downloadGlassView) {
        [self.downloadButton insertSubview:self.downloadGlassView atIndex:0];
    }
    self.downloadGlassView.frame = self.downloadButton.bounds;
    KyoSCShapeGlass(self.downloadGlassView, likeSide * 0.5, YES);
    self.downloadGlyphView.frame = self.downloadButton.bounds;
    self.downloadProgressLayer.frame = CGRectInset(self.downloadButton.bounds, 1.0, 1.0);
    self.downloadProgressLayer.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.downloadProgressLayer.bounds, 1.5, 1.5)].CGPath;

    CGFloat toastW = MIN(contentW, 260.0);
    self.toastLabel.frame = CGRectMake(round((w - toastW) * 0.5), CGRectGetMaxY(self.closeButton.frame) + 6.0, toastW, 26.0);
    BOOL showExplicit = !self.explicitBadgeView.hidden;
    CGFloat artistX = 0.0;
    if (showExplicit) {
        self.explicitBadgeView.frame = CGRectMake(0.0, 7.0, 14.0, 14.0);
        artistX = 19.0;
    }
    CGFloat maxArtistW = MAX(0.0, infoTextW - artistX);
    CGSize artistFit = [self.artistLabel sizeThatFits:CGSizeMake(maxArtistW, 20.0)];
    self.artistLabel.frame = CGRectMake(artistX, 4.0, MIN(maxArtistW, artistFit.width), 20.0);

    // Hero artwork centered cleanly in the open canvas.
    CGFloat topLimit = CGRectGetMaxY(self.closeButton.frame) + 20.0;
    CGFloat bottomLimit = infoY - 28.0;
    CGFloat availH = MAX(140.0, bottomLimit - topLimit);
    CGFloat artSide = MIN(contentW, MIN(availH, 360.0));
    CGRect artBounds = CGRectMake(0.0, 0.0, artSide, artSide);
    CGPoint artCenter = CGPointMake(centerX, topLimit + availH * 0.5);
    self.baseArtworkFrame = CGRectMake(artCenter.x - artSide * 0.5, artCenter.y - artSide * 0.5, artSide, artSide);
    self.artworkShadowPlate.bounds = artBounds;
    self.artworkShadowPlate.center = artCenter;
    self.artworkImageView.bounds = artBounds;
    self.artworkImageView.center = artCenter;

    // Compact lyrics geometry matching Apple Music's player lyrics layout.
    CGFloat thumbY = CGRectGetMaxY(self.closeButton.frame) + kLyricsThumbTop;
    self.compactThumbFrame = CGRectMake(padX, thumbY, kLyricsThumbSide, kLyricsThumbSide);
    CGFloat baseRowCenterY = infoY + 26.0;
    self.lyricsTitleShiftX = kLyricsThumbSide + kLyricsThumbGap;
    self.lyricsTitleShiftY = round(CGRectGetMidY(self.compactThumbFrame) - baseRowCenterY);
    self.lyricsLikeShiftY = self.lyricsTitleShiftY;
    CGFloat stageTop = CGRectGetMaxY(self.compactThumbFrame) + kLyricsTop;
    CGFloat stageH = MAX(120.0, CGRectGetMinY(self.scrubber.frame) - kLyricsBottom - stageTop);
    self.lyricsStageFrame = CGRectMake(0.0, stageTop, w, stageH);
    self.lyricsStageView.bounds = CGRectMake(0.0, 0.0, w, stageH);
    self.lyricsStageView.center = CGPointMake(w * 0.5, stageTop + stageH * 0.5);
    self.karaokeView.frame = self.lyricsStageView.bounds;

    if (!self.lyricsAnimating) {
        [self applyLyricsLayoutState];
    }
    if (self.isTransitioning && !self.isDismissing && self.morphFromOpenCover && self.morphCurrentProgress < 0.05) {
        [self measureMorphEndpointsForOpen:YES];
        [self applyMorphProgress:self.morphCurrentProgress];
    }
}

#pragma mark - Now playing refresh

- (void)applyFlowPalette:(nullable KyoSCArtworkPalette *)palette animated:(BOOL)animated {
    if (!palette || palette.flowColors.count < 5) return;
    [self.flowLayer setColors:palette.flowColors animated:animated];
    if (self.flowLayer.baseColor) {
        self.sheetView.backgroundColor = self.flowLayer.baseColor;
    }
}

- (void)handleTrackChanged:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshNowPlaying:YES];
    });
}

- (void)updatePlaySymbol:(BOOL)playing animated:(BOOL)animated {
    NSString *sym = playing ? @"pause.fill" : @"play.fill";
    if ([sym isEqualToString:self.currentPlaySymbol]) return;
    self.currentPlaySymbol = sym;
    UIImage *image = [UIImage systemImageNamed:sym];
    Class transCls = NSClassFromString(@"NSSymbolReplaceContentTransition");
    Class optCls = NSClassFromString(@"NSSymbolEffectOptions");
    if (animated && image && self.playGlyphView.window && !UIAccessibilityIsReduceMotionEnabled() &&
        transCls && optCls &&
        [self.playGlyphView respondsToSelector:@selector(setSymbolImage:withContentTransition:options:)]) {
        id trans = [(Class)transCls transition];
        id opts = [(Class)optCls optionsWithSpeed:2.0];
        if (trans && opts) {
            [self.playGlyphView setSymbolImage:image withContentTransition:trans options:opts];
            return;
        }
    }
    self.playGlyphView.image = image;
}

- (void)updateLikeButtonState:(BOOL)liked animated:(BOOL)animated {
    if (self.currentLikedState == liked && animated) return;
    self.currentLikedState = liked;
    UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.5 weight:UIImageSymbolWeightMedium];
    NSString *sym = liked ? @"heart.fill" : @"heart";
    UIImage *img = [[UIImage systemImageNamed:sym withConfiguration:likeCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.likeGlyphView.image = img;
    self.likeGlyphView.tintColor = liked ? KyoSCAccentColor() : [UIColor colorWithWhite:1.0 alpha:0.92];
    KyoSCUpdateGlassTint(self.likeGlassView, YES, liked ? [KyoSCAccentColor() colorWithAlphaComponent:0.24] : [UIColor colorWithWhite:1.0 alpha:0.08]);
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        CGAffineTransform base = self.lyricsOpen ? CGAffineTransformMakeTranslation(0.0, self.lyricsLikeShiftY) : CGAffineTransformIdentity;
        self.likeButton.transform = CGAffineTransformScale(base, 0.78, 0.78);
        KyoSCSpringAnimate(0.58, 0.34, ^{
            self.likeButton.transform = base;
        }, nil);
    }
}

- (void)refreshNowPlaying:(BOOL)animated {
    if (self.inRefreshNowPlaying) return;
    self.inRefreshNowPlaying = YES;
    [self ensureItemChangedObserver];
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    id item = [bridge currentItem];

    BOOL trackChanged = NO;
    NSString *trackKey = [bridge currentTrackKey];
    if (trackKey.length > 0 && ![trackKey isEqualToString:self.currentTrackKey]) {
        self.currentTrackKey = trackKey;
        trackChanged = YES;
        KyoSCLyricsPrefetchCurrent();
        if (self.lyricsOpen) {
            [self.karaokeView resetTrack];
            BOOL nextHasLyrics = (KyoSCKaraokeLinesForTrack(trackKey) != nil);
            if (!nextHasLyrics) {
                // While the next track's lyrics are still being fetched or unavailable,
                // keep the full cover on screen and lock quote.bubble until lines arrive.
                [self setLyricsOpen:NO animated:animated];
            } else {
                [self updateLyricsContentVisibility];
            }
        }
    }

    NSString *title = [bridge currentTitle];
    NSString *artist = [bridge currentArtist];
    self.titleLabel.attributedText = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold],
        NSForegroundColorAttributeName: [UIColor whiteColor],
    }];
    self.artistLabel.text = artist;
    self.explicitBadgeView.hidden = !([KyoSCSettings showExplicitBadge] && [bridge isCurrentTrackExplicit]);
    self.contextLabel.text = artist.length > 0 ? artist : @"SoundCloud";
    [self.view setNeedsLayout];

    BOOL playing = [self effectiveIsPlaying];
    [self updatePlaySymbol:playing animated:animated];
    [self updateArtworkScaleForPlaying:playing animated:(animated || self.hasAnimatedArtworkScale)];
    self.hasAnimatedArtworkScale = YES;

    // Resolve and update artwork URL BEFORE calling updateProgressUI to avoid any re-entrancy.
    NSURL *artURL = [[KyoSCArtworkLoader sharedLoader] artworkURLForItem:item];
    if (trackChanged) {
        self.currentArtworkURL = nil;
        UIImage *cached = artURL ? [[KyoSCArtworkLoader sharedLoader] cachedImageForURL:artURL] : nil;
        KyoSCArtworkPalette *cachedPalette = artURL ? [[KyoSCArtworkLoader sharedLoader] cachedPaletteForURL:artURL] : nil;
        if (cached) {
            self.artworkImageView.image = cached;
            [self applyFlowPalette:cachedPalette animated:animated];
        } else {
            self.artworkImageView.image = nil;
        }
    }
    if (artURL && ![artURL isEqual:self.currentArtworkURL]) {
        self.currentArtworkURL = artURL;
        NSString *expectedTrackKey = [trackKey copy];
        __weak typeof(self) weakSelf = self;
        [[KyoSCArtworkLoader sharedLoader] loadImageForURL:artURL completion:^(UIImage *image, KyoSCArtworkPalette *palette) {
            if (![artURL isEqual:weakSelf.currentArtworkURL] ||
                (expectedTrackKey.length > 0 && ![expectedTrackKey isEqualToString:weakSelf.currentTrackKey])) return;
            [weakSelf applyFlowPalette:palette animated:YES];
            if (image) {
                [UIView transitionWithView:weakSelf.artworkImageView
                                  duration:0.28
                                   options:UIViewAnimationOptionTransitionCrossDissolve
                                animations:^{
                    weakSelf.artworkImageView.image = image;
                } completion:nil];
            }
        }];
    }

    [self updateLikeButtonState:[bridge effectiveIsLiked] animated:animated && !trackChanged];
    [self updateUtilityState];
    [self updateLyricsButtonStateAnimated:animated];
    [self updateProgressUI];
    [self updateFlowMotion];
    if (trackChanged && self.lyricsOpen && KyoSCKaraokeLinesForTrack(trackKey) != nil) {
        [self updateLyricsContentVisibility];
    }
    self.inRefreshNowPlaying = NO;
}

- (void)updateArtworkScaleForPlaying:(BOOL)playing animated:(BOOL)animated {
    if (self.isTransitioning || self.lyricsOpen || self.lyricsAnimating) return;
    if (self.hasAnimatedArtworkScale && self.currentArtworkPlayingState == playing) return;
    self.currentArtworkPlayingState = playing;
    CGFloat targetScale = playing ? 1.0 : (UIAccessibilityIsReduceMotionEnabled() ? kPausedArtworkScaleReduceMotion : kPausedArtworkScale);
    float targetOpacity = playing ? 0.50f : 0.28f;
    CGFloat targetRadius = playing ? 26.0 : 14.0;
    void (^apply)(void) = ^{
        CGAffineTransform t = CGAffineTransformMakeScale(targetScale, targetScale);
        self.artworkImageView.transform = t;
        self.artworkShadowPlate.transform = t;
        self.artworkShadowPlate.layer.shadowOpacity = targetOpacity;
        self.artworkShadowPlate.layer.shadowRadius = targetRadius;
    };
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        KyoSCSpringAnimate(1.0, 0.45, apply, nil);
    } else {
        apply();
    }
}

#pragma mark - In-player Lyrics (Apple Music-style layout)

- (CGAffineTransform)compactArtworkTransform {
    CGFloat baseW = self.baseArtworkFrame.size.width;
    if (baseW <= 0.0) return CGAffineTransformIdentity;
    CGFloat scale = self.compactThumbFrame.size.width / baseW;
    CGFloat dx = round(CGRectGetMidX(self.compactThumbFrame) - CGRectGetMidX(self.baseArtworkFrame));
    CGFloat dy = round(CGRectGetMidY(self.compactThumbFrame) - CGRectGetMidY(self.baseArtworkFrame));
    return CGAffineTransformConcat(CGAffineTransformMakeScale(scale, scale), CGAffineTransformMakeTranslation(dx, dy));
}

- (CGFloat)artworkCornerRadiusForOpen:(BOOL)open {
    if (!open) return kKyoSCRadiusArtwork;
    CGFloat baseW = self.baseArtworkFrame.size.width;
    CGFloat scale = baseW > 0.0 ? self.compactThumbFrame.size.width / baseW : 1.0;
    return scale > 0.0 ? kLyricsThumbRadius / scale : kKyoSCRadiusArtwork;
}

- (void)applyTitleClipMaskForView:(UIView *)view maxWidth:(CGFloat)maxWidth {
    CGRect bounds = view.bounds;
    if (maxWidth >= bounds.size.width - 0.5 || bounds.size.height < 1.0) {
        view.layer.mask = nil;
        return;
    }
    CAGradientLayer *mask = [view.layer.mask isKindOfClass:[CAGradientLayer class]] ? (CAGradientLayer *)view.layer.mask : nil;
    if (!mask) {
        mask = [CAGradientLayer layer];
        mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
        mask.startPoint = CGPointMake(0.0, 0.5);
        mask.endPoint = CGPointMake(1.0, 0.5);
        view.layer.mask = mask;
    }
    CGFloat w = MAX(0.0, maxWidth);
    CGFloat fade = MIN(kLyricsTitleFade, w);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.frame = CGRectMake(0.0, 0.0, w, bounds.size.height);
    mask.locations = @[@0.0, @(w > 0.0 ? (w - fade) / w : 0.0), @1.0];
    [CATransaction commit];
}

- (void)applyLyricsLayoutState {
    if (self.lyricsOpen) {
        CGAffineTransform thumbTx = [self compactArtworkTransform];
        self.artworkImageView.transform = thumbTx;
        self.artworkShadowPlate.transform = thumbTx;
        CGFloat r = [self artworkCornerRadiusForOpen:YES];
        self.artworkImageView.layer.cornerRadius = r;
        self.artworkShadowPlate.layer.cornerRadius = r;
        self.artworkShadowPlate.layer.shadowOpacity = 0.34f;
        self.artworkShadowPlate.layer.shadowRadius = 18.0;

        CGAffineTransform titleTx = CGAffineTransformMakeTranslation(round(self.lyricsTitleShiftX), round(self.lyricsTitleShiftY));
        self.titleLabel.transform = titleTx;
        self.artistButton.transform = titleTx;
        self.likeButton.transform = CGAffineTransformMakeTranslation(0.0, round(self.lyricsLikeShiftY));
        self.downloadButton.transform = CGAffineTransformMakeTranslation(0.0, round(self.lyricsLikeShiftY));
        CGFloat compactMaxW = MAX(0.0, self.baseTitleFrame.size.width - self.lyricsTitleShiftX);
        [self applyTitleClipMaskForView:self.titleLabel maxWidth:compactMaxW];
        [self applyTitleClipMaskForView:self.artistButton maxWidth:compactMaxW];
        self.contextLabel.alpha = 0.0;
    } else {
        CGFloat targetScale = self.currentArtworkPlayingState ? 1.0 : (UIAccessibilityIsReduceMotionEnabled() ? kPausedArtworkScaleReduceMotion : kPausedArtworkScale);
        CGAffineTransform restTx = CGAffineTransformMakeScale(targetScale, targetScale);
        self.artworkImageView.transform = restTx;
        self.artworkShadowPlate.transform = restTx;
        self.artworkImageView.layer.cornerRadius = kKyoSCRadiusArtwork;
        self.artworkShadowPlate.layer.cornerRadius = kKyoSCRadiusArtwork;
        self.artworkShadowPlate.layer.shadowOpacity = self.currentArtworkPlayingState ? 0.50f : 0.28f;
        self.artworkShadowPlate.layer.shadowRadius = self.currentArtworkPlayingState ? 26.0 : 14.0;

        self.titleLabel.transform = CGAffineTransformIdentity;
        self.artistButton.transform = CGAffineTransformIdentity;
        self.likeButton.transform = CGAffineTransformIdentity;
        self.downloadButton.transform = CGAffineTransformIdentity;
        self.titleLabel.layer.mask = nil;
        self.artistButton.layer.mask = nil;
        self.contextLabel.alpha = 1.0;
    }
}

- (void)updateLyricsContentVisibility {
    if (!self.lyricsOpen) {
        self.karaokeView.hidden = YES;
        return;
    }
    NSString *key = self.currentTrackKey;
    BOOL hasLines = key.length > 0 && KyoSCKaraokeLinesForTrack(key) != nil;
    if (hasLines) {
        self.karaokeView.hidden = NO;
        [self.karaokeView reloadCurrentTrack];
    } else {
        self.karaokeView.hidden = YES;
    }
}

- (void)updateLyricsButtonStateAnimated:(BOOL)animated {
    NSString *key = self.currentTrackKey;
    BOOL available = key.length > 0 && KyoSCKaraokeLinesForTrack(key) != nil;
    if (self.lyricsOpen && !available) {
        [self setLyricsOpen:NO animated:animated];
        return;
    }
    BOOL enabled = available;
    NSString *sym = self.lyricsOpen ? @"quote.bubble.fill" : @"quote.bubble";
    UIImageSymbolConfiguration *quoteCfg = [self lyricsSymbolConfiguration];
    UIColor *tint = self.lyricsOpen ? [UIColor whiteColor] : [UIColor colorWithWhite:1.0 alpha:0.65];
    CGFloat alpha = enabled ? 1.0 : 0.42;
    void (^apply)(void) = ^{
        self.commentsButton.enabled = enabled;
        self.commentsButton.alpha = alpha;
        [self.commentsButton setImage:[UIImage systemImageNamed:sym withConfiguration:quoteCfg] forState:UIControlStateNormal];
        self.commentsButton.tintColor = tint;
    };
    if (animated && self.commentsButton.window && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView transitionWithView:self.commentsButton duration:0.22 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)handleLyricsUpdated:(NSNotification *)note {
    NSString *updatedKey = note.userInfo[@"trackKey"];
    if (updatedKey.length && self.currentTrackKey.length && ![updatedKey isEqualToString:self.currentTrackKey]) return;
    BOOL available = self.currentTrackKey.length > 0 && KyoSCKaraokeLinesForTrack(self.currentTrackKey) != nil;
    if (self.lyricsOpen && !available) {
        [self setLyricsOpen:NO animated:YES];
        return;
    }
    [self updateLyricsButtonStateAnimated:YES];
    if (self.lyricsOpen) {
        [self updateLyricsContentVisibility];
    }
}

- (void)setLyricsOpen:(BOOL)open animated:(BOOL)animated {
    if (open == self.lyricsOpen) return;
    if (open && (!self.currentTrackKey.length || !KyoSCKaraokeLinesForTrack(self.currentTrackKey))) return;
    self.lyricsOpen = open;
    [self.view layoutIfNeeded];

    if (open) {
        KyoSCLyricsPrefetchCurrent();
        self.lyricsStageView.hidden = NO;
        self.lyricsStageView.alpha = 0.0;
        self.lyricsStageView.transform = CGAffineTransformMakeScale(kLyricsEnterScale, kLyricsEnterScale);
        [self updateLyricsContentVisibility];
    }

    [self updateLyricsButtonStateAnimated:animated];

    void (^move)(void) = ^{
        [self applyLyricsLayoutState];
    };
    void (^show)(void) = ^{
        self.lyricsStageView.alpha = open ? 1.0 : 0.0;
        self.lyricsStageView.transform = open ? CGAffineTransformIdentity : CGAffineTransformMakeScale(kLyricsEnterScale, kLyricsEnterScale);
    };
    void (^done)(BOOL) = ^(BOOL finished) {
        self.lyricsAnimating = NO;
        self.karaokeView.pausedForTransition = NO;
        if (!self.lyricsOpen) {
            self.lyricsStageView.hidden = YES;
            self.karaokeView.hidden = YES;
            [self updateArtworkScaleForPlaying:[self effectiveIsPlaying] animated:NO];
        }
    };

    if (!animated || UIAccessibilityIsReduceMotionEnabled()) {
        move();
        show();
        done(YES);
        return;
    }

    self.lyricsAnimating = YES;
    self.karaokeView.pausedForTransition = YES;
    KyoSCSpringAnimate(1.0, 0.45, move, done);
    [UIView animateWithDuration:(open ? kLyricsIn : kLyricsOut)
                          delay:(open ? kLyricsInDelay : 0.0)
                        options:UIViewAnimationOptionCurveEaseInOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:show
                     completion:nil];
}

- (UIMenu *)buildMoreMenu {
    __weak typeof(self) weakSelf = self;
    UIDeferredMenuElement *dynamic = [UIDeferredMenuElement elementWithUncachedProvider:^(void (^completion)(NSArray<UIMenuElement *> *elements)) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) { completion(@[]); return; }
        NSMutableArray<UIMenuElement *> *top = [NSMutableArray array];

        [top addObject:[UIAction actionWithTitle:@"Comments"
                                           image:[UIImage systemImageNamed:@"bubble.left"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            [self dismissPlayerWithVelocity:0.0 completion:^{
                if (self.onRequestNativeComments) self.onRequestNativeComments();
                else if (self.onRequestNativePlayer) self.onRequestNativePlayer();
            }];
        }]];

        [top addObject:[UIAction actionWithTitle:@"Download MP3"
                                           image:[UIImage systemImageNamed:@"arrow.down.circle"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            KyoSCDownloader *dl = [KyoSCDownloader sharedDownloader];
            if (dl.state == KyoSCDownloadStateResolving || dl.state == KyoSCDownloadStateDownloading) {
                [dl cancel];
            } else {
                [dl downloadCurrentTrack];
            }
        }]];

        [top addObject:[UIAction actionWithTitle:@"Open Native Player"
                                           image:[UIImage systemImageNamed:@"arrow.up.right.square"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            [self dismissPlayerWithVelocity:0.0 completion:^{
                if (self.onRequestNativePlayer) self.onRequestNativePlayer();
            }];
        }]];

        [top addObject:[UIAction actionWithTitle:@"Reload Lyrics"
                                           image:[UIImage systemImageNamed:@"arrow.clockwise"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            KyoSCLyricsReloadCurrent();
        }]];

        [top addObject:[UIAction actionWithTitle:@"KyoSC Settings"
                                           image:[UIImage systemImageNamed:@"slider.horizontal.3"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            [KyoSCSettings presentFromViewController:self];
        }]];

        completion(top);
    }];
    return [UIMenu menuWithChildren:@[dynamic]];
}

- (void)updateUtilityState {
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    BOOL shuffled = [bridge effectiveShuffled];
    self.shuffleButton.tintColor = shuffled ? KyoSCAccentColor() : [UIColor colorWithWhite:1.0 alpha:0.84];
    self.shuffleDot.hidden = !shuffled;

    NSInteger repeat = [bridge effectiveRepeatMode];
    UIImageSymbolConfiguration *repeatCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightRegular];
    NSString *sym = (repeat == 1) ? @"repeat.1" : @"repeat";
    [self.repeatButton setImage:[UIImage systemImageNamed:sym withConfiguration:repeatCfg] forState:UIControlStateNormal];
    self.repeatButton.tintColor = (repeat != 0) ? KyoSCAccentColor() : [UIColor colorWithWhite:1.0 alpha:0.84];
    self.repeatDot.hidden = (repeat == 0);
}

- (void)updateProgressUI {
    if (self.isTransitioning || self.isDismissing) return;
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    NSString *liveKey = [bridge currentTrackKey];
    if (liveKey.length > 0 && ![liveKey isEqualToString:self.currentTrackKey]) {
        [self refreshNowPlaying:YES];
        return;
    }
    if (!self.currentArtworkURL && !self.inRefreshNowPlaying) {
        id item = [bridge currentItem];
        NSURL *lateURL = [[KyoSCArtworkLoader sharedLoader] artworkURLForItem:item];
        if (lateURL) {
            self.currentArtworkURL = lateURL;
            NSString *expectedTrackKey = [self.currentTrackKey copy];
            __weak typeof(self) weakSelf = self;
            [[KyoSCArtworkLoader sharedLoader] loadImageForURL:lateURL completion:^(UIImage *image, KyoSCArtworkPalette *palette) {
                if (![lateURL isEqual:weakSelf.currentArtworkURL] ||
                    (expectedTrackKey.length > 0 && ![expectedTrackKey isEqualToString:weakSelf.currentTrackKey])) return;
                [weakSelf applyFlowPalette:palette animated:YES];
                if (image) {
                    [UIView transitionWithView:weakSelf.artworkImageView
                                      duration:0.28
                                       options:UIViewAnimationOptionTransitionCrossDissolve
                                    animations:^{
                        weakSelf.artworkImageView.image = image;
                    } completion:nil];
                }
            }];
        }
    }
    BOOL playing = [self effectiveIsPlaying];
    [self updateArtworkScaleForPlaying:playing animated:YES];
    [self updatePlaySymbol:playing animated:YES];
    if (self.flowLayer.moving != (playing && !self.isTransitioning && !self.isDismissing && !UIAccessibilityIsReduceMotionEnabled() && !NSProcessInfo.processInfo.lowPowerModeEnabled && UIApplication.sharedApplication.applicationState == UIApplicationStateActive)) {
        [self updateFlowMotion];
    }

    if (self.scrubber.scrubbing) return;
    NSTimeInterval dur = [bridge playableDuration];
    NSTimeInterval prog = [bridge effectiveProgressDuration];
    CGFloat ratio = (dur > 0.0) ? (CGFloat)fmax(0.0, fmin(1.0, prog / dur)) : 0.0;
    self.scrubber.value = ratio;
    self.elapsedLabel.text = KyoSCFormatDuration(prog);
    self.remainingLabel.text = [NSString stringWithFormat:@"-%@", KyoSCFormatDuration(MAX(0.0, dur - prog))];
}

#pragma mark - Actions

- (void)handleButtonDown:(UIButton *)sender { KyoSCApplyPressScale(sender, YES, 0.88); }
- (void)handleButtonCancel:(UIButton *)sender { KyoSCApplyPressScale(sender, NO, 1.0); }

- (void)handleLikeDown:(UIControl *)sender { KyoSCApplyPressScale(sender, YES, 0.88); }
- (void)handleLikeCancel:(UIControl *)sender { KyoSCApplyPressScale(sender, NO, 1.0); }
- (void)handleLikeTapped:(UIControl *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    [[KyoSCPlaybackBridge shared] toggleLike];
    [self updateLikeButtonState:[[KyoSCPlaybackBridge shared] effectiveIsLiked] animated:YES];
}

- (void)handleDownloadDown:(UIControl *)sender { KyoSCApplyPressScale(sender, YES, 0.88); }
- (void)handleDownloadCancel:(UIControl *)sender { KyoSCApplyPressScale(sender, NO, 1.0); }
- (void)handleDownloadTapped:(UIControl *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    KyoSCDownloader *dl = [KyoSCDownloader sharedDownloader];
    if (dl.state == KyoSCDownloadStateResolving || dl.state == KyoSCDownloadStateDownloading) {
        [dl cancel];
    } else {
        [dl downloadCurrentTrack];
    }
    [self updateDownloadButtonState];
}

- (void)handleDownloadStateChanged:(NSNotification *)note {
    [self updateDownloadButtonState];
    KyoSCDownloader *dl = [KyoSCDownloader sharedDownloader];
    if (dl.state == KyoSCDownloadStateFinished) {
        [self showToast:[NSString stringWithFormat:@"Saved: %@", dl.lastSavedPath.lastPathComponent ?: @"MP3"]];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (dl.state == KyoSCDownloadStateFinished) {
                [dl cancel];
                [weakSelf updateDownloadButtonState];
            }
        });
    } else if (dl.state == KyoSCDownloadStateFailed) {
        [self showToast:dl.lastError ?: @"Download failed"];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (dl.state == KyoSCDownloadStateFailed) {
                [dl cancel];
                [weakSelf updateDownloadButtonState];
            }
        });
    }
}

- (void)showToast:(nullable NSString *)text {
    if (text.length == 0) return;
    self.toastLabel.text = [@"  " stringByAppendingFormat:@"%@  ", text];
    self.toastLabel.alpha = 1.0;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.35 animations:^{
            weakSelf.toastLabel.alpha = 0.0;
        }];
    });
}

- (void)updateDownloadButtonState {
    KyoSCDownloader *dl = [KyoSCDownloader sharedDownloader];
    KyoSCDownloadState state = dl.state;
    BOOL busy = (state == KyoSCDownloadStateResolving || state == KyoSCDownloadStateDownloading);
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightMedium];
    NSString *sym = busy ? @"xmark" : @"arrow.down.circle";
    if (state == KyoSCDownloadStateFinished) sym = @"checkmark";
    self.downloadGlyphView.image = [[UIImage systemImageNamed:sym withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.downloadGlyphView.tintColor = (state == KyoSCDownloadStateFinished) ? KyoSCAccentColor() : [UIColor colorWithWhite:1.0 alpha:0.92];
    self.downloadProgressLayer.hidden = !(state == KyoSCDownloadStateDownloading || state == KyoSCDownloadStateResolving);
    if (state == KyoSCDownloadStateResolving) {
        self.downloadProgressLayer.strokeEnd = 0.12;
    } else if (state == KyoSCDownloadStateDownloading) {
        self.downloadProgressLayer.strokeEnd = MAX(0.02, MIN(1.0, (double)dl.progress));
    } else {
        self.downloadProgressLayer.strokeEnd = 0.0;
    }
    if (busy && state == KyoSCDownloadStateDownloading) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf updateDownloadButtonState];
        });
    }
}

- (void)handleCloseTapped:(id)sender {
    [self dismissPlayerWithVelocity:0.0 completion:nil];
}

- (void)handlePlayPauseTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    BOOL nextPlaying = ![self effectiveIsPlaying];
    [[KyoSCPlaybackBridge shared] setPlaying:nextPlaying];
    [self updatePlaySymbol:nextPlaying animated:YES];
    [self updateArtworkScaleForPlaying:nextPlaying animated:YES];
    [self updateFlowMotion];
}

- (void)handleNextTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    [[KyoSCPlaybackBridge shared] playNext];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *delay in @[@0.18, @0.5, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf refreshNowPlaying:YES];
        });
    }
}

- (void)handlePrevTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    [[KyoSCPlaybackBridge shared] playPrevious];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *delay in @[@0.18, @0.5, @1.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf refreshNowPlaying:YES];
        });
    }
}

- (void)handleShuffleTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.selectionHaptic selectionChanged];
    [[KyoSCPlaybackBridge shared] toggleShuffle];
    [self updateUtilityState];
}

- (void)handleRepeatTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.selectionHaptic selectionChanged];
    [[KyoSCPlaybackBridge shared] toggleRepeatMode];
    [self updateUtilityState];
}

- (void)handleArtistDown:(UIButton *)sender {
    [UIView animateWithDuration:0.10 animations:^{
        self.artistLabel.alpha = 0.55;
        self.explicitBadgeView.alpha = 0.55;
    }];
}

- (void)handleArtistCancel:(UIButton *)sender {
    [UIView animateWithDuration:0.20 animations:^{
        self.artistLabel.alpha = 1.0;
        self.explicitBadgeView.alpha = 1.0;
    }];
}

- (void)handleArtistTapped:(id)sender {
    [self handleArtistCancel:nil];
    [self.selectionHaptic selectionChanged];
    [self dismissPlayerWithVelocity:0.0 completion:^{
        if (self.onRequestArtistProfile) {
            self.onRequestArtistProfile();
        } else {
            [[KyoSCPlaybackBridge shared] openArtistProfile];
        }
    }];
}

- (void)handleMoreMenuDown:(UIButton *)sender {
    KyoSCApplyPressScale(self.moreButton, YES, 0.90);
}

- (void)handleMoreMenuUp:(UIButton *)sender {
    KyoSCApplyPressScale(self.moreButton, NO, 1.0);
}

- (void)handleArtworkTapped:(UITapGestureRecognizer *)tap {
    if (self.lyricsOpen) {
        [self.selectionHaptic selectionChanged];
        [self setLyricsOpen:NO animated:YES];
    }
}

- (void)handleCommentsTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    if (!self.lyricsOpen && (!self.currentTrackKey.length || !KyoSCKaraokeLinesForTrack(self.currentTrackKey))) {
        return;
    }
    [self.selectionHaptic selectionChanged];
    [self setLyricsOpen:!self.lyricsOpen animated:YES];
}

- (void)handleQueueTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.selectionHaptic selectionChanged];
    [self dismissPlayerWithVelocity:0.0 completion:^{
        if (self.onRequestNativePlayer) self.onRequestNativePlayer();
    }];
}

- (void)handleScrubberChanged:(KyoSCGlassScrubber *)sender {
    NSTimeInterval dur = [[KyoSCPlaybackBridge shared] playableDuration];
    NSTimeInterval target = dur * sender.value;
    self.elapsedLabel.text = KyoSCFormatDuration(target);
    self.remainingLabel.text = [NSString stringWithFormat:@"-%@", KyoSCFormatDuration(MAX(0.0, dur - target))];
}

- (void)handleScrubberEnded:(KyoSCGlassScrubber *)sender {
    NSTimeInterval dur = [[KyoSCPlaybackBridge shared] playableDuration];
    if (dur > 0.0) {
        NSTimeInterval target = dur * sender.value;
        [[KyoSCPlaybackBridge shared] seekToTime:target];
        self.elapsedLabel.text = KyoSCFormatDuration(target);
        self.remainingLabel.text = [NSString stringWithFormat:@"-%@", KyoSCFormatDuration(MAX(0.0, dur - target))];
    }
}

#pragma mark - Gestures

- (void)handleDismissPan:(UIPanGestureRecognizer *)gesture {
    if (self.isDismissing) return;
    CGPoint tx = [gesture translationInView:self.view];
    CGPoint vel = [gesture velocityInView:self.view];
    CGFloat h = MAX(1.0, self.view.bounds.size.height);
    CGFloat span = h * 0.78;

    if (gesture.state == UIGestureRecognizerStateBegan) {
        BOOL wasInOpenMorph = (self.isTransitioning && self.morphLink != nil);
        [self stopMorphDisplayLink];
        self.isTransitioning = YES;
        self.flowLayer.moving = NO;
        self.karaokeView.pausedForTransition = YES;
        if (wasInOpenMorph) {
            self.morphDragStartProgress = self.morphCurrentProgress;
        } else {
            self.morphDragStartProgress = 1.0;
            self.morphCurrentProgress = 1.0;
            [self prepareInteractiveMorphForOpen:NO];
            [self applyMorphProgress:1.0];
        }
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat t = fmin(1.0, fmax(0.0, self.morphDragStartProgress - (tx.y / span)));
        [self applyMorphProgress:t];
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGFloat projectedDrag = tx.y + KyoSCProjectMomentum(vel.y, 0.996);
        CGFloat projectedT = self.morphDragStartProgress - (projectedDrag / span);
        BOOL shouldDismiss = (gesture.state == UIGestureRecognizerStateEnded) &&
                             (projectedT < 0.72 || vel.y > 720.0);
        if (shouldDismiss) {
            [self dismissPlayerWithVelocity:vel.y completion:nil];
        } else {
            CGFloat initVelT = -(vel.y / span);
            __weak typeof(self) weakSelf = self;
            [self animateMorphToProgress:1.0 initialVelocity:initVelT duration:0.38 completion:^(BOOL finished) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                [self finishInteractiveMorphAtFull:YES];
                self.isTransitioning = NO;
                self.karaokeView.pausedForTransition = NO;
                [self updateProgressUI];
                [self updateFlowMotion];
            }];
        }
    }
}

- (void)animateArtworkSlideWithDirection:(NSInteger)direction {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CGFloat dir = (direction < 0) ? -1.0 : 1.0; // +1 next: exits left, enters right
    UIView *snap = [self.artworkImageView snapshotViewAfterScreenUpdates:NO];
    if (snap) {
        snap.bounds = self.artworkImageView.bounds;
        snap.center = self.artworkImageView.center;
        snap.transform = self.artworkImageView.transform;
        snap.layer.cornerRadius = self.artworkImageView.layer.cornerRadius;
        snap.layer.cornerCurve = kCACornerCurveContinuous;
        snap.clipsToBounds = YES;
        [self.contentView insertSubview:snap belowSubview:self.artworkImageView];
        [UIView animateWithDuration:0.28 delay:0.0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
            snap.transform = CGAffineTransformConcat(
                CGAffineTransformMakeScale(0.90, 0.90),
                CGAffineTransformMakeTranslation(-dir * self.view.bounds.size.width * 0.65, 0.0));
            snap.alpha = 0.0;
        } completion:^(BOOL finished) {
            [snap removeFromSuperview];
        }];
    }
    CGFloat s = [self restingArtworkScale];
    [self.artworkImageView.layer removeAllAnimations];
    [self.artworkShadowPlate.layer removeAllAnimations];
    self.artworkImageView.transform = CGAffineTransformConcat(
        CGAffineTransformMakeScale(s * 0.92, s * 0.92),
        CGAffineTransformMakeTranslation(dir * 72.0, 0.0));
    self.artworkShadowPlate.transform = self.artworkImageView.transform;
    self.artworkImageView.alpha = 0.0;
    self.artworkShadowPlate.alpha = 0.0;
    KyoSCSpringAnimate(1.0, 0.42, ^{
        CGAffineTransform t = CGAffineTransformMakeScale(s, s);
        self.artworkImageView.transform = t;
        self.artworkShadowPlate.transform = t;
        self.artworkImageView.alpha = 1.0;
        self.artworkShadowPlate.alpha = 1.0;
    }, nil);
}

- (void)handleArtworkPan:(UIPanGestureRecognizer *)gesture {
    if (self.lyricsOpen || self.lyricsAnimating || self.isTransitioning || self.isDismissing) return;
    CGPoint tx = [gesture translationInView:self.view];
    CGPoint vel = [gesture velocityInView:self.view];
    CGFloat s = [self restingArtworkScale];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self.artworkImageView.layer removeAllAnimations];
        [self.artworkShadowPlate.layer removeAllAnimations];
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat d = 160.0;
        CGFloat rx = (tx.x * d * 0.68) / (d + 0.68 * fabs(tx.x));
        CGAffineTransform t = CGAffineTransformConcat(
            CGAffineTransformMakeScale(s, s),
            CGAffineTransformMakeTranslation(rx, 0.0));
        self.artworkImageView.transform = t;
        self.artworkShadowPlate.transform = t;
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGFloat projected = tx.x + KyoSCProjectMomentum(vel.x, 0.99);
        if (gesture.state == UIGestureRecognizerStateEnded && (projected < -110.0 || projected > 110.0)) {
            BOOL goNext = (projected < 0.0);
            [self.impactHaptic impactOccurred];
            [self animateArtworkSlideWithDirection:(goNext ? 1 : -1)];
            if (goNext) [[KyoSCPlaybackBridge shared] playNext];
            else [[KyoSCPlaybackBridge shared] playPrevious];
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.16 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf refreshNowPlaying:YES];
            });
            return;
        }
        KyoSCSpringAnimate(1.0, 0.36, ^{
            CGAffineTransform t = CGAffineTransformMakeScale(s, s);
            self.artworkImageView.transform = t;
            self.artworkShadowPlate.transform = t;
        }, nil);
    }
}

@end
