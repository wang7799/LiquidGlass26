#pragma once

#import <Preferences/PSTableCell.h>
#import <Preferences/PSSpecifier.h>
#include <math.h>

@protocol AxsLiquidGlass26SliderCellHandler <NSObject>
- (double)axs_liquidglass26_sliderValueForSpecifier:(PSSpecifier *)specifier;
- (void)axs_liquidglass26_setSliderValue:(double)value specifier:(PSSpecifier *)specifier;
@end

@interface AxsLiquidGlass26SliderCell : PSTableCell
@property (nonatomic, weak) id<AxsLiquidGlass26SliderCellHandler> handler;
- (void)axs_liquidglass26_reloadState;
@end
