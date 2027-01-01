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
        // ON TOP of the host's content, not behind it. The old build inserted
        // the sheet at index 0; opaque icon art then covered it completely —
        // that is why "no liquid effect appeared". As the topmost, non-interactive
        // subview the sheet tints icons / dock / CC modules like iOS 26 glass.
        [self addSubview:overlay];
    }
    overlay.frame = self.bounds;
    // Idempotent + change-detected inside: safe to call from every
    // layoutSubviews. No spring animations here — animating on every bounds
    // change spawned a storm of concurrent animations (the stutter source).
    [overlay axs_liquidglass26_updateWithIntensity:intensity cornerRadius:cornerRadius];
}

- (void)axs_liquidglass26_removeLiquidGlass {
    AxsLiquidGlass26GlassView *overlay = [self axs_liquidglass26_liquidOverlay];
    if (overlay) {
        [overlay removeFromSuperview];
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

@end