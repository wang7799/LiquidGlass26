#pragma once

#import <Foundation/Foundation.h>

// Launch-guard state (wired in AxsLiquidGlass26Main.xm %ctor). The guard
// counts consecutive fast SpringBoard launches; when they indicate a crash
// loop it stands the glass down for an hour so the device recovers on its
// own instead of respringing forever. All hook entry points must honour it.
FOUNDATION_EXPORT BOOL axsLiquidGlass26InjectionDisabled(void);
FOUNDATION_EXPORT void axsLiquidGlass26SetInjectionDisabled(BOOL disabled);

@interface AxsLiquidGlass26Config : NSObject
+ (instancetype)axs_liquidglass26_shared;
- (BOOL)axs_liquidglass26_isEnabled;
- (BOOL)axs_liquidglass26_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue;
- (CGFloat)axs_liquidglass26_intensity;
// Appearance refinements (all change-detected downstream; safe to read per layout).
- (CGFloat)axs_liquidglass26_tintStrength;     // 0..2, sheet tint multiplier
- (CGFloat)axs_liquidglass26_specularStrength; // 0..2, top highlight multiplier
- (CGFloat)axs_liquidglass26_iconTranslucency; // 0..1, wallpaper-through-icon alpha
// Metal liquid-glass parameters (ignored by the CALayer fallback).
- (CGFloat)axs_liquidglass26_refractionStrength; // 0..2, SDF refraction amount
- (CGFloat)axs_liquidglass26_blurAmount;         // 0..1, backdrop blur amount
- (BOOL)axs_liquidglass26_glassOnTop;            // NO = glass behind content (iOS 26 style)
- (id)axs_liquidglass26_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)axs_liquidglass26_reload;
@end