#pragma once
#import <UIKit/UIKit.h>

// Liquid-glass sheet built from plain CALayers only: tint gradient +
// specular top light + 1px rim. Deliberately NO UIVisualEffectView — a
// backdrop-blur view per icon forced the compositor to run dozens of GPU
// blur passes every frame (the stutter at high intensity). Pure layers
// cost almost nothing and stay visible because the sheet sits ON TOP of
// the host content instead of behind opaque icon art.
// Non-interactive: userInteractionEnabled = NO, never takes touch.
@interface AxsLiquidGlass26GlassView : UIView
- (void)axs_liquidglass26_updateWithIntensity:(CGFloat)intensity
                                         tint:(CGFloat)tintStrength
                                     specular:(CGFloat)specularStrength
                                 cornerRadius:(CGFloat)cornerRadius;
@end