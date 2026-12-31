#import "KyoSCSettings.h"
#import "KyoSCAppIconManager.h"
#import "KyoSCAppIconPickerViewController.h"
#import "KyoSCGlass.h"
#import "KyoSCLyrics.h"

NSNotificationName const KyoSCSettingsDidChangeNotification = @"kyosc.settings.didChange";
NSString * const KyoSCVersion = @"v1";

NSString * const KyoSCKeyGlassEnabled        = @"kyosc.glass.enabled";
NSString * const KyoSCKeyHomeGlassEnabled    = @"kyosc.glass.homeEnabled";
NSString * const KyoSCKeyLibraryGlassEnabled = @"kyosc.glass.libraryEnabled";
NSString * const KyoSCKeyHideUpsells         = @"kyosc.hideUpsells";
NSString * const KyoSCKeyShowExplicitBadge   = @"kyosc.showExplicit";

@implementation KyoSCSettings

+ (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)def {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if ([d objectForKey:key] == nil) return def;
    return [d boolForKey:key];
}

+ (BOOL)glassEnabled        { return [self boolForKey:KyoSCKeyGlassEnabled defaultValue:YES]; }
+ (BOOL)homeGlassEnabled    { return [self boolForKey:KyoSCKeyHomeGlassEnabled defaultValue:YES]; }
+ (BOOL)libraryGlassEnabled { return [self boolForKey:KyoSCKeyLibraryGlassEnabled defaultValue:YES]; }
+ (BOOL)hideUpsells         { return [self boolForKey:KyoSCKeyHideUpsells defaultValue:YES]; }
+ (BOOL)showExplicitBadge   { return [self boolForKey:KyoSCKeyShowExplicitBadge defaultValue:YES]; }

+ (void)setBool:(BOOL)value forKey:(NSString *)key {
    [[NSUserDefaults standardUserDefaults] setBool:value forKey:key];
    [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCSettingsDidChangeNotification object:nil];
}

+ (UIViewController * _Nullable)topViewController {
    UIWindow *win = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]] && scene.activationState == UISceneActivationStateForegroundActive) {
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) { win = w; break; }
            }
            if (!win) win = ws.windows.firstObject;
        }
    }
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

+ (void)presentFromViewController:(nullable UIViewController *)presenter {
    UIViewController *host = presenter ?: [self topViewController];
    if (!host) return;
    if ([host isKindOfClass:[KyoSCSettingsViewController class]]) return;
    KyoSCSettingsViewController *vc = [[KyoSCSettingsViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    if (@available(iOS 16.0, *)) {
        nav.sheetPresentationController.prefersGrabberVisible = YES;
        nav.sheetPresentationController.preferredCornerRadius = 32.0;
    }
    [host presentViewController:nav animated:YES completion:nil];
}

@end

#pragma mark - Settings Table Model & Cell

@interface KyoSCSettingRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, assign) BOOL isDisclosure;
@property (nonatomic, copy, nullable) BOOL (^getter)(void);
@property (nonatomic, copy, nullable) void (^setter)(BOOL on);
@property (nonatomic, copy, nullable) NSString * (^valueText)(void);
@property (nonatomic, copy, nullable) UIImage * (^previewImage)(void);
@property (nonatomic, copy, nullable) void (^onTap)(void);
@end

@implementation KyoSCSettingRow
@end

@interface KyoSCSettingSection : NSObject
@property (nonatomic, copy, nullable) NSString *header;
@property (nonatomic, copy, nullable) NSString *footer;
@property (nonatomic, strong) NSArray<KyoSCSettingRow *> *rows;
@end

@implementation KyoSCSettingSection
@end

@interface KyoSCSwitchCell : UITableViewCell
@property (nonatomic, strong, readonly) UISwitch *toggleSwitch;
@property (nonatomic, copy, nullable) void (^onToggle)(BOOL on);
@end

@implementation KyoSCSwitchCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        _toggleSwitch = [[UISwitch alloc] init];
        _toggleSwitch.onTintColor = KyoSCAccentColor();
        [_toggleSwitch addTarget:self action:@selector(handleValueChanged:) forControlEvents:UIControlEventValueChanged];
        self.accessoryView = _toggleSwitch;
    }
    return self;
}

- (void)handleValueChanged:(UISwitch *)sender {
    if (self.onToggle) {
        self.onToggle(sender.isOn);
    }
}

@end

#pragma mark - KyoSCSettingsViewController

@interface KyoSCSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSArray<KyoSCSettingSection *> *sections;
@end

@implementation KyoSCSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor blackColor];
    self.title = @"KyoSC Settings";

    UINavigationBarAppearance *std = [[UINavigationBarAppearance alloc] init];
    [std configureWithOpaqueBackground];
    std.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1.0];
    std.shadowColor = [UIColor separatorColor];
    std.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};

    UINavigationBarAppearance *edge = [[UINavigationBarAppearance alloc] init];
    [edge configureWithTransparentBackground];
    edge.titleTextAttributes = @{NSForegroundColorAttributeName: [UIColor whiteColor]};

    self.navigationController.navigationBar.standardAppearance = std;
    self.navigationController.navigationBar.scrollEdgeAppearance = edge;
    self.navigationController.navigationBar.tintColor = [UIColor whiteColor];

    UIBarButtonItem *closeItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(handleClose)];
    self.navigationItem.rightBarButtonItem = closeItem;

    [self buildSections];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = [UIColor blackColor];
    _tableView.separatorColor = [UIColor separatorColor];
    _tableView.rowHeight = UITableViewAutomaticDimension;
    _tableView.estimatedRowHeight = 56.0;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    [_tableView registerClass:[KyoSCSwitchCell class] forCellReuseIdentifier:@"switch"];
    [self configureTableFooter];
    [self.view addSubview:_tableView];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleAppIconDidChange)
                                                 name:KyoSCAppIconDidChangeNotification
                                               object:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateTableFooterLayout];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)handleAppIconDidChange {
    [self.tableView reloadData];
}

- (void)handleClose {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (KyoSCSettingRow *)switchRowWithTitle:(NSString *)title
                               subtitle:(nullable NSString *)subtitle
                                 getter:(BOOL (^)(void))getter
                                 setter:(void (^)(BOOL on))setter {
    KyoSCSettingRow *row = [[KyoSCSettingRow alloc] init];
    row.title = title;
    row.subtitle = subtitle;
    row.getter = getter;
    row.setter = setter;
    return row;
}

static NSString *KyoSCSettingsFooterText(void) {
    id rawVersion = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *appVersion = [rawVersion isKindOfClass:[NSString class]]
        ? [(NSString *)rawVersion stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : @"";
    if (appVersion.length > 0) {
        return [NSString stringWithFormat:@"KyoSC %@ · SoundCloud %@", KyoSCVersion, appVersion];
    }
    return [NSString stringWithFormat:@"KyoSC %@", KyoSCVersion];
}

- (void)configureTableFooter {
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 1)];
    footer.backgroundColor = [UIColor clearColor];

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.text = KyoSCSettingsFooterText();
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = [UIColor secondaryLabelColor];
    label.numberOfLines = 0;

    [footer addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:footer.leadingAnchor constant:20.0],
        [label.trailingAnchor constraintEqualToAnchor:footer.trailingAnchor constant:-20.0],
        [label.topAnchor constraintEqualToAnchor:footer.topAnchor constant:8.0],
        [label.bottomAnchor constraintEqualToAnchor:footer.bottomAnchor constant:-24.0],
    ]];

    self.tableView.tableFooterView = footer;
    [self updateTableFooterLayout];
}

- (void)updateTableFooterLayout {
    UIView *footer = self.tableView.tableFooterView;
    if (!footer) {
        return;
    }
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width <= 0.0) {
        return;
    }
    CGSize target = CGSizeMake(width, UILayoutFittingCompressedSize.height);
    CGSize fitted = [footer systemLayoutSizeFittingSize:target
                          withHorizontalFittingPriority:UILayoutPriorityRequired
                                verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGRect frame = footer.frame;
    if (fabs(CGRectGetWidth(frame) - width) > 0.5 || fabs(CGRectGetHeight(frame) - fitted.height) > 0.5) {
        frame.size.width = width;
        frame.size.height = fitted.height;
        footer.frame = frame;
        self.tableView.tableFooterView = footer;
    }
}

- (void)buildSections {
    __weak typeof(self) weakSelf = self;
    KyoSCSettingRow *appIconRow = [[KyoSCSettingRow alloc] init];
    appIconRow.title = @"App Icon";
    appIconRow.isDisclosure = YES;
    appIconRow.valueText = ^NSString * {
        return [KyoSCAppIconManager currentOption].displayName;
    };
    appIconRow.previewImage = ^UIImage * {
        return [KyoSCAppIconManager previewImageForOption:[KyoSCAppIconManager currentOption]];
    };
    appIconRow.onTap = ^{
        KyoSCAppIconPickerViewController *picker = [[KyoSCAppIconPickerViewController alloc] init];
        [weakSelf.navigationController pushViewController:picker animated:YES];
    };

    KyoSCSettingSection *appearance = [[KyoSCSettingSection alloc] init];
    appearance.header = @"Appearance";
    appearance.footer = @"Some layout changes apply after reopening a screen.";
    appearance.rows = @[
        appIconRow,
        [self switchRowWithTitle:@"Native Liquid Glass"
                        subtitle:@"Use UIGlassEffect on bars and controls"
                          getter:^BOOL { return [KyoSCSettings glassEnabled]; }
                          setter:^(BOOL on) { [KyoSCSettings setBool:on forKey:KyoSCKeyGlassEnabled]; }],
        [self switchRowWithTitle:@"Home Glass Cards"
                        subtitle:@"Your likes banner and shortcut tiles"
                          getter:^BOOL { return [KyoSCSettings homeGlassEnabled]; }
                          setter:^(BOOL on) { [KyoSCSettings setBool:on forKey:KyoSCKeyHomeGlassEnabled]; }],
        [self switchRowWithTitle:@"Library Glass Card"
                        subtitle:@"Transfer your faves card in Library"
                          getter:^BOOL { return [KyoSCSettings libraryGlassEnabled]; }
                          setter:^(BOOL on) { [KyoSCSettings setBool:on forKey:KyoSCKeyLibraryGlassEnabled]; }],
    ];

    KyoSCSettingSection *general = [[KyoSCSettingSection alloc] init];
    general.header = @"General";
    general.rows = @[
        [self switchRowWithTitle:@"Hide Ads & Upsells"
                        subtitle:@"Remove Listen Ad-Free, Go+ trials and subscribe prompts"
                          getter:^BOOL { return [KyoSCSettings hideUpsells]; }
                          setter:^(BOOL on) { [KyoSCSettings setBool:on forKey:KyoSCKeyHideUpsells]; }],
    ];

    KyoSCSettingSection *player = [[KyoSCSettingSection alloc] init];
    player.header = @"Player";
    player.rows = @[
        [self switchRowWithTitle:@"Explicit Badge"
                        subtitle:@"Show E badge before artist name"
                          getter:^BOOL { return [KyoSCSettings showExplicitBadge]; }
                          setter:^(BOOL on) { [KyoSCSettings setBool:on forKey:KyoSCKeyShowExplicitBadge]; }],
    ];

    KyoSCSettingSection *lyrics = [[KyoSCSettingSection alloc] init];
    lyrics.header = @"Lyrics";
    lyrics.rows = @[
        [self switchRowWithTitle:@"Simulate Word Timing"
                        subtitle:@"Word-by-word sweep for line-synced lyrics"
                          getter:^BOOL { return KyoSCLyricsSimulateWordsEnabled(); }
                          setter:^(BOOL on) { KyoSCSetLyricsSimulateWordsEnabled(on); }],
        [self switchRowWithTitle:@"Show Source Credit"
                        subtitle:@"Display lyrics provider below lines"
                          getter:^BOOL { return KyoSCLyricsCreditEnabled(); }
                          setter:^(BOOL on) { KyoSCSetLyricsCreditEnabled(on); }],
    ];

    NSMutableArray<KyoSCSettingRow *> *providerRows = [NSMutableArray array];
    for (KyoSCLyricsProvider *p in KyoSCLyricsAllProviders()) {
        NSString *key = [p.key copy];
        [providerRows addObject:[self switchRowWithTitle:p.name
                                                subtitle:p.detail
                                                  getter:^BOOL { return KyoSCLyricsProviderEnabled(key); }
                                                  setter:^(BOOL on) {
            KyoSCLyricsSetProviderEnabled(key, on);
            KyoSCLyricsReloadCurrent();
        }]];
    }
    KyoSCSettingSection *providers = [[KyoSCSettingSection alloc] init];
    providers.header = @"Lyrics Services";
    providers.rows = providerRows;

    self.sections = @[appearance, general, player, lyrics, providers];
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.sections[(NSUInteger)section].rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[(NSUInteger)section].header;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return self.sections[(NSUInteger)section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KyoSCSettingRow *row = self.sections[(NSUInteger)indexPath.section].rows[(NSUInteger)indexPath.row];
    if (row.isDisclosure) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"value"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"value"];
            cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        UIListContentConfiguration *cfg = [UIListContentConfiguration valueCellConfiguration];
        cfg.text = row.title;
        cfg.textProperties.color = [UIColor labelColor];
        cfg.textProperties.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
        cfg.secondaryText = row.valueText ? row.valueText() : nil;
        cfg.secondaryTextProperties.color = [UIColor secondaryLabelColor];
        cfg.secondaryTextProperties.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
        if (row.previewImage) {
            UIImage *img = row.previewImage();
            if (img) {
                cfg.image = img;
                cfg.imageProperties.maximumSize = CGSizeMake(28.0, 28.0);
                cfg.imageProperties.reservedLayoutSize = CGSizeMake(28.0, 28.0);
                cfg.imageProperties.cornerRadius = 6.5;
            }
        }
        cell.contentConfiguration = cfg;
        return cell;
    }

    KyoSCSwitchCell *cell = [tableView dequeueReusableCellWithIdentifier:@"switch" forIndexPath:indexPath];
    UIListContentConfiguration *cfg = [UIListContentConfiguration subtitleCellConfiguration];
    cfg.text = row.title;
    cfg.textProperties.color = [UIColor labelColor];
    cfg.textProperties.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    cfg.secondaryText = row.subtitle;
    cfg.secondaryTextProperties.color = [UIColor secondaryLabelColor];
    cfg.secondaryTextProperties.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
    cfg.secondaryTextProperties.numberOfLines = 2;
    cfg.textToSecondaryTextVerticalPadding = 2.0;
    cell.contentConfiguration = cfg;
    cell.toggleSwitch.on = row.getter ? row.getter() : NO;
    cell.onToggle = row.setter;
    return cell;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    KyoSCSettingRow *row = self.sections[(NSUInteger)indexPath.section].rows[(NSUInteger)indexPath.row];
    if (row.onTap) {
        row.onTap();
    }
}

@end
