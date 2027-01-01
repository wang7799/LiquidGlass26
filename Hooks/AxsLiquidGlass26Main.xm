#import <UIKit/UIKit.h>
#import "AxsLiquidGlass26Config.h"
#import "AxsLiquidGlass26Private.h"
#import "AxsLiquidGlass26LiquidView.h"

static inline BOOL axs_liquidglass26_enabled(void) {
    return [[AxsLiquidGlass26Config axs_liquidglass26_shared] axs_liquidglass26_isEnabled];
}
static inline CGFloat axs_liquidglass26_intensity(void) {
    return [[AxsLiquidGlass26Config axs_liquidglass26_shared] axs_liquidglass26_intensity];
}
static inline BOOL axs_liquidglass26_flag(NSString *key, BOOL fallback) {
    return [[AxsLiquidGlass26Config axs_liquidglass26_shared]
            axs_liquidglass26_boolForKey:key defaultValue:fallback];
}

// SpringBoard only (see AxsLiquidGlass26.plist). Third-party apps are not
// injected: global UIKit hooks there are unsafe. This covers Home Screen,
// Dock, folders, widgets and Control Center inside SpringBoard.
%hook SpringBoard
- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    // Overlays are (re)applied from layoutSubviews once enabled.
    (void)axs_liquidglass26_enabled();
}
%end

%hook SBIconView
- (void)layoutSubviews {
    %orig;
    if (!axs_liquidglass26_enabled() || !axs_liquidglass26_flag(@"iconGlass", YES)) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    // Dock icons: the dock bar carries its own bar-level sheet (SBIconGridView
    // hook below). A per-icon sheet there is cell-sized — it includes the
    // inter-icon spacing — so on the dark dock bar it showed up as overlapping
    // translucent blobs (seen in user screenshot). Skip per-icon sheets there.
    if ([self axs_liquidglass26_isInsideDockView]) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    CGFloat radius = fmin(28.0, MIN(self.bounds.size.width, self.bounds.size.height) * 0.28);
    [self axs_liquidglass26_installLiquidGlassWithCornerRadius:radius
                                                    intensity:axs_liquidglass26_intensity()];
}
%end

%hook SBIconGridView
- (void)layoutSubviews {
    %orig;
    // Dock only: class name contains "Dock" (SBIconDockView / SBDockView).
    BOOL isDock = [NSStringFromClass([self class]) rangeOfString:@"Dock"].location != NSNotFound;
    if (!isDock || !axs_liquidglass26_enabled() || !axs_liquidglass26_flag(@"dockGlass", YES)) {
        if (isDock) [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    [self axs_liquidglass26_installLiquidGlassWithCornerRadius:24.0
                                                    intensity:axs_liquidglass26_intensity()];
}
%end

%hook CCUIControlCenterModuleView
- (void)layoutSubviews {
    %orig;
    if (!axs_liquidglass26_enabled() || !axs_liquidglass26_flag(@"controlCenterGlass", NO)) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    [self axs_liquidglass26_installLiquidGlassWithCornerRadius:20.0
                                                    intensity:axs_liquidglass26_intensity()];
}
%end

%ctor {
    @autoreleasepool {
        // Snapshot only; never write default preferences.
        [AxsLiquidGlass26Config axs_liquidglass26_shared];
    }
}
