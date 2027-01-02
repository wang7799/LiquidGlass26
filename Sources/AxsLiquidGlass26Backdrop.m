#import "AxsLiquidGlass26Backdrop.h"
#import "AxsLiquidGlass26Shaders.h"
#import "AxsLiquidGlass26Config.h"
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

NSNotificationName const AxsLiquidGlass26BackdropUpdatedNotification = @"com.axs.liquidglass26.backdropUpdated";

static const CGFloat kAxsLG26BlurIterations = 3.0;
static const NSTimeInterval kAxsLG26MinCaptureInterval = 0.35;

@interface AxsLiquidGlass26Backdrop ()
@property (nonatomic, strong) NSHashTable<UIView *> *panels;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, strong, nullable) id<MTLTexture> sharpTexture;
@property (nonatomic, strong, nullable) id<MTLTexture> blurTexture;
@property (nonatomic, strong, nullable) id<MTLSamplerState> clampSampler;
@property (nonatomic, strong, nullable) id<MTLBuffer> quadBuffer;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, id<MTLRenderPipelineState>> *panelPipelines;
@property (nonatomic, strong, nullable) id<MTLRenderPipelineState> blurPipeline;
@property (nonatomic, assign) NSTimeInterval lastCaptureTime;
@property (nonatomic, assign) BOOL captureScheduled;
@end

@implementation AxsLiquidGlass26Backdrop

+ (instancetype)shared {
    static AxsLiquidGlass26Backdrop *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _panels = [NSHashTable weakObjectsHashTable];
        _panelPipelines = [NSMutableDictionary dictionary];
        _device = AxsLiquidGlass26MetalDevice();
        if (_device) {
            _commandQueue = [_device newCommandQueue];
        }
    }
    return self;
}

- (BOOL)ready {
    return self.sharpTexture != nil && self.blurTexture != nil;
}

- (CGFloat)pxPerPoint {
    // Backdrop is captured at half-resolution; pxPerPoint maps screen pt → texel.
    UIScreen *screen = UIScreen.mainScreen;
    if (!screen) return 1.0;
    CGFloat scale = screen.scale;
    if (scale <= 0) scale = 1.0;
    return scale * 0.5;
}

- (void)registerPanel:(UIView *)panel {
    if (!panel) return;
    @synchronized (self.panels) {
        [self.panels addObject:panel];
    }
}

- (void)unregisterPanel:(UIView *)panel {
    if (!panel) return;
    @synchronized (self.panels) {
        [self.panels removeObject:panel];
    }
}

#pragma mark - Shared GPU resources

- (id<MTLSamplerState>)clampSampler {
    if (_clampSampler) return _clampSampler;
    if (!self.device) return nil;
    MTLSamplerDescriptor *desc = [MTLSamplerDescriptor new];
    desc.sAddressMode = MTLSamplerAddressModeClampToEdge;
    desc.tAddressMode = MTLSamplerAddressModeClampToEdge;
    desc.minFilter = MTLSamplerMinMagFilterLinear;
    desc.magFilter = MTLSamplerMinMagFilterLinear;
    _clampSampler = [self.device newSamplerStateWithDescriptor:desc];
    return _clampSampler;
}

- (id<MTLBuffer>)quadBuffer {
    if (_quadBuffer) return _quadBuffer;
    if (!self.device) return nil;
    // Two triangles covering NDC [-1,1]².
    static const float vertices[] = {
        -1.0f, -1.0f,
         1.0f, -1.0f,
        -1.0f,  1.0f,
         1.0f, -1.0f,
         1.0f,  1.0f,
        -1.0f,  1.0f,
    };
    _quadBuffer = [self.device newBufferWithBytes:vertices
                                           length:sizeof(vertices)
                                          options:MTLResourceStorageModeShared];
    return _quadBuffer;
}

- (nullable id<MTLRenderPipelineState>)panelPipelineStateWithFormat:(MTLPixelFormat)format {
    NSNumber *key = @(format);
    @synchronized (self.panelPipelines) {
        id<MTLRenderPipelineState> cached = self.panelPipelines[key];
        if (cached) return cached;
    }
    if (!self.device) return nil;
    // Non-blocking: if the library is still compiling, bail and let the next
    // redraw retry. Never stall the render thread on dispatch_once.
    id<MTLLibrary> library = AxsLiquidGlass26MetalLibraryIfReady();
    if (!library) return nil;
    id<MTLFunction> vertexFn = [library newFunctionWithName:AxsLiquidGlass26PanelVertexFn];
    id<MTLFunction> fragmentFn = [library newFunctionWithName:AxsLiquidGlass26PanelFragmentFn];
    if (!vertexFn || !fragmentFn) return nil;
    MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = vertexFn;
    desc.fragmentFunction = fragmentFn;
    desc.colorAttachments[0].pixelFormat = format;
    desc.colorAttachments[0].blendingEnabled = YES;
    desc.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorOne;
    desc.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    desc.colorAttachments[0].sourceAlphaBlendFactor = MTLBlendFactorOne;
    desc.colorAttachments[0].destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    NSError *error = nil;
    id<MTLRenderPipelineState> state = [self.device newRenderPipelineStateWithDescriptor:desc error:&error];
    if (!state) {
        NSLog(@"[AxsLiquidGlass26] panel pipeline failed: %@", error.localizedDescription);
        return nil;
    }
    @synchronized (self.panelPipelines) {
        self.panelPipelines[key] = state;
    }
    return state;
}

- (nullable id<MTLRenderPipelineState>)blurPipelineStateWithFormat:(MTLPixelFormat)format {
    if (_blurPipeline) return _blurPipeline;
    if (!self.device) return nil;
    // Non-blocking, same reason as the panel pipeline above.
    id<MTLLibrary> library = AxsLiquidGlass26MetalLibraryIfReady();
    if (!library) return nil;
    id<MTLFunction> vertexFn = [library newFunctionWithName:AxsLiquidGlass26BlurVertexFn];
    id<MTLFunction> fragmentFn = [library newFunctionWithName:AxsLiquidGlass26BlurFragmentFn];
    if (!vertexFn || !fragmentFn) return nil;
    MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = vertexFn;
    desc.fragmentFunction = fragmentFn;
    desc.colorAttachments[0].pixelFormat = format;
    NSError *error = nil;
    id<MTLRenderPipelineState> state = [self.device newRenderPipelineStateWithDescriptor:desc error:&error];
    if (!state) {
        NSLog(@"[AxsLiquidGlass26] blur pipeline failed: %@", error.localizedDescription);
        return nil;
    }
    _blurPipeline = state;
    return state;
}

#pragma mark - Capture

- (void)requestCapture {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self requestCapture];
        });
        return;
    }
    [self axs_lg26_scheduleCaptureAfter:0.0];
}

// Capture ALWAYS runs on a later main-queue turn, never synchronously.
// captureNow force-layouts and force-displays the whole window tree
// (drawViewHierarchyInRect); invoking that synchronously from inside a
// layoutSubviews hook re-entered UIKit mid-layout and crashed SpringBoard
// at launch (the respring-loop bug). Even a 0-delay dispatch_async guarantees
// we have left the current layout pass before snapshotting. The min-interval
// throttle re-arms via scheduleCaptureAfter instead of blocking.
- (void)axs_lg26_scheduleCaptureAfter:(NSTimeInterval)delay {
    if (self.captureScheduled) return;
    self.captureScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(0.0, delay) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.captureScheduled = NO;
        NSTimeInterval now = CACurrentMediaTime();
        if (strongSelf.lastCaptureTime > 0.0) {
            NSTimeInterval since = now - strongSelf.lastCaptureTime;
            if (since < kAxsLG26MinCaptureInterval) {
                [strongSelf axs_lg26_scheduleCaptureAfter:(kAxsLG26MinCaptureInterval - since)];
                return;
            }
        }
        strongSelf.lastCaptureTime = CACurrentMediaTime();
        [strongSelf captureNow];
    });
}

- (void)captureNow {
    if (!self.device || !self.commandQueue) return;
    if (axsLiquidGlass26InjectionDisabled()) return;
    AxsLiquidGlass26Config *config = [AxsLiquidGlass26Config axs_liquidglass26_shared];
    if (![config axs_liquidglass26_isEnabled]) return;

    // Snapshot all windows into one bitmap (wallpaper window included).
    CGSize screenSize = UIScreen.mainScreen.bounds.size;
    if (screenSize.width < 1.0 || screenSize.height < 1.0) return;
    // Half-resolution capture: the glass blur hides the downscale, and it
    // halves the GPU cost of every blur pass.
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = UIScreen.mainScreen.scale * 0.5;
    format.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:screenSize format:format];

    // Hide panels + host content so the backdrop contains only what is truly
    // behind each panel (port of the web library's per-panel crop isolation).
    NSMutableArray<UIView *> *hiddenViews = [NSMutableArray array];
    BOOL glassOnTop = [config axs_liquidglass26_boolForKey:@"glassOnTop" defaultValue:YES];
    @synchronized (self.panels) {
        for (UIView *panel in self.panels.allObjects) {
            if (panel.window && !panel.hidden) {
                panel.hidden = YES;
                [hiddenViews addObject:panel];
            }
            UIView *host = panel.superview;
            if (host && !glassOnTop) {
                // Behind-content mode: hide the host's own content (icons,
                // dock items, CC modules) so they don't bleed into the
                // backdrop that the panel refracts.
                for (UIView *sub in host.subviews) {
                    if (sub != panel && sub.window && !sub.hidden) {
                        sub.hidden = YES;
                        [hiddenViews addObject:sub];
                    }
                }
            }
        }
    }

    UIImage *snapshot = nil;
    // Composite back-to-front: wallpaper window (lowest level) first.
    NSMutableArray<UIWindow *> *orderedWindows = [NSMutableArray array];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (window.hidden || CGSizeEqualToSize(window.bounds.size, CGSizeZero)) continue;
        if (window.alpha < 0.01) continue;
        [orderedWindows addObject:window];
    }
#pragma clang diagnostic pop
    [orderedWindows sortUsingComparator:^NSComparisonResult(UIWindow *a, UIWindow *b) {
        CGFloat la = a.windowLevel, lb = b.windowLevel;
        return (la < lb) ? NSOrderedAscending : ((la > lb) ? NSOrderedDescending : NSOrderedSame);
    }];
    @try {
        snapshot = [renderer imageWithActions:^(UIGraphicsRendererContext *context) {
            for (UIWindow *window in orderedWindows) {
                [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:NO];
            }
        }];
    } @catch (NSException *exception) {
        NSLog(@"[AxsLiquidGlass26] capture failed: %@", exception.reason);
    }

    for (UIView *view in hiddenViews) {
        view.hidden = NO;
    }

    if (!snapshot || !snapshot.CGImage) return;

    [self uploadTextureFromImage:snapshot.CGImage];

    self.generation += 1;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:AxsLiquidGlass26BackdropUpdatedNotification
                                                            object:self];
    });
}

- (void)uploadTextureFromImage:(CGImageRef)image {
    size_t w = CGImageGetWidth(image);
    size_t h = CGImageGetHeight(image);
    CGSize targetSize = CGSizeMake((CGFloat)w, (CGFloat)h);
    if (targetSize.width < 1.0 || targetSize.height < 1.0) return;

    // Draw into a fresh RGBA context so we control the pixel layout.
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (!colorSpace) return;
    MTLTextureDescriptor *desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                                                   width:(NSUInteger)targetSize.width
                                                                                  height:(NSUInteger)targetSize.height
                                                                               mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    desc.storageMode = MTLStorageModeShared;
    id<MTLTexture> texture = [self.device newTextureWithDescriptor:desc];
    if (!texture) {
        CGColorSpaceRelease(colorSpace);
        return;
    }

    // Explicit bytesPerRow (RGBA8 = 4 bytes/px); there is no
    // CGContextGetBytesPerRow accessor in CoreGraphics.
    NSUInteger bytesPerRow = targetSize.width * 4;
    CGContextRef ctx = CGBitmapContextCreate(NULL,
                                             targetSize.width, targetSize.height,
                                             8, bytesPerRow, colorSpace,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrderDefault);
    CGColorSpaceRelease(colorSpace);
    if (!ctx) return;
    CGContextDrawImage(ctx, CGRectMake(0, 0, targetSize.width, targetSize.height), image);

    NSUInteger bytesPerImage = bytesPerRow * (NSUInteger)targetSize.height;
    const UInt8 *pixels = (const UInt8 *)CGBitmapContextGetData(ctx);
    if (pixels) {
        MTLRegion region = MTLRegionMake2D(0, 0, (NSUInteger)targetSize.width, (NSUInteger)targetSize.height);
        [texture replaceRegion:region mipmapLevel:0 slice:0 withBytes:pixels bytesPerRow:bytesPerRow bytesPerImage:bytesPerImage];
    }
    CGContextRelease(ctx);

    self.sharpTexture = texture;
    [self runBlurPassesOnTexture:texture];
}

- (void)runBlurPassesOnTexture:(id<MTLTexture>)source {
    AxsLiquidGlass26Config *config = [AxsLiquidGlass26Config axs_liquidglass26_shared];
    CGFloat blurAmount = [config axs_liquidglass26_blurAmount];
    if (blurAmount <= 0.01) {
        // No blur requested: alias the sharp texture (shader mixes sharp anyway).
        self.blurTexture = source;
        return;
    }
    id<MTLRenderPipelineState> pipeline = [self blurPipelineStateWithFormat:source.pixelFormat];
    if (!pipeline) {
        self.blurTexture = source;
        return;
    }
    id<MTLSamplerState> sampler = [self clampSampler];
    if (!sampler) {
        self.blurTexture = source;
        return;
    }

    NSUInteger width = source.width;
    NSUInteger height = source.height;
    MTLTextureDescriptor *desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:source.pixelFormat
                                                                                    width:width
                                                                                   height:height
                                                                                mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    desc.storageMode = MTLStorageModeShared;

    id<MTLTexture> ping = [self.device newTextureWithDescriptor:desc];
    id<MTLTexture> pong = [self.device newTextureWithDescriptor:desc];
    if (!ping || !pong) {
        self.blurTexture = source;
        return;
    }

    // Blur radius scales with the preference (0..1 → up to ~6px per pass).
    CGFloat radiusPx = 1.0 + blurAmount * 5.0;
    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    for (NSUInteger iteration = 0; iteration < (NSUInteger)kAxsLG26BlurIterations; iteration++) {
        // Horizontal pass: source/ping → pong.
        id<MTLTexture> hSrc = (iteration == 0) ? source : pong;
        [self encodeBlurPass:hSrc
                       target:ping
                   direction:CGPointMake(radiusPx / (CGFloat)width, 0.0)
                    pipeline:pipeline
                     sampler:sampler
              commandBuffer:commandBuffer];
        // Vertical pass: ping → pong.
        [self encodeBlurPass:ping
                       target:pong
                   direction:CGPointMake(0.0, radiusPx / (CGFloat)height)
                    pipeline:pipeline
                     sampler:sampler
              commandBuffer:commandBuffer];
    }
    [commandBuffer commit];
    self.blurTexture = pong;
}

- (void)encodeBlurPass:(id<MTLTexture>)source
                target:(id<MTLTexture>)target
             direction:(CGPoint)direction
              pipeline:(id<MTLRenderPipelineState>)pipeline
               sampler:(id<MTLSamplerState>)sampler
        commandBuffer:(id<MTLCommandBuffer>)commandBuffer {
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionClear;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> encoder = [commandBuffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:pipeline];
    // dir in UV units, matching the web FS_BLUR uniform.
    struct { float dir[2]; } uniforms = { { (float)direction.x, (float)direction.y } };
    [encoder setFragmentBytes:&uniforms length:sizeof(uniforms) atIndex:0];
    [encoder setFragmentTexture:source atIndex:0];
    [encoder setFragmentSamplerState:sampler atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
}

@end