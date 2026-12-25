#import "KyoSCGlassPlayerViewController.h"
#import "KyoSCGlass.h"
#import "KyoSCLyrics.h"
#import "KyoSCKaraokeView.h"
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

@interface KyoSCGlassScrubber : UIControl
@property (nonatomic, assign) CGFloat value; // 0..1
@property (nonatomic, assign, readonly) BOOL scrubbing;
@end

@interface KyoSCGlassScrubber ()
@property (nonatomic, strong) UIView *trackView;
@property (nonatomic, strong) UIView *fillView;
@property (nonatomic, assign, readwrite) BOOL scrubbing;
@property (nonatomic, assign) CGFloat trackHeight;
@end

@implementation KyoSCGlassScrubber

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        _trackHeight = 7.0;

        _trackView = [[UIView alloc] init];
        _trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
        _trackView.layer.cornerCurve = kCACornerCurveContinuous;
        _trackView.clipsToBounds = YES;
        _trackView.userInteractionEnabled = NO;
        [self addSubview:_trackView];

        _fillView = [[UIView alloc] init];
        _fillView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.94];
        _fillView.userInteractionEnabled = NO;
        [_trackView addSubview:_fillView];
    }
    return self;
}

- (void)setValue:(CGFloat)value {
    _value = fmax(0.0, fmin(1.0, value));
    [self updateFillLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    self.trackView.frame = CGRectMake(0.0, (h - self.trackHeight) * 0.5, w, self.trackHeight);
    self.trackView.layer.cornerRadius = self.trackHeight * 0.5;
    [self updateFillLayout];
}

- (void)updateFillLayout {
    CGRect tb = self.trackView.bounds;
    self.fillView.frame = CGRectMake(0.0, 0.0, tb.size.width * self.value, tb.size.height);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    self.scrubbing = YES;
    [self updateValueForTouch:touch];
    KyoSCSpringAnimate(0.84, 0.24, ^{
        self.trackHeight = 12.0;
        self.trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.30];
        self.fillView.backgroundColor = [UIColor whiteColor];
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchDown];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self updateValueForTouch:touch];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
    return YES;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (touch) [self updateValueForTouch:touch];
    self.scrubbing = NO;
    KyoSCSpringAnimate(0.90, 0.30, ^{
        self.trackHeight = 7.0;
        self.trackView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.22];
        self.fillView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.94];
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event {
    self.scrubbing = NO;
    KyoSCSpringAnimate(0.90, 0.30, ^{
        self.trackHeight = 7.0;
        [self layoutSubviews];
    }, nil);
    [self sendActionsForControlEvents:UIControlEventTouchCancel];
}

- (void)updateValueForTouch:(UITouch *)touch {
    CGFloat w = MAX(1.0, self.bounds.size.width);
    self.value = [touch locationInView:self].x / w;
}

@end

// Circular Liquid Glass button (Apple Music-style player header):
// glass view lives at subview index 0 (never zPosition = -1) so UIKit does not refract
// the button glyph into its own backdrop on iOS 26/27.
@interface KyoSCGlassCircleButton : UIControl
@property (nonatomic, strong) UIVisualEffectView *glassView;
@property (nonatomic, strong) UIImageView *glyphView;
@end

@implementation KyoSCGlassCircleButton

- (instancetype)initWithSymbol:(NSString *)symbol pointSize:(CGFloat)pointSize {
    self = [super initWithFrame:CGRectMake(0.0, 0.0, kHeaderButtonSize, kHeaderButtonSize)];
    if (self) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _glassView = KyoSCMakeGlassView(kHeaderButtonSize * 0.5, YES, YES, nil);
        _glassView.userInteractionEnabled = NO;
        _glassView.accessibilityElementsHidden = YES;
        [self insertSubview:_glassView atIndex:0];

        _glyphView = [[UIImageView alloc] init];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightRegular];
        _glyphView.image = [UIImage systemImageNamed:symbol withConfiguration:cfg];
        _glyphView.tintColor = [UIColor whiteColor];
        _glyphView.contentMode = UIViewContentModeCenter;
        _glyphView.userInteractionEnabled = NO;
        [self addSubview:_glyphView];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.subviews.firstObject != self.glassView) {
        [self insertSubview:self.glassView atIndex:0];
    }
    self.glassView.frame = self.bounds;
    KyoSCShapeGlass(self.glassView, self.bounds.size.height * 0.5, YES);
    self.glyphView.frame = self.bounds;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    KyoSCApplyPressScale(self, highlighted, 0.90);
}

@end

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
@property (nonatomic, strong) UIButton *likeButton;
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
    _sheetView.layer.cornerCurve = kCACornerCurveContinuous;
    _sheetView.layer.cornerRadius = KyoSCScreenCornerRadius();
    [self.view addSubview:_sheetView];

    // Animated fluid artwork field (Apple Music-style flowing artwork backdrop).
    _flowLayer = [KyoSCFlowLayer layer];
    [_sheetView.layer addSublayer:_flowLayer];

    _contentView = [[UIView alloc] initWithFrame:_sheetView.bounds];
    _contentView.backgroundColor = [UIColor clearColor];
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

    [self refreshNowPlaying:NO];

    [self ensureItemChangedObserver];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handleLyricsUpdated:) name:KyoSCLyricsDidUpdateNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handlePlaybackStateChanged:) name:KyoSCPlaybackStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIApplicationWillResignActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateFlowMotion) name:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil];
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
    _artworkImageView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    UIImageSymbolConfiguration *noteCfg = [UIImageSymbolConfiguration configurationWithPointSize:72.0 weight:UIImageSymbolWeightLight];
    _artworkImageView.image = [UIImage systemImageNamed:@"music.note" withConfiguration:noteCfg];
    _artworkImageView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.42];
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

    UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.5 weight:UIImageSymbolWeightMedium];
    _likeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _likeButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    _likeButton.layer.cornerRadius = 18.0;
    _likeButton.layer.cornerCurve = kCACornerCurveContinuous;
    _likeButton.tintColor = [UIColor colorWithWhite:1.0 alpha:0.90];
    [_likeButton setImage:[[UIImage systemImageNamed:@"heart" withConfiguration:likeCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    [_likeButton addTarget:self action:@selector(handleButtonDown:) forControlEvents:UIControlEventTouchDown];
    [_likeButton addTarget:self action:@selector(handleButtonCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_likeButton addTarget:self action:@selector(handleLikeTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_contentView addSubview:_likeButton];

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
    self.dismissPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleDismissPan:)];
    self.dismissPan.delegate = self;
    [_sheetView addGestureRecognizer:self.dismissPan];

    UIPanGestureRecognizer *artPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtworkPan:)];
    [_artworkImageView addGestureRecognizer:artPan];
    [self.dismissPan requireGestureRecognizerToFail:artPan];

    UITapGestureRecognizer *artTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtworkTapped:)];
    [_artworkImageView addGestureRecognizer:artTap];
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.dismissPan) {
        if ([touch.view isDescendantOfView:self.scrubber] ||
            [touch.view isDescendantOfView:self.artworkImageView] ||
            [touch.view isDescendantOfView:self.artistButton] ||
            [touch.view isKindOfClass:[UIControl class]] ||
            (self.lyricsOpen && [touch.view isDescendantOfView:self.lyricsStageView])) {
            return NO;
        }
    }
    return YES;
}

#pragma mark - Lifecycle & Morph Transition (Apple Music-style morph transition)

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self startTimer];
    [self refreshNowPlaying:NO];
    [self updateFlowMotion];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.isShowing) {
        self.isShowing = YES;
        [self animateMorphIn];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.updateTimer invalidate];
    self.updateTimer = nil;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;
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

- (void)animateMorphIn {
    CGRect fullBounds = self.view.bounds;
    [self.view layoutIfNeeded];

    if (UIAccessibilityIsReduceMotionEnabled() || CGRectIsEmpty(self.sourceMiniFrameInWindow)) {
        self.sheetView.frame = fullBounds;
        self.sheetView.layer.cornerRadius = 0.0;
        self.sheetView.alpha = 0.0;
        self.dimView.alpha = 0.0;
        [UIView animateWithDuration:0.24 animations:^{
            self.sheetView.alpha = 1.0;
            self.dimView.alpha = 1.0;
        } completion:^(BOOL finished) {
            [self updateFlowMotion];
        }];
        return;
    }

    self.isTransitioning = YES;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;

    CGRect fromCard = [self.view convertRect:self.sourceMiniFrameInWindow fromView:nil];
    CGRect targetArt = [self.view convertRect:self.artworkImageView.bounds fromView:self.artworkImageView];
    BOOL canFlyArt = (self.artworkImageView.image != nil && !CGRectIsEmpty(self.sourceArtworkFrameInWindow));
    CGRect fromArt = canFlyArt ? [self.view convertRect:self.sourceArtworkFrameInWindow fromView:nil] : CGRectZero;

    UIImageView *flyingCover = nil;
    if (canFlyArt) {
        flyingCover = [[UIImageView alloc] initWithImage:self.artworkImageView.image];
        flyingCover.contentMode = UIViewContentModeScaleAspectFill;
        flyingCover.clipsToBounds = YES;
        flyingCover.layer.cornerCurve = kCACornerCurveContinuous;
        flyingCover.layer.cornerRadius = fromArt.size.width * 0.5;
        flyingCover.frame = fromArt;
        [self.view addSubview:flyingCover];
        self.artworkImageView.alpha = 0.0;
        self.artworkShadowPlate.alpha = 0.0;
    }

    self.sheetView.frame = fromCard;
    self.sheetView.layer.cornerRadius = fromCard.size.height * 0.5;
    self.sheetView.alpha = 0.96;
    self.contentView.alpha = 0.0;
    self.dimView.alpha = 0.0;

    CGFloat screenR = KyoSCScreenCornerRadius();
    KyoSCSpringAnimate(0.86, 0.48, ^{
        self.sheetView.frame = fullBounds;
        self.sheetView.layer.cornerRadius = screenR;
        self.sheetView.alpha = 1.0;
        self.contentView.alpha = 1.0;
        self.dimView.alpha = 1.0;
        if (flyingCover) {
            flyingCover.frame = targetArt;
            flyingCover.layer.cornerRadius = kKyoSCRadiusArtwork;
        }
    }, ^(BOOL finished) {
        self.sheetView.layer.cornerRadius = 0.0;
        if (flyingCover) {
            self.artworkImageView.alpha = 1.0;
            self.artworkShadowPlate.alpha = 1.0;
            [flyingCover removeFromSuperview];
        }
        self.isTransitioning = NO;
        self.karaokeView.pausedForTransition = NO;
        [self updateArtworkScaleForPlaying:[self effectiveIsPlaying] animated:YES];
        [self updateFlowMotion];
    });
}

- (void)dismissPlayerWithVelocity:(CGFloat)velocity completion:(void (^ _Nullable)(void))completion {
    if (self.isDismissing) return;
    self.isDismissing = YES;
    self.isTransitioning = YES;
    self.flowLayer.moving = NO;
    self.karaokeView.pausedForTransition = YES;
    [self.updateTimer invalidate];
    self.updateTimer = nil;

    // Reveal the floating mini-player immediately under the dismissing sheet (like Apple Music PlayerMorph.x).
    if (self.onBeginDismiss) self.onBeginDismiss();

    void (^finish)(void) = ^{
        [self dismissViewControllerAnimated:NO completion:^{
            if (self.onDismiss) self.onDismiss();
            if (completion) completion();
        }];
    };

    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.18 animations:^{
            self.sheetView.alpha = 0.0;
            self.dimView.alpha = 0.0;
        } completion:^(BOOL finished) {
            finish();
        }];
        return;
    }

    CGFloat h = self.view.bounds.size.height;
    CGFloat remaining = MAX(1.0, h - self.sheetView.transform.ty);
    CGFloat relVel = fmax(0.0, fmin(8.0, velocity / remaining));
    [UIView animateWithDuration:0.34
                          delay:0.0
         usingSpringWithDamping:0.94
          initialSpringVelocity:relVel
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.sheetView.transform = CGAffineTransformMakeTranslation(0.0, h);
        self.sheetView.layer.cornerRadius = KyoSCScreenCornerRadius();
        self.sheetView.alpha = 0.92;
        self.dimView.alpha = 0.0;
    } completion:^(BOOL finished) {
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

    // Title, tappable artist row, and trailing Like circle button (Chroma/Apple Music placement).
    CGFloat infoY = scrubCenterY - 70.0;
    CGFloat likeSide = 36.0;
    CGFloat infoTextW = MAX(0.0, contentW - likeSide - 12.0);
    self.baseTitleFrame = CGRectMake(padX, infoY, infoTextW, 26.0);
    self.baseArtistFrame = CGRectMake(padX, infoY + 24.0, infoTextW, 28.0);
    self.titleLabel.bounds = CGRectMake(0.0, 0.0, infoTextW, 26.0);
    self.titleLabel.center = CGPointMake(CGRectGetMidX(self.baseTitleFrame), CGRectGetMidY(self.baseTitleFrame));
    self.artistButton.bounds = CGRectMake(0.0, 0.0, infoTextW, 28.0);
    self.artistButton.center = CGPointMake(CGRectGetMidX(self.baseArtistFrame), CGRectGetMidY(self.baseArtistFrame));
    self.likeButton.bounds = CGRectMake(0.0, 0.0, likeSide, likeSide);
    self.likeButton.center = CGPointMake(w - padX - likeSide * 0.5, infoY + 26.0);
    self.likeButton.layer.cornerRadius = likeSide * 0.5;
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

- (UIImage *)placeholderArtworkImage {
    UIImageSymbolConfiguration *noteCfg = [UIImageSymbolConfiguration configurationWithPointSize:72.0 weight:UIImageSymbolWeightLight];
    return [UIImage systemImageNamed:@"music.note" withConfiguration:noteCfg];
}

- (void)updateLikeButtonState:(BOOL)liked animated:(BOOL)animated {
    if (self.currentLikedState == liked && animated) return;
    self.currentLikedState = liked;
    UIImageSymbolConfiguration *likeCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.5 weight:UIImageSymbolWeightMedium];
    NSString *sym = liked ? @"heart.fill" : @"heart";
    UIImage *img = [[UIImage systemImageNamed:sym withConfiguration:likeCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    [self.likeButton setImage:img forState:UIControlStateNormal];
    self.likeButton.tintColor = liked ? KyoSCAccentColor() : [UIColor colorWithWhite:1.0 alpha:0.90];
    self.likeButton.backgroundColor = liked
        ? [KyoSCAccentColor() colorWithAlphaComponent:0.20]
        : [UIColor colorWithWhite:1.0 alpha:0.14];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        CGAffineTransform base = self.lyricsOpen ? CGAffineTransformMakeTranslation(0.0, self.lyricsLikeShiftY) : CGAffineTransformIdentity;
        self.likeButton.transform = CGAffineTransformScale(base, 0.78, 0.78);
        KyoSCSpringAnimate(0.58, 0.34, ^{
            self.likeButton.transform = base;
        }, nil);
    }
}

- (void)refreshNowPlaying:(BOOL)animated {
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
    self.explicitBadgeView.hidden = ![bridge isCurrentTrackExplicit];
    self.contextLabel.text = artist.length > 0 ? artist : @"SoundCloud";
    [self.view setNeedsLayout];

    BOOL playing = [self effectiveIsPlaying];
    [self updatePlaySymbol:playing animated:animated];
    [self updateArtworkScaleForPlaying:playing animated:(animated || self.hasAnimatedArtworkScale)];
    self.hasAnimatedArtworkScale = YES;

    [self updateLikeButtonState:[bridge effectiveIsLiked] animated:animated && !trackChanged];
    [self updateUtilityState];
    [self updateLyricsButtonStateAnimated:animated];
    [self updateProgressUI];
    [self updateFlowMotion];
    if (trackChanged && self.lyricsOpen && KyoSCKaraokeLinesForTrack(trackKey) != nil) {
        [self updateLyricsContentVisibility];
    }

    NSURL *artURL = [[KyoSCArtworkLoader sharedLoader] artworkURLForItem:item];
    if (trackChanged) {
        // Never keep the previous track's artwork on screen after track changes.
        self.currentArtworkURL = nil;
        UIImage *cached = artURL ? [[KyoSCArtworkLoader sharedLoader] cachedImageForURL:artURL] : nil;
        KyoSCArtworkPalette *cachedPalette = artURL ? [[KyoSCArtworkLoader sharedLoader] cachedPaletteForURL:artURL] : nil;
        if (cached) {
            self.artworkImageView.image = cached;
            [self applyFlowPalette:cachedPalette animated:animated];
        } else {
            self.artworkImageView.image = [self placeholderArtworkImage];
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

        [top addObject:[UIAction actionWithTitle:@"Open Native Player"
                                           image:[UIImage systemImageNamed:@"arrow.up.right.square"]
                                      identifier:nil
                                         handler:^(UIAction *action) {
            [self dismissPlayerWithVelocity:0.0 completion:^{
                if (self.onRequestNativePlayer) self.onRequestNativePlayer();
            }];
        }]];

        NSMutableArray<UIMenuElement *> *lyricsActions = [NSMutableArray array];
        [lyricsActions addObject:[UIAction actionWithTitle:@"Reload Lyrics"
                                                     image:[UIImage systemImageNamed:@"arrow.clockwise"]
                                                identifier:nil
                                                   handler:^(UIAction *action) {
            KyoSCLyricsReloadCurrent();
        }]];

        BOOL creditOn = KyoSCLyricsCreditEnabled();
        UIAction *creditAct = [UIAction actionWithTitle:@"Show Source Credit"
                                                  image:[UIImage systemImageNamed:@"tag"]
                                             identifier:nil
                                                handler:^(UIAction *action) {
            KyoSCSetLyricsCreditEnabled(!creditOn);
        }];
        creditAct.state = creditOn ? UIMenuElementStateOn : UIMenuElementStateOff;
        [lyricsActions addObject:creditAct];

        BOOL simOn = KyoSCLyricsSimulateWordsEnabled();
        UIAction *simAct = [UIAction actionWithTitle:@"Simulate Word Timing"
                                               image:[UIImage systemImageNamed:@"waveform"]
                                          identifier:nil
                                             handler:^(UIAction *action) {
            KyoSCSetLyricsSimulateWordsEnabled(!simOn);
        }];
        simAct.subtitle = @"Estimated word sweep for line-timed lyrics";
        simAct.state = simOn ? UIMenuElementStateOn : UIMenuElementStateOff;
        [lyricsActions addObject:simAct];

        NSMutableArray<UIMenuElement *> *providerItems = [NSMutableArray array];
        for (KyoSCLyricsProvider *p in KyoSCLyricsAllProviders()) {
            BOOL enabled = KyoSCLyricsProviderEnabled(p.key);
            UIAction *pa = [UIAction actionWithTitle:p.name image:nil identifier:nil handler:^(UIAction *action) {
                KyoSCLyricsSetProviderEnabled(p.key, !enabled);
                KyoSCLyricsReloadCurrent();
            }];
            pa.subtitle = p.detail;
            pa.state = enabled ? UIMenuElementStateOn : UIMenuElementStateOff;
            [providerItems addObject:pa];
        }
        UIMenu *providersMenu = [UIMenu menuWithTitle:@"Lyrics Services"
                                                image:[UIImage systemImageNamed:@"list.bullet"]
                                           identifier:nil
                                              options:UIMenuOptionsDisplayInline
                                             children:providerItems];
        [lyricsActions addObject:providersMenu];

        UIMenu *lyricsMenu = [UIMenu menuWithTitle:@"Lyrics"
                                             image:[UIImage systemImageNamed:@"quote.bubble"]
                                        identifier:nil
                                           options:0
                                          children:lyricsActions];
        [top addObject:lyricsMenu];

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
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    NSString *liveKey = [bridge currentTrackKey];
    if (liveKey.length > 0 && ![liveKey isEqualToString:self.currentTrackKey]) {
        [self refreshNowPlaying:YES];
        return;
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

- (void)handleLikeTapped:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    [[KyoSCPlaybackBridge shared] toggleLike];
    [self updateLikeButtonState:[[KyoSCPlaybackBridge shared] effectiveIsLiked] animated:YES];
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
    CGPoint tx = [gesture translationInView:self.view];
    CGPoint vel = [gesture velocityInView:self.view];
    CGFloat h = MAX(1.0, self.view.bounds.size.height);
    CGFloat screenR = KyoSCScreenCornerRadius();

    if (gesture.state == UIGestureRecognizerStateBegan) {
        if (self.onBeginDismiss) self.onBeginDismiss();
    } else if (gesture.state == UIGestureRecognizerStateChanged) {
        if (tx.y > 4.0 && self.onBeginDismiss) self.onBeginDismiss();
        CGFloat dy = tx.y >= 0.0 ? tx.y : -(((-tx.y) * 120.0 * 0.35) / (120.0 + 0.35 * (-tx.y)));
        CGFloat progress = fmax(0.0, fmin(1.0, dy / h));
        self.sheetView.transform = CGAffineTransformMakeTranslation(0.0, dy);
        self.sheetView.layer.cornerRadius = fmin(screenR, progress * 160.0);
        self.dimView.alpha = 1.0 - progress * 0.85;
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGFloat projected = tx.y + KyoSCProjectMomentum(vel.y, 0.998);
        if (projected > h * 0.28 || vel.y > 900.0) {
            [self dismissPlayerWithVelocity:vel.y completion:nil];
        } else {
            KyoSCSpringAnimate(0.88, 0.38, ^{
                self.sheetView.transform = CGAffineTransformIdentity;
                self.sheetView.layer.cornerRadius = 0.0;
                self.dimView.alpha = 1.0;
            }, nil);
        }
    }
}

- (void)handleArtworkPan:(UIPanGestureRecognizer *)gesture {
    if (self.lyricsOpen || self.lyricsAnimating) return;
    CGPoint tx = [gesture translationInView:self.sheetView];
    CGPoint vel = [gesture velocityInView:self.sheetView];
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat d = 140.0;
        CGFloat rx = (tx.x * d * 0.55) / (d + 0.55 * fabs(tx.x));
        self.artworkImageView.transform = CGAffineTransformConcat(
            CGAffineTransformMakeScale(self.currentArtworkPlayingState ? 1.0 : kPausedArtworkScale,
                                       self.currentArtworkPlayingState ? 1.0 : kPausedArtworkScale),
            CGAffineTransformMakeTranslation(rx, 0.0));
        self.artworkShadowPlate.transform = self.artworkImageView.transform;
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGFloat projected = tx.x + KyoSCProjectMomentum(vel.x, 0.99);
        if (projected < -140.0) {
            [self.impactHaptic impactOccurred];
            [[KyoSCPlaybackBridge shared] playNext];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self refreshNowPlaying:YES];
            });
        } else if (projected > 140.0) {
            [self.impactHaptic impactOccurred];
            [[KyoSCPlaybackBridge shared] playPrevious];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self refreshNowPlaying:YES];
            });
        }
        CGFloat s = self.currentArtworkPlayingState ? 1.0 : kPausedArtworkScale;
        KyoSCSpringAnimate(0.84, 0.36, ^{
            CGAffineTransform t = CGAffineTransformMakeScale(s, s);
            self.artworkImageView.transform = t;
            self.artworkShadowPlate.transform = t;
        }, nil);
    }
}

@end
