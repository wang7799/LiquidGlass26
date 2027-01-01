#pragma once
#import <UIKit/UIKit.h>
#import "AxsLiquidGlass26GlassView.h"

// Installs / updates / removes a liquid-glass overlay on a host view's
// content. The overlay never takes touch and is reused (no per-layout alloc).
@interface UIView (AxsLiquidGlass26Liquid)
- (AxsLiquidGlass26GlassView *)axs_liquidglass26_liquidOverlay;
- (void)axs_liquidglass26_installLiquidGlassWithCornerRadius:(CGFloat)cornerRadius
                                                  intensity:(CGFloat)intensity
                                                       tint:(CGFloat)tintStrength
                                                   specular:(CGFloat)specularStrength;
- (void)axs_liquidglass26_removeLiquidGlass;
// YES when a superview (up to 8 levels) has "Dock" in its class name. The
// dock bar carries its own bar-level sheet; a per-icon sheet there would be
// cell-sized (includes inter-icon spacing) and overlap neighbours as blobs.
- (BOOL)axs_liquidglass26_isInsideDockView;
// Container helper for the dock / folder / CC hooks: reads the named flag
// from the config snapshot and installs or removes the sheet in one call.
- (void)axs_liquidglass26_applyContainerGlassWithFlag:(NSString *)flag
                                         defaultValue:(BOOL)defaultValue
                                               radius:(CGFloat)radius;
// Wallpaper-through-icon translucency (the core glass cue, alpha only).
// amount 0..1; change-detected, system-owned alphas are never touched.
- (void)axs_liquidglass26_applyIconTranslucency:(CGFloat)amount;
- (void)axs_liquidglass26_resetIconTranslucency;
@end