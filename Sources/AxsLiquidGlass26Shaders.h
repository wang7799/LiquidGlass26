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

// BLOCKING: compiles the MSL library on first call (dispatch_once) and
// waits for it. Only safe on background threads (the %ctor pre-warm).
id<MTLLibrary> AxsLiquidGlass26MetalLibrary(void);

// NON-BLOCKING availability check: returns the compiled library only once
// the background pre-compile finished (nil while it is still running, or
// when compilation failed). Layout-pass code MUST use this instead of the
// blocking variant — a dispatch_once stall on the main thread during
// SpringBoard launch tripped the launch watchdog and caused respring loops.
id<MTLLibrary> AxsLiquidGlass26MetalLibraryIfReady(void);

// System default Metal device (cached; nil on devices without Metal).
id<MTLDevice> AxsLiquidGlass26MetalDevice(void);

// Posted on the main queue once the MSL compile finished (success OR
// failure). Hosts observe it to upgrade from the CALayer fallback to the
// real Metal glass on the next layout pass.
FOUNDATION_EXPORT NSNotificationName const AxsLiquidGlass26MetalLibraryReadyNotification;

// Shader entry point names.
extern NSString *const AxsLiquidGlass26PanelVertexFn;
extern NSString *const AxsLiquidGlass26PanelFragmentFn;
extern NSString *const AxsLiquidGlass26BlurVertexFn;
extern NSString *const AxsLiquidGlass26BlurFragmentFn;

#ifdef __cplusplus
}
#endif