#import <UIKit/UIKit.h>
#import "AxsLiquidGlass26Config.h"
#import "AxsLiquidGlass26Private.h"
#import "AxsLiquidGlass26LiquidView.h"
#import "AxsLiquidGlass26Shaders.h"

static inline AxsLiquidGlass26Config *axs_liquidglass26_config(void) {
    return [AxsLiquidGlass26Config axs_liquidglass26_shared];
}

// Injected into com.apple.springboard and com.apple.controlcenter (see
// AxsLiquidGlass26.plist); iOS 17+ hosts the Control Center UI outside
// SpringBoard. Third-party apps are never injected.
//
// Hook targets follow the reference project (LiquidGlass27): glass lives on
// CONTAINER views — dock platters, folder backgrounds, CC module containers —
// plus per-icon sheets on the home grid.
%hook SpringBoard
- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    // Snapshot only; never write default preferences.
    (void)axs_liquidglass26_config();
}
%end

%hook SBIconView
- (void)layoutSubviews {
    %orig;
    AxsLiquidGlass26Config *config = axs_liquidglass26_config();
    if (![config axs_liquidglass26_isEnabled]
        || ![config axs_liquidglass26_boolForKey:@"iconGlass" defaultValue:YES]
        || [self axs_liquidglass26_isInsideDockView]) {
        // Dock icons: the dock platter carries its own bar-level sheet; a
        // per-icon sheet there is cell-sized (includes inter-icon spacing)
        // and showed up as overlapping blobs on the dark dock bar.
        [self axs_liquidglass26_removeLiquidGlass];
        [self axs_liquidglass26_resetIconTranslucency];
        return;
    }
    CGFloat radius = fmin(28.0, MIN(self.bounds.size.width, self.bounds.size.height) * 0.28);
    [self axs_liquidglass26_installLiquidGlassWithCornerRadius:radius
                                                     intensity:[config axs_liquidglass26_intensity]
                                                           tint:[config axs_liquidglass26_tintStrength]
                                                       specular:[config axs_liquidglass26_specularStrength]];
    // Wallpaper-through-icon translucency: the core "this is glass" cue.
    // Alpha-only, zero GPU cost.
    [self axs_liquidglass26_applyIconTranslucency:MIN(1.0, [config axs_liquidglass26_iconTranslucency]
                                                          * [config axs_liquidglass26_intensity])];
}
%end

%hook SBIconGridView
- (void)layoutSubviews {
    %orig;
    // Dock only: class name contains "Dock" (SBIconDockView / SBDockView).
    if ([NSStringFromClass([self class]) rangeOfString:@"Dock"].location == NSNotFound) return;
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"dockGlass" defaultValue:YES radius:24.0];
}
%end

%hook SBDockView
- (void)layoutSubviews {
    %orig;
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"dockGlass" defaultValue:YES radius:24.0];
}
%end

%hook SBFloatingDockPlatterView
- (void)layoutSubviews {
    %orig;
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"dockGlass" defaultValue:YES radius:24.0];
}
%end

%hook SBFolderBackgroundView
- (void)layoutSubviews {
    %orig;
    // Folder page panel: the App-Library-style glass rectangle.
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"folderGlass" defaultValue:YES radius:32.0];
}
%end

%hook CCUIControlCenterModuleView
- (void)layoutSubviews {
    %orig;
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"controlCenterGlass" defaultValue:NO radius:20.0];
}
%end

%hook CCUIContentModuleContainerView
- (void)layoutSubviews {
    %orig;
    [self axs_liquidglass26_applyContainerGlassWithFlag:@"controlCenterGlass" defaultValue:NO radius:20.0];
}
%end

%ctor {
    @autoreleasepool {
        [axs_liquidglass26_config() axs_liquidglass26_reload];
        // Pre-compile the MSL library off the main thread so the first glass
        // panel install does not pay the compile cost (fallback stays active
        // until it is ready).
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @autoreleasepool {
                (void)AxsLiquidGlass26MetalLibrary();
            }
        });
    }
}