// Lyrics provider aggregation: TTML, BiniLyrics, Musixmatch (adapted for
// SoundCloud q_track / q_artist matching), Unison, NetEase and LrcLib.
#import "KyoSCLyrics.h"
#import "KyoSCGlass.h"
#import <os/log.h>
#import <stdatomic.h>

static const NSTimeInterval kRequestTimeout = 6.0;
static const NSUInteger kKeptTracks = 40;
static _Atomic NSUInteger gFailures;

#pragma mark - Shared HTTP helpers

BOOL KyoSCLyricsReplyFailed(NSURLResponse *response, NSError *error) {
    NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
    return error != nil || status == 429 || status >= 500;
}

void KyoSCLyricsNoteReply(NSURLResponse *response, NSError *error) {
    if (KyoSCLyricsReplyFailed(response, error)) {
        atomic_fetch_add(&gFailures, 1);
    }
}

NSURL *KyoSCLyricsURL(NSString *base, NSDictionary<NSString *, NSString *> *query) {
    NSURLComponents *url = [NSURLComponents componentsWithString:base];
    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray array];
    [query enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
        [items addObject:[NSURLQueryItem queryItemWithName:name value:value]];
    }];
    url.queryItems = items;
    return url.URL;
}

static NSMutableURLRequest *makeRequest(NSURL *url, NSDictionary<NSString *, NSString *> *headers, NSTimeInterval timeout) {
    if (!url) return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:timeout];
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
        [req setValue:value forHTTPHeaderField:name];
    }];
    return req;
}

static void sendRequest(NSURLRequest *request, void (^done)(NSData * _Nullable body)) {
    if (!request) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil); });
        return;
    }
    NSURL *url = request.URL;
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        KyoSCLyricsNoteReply(response, error);
        if (error || status >= 400) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics HTTP: %{public}@ status=%{public}ld err=%{public}@",
                   url.host ?: @"?", (long)status, error.localizedDescription ?: @"");
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            done(status >= 400 ? nil : data);
        });
    }] resume];
}

void KyoSCLyricsGetJSON(NSURL *url, NSDictionary<NSString *, NSString *> *headers, void (^done)(id _Nullable root)) {
    sendRequest(makeRequest(url, headers, kRequestTimeout), ^(NSData *body) {
        id parsed = body.length ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : nil;
        done(parsed);
    });
}

void KyoSCLyricsGetText(NSURL *url, void (^done)(NSString * _Nullable text)) {
    sendRequest(makeRequest(url, nil, kRequestTimeout), ^(NSData *body) {
        done(body.length ? [[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding] : nil);
    });
}

#pragma mark - Translation languages

NSArray<NSString *> *KyoSCLyricsTranslationLanguages(void) {
    return @[@"", @"ar", @"zh-Hans", @"zh-Hant", @"cs", @"da", @"nl", @"en", @"fi", @"fr", @"de", @"el", @"he",
             @"hi", @"hu", @"id", @"it", @"ja", @"ko", @"nb", @"pl", @"pt", @"ro", @"ru", @"sk", @"es", @"sv",
             @"th", @"tr", @"uk", @"vi"];
}

NSArray<NSString *> *KyoSCLyricsTranslationLanguageNames(void) {
    NSLocale *english = [NSLocale localeWithLocaleIdentifier:@"en"];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *tag in KyoSCLyricsTranslationLanguages()) {
        [names addObject:tag.length ? [english localizedStringForLocaleIdentifier:tag] ?: tag : @"Any"];
    }
    return names;
}

NSString *KyoSCLyricsTranslationLanguage(void) {
    NSArray<NSString *> *tags = KyoSCLyricsTranslationLanguages();
    NSInteger index = [NSUserDefaults.standardUserDefaults integerForKey:KyoSCKeyLyricsTranslationLanguage];
    return index > 0 && index < (NSInteger)tags.count ? tags[(NSUInteger)index] : nil;
}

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

#pragma mark - 1. BiniLyrics

static NSString *const kBiniAPI = @"https://lyrics-api.binimum.org/";
static const NSInteger kBiniLengthSlack = 4;

static NSDictionary *biniBestOf(id results, NSInteger seconds) {
    NSDictionary *best = nil;
    BOOL bestWordTimed = NO;
    NSInteger bestOff = NSIntegerMax;
    for (NSDictionary *found in [results isKindOfClass:NSArray.class] ? results : @[]) {
        if (![found isKindOfClass:NSDictionary.class] || ![found[@"lyricsUrl"] isKindOfClass:NSString.class]) continue;
        NSInteger length = [found[@"duration"] integerValue];
        NSInteger off = seconds > 0 && length > 0 ? labs(length - seconds) : 0;
        if (off > kBiniLengthSlack) continue;
        BOOL wordTimed = [found[@"timing_type"] isEqual:@"word"];
        if (best && !(wordTimed && !bestWordTimed) && (bestWordTimed != wordTimed || off >= bestOff)) continue;
        best = found;
        bestWordTimed = wordTimed;
        bestOff = off;
    }
    return best;
}

KyoSCLyricsAsk KyoSCBiniLyricsAsk = ^(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    if (!query.title.length || !query.artist.length) {
        done(nil);
        return;
    }
    NSMutableDictionary<NSString *, NSString *> *search = [NSMutableDictionary dictionaryWithDictionary:@{
        @"track": query.title,
        @"artist": query.artist,
    }];
    if (query.seconds > 0) search[@"duration"] = @(query.seconds).stringValue;
    if (query.album.length) search[@"album"] = query.album;
    KyoSCLyricsGetJSON(KyoSCLyricsURL(kBiniAPI, search), nil, ^(id root) {
        NSDictionary *found = biniBestOf([root isKindOfClass:NSDictionary.class] ? root[@"results"] : nil, query.seconds);
        if (!found) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics binilyrics: miss for '%{public}@' by '%{public}@'", query.title, query.artist);
            done(nil);
            return;
        }
        KyoSCLyricsGetText([NSURL URLWithString:found[@"lyricsUrl"]], ^(NSString *ttml) {
            NSArray<KyoSCKaraokeLine *> *lines = KyoSCTTMLParseLines(ttml);
            if (!lines) {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics binilyrics: unparseable TTML");
                done(nil);
                return;
            }
            KyoSCLyricsResult *result = [KyoSCLyricsResult new];
            result.synced = YES;
            result.wordTimed = [found[@"timing_type"] isEqual:@"word"];
            result.karaokeLines = lines;
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics binilyrics: HIT '%{public}@' %lu %{public}@ lines",
                   query.title, (unsigned long)lines.count, result.wordTimed ? @"word" : @"line");
            done(result);
        });
    });
};

#pragma mark - 2. Musixmatch (adapted for SoundCloud q_track / q_artist)

static NSString *const kMXMAPI = @"https://apic-appmobile.musixmatch.com/ws/1.1/";
static NSString *const kMXMAppID = @"mac-ios-v2.0";
static NSString *const kMXMTokenKey = @"kyosc.musixmatch.token";
static const NSTimeInterval kMXMTimeout = 5.0;
static const NSTimeInterval kMXMTokenPause = 600.0;
static const NSInteger kMXMLengthSlack = 8;

static NSMutableArray<void (^)(NSString * _Nullable)> *gMXMTokenWaiting;
static NSDate *gMXMTokenRefused;

static id mxmDig(id value, NSString *path) {
    for (NSString *key in [path componentsSeparatedByString:@"/"]) {
        if (![value isKindOfClass:NSDictionary.class]) return nil;
        value = value[key];
    }
    return value;
}

static BOOL mxmTruthy(id value) {
    return [value respondsToSelector:@selector(boolValue)] && [value boolValue];
}

static NSInteger mxmMs(id seconds) {
    return [seconds respondsToSelector:@selector(doubleValue)] ? (NSInteger)llround([seconds doubleValue] * 1000.0) : 0;
}

static id mxmJSON(id text) {
    if ([text isKindOfClass:NSString.class]) text = [text dataUsingEncoding:NSUTF8StringEncoding];
    return [text isKindOfClass:NSData.class] ? [NSJSONSerialization JSONObjectWithData:text options:0 error:nil] : nil;
}

static NSURLRequest *mxmRequest(NSString *method, NSDictionary<NSString *, NSString *> *query) {
    NSURLComponents *url = [NSURLComponents componentsWithString:[kMXMAPI stringByAppendingString:method]];
    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray arrayWithObjects:
        [NSURLQueryItem queryItemWithName:@"format" value:@"json"],
        [NSURLQueryItem queryItemWithName:@"app_id" value:kMXMAppID], nil];
    [query enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
        [items addObject:[NSURLQueryItem queryItemWithName:name value:value]];
    }];
    url.queryItems = items;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url.URL
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:kMXMTimeout];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"10.1.1" forHTTPHeaderField:@"x-mxm-app-version"];
    [req setValue:@"Musixmatch/2025120901 CFNetwork/3860.300.31 Darwin/25.2.0" forHTTPHeaderField:@"X-User-Agent"];
    return req;
}

static void mxmCall(NSString *method, NSDictionary<NSString *, NSString *> *query, void (^done)(NSDictionary * _Nullable message)) {
    [[NSURLSession.sharedSession dataTaskWithRequest:mxmRequest(method, query) completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        KyoSCLyricsNoteReply(response, error);
        id message = mxmDig(mxmJSON(data), @"message");
        if (error || !message) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics musixmatch: %{public}@ status=%{public}ld err=%{public}@",
                   method, (long)[(NSHTTPURLResponse *)response statusCode], error.localizedDescription ?: @"");
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            done([message isKindOfClass:NSDictionary.class] ? message : nil);
        });
    }] resume];
}

static void mxmWithToken(void (^use)(NSString * _Nullable token)) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gMXMTokenWaiting = [NSMutableArray array]; });
    NSString *token = [NSUserDefaults.standardUserDefaults stringForKey:kMXMTokenKey];
    if (token.length) {
        use(token);
        return;
    }
    if (gMXMTokenRefused && -gMXMTokenRefused.timeIntervalSinceNow < kMXMTokenPause) {
        use(nil);
        return;
    }
    [gMXMTokenWaiting addObject:[use copy]];
    if (gMXMTokenWaiting.count > 1) return;
    mxmCall(@"token.get", @{}, ^(NSDictionary *message) {
        id fresh = mxmDig(message, @"body/user_token");
        BOOL usable = [fresh isKindOfClass:NSString.class] && [fresh length] && ![fresh isEqualToString:@"UpgradeRequired"];
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics musixmatch: token %{public}@ (status=%{public}@ hint=%{public}@)",
               usable ? @"OK" : @"REFUSED", mxmDig(message, @"header/status_code"), mxmDig(message, @"header/hint"));
        if (usable) [NSUserDefaults.standardUserDefaults setObject:fresh forKey:kMXMTokenKey];
        else gMXMTokenRefused = NSDate.date;
        NSArray<void (^)(NSString *)> *waiting = [gMXMTokenWaiting copy];
        [gMXMTokenWaiting removeAllObjects];
        for (void (^waiter)(NSString *) in waiting) waiter(usable ? fresh : nil);
    });
}

static KyoSCKaraokeLine *mxmRichsyncLine(NSDictionary *entry, NSInteger start, NSInteger end) {
    NSMutableArray<KyoSCKaraokeWord *> *words = [NSMutableArray array];
    BOOL open = NO;
    BOOL spaced = YES;
    id parts = entry[@"l"];
    for (NSDictionary *part in [parts isKindOfClass:NSArray.class] ? parts : @[]) {
        id text = mxmDig(part, @"c");
        if (![text isKindOfClass:NSString.class]) continue;
        NSInteger at = start + mxmMs(part[@"o"]);
        NSString *trimmed = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        KyoSCKaraokeWord *last = words.lastObject;
        if (!trimmed.length) {
            last.end = MAX(at, last.start);
            open = NO;
            spaced = YES;
            continue;
        }
        if (open && !KyoSCKaraokeUnspacedScript(trimmed)) {
            last.text = [last.text stringByAppendingString:trimmed];
            continue;
        }
        last.end = MAX(at, last.start);
        KyoSCKaraokeWord *word = [KyoSCKaraokeWord new];
        word.text = trimmed;
        word.start = at;
        word.end = MAX(end, at);
        word.joined = !spaced;
        [words addObject:word];
        open = !KyoSCKaraokeUnspacedScript(trimmed);
        spaced = NO;
    }
    if (!words.count) return nil;
    KyoSCKaraokeLine *line = [KyoSCKaraokeLine new];
    line.words = words;
    line.start = start;
    line.end = MAX(end, words.lastObject.end);
    return line;
}

static KyoSCLyricsResult *mxmFromRichsync(id body) {
    if (![body isKindOfClass:NSArray.class]) return nil;
    NSMutableArray<KyoSCKaraokeLine *> *karaoke = [NSMutableArray array];
    for (NSDictionary *entry in body) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        KyoSCKaraokeLine *line = mxmRichsyncLine(entry, mxmMs(entry[@"ts"]), mxmMs(entry[@"te"]));
        if (line) [karaoke addObject:line];
    }
    if (!karaoke.count) return nil;
    KyoSCLyricsResult *res = [KyoSCLyricsResult new];
    res.synced = res.wordTimed = YES;
    res.karaokeLines = karaoke;
    return res;
}

static KyoSCLyricsResult *mxmFromSubtitles(id body) {
    if (![body isKindOfClass:NSArray.class] || ![body count]) return nil;
    NSMutableArray<NSNumber *> *starts = [NSMutableArray array];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSArray *lines = body;
    for (NSUInteger i = 0; i < lines.count; i++) {
        id text = mxmDig(lines[i], @"text");
        BOOL last = i + 1 == lines.count;
        if (![text isKindOfClass:NSString.class]) text = @"";
        [starts addObject:@(mxmMs(mxmDig(lines[i], @"time/total")))];
        [texts addObject:last ? @"" : ([text length] ? text : @"♪")];
    }
    KyoSCLyricsResult *res = [KyoSCLyricsResult new];
    res.synced = YES;
    res.karaokeLines = KyoSCKaraokeEstimatedLines(starts, texts);
    return res.karaokeLines ? res : nil;
}

static KyoSCLyricsResult *mxmFromPlain(id body) {
    if (![body isKindOfClass:NSString.class] || ![body length]) return nil;
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (NSString *line in [body componentsSeparatedByString:@"\n"]) {
        [texts addObject:line.length ? line : @"♪"];
    }
    KyoSCLyricsResult *res = [KyoSCLyricsResult new];
    res.karaokeLines = KyoSCKaraokeStaticLines(texts);
    return res.karaokeLines ? res : nil;
}

static KyoSCLyricsResult *mxmFromCalls(NSDictionary *calls) {
    if (mxmTruthy(mxmDig(calls, @"matcher.track.get/message/body/track/instrumental"))) return nil;
    id richsync = mxmDig(calls, @"track.richsync.get/message/body/richsync");
    KyoSCLyricsResult *res = nil;
    if (richsync && !mxmTruthy(mxmDig(richsync, @"restricted"))) {
        res = mxmFromRichsync(mxmJSON(mxmDig(richsync, @"richsync_body")));
    }
    if (res) return res;
    id list = mxmDig(calls, @"track.subtitles.get/message/body/subtitle_list");
    id subtitle = [list isKindOfClass:NSArray.class] && [list count] ? mxmDig([list firstObject], @"subtitle") : nil;
    if (subtitle && !mxmTruthy(mxmDig(subtitle, @"restricted"))) {
        res = mxmFromSubtitles(mxmJSON(mxmDig(subtitle, @"subtitle_body")));
    }
    if (res) return res;
    id plain = mxmDig(calls, @"track.lyrics.get/message/body/lyrics");
    if (plain && !mxmTruthy(mxmDig(plain, @"restricted"))) {
        res = mxmFromPlain(mxmDig(plain, @"lyrics_body"));
    }
    return res;
}

static void mxmQuery(KyoSCLyricsQuery *query, BOOL useDuration, BOOL renewToken, void (^done)(KyoSCLyricsResult * _Nullable)) {
    mxmWithToken(^(NSString *token) {
        if (!token) {
            done(nil);
            return;
        }
        NSMutableDictionary<NSString *, NSString *> *params = [NSMutableDictionary dictionaryWithDictionary:@{
            @"usertoken": token,
            @"q_track": query.title ?: @"",
            @"q_artist": query.artist ?: @"",
            @"namespace": @"lyrics_richsynched",
            @"subtitle_format": @"mxm",
            @"optional_calls": @"track.richsync",
            @"richsync_compact_type": @"words",
        }];
        if (useDuration && query.seconds > 0) params[@"q_duration"] = @(query.seconds).stringValue;
        if (query.album.length) params[@"q_album"] = query.album;
        mxmCall(@"macro.subtitles.get", params, ^(NSDictionary *message) {
            NSInteger status = [mxmDig(message, @"header/status_code") integerValue];
            if (status == 401 && renewToken) {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics musixmatch: token expired, renewing");
                [NSUserDefaults.standardUserDefaults removeObjectForKey:kMXMTokenKey];
                mxmQuery(query, useDuration, NO, done);
                return;
            }
            id calls = mxmDig(message, @"body/macro_calls");
            if (status != 200 || ![calls isKindOfClass:NSDictionary.class]) {
                if (useDuration) mxmQuery(query, NO, renewToken, done);
                else done(nil);
                return;
            }
            id track = mxmDig(calls, @"matcher.track.get/message/body/track");
            NSInteger matchSeconds = [track isKindOfClass:NSDictionary.class] ? [track[@"track_length"] integerValue] : 0;
            BOOL badDuration = (query.seconds > 0 && matchSeconds > 0 && labs(matchSeconds - query.seconds) > kMXMLengthSlack);
            KyoSCLyricsResult *res = badDuration ? nil : mxmFromCalls(calls);
            if (!res && ![track isKindOfClass:NSDictionary.class] && useDuration) {
                mxmQuery(query, NO, renewToken, done);
                return;
            }
            if ([track isKindOfClass:NSDictionary.class] && !badDuration) {
                if (!res) res = [KyoSCLyricsResult new];
                if ([track[@"track_name"] isKindOfClass:NSString.class]) res.title = track[@"track_name"];
                if ([track[@"artist_name"] isKindOfClass:NSString.class]) res.artist = track[@"artist_name"];
                if ([track[@"album_name"] isKindOfClass:NSString.class]) res.album = track[@"album_name"];
                res.seconds = matchSeconds;
                res.instrumental = mxmTruthy(track[@"instrumental"]);
            }
            if (res.karaokeLines.count) {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics musixmatch: HIT '%{public}@' %lu %{public}@ lines",
                       query.title, (unsigned long)res.karaokeLines.count,
                       res.wordTimed ? @"word" : (res.synced ? @"line" : @"plain"));
            } else {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics musixmatch: miss for '%{public}@' by '%{public}@' (badDur=%{public}d)",
                       query.title, query.artist, badDuration);
            }
            done(res);
        });
    });
}

KyoSCLyricsAsk KyoSCMusixmatchAsk = ^(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    if (!query.title.length || !query.artist.length) {
        done(nil);
        return;
    }
    mxmQuery(query, query.seconds > 0, YES, done);
};

#pragma mark - 3. Unison

static NSString *const kUnisonAPI = @"https://unison.boidu.dev/lyrics";
static const NSInteger kUnisonLengthSlack = 4;

KyoSCLyricsAsk KyoSCUnisonAsk = ^(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    if (!query.title.length || !query.artist.length) {
        done(nil);
        return;
    }
    NSMutableDictionary<NSString *, NSString *> *search = [NSMutableDictionary dictionaryWithDictionary:@{
        @"song": query.title,
        @"artist": query.artist,
    }];
    if (query.seconds > 0) search[@"duration"] = @(query.seconds).stringValue;
    if (query.album.length) search[@"album"] = query.album;
    KyoSCLyricsGetJSON(KyoSCLyricsURL(kUnisonAPI, search), nil, ^(id root) {
        id data = [root isKindOfClass:NSDictionary.class] ? root[@"data"] : nil;
        if (![data isKindOfClass:NSDictionary.class] || ![data[@"format"] isEqual:@"ttml"]) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics unison: miss for '%{public}@' by '%{public}@'", query.title, query.artist);
            done(nil);
            return;
        }
        NSInteger length = [data[@"duration"] integerValue];
        if (query.seconds > 0 && length > 0 && labs(length - query.seconds) > kUnisonLengthSlack) {
            done(nil);
            return;
        }
        NSArray<KyoSCKaraokeLine *> *lines = KyoSCTTMLParseLines(data[@"lyrics"]);
        if (!lines) {
            done(nil);
            return;
        }
        KyoSCLyricsResult *res = [KyoSCLyricsResult new];
        res.synced = YES;
        res.wordTimed = [data[@"syncType"] isEqual:@"richsync"];
        res.karaokeLines = lines;
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics unison: HIT '%{public}@' %lu %{public}@ lines",
               query.title, (unsigned long)lines.count, res.wordTimed ? @"word" : @"line");
        done(res);
    });
};

#pragma mark - 4. NetEase (yrc word timing)

static const NSTimeInterval kNetEaseTimeout = 3.0;
static const NSInteger kNetEaseLengthSlack = 3;
static const NSUInteger kNetEaseTriedSongs = 3;

static void neteaseGet(NSString *path, NSDictionary<NSString *, NSString *> *query, void (^done)(NSDictionary * _Nullable root)) {
    NSURL *url = KyoSCLyricsURL([@"https://music.163.com/api/" stringByAppendingString:path], query);
    NSMutableURLRequest *req = makeRequest(url, @{@"Referer": @"https://music.163.com"}, kNetEaseTimeout);
    sendRequest(req, ^(NSData *body) {
        id root = body.length ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : nil;
        done([root isKindOfClass:NSDictionary.class] ? root : nil);
    });
}

static NSArray<KyoSCKaraokeLine *> *linesFromYrc(NSString *yrc) {
    static NSRegularExpression *header, *piece;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        header = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d+),(\\d+)\\]" options:0 error:nil];
        piece = [NSRegularExpression regularExpressionWithPattern:@"\\((\\d+),(\\d+),-?\\d+\\)" options:0 error:nil];
    });
    NSMutableArray<KyoSCKaraokeLine *> *lines = [NSMutableArray array];
    for (NSString *row in [yrc componentsSeparatedByString:@"\n"]) {
        NSTextCheckingResult *head = [header firstMatchInString:row options:0 range:NSMakeRange(0, row.length)];
        if (!head) continue;
        NSArray<NSTextCheckingResult *> *pieces = [piece matchesInString:row options:0 range:NSMakeRange(NSMaxRange(head.range), row.length - NSMaxRange(head.range))];
        NSMutableArray<KyoSCKaraokeWord *> *words = [NSMutableArray array];
        KyoSCKaraokeWord *open = nil;
        BOOL spaced = YES;
        for (NSUInteger i = 0; i < pieces.count; i++) {
            NSUInteger from = NSMaxRange(pieces[i].range), to = i + 1 < pieces.count ? pieces[i + 1].range.location : row.length;
            NSString *raw = [row substringWithRange:NSMakeRange(from, to - from)];
            NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            NSInteger start = [row substringWithRange:[pieces[i] rangeAtIndex:1]].integerValue;
            NSInteger end = start + [row substringWithRange:[pieces[i] rangeAtIndex:2]].integerValue;
            BOOL unspaced = KyoSCKaraokeUnspacedScript(text);
            if (text.length && open && !unspaced) {
                open.text = [open.text stringByAppendingString:text];
                open.end = end;
            } else if (text.length) {
                KyoSCKaraokeWord *word = [KyoSCKaraokeWord new];
                word.text = text;
                word.start = start;
                word.end = end;
                word.joined = !spaced;
                [words addObject:word];
                open = unspaced ? nil : word;
                spaced = NO;
            }
            if (raw.length > text.length || !text.length) {
                open = nil;
                spaced = YES;
            }
        }
        if (!words.count) continue;
        KyoSCKaraokeLine *line = [KyoSCKaraokeLine new];
        line.words = words;
        line.start = [row substringWithRange:[head rangeAtIndex:1]].integerValue;
        line.end = line.start + [row substringWithRange:[head rangeAtIndex:2]].integerValue;
        [lines addObject:line];
    }
    return lines.count ? lines : nil;
}

static void neteaseTrySongs(NSArray<NSNumber *> *songs, NSUInteger index, void (^done)(NSArray<KyoSCKaraokeLine *> * _Nullable)) {
    if (index >= songs.count) {
        done(nil);
        return;
    }
    neteaseGet(@"song/lyric/v1", @{@"id": songs[index].stringValue, @"lv": @"1", @"yv": @"1", @"tv": @"-1"}, ^(NSDictionary *root) {
        id yrc = [root[@"yrc"] isKindOfClass:NSDictionary.class] ? root[@"yrc"][@"lyric"] : nil;
        NSArray<KyoSCKaraokeLine *> *lines = [yrc isKindOfClass:NSString.class] ? linesFromYrc(yrc) : nil;
        if (lines) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics netease: HIT song=%{public}@ %lu word lines", songs[index], (unsigned long)lines.count);
            done(lines);
        } else {
            neteaseTrySongs(songs, index + 1, done);
        }
    });
}

KyoSCLyricsAsk KyoSCNetEaseAsk = ^(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    void (^answer)(NSArray<KyoSCKaraokeLine *> *) = ^(NSArray<KyoSCKaraokeLine *> *lines) {
        if (!lines.count) {
            done(nil);
            return;
        }
        KyoSCLyricsResult *res = [KyoSCLyricsResult new];
        res.wordTimed = res.synced = YES;
        res.karaokeLines = lines;
        done(res);
    };
    NSString *lead = [query.artist componentsSeparatedByString:@" feat"].firstObject.lowercaseString;
    NSString *title = query.title;
    NSInteger seconds = query.seconds;
    if (!title.length || !lead.length || seconds <= 0) {
        answer(nil);
        return;
    }
    neteaseGet(@"search/get", @{@"s": [NSString stringWithFormat:@"%@ %@", title, lead], @"type": @"1", @"limit": @"10"}, ^(NSDictionary *root) {
        id songs = [root[@"result"] isKindOfClass:NSDictionary.class] ? root[@"result"][@"songs"] : nil;
        NSMutableArray<NSDictionary *> *fitting = [NSMutableArray array];
        for (NSDictionary *song in [songs isKindOfClass:NSArray.class] ? songs : @[]) {
            if (![song isKindOfClass:NSDictionary.class] || labs([song[@"duration"] integerValue] / 1000 - seconds) > kNetEaseLengthSlack) continue;
            id artists = song[@"artists"];
            for (NSDictionary *credited in [artists isKindOfClass:NSArray.class] ? artists : @[]) {
                NSString *name = [credited isKindOfClass:NSDictionary.class] && [credited[@"name"] isKindOfClass:NSString.class] ? [credited[@"name"] lowercaseString] : nil;
                if (name.length && ([name containsString:lead] || [lead containsString:name])) {
                    [fitting addObject:song];
                    break;
                }
            }
        }
        [fitting sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [@(labs([a[@"duration"] integerValue] / 1000 - seconds)) compare:@(labs([b[@"duration"] integerValue] / 1000 - seconds))];
        }];
        NSArray *ids = [[fitting valueForKey:@"id"] subarrayWithRange:NSMakeRange(0, MIN(fitting.count, kNetEaseTriedSongs))];
        if (!ids.count) {
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics netease: miss for '%{public}@' by '%{public}@'", title, lead);
        }
        neteaseTrySongs(ids, 0, answer);
    });
};

#pragma mark - 5. LRCLIB

static NSString *const kLrcGet = @"https://lrclib.net/api/get";
static NSString *const kLrcSearch = @"https://lrclib.net/api/search";
static const NSInteger kLrcLengthSlack = 4;

static NSDictionary<NSString *, NSString *> *lrcHeaders(void) {
    return @{@"User-Agent": @"KyoSC/1.0 (https://github.com/KyoMods/KyoSC)"};
}

static NSArray<KyoSCKaraokeLine *> *linesFromLRC(NSString *lrc) {
    static NSRegularExpression *stamp;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        stamp = [NSRegularExpression regularExpressionWithPattern:@"\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]" options:0 error:nil];
    });
    NSMutableArray<NSDictionary *> *stamped = [NSMutableArray array];
    for (NSString *row in [lrc componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSArray<NSTextCheckingResult *> *found = [stamp matchesInString:row options:0 range:NSMakeRange(0, row.length)];
        NSUInteger end = 0;
        NSMutableArray<NSNumber *> *at = [NSMutableArray array];
        for (NSTextCheckingResult *match in found) {
            if (match.range.location != end) break;
            end = NSMaxRange(match.range);
            NSInteger minutes = [row substringWithRange:[match rangeAtIndex:1]].integerValue;
            NSInteger seconds = [row substringWithRange:[match rangeAtIndex:2]].integerValue;
            NSInteger fraction = 0;
            NSRange part = [match rangeAtIndex:3];
            if (part.location != NSNotFound) {
                NSString *digits = [row substringWithRange:part];
                fraction = digits.integerValue * (digits.length == 1 ? 100 : digits.length == 2 ? 10 : 1);
            }
            [at addObject:@((minutes * 60 + seconds) * 1000 + fraction)];
        }
        if (!at.count) continue;
        NSString *text = [[row substringFromIndex:end] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        for (NSNumber *ms in at) [stamped addObject:@{@"ms": ms, @"text": text}];
    }
    if (!stamped.count) return nil;
    [stamped sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"ms"] compare:b[@"ms"]];
    }];
    NSMutableArray<NSNumber *> *starts = [NSMutableArray array];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (NSDictionary *row in stamped) {
        [starts addObject:row[@"ms"]];
        [texts addObject:row[@"text"]];
    }
    return KyoSCKaraokeEstimatedLines(starts, texts);
}

static KyoSCLyricsResult *lrcResultFrom(NSDictionary *record) {
    if (![record isKindOfClass:NSDictionary.class]) return nil;
    KyoSCLyricsResult *res = [KyoSCLyricsResult new];
    res.instrumental = [record[@"instrumental"] boolValue];
    if (res.instrumental) return res;
    id synced = record[@"syncedLyrics"], plain = record[@"plainLyrics"];
    NSArray<KyoSCKaraokeLine *> *lines = [synced isKindOfClass:NSString.class] ? linesFromLRC(synced) : nil;
    if (lines) {
        res.synced = YES;
        res.karaokeLines = lines;
        return res;
    }
    if (![plain isKindOfClass:NSString.class] || ![plain length]) return nil;
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (NSString *row in [plain componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        [texts addObject:row.length ? row : @"♪"];
    }
    res.karaokeLines = KyoSCKaraokeStaticLines(texts);
    return res.karaokeLines ? res : nil;
}

static NSInteger lrcDurationSeconds(NSDictionary *record) {
    id duration = record[@"duration"];
    return [duration isKindOfClass:NSNumber.class] ? (NSInteger)[(NSNumber *)duration doubleValue] : 0;
}

static NSUInteger lrcTextLength(NSDictionary *record) {
    id synced = record[@"syncedLyrics"];
    if ([synced isKindOfClass:NSString.class] && [(NSString *)synced length]) {
        return [(NSString *)synced length];
    }
    id plain = record[@"plainLyrics"];
    if ([plain isKindOfClass:NSString.class]) {
        return [(NSString *)plain length];
    }
    return 0;
}

static BOOL lrcBetterRecord(NSDictionary *record, NSDictionary *best, NSInteger seconds) {
    if (!best) return YES;
    BOOL synced = [record[@"syncedLyrics"] isKindOfClass:NSString.class] && [record[@"syncedLyrics"] length];
    BOOL wasSynced = [best[@"syncedLyrics"] isKindOfClass:NSString.class] && [best[@"syncedLyrics"] length];
    if (synced != wasSynced) return synced;
    if (seconds > 0) {
        NSInteger length = lrcDurationSeconds(record);
        NSInteger wasLength = lrcDurationSeconds(best);
        if (length > 0 && wasLength > 0) {
            return labs(length - seconds) < labs(wasLength - seconds);
        }
        if (length > 0 != wasLength > 0) {
            return length > 0;
        }
    }
    return lrcTextLength(record) > lrcTextLength(best);
}

static NSDictionary *lrcBestOf(id found, NSInteger seconds) {
    NSDictionary *best = nil;
    for (NSDictionary *record in [found isKindOfClass:NSArray.class] ? found : @[]) {
        if (![record isKindOfClass:NSDictionary.class]) continue;
        NSInteger length = lrcDurationSeconds(record);
        if (seconds > 0 && length > 0 && labs(length - seconds) > kLrcLengthSlack) continue;
        if (lrcBetterRecord(record, best, seconds)) best = record;
    }
    return best;
}

KyoSCLyricsAsk KyoSCLrcLibAsk = ^(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    if (!query.title.length || !query.artist.length) {
        done(nil);
        return;
    }
    NSMutableDictionary<NSString *, NSString *> *search = [NSMutableDictionary dictionaryWithDictionary:@{
        @"track_name": query.title,
        @"artist_name": query.artist,
    }];
    if (query.album.length) search[@"album_name"] = query.album;

    void (^bySearch)(void) = ^{
        KyoSCLyricsGetJSON(KyoSCLyricsURL(kLrcSearch, search), lrcHeaders(), ^(id found) {
            NSDictionary *record = lrcBestOf(found, query.seconds);
            KyoSCLyricsResult *res = lrcResultFrom(record);
            if (res.instrumental) {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics lrclib: instrumental '%{public}@'", query.title);
            } else if (res.karaokeLines.count) {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics lrclib: HIT search '%{public}@' %lu %{public}@ lines",
                       query.title, (unsigned long)res.karaokeLines.count, res.synced ? @"line" : @"plain");
            } else {
                os_log(OS_LOG_DEFAULT, "KyoSC Lyrics lrclib: miss for '%{public}@' by '%{public}@'", query.title, query.artist);
            }
            done(res);
        });
    };

    if (query.seconds <= 0) {
        bySearch();
        return;
    }
    NSMutableDictionary<NSString *, NSString *> *exact = [search mutableCopy];
    exact[@"duration"] = @(query.seconds).stringValue;
    KyoSCLyricsGetJSON(KyoSCLyricsURL(kLrcGet, exact), lrcHeaders(), ^(id record) {
        KyoSCLyricsResult *res = lrcResultFrom(record);
        if (!res) {
            bySearch();
            return;
        }
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics lrclib: HIT exact '%{public}@' %{public}@",
               query.title, res.instrumental ? @"instrumental" : (res.synced ? @"line" : @"plain"));
        done(res);
    });
};

#pragma mark - Providers & Order (all 5 enabled by default)

NSArray<KyoSCLyricsProvider *> *KyoSCLyricsAllProviders(void) {
    static NSArray<KyoSCLyricsProvider *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        KyoSCLyricsProvider *(^make)(NSString *, NSString *, NSString *, KyoSCLyricsAsk) =
        ^(NSString *key, NSString *name, NSString *detail, KyoSCLyricsAsk ask) {
            KyoSCLyricsProvider *p = [KyoSCLyricsProvider new];
            p.key = key;
            p.name = name;
            p.detail = detail;
            p.ask = ask;
            return p;
        };
        all = @[
            make(@"binilyrics", @"BiniLyrics", @"Apple Music word timing", KyoSCBiniLyricsAsk),
            make(@"musixmatch", @"Musixmatch", @"Licensed catalogue", KyoSCMusixmatchAsk),
            make(@"unison",     @"Unison",     @"Hand-timed, few tracks", KyoSCUnisonAsk),
            make(@"netease",    @"NetEase",    @"Word timing, censored", KyoSCNetEaseAsk),
            make(@"lrclib",     @"LRCLIB",     @"Line timing, open fallback", KyoSCLrcLibAsk),
        ];
    });
    return all;
}

KyoSCLyricsProvider *KyoSCLyricsProviderFor(NSString *key) {
    for (KyoSCLyricsProvider *p in KyoSCLyricsAllProviders()) {
        if ([p.key isEqualToString:key]) return p;
    }
    return nil;
}

static NSArray<NSString *> *defaultOrder(void) {
    return @[@"binilyrics", @"musixmatch", @"unison", @"netease", @"lrclib"];
}

NSArray<NSString *> *KyoSCLyricsOrder(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:KyoSCKeyLyricsProviders];
    if (![stored isKindOfClass:NSArray.class]) return defaultOrder();
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    for (id key in (NSArray *)stored) {
        if ([key isKindOfClass:NSString.class] && KyoSCLyricsProviderFor(key) && ![order containsObject:key]) {
            [order addObject:key];
        }
    }
    return order;
}

void KyoSCLyricsSetOrder(NSArray<NSString *> *keys) {
    [NSUserDefaults.standardUserDefaults setObject:(keys ?: @[]) forKey:KyoSCKeyLyricsProviders];
}

BOOL KyoSCLyricsProviderEnabled(NSString *key) {
    return [KyoSCLyricsOrder() containsObject:key];
}

void KyoSCLyricsSetProviderEnabled(NSString *key, BOOL enabled) {
    if (!KyoSCLyricsProviderFor(key)) return;
    NSMutableArray<NSString *> *order = [KyoSCLyricsOrder() mutableCopy];
    if (enabled) {
        if (![order containsObject:key]) {
            // Insert back into Chroma's canonical position so priority stays clean.
            NSArray<NSString *> *defaults = defaultOrder();
            NSUInteger targetRank = [defaults indexOfObject:key];
            NSUInteger insertIdx = order.count;
            for (NSUInteger i = 0; i < order.count; i++) {
                if ([defaults indexOfObject:order[i]] > targetRank) {
                    insertIdx = i;
                    break;
                }
            }
            [order insertObject:key atIndex:insertIdx];
        }
    } else {
        [order removeObject:key];
    }
    KyoSCLyricsSetOrder(order);
}

#pragma mark - SoundCloud Title/Artist Normalization

static NSString *stripNoiseTags(NSString *title) {
    if (!title.length) return @"";
    static NSRegularExpression *noiseRegex;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *pattern = @"\\s*[\\(\\[]"
                            @"(?:official\\s*(?:audio|video|music\\s*video|lyric\\s*video|visualizer)|"
                            @"lyrics?|audio|visualizer|hd|hq|free\\s*(?:dl|download)|prod\\.?[^\\)\\]]*)"
                            @"[\\)\\]]";
        noiseRegex = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSString *cleaned = [noiseRegex stringByReplacingMatchesInString:title options:0 range:NSMakeRange(0, title.length) withTemplate:@""];
    return [cleaned stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *stripFeatAndBrackets(NSString *title) {
    if (!title.length) return @"";
    static NSRegularExpression *featRegex;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        featRegex = [NSRegularExpression regularExpressionWithPattern:@"\\s*(?:\\((?:feat|ft|with)\\.?[^\\)]*\\)|\\[[^\\]]*\\]|\\s+(?:feat|ft)\\.?\\s+.*|\\s+\\+\\s+.*)"
                                                              options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSString *cleaned = [featRegex stringByReplacingMatchesInString:title options:0 range:NSMakeRange(0, title.length) withTemplate:@""];
    cleaned = [cleaned stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return cleaned.length > 0 ? cleaned : title;
}

static NSString *leadArtist(NSString *artist) {
    if (!artist.length) return @"";
    NSArray<NSString *> *seps = @[@", ", @" & ", @" x ", @" X ", @" + ", @" feat.", @" ft."];
    NSString *lead = artist;
    for (NSString *sep in seps) {
        NSRange r = [lead rangeOfString:sep options:NSCaseInsensitiveSearch];
        if (r.location != NSNotFound && r.location > 0) {
            lead = [lead substringToIndex:r.location];
        }
    }
    lead = [lead stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return lead.length > 0 ? lead : artist;
}

static KyoSCLyricsQuery *cloneQuery(KyoSCLyricsQuery *base, NSString *title, NSString *artist) {
    KyoSCLyricsQuery *q = [KyoSCLyricsQuery new];
    q.trackKey = base.trackKey;
    q.title = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    q.artist = [artist stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    q.album = base.album;
    q.seconds = base.seconds;
    return q;
}

static void addUniqueQuery(NSMutableArray<KyoSCLyricsQuery *> *list, KyoSCLyricsQuery *q) {
    if (!q.title.length || !q.artist.length) return;
    for (KyoSCLyricsQuery *existing in list) {
        if ([existing.title caseInsensitiveCompare:q.title] == NSOrderedSame &&
            [existing.artist caseInsensitiveCompare:q.artist] == NSOrderedSame) {
            return;
        }
    }
    [list addObject:q];
}

static NSArray<KyoSCLyricsQuery *> *candidateQueriesFor(KyoSCLyricsQuery *raw) {
    NSMutableArray<KyoSCLyricsQuery *> *out = [NSMutableArray array];
    NSString *rawTitle = [raw.title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSString *rawArtist = [raw.artist stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSString *cleanTitle = stripNoiseTags(rawTitle);

    NSArray<NSString *> *seps = @[@" - ", @" – ", @" — "];
    NSString *splitArtist = nil, *splitTitle = nil;
    for (NSString *sep in seps) {
        NSRange r = [cleanTitle rangeOfString:sep];
        if (r.location != NSNotFound && r.location > 0 && NSMaxRange(r) < cleanTitle.length) {
            NSString *left = [[cleanTitle substringToIndex:r.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSString *right = [[cleanTitle substringFromIndex:NSMaxRange(r)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSString *lowLeft = left.lowercaseString;
            BOOL looksLikePart = [lowLeft hasPrefix:@"part "] || [lowLeft hasPrefix:@"pt "] || [lowLeft hasPrefix:@"pt."] ||
                                 [lowLeft hasPrefix:@"act "] || [lowLeft hasPrefix:@"disc "] || [lowLeft hasPrefix:@"vol "] ||
                                 [lowLeft hasPrefix:@"chapter "];
            if (left.length > 0 && left.length <= 48 && right.length > 0 && !looksLikePart) {
                splitArtist = left;
                splitTitle = right;
                break;
            }
        }
    }

    if (splitArtist && splitTitle) {
        // SoundCloud uploads often put "Artist - Track" in title while artistName is the label/uploader.
        addUniqueQuery(out, cloneQuery(raw, splitTitle, splitArtist));
        if ([rawArtist.lowercaseString containsString:splitArtist.lowercaseString]) {
            addUniqueQuery(out, cloneQuery(raw, splitTitle, rawArtist));
        }
        NSString *bareSplitTitle = stripFeatAndBrackets(splitTitle);
        if (![bareSplitTitle isEqualToString:splitTitle]) {
            addUniqueQuery(out, cloneQuery(raw, bareSplitTitle, splitArtist));
        }
        addUniqueQuery(out, cloneQuery(raw, cleanTitle, rawArtist));
    } else {
        addUniqueQuery(out, cloneQuery(raw, cleanTitle, rawArtist));
        NSString *bareTitle = stripFeatAndBrackets(cleanTitle);
        NSString *firstArtist = leadArtist(rawArtist);
        if (![bareTitle isEqualToString:cleanTitle] || ![firstArtist isEqualToString:rawArtist]) {
            addUniqueQuery(out, cloneQuery(raw, bareTitle, firstArtist));
        }
        if (![cleanTitle isEqualToString:rawTitle]) {
            addUniqueQuery(out, cloneQuery(raw, rawTitle, rawArtist));
        }
    }
    if (!out.count) [out addObject:raw];
    // Cap candidate variants to 3 so unmatched SoundCloud edits settle cleanly and quickly.
    return out.count > 3 ? [out subarrayWithRange:NSMakeRange(0, 3)] : out;
}

#pragma mark - Cache & Walk Orchestrator

static NSMutableDictionary<NSString *, id> *gKept;
static NSMutableDictionary<NSString *, NSMutableArray *> *gWaiting;
static NSMutableDictionary<NSString *, NSString *> *gCredits;
static NSMutableDictionary<NSString *, NSNumber *> *gStatuses;

static void ensureCaches(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gKept = [NSMutableDictionary dictionary];
        gWaiting = [NSMutableDictionary dictionary];
        gCredits = [NSMutableDictionary dictionary];
        gStatuses = [NSMutableDictionary dictionary];
    });
}

static BOOL betterLines(KyoSCLyricsResult *merged, KyoSCLyricsResult *fresh) {
    if (!fresh.karaokeLines.count) return NO;
    return !merged.karaokeLines.count || KyoSCKaraokeLinesTiming(fresh.karaokeLines) < KyoSCKaraokeLinesTiming(merged.karaokeLines);
}

static NSString *timingLabel(NSArray<KyoSCKaraokeLine *> *lines) {
    switch (KyoSCKaraokeLinesTiming(lines)) {
        case KyoSCKaraokeTimingWords: return @"word timed";
        case KyoSCKaraokeTimingLine:  return @"line timed";
        default:                      return @"untimed";
    }
}

@interface KyoSCLyricsWalk : NSObject
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, copy) NSArray<KyoSCLyricsQuery *> *queries;
@property (nonatomic) NSUInteger queryIndex;
@property (nonatomic, copy) NSArray<NSString *> *order;
@property (nonatomic) NSUInteger providerIndex;
@property (nonatomic, strong) KyoSCLyricsResult *merged;
@property (nonatomic) NSUInteger failuresAtStart;
@end

@implementation KyoSCLyricsWalk
@end

static void postLyricsUpdate(NSString *trackKey) {
    [NSNotificationCenter.defaultCenter postNotificationName:KyoSCLyricsDidUpdateNotification
                                                      object:nil
                                                    userInfo:trackKey ? @{@"trackKey": trackKey} : nil];
}

static void finishWalk(KyoSCLyricsWalk *walk) {
    NSString *key = walk.trackKey;
    KyoSCLyricsResult *merged = walk.merged;
    KyoSCLyricsResult *lyrics = merged.karaokeLines.count ? merged : nil;
    BOOL failed = atomic_load(&gFailures) != walk.failuresAtStart;

    if (lyrics || !failed || merged.instrumental) {
        if (gKept.count >= kKeptTracks) {
            [gKept removeAllObjects];
            [gCredits removeAllObjects];
            [gStatuses removeAllObjects];
        }
        gKept[key] = lyrics ?: NSNull.null;
        if (lyrics.provider.length) gCredits[key] = lyrics.provider;
        gStatuses[key] = @(lyrics ? KyoSCLyricsStatusFound : (merged.instrumental ? KyoSCLyricsStatusInstrumental : KyoSCLyricsStatusMissing));
    } else {
        gStatuses[key] = @(KyoSCLyricsStatusMissing);
    }

    if (lyrics) {
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics DONE: %{public}@ -> %lu %{public}@ lines from %{public}@",
               key, (unsigned long)lyrics.karaokeLines.count, timingLabel(lyrics.karaokeLines), lyrics.provider ?: @"?");
    } else if (merged.instrumental) {
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics DONE: %{public}@ -> instrumental", key);
    } else {
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics DONE: %{public}@ -> nothing (networkFailed=%{public}d)", key, failed);
    }

    NSArray *waiters = gWaiting[key];
    [gWaiting removeObjectForKey:key];
    postLyricsUpdate(key);
    for (void (^done)(KyoSCLyricsResult *) in waiters) done(lyrics);
}

static void stepWalk(KyoSCLyricsWalk *walk) {
    KyoSCLyricsResult *merged = walk.merged;
    // Stop immediately on the first synced answer (exact Chroma priority behavior).
    if (merged.synced && merged.karaokeLines.count) {
        finishWalk(walk);
        return;
    }
    if (walk.providerIndex >= walk.order.count) {
        // If this query found nothing synced, try the next normalized SoundCloud candidate query (e.g. "Artist - Track" split).
        if (walk.queryIndex + 1 < walk.queries.count && !merged.instrumental) {
            walk.queryIndex++;
            walk.providerIndex = 0;
            KyoSCLyricsQuery *nextQ = walk.queries[walk.queryIndex];
            os_log(OS_LOG_DEFAULT, "KyoSC Lyrics fallback query [%lu/%lu]: '%{public}@' by '%{public}@'",
                   (unsigned long)(walk.queryIndex + 1), (unsigned long)walk.queries.count, nextQ.title, nextQ.artist);
            stepWalk(walk);
            return;
        }
        finishWalk(walk);
        return;
    }
    KyoSCLyricsQuery *q = walk.queries[walk.queryIndex];
    KyoSCLyricsProvider *provider = KyoSCLyricsProviderFor(walk.order[walk.providerIndex++]);
    if (!provider) {
        stepWalk(walk);
        return;
    }
    provider.ask(q, ^(KyoSCLyricsResult *fresh) {
        if (fresh.instrumental) {
            merged.instrumental = YES;
            finishWalk(walk);
            return;
        }
        if (betterLines(merged, fresh)) {
            merged.karaokeLines = fresh.karaokeLines;
            merged.wordTimed = fresh.wordTimed;
            merged.synced = fresh.synced;
            merged.provider = provider.name;
        }
        stepWalk(walk);
    });
}

void KyoSCLyricsFetch(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult *result)) {
    ensureCaches();
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString *key = query.trackKey;
        if (!key.length || !query.title.length) {
            if (done) done(nil);
            return;
        }
        id kept = gKept[key];
        if (kept) {
            if (done) done(kept == NSNull.null ? nil : kept);
            return;
        }
        NSMutableArray *waiting = gWaiting[key];
        if (waiting) {
            if (done) [waiting addObject:[done copy]];
            return;
        }
        gWaiting[key] = done ? [NSMutableArray arrayWithObject:[done copy]] : [NSMutableArray array];
        gStatuses[key] = @(KyoSCLyricsStatusLoading);
        postLyricsUpdate(key);

        NSArray<NSString *> *order = KyoSCLyricsOrder();
        if (!order.count) {
            gStatuses[key] = @(KyoSCLyricsStatusMissing);
            NSArray *waiters = gWaiting[key];
            [gWaiting removeObjectForKey:key];
            postLyricsUpdate(key);
            for (void (^cb)(KyoSCLyricsResult *) in waiters) cb(nil);
            return;
        }
        NSArray<KyoSCLyricsQuery *> *queries = candidateQueriesFor(query);
        KyoSCLyricsQuery *first = queries.firstObject;
        os_log(OS_LOG_DEFAULT, "KyoSC Lyrics FETCH: %{public}@ providers=[%{public}@] q1='%{public}@' by '%{public}@' (%lds, %lu candidates)",
               key, [order componentsJoinedByString:@","], first.title, first.artist, (long)first.seconds, (unsigned long)queries.count);

        KyoSCLyricsWalk *walk = [KyoSCLyricsWalk new];
        walk.trackKey = key;
        walk.queries = queries;
        walk.order = order;
        walk.merged = [KyoSCLyricsResult new];
        walk.failuresAtStart = atomic_load(&gFailures);
        stepWalk(walk);
    });
}

static KyoSCLyricsQuery *currentBridgeQuery(void) {
    KyoSCPlaybackBridge *bridge = [KyoSCPlaybackBridge shared];
    if (![bridge hasActiveTrack]) return nil;
    KyoSCLyricsQuery *q = [KyoSCLyricsQuery new];
    q.trackKey = [bridge currentTrackKey];
    q.title = [bridge currentTitle];
    q.artist = [bridge currentArtist];
    q.album = [bridge currentAlbum];
    q.seconds = [bridge durationSeconds];
    return q;
}

void KyoSCLyricsPrefetchCurrent(void) {
    KyoSCLyricsQuery *q = currentBridgeQuery();
    if (!q.trackKey.length || !q.title.length) return;
    KyoSCLyricsFetch(q, nil);
}

void KyoSCLyricsReloadCurrent(void) {
    KyoSCLyricsQuery *q = currentBridgeQuery();
    if (!q.trackKey.length) return;
    KyoSCLyricsClearCacheForTrack(q.trackKey);
    KyoSCLyricsFetch(q, nil);
}

NSArray<KyoSCKaraokeLine *> *KyoSCKaraokeLinesForTrack(NSString *trackKey) {
    ensureCaches();
    if (!trackKey.length) return nil;
    id kept = gKept[trackKey];
    if (!kept || kept == NSNull.null) return nil;
    return ((KyoSCLyricsResult *)kept).karaokeLines;
}

NSString *KyoSCLyricsCreditFor(NSString *trackKey) {
    ensureCaches();
    if (!trackKey.length) return nil;
    return gCredits[trackKey];
}

KyoSCLyricsStatus KyoSCLyricsStatusFor(NSString *trackKey) {
    ensureCaches();
    if (!trackKey.length) return KyoSCLyricsStatusIdle;
    NSNumber *s = gStatuses[trackKey];
    return s ? (KyoSCLyricsStatus)s.integerValue : KyoSCLyricsStatusIdle;
}

void KyoSCLyricsClearCacheForTrack(NSString *trackKey) {
    ensureCaches();
    if (!trackKey.length) return;
    [gKept removeObjectForKey:trackKey];
    [gCredits removeObjectForKey:trackKey];
    [gStatuses removeObjectForKey:trackKey];
    postLyricsUpdate(trackKey);
}
