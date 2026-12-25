// Ported 1:1 from Apple Music/tweak/Sources/Redesigned/Lyrics/SGRKaraokeView.m.
// Exact Apple Music / Chroma karaoke styling, Fritsch-Carlson monotone cubic word-fill sweep,
// spring lift, gaussian blur by distance, RTL & duet alignment, backing vocals, pronunciation,
// translation menu (with dynamic iOS 26/27 Liquid Glass config compat for SDK 16.5),
// 3-dot instrumental break, 80-120 Hz CADisplayLink, off-main-thread layout, lazy line creation,
// tap-to-seek, 3s browse hold, and source credit label.
#import "KyoSCKaraokeView.h"
#import "KyoSCGlass.h"
#import <os/log.h>
#import <math.h>
#import <string.h>

static const CGFloat kFontSize = 30, kMargin = 24, kLineGap = 24, kRowTighten = 2;
static const CGFloat kDimAlpha = 0.3, kFillEdge = 22, kLift = 2.5, kDimScale = 0.97;
static const CGFloat kAnchor = 0.28;
static const CGFloat kEdgeFade = 0.1;
static const CGFloat kBlurPerLine = 1.4, kMaxBlur = 6;
static const CGFloat kBackingScale = 0.62, kBackingAlpha = 0.8, kBackingGap = 4;
static const CGFloat kCreditSize = 12, kCreditAlpha = 0.4, kCreditBottom = 10;
static const CGFloat kExtrasSide = 44, kExtrasBottom = 12, kExtrasGlyph = 17, kExtrasCreditGap = 12;
static const NSTimeInterval kRestyleFade = 0.3;
static const NSTimeInterval kBrowseHold = 3;
static const double kFloatMinMs = 700, kFloatLeadMs = 80;
static const NSTimeInterval kWholeFade = 0.35;
static const double kWholeRiseMs = 900;
static const double kClockSnapMs = 250, kClockPull = 0.08;
static const CGFloat kSightBehind = 0.5, kSightAhead = 0.5, kSightSlack = 0.25;
static NSString *const kBlurPath = @"filters.gaussianBlur.inputRadius";
enum { kMostSung = 6 };
static const NSInteger kBreakMinMs = 7000;
static const CGFloat kDotShare = 0.5, kDotGapShare = 0.27;
static const double kBreakWait = 0.25, kBreakIn = 0.4, kBreakFadeIn = 0.16, kBreathHalf = 4, kBreathLow = 0.85, kBreathHigh = 1.12;
static const double kBreakOut = 0.35, kBreakSwell = 1.2, kBreakSwellShare = 0.35, kBreakCollapse = 0.5;
static const double kBreakSlack = 0.03;
static const CFTimeInterval kStillFor = 0.1;
static const NSUInteger kLinesPerFrame = 4;
static const CGFloat kSecondShare = 0.67, kThirdShare = 0.54;
static const CGFloat kPairTighten = 2, kPairGap = 4, kPartGap = 6;
static const CGFloat kTranslationLit = 0.6;
static const CFTimeInterval kBreakEpoch = 1.0;

@interface KyoSCCAFilterCompat : NSObject
+ (instancetype)filterWithType:(NSString *)type;
@end

@interface UIButtonConfiguration (KyoSCGlassButtonConfigCompat)
+ (instancetype)glassButtonConfiguration;
@end

static BOOL readsRightToLeft(NSString *text) {
    static NSCharacterSet *rightToLeft, *leftToRight;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *scripts = [NSMutableCharacterSet new];
        [scripts addCharactersInRange:NSMakeRange(0x0590, 0x370)];
        [scripts addCharactersInRange:NSMakeRange(0xFB1D, 0x2E3)];
        [scripts addCharactersInRange:NSMakeRange(0xFE70, 0x90)];
        [scripts addCharactersInRange:NSMakeRange(0x10800, 0x800)];
        [scripts addCharactersInRange:NSMakeRange(0x1E800, 0x800)];
        NSMutableCharacterSet *letters = [NSCharacterSet.letterCharacterSet mutableCopy];
        [letters formIntersectionWithCharacterSet:scripts.invertedSet];
        leftToRight = [letters copy];
        [scripts formIntersectionWithCharacterSet:NSCharacterSet.letterCharacterSet];
        rightToLeft = [scripts copy];
    });
    NSUInteger first = [text rangeOfCharacterFromSet:rightToLeft].location;
    return first != NSNotFound && first < [text rangeOfCharacterFromSet:leftToRight].location;
}

static BOOL alignsRight(KyoSCKaraokeLine *line) {
    return (line.align == KyoSCKaraokeAlignTrailing) != readsRightToLeft(KyoSCKaraokeLineText(line));
}

static UILabel *wordLabel(NSString *text, UIFont *font, UIColor *color, CGRect frame, BOOL rightToLeft) {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = color;
    if (!rightToLeft) return label;
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.baseWritingDirection = NSWritingDirectionRightToLeft;
    label.attributedText = [[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: font, NSForegroundColorAttributeName: color, NSParagraphStyleAttributeName: paragraph
    }];
    return label;
}

#pragma mark - Word View

@interface KyoSCKaraokeWordView : UIView
@property (nonatomic, readonly) KyoSCKaraokeWord *word;
@property (nonatomic, readonly) UILabel *lit;
@property (nonatomic) CGFloat offset;
@property (nonatomic) BOOL whole;
@property (nonatomic) double riseStart, riseEnd;
- (void)fillTo:(CGFloat)cursor;
- (void)floatAt:(double)ms;
- (void)settle;
@end

@implementation KyoSCKaraokeWordView {
    CAGradientLayer *_fill;
    CGFloat _filled, _lift;
    BOOL _rightToLeft;
}

- (instancetype)initWithWord:(KyoSCKaraokeWord *)word font:(UIFont *)font rightToLeft:(BOOL)rightToLeft {
    CGSize size = [word.text sizeWithAttributes:@{NSFontAttributeName: font}];
    self = [super initWithFrame:CGRectMake(0, 0, ceil(size.width), ceil(font.lineHeight))];
    if (!self) return nil;
    _word = word;
    _riseStart = word.start;
    _riseEnd = word.end;
    _rightToLeft = rightToLeft;
    [self addSubview:wordLabel(word.text, font, [UIColor colorWithWhite:1 alpha:kDimAlpha], self.bounds, rightToLeft)];
    _lit = wordLabel(word.text, font, UIColor.whiteColor, self.bounds, rightToLeft);
    _lit.hidden = YES;
    [self addSubview:_lit];

    CGFloat width = self.bounds.size.width + kFillEdge;
    _fill = [CAGradientLayer layer];
    _fill.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    _fill.locations = @[@0, @((width - kFillEdge) / width), @1];
    _fill.startPoint = CGPointMake(rightToLeft ? 1 : 0, 0.5);
    _fill.endPoint = CGPointMake(rightToLeft ? 0 : 1, 0.5);
    _lit.layer.mask = _fill;
    _filled = NAN;
    [self fillTo:-CGFLOAT_MAX];
    return self;
}

- (void)fillTo:(CGFloat)cursor {
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat local = MAX(-kFillEdge / 2, MIN(width + kFillEdge / 2, cursor - _offset));
    if (local == _filled) return;
    _filled = local;
    CGFloat left = _rightToLeft ? width - local - kFillEdge / 2 : local - kFillEdge / 2 - width;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fill.frame = CGRectMake(left, -height / 2, width + kFillEdge, height * 2);
    [CATransaction commit];
}

- (void)floatAt:(double)ms {
    double x = MAX(0, ms - _riseStart + kFloatLeadMs) / MAX(_riseEnd - _riseStart, kFloatMinMs) * 5;
    CGFloat lift = kLift * (1 - (1 + x) * exp(-x));
    if (lift == _lift) return;
    _lift = lift;
    self.transform = CGAffineTransformMakeTranslation(0, -lift);
}

- (void)settle {
    _lift = 0;
    self.transform = CGAffineTransformIdentity;
}

@end

#pragma mark - Style & Layout

@interface KyoSCKaraokeStyle : NSObject
@property (nonatomic, readonly) NSArray<NSNumber *> *order;
@property (nonatomic, readonly, nullable) UIFont *lyrics;
@property (nonatomic, readonly, nullable) UIFont *pronunciation;
@property (nonatomic, readonly, nullable) UIFont *translation;
@property (nonatomic, readonly) KyoSCKaraokeStyle *backing;
- (instancetype)initWithSize:(CGFloat)size order:(NSArray<NSNumber *> *)order pronunciation:(BOOL)pronunciation translation:(BOOL)translation;
@end

@implementation KyoSCKaraokeStyle

- (instancetype)initWithSize:(CGFloat)size order:(NSArray<NSNumber *> *)order pronunciation:(BOOL)pronunciation translation:(BOOL)translation {
    if (!(self = [super init])) return nil;
    CGFloat sizes[3] = {size, round(size * kSecondShare), round(size * kThirdShare)};
    NSMutableArray<NSNumber *> *shown = [NSMutableArray array];
    for (NSUInteger place = 0; place < order.count && place < 3; place++) {
        KyoSCLyricsText text = order[place].integerValue;
        if ((text == KyoSCLyricsTextPronunciation && !pronunciation) || (text == KyoSCLyricsTextTranslation && !translation)) continue;
        CGFloat points = shown.count ? sizes[place] : size;
        UIFont *font = [UIFont systemFontOfSize:points weight:text == KyoSCLyricsTextTranslation ? UIFontWeightSemibold : UIFontWeightBold];
        if (text == KyoSCLyricsTextLyrics) _lyrics = font;
        else if (text == KyoSCLyricsTextPronunciation) _pronunciation = font;
        else _translation = font;
        [shown addObject:@(text)];
    }
    if (!_lyrics) {
        _lyrics = [UIFont systemFontOfSize:size weight:UIFontWeightBold];
        [shown insertObject:@(KyoSCLyricsTextLyrics) atIndex:0];
    }
    _order = shown;
    return self;
}

- (KyoSCKaraokeStyle *)backing {
    KyoSCKaraokeStyle *backing = [KyoSCKaraokeStyle new];
    backing->_lyrics = [UIFont systemFontOfSize:round(_lyrics.pointSize * kBackingScale) weight:UIFontWeightBold];
    if (_pronunciation) backing->_pronunciation = [UIFont systemFontOfSize:round(_pronunciation.pointSize * kBackingScale) weight:UIFontWeightBold];
    NSMutableArray<NSNumber *> *order = [_order mutableCopy];
    [order removeObject:@(KyoSCLyricsTextTranslation)];
    backing->_order = order;
    return backing;
}

@end

@interface KyoSCKaraokeLayout : NSObject
@property (nonatomic) BOOL right;
@property (nonatomic) CGFloat height;
@property (nonatomic, copy, nullable) NSArray<NSValue *> *lyricFrames, *spokenFrames;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *lyricOffsets, *spokenOffsets;
@property (nonatomic) CGRect translation;
@property (nonatomic) CGFloat backingTop;
@end

@implementation KyoSCKaraokeLayout
@end

typedef struct {
    CGFloat x, width, offset;
    NSUInteger row;
} KyoSCPlace;

static NSUInteger flowWords(NSArray<KyoSCKaraokeWord *> *words, UIFont *font, CGFloat width, KyoSCPlace *places) {
    CGFloat space = ceil([@" " sizeWithAttributes:@{NSFontAttributeName: font}].width), x = 0, offset = 0;
    NSUInteger row = 0;
    for (NSUInteger i = 0; i < words.count; i++) {
        CGFloat wide = ceil([words[i].text sizeWithAttributes:@{NSFontAttributeName: font}].width);
        CGFloat lead = x > 0 && !words[i].joined ? space : 0;
        if (x > 0 && x + lead + wide > width) {
            x = lead = 0;
            row++;
        }
        x += lead;
        offset += lead;
        places[i] = (KyoSCPlace){x, wide, offset, row};
        x += wide;
        offset += wide;
    }
    return words.count ? row + 1 : 0;
}

static void settleFrames(CGRect *frames, NSUInteger *groups, NSUInteger count, NSUInteger groupCount, CGFloat width, BOOL rightToLeft, BOOL right) {
    if (rightToLeft) {
        for (NSUInteger i = 0; i < count; i++) frames[i].origin.x = width - CGRectGetMaxX(frames[i]);
    }
    for (NSUInteger g = 0; g < groupCount; g++) {
        CGRect extent = CGRectNull;
        for (NSUInteger i = 0; i < count; i++) {
            if (groups[i] == g) extent = CGRectUnion(extent, frames[i]);
        }
        if (CGRectIsNull(extent)) continue;
        CGFloat shift = right ? width - CGRectGetMaxX(extent) : -CGRectGetMinX(extent);
        if (right ? shift <= 0 : shift >= 0) continue;
        for (NSUInteger i = 0; i < count; i++) {
            if (groups[i] == g) frames[i].origin.x += shift;
        }
    }
}

static NSArray<NSValue *> *boxedFrames(CGRect *frames, NSUInteger count) {
    NSMutableArray<NSValue *> *boxed = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [boxed addObject:[NSValue valueWithCGRect:frames[i]]];
    return boxed;
}

static NSArray<NSNumber *> *offsetsOf(KyoSCPlace *places, NSUInteger count) {
    NSMutableArray<NSNumber *> *offsets = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) [offsets addObject:@(places[i].offset)];
    return offsets;
}

static CGFloat layRun(NSArray<KyoSCKaraokeWord *> *words, UIFont *font, CGFloat width, BOOL right, CGFloat top,
                      NSArray<NSValue *> **frames, NSArray<NSNumber *> **offsets) {
    NSUInteger count = words.count;
    KyoSCPlace *places = calloc(count + 1, sizeof(KyoSCPlace));
    CGRect *rects = calloc(count + 1, sizeof(CGRect));
    NSUInteger *groups = calloc(count + 1, sizeof(NSUInteger));
    NSUInteger rows = flowWords(words, font, width, places);
    CGFloat row = ceil(font.lineHeight) - kRowTighten, high = ceil(font.lineHeight);
    for (NSUInteger i = 0; i < count; i++) {
        rects[i] = CGRectMake(places[i].x, top + places[i].row * row, places[i].width, high);
        groups[i] = places[i].row;
    }
    NSMutableString *text = [NSMutableString string];
    for (KyoSCKaraokeWord *word in words) [text appendString:word.text];
    settleFrames(rects, groups, count, rows, width, readsRightToLeft(text), right);
    *frames = boxedFrames(rects, count);
    *offsets = offsetsOf(places, count);
    free(places);
    free(rects);
    free(groups);
    return top + (rows ? rows - 1 : 0) * row + high;
}

static CGFloat layPair(NSArray<KyoSCKaraokeWord *> *lead, UIFont *leadFont, NSArray<KyoSCKaraokeWord *> *under, UIFont *underFont,
                       CGFloat width, BOOL right, CGFloat top, NSArray<NSValue *> **leadFrames, NSArray<NSNumber *> **leadOffsets,
                       NSArray<NSValue *> **underFrames, NSArray<NSNumber *> **underOffsets) {
    NSUInteger leads = lead.count, unders = under.count, count = leads + unders;
    KyoSCPlace *places = calloc(count + 1, sizeof(KyoSCPlace));
    CGRect *rects = calloc(count + 1, sizeof(CGRect));
    NSUInteger *groups = calloc(count + 1, sizeof(NSUInteger));
    NSUInteger rows = flowWords(lead, leadFont, width, places);
    flowWords(under, underFont, width, places + leads);
    NSUInteger *matched = calloc(unders + 1, sizeof(NSUInteger));
    for (NSUInteger j = 0, i = 0; j < unders; j++) {
        while (i + 1 < leads && lead[i + 1].start <= under[j].start) i++;
        matched[j] = i;
    }
    CGFloat leadRow = ceil(leadFont.lineHeight) - kRowTighten, leadHigh = ceil(leadFont.lineHeight);
    CGFloat underRow = ceil(underFont.lineHeight) - kRowTighten, underHigh = ceil(underFont.lineHeight);
    CGFloat space = ceil([@" " sizeWithAttributes:@{NSFontAttributeName: underFont}].width);
    CGFloat y = top, bottom = top;
    NSUInteger j = 0;
    for (NSUInteger r = 0; r < rows; r++) {
        for (NSUInteger i = 0; i < leads; i++) {
            if (places[i].row != r) continue;
            rects[i] = CGRectMake(places[i].x, y, places[i].width, leadHigh);
            groups[i] = r;
        }
        bottom = y + leadHigh;
        NSUInteger from = j, until = j;
        while (until < unders && places[matched[until]].row == r) until++;
        CGFloat underTop = y + leadHigh - kPairTighten, reached = 0;
        BOOL fits = YES;
        for (NSUInteger k = from; k < until && fits; k++) {
            BOOL flush = k > from && under[k].joined;
            CGFloat x = flush ? reached : MAX(places[matched[k]].x, reached + (reached > 0 ? space : 0));
            rects[leads + k] = CGRectMake(x, underTop, places[leads + k].width, underHigh);
            reached = x + places[leads + k].width;
            fits = reached <= width;
        }
        NSUInteger subRow = 0;
        if (!fits) {
            reached = 0;
            for (NSUInteger k = from; k < until; k++) {
                CGFloat wide = places[leads + k].width, leadSp = reached > 0 && !under[k].joined ? space : 0;
                if (reached > 0 && reached + leadSp + wide > width) {
                    subRow++;
                    reached = leadSp = 0;
                }
                rects[leads + k] = CGRectMake(reached + leadSp, underTop + subRow * underRow, wide, underHigh);
                reached += leadSp + wide;
            }
        }
        for (NSUInteger k = from; k < until; k++) groups[leads + k] = r;
        j = until;
        BOOL any = until > from;
        if (any) bottom = underTop + subRow * underRow + underHigh;
        y = any ? bottom + kPairGap : y + leadRow;
    }
    NSMutableString *text = [NSMutableString string];
    for (KyoSCKaraokeWord *word in lead) [text appendString:word.text];
    settleFrames(rects, groups, count, rows, width, readsRightToLeft(text), right);
    *leadFrames = boxedFrames(rects, leads);
    *underFrames = boxedFrames(rects + leads, unders);
    *leadOffsets = offsetsOf(places, leads);
    *underOffsets = offsetsOf(places + leads, unders);
    free(places);
    free(rects);
    free(groups);
    free(matched);
    return bottom;
}

static KyoSCKaraokeLayout *layOutLine(KyoSCKaraokeLine *line, CGFloat width, KyoSCKaraokeStyle *style, NSInteger right) {
    KyoSCKaraokeLayout *layout = [KyoSCKaraokeLayout new];
    layout.right = right >= 0 ? right : alignsRight(line);
    layout.translation = CGRectNull;
    NSArray<KyoSCKaraokeWord *> *spoken = style.pronunciation ? line.pronunciation.words : nil;
    NSString *translation = style.translation ? line.translation : nil;
    NSMutableArray<NSNumber *> *parts = [NSMutableArray array];
    for (NSNumber *text in style.order) {
        if (text.integerValue == KyoSCLyricsTextPronunciation && !spoken.count) continue;
        if (text.integerValue == KyoSCLyricsTextTranslation && !translation.length) continue;
        [parts addObject:text];
    }
    NSArray<NSValue *> *frames;
    NSArray<NSNumber *> *offsets;
    CGFloat y = 0;
    for (NSUInteger p = 0; p < parts.count; p++) {
        KyoSCLyricsText text = parts[p].integerValue;
        if (p > 0) y += kPartGap;
        if (text == KyoSCLyricsTextTranslation) {
            CGRect bounds = [translation boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                                      options:NSStringDrawingUsesLineFragmentOrigin
                                                   attributes:@{NSFontAttributeName: style.translation}
                                                      context:nil];
            layout.translation = CGRectMake(0, y, width, ceil(bounds.size.height));
            y = CGRectGetMaxY(layout.translation);
            continue;
        }
        BOOL lyrics = text == KyoSCLyricsTextLyrics;
        BOOL paired = p + 1 < parts.count && parts[p + 1].integerValue != KyoSCLyricsTextTranslation;
        if (paired) {
            NSArray<NSValue *> *pairedFrames;
            NSArray<NSNumber *> *pairedOffsets;
            y = layPair(lyrics ? line.words : spoken, lyrics ? style.lyrics : style.pronunciation,
                        lyrics ? spoken : line.words, lyrics ? style.pronunciation : style.lyrics,
                        width, layout.right, y, &frames, &offsets, &pairedFrames, &pairedOffsets);
            layout.lyricFrames = lyrics ? frames : pairedFrames;
            layout.lyricOffsets = lyrics ? offsets : pairedOffsets;
            layout.spokenFrames = lyrics ? pairedFrames : frames;
            layout.spokenOffsets = lyrics ? pairedOffsets : offsets;
            p++;
            lyrics = YES;
        } else {
            y = layRun(lyrics ? line.words : spoken, lyrics ? style.lyrics : style.pronunciation, width, layout.right, y, &frames, &offsets);
            if (lyrics) {
                layout.lyricFrames = frames;
                layout.lyricOffsets = offsets;
            } else {
                layout.spokenFrames = frames;
                layout.spokenOffsets = offsets;
            }
        }
        if (lyrics && right < 0 && line.backing.words.count) {
            layout.backingTop = y + kBackingGap;
            y = layout.backingTop + layOutLine(line.backing, width, style.backing, layout.right).height;
        }
    }
    layout.height = y;
    return layout;
}

static NSArray<NSNumber *> *topsOf(NSArray<KyoSCKaraokeLine *> *lines, CGFloat width, KyoSCKaraokeStyle *style, CGFloat gap) {
    NSMutableArray<NSNumber *> *tops = [NSMutableArray arrayWithCapacity:lines.count];
    CGFloat top = 0;
    for (KyoSCKaraokeLine *line in lines) {
        [tops addObject:@(top)];
        top += layOutLine(line, width, style, -1).height + gap;
    }
    return tops;
}

#pragma mark - Fritsch-Carlson Monotone Cubic Sweep

typedef struct {
    double ms, x, slope;
} KyoSCSweepKnot;

@interface KyoSCKaraokeSweep : NSObject
@property (nonatomic, readonly) NSArray<KyoSCKaraokeWordView *> *words;
- (instancetype)initWithWords:(NSArray<KyoSCKaraokeWordView *> *)words wholeFrom:(double)start;
- (void)showTime:(double)ms;
@end

@implementation KyoSCKaraokeSweep {
    KyoSCSweepKnot *_knots;
    NSUInteger _knotCount;
    BOOL _whole;
}

- (instancetype)initWithWords:(NSArray<KyoSCKaraokeWordView *> *)words wholeFrom:(double)start {
    if (!(self = [super init])) return nil;
    _words = words;
    _whole = !isnan(start);
    if (_whole) {
        for (KyoSCKaraokeWordView *word in words) {
            word.whole = YES;
            word.riseStart = start;
            word.riseEnd = start + kWholeRiseMs;
        }
        return self;
    }
    [self buildSweep];
    return self;
}

- (void)dealloc {
    free(_knots);
}

static double secant(KyoSCSweepKnot *knots, NSUInteger i) {
    return (knots[i + 1].x - knots[i].x) / (knots[i + 1].ms - knots[i].ms);
}

- (void)buildSweep {
    _knots = calloc(_words.count + 1, sizeof(KyoSCSweepKnot));
    if (!_words.count) return;
    for (NSUInteger i = 0; i <= _words.count; i++) {
        KyoSCKaraokeWordView *word = _words[MIN(i, _words.count - 1)];
        double ms = i < _words.count ? word.word.start : word.word.end;
        double x = i == 0 ? -kFillEdge / 2 : i < _words.count ? word.offset : word.offset + word.bounds.size.width + kFillEdge / 2;
        if (_knotCount && ms <= _knots[_knotCount - 1].ms) {
            _knots[_knotCount - 1].x = x;
            continue;
        }
        _knots[_knotCount++] = (KyoSCSweepKnot){ms, x, 0};
    }
    for (NSUInteger k = 0; k < _knotCount; k++) {
        BOOL first = k == 0, last = k + 1 == _knotCount;
        if (first && last) break;
        if (first || last) {
            _knots[k].slope = secant(_knots, first ? 0 : k - 1);
            continue;
        }
        double before = secant(_knots, k - 1), after = secant(_knots, k);
        double h0 = _knots[k].ms - _knots[k - 1].ms, h1 = _knots[k + 1].ms - _knots[k].ms;
        _knots[k].slope = MIN(MIN(2 * before, 2 * after), (before * h1 + after * h0) / (h0 + h1));
    }
}

- (CGFloat)cursorAt:(double)ms {
    if (!_knotCount) return -CGFLOAT_MAX;
    if (ms <= _knots[0].ms) return _knots[0].x;
    if (_knotCount == 1 || ms >= _knots[_knotCount - 1].ms) return _knots[_knotCount - 1].x;
    NSUInteger k = 0;
    while (ms >= _knots[k + 1].ms) k++;
    KyoSCSweepKnot a = _knots[k], b = _knots[k + 1];
    double h = b.ms - a.ms, u = (ms - a.ms) / h, u2 = u * u, u3 = u2 * u;
    return (2 * u3 - 3 * u2 + 1) * a.x + (u3 - 2 * u2 + u) * h * a.slope
         + (3 * u2 - 2 * u3) * b.x + (u3 - u2) * h * b.slope;
}

- (void)showTime:(double)ms {
    CGFloat cursor = _whole ? CGFLOAT_MAX : [self cursorAt:ms];
    for (KyoSCKaraokeWordView *word in _words) {
        [word fillTo:cursor];
        [word floatAt:ms];
    }
}

@end

#pragma mark - Line View

@interface KyoSCKaraokeLineView : UIView
@property (nonatomic, readonly) KyoSCKaraokeLine *line;
@property (nonatomic, readonly) BOOL right;
@property (nonatomic) BOOL active;
@property (nonatomic) CGFloat blur;
- (instancetype)initWithLine:(KyoSCKaraokeLine *)line width:(CGFloat)width style:(KyoSCKaraokeStyle *)style
                       under:(nullable KyoSCKaraokeLineView *)under blurred:(BOOL)blurred sweepsEstimates:(BOOL)sweepsEstimates;
- (void)showTime:(double)ms;
- (void)showPlain;
@end

@implementation KyoSCKaraokeLineView {
    NSArray<KyoSCKaraokeSweep *> *_sweeps;
    NSArray<KyoSCKaraokeWordView *> *_words;
    UILabel *_translation;
    NSUInteger _generation;
    KyoSCKaraokeLineView *_backing;
}

- (KyoSCKaraokeSweep *)sweepOf:(NSArray<KyoSCKaraokeWord *> *)words font:(UIFont *)font
                        frames:(NSArray<NSValue *> *)frames offsets:(NSArray<NSNumber *> *)offsets wholeFrom:(double)start {
    if (!words.count || frames.count != words.count) return nil;
    BOOL rightToLeft = readsRightToLeft([[words valueForKey:@"text"] componentsJoinedByString:@""]);
    NSMutableArray<KyoSCKaraokeWordView *> *views = [NSMutableArray arrayWithCapacity:words.count];
    for (NSUInteger i = 0; i < words.count; i++) {
        KyoSCKaraokeWordView *view = [[KyoSCKaraokeWordView alloc] initWithWord:words[i] font:font rightToLeft:rightToLeft];
        CGRect frame = frames[i].CGRectValue;
        view.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
        view.offset = offsets[i].doubleValue;
        [self addSubview:view];
        [views addObject:view];
    }
    return [[KyoSCKaraokeSweep alloc] initWithWords:views wholeFrom:start];
}

static double wholeFrom(KyoSCKaraokeLine *run, BOOL sweepsEstimates) {
    if (run.timing == KyoSCKaraokeTimingWords || (run.timing == KyoSCKaraokeTimingLine && sweepsEstimates)) return NAN;
    return run.start;
}

- (instancetype)initWithLine:(KyoSCKaraokeLine *)line width:(CGFloat)width style:(KyoSCKaraokeStyle *)style
                       under:(KyoSCKaraokeLineView *)under blurred:(BOOL)blurred sweepsEstimates:(BOOL)sweepsEstimates {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _line = line;
    BOOL backing = under != nil;
    KyoSCKaraokeLayout *layout = layOutLine(line, width, style, backing ? under.right : -1);
    _right = layout.right;
    NSMutableArray<KyoSCKaraokeSweep *> *sweeps = [NSMutableArray array];
    KyoSCKaraokeSweep *sung = [self sweepOf:line.words font:style.lyrics frames:layout.lyricFrames offsets:layout.lyricOffsets
                                  wholeFrom:wholeFrom(line, sweepsEstimates)];
    KyoSCKaraokeSweep *spoken = line.pronunciation ? [self sweepOf:line.pronunciation.words font:style.pronunciation
                                                            frames:layout.spokenFrames offsets:layout.spokenOffsets
                                                         wholeFrom:wholeFrom(line.pronunciation, sweepsEstimates)] : nil;
    if (sung) [sweeps addObject:sung];
    if (spoken) [sweeps addObject:spoken];
    _sweeps = sweeps;
    _words = [sung.words ?: @[] arrayByAddingObjectsFromArray:spoken.words ?: @[]];

    if (!CGRectIsNull(layout.translation)) {
        _translation = [[UILabel alloc] initWithFrame:layout.translation];
        _translation.numberOfLines = 0;
        _translation.font = style.translation;
        _translation.textColor = UIColor.whiteColor;
        _translation.alpha = kDimAlpha;
        _translation.textAlignment = _right ? NSTextAlignmentRight : NSTextAlignmentLeft;
        _translation.text = line.translation;
        [self addSubview:_translation];
    }
    if (layout.backingTop > 0) {
        _backing = [[KyoSCKaraokeLineView alloc] initWithLine:line.backing width:width style:style.backing under:self
                                                      blurred:NO sweepsEstimates:sweepsEstimates];
        _backing.alpha = kBackingAlpha;
        _backing.frame = CGRectMake(0, layout.backingTop, width, _backing.bounds.size.height);
        [self addSubview:_backing];
    }
    self.frame = CGRectMake(0, 0, width, layout.height);

    if (backing) return self;
    self.layer.anchorPoint = CGPointMake(_right ? 1 : 0, 0.5);
    if (!blurred) return self;
    Class caFilterCls = NSClassFromString(@"CAFilter");
    if (caFilterCls && [caFilterCls respondsToSelector:@selector(filterWithType:)]) {
        id blur = [(id)caFilterCls filterWithType:@"gaussianBlur"];
        if (blur) self.layer.filters = @[blur];
    }
    return self;
}

- (void)setBlur:(CGFloat)blur {
    if (blur == _blur) return;
    id shown = [self.layer.presentationLayer valueForKeyPath:kBlurPath];
    CGFloat from = [shown isKindOfClass:NSNumber.class] ? [shown doubleValue] : _blur;
    _blur = blur;
    if (!self.layer.filters) return;
    [self.layer setValue:@(blur) forKeyPath:kBlurPath];
    CABasicAnimation *ease = [CABasicAnimation animationWithKeyPath:kBlurPath];
    ease.fromValue = @(from);
    ease.toValue = @(blur);
    ease.duration = 0.6;
    ease.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.layer addAnimation:ease forKey:@"blur"];
}

- (void)setActive:(BOOL)active {
    if (active == _active) return;
    _active = active;
    _backing.active = active;
    NSUInteger generation = ++_generation;
    if (_translation) {
        [UIView animateWithDuration:active ? 0.3 : 0.5 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{ self->_translation.alpha = active ? kTranslationLit : kDimAlpha; } completion:nil];
    }
    if (active) {
        NSMutableArray<KyoSCKaraokeWordView *> *whole = [NSMutableArray array];
        for (KyoSCKaraokeWordView *word in _words) {
            [word.layer removeAllAnimations];
            [word.lit.layer removeAllAnimations];
            word.lit.alpha = 1;
            word.lit.hidden = NO;
            [word fillTo:word.whole ? CGFLOAT_MAX : -CGFLOAT_MAX];
            [word settle];
            if (word.whole) [whole addObject:word];
        }
        if (!whole.count) return;
        for (KyoSCKaraokeWordView *word in whole) word.lit.alpha = 0;
        [UIView animateWithDuration:kWholeFade delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ for (KyoSCKaraokeWordView *word in whole) word.lit.alpha = 1; } completion:nil];
        return;
    }
    [UIView animateWithDuration:0.9 delay:0 usingSpringWithDamping:1 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        for (KyoSCKaraokeWordView *word in self->_words) [word settle];
    } completion:nil];
    [UIView animateWithDuration:0.5 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        for (KyoSCKaraokeWordView *word in self->_words) word.lit.alpha = 0;
    } completion:^(BOOL finished) {
        if (generation != self->_generation) return;
        for (KyoSCKaraokeWordView *word in self->_words) {
            [word fillTo:-CGFLOAT_MAX];
            word.lit.hidden = YES;
            word.lit.alpha = 1;
        }
    }];
}

- (void)showTime:(double)ms {
    for (KyoSCKaraokeSweep *sweep in _sweeps) [sweep showTime:ms];
    [_backing showTime:ms];
}

- (void)showPlain {
    for (KyoSCKaraokeWordView *word in _words) {
        word.lit.hidden = NO;
        word.lit.alpha = 1;
        [word fillTo:CGFLOAT_MAX];
    }
    _translation.alpha = kTranslationLit;
    [_backing showPlain];
}

@end

#pragma mark - 3-Dot Instrumental Break View

@interface KyoSCKaraokeBreakView : UIView
@property (nonatomic) BOOL right;
@property (nonatomic) BOOL rightToLeft;
- (instancetype)initWithFont:(UIFont *)font;
- (void)playFrom:(NSInteger)start to:(NSInteger)end;
- (void)showTime:(double)ms running:(BOOL)running at:(CFTimeInterval)shown;
@end

static void atFullRate(CAAnimation *animation) {
    animation.preferredFrameRateRange = CAFrameRateRangeMake(80, 120, 120);
}

static double easeOutExpo(double p) {
    return p <= 0 ? 0 : p >= 1 ? 1 : 1 - pow(2, -10 * p);
}

static double smoothstep(double p) {
    p = MAX(0, MIN(1, p));
    return p * p * (3 - 2 * p);
}

@implementation KyoSCKaraokeBreakView {
    CALayer *_clock, *_group;
    NSArray<CALayer *> *_dots;
    NSInteger _start;
    CGFloat _side, _gap;
}

- (instancetype)initWithFont:(UIFont *)font {
    self = [super initWithFrame:CGRectMake(0, 0, 0, ceil(font.lineHeight))];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    _side = round(font.pointSize * kDotShare);
    _gap = round(font.pointSize * kDotGapShare);
    _clock = [CALayer layer];
    _group = [CALayer layer];
    _group.bounds = CGRectMake(0, 0, 3 * _side + 2 * _gap, _side);
    NSMutableArray<CALayer *> *dots = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        CALayer *dot = [CALayer layer];
        dot.frame = CGRectMake(i * (_side + _gap), 0, _side, _side);
        dot.cornerRadius = _side / 2;
        dot.backgroundColor = UIColor.whiteColor.CGColor;
        dot.opacity = kDimAlpha;
        [_group addSublayer:dot];
        [dots addObject:dot];
    }
    _dots = dots;
    _group.opacity = 0;
    [_clock addSublayer:_group];
    [self.layer addSublayer:_clock];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGSize size = self.bounds.size, group = _group.bounds.size;
    _clock.frame = self.bounds;
    _group.position = CGPointMake(_right ? size.width - group.width / 2 : group.width / 2, size.height / 2);
    [CATransaction commit];
}

- (void)setRight:(BOOL)right {
    if (right == _right) return;
    _right = right;
    [self setNeedsLayout];
}

- (void)playFrom:(NSInteger)start to:(NSInteger)end {
    _start = start;
    [_group removeAllAnimations];
    for (CALayer *dot in _dots) [dot removeAllAnimations];
    double length = (end - start) / 1000.0;
    double exitAt = MAX(kBreakWait + kBreakIn, length - kBreakCollapse - kBreakOut), over = exitAt + kBreakOut;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    NSMutableArray<NSNumber *> *times = [NSMutableArray array], *scales = [NSMutableArray array], *alphas = [NSMutableArray array];
    void (^sample)(double) = ^(double t) {
        double cycle = 2 * kBreathHalf, phase = fmod(t + kBreathHalf - fmod(exitAt, cycle) + cycle, cycle);
        double low = (1 - cos(M_PI * phase / kBreathHalf)) / 2;
        double scale = (kBreathHigh + (kBreathLow - kBreathHigh) * low) * easeOutExpo((t - kBreakWait) / kBreakIn);
        double alpha = MAX(0, MIN(1, (t - kBreakWait) / kBreakFadeIn));
        if (t >= exitAt) {
            double p = (t - exitAt) / kBreakOut;
            BOOL swelling = p <= kBreakSwellShare;
            double eased = smoothstep(swelling ? p / kBreakSwellShare : (p - kBreakSwellShare) / (1 - kBreakSwellShare));
            scale = swelling ? kBreathLow + (kBreakSwell - kBreathLow) * eased : kBreakSwell * (1 - eased);
            alpha = swelling ? 1 : 1 - eased;
        }
        [times addObject:@(t / over)];
        [scales addObject:@(still ? 1 : MAX(scale, 0.001))];
        [alphas addObject:@(alpha)];
    };
    for (double t = 0; t < kBreakWait + kBreakIn; t += 0.025) sample(t);
    for (double t = kBreakWait + kBreakIn; t < exitAt; t += 0.2) sample(t);
    for (double t = exitAt; t < over; t += 0.02) sample(t);
    sample(over);

    CAKeyframeAnimation *scale = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    CAKeyframeAnimation *alpha = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
    scale.values = scales;
    alpha.values = alphas;
    for (CAKeyframeAnimation *run in @[scale, alpha]) {
        run.keyTimes = times;
        run.duration = over;
        run.beginTime = kBreakEpoch;
        run.fillMode = kCAFillModeBoth;
        run.removedOnCompletion = NO;
        atFullRate(run);
        [_group addAnimation:run forKey:run.keyPath];
    }
    for (NSUInteger i = 0; i < _dots.count; i++) {
        CABasicAnimation *fill = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fill.fromValue = @(kDimAlpha);
        fill.toValue = @1;
        fill.beginTime = kBreakEpoch + (_rightToLeft ? _dots.count - 1 - i : i) * exitAt / 3;
        fill.duration = exitAt / 3;
        fill.fillMode = kCAFillModeBoth;
        fill.removedOnCompletion = NO;
        atFullRate(fill);
        [_dots[i] addAnimation:fill forKey:@"fill"];
    }
}

- (void)showTime:(double)ms running:(BOOL)running at:(CFTimeInterval)shown {
    double local = kBreakEpoch + (ms - _start) / 1000.0;
    CFTimeInterval parent = [self.layer convertTime:shown fromLayer:nil];
    BOOL stopped = _clock.speed == 0;
    double now = stopped ? _clock.timeOffset : (parent - _clock.beginTime) * _clock.speed + _clock.timeOffset;
    if (stopped != running && fabs(now - local) < kBreakSlack) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (running) {
        _clock.speed = 1;
        _clock.timeOffset = 0;
        _clock.beginTime = parent - local;
    } else {
        _clock.speed = 0;
        _clock.beginTime = 0;
        _clock.timeOffset = local;
    }
    [CATransaction commit];
}

@end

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
        NSArray<NSNumber *> *tops = topsOf(lines, width, style, gap);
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
        NSArray<NSNumber *> *tops = topsOf(lines, width, style, gap);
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
        _dots.rightToLeft = readsRightToLeft(KyoSCKaraokeLineText(_lines[(NSUInteger)_openBreak]));
        for (NSUInteger i = 0; i < _breakCount; i++) {
            if (_breaks[i].line == _openBreak) [_dots playFrom:_breaks[i].start to:_breaks[i].end];
        }
        _dotsLine = _openBreak;
    }
    if (_dots.superview != _scroll) [_scroll addSubview:_dots];
    _dots.right = alignsRight(_lines[(NSUInteger)_openBreak]);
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
