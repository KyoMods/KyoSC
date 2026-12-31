%config(generator=internal);

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCGlass.h"
#import "KyoSCGlassTabBar.h"
#import "KyoSCGlassPlayerViewController.h"
#import "KyoSCGlassUI.h"
#import "KyoSCDownloader.h"

@interface _TtC10SoundCloud6TabBar : UITabBar
@property (nonatomic, strong) UIView *backgroundView;
@end

@interface _TtC10SoundCloud20RootTabBarController : UITabBarController
@property (nonatomic, strong) UIViewController *miniplayerViewController;
- (void)handleTabBarShouldShow;
- (void)handleTabBarShouldHide;
- (void)handleMiniPlayerShouldShow;
- (void)handleMiniPlayerShouldHide;
- (void)setSelectedTabItemWithType:(NSInteger)type;
- (void)popTabToRoot;
@end

@interface _TtC11SCPlayerKit27NewMiniplayerViewController : UIViewController
@end

@interface _TtC11SCPlayerKit31NewMiniplayerPageViewController : UIViewController
@end

@interface _TtC11SCPlayerKit31NewMiniplayerItemViewController : UIViewController
- (void)didPressLikeButton:(id)sender;
@end

@interface KyoSCTrackPlayerPresenterCompat : NSObject
- (void)showLikedState:(BOOL)liked;
@end

@interface _TtC10SoundCloud24FullScreenPlayerLauncher : NSObject
- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion;
@end

@interface TrackPlayerViewController : UIViewController
@property (nonatomic, readonly, nullable) UIControl *openCommentsButton;
- (void)openComments;
- (void)openComments:(nullable id)sender;
@end

@interface KyoSCStateTransitionCompat : NSObject
- (NSInteger)state;
- (NSUInteger)reason;
- (id)item;
@end

@interface _TtC8Playback15PlaybackService : NSObject
- (void)playerDidTransitionToState:(id)transition;
- (void)playerDidProgressToDuration:(double)duration;
- (void)play;
- (void)pause;
- (void)setRepeatMode:(NSInteger)mode;
- (void)setShuffled:(BOOL)shuffled;
@end

@interface _TtC8Playback17NativeQueuePlayer : NSObject
- (NSInteger)currentPlayState;
- (double)progressDuration;
- (void)play;
- (void)pause;
- (void)seekToTime:(double)time;
@end

static const void *kKyoSCDockKey = &kKyoSCDockKey;
static const void *kKyoSCPlayerKey = &kKyoSCPlayerKey;
static const void *kKyoSCLauncherKey = &kKyoSCLauncherKey;
static BOOL gKyoSCAllowNativePlayer = NO;
static BOOL gKyoSCAutoOpenComments = NO;
static __weak _TtC10SoundCloud20RootTabBarController *gKyoSCRootTabBar = nil;
static id gKyoSCPlayerLauncher = nil;

static void KyoSCSuppressNativeTabBar(UITabBar *tabBar) {
    if (!tabBar) return;
    tabBar.alpha = 0.0;
    tabBar.userInteractionEnabled = NO;
    if ([tabBar respondsToSelector:@selector(backgroundView)]) {
        UIView *bg = [(_TtC10SoundCloud6TabBar *)tabBar backgroundView];
        bg.hidden = YES;
        bg.alpha = 0.0;
    }
}

static void KyoSCSuppressNativeMiniPlayerTree(UIView *root, UIView *skipDock, UIView *ownerRoot, NSUInteger depth) {
    if (!root || root == skipDock || depth > 4) return;
    for (UIView *sub in root.subviews) {
        if (sub == skipDock) continue;
        NSString *cls = NSStringFromClass(sub.class).lowercaseString;
        if ([cls containsString:@"miniplayer"]) {
            sub.hidden = YES;
            sub.alpha = 0.0;
            sub.userInteractionEnabled = NO;
            continue;
        }
        if (sub.bounds.size.height > 0.0 && sub.bounds.size.height < 140.0) {
            KyoSCSuppressNativeMiniPlayerTree(sub, skipDock, ownerRoot, depth + 1);
        } else if (depth < 2) {
            KyoSCSuppressNativeMiniPlayerTree(sub, skipDock, ownerRoot, depth + 1);
        }
    }
}

static void KyoSCSuppressNativeMiniPlayer(UIView *view, UIView *rootView) {
    if (!view) return;
    view.hidden = YES;
    view.alpha = 0.0;
    view.userInteractionEnabled = NO;
    // Also hide SoundCloud's mini-player wrapper/shadow view if it wraps only the mini-player bar.
    UIView *parent = view.superview;
    if (parent && parent != rootView && ![parent isKindOfClass:[UIWindow class]] &&
        parent.bounds.size.height > 0.0 && parent.bounds.size.height < 130.0) {
        parent.hidden = YES;
        parent.alpha = 0.0;
        parent.userInteractionEnabled = NO;
    }
}

static NSString *KyoSCFormatColor(CGColorRef color) {
    if (!color) return @"";
    CGFloat a = CGColorGetAlpha(color);
    if (a < 0.01) return @"";
    const CGFloat *c = CGColorGetComponents(color);
    size_t n = CGColorGetNumberOfComponents(color);
    if (n == 2) {
        int v = (int)lrint(c[0] * 255.0);
        return [NSString stringWithFormat:@" bg=#%02X%02X%02X@%.2f", v, v, v, a];
    }
    if (n >= 3) {
        return [NSString stringWithFormat:@" bg=#%02X%02X%02X@%.2f",
                (int)lrint(c[0] * 255.0), (int)lrint(c[1] * 255.0), (int)lrint(c[2] * 255.0), a];
    }
    return @"";
}

static void KyoSCDumpLayerNode(CALayer *layer, NSUInteger depth, NSUInteger *count, NSMutableString *out) {
    if (!layer || depth > 14 || *count >= 260) return;
    if (layer.hidden || layer.opacity < 0.01) return;
    (*count)++;
    NSString *pad = [@"" stringByPaddingToLength:depth * 2 withString:@" " startingAtIndex:0];
    CGRect f = layer.frame;
    id del = layer.delegate;
    NSString *delName = del ? NSStringFromClass([del class]) : @"-";
    if (delName.length > 52) delName = [delName substringToIndex:52];
    NSMutableString *line = [NSMutableString stringWithFormat:@"%@%@ {%.0f,%.0f %.0fx%.0f} d=%@",
                             pad, NSStringFromClass(layer.class), f.origin.x, f.origin.y, f.size.width, f.size.height, delName];
    [line appendString:KyoSCFormatColor(layer.backgroundColor)];
    if (layer.cornerRadius > 0.1) [line appendFormat:@" r=%.1f", layer.cornerRadius];
    if (layer.masksToBounds) [line appendString:@" clip"];
    id c = layer.contents;
    if (c) {
        if (CFGetTypeID((__bridge CFTypeRef)c) == CGImageGetTypeID()) {
            CGImageRef img = (__bridge CGImageRef)c;
            [line appendFormat:@" IMG=%lux%lu", (unsigned long)CGImageGetWidth(img), (unsigned long)CGImageGetHeight(img)];
        } else {
            [line appendFormat:@" c=%@", NSStringFromClass([c class])];
        }
    }
    [out appendFormat:@"%@\n", line];
    for (CALayer *sub in layer.sublayers) {
        KyoSCDumpLayerNode(sub, depth + 1, count, out);
    }
}

static void KyoSCDumpTabVC(_TtC10SoundCloud20RootTabBarController *root, NSUInteger index) {
    static NSMutableSet<NSNumber *> *dumped = nil;
    if (!dumped) dumped = [NSMutableSet set];
    if ([dumped containsObject:@(index)]) return;
    UIViewController *sel = root.selectedViewController;
    if (!sel || !sel.viewIfLoaded) return;
    [dumped addObject:@(index)];
    NSMutableString *dump = [NSMutableString stringWithFormat:@"=== KyoSCLayers tab=%lu ===\n", (unsigned long)index];
    NSUInteger count = 0;
    KyoSCDumpLayerNode(sel.viewIfLoaded.layer, 0, &count, dump);
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (docs) {
        NSString *path = [docs stringByAppendingPathComponent:[NSString stringWithFormat:@"kyosc_layers_%lu.txt", (unsigned long)index]];
        NSError *werr = nil;
        BOOL ok = [dump writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&werr];
        os_log(OS_LOG_DEFAULT, "KyoSCLayers WROTE %{public}@ ok=%d len=%lu err=%{public}@", path, ok, (unsigned long)dump.length, werr);
    }
}

@interface KyoSCGlassDockCoordinator : NSObject <KyoSCGlassDockDelegate>
@property (nonatomic, weak) _TtC10SoundCloud20RootTabBarController *rootController;
@property (nonatomic, strong) KyoSCGlassDockView *dockView;
@property (nonatomic, weak) KyoSCGlassPlayerViewController *activePlayerVC;
@property (nonatomic, assign) BOOL isPresentingPlayer;
@property (nonatomic, assign) BOOL soundCloudWantsTabBar;
@property (nonatomic, assign) BOOL soundCloudWantsMiniPlayer;
@property (nonatomic, assign) NSUInteger loggedMiniHierarchy;
@end

@implementation KyoSCGlassDockCoordinator

- (void)attachToRoot:(_TtC10SoundCloud20RootTabBarController *)root {
    self.rootController = root;
    gKyoSCRootTabBar = root;
    if (!self.dockView) {
        self.dockView = [[KyoSCGlassDockView alloc] initWithFrame:root.view.bounds];
        self.dockView.delegate = self;
        self.dockView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.soundCloudWantsTabBar = YES;
        self.soundCloudWantsMiniPlayer = [[KyoSCPlaybackBridge shared] hasActiveTrack];
    }
    if (self.dockView.superview != root.view) {
        [root.view addSubview:self.dockView];
    }
    [root.view bringSubviewToFront:self.dockView];
    [self syncStateAnimated:NO];
    static BOOL gKyoSCQueuedHomeDump = NO;
    if (!gKyoSCQueuedHomeDump) {
        gKyoSCQueuedHomeDump = YES;
        __weak _TtC10SoundCloud20RootTabBarController *weakRoot = root;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (weakRoot) KyoSCDumpTabVC(weakRoot, weakRoot.selectedIndex);
        });
    }
}

- (void)syncStateAnimated:(BOOL)animated {
    _TtC10SoundCloud20RootTabBarController *root = self.rootController;
    if (!root || !self.dockView) return;

    KyoSCSuppressNativeTabBar(root.tabBar);
    if (self.loggedMiniHierarchy < 3 && root.view.subviews.count > 0) {
        self.loggedMiniHierarchy++;
        NSMutableArray<NSString *> *desc = [NSMutableArray array];
        for (UIView *sub in root.view.subviews) {
            if (sub == self.dockView) continue;
            [desc addObject:[NSString stringWithFormat:@"%@(%@ h=%.0f hidden=%d)",
                             NSStringFromClass(sub.class),
                             NSStringFromCGRect(sub.frame),
                             sub.bounds.size.height,
                             sub.hidden]];
        }
        NSMutableArray<NSString *> *kids = [NSMutableArray array];
        for (UIViewController *vc in root.childViewControllers) {
            [kids addObject:NSStringFromClass(vc.class)];
        }
        os_log(OS_LOG_DEFAULT, "KyoSC Root subviews [%lu]: %{public}@ | children: %{public}@", (unsigned long)self.loggedMiniHierarchy, desc, kids);
    }
    if ([root respondsToSelector:@selector(miniplayerViewController)]) {
        UIViewController *miniVC = root.miniplayerViewController;
        UIView *miniView = miniVC.viewIfLoaded;
        if (miniView) {
            KyoSCSuppressNativeMiniPlayer(miniView, root.view);
        }
    }
    KyoSCSuppressNativeMiniPlayerTree(root.view, self.dockView, root.view, 0);
    [root.view bringSubviewToFront:self.dockView];

    BOOL hidesForPush = NO;
    UIViewController *selVC = root.selectedViewController;
    if ([selVC isKindOfClass:[UINavigationController class]]) {
        UIViewController *topVC = ((UINavigationController *)selVC).topViewController;
        hidesForPush = (topVC.hidesBottomBarWhenPushed && ((UINavigationController *)selVC).viewControllers.count > 1);
    }
    BOOL showTab = self.soundCloudWantsTabBar && !root.tabBar.hidden && !hidesForPush;
    BOOL showMini = (self.soundCloudWantsMiniPlayer || [[KyoSCPlaybackBridge shared] hasActiveTrack]) && !hidesForPush;

    [self.dockView updateWithTabItems:root.tabBar.items ?: @[]
                        selectedIndex:root.selectedIndex
                             animated:animated];
    [self.dockView setTabBarVisible:showTab animated:animated];
    [self.dockView setMiniPlayerVisible:showMini animated:animated];
    [self.dockView refreshPlaybackState];
}

- (BOOL)hasActiveGlassPlayerFromRoot:(UIViewController *)root {
    if (self.isPresentingPlayer) return YES;
    KyoSCGlassPlayerViewController *active = self.activePlayerVC;
    if (active && (active.viewIfLoaded.window != nil || active.isBeingPresented || active.isBeingDismissed)) {
        return YES;
    }
    UIViewController *cur = root;
    NSUInteger hops = 0;
    while (cur && hops < 16) {
        if ([cur isKindOfClass:[KyoSCGlassPlayerViewController class]]) {
            return YES;
        }
        cur = cur.presentedViewController;
        hops++;
    }
    return NO;
}

- (void)presentLiquidGlassPlayerFromFrame:(CGRect)sourceFrame
                             artworkFrame:(CGRect)artworkFrame
                                  artwork:(nullable UIImage *)artwork {
    _TtC10SoundCloud20RootTabBarController *root = self.rootController ?: gKyoSCRootTabBar;
    if (!root) return;
    if ([self hasActiveGlassPlayerFromRoot:root]) {
        return;
    }
    KyoSCGlassPlayerViewController *playerVC = [[KyoSCGlassPlayerViewController alloc] init];
    playerVC.sourceMiniFrameInWindow = sourceFrame;
    playerVC.sourceArtworkFrameInWindow = artworkFrame;
    playerVC.sourceArtworkImage = artwork;
    self.isPresentingPlayer = YES;
    self.activePlayerVC = playerVC;
    __weak typeof(self) weakSelf = self;
    __weak _TtC10SoundCloud20RootTabBarController *weakRoot = root;
    playerVC.onMorphProgress = ^(CGFloat t) {
        // Exact Chroma PlayerMorph.x curve: mini-player fades seamlessly out/in between t=0.0 and t=0.25.
        CGFloat x = fmin(1.0, fmax(0.0, t / 0.25));
        CGFloat eased = x * x * (3.0 - 2.0 * x);
        [weakSelf.dockView setMiniPlayerMorphAlpha:(1.0 - eased)];
    };
    playerVC.onBeginDismiss = nil;
    playerVC.onDismiss = ^{
        weakSelf.isPresentingPlayer = NO;
        weakSelf.activePlayerVC = nil;
        if (weakRoot) {
            objc_setAssociatedObject(weakRoot, kKyoSCPlayerKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [UIView performWithoutAnimation:^{
            [weakSelf.dockView setMiniPlayerContentHidden:NO];
        }];
        [weakSelf.dockView refreshPlaybackState];
    };
    __weak KyoSCGlassPlayerViewController *weakPlayerVC = playerVC;
    void (^openNativePlayer)(void) = ^{
        _TtC10SoundCloud20RootTabBarController *strongRoot = weakSelf.rootController ?: gKyoSCRootTabBar;
        if (!strongRoot) return;
        id launcher = gKyoSCPlayerLauncher ?: objc_getAssociatedObject(strongRoot, kKyoSCLauncherKey);
        if (!launcher) {
            Class launcherCls = %c(_TtC10SoundCloud24FullScreenPlayerLauncher);
            if (launcherCls) {
                launcher = [[launcherCls alloc] init];
                if (launcher) {
                    gKyoSCPlayerLauncher = launcher;
                    objc_setAssociatedObject(strongRoot, kKyoSCLauncherKey, launcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
        }
        if (!launcher || ![launcher respondsToSelector:@selector(launchFromSourceViewController:animated:completion:)]) {
            os_log(OS_LOG_DEFAULT, "KyoSC openNativePlayer: no launcher available");
            return;
        }
        void (^doLaunch)(void) = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                gKyoSCAllowNativePlayer = YES;
                [(_TtC10SoundCloud24FullScreenPlayerLauncher *)launcher launchFromSourceViewController:strongRoot animated:YES completion:nil];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    gKyoSCAllowNativePlayer = NO;
                });
            });
        };
        KyoSCGlassPlayerViewController *strongPlayer = weakPlayerVC;
        if (strongPlayer && strongPlayer.presentingViewController) {
            [strongPlayer dismissViewControllerAnimated:NO completion:^{
                weakSelf.activePlayerVC = nil;
                [weakSelf.dockView setMiniPlayerContentHidden:NO];
                [weakSelf.dockView setMiniPlayerMorphAlpha:1.0];
                doLaunch();
            }];
        } else {
            doLaunch();
        }
    };
    playerVC.onRequestNativePlayer = ^{
        gKyoSCAutoOpenComments = NO;
        openNativePlayer();
    };
    playerVC.onRequestNativeComments = ^{
        gKyoSCAutoOpenComments = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            gKyoSCAutoOpenComments = NO;
        });
        openNativePlayer();
    };
    playerVC.onRequestArtistProfile = ^{
        [[KyoSCPlaybackBridge shared] openArtistProfile];
    };
    objc_setAssociatedObject(root, kKyoSCPlayerKey, playerVC, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Do NOT hide mini-player prematurely before playerVC's viewWillAppear places the morph card!
    UIViewController *presenter = root;
    while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:playerVC animated:NO completion:^{
        weakSelf.isPresentingPlayer = NO;
    }];
}

#pragma mark - KyoSCGlassDockDelegate

- (void)glassDock:(KyoSCGlassDockView *)dock didSelectTabAtIndex:(NSUInteger)index {
    _TtC10SoundCloud20RootTabBarController *root = self.rootController;
    if (!root || index >= root.viewControllers.count) return;
    if (root.selectedIndex == index) {
        if ([root respondsToSelector:@selector(popTabToRoot)]) {
            [root popTabToRoot];
        } else if ([root.selectedViewController isKindOfClass:[UINavigationController class]]) {
            [(UINavigationController *)root.selectedViewController popToRootViewControllerAnimated:YES];
        }
    } else {
        root.selectedIndex = index;
    }
    [self syncStateAnimated:YES];
    __weak _TtC10SoundCloud20RootTabBarController *weakRoot = root;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakRoot) KyoSCDumpTabVC(weakRoot, index);
    });
}

- (void)glassDockDidTapMiniPlayer:(KyoSCGlassDockView *)dock
             sourceFrameInWindow:(CGRect)frame
            artworkFrameInWindow:(CGRect)artworkFrame
                         artwork:(nullable UIImage *)artwork {
    [self presentLiquidGlassPlayerFromFrame:frame artworkFrame:artworkFrame artwork:artwork];
}

@end

static KyoSCGlassDockCoordinator *KyoSCGetCoordinator(_TtC10SoundCloud20RootTabBarController *root) {
    KyoSCGlassDockCoordinator *coord = objc_getAssociatedObject(root, kKyoSCDockKey);
    if (!coord) {
        coord = [[KyoSCGlassDockCoordinator alloc] init];
        objc_setAssociatedObject(root, kKyoSCDockKey, coord, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return coord;
}

%group RootTabBarGlassHooks
%hook _TtC10SoundCloud20RootTabBarController

- (void)viewDidLoad {
    %orig;
    [KyoSCGetCoordinator(self) attachToRoot:self];
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    [KyoSCGetCoordinator(self) attachToRoot:self];
}

- (void)viewDidLayoutSubviews {
    %orig;
    [KyoSCGetCoordinator(self) syncStateAnimated:NO];
}

- (void)handleTabBarShouldShow {
    %orig;
    KyoSCGlassDockCoordinator *coord = KyoSCGetCoordinator(self);
    coord.soundCloudWantsTabBar = YES;
    [coord syncStateAnimated:YES];
}

- (void)handleTabBarShouldHide {
    %orig;
    KyoSCGlassDockCoordinator *coord = KyoSCGetCoordinator(self);
    coord.soundCloudWantsTabBar = NO;
    [coord syncStateAnimated:YES];
}

- (void)handleMiniPlayerShouldShow {
    %orig;
    KyoSCGlassDockCoordinator *coord = KyoSCGetCoordinator(self);
    coord.soundCloudWantsMiniPlayer = YES;
    [coord syncStateAnimated:YES];
}

- (void)handleMiniPlayerShouldHide {
    %orig;
    KyoSCGlassDockCoordinator *coord = KyoSCGetCoordinator(self);
    coord.soundCloudWantsMiniPlayer = NO;
    [coord syncStateAnimated:YES];
}

- (void)setSelectedTabItemWithType:(NSInteger)type {
    %orig;
    [KyoSCGetCoordinator(self) syncStateAnimated:YES];
}

- (void)tabBarController:(UITabBarController *)tabBarController didSelectViewController:(UIViewController *)viewController {
    %orig;
    [KyoSCGetCoordinator(self) syncStateAnimated:YES];
}

%end
%end

%group SCTabBarSuppressHooks
%hook _TtC10SoundCloud6TabBar

- (void)layoutSubviews {
    %orig;
    KyoSCSuppressNativeTabBar(self);
}

- (void)setItems:(NSArray<UITabBarItem *> *)items animated:(BOOL)animated {
    %orig;
    KyoSCSuppressNativeTabBar(self);
    if (gKyoSCRootTabBar) {
        [KyoSCGetCoordinator(gKyoSCRootTabBar) syncStateAnimated:animated];
    }
}

%end
%end

%group SCMiniPlayerSuppressHooks
%hook _TtC11SCPlayerKit27NewMiniplayerViewController

- (void)viewDidLoad {
    %orig;
    KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded);
}

- (void)viewWillLayoutSubviews {
    %orig;
    KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded);
}

- (void)viewDidLayoutSubviews {
    %orig;
    KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded);
}

%end
%end

%group SCMiniPlayerExtraSuppressHooks
%hook _TtC11SCPlayerKit31NewMiniplayerPageViewController
- (void)viewDidLoad { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerPageVC:self]; }
- (void)viewWillAppear:(BOOL)animated { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerPageVC:self]; }
- (void)viewDidLayoutSubviews { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerPageVC:self]; }
%end
%hook _TtC11SCPlayerKit31NewMiniplayerItemViewController
- (void)viewDidLoad { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerItemVC:self]; }
- (void)viewWillAppear:(BOOL)animated { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerItemVC:self]; }
- (void)viewDidLayoutSubviews { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); [[KyoSCPlaybackBridge shared] registerMiniplayerItemVC:self]; }
- (void)didPressLikeButton:(id)sender { %orig; [[KyoSCPlaybackBridge shared] noteMiniplayerLikeTapped:self]; }
%end
%end

%group SCTrackLikeSyncHooks
%hook TrackPlayerPresenter
- (void)showLikedState:(BOOL)liked {
    %orig;
    [[KyoSCPlaybackBridge shared] noteLikedState:liked forTrackKey:nil];
}
%end
%end

%group SCPlayerLauncherGlassHooks
%hook _TtC10SoundCloud24FullScreenPlayerLauncher

- (instancetype)init {
    id inst = %orig;
    if (inst) {
        gKyoSCPlayerLauncher = inst;
    }
    return inst;
}

- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion {
    gKyoSCPlayerLauncher = self;
    if (sourceVC) {
        objc_setAssociatedObject(gKyoSCRootTabBar ?: sourceVC, kKyoSCLauncherKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (gKyoSCAllowNativePlayer || !gKyoSCRootTabBar || ![[KyoSCPlaybackBridge shared] hasActiveTrack]) {
        %orig;
        return;
    }
    KyoSCGlassDockCoordinator *coord = KyoSCGetCoordinator(gKyoSCRootTabBar);
    [coord presentLiquidGlassPlayerFromFrame:[coord.dockView miniPlayerFrameInWindow]
                                artworkFrame:[coord.dockView miniArtworkFrameInWindow]
                                     artwork:[coord.dockView currentArtworkImage]];
    if (completion) {
        completion();
    }
}

%end
%end

%group SCPlaybackSyncHooks
%hook _TtC8Playback15PlaybackService

- (void)playerDidTransitionToState:(id)transition {
    %orig;
    if (!transition) return;
    NSInteger state = [transition respondsToSelector:@selector(state)] ? [(KyoSCStateTransitionCompat *)transition state] : -1;
    NSUInteger reason = [transition respondsToSelector:@selector(reason)] ? [(KyoSCStateTransitionCompat *)transition reason] : 0;
    id item = [transition respondsToSelector:@selector(item)] ? [(KyoSCStateTransitionCompat *)transition item] : nil;
    [[KyoSCPlaybackBridge shared] noteTransitionState:state reason:reason item:item];
}

- (void)playerDidProgressToDuration:(double)duration {
    %orig;
    [[KyoSCPlaybackBridge shared] noteProgressDuration:duration];
}

- (void)play {
    [[KyoSCPlaybackBridge shared] noteExternalPlayCommand:YES];
    %orig;
}

- (void)pause {
    [[KyoSCPlaybackBridge shared] noteExternalPlayCommand:NO];
    %orig;
}

- (void)setRepeatMode:(NSInteger)mode {
    %orig;
    [[KyoSCPlaybackBridge shared] noteRepeatModeChanged:mode];
}

- (void)setShuffled:(BOOL)shuffled {
    %orig;
    [[KyoSCPlaybackBridge shared] noteShuffledChanged:shuffled];
}

%end
%end

%group SCNativePlayerSyncHooks
%hook _TtC8Playback17NativeQueuePlayer

- (NSInteger)currentPlayState {
    [[KyoSCPlaybackBridge shared] registerNativePlayer:self];
    return %orig;
}

- (double)progressDuration {
    [[KyoSCPlaybackBridge shared] registerNativePlayer:self];
    return %orig;
}

- (void)play {
    [[KyoSCPlaybackBridge shared] registerNativePlayer:self];
    %orig;
}

- (void)pause {
    [[KyoSCPlaybackBridge shared] registerNativePlayer:self];
    %orig;
}

- (void)seekToTime:(double)time {
    [[KyoSCPlaybackBridge shared] registerNativePlayer:self];
    %orig;
}

%end
%end

%group SCTrackCommentsAutoOpenHooks
%hook TrackPlayerViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!gKyoSCAutoOpenComments) return;
    gKyoSCAutoOpenComments = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if ([self respondsToSelector:@selector(openComments)]) {
            [self openComments];
        } else if ([self respondsToSelector:@selector(openComments:)]) {
            [self openComments:nil];
        } else if ([self respondsToSelector:@selector(openCommentsButton)]) {
            UIControl *btn = self.openCommentsButton;
            if ([btn isKindOfClass:[UIControl class]]) {
                [btn sendActionsForControlEvents:UIControlEventTouchUpInside];
            }
        }
    });
}

%end
%end

%group SCStreamURLCaptureHooks
%hook AVURLAsset

- (instancetype)initWithURL:(NSURL *)URL options:(NSDictionary<NSString *, id> *)options {
    id asset = %orig;
    if ([URL isKindOfClass:[NSURL class]]) {
        NSString *host = URL.host.lowercaseString ?: @"";
        if ([host containsString:@"sndcdn"] || [host containsString:@"soundcloud"] ||
            [URL.path.lowercaseString containsString:@".mp3"] || [URL.path.lowercaseString containsString:@".m3u8"]) {
            NSDictionary *headers = nil;
            id h = options[@"AVURLAssetHTTPHeaderFieldsKey"];
            if ([h isKindOfClass:[NSDictionary class]]) {
                NSMutableDictionary *copy = [NSMutableDictionary dictionary];
                [(NSDictionary *)h enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
                    if ([key isKindOfClass:[NSString class]] && [value isKindOfClass:[NSString class]]) {
                        copy[key] = value;
                    }
                }];
                headers = copy;
            }
            [[KyoSCDownloader sharedDownloader] noteStreamingURL:URL headers:headers];
        }
    }
    return asset;
}

%end
%end

void KyoSCInitGlassUI(void) {
    NSUInteger installed = 0;
    if (objc_getClass("_TtC10SoundCloud20RootTabBarController")) { %init(RootTabBarGlassHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud6TabBar")) { %init(SCTabBarSuppressHooks); installed++; }
    if (objc_getClass("_TtC11SCPlayerKit27NewMiniplayerViewController")) { %init(SCMiniPlayerSuppressHooks); installed++; }
    if (objc_getClass("_TtC11SCPlayerKit31NewMiniplayerPageViewController") && objc_getClass("_TtC11SCPlayerKit31NewMiniplayerItemViewController")) { %init(SCMiniPlayerExtraSuppressHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud24FullScreenPlayerLauncher")) { %init(SCPlayerLauncherGlassHooks); installed++; }
    if (objc_getClass("_TtC8Playback15PlaybackService")) { %init(SCPlaybackSyncHooks); installed++; }
    if (objc_getClass("_TtC8Playback17NativeQueuePlayer")) { %init(SCNativePlayerSyncHooks); installed++; }
    if (objc_getClass("TrackPlayerPresenter")) { %init(SCTrackLikeSyncHooks); installed++; }
    if (objc_getClass("TrackPlayerViewController")) { %init(SCTrackCommentsAutoOpenHooks); installed++; }
    if (objc_getClass("AVURLAsset")) { %init(SCStreamURLCaptureHooks); installed++; }
    os_log(OS_LOG_DEFAULT, "KyoSC Glass UI initialized (installed=%{public}lu)", (unsigned long)installed);
}
