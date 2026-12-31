#pragma once

#import <Foundation/Foundation.h>

@interface AxsLiquidGlass26Config : NSObject
+ (instancetype)axs_liquidglass26_shared;
- (BOOL)axs_liquidglass26_isEnabled;
- (BOOL)axs_liquidglass26_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue;
- (CGFloat)axs_liquidglass26_intensity;
- (id)axs_liquidglass26_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)axs_liquidglass26_reload;
@end
