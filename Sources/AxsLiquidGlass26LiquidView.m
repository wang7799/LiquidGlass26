#import "AxsLiquidGlass26LiquidView.h"
#import <objc/runtime.h>

static const char *kAxsLiquidGlass26OverlayKey = "axs_liquidglass26_liquidOverlay";

@implementation UIView (AxsLiquidGlass26Liquid)

- (AxsLiquidGlass26GlassView *)axs_liquidglass26_liquidOverlay {
    return objc_getAssociatedObject(self, kAxsLiquidGlass26OverlayKey);
}

- (void)axs_liquidglass26_installLiquidGlassWithCornerRadius:(CGFloat)cornerRadius
                                                  intensity:(CGFloat)intensity {
    if (intensity <= 0.01 || self.bounds.size.width < 8.0 || self.bounds.size.height < 8.0) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    AxsLiquidGlass26GlassView *overlay = [self axs_liquidglass26_liquidOverlay];
    if (!overlay) {
        overlay = [[AxsLiquidGlass26GlassView alloc] init];
        overlay.frame = self.bounds;
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // Behind all subviews: halo around icons, background for Dock/modules.
        [self insertSubview:overlay atIndex:0];
    }
    BOOL boundsChanged = !CGRectEqualToRect(overlay.frame, self.bounds);
    overlay.frame = self.bounds;
    [overlay axs_liquidglass26_updateWithIntensity:intensity cornerRadius:cornerRadius];
    if (boundsChanged) {
        // Liquid settle when the host resizes (folder open, jiggle, dock shift).
        [UIView animateWithDuration:0.45 delay:0.0 usingSpringWithDamping:0.6
         initialSpringVelocity:0.0 options:UIViewAnimationOptionCurveLinear
         animations:^{
            overlay.frame = self.bounds;
            [overlay axs_liquidglass26_updateWithIntensity:intensity cornerRadius:cornerRadius];
         } completion:nil];
    }
}

- (void)axs_liquidglass26_removeLiquidGlass {
    AxsLiquidGlass26GlassView *overlay = [self axs_liquidglass26_liquidOverlay];
    if (overlay) {
        [overlay removeFromSuperview];
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

@end
