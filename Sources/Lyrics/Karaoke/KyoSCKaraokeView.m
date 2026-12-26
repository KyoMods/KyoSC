#import "KyoSCKaraokeInternal.h"
#import "KyoSCGlass.h"
#import <os/log.h>
#import <math.h>

#pragma mark - Karaoke View

typedef struct {
    NSInteger start, end;
} KyoSCKaraokeSpan;

typedef struct {
    NSInteger start, end, line;
} KyoSCKaraokeBreak;

@interface KyoSCKaraokeView () <UIScrollViewDelegate>
@end

@implementation KyoSCKaraokeView {
    UIScrollView *_scroll;
    BOOL _browsing;
    CADisplayLink *_link;
    NSString *_track;
    NSArray<KyoSCKaraokeLine *> *_lines;
    NSArray<NSNumber *> *_tops;
    NSMutableDictionary<NSNumber *, KyoSCKaraokeLineView *> *_shown;
    CGFloat _focusTop;
    CGFloat _sightOffset, _sightFocus;
    NSUInteger _sightArrangement;
    NSUInteger _build;
    UIFont *_font;
    KyoSCKaraokeSpan *_spans;
    KyoSCKaraokeBreak *_breaks;
    NSUInteger _breakCount;
    NSInteger _sung[kMostSung];
    NSUInteger _sungCount;
    NSInteger _focus;
    NSInteger _openBreak;
    NSUInteger _arrangement;
    KyoSCKaraokeBreakView *_dots;
    NSInteger _dotsLine;
    CFTimeInterval _stillSince;
    KyoSCKaraokeStyle *_style;
    BOOL _hasSpoken, _hasTranslation;
    UIButton *_extras;
    CGFloat _builtWidth;
    BOOL _showing;
    CAGradientLayer *_fade;
    UILabel *_credit;
    CGFloat _fontSize, _margin, _lineGap, _blurPerLine, _maxBlur;
    BOOL _crediting;
    BOOL _sweepsEstimates;
    double _clock;
    NSInteger _reported;
    CFTimeInterval _clockTime;
    BOOL _plain;
    UISelectionFeedbackGenerator *_seekHaptic;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _focus = _openBreak = -1;
    _fontSize = kFontSize;
    _margin = kMargin;
    _lineGap = kLineGap;
    _blurPerLine = kBlurPerLine;
    _maxBlur = kMaxBlur;
    _shown = [NSMutableDictionary dictionary];
    _sightArrangement = NSUIntegerMax;
    _seekHaptic = [[UISelectionFeedbackGenerator alloc] init];

    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.whiteColor.CGColor,
                     (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    _fade.locations = @[@0, @(kEdgeFade), @(1 - kEdgeFade), @1];

    _scroll = [[UIScrollView alloc] initWithFrame:self.bounds];
    _scroll.layer.mask = _fade;
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.alwaysBounceVertical = YES;
    _scroll.scrollsToTop = NO;
    _scroll.hidden = YES;
    _scroll.delegate = self;
    [self addSubview:_scroll];

    _credit = [[UILabel alloc] initWithFrame:CGRectZero];
    _credit.font = [UIFont systemFontOfSize:kCreditSize weight:UIFontWeightSemibold];
    _credit.textColor = [UIColor colorWithWhite:1 alpha:kCreditAlpha];
    _credit.hidden = YES;
    _crediting = KyoSCLyricsCreditEnabled();
    _sweepsEstimates = KyoSCLyricsSimulateWordsEnabled();
    [self addSubview:_credit];

    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(restyle) name:KyoSCLyricsTextDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(lyricsUpdated:) name:KyoSCLyricsDidUpdateNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(scheduleLink) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(scheduleLink) name:UIApplicationWillResignActiveNotification object:nil];
    return self;
}

- (void)dealloc {
    [_link invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    free(_spans);
    free(_breaks);
}

- (void)setPausedForTransition:(BOOL)pausedForTransition {
    if (_pausedForTransition == pausedForTransition) return;
    _pausedForTransition = pausedForTransition;
    [self scheduleLink];
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    [self scheduleLink];
}

- (void)resetTrack {
    _track = nil;
    _lines = nil;
    _builtWidth = 0;
    _clock = 0;
    _reported = -1;
    [self creditTo:nil];
    [self dropLineViews];
    [self offerExtras];
}

- (void)reloadCurrentTrack {
    [self resetTrack];
    [self syncTrackAndLines];
    [self scheduleLink];
}

- (void)lyricsUpdated:(NSNotification *)note {
    NSString *updatedKey = note.userInfo[@"trackKey"];
    NSString *currentKey = [[KyoSCPlaybackBridge shared] currentTrackKey];
    if (updatedKey && currentKey && ![updatedKey isEqualToString:currentKey]) return;
    [self syncTrackAndLines];
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    if (_extras && !_extras.hidden && CGRectContainsPoint(_extras.frame, [tap locationInView:self])) return;
    if (_plain) return;
    CGPoint point = [tap locationInView:_scroll];
    for (KyoSCKaraokeLineView *view in _shown.allValues) {
        if (!CGRectContainsPoint(CGRectInset(view.frame, -_margin, -_lineGap / 2), point)) continue;
        NSTimeInterval targetSec = view.line.start / 1000.0;
        _clock = view.line.start;
        _reported = view.line.start;
        if (self.onSeek) self.onSeek(targetSec);
        [[KyoSCPlaybackBridge shared] seekToTime:targetSec];
        [_seekHaptic selectionChanged];
        [self followSong];
        return;
    }
}

#pragma mark - Scrolling by hand

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(followSong) object:nil];
    _browsing = YES;
    for (KyoSCKaraokeLineView *view in _shown.allValues) view.blur = 0;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self showLinesInSight];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate && !_plain) [self performSelector:@selector(followSong) withObject:nil afterDelay:kBrowseHold];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (!_plain) [self performSelector:@selector(followSong) withObject:nil afterDelay:kBrowseHold];
}

- (void)followSong {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(followSong) object:nil];
    if (!_browsing) return;
    _browsing = NO;
    [UIView animateWithDuration:0.7 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ self->_scroll.contentOffset = CGPointZero; } completion:nil];
    [self placeLinesAnimated:YES];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(followSong) object:nil];
        _browsing = NO;
    }
    [self scheduleLink];
}

- (void)scheduleLink {
    [_link invalidate];
    _link = nil;
    if (!self.window || self.hidden || _pausedForTransition) return;
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(80, 120, 120);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)alignFade {
    CALayer *shown = (CALayer *)_scroll.layer.presentationLayer ?: _scroll.layer;
    CGRect frame = CGRectMake(0, shown.bounds.origin.y, self.bounds.size.width, self.bounds.size.height);
    if (CGRectEqualToRect(frame, _fade.frame)) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fade.frame = frame;
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self alignFade];
    _scroll.contentSize = self.bounds.size;
    [_credit sizeToFit];
    _credit.frame = CGRectMake(_margin, self.bounds.size.height - _credit.bounds.size.height - kCreditBottom,
                               _credit.bounds.size.width, _credit.bounds.size.height);
    if (_extras && !_extras.hidden) {
        _extras.frame = CGRectMake(_margin, self.bounds.size.height - kExtrasSide - kExtrasBottom, kExtrasSide, kExtrasSide);
        _credit.center = CGPointMake(CGRectGetMaxX(_extras.frame) + kExtrasCreditGap + _credit.bounds.size.width / 2, _extras.center.y);
    }
    if (_lines && self.bounds.size.width != _builtWidth) [self rebuild];
}

- (void)dropLineViews {
    for (UIView *view in _shown.allValues) [view removeFromSuperview];
    [_shown removeAllObjects];
    _tops = nil;
    _sightArrangement = NSUIntegerMax;
    _build++;
    [self forgetSung];
}

- (void)forgetSung {
    _sungCount = 0;
    _focus = _openBreak = -1;
    _arrangement++;
    [_dots removeFromSuperview];
    _dots = nil;
}

- (void)timeLines {
    free(_spans);
    free(_breaks);
    NSUInteger count = _lines.count;
    _spans = calloc(count + 1, sizeof(KyoSCKaraokeSpan));
    _breaks = calloc(count + 1, sizeof(KyoSCKaraokeBreak));
    _breakCount = 0;
    _hasSpoken = _hasTranslation = NO;
    _plain = KyoSCKaraokeLinesTiming(_lines) == KyoSCKaraokeTimingNone;
    NSInteger sungTo = 0;
    for (NSUInteger i = 0; i < count; i++) {
        KyoSCKaraokeLine *line = _lines[i];
        _spans[i] = (KyoSCKaraokeSpan){line.start, KyoSCKaraokeSungEnd(line)};
        if (!_plain && line.start - sungTo >= kBreakMinMs) _breaks[_breakCount++] = (KyoSCKaraokeBreak){sungTo, line.start, (NSInteger)i};
        sungTo = MAX(sungTo, _spans[i].end);
        _hasSpoken = _hasSpoken || line.pronunciation != nil || line.backing.pronunciation != nil;
        _hasTranslation = _hasTranslation || line.translation.length > 0;
    }
    [self offerExtras];
}

- (void)rebuild {
    [self dropLineViews];
    _browsing = NO;
    _scroll.contentOffset = CGPointZero;
    _builtWidth = self.bounds.size.width;
    CGFloat width = _builtWidth - 2 * _margin;
    if (width <= 0) return;
    _font = [UIFont systemFontOfSize:_fontSize weight:UIFontWeightBold];
    KyoSCKaraokeStyle *style = _style = [self styleNow];
    NSArray<KyoSCKaraokeLine *> *lines = _lines;
    CGFloat gap = _lineGap;
    NSUInteger build = _build;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        NSArray<NSNumber *> *tops = KyoSCKaraokeTopsOf(lines, width, style, gap);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (build != self->_build) return;
            self->_tops = tops;
            [self placeLinesAnimated:NO];
            [self showLinesInSight];
        });
    });
}

#pragma mark - Extras (Pronunciation & Translation)

- (KyoSCKaraokeStyle *)styleNow {
    return [[KyoSCKaraokeStyle alloc] initWithSize:_fontSize
                                             order:KyoSCLyricsTextOrder()
                                     pronunciation:_hasSpoken && KyoSCLyricsTextShown(KyoSCLyricsTextPronunciation)
                                       translation:_hasTranslation && KyoSCLyricsTextShown(KyoSCLyricsTextTranslation)];
}

- (void)restyle {
    _crediting = KyoSCLyricsCreditEnabled();
    _sweepsEstimates = KyoSCLyricsSimulateWordsEnabled();
    os_log(OS_LOG_DEFAULT, "KyoSC Lyrics restyle: credit=%{public}d simulateWords=%{public}d timing=%{public}lu",
           _crediting, _sweepsEstimates, (unsigned long)KyoSCKaraokeLinesTiming(_lines));
    [self creditTo:_crediting ? KyoSCLyricsCreditFor(_track) : nil];
    [self offerExtras];
    if (!_lines || !_tops || _builtWidth <= 0) return;
    KyoSCKaraokeStyle *style = [self styleNow];
    NSArray<KyoSCKaraokeLine *> *lines = _lines;
    CGFloat width = _builtWidth - 2 * _margin, gap = _lineGap;
    NSUInteger build = ++_build;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        NSArray<NSNumber *> *tops = KyoSCKaraokeTopsOf(lines, width, style, gap);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (build != self->_build) return;
            [self showStyle:style tops:tops];
        });
    });
}

- (void)showStyle:(KyoSCKaraokeStyle *)style tops:(NSArray<NSNumber *> *)tops {
    CATransition *fade = [CATransition animation];
    fade.type = kCATransitionFade;
    fade.duration = kRestyleFade;
    [_scroll.layer addAnimation:fade forKey:@"restyle"];
    for (UIView *view in _shown.allValues) [view removeFromSuperview];
    [_shown removeAllObjects];
    _style = style;
    _tops = tops;
    _sightArrangement = NSUIntegerMax;
    [self placeLinesAnimated:NO];
    [self showLinesInSight];
    for (NSUInteger i = 0; i < _sungCount; i++) [self viewForLine:_sung[i]].active = YES;
    for (KyoSCKaraokeLineView *view in _shown.allValues) [view.layer removeAnimationForKey:@"blur"];
}

- (void)offerExtras {
    BOOL offered = _lines && (_hasSpoken || _hasTranslation);
    if (!offered) {
        _extras.hidden = YES;
        [self setNeedsLayout];
        return;
    }
    if (!_extras) {
        UIImage *glyph = [UIImage systemImageNamed:@"translate" withConfiguration:
                          [UIImageSymbolConfiguration configurationWithPointSize:kExtrasGlyph weight:UIImageSymbolWeightSemibold]];
        Class cfgClass = [UIButtonConfiguration class];
        UIButtonConfiguration *config = nil;
        if ([cfgClass respondsToSelector:@selector(glassButtonConfiguration)]) {
            config = [(id)cfgClass glassButtonConfiguration];
        }
        if (!config) {
            config = [UIButtonConfiguration filledButtonConfiguration];
            config.baseBackgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
        }
        config.image = glyph;
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.baseForegroundColor = UIColor.whiteColor;
        _extras = [UIButton buttonWithConfiguration:config primaryAction:nil];
        _extras.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        _extras.showsMenuAsPrimaryAction = YES;
        _extras.preferredMenuElementOrder = UIContextMenuConfigurationElementOrderFixed;
        _extras.accessibilityLabel = @"Pronunciation and translation";
        [self addSubview:_extras];
    }
    NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
    if (_hasSpoken) {
        BOOL on = KyoSCLyricsTextShown(KyoSCLyricsTextPronunciation);
        [items addObject:[UIAction actionWithTitle:on ? @"Hide Pronunciation" : @"Show Pronunciation"
                                             image:[UIImage systemImageNamed:@"character.phonetic"] identifier:nil
                                           handler:^(UIAction *action) { KyoSCSetLyricsTextShown(KyoSCLyricsTextPronunciation, !on); }]];
    }
    if (_hasTranslation) {
        BOOL on = KyoSCLyricsTextShown(KyoSCLyricsTextTranslation);
        [items addObject:[UIAction actionWithTitle:on ? @"Hide Translation" : @"Show Translation"
                                             image:[UIImage systemImageNamed:@"character.bubble"] identifier:nil
                                           handler:^(UIAction *action) { KyoSCSetLyricsTextShown(KyoSCLyricsTextTranslation, !on); }]];
    }
    _extras.menu = [UIMenu menuWithChildren:items];
    _extras.hidden = NO;
    [self setNeedsLayout];
}

#pragma mark - Placement & Rendering

- (CGFloat)topOfLine:(NSInteger)index {
    CGFloat top = self.bounds.size.height * kAnchor + _tops[index].doubleValue - _focusTop;
    return _openBreak >= 0 && index >= _openBreak ? top + [self breakRoom] : top;
}

- (CGFloat)breakRoom {
    return ceil(_font.lineHeight) + _lineGap;
}

- (BOOL)isSung:(NSInteger)index {
    for (NSUInteger i = 0; i < _sungCount; i++) {
        if (_sung[i] == index) return YES;
    }
    return NO;
}

- (NSInteger)distanceOf:(NSInteger)index {
    if (_plain) return 0;
    if (_openBreak >= 0) return index >= _openBreak ? index - _openBreak + 1 : _openBreak - index;
    if (!_sungCount) return labs(index - _focus);
    NSInteger nearest = NSIntegerMax;
    for (NSUInteger i = 0; i < _sungCount; i++) nearest = MIN(nearest, labs(index - _sung[i]));
    return nearest;
}

- (KyoSCKaraokeLineView *)viewForLine:(NSInteger)index {
    KyoSCKaraokeLineView *view = _shown[@(index)];
    if (view || !_tops || index < 0 || index >= (NSInteger)_tops.count) return view;
    view = [[KyoSCKaraokeLineView alloc] initWithLine:_lines[index] width:_builtWidth - 2 * _margin style:_style under:nil
                                              blurred:_maxBlur > 0 && !_plain sweepsEstimates:_sweepsEstimates];
    if (_plain) [view showPlain];
    [_scroll addSubview:view];
    _shown[@(index)] = view;
    [self placeLine:view at:index animated:NO];
    return view;
}

- (void)showLinesInSight {
    if (!_tops.count) return;
    CGFloat offset = ((CALayer *)_scroll.layer.presentationLayer ?: _scroll.layer).bounds.origin.y;
    if (offset == _sightOffset && _focusTop == _sightFocus && _arrangement == _sightArrangement) return;
    _sightOffset = offset;
    _sightFocus = _focusTop;
    _sightArrangement = _arrangement;
    CGFloat height = self.bounds.size.height;
    CGFloat from = offset - kSightBehind * height, to = offset + (1 + kSightAhead) * height, slack = kSightSlack * height;
    NSMutableArray<NSNumber *> *gone = [NSMutableArray array];
    for (NSNumber *key in _shown) {
        NSInteger index = key.integerValue;
        CGFloat top = [self topOfLine:index], bottom = top + _shown[key].bounds.size.height;
        if (![self isSung:index] && (bottom < from - slack || top > to + slack)) [gone addObject:key];
    }
    for (NSNumber *key in gone) {
        [_shown[key] removeFromSuperview];
        [_shown removeObjectForKey:key];
    }
    NSInteger count = (NSInteger)_tops.count;
    NSMutableArray<NSNumber *> *wanted = [NSMutableArray array];
    for (NSInteger index = 0; index < count; index++) {
        if (_shown[@(index)]) continue;
        CGFloat top = [self topOfLine:index];
        CGFloat bottom = index + 1 < count ? [self topOfLine:index + 1] - _lineGap : top + height;
        if (bottom < from || top > to) continue;
        [wanted addObject:@(index)];
    }
    CGFloat middle = offset + height / 2;
    [wanted sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        CGFloat da = fabs([self topOfLine:a.integerValue] - middle), db = fabs([self topOfLine:b.integerValue] - middle);
        return da < db ? NSOrderedAscending : da > db ? NSOrderedDescending : NSOrderedSame;
    }];
    NSUInteger made = 0;
    for (NSNumber *index in wanted) {
        if (made++ == kLinesPerFrame) {
            _sightOffset = -CGFLOAT_MAX;
            break;
        }
        [self viewForLine:index.integerValue];
    }
}

- (void)placeLine:(KyoSCKaraokeLineView *)view at:(NSInteger)index animated:(BOOL)animated {
    CGFloat height = self.bounds.size.height;
    NSInteger distance = [self distanceOf:index], below = index - _focus;
    CGRect frame = CGRectMake(_margin, [self topOfLine:index], view.bounds.size.width, view.bounds.size.height);
    CGPoint center = CGPointMake(view.right ? CGRectGetMaxX(frame) : _margin, CGRectGetMidY(frame));
    CGFloat scale = distance == 0 ? 1 : kDimScale;
    CGAffineTransform transform = CGAffineTransformMakeScale(scale, scale);
    view.blur = distance == 0 || _browsing ? 0 : MIN(_maxBlur, distance * _blurPerLine);
    BOOL near = CGRectIntersectsRect(CGRectInset(self.bounds, 0, -height / 2), frame)
             || CGRectIntersectsRect(CGRectInset(self.bounds, 0, -height / 2), view.frame);
    if (!animated || !near) {
        view.center = center;
        view.transform = transform;
        return;
    }
    NSTimeInterval delay = below > 0 ? MIN(0.3, below * 0.04) : 0;
    [UIView animateWithDuration:0.7 delay:delay usingSpringWithDamping:0.86 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        view.center = center;
        view.transform = transform;
    } completion:nil];
}

- (void)placeLinesAnimated:(BOOL)animated {
    if (_browsing || !_tops.count) return;
    _focusTop = _tops[(NSUInteger)MAX(_focus, 0)].doubleValue;
    [self showLinesInSight];
    for (NSNumber *key in _shown) [self placeLine:_shown[key] at:key.integerValue animated:animated];
    [self placeBreak];
    CGFloat lastTop = _tops.lastObject.doubleValue + (_openBreak >= 0 ? [self breakRoom] : 0);
    _scroll.contentInset = UIEdgeInsetsMake(_focusTop, 0, MAX(0, lastTop - _focusTop), 0);
}

- (void)placeBreak {
    if (_openBreak < 0) {
        [_dots removeFromSuperview];
        return;
    }
    if (!_dots) {
        _dots = [[KyoSCKaraokeBreakView alloc] initWithFont:_font];
        _dotsLine = -1;
    }
    if (_dotsLine != _openBreak) {
        _dots.rightToLeft = KyoSCKaraokeReadsRightToLeft(KyoSCKaraokeLineText(_lines[(NSUInteger)_openBreak]));
        for (NSUInteger i = 0; i < _breakCount; i++) {
            if (_breaks[i].line == _openBreak) [_dots playFrom:_breaks[i].start to:_breaks[i].end];
        }
        _dotsLine = _openBreak;
    }
    if (_dots.superview != _scroll) [_scroll addSubview:_dots];
    _dots.right = KyoSCKaraokeAlignsRight(_lines[(NSUInteger)_openBreak]);
    CGFloat top = [self topOfLine:_openBreak] - [self breakRoom];
    _dots.frame = CGRectMake(_margin, top, _builtWidth - 2 * _margin, _dots.bounds.size.height);
}

- (void)creditTo:(NSString *)source {
    NSString *text = source.length && _crediting ? [NSString stringWithFormat:@"Lyrics from %@", source] : nil;
    if (text == _credit.text || [text isEqualToString:_credit.text]) return;
    _credit.text = text;
    _credit.hidden = !_showing || !text.length;
    [self setNeedsLayout];
}

- (void)setShowing:(BOOL)showing {
    if (showing == _showing) return;
    _showing = showing;
    _scroll.hidden = !showing;
    _credit.hidden = !showing || !_credit.text.length;
}

- (double)clockMsWithPlaying:(BOOL)isPlaying {
    NSInteger raw = [[KyoSCPlaybackBridge shared] positionMs];
    CFTimeInterval shown = _link ? _link.targetTimestamp : CACurrentMediaTime();
    BOOL running = isPlaying;
    if (running) _stillSince = 0;
    else if (!_stillSince) _stillSince = shown;
    // Advance smoothly at 120Hz between progressDuration updates, gently correcting drift.
    double reported = raw + (running && raw != _reported ? (shown - CACurrentMediaTime()) * 1000.0 : 0.0);
    double predicted = _clock + (running && _clockTime > 0 ? (shown - _clockTime) * 1000.0 : 0.0);
    if (raw != _reported || !running || fabs(raw - predicted) > kClockSnapMs) {
        double target = (raw != _reported) ? reported : raw;
        double error = target - predicted;
        _clock = raw < 0 || !running || fabs(error) > kClockSnapMs ? target : predicted + error * kClockPull;
    } else {
        _clock = predicted;
    }
    _reported = raw;
    _clockTime = shown;
    return _clock;
}

- (void)syncTrackAndLines {
    NSString *track = [[KyoSCPlaybackBridge shared] currentTrackKey];
    if (!(track == _track || [track isEqualToString:_track])) {
        _track = track;
        _lines = nil;
        _builtWidth = 0;
        [self creditTo:nil];
        [self dropLineViews];
        [self offerExtras];
    }
    NSArray<KyoSCKaraokeLine *> *kept = track.length ? KyoSCKaraokeLinesForTrack(track) : nil;
    if (kept && kept != _lines) {
        _lines = kept;
        _builtWidth = 0;
        [self timeLines];
        [self setNeedsLayout];
        if (self.bounds.size.width > 0) [self rebuild];
    }
    [self setShowing:_tops != nil];
    if (_crediting && _lines && !_credit.text.length) {
        [self creditTo:KyoSCLyricsCreditFor(track)];
    }
}

- (void)tick {
    [self syncTrackAndLines];
    if (!_tops) return;
    [self alignFade];
    if (_plain) {
        [self showLinesInSight];
        return;
    }

    BOOL isPlaying = [[KyoSCPlaybackBridge shared] effectiveIsPlaying];
    double now = [self clockMsWithPlaying:isPlaying];
    NSInteger sung[kMostSung], focus, openBreak;
    NSUInteger count = [self sungAt:now into:sung focus:&focus openBreak:&openBreak];
    if (focus != _focus || openBreak != _openBreak || count != _sungCount || memcmp(sung, _sung, count * sizeof(NSInteger))) {
        for (NSUInteger i = 0; i < _sungCount; i++) {
            BOOL still = NO;
            for (NSUInteger j = 0; j < count; j++) still = still || sung[j] == _sung[i];
            if (!still) _shown[@(_sung[i])].active = NO;
        }
        for (NSUInteger j = 0; j < count; j++) {
            if (![self isSung:sung[j]]) [self viewForLine:sung[j]].active = YES;
        }
        BOOL jump = labs(focus - _focus) > 2;
        memcpy(_sung, sung, count * sizeof(NSInteger));
        _sungCount = count;
        _focus = focus;
        _openBreak = openBreak;
        _arrangement++;
        if (openBreak < 0) [_dots removeFromSuperview];
        [self placeLinesAnimated:!jump];
    } else {
        [self showLinesInSight];
    }
    for (NSUInteger i = 0; i < _sungCount; i++) [_shown[@(_sung[i])] showTime:now];
    if (_dots.superview) {
        BOOL running = isPlaying && (!_stillSince || _link.targetTimestamp - _stillSince < kStillFor);
        [_dots showTime:now running:running at:_link.targetTimestamp];
    }
}

- (NSUInteger)sungAt:(double)now into:(NSInteger *)sung focus:(NSInteger *)focus openBreak:(NSInteger *)openBreak {
    NSInteger count = (NSInteger)_lines.count, last = -1;
    while (last + 1 < count && _spans[last + 1].start <= now) last++;
    *openBreak = -1;
    NSInteger breakLine = -1;
    for (NSUInteger i = 0; i < _breakCount; i++) {
        KyoSCKaraokeBreak pause = _breaks[i];
        if (now < pause.start || now >= pause.end) continue;
        breakLine = pause.line;
        if (now < pause.end - kBreakCollapse * 1000) *openBreak = pause.line;
    }
    NSUInteger found = 0;
    for (NSInteger i = 0; i <= last && found < kMostSung; i++) {
        if (_spans[i].end > now || (i == last && breakLine < 0)) sung[found++] = i;
    }
    *focus = breakLine >= 0 ? breakLine : found ? sung[0] : last;
    return found;
}

@end
