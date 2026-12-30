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
    NSCharacterSet *bad = [[NSCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|"] invertedSet];
    NSMutableString *out = [NSMutableString stringWithCapacity:raw.length];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if ([bad characterIsMember:c] || c < 32) continue;
        [out appendFormat:@"%C", c];
    }
    NSString *trimmed = [out stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trimmed.length > 120) trimmed = [trimmed substringToIndex:120];
    return trimmed.length > 0 ? trimmed : @"track";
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

    NSString *title = [item respondsToSelector:@selector(title)] ? ([(KyoSCPlayQueueItemAPI *)item title] ?: @"track") : @"track";
    NSString *artist = [item respondsToSelector:@selector(artistName)] ? ([(KyoSCPlayQueueItemAPI *)item artistName] ?: @"") : @"";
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

    KyoSCTranscodingCompat *progressive = nil;
    KyoSCTranscodingCompat *fallback = nil;
    for (KyoSCTranscodingCompat *t in transcodings) {
        if (![t respondsToSelector:@selector(url)]) continue;
        NSURL *u = KyoSCURLFromValue([t url]);
        if (!u) continue;
        if (fallback == nil) fallback = t;
        NSString *protocol = nil;
        NSString *mime = nil;
        if ([t respondsToSelector:@selector(format)]) {
            id f = [t format];
            if (f && [f respondsToSelector:@selector(protocol)]) protocol = KyoSCStringFromValue((KyoSCTranscodingFormatCompat *)f);
            if (f && [f respondsToSelector:@selector(mimeType)]) mime = KyoSCStringFromValue((KyoSCTranscodingFormatCompat *)f);
        }
        BOOL isProgressive = [protocol.lowercaseString containsString:@"progressive"] ||
                             [mime.lowercaseString containsString:@"mpeg"] ||
                             [mime.lowercaseString containsString:@"mp3"];
        BOOL snipped = [t respondsToSelector:@selector(snipped)] && KyoSCBoolFromValue([t snipped]);
        if (isProgressive && !snipped) {
            progressive = t;
            break;
        }
    }

    NSString *ext = @"mp3";
    KyoSCTranscodingCompat *chosen = progressive ?: fallback;
    if (chosen) {
        NSString *mime = nil;
        NSString *protocol = nil;
        if ([chosen respondsToSelector:@selector(format)]) {
            id f = [chosen format];
            if (f && [f respondsToSelector:@selector(mimeType)]) mime = KyoSCStringFromValue((KyoSCTranscodingFormatCompat *)f);
            if (f && [f respondsToSelector:@selector(protocol)]) protocol = KyoSCStringFromValue((KyoSCTranscodingFormatCompat *)f);
        }
        ext = KyoSCDownloadExtensionForMime(mime, protocol);
        NSURL *transcodingURL = KyoSCURLFromValue([chosen url]);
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

    // 2. No transcodings: try streamURL directly.
    NSURL *streamURLValue = KyoSCURLFromValue(KyoSCSafeValue(source, @"streamURL"));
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

/// Fetch a SoundCloud transcoding endpoint; it answers with {"url": "<direct media url>"}.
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
        NSInteger status = [response isKindOfClass:[NSHTTPURLResponse class]] ? [(NSHTTPURLResponse *)response statusCode] : 0;
        if (!direct && (status == 401 || status == 403)) {
            NSURLRequest *authReq = [self transcodingRequestForURL:transcodingURL authorized:YES];
            if (authReq) {
                NSURLSessionDataTask *retry = [self.session dataTaskWithRequest:authReq completionHandler:^(NSData *retryData, NSURLResponse *retryResponse, NSError *retryError) {
                    NSURL *retryDirect = [self directURLFromResponseData:retryData error:retryError];
                    dispatch_async(dispatch_get_main_queue(), ^{
                        if (!retryDirect) {
                            os_log(OS_LOG_DEFAULT, "KyoSC Download: authenticated resolve failed %{public}@", transcodingURL.absoluteString ?: @"");
                        }
                        completion(retryDirect);
                    });
                }];
                self.resolveTask = retry;
                [retry resume];
                return;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!direct) {
                os_log(OS_LOG_DEFAULT, "KyoSC Download: resolve failed (status=%ld %{public}@) %{public}@",
                       (long)status, error.localizedDescription ?: @"no url", transcodingURL.absoluteString ?: @"");
            }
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
    NSString *base = [[KyoSCDownloadSafeComponent(artist) stringByAppendingString:@" - "] stringByAppendingString:KyoSCDownloadSafeComponent(title)];
    if ([base hasPrefix:@" - "]) base = [base substringFromIndex:3];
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
                if (error.code != NSURLErrorCancelled) {
                    self.lastError = error.localizedDescription ?: @"Download failed.";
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
