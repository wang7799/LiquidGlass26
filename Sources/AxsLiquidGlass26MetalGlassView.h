#pragma once
#import <UIKit/UIKit.h>
#import <MetalKit/MetalKit.h>

// Real liquid-glass panel: an MTKView drawing the ported ybouane/liquidglass
// fragment shader (SDF refraction + chromatic dispersion + specular +
// Fresnel + inner stroke + drop shadow) against the shared backdrop
// textures produced by AxsLiquidGlass26Backdrop.
//
// The view frame is inflated by the shadow pad (20pt) around the host
// bounds; the shader draws the rounded-rect glass at `glassSize` centred in
// the quad, so the shadow has room to fade out.
//
// Rendering is fully demand-driven: paused = YES, enableSetNeedsDisplay =
// YES. The view redraws only on layout changes, preference changes and
// backdrop updates — never on a display link — so idle SpringBoard pays
// nothing. Non-interactive: userInteractionEnabled = NO.
@interface AxsLiquidGlass26MetalGlassView : MTKView <MTKViewDelegate>
// Glass corner radius in points (host's logical radius).
@property (nonatomic) CGFloat axs_lg26_cornerRadius;
// Glass size in points (usually the host's bounds size).
@property (nonatomic) CGSize axs_lg26_glassSize;
@end