%config(generator=internal);

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCGlass.h"
#import "KyoSCGlassTabBar.h"
#import "KyoSCGlassPlayerViewController.h"
#import "KyoSCGlassUI.h"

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
@end

@interface _TtC10SoundCloud24FullScreenPlayerLauncher : NSObject
- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion;
@end

static const void *kKyoSCDockKey = &kKyoSCDockKey;
static const void *kKyoSCPlayerKey = &kKyoSCPlayerKey;
static const void *kKyoSCLauncherKey = &kKyoSCLauncherKey;
static BOOL gKyoSCAllowNativePlayer = NO;
static __weak _TtC10SoundCloud20RootTabBarController *gKyoSCRootTabBar = nil;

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

@interface KyoSCGlassDockCoordinator : NSObject <KyoSCGlassDockDelegate>
@property (nonatomic, weak) _TtC10SoundCloud20RootTabBarController *rootController;
@property (nonatomic, strong) KyoSCGlassDockView *dockView;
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

- (void)presentLiquidGlassPlayerFromFrame:(CGRect)sourceFrame
                             artworkFrame:(CGRect)artworkFrame
                                  artwork:(nullable UIImage *)artwork {
    _TtC10SoundCloud20RootTabBarController *root = self.rootController ?: gKyoSCRootTabBar;
    if (!root) return;
    if (root.presentedViewController && [root.presentedViewController isKindOfClass:[KyoSCGlassPlayerViewController class]]) {
        return;
    }
    KyoSCGlassPlayerViewController *playerVC = [[KyoSCGlassPlayerViewController alloc] init];
    playerVC.sourceMiniFrameInWindow = sourceFrame;
    playerVC.sourceArtworkFrameInWindow = artworkFrame;
    playerVC.sourceArtworkImage = artwork;
    __weak typeof(self) weakSelf = self;
    playerVC.onBeginDismiss = ^{
        [weakSelf.dockView setMiniPlayerContentHidden:NO];
    };
    playerVC.onDismiss = ^{
        [weakSelf.dockView setMiniPlayerContentHidden:NO];
        [weakSelf.dockView refreshPlaybackState];
    };
    playerVC.onRequestNativePlayer = ^{
        _TtC10SoundCloud20RootTabBarController *strongRoot = weakSelf.rootController ?: gKyoSCRootTabBar;
        id launcher = strongRoot ? objc_getAssociatedObject(strongRoot, kKyoSCLauncherKey) : nil;
        if (strongRoot && launcher && [launcher respondsToSelector:@selector(launchFromSourceViewController:animated:completion:)]) {
            gKyoSCAllowNativePlayer = YES;
            [launcher launchFromSourceViewController:strongRoot animated:YES completion:nil];
            gKyoSCAllowNativePlayer = NO;
        }
    };
    playerVC.onRequestArtistProfile = ^{
        [[KyoSCPlaybackBridge shared] openArtistProfile];
    };
    objc_setAssociatedObject(root, kKyoSCPlayerKey, playerVC, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self.dockView setMiniPlayerContentHidden:YES];
    UIViewController *presenter = root;
    while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) {
        presenter = presenter.presentedViewController;
    }
    [presenter presentViewController:playerVC animated:NO completion:nil];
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
- (void)viewDidLoad { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
- (void)viewWillAppear:(BOOL)animated { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
- (void)viewDidLayoutSubviews { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
%end
%hook _TtC11SCPlayerKit31NewMiniplayerItemViewController
- (void)viewDidLoad { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
- (void)viewWillAppear:(BOOL)animated { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
- (void)viewDidLayoutSubviews { %orig; KyoSCSuppressNativeMiniPlayer(self.view, gKyoSCRootTabBar.viewIfLoaded); }
%end
%end

%group SCPlayerLauncherGlassHooks
%hook _TtC10SoundCloud24FullScreenPlayerLauncher

- (void)launchFromSourceViewController:(UIViewController *)sourceVC animated:(BOOL)animated completion:(void (^)(void))completion {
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

void KyoSCInitGlassUI(void) {
    NSUInteger installed = 0;
    if (objc_getClass("_TtC10SoundCloud20RootTabBarController")) { %init(RootTabBarGlassHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud6TabBar")) { %init(SCTabBarSuppressHooks); installed++; }
    if (objc_getClass("_TtC11SCPlayerKit27NewMiniplayerViewController")) { %init(SCMiniPlayerSuppressHooks); installed++; }
    if (objc_getClass("_TtC11SCPlayerKit31NewMiniplayerPageViewController") && objc_getClass("_TtC11SCPlayerKit31NewMiniplayerItemViewController")) { %init(SCMiniPlayerExtraSuppressHooks); installed++; }
    if (objc_getClass("_TtC10SoundCloud24FullScreenPlayerLauncher")) { %init(SCPlayerLauncherGlassHooks); installed++; }
    os_log(OS_LOG_DEFAULT, "KyoSC Glass UI initialized (installed=%{public}lu)", (unsigned long)installed);
}
