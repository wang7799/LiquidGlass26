#pragma once
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

// Runtime-compiled Metal library holding the ported liquid-glass shaders
// (source: ybouane/liquidglass src/shaders.ts, GLSL ES → MSL).
// Returns nil when the device/driver cannot compile it; callers fall back
// to the plain CALayer sheet.
//
// extern "C": the tweak hook (Main.xm) is compiled as Objective-C++; without
// C linkage the calls would get mangled and fail to link against the C
// definitions in AxsLiquidGlass26Shaders.m.
#ifdef __cplusplus
extern "C" {
#endif

id<MTLLibrary> AxsLiquidGlass26MetalLibrary(void);

// System default Metal device (cached; nil on devices without Metal).
id<MTLDevice> AxsLiquidGlass26MetalDevice(void);

// Shader entry point names.
extern NSString *const AxsLiquidGlass26PanelVertexFn;
extern NSString *const AxsLiquidGlass26PanelFragmentFn;
extern NSString *const AxsLiquidGlass26BlurVertexFn;
extern NSString *const AxsLiquidGlass26BlurFragmentFn;

#ifdef __cplusplus
}
#endif