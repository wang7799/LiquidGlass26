#pragma once

#import <Foundation/Foundation.h>

// Self-contained path helpers: no external rootless.h/roothide.h dependency.
// THEOS_PACKAGE_SCHEME_ROOTHIDE is defined by our Makefiles when building
// with THEOS_PACKAGE_SCHEME=roothide (the toolchain does not define it).

static inline NSString *axs_liquidglass26_preferencesPath(void) {
    NSString *path = @"/var/mobile/Library/Preferences/com.axs.liquidglass26.plist";
#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
    // RootHide keeps the jailbreak root at /var/jb; map user data paths.
    return [NSString stringWithFormat:@"/var/jb%@", path];
#else
    // Rootless (Dopamine-style): mobile user preferences live at the real path.
    return path;
#endif
}