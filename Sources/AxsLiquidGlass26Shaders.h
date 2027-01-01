#pragma once
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

// Runtime-compiled Metal library holding the ported liquid-glass shaders
// (source: ybouane/liquidglass src/shaders.ts, GLSL ES → MSL).
// Returns nil when the device/driver cannot compile it; callers fall back
// to the plain CALayer sheet.
id<MTLLibrary> AxsLiquidGlass26MetalLibrary(void);

// System default Metal device (cached; nil on devices without Metal).
id<MTLDevice> AxsLiquidGlass26MetalDevice(void);

// Shader entry point names.
extern NSString *const AxsLiquidGlass26PanelVertexFn;
extern NSString *const AxsLiquidGlass26PanelFragmentFn;
extern NSString *const AxsLiquidGlass26BlurVertexFn;
extern NSString *const AxsLiquidGlass26BlurFragmentFn;