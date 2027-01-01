#pragma once

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

static NSString * const AxsLiquidGlass26PreferencesDomain = @"com.axs.liquidglass26";
static NSString * const AxsLiquidGlass26PreferencesChanged = @"com.axs.liquidglass26.preferences-changed";

// Persistence goes through NSUserDefaults/cfprefsd only. cfprefsd places the
// plist correctly for the current process context, so this works on both
// rootless (Dopamine) and RootHide namespaces. Hardcoded absolute paths are
// wrong here: inside the RootHide namespace a /var/jb prefix resolves twice
// (real /var/jb/var/jb/...) and the write fails with EPERM, which surfaced as
// the "设置未保存" alert. The suite domain com.axs.liquidglass26 maps to the
// very same <home>/Library/Preferences/com.axs.liquidglass26.plist file that
// older builds wrote directly, so cfprefsd picks up legacy files on first
// query and upgrades stay seamless.
static inline NSDictionary *axs_liquidglass26_readPreferences(void) {
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:AxsLiquidGlass26PreferencesDomain];
    NSDictionary *values = [defaults persistentDomainForName:AxsLiquidGlass26PreferencesDomain];
    if ([values isKindOfClass:[NSDictionary class]]) {
        return values;
    }
    return @{};
}

// The PreferenceBundle is the only caller allowed to write.
static inline BOOL axs_liquidglass26_writePreference(NSString *key, id value, NSError **error) {
    if (key.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:AxsLiquidGlass26PreferencesDomain code:1
                                                        userInfo:@{NSLocalizedDescriptionKey: @"Invalid preference key"}];
        }
        return NO;
    }
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:AxsLiquidGlass26PreferencesDomain];
    NSDictionary *existing = [defaults persistentDomainForName:AxsLiquidGlass26PreferencesDomain];
    NSMutableDictionary *values = [existing isKindOfClass:[NSDictionary class]] ? [existing mutableCopy]
                                                                                : [NSMutableDictionary dictionary];
    if (value) values[key] = value;
    else [values removeObjectForKey:key];
    // Mirror the whole snapshot so cfprefsd cannot flush stale unrelated keys.
    [defaults setPersistentDomain:values forName:AxsLiquidGlass26PreferencesDomain];
    [defaults synchronize];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)AxsLiquidGlass26PreferencesChanged, NULL, NULL, true);
    return YES;
}