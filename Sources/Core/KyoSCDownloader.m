#import "KyoSCDownloader.h"
#import "KyoSCGlass.h"
#import <os/log.h>
#import <objc/message.h>
#import <math.h>
#import "KyoSCPlaybackPrivate.h"
#import "KyoSCHooks.h"

NSNotificationName const KyoSCDownloadDidChangeNotification = @"kyosc.download.didChange";

#pragma mark - SoundCloud transcoding compatibility

@interface KyoSCTranscodingFormatCompat : NSObject
- (nullable id)protocol;
- (nullable id)mimeType;
@end

@interface KyoSCTranscodingCompat : NSObject
- (nullable id)url;
- (nullable id)preset;
- (nullable id)quality;
- (nullable id)format;
- (id)snipped;
@end

static id KyoSCSafeValue(id obj, NSString *selectorName) {
    if (!obj) return nil;
    SEL sel = NSSelectorFromString(selectorName);
    if (![obj respondsToSelector:sel]) return nil;
    id (*fn)(id, SEL) = (id (*)(id, SEL))objc_msgSend;
    return fn(obj, sel);
}

static NSURL *KyoSCURLFromValue(id value) {
    if ([value isKindOfClass:[NSURL class]]) return (NSURL *)value;
    if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
        return [NSURL URLWithString:(NSString *)value];
    }
    return nil;
}

static NSString *KyoSCStringFromValue(id value) {
    if ([value isKindOfClass:[NSString class]]) return (NSString *)value;
    if ([value isKindOfClass:[NSURL class]]) return [(NSURL *)value absoluteString];
    return nil;
}

static BOOL KyoSCBoolFromValue(id value) {
    if ([value respondsToSelector:@selector(boolValue)]) return [value boolValue];
    return NO;
}

/// Best-effort OAuth access token stored by the SoundCloud app (used only when the
/// transcoding endpoint refuses an anonymous request).
static NSString *KyoSCOAuthAccessToken(void) {
    id keychain = (__bridge id)KyoSCSharedKeychainInstance();
    if (!keychain) return nil;
    if ([keychain respondsToSelector:NSSelectorFromString(@"credential")]) {
        id cred = KyoSCSafeValue(keychain, @"credential");
        if ([cred isKindOfClass:[NSString class]] && [(NSString *)cred length] > 0) {
            return (NSString *)cred;
        }
        if ([cred isKindOfClass:[NSDictionary class]]) {
            id tok = ((NSDictionary *)cred)[@"access_token"] ?: ((NSDictionary *)cred)[@"accessToken"];
            if ([tok isKindOfClass:[NSString class]] && [(NSString *)tok length] > 0) return (NSString *)tok;
        }
    }
    return nil;
}

#pragma mark - Title sanitizing

static NSString *KyoSCDownloadSafeComponent(NSString *raw) {
    if (![raw isKindOfClass:NSString.class] || raw.length == 0) return @"";
    NSCharacterSet *bad = [NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|"];
    NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if ([bad characterIsMember:c] || c < 32) continue;
        [out appendFormat:@"%C", c];
    }
    NSString *trimmed = [out stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > 120) trimmed = [trimmed substringToIndex:120];
    return trimmed;
}

static NSString *KyoSCDownloadExtensionForMime(NSString *mime, NSString *protocol) {
    NSString *m = [mime lowercaseString];
    if ([m containsString:@"mpeg"] || [m containsString:@"mp3"]) return @"mp3";
    if ([m containsString:@"mp4"] || [m containsString:@"m4a"] || [m containsString:@"aac"]) return @"m4a";
    if ([m containsString:@"ogg"]) return @"ogg";
    if ([m containsString:@"hls"] || [protocol.lowercaseString containsString:@"hls"]) return @"m3u8";
    return @"mp3";
}

@interface KyoSCDownloader ()
@property (nonatomic, strong) NSURLSessionDownloadTask *downloadTask;
@property (nonatomic, strong) NSURLSessionDataTask *resolveTask;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) NSString *destinationDirectory;
@property (nonatomic, assign, readwrite) KyoSCDownloadState state;
@property (nonatomic, assign, readwrite) CGFloat progress;
@property (nonatomic, copy, readwrite, nullable) NSString *currentTitle;
@property (nonatomic, copy, readwrite, nullable) NSString *lastSavedPath;
@property (nonatomic, copy, readwrite, nullable) NSString *lastError;
@property (nonatomic, strong, nullable) NSURL *capturedStreamURL;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *capturedStreamHeaders;
@end

@implementation KyoSCDownloader

+ (instancetype)sharedDownloader {
    static KyoSCDownloader *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[KyoSCDownloader alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _state = KyoSCDownloadStateIdle;
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.timeoutIntervalForRequest = 30.0;
        cfg.timeoutIntervalForResource = 600.0;
        _session = [NSURLSession sessionWithConfiguration:cfg delegate:nil delegateQueue:nil];
        [self prepareDirectory];
    }
    return self;
}

- (void)prepareDirectory {
    NSArray<NSURL *> *docs = [[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask];
    NSURL *base = docs.firstObject;
    if (!base) return;
    NSURL *dir = [base URLByAppendingPathComponent:@"KyoSC Downloads" isDirectory:YES];
    NSError *err = nil;
    [[NSFileManager defaultManager] createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&err];
    if (err) {
        os_log(OS_LOG_DEFAULT, "KyoSC Download: failed to create downloads dir: %{public}@", err);
    }
    self.destinationDirectory = dir.path;
}

- (void)setState:(KyoSCDownloadState)state {
    _state = state;
    [self notify];
}

- (void)notify {
    void (^post)(void) = ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:KyoSCDownloadDidChangeNotification object:self];
    };
    if ([NSThread isMainThread]) post();
    else dispatch_async(dispatch_get_main_queue(), post);
}

- (void)cancel {
    [self.resolveTask cancel];
    [self.downloadTask cancel];
    self.resolveTask = nil;
    self.downloadTask = nil;
    self.progress = 0.0;
    self.state = KyoSCDownloadStateIdle;
}

- (void)noteStreamingURL:(nullable NSURL *)url headers:(nullable NSDictionary<NSString *, NSString *> *)headers {
    if (!url) return;
    self.capturedStreamURL = url;
    self.capturedStreamHeaders = headers;
    os_log(OS_LOG_DEFAULT, "KyoSC Download: captured streaming URL %{public}@ headers=%{public}@",
           url.absoluteString ?: @"", headers.allKeys ?: @[]);
}

- (void)downloadCurrentTrack {
    [self downloadItem:[[KyoSCPlaybackBridge shared] currentItem]];
}

- (void)downloadItem:(nullable id)item {
    if (!item) {
        self.lastError = @"No track is playing.";
        self.state = KyoSCDownloadStateFailed;
        return;
    }
    if (self.state == KyoSCDownloadStateResolving || self.state == KyoSCDownloadStateDownloading) {
        return;
    }
    [self cancel];

    NSString *title = [item respondsToSelector:@selector(title)] ? [(KyoSCPlayQueueItemAPI *)item title] : nil;
    if (title.length == 0) title = [[KyoSCPlaybackBridge shared] currentTitle];
    if (title.length == 0) title = @"track";
    NSString *artist = [item respondsToSelector:@selector(artistName)] ? [(KyoSCPlayQueueItemAPI *)item artistName] : nil;
    if (artist.length == 0) artist = [[KyoSCPlaybackBridge shared] currentArtist] ?: @"";
    self.currentTitle = title;
    self.lastError = nil;
    self.lastSavedPath = nil;
    self.progress = 0.0;
    self.state = KyoSCDownloadStateResolving;

    // 1. Gather candidates from the item's transcodings (fall back to its nested track).
    id source = item;
    NSArray<KyoSCTranscodingCompat *> *transcodings = nil;
    id value = KyoSCSafeValue(item, @"transcodings");
    if (!([value isKindOfClass:[NSArray class]] && [(NSArray *)value count] > 0)) {
        id track = KyoSCSafeValue(item, @"track");
        if (track) {
            id trackValue = KyoSCSafeValue(track, @"transcodings");
            if ([trackValue isKindOfClass:[NSArray class]] && [(NSArray *)trackValue count] > 0) {
                value = trackValue;
                source = track;
            }
        }
    }
    if ([value isKindOfClass:[NSArray class]]) {
        transcodings = (NSArray<KyoSCTranscodingCompat *> *)value;
    }

    os_log(OS_LOG_DEFAULT, "KyoSC Download: item=%{public}@ transcodings=%{public}lu transcodingsType=%{public}@ streamURL=%{public}@",
           NSStringFromClass([item class]), (unsigned long)transcodings.count,
           value ? NSStringFromClass([value class]) : @"nil",
           KyoSCSafeValue(item, @"streamURL") ?: @"nil");
    for (id t in transcodings) {
        os_log(OS_LOG_DEFAULT, "KyoSC Download:  candidate %{public}@ url=%{public}@",
               NSStringFromClass([t class]), KyoSCStringFromValue(KyoSCSafeValue(t, @"url")) ?: @"nil");
    }

    KyoSCTranscodingCompat *progressive = nil;
    KyoSCTranscodingCompat *fallback = nil;
    for (KyoSCTranscodingCompat *t in transcodings) {
        NSURL *u = KyoSCURLFromValue(KyoSCSafeValue(t, @"url"));
        if (!u) continue;
        BOOL snipped = KyoSCBoolFromValue(KyoSCSafeValue(t, @"snipped"));
        NSString *preset = KyoSCStringFromValue(KyoSCSafeValue(t, @"preset"));
        NSString *quality = KyoSCStringFromValue(KyoSCSafeValue(t, @"quality"));
        id fmt = KyoSCSafeValue(t, @"format");
        NSString *protocol = KyoSCStringFromValue(KyoSCSafeValue(fmt, @"protocol"));
        NSString *mime = KyoSCStringFromValue(KyoSCSafeValue(fmt, @"mimeType"));
        os_log(OS_LOG_DEFAULT, "KyoSC Download:  transcoding path=%{public}@ protocol=%{public}@ mime=%{public}@ preset=%{public}@ quality=%{public}@ snipped=%d fmt=%{public}@",
               u.path, protocol ?: @"?", mime ?: @"?", preset ?: @"?", quality ?: @"?", snipped, NSStringFromClass([fmt class]) ?: @"nil");

        NSString *haystack = [NSString stringWithFormat:@"%@ %@ %@ %@",
                              protocol ?: @"", mime ?: @"", preset ?: @"", u.path ?: @""].lowercaseString;
        // NOTE: SoundCloud's HLS transcodings report mime "audio/mpegurl", which contains
        // "mpeg" — so HLS must be detected first and never treated as progressive.
        BOOL isHLS = [haystack containsString:@"hls"] || [haystack containsString:@"fairplay"] ||
                     [mime.lowercaseString containsString:@"mpegurl"];
        BOOL isProgressive = !isHLS && ([haystack containsString:@"progressive"] ||
                                        [preset.lowercaseString containsString:@"mp3"] ||
                                        [mime.lowercaseString containsString:@"mpeg"] ||
                                        [mime.lowercaseString containsString:@"mp3"] ||
                                        [u.path.lowercaseString containsString:@"/progressive"]);
        if (isProgressive && !snipped) {
            progressive = t;
            break;
        }
        if (!isHLS && fallback == nil) fallback = t;
    }

    NSString *ext = @"mp3";
    KyoSCTranscodingCompat *chosen = progressive ?: fallback;
    if (chosen) {
        id fmt = KyoSCSafeValue(chosen, @"format");
        NSString *mime = KyoSCStringFromValue(KyoSCSafeValue(fmt, @"mimeType"));
        NSString *protocol = KyoSCStringFromValue(KyoSCSafeValue(fmt, @"protocol"));
        ext = KyoSCDownloadExtensionForMime(mime, protocol);
        NSURL *transcodingURL = KyoSCURLFromValue(KyoSCSafeValue(chosen, @"url"));
        BOOL hlsChosen = [protocol.lowercaseString containsString:@"hls"] ||
                         [mime.lowercaseString containsString:@"mpegurl"] ||
                         [transcodingURL.path.lowercaseString containsString:@"/hls"];
        if (hlsChosen) {
            ext = @"m3u8";
        } else {
            ext = @"mp3";
        }
        os_log(OS_LOG_DEFAULT, "KyoSC Download: resolving transcoding (protocol=%{public}@ mime=%{public}@) %{public}@",
               protocol ?: @"?", mime ?: @"?", transcodingURL.absoluteString ?: @"");
        __weak typeof(self) weakSelf = self;
        [self resolveTranscodingURL:transcodingURL completion:^(NSURL *directURL) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (directURL) {
                [strongSelf startDownloadFromURL:directURL title:title artist:artist extension:ext];
                return;
            }
            // Some items expose a ready-to-use stream URL; try it as a second chance.
            NSURL *fallbackURL = KyoSCURLFromValue(KyoSCSafeValue(source, @"streamURL"));
            if (!fallbackURL) fallbackURL = strongSelf.capturedStreamURL;
            if (fallbackURL && ![fallbackURL isEqual:transcodingURL]) {
                [strongSelf resolveTranscodingURL:fallbackURL completion:^(NSURL *secondURL) {
                    __strong typeof(weakSelf) inner = weakSelf;
                    if (!inner) return;
                    if (secondURL) {
                        [inner startDownloadFromURL:secondURL title:title artist:artist extension:ext];
                    } else if ([fallbackURL.host containsString:@"sndcdn"] || [fallbackURL.path containsString:@".mp3"]) {
                        [inner startDownloadFromURL:fallbackURL title:title artist:artist extension:ext];
                    } else {
                        [inner failWithMessage:@"Could not resolve the audio stream URL."];
                    }
                }];
                return;
            }
            [strongSelf failWithMessage:@"Could not resolve the audio stream URL."];
        }];
        return;
    }

    // 2. No transcodings: try streamURL directly (or the URL captured from playback).
    NSURL *streamURLValue = KyoSCURLFromValue(KyoSCSafeValue(source, @"streamURL"));
    if (!streamURLValue) streamURLValue = self.capturedStreamURL;
    if (streamURLValue) {
        NSURL *direct = streamURLValue;
        if ([direct.host containsString:@"sndcdn"] || [direct.path containsString:@".mp3"] || [direct.path containsString:@".m4a"]) {
            [self startDownloadFromURL:direct title:title artist:artist extension:ext];
            return;
        }
        [self resolveTranscodingURL:direct completion:^(NSURL *directURL) {
            if (directURL) [self startDownloadFromURL:directURL title:title artist:artist extension:ext];
            else [self failWithMessage:@"Could not resolve the audio stream URL."];
        }];
        return;
    }

    [self failWithMessage:@"Track has no downloadable stream."];
}

- (void)failWithMessage:(NSString *)message {
    os_log(OS_LOG_DEFAULT, "KyoSC Download: %{public}@", message ?: @"");
    self.lastError = message;
    self.state = KyoSCDownloadStateFailed;
}

static BOOL KyoSCIsDirectMediaResponse(NSURLResponse * _Nullable response, NSURL *originalURL) {
    if (![response isKindOfClass:[NSHTTPURLResponse class]]) return NO;
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    if (http.statusCode < 200 || http.statusCode >= 300 || !http.URL) return NO;
    NSString *mime = http.MIMEType.lowercaseString ?: @"";
    if ([mime hasPrefix:@"audio/"] ||
        [mime isEqualToString:@"application/octet-stream"] ||
        [mime containsString:@"mpegurl"]) {
        return YES;
    }
    if (![http.URL isEqual:originalURL] && [http.URL.host.lowercaseString containsString:@"sndcdn"]) {
        return YES;
    }
    return NO;
}

/// Fetch a SoundCloud transcoding endpoint; it answers with {"url": "<direct media url>"}
/// or redirects straight to the CDN audio file.
- (void)resolveTranscodingURL:(NSURL *)transcodingURL completion:(void (^)(NSURL * _Nullable))completion {
    if (!transcodingURL) {
        completion(nil);
        return;
    }
    NSString *path = transcodingURL.path.lowercaseString ?: @"";
    if ([path containsString:@".mp3"] || [path containsString:@".m4a"] || [path containsString:@".ogg"]) {
        completion(transcodingURL);
        return;
    }
    NSURLRequest *req = [self transcodingRequestForURL:transcodingURL authorized:NO];
    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSURL *direct = [self directURLFromResponseData:data error:error];
        if (!direct && !error && KyoSCIsDirectMediaResponse(response, transcodingURL)) {
            direct = response.URL;
            os_log(OS_LOG_DEFAULT, "KyoSC Download: resolve redirected directly to media mime=%{public}@ url=%{public}@",
                   response.MIMEType ?: @"?", direct.absoluteString ?: @"");
        }
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        if (!direct && (status == 401 || status == 403)) {
            NSURLRequest *authReq = [self transcodingRequestForURL:transcodingURL authorized:YES];
            if (authReq) {
                NSURLSessionDataTask *retry = [self.session dataTaskWithRequest:authReq completionHandler:^(NSData *retryData, NSURLResponse *retryResponse, NSError *retryError) {
                    NSURL *retryDirect = [self directURLFromResponseData:retryData error:retryError];
                    if (!retryDirect && !retryError && KyoSCIsDirectMediaResponse(retryResponse, transcodingURL)) {
                        retryDirect = retryResponse.URL;
                        os_log(OS_LOG_DEFAULT, "KyoSC Download: authenticated resolve redirected directly to media mime=%{public}@ url=%{public}@",
                               retryResponse.MIMEType ?: @"?", retryDirect.absoluteString ?: @"");
                    }
                    NSInteger retryStatus = [retryResponse isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)retryResponse statusCode] : 0;
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!retryDirect) {
                            os_log(OS_LOG_DEFAULT, "KyoSC Download: authenticated resolve failed status=%ld mime=%{public}@ len=%lu final=%{public}@ body=%{public}@ err=%{public}@ %{public}@",
                                   (long)retryStatus,
                                   retryResponse.MIMEType ?: @"?",
                                   (unsigned long)retryData.length,
                                   retryResponse.URL.absoluteString ?: @"?",
                                   retryData.length > 0 ? ([[NSString alloc] initWithData:[retryData subdataWithRange:NSMakeRange(0, MIN(retryData.length, 300))] encoding:NSUTF8StringEncoding] ?: @"<binary>") : @"<empty>",
                                   retryError.localizedDescription ?: @"",
                                   transcodingURL.absoluteString ?: @"");
                        }
                        completion(retryDirect);
                    });
                }];
                self.resolveTask = retry;
                [retry resume];
                return;
            }
        }
        if (!direct) {
            os_log(OS_LOG_DEFAULT, "KyoSC Download: resolve failed (status=%ld mime=%{public}@ len=%lu err=%{public}@ body=%{public}@) %{public}@",
                   (long)status, response.MIMEType ?: @"?", (unsigned long)data.length,
                   error.localizedDescription ?: @"no url",
                   data.length > 0 ? ([[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(0, MIN(data.length, 200))] encoding:NSUTF8StringEncoding] ?: @"<binary>") : @"<empty>",
                   transcodingURL.absoluteString ?: @"");
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(direct);
        });
    }];
    self.resolveTask = task;
    [task resume];
}

- (nullable NSURL *)directURLFromResponseData:(nullable NSData *)data error:(nullable NSError *)error {
    if (error || data.length == 0) return nil;
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]]) return nil;
    id urlStr = ((NSDictionary *)root)[@"url"];
    if (![urlStr isKindOfClass:[NSString class]] || [(NSString *)urlStr length] == 0) return nil;
    return [NSURL URLWithString:(NSString *)urlStr];
}

- (nullable NSURLRequest *)transcodingRequestForURL:(NSURL *)transcodingURL authorized:(BOOL)authorized {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:transcodingURL];
    req.timeoutInterval = 20.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (authorized) {
        NSString *token = KyoSCOAuthAccessToken();
        if (token.length == 0) return nil;
        [req setValue:[@"OAuth " stringByAppendingString:token] forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

- (void)startDownloadFromURL:(NSURL *)url title:(NSString *)title artist:(NSString *)artist extension:(NSString *)ext {
    if (!url) {
        [self failWithMessage:@"Invalid audio URL."];
        return;
    }
    NSString *safeArtist = KyoSCDownloadSafeComponent(artist);
    NSString *safeTitle = KyoSCDownloadSafeComponent(title);
    NSString *base;
    if (safeArtist.length > 0 && safeTitle.length > 0) {
        base = [NSString stringWithFormat:@"%@ - %@", safeArtist, safeTitle];
    } else if (safeTitle.length > 0) {
        base = safeTitle;
    } else if (safeArtist.length > 0) {
        base = safeArtist;
    } else {
        base = @"track";
    }
    NSString *fileName = [base stringByAppendingPathExtension:ext ?: @"mp3"];
    NSString *path = [self.destinationDirectory stringByAppendingPathComponent:fileName];
    // Make unique if the file already exists.
    NSInteger suffix = 1;
    while ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
        NSString *stem = [base stringByAppendingFormat:@" (%ld)", (long)suffix];
        path = [self.destinationDirectory stringByAppendingPathComponent:[stem stringByAppendingPathExtension:ext ?: @"mp3"]];
        suffix++;
    }

    os_log(OS_LOG_DEFAULT, "KyoSC Download: downloading %{public}@ -> %{public}@", url.absoluteString ?: @"", path);
    self.state = KyoSCDownloadStateDownloading;
    self.progress = 0.0;

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 120.0;
    NSURLSessionDownloadTask *task = [self.session downloadTaskWithRequest:req completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        BOOL ok = NO;
        if (!error && location) {
            NSURL *dest = [NSURL fileURLWithPath:path];
            NSError *moveErr = nil;
            ok = [[NSFileManager defaultManager] moveItemAtURL:location toURL:dest error:&moveErr];
            if (!ok) {
                os_log(OS_LOG_DEFAULT, "KyoSC Download: move failed: %{public}@", moveErr);
            } else {
                self.lastSavedPath = path;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.downloadTask = nil;
            if (ok) {
                self.progress = 1.0;
                self.state = KyoSCDownloadStateFinished;
                os_log(OS_LOG_DEFAULT, "KyoSC Download: saved %{public}@", path);
            } else {
                NSInteger dlStatus = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
                os_log(OS_LOG_DEFAULT, "KyoSC Download: download failed status=%ld err=%{public}@",
                       (long)dlStatus, error.localizedDescription ?: @"");
                if (error.code != NSURLErrorCancelled) {
                    self.lastError = error.localizedDescription ?: [NSString stringWithFormat:@"Download failed (HTTP %ld).", (long)dlStatus];
                    self.state = KyoSCDownloadStateFailed;
                } else {
                    self.state = KyoSCDownloadStateIdle;
                }
                os_log(OS_LOG_DEFAULT, "KyoSC Download: failed %{public}@", error.localizedDescription ?: @"");
            }
        });
    }];
    self.downloadTask = task;
    [task resume];
}

/// Called from the NSURLSessionDownloadDelegate-free path: progress is polled through the task.
- (CGFloat)progress {
    if (self.state == KyoSCDownloadStateDownloading && self.downloadTask) {
        double expected = 0, received = 0;
        if (self.downloadTask.countOfBytesExpectedToReceive > 0) {
            expected = (double)self.downloadTask.countOfBytesExpectedToReceive;
            received = (double)self.downloadTask.countOfBytesReceived;
            double p = received / expected;
            if (isfinite(p)) return (CGFloat)fmax(0.0, fmin(1.0, p));
        }
    }
    return _progress;
}

@end
