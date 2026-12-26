// Syllable timing and karaoke progress computation (Apple Music-style timing).
#import "KyoSCLyrics.h"

NSNotificationName const KyoSCLyricsTextDidChangeNotification = @"kyosc.lyrics.textDidChange";
NSNotificationName const KyoSCLyricsDidUpdateNotification = @"kyosc.lyrics.didUpdate";

@implementation KyoSCKaraokeWord
@end

@implementation KyoSCKaraokeLine
@end

@implementation KyoSCLyricsResult
@end

@implementation KyoSCLyricsQuery
@end

@implementation KyoSCLyricsProvider
@end

static const NSInteger kLineBaseMs = 350, kMsPerLetter = 75;
static const double kMinGapShare = 0.6, kMaxStretch = 1.8;
static const NSUInteger kWordWeight = 2;
static const NSUInteger kSyllableLetters = 3;

#pragma mark - Model helpers

NSString *KyoSCKaraokeLineText(KyoSCKaraokeLine *line) {
    NSMutableString *text = [NSMutableString string];
    for (KyoSCKaraokeWord *word in line.words) {
        if (text.length && !word.joined) [text appendString:@" "];
        [text appendString:word.text ?: @""];
    }
    return text;
}

NSInteger KyoSCKaraokeSungEnd(KyoSCKaraokeLine *line) {
    return line.backing ? MAX(line.end, line.backing.end) : line.end;
}

NSInteger KyoSCKaraokeLeadLine(NSArray<KyoSCKaraokeLine *> *lines, NSInteger ms) {
    NSInteger last = -1;
    while (last + 1 < (NSInteger)lines.count && lines[(NSUInteger)last + 1].start <= ms) last++;
    for (NSInteger i = 0; i < last; i++) {
        if (KyoSCKaraokeSungEnd(lines[(NSUInteger)i]) > ms) return i;
    }
    return last;
}

static NSCharacterSet *unspacedScript(void) {
    static NSCharacterSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *building = [NSMutableCharacterSet new];
        [building addCharactersInRange:NSMakeRange(0x3000, 0x40)];    // CJK punctuation
        [building addCharactersInRange:NSMakeRange(0x3040, 0xC0)];    // hiragana and katakana
        [building addCharactersInRange:NSMakeRange(0x3400, 0x9C0)];   // ideographs, extension A
        [building addCharactersInRange:NSMakeRange(0x4E00, 0x5200)];  // ideographs
        [building addCharactersInRange:NSMakeRange(0xAC00, 0x2BA4)];  // hangul syllables
        [building addCharactersInRange:NSMakeRange(0xF900, 0x200)];   // compatibility ideographs
        [building addCharactersInRange:NSMakeRange(0xFF66, 0x38)];    // halfwidth katakana
        set = [building copy];
    });
    return set;
}

BOOL KyoSCKaraokeUnspacedScript(NSString *text) {
    return text.length && [text rangeOfCharacterFromSet:unspacedScript()].location != NSNotFound;
}

void KyoSCKaraokeAlignVoices(NSArray<KyoSCKaraokeLine *> *lines) {
    NSMutableArray<NSString *> *heard = [NSMutableArray array];
    for (KyoSCKaraokeLine *line in lines) {
        if (!line.voice.length || [heard containsObject:line.voice]) continue;
        [heard addObject:line.voice];
    }
    if (heard.count < 2) return;
    NSString *trailing = heard[1];
    for (KyoSCKaraokeLine *line in lines) {
        line.align = [line.voice isEqualToString:trailing] ? KyoSCKaraokeAlignTrailing : KyoSCKaraokeAlignLeading;
        line.backing.align = line.align;
    }
}

#pragma mark - Estimating words inside a line

static NSUInteger lettersIn(NSString *text) {
    __block NSUInteger count = 0;
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet, *unspaced = unspacedScript();
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationByComposedCharacterSequences
                          usingBlock:^(NSString *piece, NSRange a, NSRange b, BOOL *stop) {
        if ([unspaced characterIsMember:[piece characterAtIndex:0]]) count += kSyllableLetters;
        else if ([letters characterIsMember:[piece characterAtIndex:0]]) count++;
    }];
    return count;
}

static void appendPiece(NSMutableArray<KyoSCKaraokeWord *> *pieces, NSString *text) {
    if (!text.length) return;
    KyoSCKaraokeWord *word = [KyoSCKaraokeWord new];
    word.text = text;
    [pieces addObject:word];
}

static NSArray<KyoSCKaraokeWord *> *piecesOf(NSString *line) {
    NSMutableArray<KyoSCKaraokeWord *> *pieces = [NSMutableArray array];
    for (NSString *token in [line componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
        if (!token.length) continue;
        NSUInteger first = pieces.count;
        if (!KyoSCKaraokeUnspacedScript(token)) {
            appendPiece(pieces, token);
        } else {
            NSMutableString *run = [NSMutableString string];
            NSCharacterSet *unspaced = unspacedScript();
            [token enumerateSubstringsInRange:NSMakeRange(0, token.length)
                                      options:NSStringEnumerationByComposedCharacterSequences
                                   usingBlock:^(NSString *piece, NSRange a, NSRange b, BOOL *stop) {
                if (![unspaced characterIsMember:[piece characterAtIndex:0]]) {
                    [run appendString:piece];
                    return;
                }
                appendPiece(pieces, [run copy]);
                [run setString:@""];
                appendPiece(pieces, piece);
            }];
            appendPiece(pieces, [run copy]);
        }
        for (NSUInteger i = first + 1; i < pieces.count; i++) pieces[i].joined = YES;
    }
    return pieces;
}

static BOOL isBreak(NSString *text) {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length == 0 || [trimmed isEqualToString:@"♪"];
}

static KyoSCKaraokeLine *timedLine(NSString *text, NSInteger start, NSInteger gap) {
    NSArray<KyoSCKaraokeWord *> *words = piecesOf(text);
    NSUInteger weight = 0, letters = 0;
    for (KyoSCKaraokeWord *word in words) {
        NSUInteger count = lettersIn(word.text);
        letters += count;
        weight += count + kWordWeight;
    }
    NSInteger estimate = kLineBaseMs + (NSInteger)letters * kMsPerLetter;
    NSInteger sung = estimate;
    if (gap > 0) {
        sung = MAX((NSInteger)(gap * kMinGapShare), estimate);
        sung = MIN(sung, (NSInteger)(estimate * kMaxStretch));
        sung = MIN(sung, gap);
    }

    double at = start;
    for (KyoSCKaraokeWord *word in words) {
        word.start = (NSInteger)at;
        at += weight ? (double)sung * (lettersIn(word.text) + kWordWeight) / weight : 0;
        word.end = (NSInteger)at;
    }
    KyoSCKaraokeLine *line = [KyoSCKaraokeLine new];
    line.words = words;
    line.start = start;
    line.end = start + sung;
    line.timing = KyoSCKaraokeTimingLine;
    return line;
}

NSArray<KyoSCKaraokeLine *> *KyoSCKaraokeEstimatedLines(NSArray<NSNumber *> *starts, NSArray<NSString *> *texts) {
    NSMutableArray<KyoSCKaraokeLine *> *lines = [NSMutableArray array];
    for (NSUInteger i = 0; i < texts.count; i++) {
        if (isBreak(texts[i])) continue;
        NSInteger start = starts[i].integerValue;
        NSInteger gap = i + 1 < starts.count ? starts[i + 1].integerValue - start : 0;
        [lines addObject:timedLine(texts[i], start, MAX(gap, 0))];
    }
    return lines.count ? lines : nil;
}

NSArray<KyoSCKaraokeLine *> *KyoSCKaraokeStaticLines(NSArray<NSString *> *texts) {
    NSMutableArray<KyoSCKaraokeLine *> *lines = [NSMutableArray array];
    for (NSString *text in texts) {
        if (![text isKindOfClass:NSString.class] || isBreak(text)) continue;
        NSArray<KyoSCKaraokeWord *> *words = piecesOf(text);
        if (!words.count) continue;
        KyoSCKaraokeLine *line = [KyoSCKaraokeLine new];
        line.words = words;
        line.timing = KyoSCKaraokeTimingNone;
        [lines addObject:line];
    }
    return lines.count ? lines : nil;
}

KyoSCKaraokeTiming KyoSCKaraokeLinesTiming(NSArray<KyoSCKaraokeLine *> *lines) {
    KyoSCKaraokeTiming finest = KyoSCKaraokeTimingNone;
    for (KyoSCKaraokeLine *line in lines) finest = MIN(finest, line.timing);
    return finest;
}

#pragma mark - Lyrics text order & flags (LyricsText.m)

static NSString *keyOfText(KyoSCLyricsText text) {
    switch (text) {
        case KyoSCLyricsTextLyrics: return @"lyrics";
        case KyoSCLyricsTextPronunciation: return @"pronunciation";
        case KyoSCLyricsTextTranslation: return @"translation";
    }
    return nil;
}

NSString *KyoSCLyricsTextName(KyoSCLyricsText text) {
    switch (text) {
        case KyoSCLyricsTextLyrics: return @"Lyrics";
        case KyoSCLyricsTextPronunciation: return @"Pronunciation";
        case KyoSCLyricsTextTranslation: return @"Translation";
    }
    return nil;
}

NSArray<NSNumber *> *KyoSCLyricsTextOrder(void) {
    NSArray<NSNumber *> *fallback = @[@(KyoSCLyricsTextLyrics), @(KyoSCLyricsTextPronunciation), @(KyoSCLyricsTextTranslation)];
    id stored = [NSUserDefaults.standardUserDefaults arrayForKey:KyoSCKeyLyricsTextOrder];
    if (![stored isKindOfClass:NSArray.class] || [stored count] != fallback.count) return fallback;
    NSMutableArray<NSNumber *> *order = [NSMutableArray array];
    for (id key in stored) {
        for (NSNumber *text in fallback) {
            if ([key isEqual:keyOfText(text.integerValue)] && ![order containsObject:text]) [order addObject:text];
        }
    }
    return order.count == fallback.count ? order : fallback;
}

void KyoSCSetLyricsTextOrder(NSArray<NSNumber *> *order) {
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (NSNumber *text in order) [keys addObject:keyOfText(text.integerValue)];
    [NSUserDefaults.standardUserDefaults setObject:keys forKey:KyoSCKeyLyricsTextOrder];
    [NSNotificationCenter.defaultCenter postNotificationName:KyoSCLyricsTextDidChangeNotification object:nil];
}

BOOL KyoSCLyricsTextShown(KyoSCLyricsText text) {
    if (text == KyoSCLyricsTextLyrics) return YES;
    NSString *key = (text == KyoSCLyricsTextTranslation) ? KyoSCKeyLyricsTranslation : KyoSCKeyLyricsPronunciation;
    return [NSUserDefaults.standardUserDefaults boolForKey:key];
}

void KyoSCSetLyricsTextShown(KyoSCLyricsText text, BOOL shown) {
    NSString *key = (text == KyoSCLyricsTextTranslation) ? KyoSCKeyLyricsTranslation : KyoSCKeyLyricsPronunciation;
    [NSUserDefaults.standardUserDefaults setBool:shown forKey:key];
    [NSNotificationCenter.defaultCenter postNotificationName:KyoSCLyricsTextDidChangeNotification object:nil];
}

BOOL KyoSCLyricsCreditEnabled(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:KyoSCKeyLyricsCredit] == nil) return YES;
    return [defaults boolForKey:KyoSCKeyLyricsCredit];
}

void KyoSCSetLyricsCreditEnabled(BOOL enabled) {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:KyoSCKeyLyricsCredit];
    [NSNotificationCenter.defaultCenter postNotificationName:KyoSCLyricsTextDidChangeNotification object:nil];
}

BOOL KyoSCLyricsSimulateWordsEnabled(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:KyoSCKeyLyricsSimulateWords] == nil) return YES;
    return [defaults boolForKey:KyoSCKeyLyricsSimulateWords];
}

void KyoSCSetLyricsSimulateWordsEnabled(BOOL enabled) {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:KyoSCKeyLyricsSimulateWords];
    [NSNotificationCenter.defaultCenter postNotificationName:KyoSCLyricsTextDidChangeNotification object:nil];
}
