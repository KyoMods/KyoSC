#import "KyoSCLyrics.h"

#pragma mark - TTML Parser (SGTTML.m)

static NSInteger msOfClock(NSString *clock) {
    NSString *text = [clock stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) return -1;
    double scale = 1000.0;
    if ([text hasSuffix:@"ms"]) {
        scale = 1.0;
        text = [text substringToIndex:text.length - 2];
    } else if ([text hasSuffix:@"s"]) {
        text = [text substringToIndex:text.length - 1];
    }
    double total = 0.0;
    NSArray<NSString *> *parts = [text componentsSeparatedByString:@":"];
    if (parts.count > 3) return -1;
    NSCharacterSet *nonClock = [NSCharacterSet characterSetWithCharactersInString:@"0123456789."].invertedSet;
    for (NSString *part in parts) {
        if (!part.length || [part rangeOfCharacterFromSet:nonClock].location != NSNotFound) return -1;
        total = total * 60.0 + part.doubleValue;
    }
    return (NSInteger)llround(total * (parts.count > 1 ? 1000.0 : scale));
}

@interface KyoSCTTMLContainer : NSObject
@property (nonatomic, strong) NSMutableArray<KyoSCKaraokeWord *> *words;
@property (nonatomic) BOOL spaced;
@end

@implementation KyoSCTTMLContainer
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _words = [NSMutableArray array];
    _spaced = YES;
    return self;
}
@end

@interface KyoSCTTMLText : NSObject
@property (nonatomic, copy, nullable) NSArray<KyoSCKaraokeWord *> *words;
@property (nonatomic, copy, nullable) NSArray<KyoSCKaraokeWord *> *backingWords;
@property (nonatomic, copy, nullable) NSString *plain;
@end

@implementation KyoSCTTMLText
@end

typedef NS_ENUM(NSInteger, KyoSCTTMLPart) {
    KyoSCTTMLPartNone,
    KyoSCTTMLPartTranslation,
    KyoSCTTMLPartPronunciation,
};

@interface KyoSCTTMLReader : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<KyoSCKaraokeLine *> *lines;
@property (nonatomic, strong) NSMutableArray *keys;
@property (nonatomic, strong) NSMutableArray<NSString *> *translationLanguages;
@property (nonatomic, strong) NSMutableArray<NSString *> *pronunciationLanguages;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, KyoSCTTMLText *> *> *translations;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, KyoSCTTMLText *> *> *pronunciations;
@end

@implementation KyoSCTTMLReader {
    NSMutableArray<KyoSCTTMLContainer *> *_stack;
    KyoSCTTMLContainer *_backing;
    NSInteger _lineStart, _lineEnd;
    NSString *_voice;
    NSString *_key;
    KyoSCTTMLPart _part, _reading;
    NSString *_language;
    NSMutableString *_plain;
    NSMutableString *_backingPlain;
    NSMutableString *_word;
    NSInteger _wordStart, _wordEnd;
    NSUInteger _spanDepth, _bgDepth, _wordDepth;
    BOOL _byModel;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _lines = [NSMutableArray array];
    _keys = [NSMutableArray array];
    _stack = [NSMutableArray array];
    _translationLanguages = [NSMutableArray array];
    _pronunciationLanguages = [NSMutableArray array];
    _translations = [NSMutableDictionary dictionary];
    _pronunciations = [NSMutableDictionary dictionary];
    return self;
}

- (void)openLine {
    [_stack removeAllObjects];
    [_stack addObject:[KyoSCTTMLContainer new]];
    _backing = nil;
    _word = nil;
    _spanDepth = _bgDepth = _wordDepth = 0;
    _plain = [NSMutableString string];
    _backingPlain = [NSMutableString string];
}

- (KyoSCTTMLContainer *)top {
    return _stack.lastObject;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)element namespaceURI:(NSString *)uri
 qualifiedName:(NSString *)qualified attributes:(NSDictionary<NSString *, NSString *> *)attributes {
    if ([element isEqualToString:@"tt"]) {
        if ([attributes[@"lrc:byModel"] isEqualToString:@"true"]) {
            _byModel = YES;
        }
        return;
    }
    if ([element isEqualToString:@"p"]) {
        [self openLine];
        _reading = KyoSCTTMLPartNone;
        _lineStart = msOfClock(attributes[@"begin"]);
        _lineEnd = msOfClock(attributes[@"end"]);
        _voice = attributes[@"ttm:agent"] ?: attributes[@"agent"];
        _key = attributes[@"itunes:key"] ?: attributes[@"key"];
        return;
    }
    BOOL translation = [element isEqualToString:@"translation"];
    if (translation || [element isEqualToString:@"transliteration"]) {
        _part = translation ? KyoSCTTMLPartTranslation : KyoSCTTMLPartPronunciation;
        _language = attributes[@"xml:lang"] ?: attributes[@"lang"] ?: @"";
        return;
    }
    if ([element isEqualToString:@"text"] && _part != KyoSCTTMLPartNone && attributes[@"for"].length) {
        [self openLine];
        _reading = _part;
        _key = attributes[@"for"];
        return;
    }
    if (![element isEqualToString:@"span"] || !_stack.count) return;
    _spanDepth++;
    NSString *role = attributes[@"ttm:role"] ?: attributes[@"role"];
    if (!role) {
        for (NSString *k in attributes) {
            if ([k hasSuffix:@":role"]) { role = attributes[k]; break; }
        }
    }
    if ([role isEqualToString:@"x-bg"] && !_backing) {
        _backing = [KyoSCTTMLContainer new];
        [_stack addObject:_backing];
        _bgDepth = _spanDepth;
        return;
    }
    if (_word) return;
    NSInteger start = msOfClock(attributes[@"begin"]), end = msOfClock(attributes[@"end"]);
    if (start < 0) return;
    _word = [NSMutableString string];
    _wordStart = start;
    _wordEnd = MAX(end, start);
    _wordDepth = _spanDepth;
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)characters {
    if (!_stack.count) return;
    if (_bgDepth > 0) {
        [_backingPlain appendString:characters];
    } else {
        [_plain appendString:characters];
    }
    if (_word) {
        [_word appendString:characters];
        return;
    }
    if ([characters stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) return;
    if (characters.length) self.top.spaced = YES;
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)element namespaceURI:(NSString *)uri
 qualifiedName:(NSString *)qualified {
    if ([element isEqualToString:@"p"]) {
        [self finishLine];
        [_stack removeAllObjects];
        return;
    }
    if ([element isEqualToString:@"text"] && _reading != KyoSCTTMLPartNone) {
        [self finishText];
        [_stack removeAllObjects];
        _reading = KyoSCTTMLPartNone;
        return;
    }
    if ([element isEqualToString:@"translation"] || [element isEqualToString:@"transliteration"]) {
        _part = KyoSCTTMLPartNone;
        return;
    }
    if (![element isEqualToString:@"span"] || !_stack.count) return;
    if (_word && _spanDepth == _wordDepth) {
        NSString *text = [_word stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        KyoSCTTMLContainer *into = self.top;
        if (text.length) {
            KyoSCKaraokeWord *word = [KyoSCKaraokeWord new];
            word.text = text;
            word.start = _wordStart;
            word.end = _wordEnd;
            word.joined = into.words.count > 0 && !into.spaced;
            [into.words addObject:word];
            into.spaced = NO;
        }
        _word = nil;
        _wordDepth = 0;
    }
    if (_bgDepth && _spanDepth == _bgDepth) {
        [_stack removeLastObject];
        _bgDepth = 0;
    }
    if (_spanDepth) _spanDepth--;
}

- (KyoSCKaraokeLine *)lineFrom:(NSArray<KyoSCKaraokeWord *> *)words {
    if (!words.count) return nil;
    KyoSCKaraokeLine *line = [KyoSCKaraokeLine new];
    line.words = words;
    line.start = words.firstObject.start;
    line.end = MAX(words.lastObject.end, line.start);
    return line;
}

- (void)splitInferredBackingOnLine:(KyoSCKaraokeLine *)line {
    if (!line || line.backing || line.words.count < 3) return;
    NSArray<KyoSCKaraokeWord *> *words = line.words;
    NSUInteger splitIdx = NSNotFound;

    // 1. Trailing parenthesized backing vocal: "Main line (backing vocal)"
    if ([words.lastObject.text hasSuffix:@")"]) {
        for (NSUInteger i = words.count - 1; i >= 1; i--) {
            if ([words[i].text hasPrefix:@"("]) {
                splitIdx = i;
                break;
            }
        }
    }

    // 2. lrc.red / BiniLyrics byModel TTML strips ttm:role="x-bg" and merges backing
    //    vocals directly into <p> starting with a mid-line TitleCase word after an unpunctuated word.
    if (splitIdx == NSNotFound && _byModel) {
        NSCharacterSet *upper = NSCharacterSet.uppercaseLetterCharacterSet;
        NSCharacterSet *lower = NSCharacterSet.lowercaseLetterCharacterSet;
        NSCharacterSet *alnum = NSCharacterSet.alphanumericCharacterSet;
        for (NSUInteger i = 2; i < words.count; i++) {
            NSString *prev = words[i - 1].text;
            NSString *curr = words[i].text;
            if (prev.length == 0 || curr.length < 2) continue;
            unichar prevLast = [prev characterAtIndex:prev.length - 1];
            if (![alnum characterIsMember:prevLast]) continue;
            unichar c0 = [curr characterAtIndex:0];
            unichar c1 = [curr characterAtIndex:1];
            if ([upper characterIsMember:c0] && [lower characterIsMember:c1]) {
                splitIdx = i;
                break;
            }
        }
    }

    if (splitIdx == NSNotFound || splitIdx == 0 || splitIdx >= words.count) return;
    NSArray<KyoSCKaraokeWord *> *mainWords = [words subarrayWithRange:NSMakeRange(0, splitIdx)];
    NSArray<KyoSCKaraokeWord *> *bgWords = [words subarrayWithRange:NSMakeRange(splitIdx, words.count - splitIdx)];
    if (!mainWords.count || !bgWords.count) return;
    line.words = mainWords;
    line.end = MAX(mainWords.lastObject.end, line.start);
    KyoSCKaraokeLine *bg = [self lineFrom:bgWords];
    bg.timing = line.timing;
    bg.align = line.align;
    line.backing = bg;
}

- (void)finishLine {
    KyoSCTTMLContainer *main = _stack.firstObject;
    KyoSCKaraokeLine *line = [self lineFrom:main.words];
    if (!line) {
        NSString *text = [_plain stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!text.length || _lineStart < 0) return;
        NSInteger end = MAX(_lineEnd, _lineStart);
        line = [KyoSCKaraokeEstimatedLines(@[@(_lineStart), @(end)], @[text, @""]) firstObject];
        if (!line) return;
        NSString *bgText = [_backingPlain stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (bgText.length) {
            line.backing = [KyoSCKaraokeEstimatedLines(@[@(_lineStart), @(end)], @[bgText, @""]) firstObject];
        }
    } else {
        line.backing = [self lineFrom:_backing.words];
    }
    if (_lineStart >= 0) line.start = _lineStart;
    if (_lineEnd > line.start && !line.backing) line.end = _lineEnd;
    line.voice = _voice;
    [self splitInferredBackingOnLine:line];
    [_lines addObject:line];
    [_keys addObject:_key ?: (id)NSNull.null];
}

- (void)finishText {
    BOOL translation = _reading == KyoSCTTMLPartTranslation;
    NSMutableArray<NSString *> *languages = translation ? _translationLanguages : _pronunciationLanguages;
    NSMutableDictionary<NSString *, NSMutableDictionary<NSString *, KyoSCTTMLText *> *> *byLanguage = translation ? _translations : _pronunciations;
    if (!byLanguage[_language]) {
        byLanguage[_language] = [NSMutableDictionary dictionary];
        [languages addObject:_language];
    }
    KyoSCTTMLText *text = [KyoSCTTMLText new];
    text.words = _stack.firstObject.words;
    text.backingWords = _backing.words;
    NSArray<NSString *> *pieces = [_plain componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    text.plain = [[pieces filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@" "];
    byLanguage[_language][_key] = text;
}

@end

static NSString *bareText(NSString *text) {
    NSMutableString *bare = [NSMutableString string];
    NSCharacterSet *kept = NSCharacterSet.alphanumericCharacterSet;
    NSString *lower = text.lowercaseString;
    for (NSUInteger i = 0; i < lower.length; i++) {
        unichar c = [lower characterAtIndex:i];
        if ([kept characterIsMember:c]) [bare appendFormat:@"%C", c];
    }
    return bare;
}

static NSString *pickTranslationLanguage(NSArray<NSString *> *languages) {
    NSString *wanted = KyoSCLyricsTranslationLanguage();
    if (!wanted.length) return languages.firstObject;
    NSString *base = [wanted componentsSeparatedByString:@"-"].firstObject.lowercaseString;
    for (NSString *language in languages) {
        if ([language caseInsensitiveCompare:wanted] == NSOrderedSame) return language;
    }
    for (NSString *language in languages) {
        if ([[language componentsSeparatedByString:@"-"].firstObject.lowercaseString isEqualToString:base]) return language;
    }
    return nil;
}

static NSString *pickPronunciationLanguage(NSArray<NSString *> *languages) {
    for (NSString *language in languages) {
        if ([language.lowercaseString hasSuffix:@"-latn"]) return language;
    }
    return languages.firstObject;
}

static KyoSCKaraokeLine *spokenLine(NSArray<KyoSCKaraokeWord *> *words, NSString *plain, KyoSCKaraokeLine *of) {
    KyoSCKaraokeLine *line = nil;
    if (words.count) {
        line = [KyoSCKaraokeLine new];
        line.words = words;
    } else if (plain.length) {
        line = [KyoSCKaraokeEstimatedLines(@[@(of.start), @(MAX(of.end, of.start))], @[plain, @""]) firstObject];
    }
    if (!line || [bareText(KyoSCKaraokeLineText(line)) isEqualToString:bareText(KyoSCKaraokeLineText(of))]) return nil;
    line.start = of.start;
    line.end = MAX(of.end, line.words.lastObject.end);
    line.align = of.align;
    return line;
}

static void applyTTMLHead(KyoSCTTMLReader *reader) {
    NSString *translated = pickTranslationLanguage(reader.translationLanguages);
    NSString *spelt = pickPronunciationLanguage(reader.pronunciationLanguages);
    NSDictionary<NSString *, KyoSCTTMLText *> *translations = translated ? reader.translations[translated] : nil;
    NSDictionary<NSString *, KyoSCTTMLText *> *pronunciations = spelt ? reader.pronunciations[spelt] : nil;
    if (!translations.count && !pronunciations.count) return;
    [reader.lines enumerateObjectsUsingBlock:^(KyoSCKaraokeLine *line, NSUInteger i, BOOL *stop) {
        id key = reader.keys[i];
        if (key == NSNull.null) return;
        NSString *translation = translations[key].plain;
        NSString *said = KyoSCKaraokeLineText(line);
        if (line.backing) said = [said stringByAppendingFormat:@" %@", KyoSCKaraokeLineText(line.backing)];
        if (translation.length && ![bareText(translation) isEqualToString:bareText(said)]) {
            line.translation = translation;
        }
        KyoSCTTMLText *pron = pronunciations[key];
        if (!pron) return;
        line.pronunciation = spokenLine(pron.words, pron.plain, line);
        if (line.backing && pron.backingWords.count) {
            line.backing.pronunciation = spokenLine(pron.backingWords, nil, line.backing);
        }
    }];
}

NSArray<KyoSCKaraokeLine *> *KyoSCTTMLParseLines(NSString *xml) {
    if (![xml isKindOfClass:NSString.class] || !xml.length) return nil;
    NSData *data = [xml dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return nil;
    KyoSCTTMLReader *reader = [KyoSCTTMLReader new];
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
    parser.delegate = reader;
    parser.shouldProcessNamespaces = NO;
    [parser parse];
    if (!reader.lines.count) return nil;
    KyoSCKaraokeAlignVoices(reader.lines);
    applyTTMLHead(reader);
    return reader.lines;
}

