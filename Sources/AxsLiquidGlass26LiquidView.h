#pragma once
#import <UIKit/UIKit.h>
#import "AxsLiquidGlass26GlassView.h"

// Installs / updates / removes a liquid-glass overlay behind a host view's
// subviews. The overlay never takes touch and is reused (no per-layout alloc).
@interface UIView (AxsLiquidGlass26Liquid)
- (AxsLiquidGlass26GlassView *)axs_liquidglass26_liquidOverlay;
- (void)axs_liquidglass26_installLiquidGlassWithCornerRadius:(CGFloat)cornerRadius
                                                  intensity:(CGFloat)intensity;
- (void)axs_liquidglass26_removeLiquidGlass;
// YES when a superview (up to 8 levels) has "Dock" in its class name. The
// dock bar carries its own bar-level sheet; a per-icon sheet there would be
// cell-sized (includes inter-icon spacing) and overlap neighbours as blobs.
- (BOOL)axs_liquidglass26_isInsideDockView;
@end
