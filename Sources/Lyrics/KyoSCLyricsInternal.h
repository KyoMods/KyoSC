#import "KyoSCLyrics.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSMutableURLRequest *KyoSCLyricsMakeRequest(NSURL *url, NSDictionary<NSString *, NSString *> * _Nullable headers, NSTimeInterval timeout);
FOUNDATION_EXPORT void KyoSCLyricsSendRequest(NSURLRequest *request, void (^done)(NSData * _Nullable body));

NS_ASSUME_NONNULL_END
