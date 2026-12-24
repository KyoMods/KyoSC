%config(generator=internal);

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>
#import "KyoSCHooks.h"
#import "KyoSCGlassUI.h"
#import "KyoSCChromaTheme.h"

%ctor {
    @autoreleasepool {
        NSBundle *bundle = [NSBundle mainBundle];
        NSString *bundleID = bundle.bundleIdentifier ?: @"unknown";
        NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
        os_log(OS_LOG_DEFAULT, "KyoSC loaded (%{public}@ %{public}@)", bundleID, version);
        KyoSCInitFeatureHooks();
        KyoSCInitChromaTheme();
        KyoSCInitGlassUI();
    }
}
