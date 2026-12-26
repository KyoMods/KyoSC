// Lyrics provider aggregation: TTML, BiniLyrics, Musixmatch (adapted for
// SoundCloud q_track / q_artist matching), Unison, NetEase and LrcLib.
#import "KyoSCLyrics.h"
#import "KyoSCLyricsInternal.h"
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

NSMutableURLRequest *KyoSCLyricsMakeRequest(NSURL *url, NSDictionary<NSString *, NSString *> *headers, NSTimeInterval timeout) {
    if (!url) return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:timeout];
    [headers enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
        [req setValue:value forHTTPHeaderField:name];
    }];
    return req;
}

void KyoSCLyricsSendRequest(NSURLRequest *request, void (^done)(NSData * _Nullable body)) {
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
    KyoSCLyricsSendRequest(KyoSCLyricsMakeRequest(url, headers, kRequestTimeout), ^(NSData *body) {
        id parsed = body.length ? [NSJSONSerialization JSONObjectWithData:body options:0 error:nil] : nil;
        done(parsed);
    });
}

void KyoSCLyricsGetText(NSURL *url, void (^done)(NSString * _Nullable text)) {
    KyoSCLyricsSendRequest(KyoSCLyricsMakeRequest(url, nil, kRequestTimeout), ^(NSData *body) {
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
