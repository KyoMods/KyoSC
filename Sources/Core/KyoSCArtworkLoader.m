#import "KyoSCGlass.h"
#import "KyoSCPlaybackPrivate.h"
#import <math.h>

#pragma mark - KyoSCArtworkPalette & KyoSCArtworkLoader (dominant color extraction)

static const size_t kPaletteSample = 64;
static const CGFloat kFlowLuminanceMin = 0.05;
static const CGFloat kFlowLuminanceMax = 0.17;
static const CGFloat kFlowContrastMax = 0.09;
static const CGFloat kFlowSaturationLift = 1.35;
static const CGFloat kFlowSaturationMax = 0.90;
static const CGFloat kFlowMaxLift = 6.5;

static CGFloat KyoSCToLinear(CGFloat c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

static CGFloat KyoSCToEncoded(CGFloat c) {
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

static BOOL KyoSCDominantInRegion(const uint8_t *px, size_t x0, size_t y0, size_t x1, size_t y1, CGFloat out[3]) {
    enum { kBins = 512 };
    double sums[kBins][3];
    double scores[kBins];
    size_t counts[kBins];
    memset(sums, 0, sizeof(sums));
    memset(scores, 0, sizeof(scores));
    memset(counts, 0, sizeof(counts));

    for (size_t i = 0; px && i < kPaletteSample * kPaletteSample; i++) {
        size_t x = i % kPaletteSample;
        size_t y = i / kPaletteSample;
        if (x < x0 || x >= x1 || y < y0 || y >= y1) continue;
        const uint8_t *p = px + i * 4;
        if (p[3] < 128) continue;
        int bin = ((p[0] >> 5) << 6) | ((p[1] >> 5) << 3) | (p[2] >> 5);
        CGFloat high = MAX(p[0], MAX(p[1], p[2])) / 255.0;
        CGFloat low = MIN(p[0], MIN(p[1], p[2])) / 255.0;
        CGFloat sat = high > 0.0 ? (high - low) / high : 0.0;
        scores[bin] += (0.25 + sat) * (high < 0.12 ? 0.3 : 1.0) * (low > 0.88 ? 0.3 : 1.0);
        counts[bin]++;
        sums[bin][0] += KyoSCToLinear(p[0] / 255.0);
        sums[bin][1] += KyoSCToLinear(p[1] / 255.0);
        sums[bin][2] += KyoSCToLinear(p[2] / 255.0);
    }

    int best = 0;
    for (int i = 1; i < kBins; i++) {
        if (scores[i] > scores[best]) best = i;
    }
    if (!counts[best]) return NO;
    for (int k = 0; k < 3; k++) {
        out[k] = sums[best][k] / (double)counts[best];
    }
    return YES;
}

static UIColor *KyoSCFlowColorForLinear(const CGFloat linear[3], CGFloat ceiling) {
    CGFloat r = KyoSCToEncoded(linear[0]);
    CGFloat g = KyoSCToEncoded(linear[1]);
    CGFloat b = KyoSCToEncoded(linear[2]);
    CGFloat h = 0, s = 0, v = 0, a = 1;
    [[UIColor colorWithRed:r green:g blue:b alpha:1.0] getHue:&h saturation:&s brightness:&v alpha:&a];
    [[UIColor colorWithHue:h saturation:MIN(kFlowSaturationMax, MAX(s, s * kFlowSaturationLift)) brightness:v alpha:1.0] getRed:&r green:&g blue:&b alpha:&a];
    CGFloat lr = KyoSCToLinear(r);
    CGFloat lg = KyoSCToLinear(g);
    CGFloat lb = KyoSCToLinear(b);
    CGFloat lum = 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
    CGFloat k = 1.0;
    if (lum > ceiling) {
        k = ceiling / lum;
    } else if (lum > 0.0 && lum < kFlowLuminanceMin) {
        k = MIN(kFlowMaxLift, kFlowLuminanceMin / lum);
    }
    return [UIColor colorWithRed:KyoSCToEncoded(MIN(1.0, lr * k))
                           green:KyoSCToEncoded(MIN(1.0, lg * k))
                            blue:KyoSCToEncoded(MIN(1.0, lb * k))
                           alpha:1.0];
}

@implementation KyoSCArtworkPalette
@end

@interface KyoSCArtworkLoader ()
@property (nonatomic, strong) NSCache<NSURL *, UIImage *> *imageCache;
@property (nonatomic, strong) NSCache<NSURL *, KyoSCArtworkPalette *> *paletteCache;
@property (nonatomic, strong) NSMutableDictionary<NSURL *, NSMutableArray<void (^)(UIImage *, KyoSCArtworkPalette *)> *> *pending;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) dispatch_queue_t paletteQueue;
@end

@implementation KyoSCArtworkLoader

+ (instancetype)sharedLoader {
    static KyoSCArtworkLoader *loader = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        loader = [[KyoSCArtworkLoader alloc] init];
    });
    return loader;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _imageCache = [[NSCache alloc] init];
        _imageCache.countLimit = 64;
        _paletteCache = [[NSCache alloc] init];
        _paletteCache.countLimit = 64;
        _pending = [NSMutableDictionary dictionary];
        _paletteQueue = dispatch_queue_create("kyosc.glass.palette", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        config.requestCachePolicy = NSURLRequestReturnCacheDataElseLoad;
        _session = [NSURLSession sessionWithConfiguration:config];
    }
    return self;
}

- (nullable NSURL *)artworkURLForItem:(nullable id)item {
    if (!item) return nil;
    if ([item respondsToSelector:@selector(imageUrlTemplate)]) {
        NSString *tmpl = [(KyoSCPlayQueueItemAPI *)item imageUrlTemplate];
        if ([tmpl isKindOfClass:[NSString class]] && tmpl.length > 0) {
            NSString *resolved = [tmpl stringByReplacingOccurrencesOfString:@"{size}" withString:@"t500x500"];
            NSURL *url = [NSURL URLWithString:resolved];
            if (url) return url;
        }
    }
    if ([item respondsToSelector:@selector(artworkURL)]) {
        NSURL *url = [(KyoSCPlayQueueItemAPI *)item artworkURL];
        if ([url isKindOfClass:[NSURL class]]) {
            NSString *str = url.absoluteString;
            if ([str containsString:@"-large."]) {
                str = [str stringByReplacingOccurrencesOfString:@"-large." withString:@"-t500x500."];
            } else if ([str containsString:@"-t120x120."]) {
                str = [str stringByReplacingOccurrencesOfString:@"-t120x120." withString:@"-t500x500."];
            }
            return [NSURL URLWithString:str] ?: url;
        }
    }
    return nil;
}

- (nullable UIImage *)cachedImageForURL:(NSURL *)url {
    return url ? [self.imageCache objectForKey:url] : nil;
}

- (nullable KyoSCArtworkPalette *)cachedPaletteForURL:(NSURL *)url {
    return url ? [self.paletteCache objectForKey:url] : nil;
}

- (void)loadImageForURL:(NSURL *)url completion:(void (^)(UIImage * _Nullable, KyoSCArtworkPalette * _Nullable))completion {
    if (!url) {
        if (completion) completion(nil, nil);
        return;
    }
    UIImage *cached = [self.imageCache objectForKey:url];
    if (cached) {
        KyoSCArtworkPalette *palette = [self.paletteCache objectForKey:url];
        if (palette) {
            if (completion) completion(cached, palette);
            return;
        }
        dispatch_async(self.paletteQueue, ^{
            KyoSCArtworkPalette *computed = [self paletteForImage:cached];
            [self.paletteCache setObject:computed forKey:url];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(cached, computed);
            });
        });
        return;
    }
    @synchronized(self.pending) {
        NSMutableArray *list = self.pending[url];
        if (list) {
            if (completion) [list addObject:[completion copy]];
            return;
        }
        list = [NSMutableArray array];
        if (completion) [list addObject:[completion copy]];
        self.pending[url] = list;
    }
    NSURLSessionDataTask *task = [self.session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = (!error && data.length > 0) ? [UIImage imageWithData:data] : nil;
        KyoSCArtworkPalette *palette = nil;
        if (image) {
            palette = [self paletteForImage:image];
            [self.imageCache setObject:image forKey:url];
            [self.paletteCache setObject:palette forKey:url];
        }
        NSArray *callbacks = nil;
        @synchronized(self.pending) {
            callbacks = [self.pending[url] copy];
            [self.pending removeObjectForKey:url];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            for (void (^cb)(UIImage *, KyoSCArtworkPalette *) in callbacks) {
                cb(image, palette);
            }
        });
    }];
    [task resume];
}

- (KyoSCArtworkPalette *)paletteForImage:(UIImage *)image {
    KyoSCArtworkPalette *palette = [[KyoSCArtworkPalette alloc] init];
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, kPaletteSample, kPaletteSample, 8, kPaletteSample * 4, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);

    UIColor *fallbackMain = [UIColor colorWithRed:0.18 green:0.15 blue:0.14 alpha:1.0];
    UIColor *fallbackDark = [UIColor colorWithRed:0.08 green:0.08 blue:0.09 alpha:1.0];

    if (!ctx || !image.CGImage) {
        if (ctx) CGContextRelease(ctx);
        palette.primaryColor = KyoSCAccentColor();
        palette.secondaryColor = fallbackDark;
        palette.flowColors = @[fallbackMain, fallbackDark, fallbackMain, fallbackDark, fallbackMain];
        return palette;
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, kPaletteSample, kPaletteSample), image.CGImage);
    const uint8_t *px = (const uint8_t *)CGBitmapContextGetData(ctx);

    CGFloat ceiling = UIAccessibilityDarkerSystemColorsEnabled() ? kFlowContrastMax : kFlowLuminanceMax;
    size_t half = kPaletteSample / 2;
    size_t regions[5][4] = {
        {0,    0,    half,           half},
        {half, 0,    kPaletteSample, half},
        {0,    half, half,           kPaletteSample},
        {half, half, kPaletteSample, kPaletteSample},
        {0,    0,    kPaletteSample, kPaletteSample}
    };
    NSMutableArray<UIColor *> *flowColors = [NSMutableArray arrayWithCapacity:5];
    CGFloat linear[3];
    for (int i = 0; i < 5; i++) {
        if (KyoSCDominantInRegion(px, regions[i][0], regions[i][1], regions[i][2], regions[i][3], linear)) {
            [flowColors addObject:KyoSCFlowColorForLinear(linear, ceiling)];
        } else {
            [flowColors addObject:fallbackMain];
        }
    }
    // Derive a vibrant accent color from the whole artwork for the mini-player progress bar.
    UIColor *accent = KyoSCAccentColor();
    if (KyoSCDominantInRegion(px, 0, 0, kPaletteSample, kPaletteSample, linear)) {
        CGFloat r = KyoSCToEncoded(linear[0]);
        CGFloat g = KyoSCToEncoded(linear[1]);
        CGFloat b = KyoSCToEncoded(linear[2]);
        CGFloat h = 0, s = 0, v = 0, a = 1;
        [[UIColor colorWithRed:r green:g blue:b alpha:1.0] getHue:&h saturation:&s brightness:&v alpha:&a];
        if (s > 0.12) {
            accent = [UIColor colorWithHue:h saturation:MAX(0.55, MIN(0.95, s * 1.2)) brightness:MAX(0.72, MIN(1.0, v * 1.25)) alpha:1.0];
        } else {
            accent = [UIColor colorWithWhite:0.92 alpha:1.0];
        }
    }
    CGContextRelease(ctx);

    palette.flowColors = flowColors;
    palette.primaryColor = accent;
    palette.secondaryColor = flowColors[4];
    return palette;
}

@end

