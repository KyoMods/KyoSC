#import <Foundation/Foundation.h>

FOUNDATION_EXPORT void KyoSCInitFeatureHooks(void);
FOUNDATION_EXPORT void KyoSCInitSideloadHooks(void);
FOUNDATION_EXPORT void KyoSCInitAdBlockHooks(void);
FOUNDATION_EXPORT void KyoSCInitUpsellHooks(void);

// Returns the most recently seen SCFoundation.Keychain instance (weak, may be NULL).
FOUNDATION_EXPORT void *KyoSCSharedKeychainInstance(void);
