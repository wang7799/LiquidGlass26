#pragma once
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>

FOUNDATION_EXPORT NSNotificationName const AxsLiquidGlass26BackdropUpdatedNotification;

// Shared backdrop pipeline — the iOS port of the web library's
// HtmlCapture → sharp/blur FBO setup, done once for the whole screen and
// shared by every glass panel:
//   1. Composite all in-process windows (wallpaper window included) into a
//      half-resolution bitmap via drawViewHierarchyInRect. Glass panels and
//      the content sitting on top of them are hidden for the snapshot, so
//      each panel refracts exactly what is physically behind it.
//   2. Upload the bitmap as a sharp MTLTexture.
//   3. Run the ported 9-tap Gaussian blur (H/V ping-pong) into a blur
//      texture, honouring the blurAmount preference.
// Captures are throttled (>=0.35s apart, coalesced) and triggered by panel
// layout / scroll-end / preference changes — never per frame. Panels only
// redraw when they schedule a render; between renders the presented drawable
// simply stays on screen, so idle cost is zero.
NS_ASSUME_NONNULL_BEGIN

@interface AxsLiquidGlass26Backdrop : NSObject
+ (instancetype)shared;

@property (nonatomic, readonly, nullable) id<MTLDevice> device;
@property (nonatomic, readonly, nullable) id<MTLCommandQueue> commandQueue;
// YES once a capture+upload succeeded at least once.
@property (nonatomic, readonly) BOOL ready;
// Bumped after every successful capture (diagnostics / future caching).
@property (nonatomic, readonly) NSUInteger generation;
@property (nonatomic, readonly, nullable) id<MTLTexture> sharpTexture;
// Current blur result; aliases sharpTexture when blurAmount == 0.
@property (nonatomic, readonly, nullable) id<MTLTexture> blurTexture;
// Texture pixels per screen point (geometry mapping for panels).
@property (nonatomic, readonly) CGFloat pxPerPoint;

// Throttled capture request; safe from any thread, always runs on main.
- (void)requestCapture;

// Panel registration (weak). During capture, panels and — when the glass
// sits behind content — the host's content views are hidden so the backdrop
// contains only what is truly behind each panel.
- (void)registerPanel:(UIView *)panel;
- (void)unregisterPanel:(UIView *)panel;

// Shared GPU resources for panel rendering (lazy; nil when unavailable).
@property (nonatomic, readonly, nullable) id<MTLSamplerState> clampSampler;
@property (nonatomic, readonly, nullable) id<MTLBuffer> quadBuffer;
- (nullable id<MTLRenderPipelineState>)panelPipelineStateWithFormat:(MTLPixelFormat)format;
@end

NS_ASSUME_NONNULL_END