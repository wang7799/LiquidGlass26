#import "AxsLiquidGlass26MetalGlassView.h"
#import "AxsLiquidGlass26Backdrop.h"
#import "AxsLiquidGlass26Config.h"
#import "AxsLiquidGlass26Preferences.h"
#import <Metal/Metal.h>
#import <objc/runtime.h>

// Mirrors of the MSL uniform structs (identical field order/alignment).
struct LG26PanelVertexUniforms {
    float center[2];
    float size[2];
    float res[2];
    float pad;
};
struct LG26PanelFragmentUniforms {
    float size[2];
    float radius;
    float res[2];
    float refract;
    float chroma;
    float edgeHL;
    float spec;
    float fresnel;
    float distort;
    float alpha;
    float sat;
    float tint;
    float zRadius;
    float brightness;
    float shadowAlpha;
    float shadowSpread;
    float shadowOffY;
    float bevelMode;
};

// Shadow padding in points (web reference: SHADOW_PAD = 20).
static const CGFloat kAxsLG26ShadowPad = 20.0;
static const char *kAxsLG26LastLayoutKey = "axs_lg26_lastLayoutSize";

@implementation AxsLiquidGlass26MetalGlassView

- (instancetype)initWithFrame:(CGRect)frame {
    AxsLiquidGlass26Backdrop *backdrop = [AxsLiquidGlass26Backdrop shared];
    self = [super initWithFrame:frame device:backdrop.device];
    if (self) {
        self.delegate = self;
        // Demand-driven rendering: no display link, no idle GPU work.
        self.paused = YES;
        self.enableSetNeedsDisplay = YES;
        self.clearColor = MTLClearColorMake(0, 0, 0, 0);
        self.colorPixelFormat = MTLPixelFormatBGRA8Unorm;
        self.sampleCount = 1;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        // Render at 1x: the backdrop is half-res anyway and the glass is a
        // soft surface — saves a lot of fill-rate on the icon grid.
        self.contentScaleFactor = 1.0;
        _axs_lg26_cornerRadius = 20.0;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(axs_lg26_backdropUpdated:)
                                                     name:AxsLiquidGlass26BackdropUpdatedNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(axs_lg26_preferencesChanged:)
                                                     name:AxsLiquidGlass26PreferencesChanged
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [[AxsLiquidGlass26Backdrop shared] requestCapture];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // Skip the redraw when the size is unchanged: layout runs on every
    // bounds pass, and unconditional setNeedsDisplay on each icon view was
    // one of the stutter sources.
    CGSize size = self.bounds.size;
    NSValue *last = objc_getAssociatedObject(self, kAxsLG26LastLayoutKey);
    CGSize lastSize = last ? [last CGSizeValue] : CGSizeZero;
    if (!CGSizeEqualToSize(size, lastSize)) {
        objc_setAssociatedObject(self, kAxsLG26LastLayoutKey,
                                 [NSValue valueWithCGSize:size],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self setNeedsDisplay];
    }
}

- (void)axs_lg26_backdropUpdated:(NSNotification *)note {
    [self setNeedsDisplay];
}

- (void)axs_lg26_preferencesChanged:(NSNotification *)note {
    [self setNeedsDisplay];
}

#pragma mark - MTKViewDelegate

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {
    // Fixed 1x rendering and a fixed backdrop scale; nothing to recompute.
}

- (void)drawInMTKView:(MTKView *)view {
    if (axsLiquidGlass26InjectionDisabled()) return;
    AxsLiquidGlass26Backdrop *backdrop = [AxsLiquidGlass26Backdrop shared];
    id<MTLTexture> sharp = backdrop.sharpTexture;
    id<MTLTexture> blurTex = backdrop.blurTexture;
    id<CAMetalDrawable> drawable = self.currentDrawable;
    if (!drawable) return;
    if (!sharp || !blurTex) {
        if (self.window) {
            [backdrop requestCapture];
        }
        return;
    }
    id<MTLRenderPipelineState> pipeline = [backdrop panelPipelineStateWithFormat:drawable.texture.pixelFormat];
    id<MTLBuffer> quad = backdrop.quadBuffer;
    id<MTLSamplerState> sampler = backdrop.clampSampler;
    if (!pipeline || !quad || !sampler) return;

    AxsLiquidGlass26Config *config = [AxsLiquidGlass26Config axs_liquidglass26_shared];
    CGFloat intensity = [config axs_liquidglass26_intensity];
    CGFloat tintStrength = [config axs_liquidglass26_tintStrength];
    CGFloat specularStrength = [config axs_liquidglass26_specularStrength];
    CGFloat refractionStrength = [config axs_liquidglass26_refractionStrength];

    CGFloat pxPerPt = backdrop.pxPerPoint;
    if (pxPerPt <= 0.0) pxPerPt = 1.0;

    // Panel centre in screen points → backdrop texels (top-left origin).
    CGRect screenRect = [self convertRect:self.bounds toView:nil];
    CGSize glassSizePt = self.axs_lg26_glassSize;
    if (glassSizePt.width < 1.0 || glassSizePt.height < 1.0) {
        glassSizePt = CGSizeMake(MAX(1.0, self.bounds.size.width - kAxsLG26ShadowPad * 2.0),
                                 MAX(1.0, self.bounds.size.height - kAxsLG26ShadowPad * 2.0));
    }
    CGFloat glassW = glassSizePt.width;
    CGFloat glassH = glassSizePt.height;

    struct LG26PanelVertexUniforms vertexUniforms;
    vertexUniforms.center[0] = (float)(CGRectGetMidX(screenRect) * pxPerPt);
    vertexUniforms.center[1] = (float)(CGRectGetMidY(screenRect) * pxPerPt);
    vertexUniforms.size[0] = (float)(glassW * pxPerPt);
    vertexUniforms.size[1] = (float)(glassH * pxPerPt);
    vertexUniforms.res[0] = (float)sharp.width;
    vertexUniforms.res[1] = (float)sharp.height;
    vertexUniforms.pad = (float)(kAxsLG26ShadowPad * pxPerPt);

    CGFloat radiusPx = self.axs_lg26_cornerRadius * pxPerPt;
    CGFloat zRadius = MIN(radiusPx * 0.62, 40.0 * pxPerPt);
    zRadius = MAX(zRadius, 8.0 * pxPerPt);

    struct LG26PanelFragmentUniforms fragmentUniforms;
    fragmentUniforms.size[0] = (float)(glassW * pxPerPt);
    fragmentUniforms.size[1] = (float)(glassH * pxPerPt);
    fragmentUniforms.radius = (float)radiusPx;
    fragmentUniforms.res[0] = (float)sharp.width;
    fragmentUniforms.res[1] = (float)sharp.height;
    // Parameter mapping (checkpoint defaults, scaled by the user sliders):
    fragmentUniforms.refract = (float)(intensity * refractionStrength * 0.69);
    fragmentUniforms.chroma = (float)(0.05 * intensity);
    fragmentUniforms.edgeHL = (float)MIN(1.5, 0.5 * tintStrength);
    fragmentUniforms.spec = (float)specularStrength;
    fragmentUniforms.fresnel = 1.0;
    fragmentUniforms.distort = 0.0;
    fragmentUniforms.alpha = 1.0;
    fragmentUniforms.sat = 0.0;
    fragmentUniforms.tint = (float)(0.08 * tintStrength);
    fragmentUniforms.zRadius = (float)zRadius;
    fragmentUniforms.brightness = 0.0;
    fragmentUniforms.shadowAlpha = (float)MIN(0.6, 0.3 * intensity);
    fragmentUniforms.shadowSpread = (float)(6.0 * pxPerPt);
    fragmentUniforms.shadowOffY = (float)(4.0 * pxPerPt);
    fragmentUniforms.bevelMode = 0.0; // biconvex dual-surface refraction

    id<MTLCommandBuffer> commandBuffer = [backdrop.commandQueue commandBuffer];
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = drawable.texture;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> encoder = [commandBuffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:pipeline];
    [encoder setFrontFacingWinding:MTLWindingCounterClockwise];
    [encoder setCullMode:MTLCullModeNone];
    [encoder setVertexBuffer:quad offset:0 atIndex:0];
    [encoder setVertexBytes:&vertexUniforms length:sizeof(vertexUniforms) atIndex:1];
    [encoder setFragmentBytes:&fragmentUniforms length:sizeof(fragmentUniforms) atIndex:0];
    [encoder setFragmentTexture:sharp atIndex:0];
    [encoder setFragmentTexture:blurTex atIndex:1];
    [encoder setFragmentSamplerState:sampler atIndex:0];
    [encoder setFragmentSamplerState:sampler atIndex:1];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
    [encoder endEncoding];
    [commandBuffer presentDrawable:drawable];
    [commandBuffer commit];
}

@end