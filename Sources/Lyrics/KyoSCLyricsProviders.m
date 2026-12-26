#import "KyoSCLyrics.h"
#import "KyoSCLyricsInternal.h"
#import <os/log.h>
#import <math.h>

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
    NSMutableURLRequest *req = KyoSCLyricsMakeRequest(url, @{@"Referer": @"https://music.163.com"}, kNetEaseTimeout);
    KyoSCLyricsSendRequest(req, ^(NSData *body) {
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

