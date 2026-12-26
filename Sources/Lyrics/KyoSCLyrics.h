// Lyrics data model and source interfaces (Apple Music-style lyrics).
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Preference keys (UserDefaults)
#define KyoSCKeyLyricsProviders           @"kyosc.lyrics.providers"
#define KyoSCKeyLyricsCredit              @"kyosc.lyrics.credit"
#define KyoSCKeyLyricsSimulateWords       @"kyosc.lyrics.simulateWords"
#define KyoSCKeyLyricsTranslationLanguage @"kyosc.lyrics.translationLanguage"
#define KyoSCKeyLyricsPronunciation       @"kyosc.lyrics.pronunciation"
#define KyoSCKeyLyricsTranslation         @"kyosc.lyrics.translation"
#define KyoSCKeyLyricsTextOrder           @"kyosc.lyrics.textOrder"

extern NSNotificationName const KyoSCLyricsTextDidChangeNotification;
extern NSNotificationName const KyoSCLyricsDidUpdateNotification;

typedef NS_ENUM(NSUInteger, KyoSCKaraokeTiming) {
    KyoSCKaraokeTimingWords = 0, // every word or syllable timed by the source
    KyoSCKaraokeTimingLine,      // line start/end; words estimated
    KyoSCKaraokeTimingNone,      // plain text, nothing timed
};

typedef NS_ENUM(NSUInteger, KyoSCKaraokeAlign) {
    KyoSCKaraokeAlignLeading = 0,
    KyoSCKaraokeAlignTrailing,
};

typedef NS_ENUM(NSInteger, KyoSCLyricsText) {
    KyoSCLyricsTextLyrics = 0,
    KyoSCLyricsTextPronunciation,
    KyoSCLyricsTextTranslation,
};

typedef NS_ENUM(NSInteger, KyoSCLyricsStatus) {
    KyoSCLyricsStatusIdle = 0,
    KyoSCLyricsStatusLoading,
    KyoSCLyricsStatusFound,
    KyoSCLyricsStatusMissing,
    KyoSCLyricsStatusInstrumental,
};

@interface KyoSCKaraokeWord : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) NSInteger start;
@property (nonatomic) NSInteger end;
@property (nonatomic) BOOL joined;
@end

@interface KyoSCKaraokeLine : NSObject
@property (nonatomic, copy) NSArray<KyoSCKaraokeWord *> *words;
@property (nonatomic) NSInteger start;
@property (nonatomic) NSInteger end;
@property (nonatomic, copy, nullable) NSString *voice;
@property (nonatomic) KyoSCKaraokeAlign align;
@property (nonatomic) KyoSCKaraokeTiming timing;
@property (nonatomic, strong, nullable) KyoSCKaraokeLine *backing;
@property (nonatomic, strong, nullable) KyoSCKaraokeLine *pronunciation;
@property (nonatomic, copy, nullable) NSString *translation;
@end

// Timing / model helpers (KaraokeTiming.m)
NSString *KyoSCKaraokeLineText(KyoSCKaraokeLine *line);
NSInteger KyoSCKaraokeSungEnd(KyoSCKaraokeLine *line);
NSInteger KyoSCKaraokeLeadLine(NSArray<KyoSCKaraokeLine *> *lines, NSInteger ms);
BOOL KyoSCKaraokeUnspacedScript(NSString *text);
void KyoSCKaraokeAlignVoices(NSArray<KyoSCKaraokeLine *> *lines);
NSArray<KyoSCKaraokeLine *> * _Nullable KyoSCKaraokeEstimatedLines(NSArray<NSNumber *> *starts, NSArray<NSString *> *texts);
NSArray<KyoSCKaraokeLine *> * _Nullable KyoSCKaraokeStaticLines(NSArray<NSString *> *texts);
KyoSCKaraokeTiming KyoSCKaraokeLinesTiming(NSArray<KyoSCKaraokeLine *> * _Nullable lines);

// Lyrics text order & visibility (LyricsText.m)
NSArray<NSNumber *> *KyoSCLyricsTextOrder(void);
void KyoSCSetLyricsTextOrder(NSArray<NSNumber *> *order);
NSString *KyoSCLyricsTextName(KyoSCLyricsText text);
BOOL KyoSCLyricsTextShown(KyoSCLyricsText text);
void KyoSCSetLyricsTextShown(KyoSCLyricsText text, BOOL shown);

// Flags with Chroma defaults
BOOL KyoSCLyricsCreditEnabled(void);
void KyoSCSetLyricsCreditEnabled(BOOL enabled);
BOOL KyoSCLyricsSimulateWordsEnabled(void);
void KyoSCSetLyricsSimulateWordsEnabled(BOOL enabled);

// Lyrics sources & results (LyricsSources.m)
@interface KyoSCLyricsResult : NSObject
@property (nonatomic, copy, nullable) NSString *provider;
@property (nonatomic) BOOL synced;
@property (nonatomic) BOOL wordTimed;
@property (nonatomic, copy, nullable) NSArray<KyoSCKaraokeLine *> *karaokeLines;
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSString *artist;
@property (nonatomic, copy, nullable) NSString *album;
@property (nonatomic) NSInteger seconds;
@property (nonatomic) BOOL instrumental;
@end

@interface KyoSCLyricsQuery : NSObject
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, copy, nullable) NSString *title;
@property (nonatomic, copy, nullable) NSString *artist;
@property (nonatomic, copy, nullable) NSString *album;
@property (nonatomic) NSInteger seconds;
@end

typedef void (^KyoSCLyricsAsk)(KyoSCLyricsQuery *query, void (^done)(KyoSCLyricsResult * _Nullable result));

@interface KyoSCLyricsProvider : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, copy) KyoSCLyricsAsk ask;
@end

NSArray<KyoSCLyricsProvider *> *KyoSCLyricsAllProviders(void);
KyoSCLyricsProvider * _Nullable KyoSCLyricsProviderFor(NSString *key);
NSArray<NSString *> *KyoSCLyricsOrder(void);
void KyoSCLyricsSetOrder(NSArray<NSString *> *keys);
BOOL KyoSCLyricsProviderEnabled(NSString *key);
void KyoSCLyricsSetProviderEnabled(NSString *key, BOOL enabled);

// Translation languages
NSArray<NSString *> *KyoSCLyricsTranslationLanguages(void);
NSArray<NSString *> *KyoSCLyricsTranslationLanguageNames(void);
NSString * _Nullable KyoSCLyricsTranslationLanguage(void);

// Fetching & cache
void KyoSCLyricsFetch(KyoSCLyricsQuery *query, void (^ _Nullable done)(KyoSCLyricsResult * _Nullable result));
void KyoSCLyricsPrefetchCurrent(void);
void KyoSCLyricsReloadCurrent(void);
NSArray<KyoSCKaraokeLine *> * _Nullable KyoSCKaraokeLinesForTrack(NSString * _Nullable trackKey);
NSString * _Nullable KyoSCLyricsCreditFor(NSString * _Nullable trackKey);
KyoSCLyricsStatus KyoSCLyricsStatusFor(NSString * _Nullable trackKey);
void KyoSCLyricsClearCacheForTrack(NSString * _Nullable trackKey);

// TTML parser (SGTTML.m)
NSArray<KyoSCKaraokeLine *> * _Nullable KyoSCTTMLParseLines(NSString * _Nullable xml);

// Shared HTTP helpers used by providers
NSURL * _Nullable KyoSCLyricsURL(NSString *base, NSDictionary<NSString *, NSString *> *query);
void KyoSCLyricsGetJSON(NSURL * _Nullable url, NSDictionary<NSString *, NSString *> * _Nullable headers, void (^done)(id _Nullable root));
void KyoSCLyricsGetText(NSURL * _Nullable url, void (^done)(NSString * _Nullable text));
void KyoSCLyricsNoteReply(NSURLResponse * _Nullable response, NSError * _Nullable error);
BOOL KyoSCLyricsReplyFailed(NSURLResponse * _Nullable response, NSError * _Nullable error);

// All 5 Chroma providers
extern KyoSCLyricsAsk KyoSCBiniLyricsAsk;
extern KyoSCLyricsAsk KyoSCMusixmatchAsk;
extern KyoSCLyricsAsk KyoSCUnisonAsk;
extern KyoSCLyricsAsk KyoSCNetEaseAsk;
extern KyoSCLyricsAsk KyoSCLrcLibAsk;

NS_ASSUME_NONNULL_END
