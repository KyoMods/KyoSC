#import "KyoSCAppIconPickerViewController.h"
#import "KyoSCAppIconManager.h"
#import "KyoSCGlass.h"

static const CGFloat kKyoSCGridPadding = 16.0;
static const CGFloat kKyoSCGridSpacing = 12.0;
static const CGFloat kKyoSCIconCornerRatio = 0.2237;

#pragma mark - Header View

@interface KyoSCAppIconSectionHeader : UICollectionReusableView
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@end

@implementation KyoSCAppIconSectionHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _titleLabel.textColor = [UIColor secondaryLabelColor];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];
        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kKyoSCGridPadding + 4.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-kKyoSCGridPadding],
            [_titleLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8.0],
        ]];
    }
    return self;
}

@end

#pragma mark - Grid Cell (KyoCloud 3x3)

@interface KyoSCAppIconGridCell : UICollectionViewCell
- (void)configureWithOption:(KyoSCAppIconOption *)option selected:(BOOL)isSelected;
@end

@implementation KyoSCAppIconGridCell {
    UIView *_ringView;
    UIImageView *_iconView;
    UIView *_badgeView;
    UILabel *_titleLabel;
    NSLayoutConstraint *_iconWidthConstraint;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor clearColor];

        _ringView = [[UIView alloc] init];
        _ringView.backgroundColor = [UIColor clearColor];
        _ringView.layer.cornerCurve = kCACornerCurveContinuous;
        _ringView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_ringView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconView.layer.borderWidth = 0.5;
        _iconView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
        _iconView.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [_ringView addSubview:_iconView];

        _badgeView = [[UIView alloc] init];
        _badgeView.backgroundColor = KyoSCAccentColor();
        _badgeView.layer.cornerRadius = 11.0;
        _badgeView.layer.borderWidth = 2.0;
        _badgeView.layer.borderColor = [UIColor blackColor].CGColor;
        _badgeView.hidden = YES;
        _badgeView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_badgeView];

        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:10.0 weight:UIImageSymbolWeightBold];
        UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark" withConfiguration:symCfg]];
        check.tintColor = [UIColor whiteColor];
        check.contentMode = UIViewContentModeCenter;
        check.translatesAutoresizingMaskIntoConstraints = NO;
        [_badgeView addSubview:check];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.85;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_titleLabel];

        _iconWidthConstraint = [_iconView.widthAnchor constraintEqualToConstant:76.0];

        [NSLayoutConstraint activateConstraints:@[
            [_ringView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:2.0],
            [_ringView.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],

            _iconWidthConstraint,
            [_iconView.heightAnchor constraintEqualToAnchor:_iconView.widthAnchor],
            [_iconView.topAnchor constraintEqualToAnchor:_ringView.topAnchor constant:4.0],
            [_iconView.bottomAnchor constraintEqualToAnchor:_ringView.bottomAnchor constant:-4.0],
            [_iconView.leadingAnchor constraintEqualToAnchor:_ringView.leadingAnchor constant:4.0],
            [_iconView.trailingAnchor constraintEqualToAnchor:_ringView.trailingAnchor constant:-4.0],

            [_badgeView.widthAnchor constraintEqualToConstant:22.0],
            [_badgeView.heightAnchor constraintEqualToConstant:22.0],
            [_badgeView.trailingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:5.0],
            [_badgeView.bottomAnchor constraintEqualToAnchor:_iconView.bottomAnchor constant:5.0],

            [check.centerXAnchor constraintEqualToAnchor:_badgeView.centerXAnchor],
            [check.centerYAnchor constraintEqualToAnchor:_badgeView.centerYAnchor],

            [_titleLabel.topAnchor constraintEqualToAnchor:_ringView.bottomAnchor constant:6.0],
            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:2.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-2.0],
        ]];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MAX(64.0, MIN(92.0, floor(self.contentView.bounds.size.width - 14.0)));
    _iconWidthConstraint.constant = side;
    CGFloat iconRadius = floor(side * kKyoSCIconCornerRatio);
    _iconView.layer.cornerRadius = iconRadius;
    _ringView.layer.cornerRadius = iconRadius + 4.0;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    KyoSCApplyPressScale(self.contentView, highlighted, 0.93);
}

- (void)configureWithOption:(KyoSCAppIconOption *)option selected:(BOOL)isSelected {
    _iconView.image = [KyoSCAppIconManager previewImageForOption:option];
    _titleLabel.text = option.displayName;
    if (isSelected) {
        _ringView.layer.borderWidth = 2.5;
        _ringView.layer.borderColor = KyoSCAccentColor().CGColor;
        _badgeView.hidden = NO;
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    } else {
        _ringView.layer.borderWidth = 0.0;
        _ringView.layer.borderColor = [UIColor clearColor].CGColor;
        _badgeView.hidden = YES;
        _titleLabel.textColor = [UIColor secondaryLabelColor];
        _titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    }
}

@end

#pragma mark - Default Icon Row Cell

@interface KyoSCAppIconRowCell : UICollectionViewCell
- (void)configureWithOption:(KyoSCAppIconOption *)option selected:(BOOL)isSelected;
@end

@implementation KyoSCAppIconRowCell {
    UIImageView *_iconView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIImageView *_checkView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
        self.contentView.layer.cornerRadius = 14.0;
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
        self.contentView.clipsToBounds = YES;

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerRadius = 11.0;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconView.layer.borderWidth = 0.5;
        _iconView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_iconView];

        UIStackView *stack = [[UIStackView alloc] init];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.spacing = 2.0;
        stack.translatesAutoresizingMaskIntoConstraints = NO;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
        _titleLabel.textColor = [UIColor whiteColor];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
        _subtitleLabel.textColor = [UIColor secondaryLabelColor];

        [stack addArrangedSubview:_titleLabel];
        [stack addArrangedSubview:_subtitleLabel];
        [self.contentView addSubview:stack];

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        _checkView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:cfg]];
        _checkView.tintColor = KyoSCAccentColor();
        _checkView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_checkView];

        [NSLayoutConstraint activateConstraints:@[
            [_iconView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:14.0],
            [_iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:48.0],
            [_iconView.heightAnchor constraintEqualToConstant:48.0],

            [stack.leadingAnchor constraintEqualToAnchor:_iconView.trailingAnchor constant:14.0],
            [stack.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [stack.trailingAnchor constraintLessThanOrEqualToAnchor:_checkView.leadingAnchor constant:-12.0],

            [_checkView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-16.0],
            [_checkView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_checkView.widthAnchor constraintEqualToConstant:24.0],
            [_checkView.heightAnchor constraintEqualToConstant:24.0],
        ]];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    KyoSCApplyPressScale(self.contentView, highlighted, 0.98);
}

- (void)configureWithOption:(KyoSCAppIconOption *)option selected:(BOOL)isSelected {
    _iconView.image = [KyoSCAppIconManager previewImageForOption:option];
    _titleLabel.text = option.displayName;
    _subtitleLabel.text = option.subtitle;
    _checkView.hidden = !isSelected;
    if (isSelected) {
        self.contentView.layer.borderWidth = 1.5;
        self.contentView.layer.borderColor = [KyoSCAccentColor() colorWithAlphaComponent:0.75].CGColor;
    } else {
        self.contentView.layer.borderWidth = 0.0;
        self.contentView.layer.borderColor = [UIColor clearColor].CGColor;
    }
}

@end

#pragma mark - KyoSCAppIconPickerViewController

@interface KyoSCAppIconPickerViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UIView *heroCard;
@property (nonatomic, strong) UIImageView *heroIconView;
@property (nonatomic, strong) UILabel *heroTitleLabel;
@property (nonatomic, strong) UILabel *heroSubtitleLabel;
@property (nonatomic, strong) NSArray<KyoSCAppIconOption *> *kyocloudIcons;
@property (nonatomic, strong) KyoSCAppIconOption *defaultIcon;
@property (nonatomic, assign) BOOL isSwitching;
@end

@implementation KyoSCAppIconPickerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor blackColor];
    self.title = @"App Icon";

    _kyocloudIcons = [KyoSCAppIconManager kyocloudOptions];
    _defaultIcon = [KyoSCAppIconManager defaultOption];

    [self buildHeroCard];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.scrollDirection = UICollectionViewScrollDirectionVertical;
    layout.minimumInteritemSpacing = kKyoSCGridSpacing;
    layout.minimumLineSpacing = 18.0;

    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.backgroundColor = [UIColor blackColor];
    _collectionView.alwaysBounceVertical = YES;
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    [_collectionView registerClass:[KyoSCAppIconGridCell class] forCellWithReuseIdentifier:@"grid"];
    [_collectionView registerClass:[KyoSCAppIconRowCell class] forCellWithReuseIdentifier:@"row"];
    [_collectionView registerClass:[KyoSCAppIconSectionHeader class]
        forSupplementaryViewOfKind:UICollectionElementKindSectionHeader
               withReuseIdentifier:@"header"];
    [self.view addSubview:_collectionView];

    [NSLayoutConstraint activateConstraints:@[
        [_heroCard.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:14.0],
        [_heroCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:kKyoSCGridPadding],
        [_heroCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-kKyoSCGridPadding],

        [_collectionView.topAnchor constraintEqualToAnchor:_heroCard.bottomAnchor constant:8.0],
        [_collectionView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_collectionView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    [self refreshHero];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleIconChanged)
                                                 name:KyoSCAppIconDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildHeroCard {
    _heroCard = [[UIView alloc] init];
    _heroCard.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    _heroCard.layer.cornerRadius = 20.0;
    _heroCard.layer.cornerCurve = kCACornerCurveContinuous;
    _heroCard.layer.borderWidth = 0.5;
    _heroCard.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    _heroCard.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_heroCard];

    _heroIconView = [[UIImageView alloc] init];
    _heroIconView.contentMode = UIViewContentModeScaleAspectFill;
    _heroIconView.clipsToBounds = YES;
    _heroIconView.layer.cornerRadius = 15.0;
    _heroIconView.layer.cornerCurve = kCACornerCurveContinuous;
    _heroIconView.layer.borderWidth = 0.5;
    _heroIconView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    _heroIconView.translatesAutoresizingMaskIntoConstraints = NO;
    [_heroCard addSubview:_heroIconView];

    UILabel *kicker = [[UILabel alloc] init];
    kicker.text = @"ACTIVE ICON";
    kicker.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
    kicker.textColor = KyoSCAccentColor();

    _heroTitleLabel = [[UILabel alloc] init];
    _heroTitleLabel.font = [UIFont systemFontOfSize:20.0 weight:UIFontWeightBold];
    _heroTitleLabel.textColor = [UIColor whiteColor];

    _heroSubtitleLabel = [[UILabel alloc] init];
    _heroSubtitleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    _heroSubtitleLabel.textColor = [UIColor secondaryLabelColor];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[kicker, _heroTitleLabel, _heroSubtitleLabel]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 2.0;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [_heroCard addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [_heroIconView.leadingAnchor constraintEqualToAnchor:_heroCard.leadingAnchor constant:16.0],
        [_heroIconView.topAnchor constraintEqualToAnchor:_heroCard.topAnchor constant:14.0],
        [_heroIconView.bottomAnchor constraintEqualToAnchor:_heroCard.bottomAnchor constant:-14.0],
        [_heroIconView.widthAnchor constraintEqualToConstant:66.0],
        [_heroIconView.heightAnchor constraintEqualToConstant:66.0],

        [stack.leadingAnchor constraintEqualToAnchor:_heroIconView.trailingAnchor constant:16.0],
        [stack.trailingAnchor constraintEqualToAnchor:_heroCard.trailingAnchor constant:-16.0],
        [stack.centerYAnchor constraintEqualToAnchor:_heroIconView.centerYAnchor],
    ]];
}

- (void)refreshHero {
    KyoSCAppIconOption *active = [KyoSCAppIconManager currentOption];
    _heroIconView.image = [KyoSCAppIconManager previewImageForOption:active];
    _heroTitleLabel.text = active.displayName;
    _heroSubtitleLabel.text = active.subtitle;
}

- (void)handleIconChanged {
    [self refreshHero];
    [self.collectionView reloadData];
}

- (BOOL)isOptionSelected:(KyoSCAppIconOption *)option {
    NSString *current = [KyoSCAppIconManager currentIconName];
    if (option.isDefault) return current.length == 0;
    return [option.iconName isEqualToString:current];
}

#pragma mark - UICollectionViewDataSource

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return 2;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)self.kyocloudIcons.count : 1;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView
           viewForSupplementaryElementOfKind:(NSString *)kind
                                 atIndexPath:(NSIndexPath *)indexPath {
    KyoSCAppIconSectionHeader *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind
                                                                           withReuseIdentifier:@"header"
                                                                                  forIndexPath:indexPath];
    header.titleLabel.text = indexPath.section == 0 ? @"KYOCLOUD" : @"ORIGINAL";
    return header;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        KyoSCAppIconGridCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"grid" forIndexPath:indexPath];
        KyoSCAppIconOption *opt = self.kyocloudIcons[(NSUInteger)indexPath.item];
        [cell configureWithOption:opt selected:[self isOptionSelected:opt]];
        return cell;
    }
    KyoSCAppIconRowCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"row" forIndexPath:indexPath];
    [cell configureWithOption:self.defaultIcon selected:[self isOptionSelected:self.defaultIcon]];
    return cell;
}

#pragma mark - UICollectionViewDelegateFlowLayout

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
referenceSizeForHeaderInSection:(NSInteger)section {
    return CGSizeMake(collectionView.bounds.size.width, section == 0 ? 38.0 : 42.0);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView
                        layout:(UICollectionViewLayout *)collectionViewLayout
        insetForSectionAtIndex:(NSInteger)section {
    return UIEdgeInsetsMake(4.0, kKyoSCGridPadding, section == 0 ? 12.0 : 32.0, kKyoSCGridPadding);
}

- (CGSize)collectionView:(UICollectionView *)collectionView
                  layout:(UICollectionViewLayout *)collectionViewLayout
  sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat availableW = collectionView.bounds.size.width - kKyoSCGridPadding * 2.0;
    if (indexPath.section == 0) {
        CGFloat cellW = floor((availableW - kKyoSCGridSpacing * 2.0) / 3.0);
        CGFloat iconSide = MAX(64.0, MIN(92.0, floor(cellW - 14.0)));
        return CGSizeMake(cellW, iconSide + 36.0);
    }
    return CGSizeMake(availableW, 74.0);
}

#pragma mark - UICollectionViewDelegate

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (self.isSwitching) return;
    KyoSCAppIconOption *opt = indexPath.section == 0
        ? self.kyocloudIcons[(NSUInteger)indexPath.item]
        : self.defaultIcon;
    if ([self isOptionSelected:opt]) return;

    self.isSwitching = YES;
    UISelectionFeedbackGenerator *selGen = [[UISelectionFeedbackGenerator alloc] init];
    [selGen selectionChanged];

    __weak typeof(self) weakSelf = self;
    [KyoSCAppIconManager applyOption:opt completion:^(NSError * _Nullable error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.isSwitching = NO;
        UINotificationFeedbackGenerator *notif = [[UINotificationFeedbackGenerator alloc] init];
        if (error) {
            [notif notificationOccurred:UINotificationFeedbackTypeError];
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Could Not Change Icon"
                                                                           message:error.localizedDescription
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        } else {
            [notif notificationOccurred:UINotificationFeedbackTypeSuccess];
            [self refreshHero];
            [self.collectionView reloadData];
        }
    }];
}

@end
