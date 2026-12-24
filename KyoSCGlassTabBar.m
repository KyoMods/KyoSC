#import "KyoSCGlassTabBar.h"
#import "KyoSCGlass.h"
#import "KyoSCLyrics.h"
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <os/log.h>
#import <math.h>

static const CGFloat kMiniHorizontalInset = 8.0;
static const CGFloat kMiniHeight = 56.0;
static const CGFloat kMiniGapAboveTabBar = 4.0;
static const CGFloat kStockTabRowHeight = 49.0;

// Real system UITabBar (Apple Music-style tab bar).
// With UIDesignRequiresCompatibility = NO on iOS 26/27, UIKit renders genuine Liquid Glass:
// interactive lens bubble, specular edges, and live refraction over scrolling artwork.
@interface KyoSCSystemTabBar : UITabBar
@end

@implementation KyoSCSystemTabBar
@end

@interface KyoSCGlassDockView () <UITabBarDelegate>
@property (nonatomic, strong) UIView *tabBarHost;
@property (nonatomic, strong) KyoSCSystemTabBar *systemTabBar;
@property (nonatomic, strong) NSArray<UITabBarItem *> *sourceItems;
@property (nonatomic, strong) NSArray<NSString *> *sourceSignatures;

@property (nonatomic, strong, readwrite) UIView *miniPlayerView;
@property (nonatomic, strong) UIVisualEffectView *miniGlass;
@property (nonatomic, strong) UIView *miniContentContainer;
@property (nonatomic, strong) UIImageView *miniArtwork;
@property (nonatomic, strong) UILabel *miniTitleLabel;
@property (nonatomic, strong) UILabel *miniArtistLabel;
@property (nonatomic, strong) AVRoutePickerView *miniRoutePicker;
@property (nonatomic, strong) UIButton *miniPlayButton;
@property (nonatomic, strong) UIButton *miniNextButton;
@property (nonatomic, strong) UIView *miniProgressTrack;
@property (nonatomic, strong) UIView *miniProgressFill;
@property (nonatomic, strong) NSURL *currentArtworkURL;
@property (nonatomic, strong) UIImage *loadedArtworkImage;
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, strong) NSTimer *playbackTimer;
@property (nonatomic, strong) UIImpactFeedbackGenerator *impactHaptic;
@property (nonatomic, assign) CGFloat cachedTabBarHeight;
@property (nonatomic, assign) BOOL loggedTabItems;
@property (nonatomic, copy) NSString *lastPrefetchedTrackKey;
@property (nonatomic, assign) CFTimeInterval playTapTrustUntil;
@property (nonatomic, assign) BOOL playTapTrustPlaying;
@end

@implementation KyoSCGlassDockView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        self.backgroundColor = [UIColor clearColor];
        _tabBarVisible = YES;
        _miniPlayerVisible = NO;
        _accentColor = KyoSCAccentColor();
        _impactHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];

        [self setupSystemTabBar];
        [self setupMiniPlayer];
        [self startTimerAndObservers];
    }
    return self;
}

- (void)dealloc {
    [_playbackTimer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupSystemTabBar {
    _tabBarHost = [[UIView alloc] init];
    _tabBarHost.backgroundColor = [UIColor clearColor];
    _tabBarHost.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self addSubview:_tabBarHost];

    _systemTabBar = [[KyoSCSystemTabBar alloc] initWithFrame:CGRectZero];
    _systemTabBar.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _systemTabBar.barStyle = UIBarStyleBlack;
    _systemTabBar.translucent = YES;
    _systemTabBar.delegate = self;
    _systemTabBar.tintColor = KyoSCAccentColor();
    _systemTabBar.unselectedItemTintColor = [UIColor colorWithWhite:1.0 alpha:0.86];
    [_tabBarHost addSubview:_systemTabBar];
}

- (void)setupMiniPlayer {
    _miniPlayerView = [[UIView alloc] init];
    _miniPlayerView.backgroundColor = [UIColor clearColor];
    _miniPlayerView.alpha = 0.0;
    _miniPlayerView.hidden = YES;
    [self addSubview:_miniPlayerView];

    // Native Liquid Glass capsule matching Chroma ref (media_1798133602906_4f3b6f17.png).
    _miniGlass = KyoSCMakeGlassView(kMiniHeight * 0.5, YES, YES, nil);
    _miniGlass.userInteractionEnabled = NO;
    [_miniPlayerView insertSubview:_miniGlass atIndex:0];

    _miniContentContainer = [[UIView alloc] init];
    _miniContentContainer.backgroundColor = [UIColor clearColor];
    [_miniPlayerView addSubview:_miniContentContainer];

    // Round artwork matching Apple Music's now-playing bar.
    _miniArtwork = [[UIImageView alloc] init];
    _miniArtwork.contentMode = UIViewContentModeScaleAspectFill;
    _miniArtwork.clipsToBounds = YES;
    _miniArtwork.layer.cornerRadius = 20.0;
    _miniArtwork.layer.cornerCurve = kCACornerCurveContinuous;
    _miniArtwork.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    UIImageSymbolConfiguration *noteCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightMedium];
    _miniArtwork.image = [UIImage systemImageNamed:@"music.note" withConfiguration:noteCfg];
    _miniArtwork.tintColor = [UIColor colorWithWhite:1.0 alpha:0.60];
    [_miniContentContainer addSubview:_miniArtwork];

    _miniTitleLabel = [[UILabel alloc] init];
    _miniTitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    _miniTitleLabel.textColor = [UIColor whiteColor];
    _miniTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_miniContentContainer addSubview:_miniTitleLabel];

    _miniArtistLabel = [[UILabel alloc] init];
    _miniArtistLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    _miniArtistLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.68];
    _miniArtistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_miniContentContainer addSubview:_miniArtistLabel];

    _miniRoutePicker = [[AVRoutePickerView alloc] init];
    _miniRoutePicker.tintColor = [UIColor colorWithWhite:1.0 alpha:0.86];
    _miniRoutePicker.activeTintColor = KyoSCAccentColor();
    _miniRoutePicker.prioritizesVideoDevices = NO;
    _miniRoutePicker.transform = CGAffineTransformMakeScale(0.95, 0.95);
    [_miniContentContainer addSubview:_miniRoutePicker];

    UIImageSymbolConfiguration *playCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightRegular];
    _miniPlayButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _miniPlayButton.tintColor = [UIColor whiteColor];
    [_miniPlayButton setImage:[UIImage systemImageNamed:@"play.fill" withConfiguration:playCfg] forState:UIControlStateNormal];
    [_miniPlayButton addTarget:self action:@selector(handleMiniPlayDown:) forControlEvents:UIControlEventTouchDown];
    [_miniPlayButton addTarget:self action:@selector(handleMiniPlayCancel:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_miniPlayButton addTarget:self action:@selector(handleMiniPlayTap:) forControlEvents:UIControlEventTouchUpInside];
    [_miniContentContainer addSubview:_miniPlayButton];

    // Hidden visually (Chroma mini-player keeps only AirPlay + Play/Pause; swipe skips tracks).
    _miniNextButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _miniNextButton.hidden = YES;

    // Bottom edge progress line matching Chroma mini-player reference.
    _miniProgressTrack = [[UIView alloc] init];
    _miniProgressTrack.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    _miniProgressTrack.userInteractionEnabled = NO;
    _miniProgressTrack.layer.cornerRadius = 1.0;
    _miniProgressTrack.clipsToBounds = YES;
    [_miniContentContainer addSubview:_miniProgressTrack];

    _miniProgressFill = [[UIView alloc] init];
    _miniProgressFill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    _miniProgressFill.userInteractionEnabled = NO;
    _miniProgressFill.layer.cornerRadius = 1.0;
    [_miniProgressTrack addSubview:_miniProgressFill];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleMiniTap:)];
    [_miniContentContainer addGestureRecognizer:tap];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleMiniPan:)];
    [_miniContentContainer addGestureRecognizer:pan];
}

- (BOOL)effectiveIsPlaying {
    BOOL actual = [[KyoSCPlaybackBridge shared] isPlaying];
    CFTimeInterval now = CACurrentMediaTime();
    if (now < self.playTapTrustUntil) {
        if (actual == self.playTapTrustPlaying) {
            self.playTapTrustUntil = 0.0;
            return actual;
        }
        return self.playTapTrustPlaying;
    }
    return actual;
}

- (void)startTimerAndObservers {
    NSString *itemNote = [[KyoSCPlaybackBridge shared] itemChangedNotificationName];
    if (itemNote.length > 0) {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handlePlaybackChanged:) name:itemNote object:nil];
    }
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handlePlaybackChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(handlePlaybackChanged:) name:AVAudioSessionRouteChangeNotification object:nil];

    __weak typeof(self) weakSelf = self;
    _playbackTimer = [NSTimer timerWithTimeInterval:0.35 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshPlaybackState];
    }];
    [[NSRunLoop mainRunLoop] addTimer:_playbackTimer forMode:NSRunLoopCommonModes];
}

- (void)handlePlaybackChanged:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshPlaybackState];
    });
}

#pragma mark - Tab bar items (icon-only unified glass pill)

- (UIImage *)symbolImageForItem:(UITabBarItem *)item selected:(BOOL)selected {
    NSString *t = [NSString stringWithFormat:@"%@ %@ %@",
                   item.title ?: @"",
                   item.accessibilityLabel ?: @"",
                   item.accessibilityIdentifier ?: @""].lowercaseString;
    NSString *name = nil;
    if ([t containsString:@"home"] || [t containsString:@"главн"]) {
        name = selected ? @"house.fill" : @"house";
    } else if ([t containsString:@"feed"] || [t containsString:@"лента"] || [t containsString:@"stream"]) {
        name = selected ? @"bolt.fill" : @"bolt";
    } else if ([t containsString:@"search"] || [t containsString:@"поиск"] || [t containsString:@"discover"]) {
        name = @"magnifyingglass";
    } else if ([t containsString:@"library"] || [t containsString:@"библиот"] || [t containsString:@"collection"]) {
        name = selected ? @"books.vertical.fill" : @"books.vertical";
    } else if ([t containsString:@"upload"] || [t containsString:@"создат"] || [t containsString:@"create"] || [t containsString:@"plus"] || item.title.length == 0) {
        name = @"plus";
    } else if ([t containsString:@"upgrade"] || [t containsString:@"go+"]) {
        name = selected ? @"star.fill" : @"star";
    } else if ([t containsString:@"profile"] || [t containsString:@"профил"]) {
        name = selected ? @"person.fill" : @"person";
    }
    if (name) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:(selected ? UIImageSymbolWeightMedium : UIImageSymbolWeightRegular)];
        UIImage *img = [UIImage systemImageNamed:name withConfiguration:cfg];
        if (img) {
            return [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
    UIImage *fallback = selected ? (item.selectedImage ?: item.image) : item.image;
    return fallback ? [fallback imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : nil;
}

- (void)updateWithTabItems:(NSArray<UITabBarItem *> *)items selectedIndex:(NSUInteger)selectedIndex animated:(BOOL)animated {
    if (!items.count) {
        return;
    }

    NSMutableArray<NSString *> *sigs = [NSMutableArray arrayWithCapacity:items.count];
    for (UITabBarItem *item in items) {
        [sigs addObject:[NSString stringWithFormat:@"%@|%@|%@",
                         item.title ?: @"",
                         item.accessibilityLabel ?: @"",
                         item.accessibilityIdentifier ?: @""]];
    }

    BOOL structureChanged = ![sigs isEqualToArray:self.sourceSignatures];
    self.sourceItems = items;
    self.sourceSignatures = sigs;
    _selectedIndex = selectedIndex;

    if (structureChanged) {
        NSMutableArray<UITabBarItem *> *glassItems = [NSMutableArray arrayWithCapacity:items.count];
        for (NSUInteger i = 0; i < items.count; i++) {
            UITabBarItem *src = items[i];
            UIImage *img = [self symbolImageForItem:src selected:NO];
            UIImage *selImg = [self symbolImageForItem:src selected:YES];
            // Nil title keeps every icon perfectly vertically centered in one unified Liquid Glass capsule,
            // matching the Chroma tab bar layout.
            UITabBarItem *item = [[UITabBarItem alloc] initWithTitle:nil image:img selectedImage:selImg];
            item.tag = (NSInteger)i;
            item.accessibilityLabel = src.accessibilityLabel ?: src.title;
            item.imageInsets = UIEdgeInsetsMake(2.0, 0.0, -2.0, 0.0);
            [glassItems addObject:item];
        }
        [self.systemTabBar setItems:glassItems animated:NO];
        if (!self.loggedTabItems) {
            self.loggedTabItems = YES;
            os_log(OS_LOG_DEFAULT, "KyoSC TabBar items (%lu): %{public}@", (unsigned long)sigs.count, sigs);
        }
        [self setNeedsLayout];
    }

    if (selectedIndex < self.systemTabBar.items.count) {
        UITabBarItem *target = self.systemTabBar.items[selectedIndex];
        if (self.systemTabBar.selectedItem != target) {
            self.systemTabBar.selectedItem = target;
        }
    }
}

#pragma mark - UITabBarDelegate

- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    if (item.tag >= 0) {
        [self.delegate glassDock:self didSelectTabAtIndex:(NSUInteger)item.tag];
    }
}

#pragma mark - Visibility

- (void)setTabBarVisible:(BOOL)visible animated:(BOOL)animated {
    if (_tabBarVisible == visible) {
        return;
    }
    _tabBarVisible = visible;
    void (^apply)(void) = ^{
        self.tabBarHost.alpha = visible ? 1.0 : 0.0;
        self.tabBarHost.transform = visible ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0.0, 28.0);
        [self layoutSubviews];
    };
    if (visible) {
        self.tabBarHost.hidden = NO;
    }
    if (animated) {
        KyoSCSpringAnimate(1.0, 0.34, apply, ^(BOOL finished) {
            if (!self.tabBarVisible) {
                self.tabBarHost.hidden = YES;
            }
        });
    } else {
        apply();
        self.tabBarHost.hidden = !visible;
    }
}

- (void)setMiniPlayerVisible:(BOOL)visible animated:(BOOL)animated {
    BOOL shouldShow = visible && [[KyoSCPlaybackBridge shared] hasActiveTrack];
    if (_miniPlayerVisible == shouldShow) {
        return;
    }
    _miniPlayerVisible = shouldShow;
    if (shouldShow) {
        self.miniPlayerView.hidden = NO;
        [self refreshPlaybackState];
    }
    void (^apply)(void) = ^{
        self.miniPlayerView.alpha = shouldShow ? 1.0 : 0.0;
        self.miniPlayerView.transform = shouldShow ? CGAffineTransformIdentity : CGAffineTransformMakeTranslation(0.0, 18.0);
    };
    if (animated) {
        KyoSCSpringAnimate(0.92, 0.36, apply, ^(BOOL finished) {
            if (!self.miniPlayerVisible) {
                self.miniPlayerView.hidden = YES;
            }
        });
    } else {
        apply();
        self.miniPlayerView.hidden = !shouldShow;
    }
}

- (void)setMiniPlayerContentHidden:(BOOL)hidden {
    self.miniPlayerView.alpha = hidden ? 0.0 : (self.miniPlayerVisible ? 1.0 : 0.0);
}

#pragma mark - Layout

- (CGFloat)resolvedTabBarHeightForWidth:(CGFloat)width {
    if (self.cachedTabBarHeight > 40.0) {
        return self.cachedTabBarHeight;
    }
    CGFloat fit = [self.systemTabBar sizeThatFits:CGSizeMake(width, kStockTabRowHeight)].height;
    CGFloat fallback = self.safeAreaInsets.bottom + kStockTabRowHeight;
    CGFloat height = MAX(fit, fallback);
    if (height > 40.0) {
        self.cachedTabBarHeight = height;
    }
    return height;
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    self.cachedTabBarHeight = 0.0;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize sz = self.bounds.size;
    CGFloat bottomSafe = self.safeAreaInsets.bottom;

    // Real system UITabBar anchored cleanly at the bottom edge.
    CGFloat tabBarH = [self resolvedTabBarHeightForWidth:sz.width];
    CGRect hostFrame = CGRectMake(0.0, sz.height - tabBarH, sz.width, tabBarH);
    if (!CGRectEqualToRect(self.tabBarHost.frame, hostFrame)) {
        self.tabBarHost.frame = hostFrame;
    }
    if (!CGRectEqualToRect(self.systemTabBar.frame, self.tabBarHost.bounds)) {
        self.systemTabBar.frame = self.tabBarHost.bounds;
    }

    // Floating Liquid Glass mini-player capsule right above the tab bar platter (matching photo 3).
    CGFloat miniBottom = self.tabBarVisible
        ? (CGRectGetMinY(hostFrame) - kMiniGapAboveTabBar)
        : (sz.height - bottomSafe - 8.0);
    CGFloat miniWidth = sz.width - kMiniHorizontalInset * 2.0;
    CGRect miniFrame = CGRectMake(kMiniHorizontalInset, miniBottom - kMiniHeight, miniWidth, kMiniHeight);
    self.miniPlayerView.frame = miniFrame;
    self.miniGlass.frame = self.miniPlayerView.bounds;
    KyoSCShapeGlass(self.miniGlass, kMiniHeight * 0.5, YES);
    self.miniContentContainer.frame = self.miniPlayerView.bounds;

    // Circular 40x40 artwork on the left.
    CGFloat artSize = 40.0;
    self.miniArtwork.frame = CGRectMake(8.0, (kMiniHeight - artSize) * 0.5, artSize, artSize);
    self.miniArtwork.layer.cornerRadius = artSize * 0.5;

    // Chroma mini-player right controls: AirPlay + Play/Pause only (airy spacing, no crowded skip button).
    CGFloat rightEdge = miniWidth - 18.0;
    CGFloat playW = 34.0;
    CGFloat routeW = 34.0;
    CGFloat gap = 14.0;
    CGFloat btnH = 40.0;
    self.miniPlayButton.frame = CGRectMake(rightEdge - playW, (kMiniHeight - btnH) * 0.5, playW, btnH);
    self.miniRoutePicker.bounds = CGRectMake(0.0, 0.0, routeW, 34.0);
    self.miniRoutePicker.center = CGPointMake(CGRectGetMinX(self.miniPlayButton.frame) - gap - routeW * 0.5, kMiniHeight * 0.5);

    // Inline "Title • Artist" on line 1, active AirPlay output name (or artist) on line 2.
    CGFloat textX = CGRectGetMaxX(self.miniArtwork.frame) + 10.0;
    CGFloat textW = MAX(0.0, (CGRectGetMinX(self.miniPlayButton.frame) - gap - routeW - 10.0) - textX);
    self.miniTitleLabel.frame = CGRectMake(textX, 11.0, textW, 17.0);
    self.miniArtistLabel.frame = CGRectMake(textX, 29.0, textW, 15.0);

    // Bottom edge progress bar flush inside capsule curve.
    self.miniProgressTrack.frame = CGRectMake(24.0, kMiniHeight - 2.5, MAX(0.0, miniWidth - 48.0), 2.0);
    [self updateMiniProgressBar];
}

- (void)updateMiniProgressBar {
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    NSTimeInterval dur = [bridge playableDuration];
    NSTimeInterval prog = [bridge progressDuration];
    CGFloat ratio = (dur > 0.0) ? (CGFloat)fmax(0.0, fmin(1.0, prog / dur)) : 0.0;
    CGRect tb = self.miniProgressTrack.bounds;
    self.miniProgressFill.frame = CGRectMake(0.0, 0.0, tb.size.width * ratio, tb.size.height);
}

- (CGRect)miniPlayerFrameInWindow {
    if (!self.window) return self.miniPlayerView.frame;
    return [self convertRect:self.miniPlayerView.frame toView:self.window];
}

- (CGRect)miniArtworkFrameInWindow {
    if (!self.window) return self.miniArtwork.frame;
    return [self.miniContentContainer convertRect:self.miniArtwork.frame toView:self.window];
}

- (nullable UIImage *)currentArtworkImage {
    return self.loadedArtworkImage;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return nil;
    }
    if (!self.miniPlayerView.hidden && self.miniPlayerView.alpha > 0.05) {
        CGPoint p = [self convertPoint:point toView:self.miniPlayerView];
        if ([self.miniPlayerView pointInside:p withEvent:event]) {
            return [self.miniPlayerView hitTest:p withEvent:event];
        }
    }
    if (!self.tabBarHost.hidden && self.tabBarHost.alpha > 0.05) {
        CGPoint p = [self convertPoint:point toView:self.tabBarHost];
        if ([self.tabBarHost pointInside:p withEvent:event]) {
            return [self.tabBarHost hitTest:p withEvent:event];
        }
    }
    return nil;
}

#pragma mark - Playback refresh

- (void)refreshPlaybackState {
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    id item = [bridge currentItem];
    if (!item) {
        if (self.miniPlayerVisible) {
            [self setMiniPlayerVisible:NO animated:YES];
        }
        return;
    }

    NSString *trackKey = [bridge currentTrackKey];
    NSString *titleCheck = [bridge currentTitle];
    if (trackKey.length > 0 && titleCheck.length > 0 && ![titleCheck isEqualToString:@"SoundCloud"] &&
        [bridge durationSeconds] > 0 && ![trackKey isEqualToString:self.lastPrefetchedTrackKey]) {
        self.lastPrefetchedTrackKey = trackKey;
        KyoSCLyricsPrefetchCurrent();
    }

    NSString *title = [bridge currentTitle];
    NSString *artist = [bridge currentArtist];
    NSMutableAttributedString *inlineLine = [[NSMutableAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium],
        NSForegroundColorAttributeName: [UIColor whiteColor],
    }];
    if (artist.length > 0) {
        [inlineLine appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@" • %@", artist] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular],
            NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.68],
        }]];
    }
    self.miniTitleLabel.attributedText = inlineLine;

    // Show active external audio output (AirPlay / Bluetooth) on line 2 in SoundCloud orange like Chroma.
    AVAudioSessionPortDescription *extOut = nil;
    for (AVAudioSessionPortDescription *port in [AVAudioSession sharedInstance].currentRoute.outputs) {
        if (![port.portType isEqualToString:AVAudioSessionPortBuiltInSpeaker] &&
            ![port.portType isEqualToString:AVAudioSessionPortBuiltInReceiver]) {
            extOut = port;
            break;
        }
    }
    if (extOut && extOut.portName.length > 0) {
        NSMutableAttributedString *routeText = [[NSMutableAttributedString alloc] init];
        UIImageSymbolConfiguration *rCfg = [UIImageSymbolConfiguration configurationWithPointSize:10.5 weight:UIImageSymbolWeightMedium];
        UIImage *rImg = [[UIImage systemImageNamed:@"airplayaudio" withConfiguration:rCfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if (rImg) {
            NSTextAttachment *att = [[NSTextAttachment alloc] init];
            att.image = rImg;
            att.bounds = CGRectMake(0.0, -1.5, rImg.size.width, rImg.size.height);
            [routeText appendAttributedString:[NSAttributedString attributedStringWithAttachment:att]];
            [routeText appendAttributedString:[[NSAttributedString alloc] initWithString:@" "]];
        }
        [routeText appendAttributedString:[[NSAttributedString alloc] initWithString:extOut.portName attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: KyoSCAccentColor(),
        }]];
        [routeText addAttribute:NSForegroundColorAttributeName value:KyoSCAccentColor() range:NSMakeRange(0, routeText.length)];
        self.miniArtistLabel.attributedText = routeText;
        self.miniArtistLabel.hidden = NO;
        self.miniTitleLabel.frame = CGRectMake(CGRectGetMaxX(self.miniArtwork.frame) + 10.0, 11.0, self.miniTitleLabel.frame.size.width, 17.0);
    } else {
        self.miniArtistLabel.text = artist;
        self.miniArtistLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
        self.miniArtistLabel.hidden = (artist.length == 0);
        self.miniTitleLabel.frame = CGRectMake(CGRectGetMaxX(self.miniArtwork.frame) + 10.0, self.miniArtistLabel.hidden ? 19.5 : 11.0, self.miniTitleLabel.frame.size.width, 17.0);
    }

    BOOL playing = [self effectiveIsPlaying];
    UIImageSymbolConfiguration *playCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightRegular];
    NSString *playIcon = playing ? @"pause.fill" : @"play.fill";
    [self.miniPlayButton setImage:[UIImage systemImageNamed:playIcon withConfiguration:playCfg] forState:UIControlStateNormal];

    [self updateMiniProgressBar];

    NSURL *artURL = [[KyoSCArtworkLoader sharedLoader] artworkURLForItem:item];
    if (artURL && ![artURL isEqual:self.currentArtworkURL]) {
        self.currentArtworkURL = artURL;
        __weak typeof(self) weakSelf = self;
        [[KyoSCArtworkLoader sharedLoader] loadImageForURL:artURL completion:^(UIImage *image, KyoSCArtworkPalette *palette) {
            if (![artURL isEqual:weakSelf.currentArtworkURL]) {
                return;
            }
            if (palette.primaryColor) {
                weakSelf.accentColor = palette.primaryColor;
            }
            if (image) {
                weakSelf.loadedArtworkImage = image;
                [UIView transitionWithView:weakSelf.miniArtwork
                                  duration:0.25
                                   options:UIViewAnimationOptionTransitionCrossDissolve
                                animations:^{
                    weakSelf.miniArtwork.image = image;
                } completion:nil];
            }
        }];
    }
}

#pragma mark - Actions

- (void)handleMiniPlayDown:(UIButton *)sender { KyoSCApplyPressScale(sender, YES, 0.86); }
- (void)handleMiniPlayCancel:(UIButton *)sender { KyoSCApplyPressScale(sender, NO, 1.0); }
- (void)handleMiniPlayTap:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    BOOL nextPlaying = ![self effectiveIsPlaying];
    self.playTapTrustPlaying = nextPlaying;
    self.playTapTrustUntil = CACurrentMediaTime() + 1.2;
    UIImageSymbolConfiguration *playCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightRegular];
    [self.miniPlayButton setImage:[UIImage systemImageNamed:(nextPlaying ? @"pause.fill" : @"play.fill") withConfiguration:playCfg] forState:UIControlStateNormal];
    [[KyoSCPlaybackBridge shared] togglePlayPause];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshPlaybackState];
    });
}

- (void)handleMiniNextDown:(UIButton *)sender { KyoSCApplyPressScale(sender, YES, 0.86); }
- (void)handleMiniNextCancel:(UIButton *)sender { KyoSCApplyPressScale(sender, NO, 1.0); }
- (void)handleMiniNextTap:(UIButton *)sender {
    KyoSCApplyPressScale(sender, NO, 1.0);
    [self.impactHaptic impactOccurred];
    [[KyoSCPlaybackBridge shared] playNext];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshPlaybackState];
    });
}

- (void)handleMiniTap:(UITapGestureRecognizer *)gesture {
    [self.impactHaptic impactOccurred];
    [self.delegate glassDockDidTapMiniPlayer:self
                         sourceFrameInWindow:[self miniPlayerFrameInWindow]
                        artworkFrameInWindow:[self miniArtworkFrameInWindow]
                                     artwork:self.loadedArtworkImage];
}

- (void)handleMiniPan:(UIPanGestureRecognizer *)gesture {
    CGPoint tx = [gesture translationInView:self.miniPlayerView];
    CGPoint vel = [gesture velocityInView:self.miniPlayerView];
    if (fabs(vel.y) > fabs(vel.x) * 1.4 && gesture.state == UIGestureRecognizerStateBegan && vel.y < -80.0) {
        [gesture setState:UIGestureRecognizerStateCancelled];
        [self.delegate glassDockDidTapMiniPlayer:self
                             sourceFrameInWindow:[self miniPlayerFrameInWindow]
                            artworkFrameInWindow:[self miniArtworkFrameInWindow]
                                         artwork:self.loadedArtworkImage];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGFloat d = 64.0;
        CGFloat rubber = (tx.x * d * 0.55) / (d + 0.55 * fabs(tx.x));
        self.miniArtwork.transform = CGAffineTransformMakeTranslation(rubber * 0.65, 0.0);
        self.miniTitleLabel.transform = CGAffineTransformMakeTranslation(rubber, 0.0);
        self.miniArtistLabel.transform = CGAffineTransformMakeTranslation(rubber, 0.0);
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        CGFloat projected = tx.x + KyoSCProjectMomentum(vel.x, 0.99);
        if (projected < -110.0) {
            [self.impactHaptic impactOccurred];
            [[KyoSCPlaybackBridge shared] playNext];
        } else if (projected > 110.0) {
            [self.impactHaptic impactOccurred];
            [[KyoSCPlaybackBridge shared] playPrevious];
        }
        KyoSCSpringAnimate(0.84, 0.34, ^{
            self.miniArtwork.transform = CGAffineTransformIdentity;
            self.miniTitleLabel.transform = CGAffineTransformIdentity;
            self.miniArtistLabel.transform = CGAffineTransformIdentity;
        }, nil);
    }
}

@end
