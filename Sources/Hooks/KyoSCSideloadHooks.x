%config(generator=internal);

#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#import "KyoSCHooks.h"
#import "KyoSCSoundCloudPrivate.h"

static const char *KyoSCAppIdentifierUTF8(void) {
    static const char *cached = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *provPath = [[NSBundle mainBundle] pathForResource:@"embedded" ofType:@"mobileprovision"];
        NSData *provData = provPath ? [NSData dataWithContentsOfFile:provPath] : nil;
        if (!provData) {
            return;
        }
        NSData *startTag = [@"<plist" dataUsingEncoding:NSUTF8StringEncoding];
        NSData *endTag = [@"</plist>" dataUsingEncoding:NSUTF8StringEncoding];
        NSRange startRange = [provData rangeOfData:startTag options:0 range:NSMakeRange(0, provData.length)];
        if (startRange.location == NSNotFound) {
            return;
        }
        NSRange searchRange = NSMakeRange(startRange.location, provData.length - startRange.location);
        NSRange endRange = [provData rangeOfData:endTag options:0 range:searchRange];
        if (endRange.location == NSNotFound) {
            return;
        }
        NSUInteger plistLen = (endRange.location + endRange.length) - startRange.location;
        NSData *plistData = [provData subdataWithRange:NSMakeRange(startRange.location, plistLen)];
        NSDictionary *plist = [NSPropertyListSerialization propertyListWithData:plistData options:NSPropertyListImmutable format:NULL error:nil];
        if (![plist isKindOfClass:[NSDictionary class]]) {
            return;
        }
        NSDictionary *entitlements = plist[@"Entitlements"];
        NSString *appID = [entitlements isKindOfClass:[NSDictionary class]] ? entitlements[@"application-identifier"] : nil;
        if ([appID isKindOfClass:[NSString class]] && appID.length > 15 && appID.length < 200) {
            cached = strdup(appID.UTF8String);
        }
    });
    return cached;
}

static __weak id gKyoSCKeychainInstance = nil;

void *KyoSCSharedKeychainInstance(void) {
    return (__bridge void *)gKyoSCKeychainInstance;
}

static void KyoSCRemapSCKeychainGroup(id keychain) {
    if (!keychain) {
        return;
    }
    gKyoSCKeychainInstance = keychain;
    static const char *kOriginalGroup = "group.com.soundcloud.ios";
    const char *appID = KyoSCAppIdentifierUTF8();
    if (!appID) {
        return;
    }
    Class cls = object_getClass(keychain);
    Ivar ivar = class_getInstanceVariable(cls, "keychainGroup");
    if (!ivar) {
        return;
    }
    uint64_t *slot = (uint64_t *)((uint8_t *)(__bridge void *)keychain + ivar_getOffset(ivar));
    uint64_t w0 = slot[0];
    uint64_t w1 = slot[1];
    // Already remapped to this process's own application-identifier.
    uint64_t expectedW0 = 0xD000000000000000ULL | (uint64_t)strlen(appID);
    uint64_t expectedW1 = 0x8000000000000000ULL | ((uintptr_t)appID - 32);
    if (w0 == expectedW0 && w1 == expectedW1) {
        return;
    }
    // Only replace the vendor's non-small UTF-8 string "group.com.soundcloud.ios".
    BOOL matchesVendor = NO;
    size_t len = (size_t)(w0 & 0x0000FFFFFFFFFFFFULL);
    if ((w0 >> 48) == 0xD000 && len == strlen(kOriginalGroup) && (w1 & 0x8000000000000000ULL)) {
        const char *strPtr = (const char *)((w1 & 0x7FFFFFFFFFFFFFFFULL) + 32);
        if (memcmp(strPtr, kOriginalGroup, len) == 0) {
            matchesVendor = YES;
        }
    }
    if (!matchesVendor) {
        os_log(OS_LOG_DEFAULT, "KyoSC keychainGroup unchanged (w0=0x%llx, len=%lu)", (unsigned long long)w0, (unsigned long)len);
        return;
    }
    // Point Swift.String to this app's own entitled application-identifier (immortal UTF-8 storage).
    slot[0] = expectedW0;
    slot[1] = expectedW1;
    os_log(OS_LOG_DEFAULT, "KyoSC remapped keychainGroup to %{public}s", appID);
    // Clear any lazily cached query dictionaries so they rebuild with the updated group.
    static const char *const kQueryIvars[] = {
        "$__lazy_storage_$_genericPasswordQueryBase",
        "$__lazy_storage_$_credentialsQuery",
        "$__lazy_storage_$_itemsQuery",
        "$__lazy_storage_$_refreshTokenQuery",
        "$__lazy_storage_$_tokenExpirationQuery",
        "$__lazy_storage_$_deviceIdQuery",
        "$__lazy_storage_$_appleUserIdQuery",
        "$__lazy_storage_$_cryptoIVQuery",
        "$__lazy_storage_$_cryptoKeyLegacyFindQuery",
        "$__lazy_storage_$_cryptoKeyFindQuery",
        "$__lazy_storage_$_cryptoKeyUpdateQuery",
    };
    for (size_t i = 0; i < sizeof(kQueryIvars) / sizeof(kQueryIvars[0]); i++) {
        Ivar qIvar = class_getInstanceVariable(cls, kQueryIvars[i]);
        if (!qIvar) {
            continue;
        }
        ptrdiff_t qOff = ivar_getOffset(qIvar);
        uint8_t *base = (uint8_t *)(__bridge void *)keychain + qOff;
        void **ptr = (void **)base;
        if (*ptr) {
            *ptr = NULL;
        }
    }
}

#pragma mark - Sideload App Group container fallback

%group AppGroupFallbackHooks
%hook NSFileManager

- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)groupIdentifier {
    NSURL *url = %orig;
    if (url || !groupIdentifier.length) {
        return url;
    }
    if (![groupIdentifier hasPrefix:@"group.com.soundcloud"] ||
        [groupIdentifier containsString:@"/"] ||
        [groupIdentifier containsString:@".."]) {
        return nil;
    }
    NSURL *appSupport = [[self URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
    if (!appSupport) {
        return nil;
    }
    NSURL *fallback = [[appSupport URLByAppendingPathComponent:@"KyoSCAppGroups" isDirectory:YES]
                       URLByAppendingPathComponent:groupIdentifier isDirectory:YES];
    NSError *error = nil;
    if (![self createDirectoryAtURL:fallback withIntermediateDirectories:YES attributes:nil error:&error]) {
        os_log(OS_LOG_DEFAULT, "KyoSC failed to create App Group fallback dir for %{public}@: %{public}@", groupIdentifier, error);
        return nil;
    }
    return fallback;
}

%end
%end

%group CoreDataStoreFallbackHooks
%hook NSPersistentStoreCoordinator

- (NSPersistentStore *)addPersistentStoreWithType:(NSString *)storeType
                                    configuration:(NSString *)configuration
                                              URL:(NSURL *)storeURL
                                          options:(NSDictionary *)options
                                            error:(NSError **)error {
    NSString *path = storeURL.path;
    if (path && [path containsString:@"/KyoSCAppGroups/group.com.soundcloud.ios/"]) {
        // When re-signed with a different bundle ID, SCData misidentifies the main app
        // as an extension and opens store.sqlite read-only without automatic migration.
        NSMutableDictionary *mutableOptions = options ? [options mutableCopy] : [NSMutableDictionary dictionary];
        mutableOptions[NSReadOnlyPersistentStoreOption] = @NO;
        mutableOptions[NSMigratePersistentStoresAutomaticallyOption] = @YES;
        mutableOptions[NSInferMappingModelAutomaticallyOption] = @YES;
        return %orig(storeType, configuration, storeURL, mutableOptions, error);
    }
    return %orig;
}

%end
%end

%group SCKeychainGroupHooks
%hook KeyMinister

- (id)initWithKeychain:(id)keychain {
    KyoSCRemapSCKeychainGroup(keychain);
    return %orig;
}

- (id)initWithKeychain:(id)keychain crypto:(id)crypto cryptoHelper:(id)cryptoHelper {
    KyoSCRemapSCKeychainGroup(keychain);
    return %orig;
}

%end

%hook _TtC12SCFoundation8Keychain

- (BOOL)hasCredential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)credential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithCredentials:(id)credentials error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)deleteCredentialsAndReturnError:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)refreshToken {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithRefreshToken:(id)token error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)tokenExpirationDate {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithTokenExpirationDate:(id)date error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)deviceId {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)deleteDeviceIdAndReturnError:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithDeviceIdentifier:(id)identifier error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)cryptoKey {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (BOOL)storeWithCryptoKey:(id)key error:(NSError **)error {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)cryptoIV {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (void)setCryptoIV:(id)iv {
    KyoSCRemapSCKeychainGroup(self);
    %orig;
}

- (id)appleUserId {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racCredential {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racCryptoKey {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racStoreWithCredentials:(id)credentials {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

- (id)racStoreWithCryptoKey:(id)key {
    KyoSCRemapSCKeychainGroup(self);
    return %orig;
}

%end
%end

void KyoSCInitSideloadHooks(void) {
    NSUInteger installed = 0;
    if (objc_getClass("NSFileManager")) { %init(AppGroupFallbackHooks); installed++; }
    if (objc_getClass("NSPersistentStoreCoordinator")) { %init(CoreDataStoreFallbackHooks); installed++; }
    if (objc_getClass("KeyMinister") && objc_getClass("_TtC12SCFoundation8Keychain")) { %init(SCKeychainGroupHooks); installed++; }
    os_log(OS_LOG_DEFAULT, "KyoSC sideload hooks initialized (installed=%{public}lu)", (unsigned long)installed);
}

void KyoSCInitFeatureHooks(void) {
    KyoSCInitSideloadHooks();
    KyoSCInitAdBlockHooks();
    KyoSCInitUpsellHooks();
}
