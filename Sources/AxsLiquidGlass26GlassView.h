#pragma once
#import <UIKit/UIKit.h>

// Liquid-glass surface: blur + tint + specular highlight + edge light.
// Non-interactive: userInteractionEnabled = NO, never takes touch.
@interface AxsLiquidGlass26GlassView : UIView
@property (nonatomic, assign) CGFloat axs_liquidglass26_intensity;
- (void)axs_liquidglass26_updateWithIntensity:(CGFloat)intensity cornerRadius:(CGFloat)cornerRadius;
- (void)axs_liquidglass26_setPressed:(BOOL)pressed animated:(BOOL)animated;
@end
