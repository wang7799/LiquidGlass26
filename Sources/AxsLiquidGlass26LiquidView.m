#import "AxsLiquidGlass26LiquidView.h"
#import "AxsLiquidGlass26Config.h"
#import "AxsLiquidGlass26Preferences.h"
#import "AxsLiquidGlass26GlassView.h"
#import "AxsLiquidGlass26MetalGlassView.h"
#import "AxsLiquidGlass26Backdrop.h"
#import "AxsLiquidGlass26Shaders.h"
#import <objc/runtime.h>

static const char *kAxsLiquidGlass26OverlayKey = "axs_liquidglass26_liquidOverlay";
static const char *kAxsLiquidGlass26IconAlphaKey = "axs_liquidglass26_iconAlpha";
static const char *kAxsLiquidGlass26HostBackgroundKey = "axs_liquidglass26_hostBackground";
static const char *kAxsLiquidGlass26LastCaptureKey = "axs_liquidglass26_lastCapture";

// Weak registry of every host view that currently carries (or carried) an
// overlay. Preference changes only post a notification; nothing else tells
// SpringBoard to re-run layout, so toggling a switch in Settings used to do
// nothing until respring. On change we just mark hosts dirty — the hooks
// re-run install/remove with the fresh config on the next layout pass.
static NSHashTable<UIView *> *axs_liquidglass26_hosts(void) {
    static NSHashTable<UIView *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = [NSHashTable weakObjectsHashTable];
        void (^refreshBlock)(NSNotification *) = ^(NSNotification *note) {
            for (UIView *host in table.allObjects) {
                [host setNeedsLayout];
            }
        };
        [[NSNotificationCenter defaultCenter] addObserverForName:AxsLiquidGlass26PreferencesChanged
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:refreshBlock];
        // The MSL library finished compiling (success or failure): re-run
        // install so hosts currently showing the CALayer fallback upgrade to
        // the real Metal glass (or stay on it if compilation failed).
        [[NSNotificationCenter defaultCenter] addObserverForName:AxsLiquidGlass26MetalLibraryReadyNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:refreshBlock];
    });
    return table;
}

// Non-blocking availability check. The MSL pre-compile runs on a utility
// queue from %ctor; until it finishes this returns NO and the (stable)
// CALayer fallback renders. The blocking library getter must NEVER be called
// from a layout pass: a dispatch_once stall on the main thread during
// SpringBoard launch tripped the launch watchdog → respring loop.
static BOOL axs_liquidglass26_metalAvailable(void) {
    if (!AxsLiquidGlass26MetalLibraryIfReady()) return NO;
    if (!AxsLiquidGlass26MetalDevice()) return NO;
    return YES;
}

@implementation UIView (AxsLiquidGlass26Liquid)

- (UIView *)axs_liquidglass26_liquidOverlay {
    return objc_getAssociatedObject(self, kAxsLiquidGlass26OverlayKey);
}

- (void)axs_liquidglass26_installLiquidGlassWithCornerRadius:(CGFloat)cornerRadius
                                                   intensity:(CGFloat)intensity
                                                        tint:(CGFloat)tintStrength
                                                    specular:(CGFloat)specularStrength {
    if (axsLiquidGlass26InjectionDisabled()) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    if (intensity <= 0.01 || self.bounds.size.width < 8.0 || self.bounds.size.height < 8.0) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    AxsLiquidGlass26Config *config = [AxsLiquidGlass26Config axs_liquidglass26_shared];
    BOOL metal = axs_liquidglass26_metalAvailable();
    UIView *overlay = [self axs_liquidglass26_liquidOverlay];
    BOOL haveMetalOverlay = [overlay isKindOfClass:[AxsLiquidGlass26MetalGlassView class]];

    // Swap overlay type when the availability changes (e.g. Metal library
    // finished compiling, or failed and we downgrade to the CALayer sheet).
    if (overlay && ((metal && !haveMetalOverlay) || (!metal && haveMetalOverlay))) {
        if ([overlay isKindOfClass:[AxsLiquidGlass26MetalGlassView class]]) {
            [[AxsLiquidGlass26Backdrop shared] unregisterPanel:overlay];
        }
        [overlay removeFromSuperview];
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        overlay = nil;
    }
    if (!overlay) {
        if (metal) {
            overlay = [[AxsLiquidGlass26MetalGlassView alloc] initWithFrame:self.bounds];
        } else {
            overlay = [[AxsLiquidGlass26GlassView alloc] init];
        }
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [axs_liquidglass26_hosts() addObject:self];
    }

    BOOL glassOnTop = [config axs_liquidglass26_glassOnTop];
    if ([overlay isKindOfClass:[AxsLiquidGlass26MetalGlassView class]]) {
        AxsLiquidGlass26MetalGlassView *glassView = (AxsLiquidGlass26MetalGlassView *)overlay;
        glassView.axs_lg26_cornerRadius = cornerRadius;
        glassView.axs_lg26_glassSize = self.bounds.size;
        // Frame is inflated by the shadow pad so the drop shadow has room.
        overlay.frame = CGRectInset(self.bounds, -20.0, -20.0);
        [[AxsLiquidGlass26Backdrop shared] registerPanel:overlay];
    } else {
        AxsLiquidGlass26GlassView *sheet = (AxsLiquidGlass26GlassView *)overlay;
        // Idempotent + change-detected inside: safe to call from every
        // layoutSubviews. No spring animations here — animating on every
        // bounds change spawned a storm of concurrent animations (the
        // stutter source).
        [sheet axs_liquidglass26_updateWithIntensity:intensity
                                                tint:tintStrength
                                            specular:specularStrength
                                        cornerRadius:cornerRadius];
        overlay.frame = self.bounds;
    }

    // Z-order + host background management.
    if (glassOnTop) {
        // Overlay mode: glass on top of content; host background untouched.
        UIColor *saved = objc_getAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey);
        if (saved) {
            self.backgroundColor = saved;
            objc_setAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (overlay.superview == self && overlay != self.subviews.lastObject) {
            [self addSubview:overlay]; // moves to front
        } else if (overlay.superview != self) {
            [self addSubview:overlay];
        }
    } else {
        // iOS 26 layering: glass BEHIND the host content. An opaque host
        // background would hide it completely (the old "effect not visible"
        // bug), so stash the original colour once and go transparent.
        if (!objc_getAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey)) {
            UIColor *original = self.backgroundColor;
            if (original && CGColorGetAlpha(original.CGColor) > 0.01) {
                objc_setAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        self.backgroundColor = [UIColor clearColor];
        if (overlay.superview != self || [self.subviews indexOfObject:overlay] != 0) {
            [self insertSubview:overlay atIndex:0]; // moves to back
        }
    }
    // Panels need fresh backdrop samples when they move/resize. Skip tiny
    // icon overlays — the shared backdrop is driven by the real panels — and
    // skip the request entirely when the size is unchanged, which keeps the
    // icon grid from re-arming a capture on every layout pass.
    if ([overlay isKindOfClass:[AxsLiquidGlass26MetalGlassView class]]) {
        CGFloat minSide = fmin(self.bounds.size.width, self.bounds.size.height);
        if (minSide >= 100.0) {
            NSValue *last = objc_getAssociatedObject(overlay, kAxsLiquidGlass26LastCaptureKey);
            CGSize lastSize = last ? [last CGSizeValue] : CGSizeZero;
            if (!last || !CGSizeEqualToSize(lastSize, self.bounds.size)) {
                objc_setAssociatedObject(overlay, kAxsLiquidGlass26LastCaptureKey,
                                         [NSValue valueWithCGSize:self.bounds.size],
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [[AxsLiquidGlass26Backdrop shared] requestCapture];
            }
        }
    }
}

- (void)axs_liquidglass26_applyContainerGlassWithFlag:(NSString *)flag
                                          defaultValue:(BOOL)defaultValue
                                                radius:(CGFloat)radius {
    AxsLiquidGlass26Config *config = [AxsLiquidGlass26Config axs_liquidglass26_shared];
    if (![config axs_liquidglass26_isEnabled]
        || ![config axs_liquidglass26_boolForKey:flag defaultValue:defaultValue]) {
        [self axs_liquidglass26_removeLiquidGlass];
        return;
    }
    [self axs_liquidglass26_installLiquidGlassWithCornerRadius:radius
                                                     intensity:[config axs_liquidglass26_intensity]
                                                          tint:[config axs_liquidglass26_tintStrength]
                                                      specular:[config axs_liquidglass26_specularStrength]];
}

- (BOOL)axs_liquidglass26_isInsideDockView {
    // class_getName + strstr: no NSString allocation per call (this runs on
    // every icon layout pass during paging/jiggle).
    UIView *view = self.superview;
    for (int depth = 0; view != nil && depth < 8; depth++) {
        if (strstr(class_getName([view class]), "Dock") != NULL) {
            return YES;
        }
        view = view.superview;
    }
    return NO;
}

- (void)axs_liquidglass26_applyIconTranslucency:(CGFloat)amount {
    amount = fmax(0.0, fmin(1.0, amount));
    NSNumber *stored = objc_getAssociatedObject(self, kAxsLiquidGlass26IconAlphaKey);
    CGFloat target = amount <= 0.01 ? 1.0 : fmax(0.70, 1.0 - 0.30 * amount);
    if (stored != nil && fabs(stored.doubleValue - target) < 0.005) return;
    for (UIView *sub in self.subviews) {
        if (![sub isKindOfClass:[UIImageView class]]) continue;
        // Only touch untinted art or art we tinted before; never fight
        // SpringBoard's own cross-fade animations.
        if (sub.alpha >= 0.99 || (stored != nil && fabs(sub.alpha - stored.doubleValue) < 0.01)) {
            sub.alpha = target;
        }
    }
    if (target >= 0.999) {
        objc_setAssociatedObject(self, kAxsLiquidGlass26IconAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        objc_setAssociatedObject(self, kAxsLiquidGlass26IconAlphaKey, @(target), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

- (void)axs_liquidglass26_resetIconTranslucency {
    NSNumber *stored = objc_getAssociatedObject(self, kAxsLiquidGlass26IconAlphaKey);
    if (stored == nil) return;
    for (UIView *sub in self.subviews) {
        if (![sub isKindOfClass:[UIImageView class]]) continue;
        if (fabs(sub.alpha - stored.doubleValue) < 0.01) {
            sub.alpha = 1.0;
        }
    }
    objc_setAssociatedObject(self, kAxsLiquidGlass26IconAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)axs_liquidglass26_removeLiquidGlass {
    UIView *overlay = [self axs_liquidglass26_liquidOverlay];
    if (overlay) {
        if ([overlay isKindOfClass:[AxsLiquidGlass26MetalGlassView class]]) {
            [[AxsLiquidGlass26Backdrop shared] unregisterPanel:overlay];
        }
        [overlay removeFromSuperview];
        objc_setAssociatedObject(self, kAxsLiquidGlass26OverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIColor *saved = objc_getAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey);
    if (saved) {
        self.backgroundColor = saved;
        objc_setAssociatedObject(self, kAxsLiquidGlass26HostBackgroundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

@end