// Runtime-compiled Metal Shading Language ports of the ybouane/liquidglass
// WebGL shaders (src/shaders.ts). GLSL ES 1.0 → MSL, line by line:
//   VS_GLASS  → axs_lg26_panel_vertex
//   FS_GLASS  → axs_lg26_panel_fragment   (refraction / dispersion / specular)
//   FS_BLUR   → axs_lg26_blur_fragment    (9-tap Gaussian, one axis)
// Coordinate note: the web pipeline flips Y at texture upload and again in
// the vertex shader; the Metal backdrop texture is uploaded top-down from a
// CGImage, so screenUV keeps y-down (px/res) with no flips anywhere.
#import "AxsLiquidGlass26Shaders.h"
#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#import <os/lock.h>

NSString *const AxsLiquidGlass26PanelVertexFn = @"axs_lg26_panel_vertex";
NSString *const AxsLiquidGlass26PanelFragmentFn = @"axs_lg26_panel_fragment";
NSString *const AxsLiquidGlass26BlurVertexFn = @"axs_lg26_blit_vertex";
NSString *const AxsLiquidGlass26BlurFragmentFn = @"axs_lg26_blur_fragment";

// Plain C string literal: adjacent-literal concatenation is unambiguous, and
// the bytes are converted to an NSString exactly once, lazily.
static const char kAxsLG26ShaderSourceC[] =
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"\n"
"// -- Glass panel ------------------------------------------------\n"
"struct LG26PanelVertexIn {\n"
"    float2 aPos [[attribute(0)]];\n"
"};\n"
"struct LG26PanelVertexUniforms {\n"
"    float2 center; // panel centre in root px (top-left origin)\n"
"    float2 size;   // panel size in px (excluding shadow pad)\n"
"    float2 res;    // root element size in px\n"
"    float  pad;    // shadow padding in px\n"
"};\n"
"struct LG26PanelVertexOut {\n"
"    float4 position [[position]];\n"
"    float2 localPx;\n"
"    float2 screenUV;\n"
"};\n"
"vertex LG26PanelVertexOut axs_lg26_panel_vertex(LG26PanelVertexIn in [[stage_in]],\n"
"                                                constant LG26PanelVertexUniforms &u [[buffer(1)]]) {\n"
"    LG26PanelVertexOut out;\n"
"    float2 total = u.size + float2(u.pad * 2.0);\n"
"    out.localPx = in.aPos * total;               // px from panel centre\n"
"    float2 px = u.center + in.aPos * total;      // screen px (top-left origin)\n"
"    out.screenUV = px / u.res;\n"
"    float2 ndc;\n"
"    ndc.x = px.x / u.res.x * 2.0 - 1.0;\n"
"    ndc.y = 1.0 - px.y / u.res.y * 2.0;          // Metal NDC: +1 = top\n"
"    out.position = float4(ndc, 0.0, 1.0);\n"
"    return out;\n"
"};\n"
"struct LG26PanelFragmentUniforms {\n"
"    float2 size;\n"
"    float  radius;\n"
"    float2 res;\n"
"    float  refract;\n"
"    float  chroma;\n"
"    float  edgeHL;\n"
"    float  spec;\n"
"    float  fresnel;\n"
"    float  distort;\n"
"    float  alpha;\n"
"    float  sat;\n"
"    float  tint;\n"
"    float  zRadius;\n"
"    float  brightness;\n"
"    float  shadowAlpha;\n"
"    float  shadowSpread;\n"
"    float  shadowOffY;\n"
"    float  bevelMode;\n"
"};\n"
"// Rounded-rect signed distance\n"
"float lg26_rrSDF(float2 p, float2 b, float r) {\n"
"    float2 q = abs(p) - b + float2(r);\n"
"    return min(max(q.x, q.y), 0.0) + length(max(q, float2(0.0))) - r;\n"
"}\n"
"// Bevel height field (half-circle profile, smooth peak, steep edges).\n"
"float lg26_bevelHeight(float d, float zR) {\n"
"    if (d <= 0.0) return 0.0;\n"
"    if (d >= zR) return zR;\n"
"    return sqrt(d * (2.0 * zR - d));\n"
"}\n"
"float lg26_hash(float2 p) {\n"
"    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);\n"
"}\n"
"fragment float4 axs_lg26_panel_fragment(LG26PanelVertexOut in [[stage_in]],\n"
"                                        constant LG26PanelFragmentUniforms &u [[buffer(0)]],\n"
"                                        texture2d<float> bgTex [[texture(0)]],\n"
"                                        texture2d<float> blurTex [[texture(1)]],\n"
"                                        sampler bgSamp [[sampler(0)]],\n"
"                                        sampler blurSamp [[sampler(1)]]) {\n"
"    float2 halfSize = u.size * 0.5;\n"
"    float r = min(u.radius, min(halfSize.x, halfSize.y));\n"
"    float2 localPx = in.localPx;\n"
"    float sdf = lg26_rrSDF(localPx, halfSize, r);\n"
"\n"
"    // -- Shadow (outside panel, offset by shadowOffY) --\n"
"    if (sdf > 0.0) {\n"
"        float sdfShadow = lg26_rrSDF(localPx - float2(0.0, u.shadowOffY), halfSize, r);\n"
"        float d = max(sdfShadow - 1.0, 0.0);\n"
"        float spread = max(u.shadowSpread, 1.0);\n"
"        float falloff = 1.0 / (spread * spread);\n"
"        float outerShadow = exp(-d * d * falloff) * 0.65;\n"
"        float contactShadow = exp(-d * 0.08 / max(spread * 0.04, 0.01)) * 0.35;\n"
"        float shadow = (outerShadow + contactShadow) * u.shadowAlpha;\n"
"        return float4(0.0, 0.0, 0.0, shadow);\n"
"    }\n"
"\n"
"    // ── Anti-aliased mask ──\n"
"    float mask = 1.0 - smoothstep(-1.5, 0.5, sdf);\n"
"\n"
"    float maxD = min(halfSize.x, halfSize.y);\n"
"    float inside = -sdf;\n"
"    float edge = smoothstep(maxD * 0.35, 0.0, inside);\n"
"\n"
"    // ── Surface normal (top surface) via bevel height field ──\n"
"    float zR = u.zRadius;\n"
"    float e = 2.0;\n"
"    float dC = inside;\n"
"    float dR = -lg26_rrSDF(localPx + float2(e, 0.0), halfSize, r);\n"
"    float dL = -lg26_rrSDF(localPx - float2(e, 0.0), halfSize, r);\n"
"    float dU = -lg26_rrSDF(localPx + float2(0.0, e), halfSize, r);\n"
"    float dD = -lg26_rrSDF(localPx - float2(0.0, e), halfSize, r);\n"
"    float hC = lg26_bevelHeight(dC, zR);\n"
"    float hR = lg26_bevelHeight(dR, zR);\n"
"    float hL = lg26_bevelHeight(dL, zR);\n"
"    float hU = lg26_bevelHeight(dU, zR);\n"
"    float hD = lg26_bevelHeight(dD, zR);\n"
"    float2 hGrad = float2(hR - hL, hU - hD) / (2.0 * e);\n"
"    float3 N = normalize(float3(-hGrad, 1.0));\n"
"\n"
"    float depth = smoothstep(0.0, zR, inside);\n"
"\n"
"    // ── Refraction ──\n"
"    float2 pxToUV = float2(1.0) / u.res; // top-down texture: +px.y = +uv.y\n"
"    float ior = 1.5;\n"
"    float refrPow = 1.0 - 1.0 / ior;\n"
"    float thickness = hC * 2.0;\n"
"    float thickNorm = thickness / max(zR * 2.0, 1.0);\n"
"    float2 refrPx;\n"
"    if (u.bevelMode < 0.5) {\n"
"        // Biconvex: physically-based dual-surface refraction\n"
"        float2 exitRefr = hGrad * refrPow;\n"
"        float2 entryRefr = hGrad * refrPow;\n"
"        float2 throughRefr = entryRefr * thickNorm * 0.5;\n"
"        refrPx = (exitRefr + entryRefr + throughRefr) * u.refract * 30.0;\n"
"        float2 centerDir = -localPx / max(halfSize, float2(1.0));\n"
"        refrPx += centerDir * u.refract * 4.0 * depth;\n"
"    } else {\n"
"        // Dome (plano-convex): uniform magnification toward centre\n"
"        refrPx = -localPx * u.refract * depth * 0.35;\n"
"    }\n"
"    float2 refr = refrPx * pxToUV;\n"
"\n"
"    // ── Micro-distortion noise ──\n"
"    float2 ns = localPx * 0.08;\n"
"    float2 absPxToUV = float2(1.0) / u.res;\n"
"    float2 micro = (float2(lg26_hash(ns), lg26_hash(ns + float2(37.0))) - 0.5) * u.distort * 4.0 * absPxToUV;\n"
"\n"
"    // ── Chromatic aberration ──\n"
"    float caS = u.chroma * 18.0 * (edge * 0.7 + 0.3) * 2.0;\n"
"    float2 caD = N.xy * caS * pxToUV;\n"
"    float2 base = in.screenUV + refr + micro;\n"
"\n"
"    float3 sharp = float3(\n"
"        bgTex.sample(bgSamp, base + caD).r,\n"
"        bgTex.sample(bgSamp, base).g,\n"
"        bgTex.sample(bgSamp, base - caD).b\n"
"    );\n"
"    float3 blur = float3(\n"
"        blurTex.sample(blurSamp, base + caD).r,\n"
"        blurTex.sample(blurSamp, base).g,\n"
"        blurTex.sample(blurSamp, base - caD).b\n"
"    );\n"
"    // Edge-weighted blur mix: centre uses blurred sample, rim blends to\n"
"    // sharp so refraction edges stay crisp.\n"
"    float edgeMix = (1.0 - edge * 0.15);\n"
"    float3 col = mix(sharp, blur, edgeMix);\n"
"\n"
"    // ── Brightness ──\n"
"    col *= 1.0 + u.brightness;\n"
"\n"
"    // ── Saturation ──\n"
"    float lum = dot(col, float3(0.299, 0.587, 0.114));\n"
"    col = mix(float3(lum), col, 1.0 + u.sat);\n"
"\n"
"    // ── Cool glass tint ──\n"
"    col = mix(col, col * float3(0.92, 0.95, 1.05), u.tint);\n"
"    col *= 1.0 + 0.06 * depth;\n"
"\n"
"    // ── Fresnel ──\n"
"    float fres = pow(1.0 - abs(N.z), 4.0) * u.fresnel;\n"
"\n"
"    // ── Specular highlights (multi-light Blinn-Phong) ──\n"
"    float3 V = float3(0.0, 0.0, 1.0);\n"
"    float3 L1 = normalize(float3(0.4, 0.7, 1.0));\n"
"    float3 H1 = normalize(L1 + V);\n"
"    float sp1 = pow(max(dot(N, H1), 0.0), 90.0);\n"
"    float3 L2 = normalize(float3(-0.3, -0.5, 1.0));\n"
"    float3 H2 = normalize(L2 + V);\n"
"    float sp2 = pow(max(dot(N, H2), 0.0), 50.0) * 0.3;\n"
"    float3 L3 = normalize(float3(0.1, 0.3, 1.0));\n"
"    float spB = pow(max(dot(N, L3), 0.0), 6.0) * 0.1;\n"
"    float3 L4 = normalize(float3(0.0, 0.9, 0.4));\n"
"    float3 H4 = normalize(L4 + V);\n"
"    float sp4 = pow(max(dot(N, H4), 0.0), 120.0) * 0.6;\n"
"    float totalSpec = (sp1 + sp2 + spB + sp4) * u.spec;\n"
"\n"
"    // ── Inner border / stroke highlight ──\n"
"    float borderWidth = 1.5;\n"
"    float innerStroke = smoothstep(-borderWidth - 1.0, -borderWidth, sdf)\n"
"                      * (1.0 - smoothstep(-1.0, 0.0, sdf));\n"
"    float topBias = 0.5 + 0.5 * (-localPx.y / halfSize.y);\n"
"    innerStroke *= (0.4 + 0.6 * topBias);\n"
"\n"
"    // ── Edge highlight & inner glow ──\n"
"    float rim = edge * u.edgeHL * 0.22;\n"
"    float innerGlow = smoothstep(5.0, 0.0, -sdf) * u.edgeHL * 0.15;\n"
"\n"
"    // ── Environment-like reflection (fake) ──\n"
"    float envRefl = (N.y * 0.5 + 0.5) * fres * 0.08;\n"
"\n"
"    // ── Composite ──\n"
"    float3 fin = col;\n"
"    fin += float3(totalSpec);\n"
"    fin += float3(rim + innerGlow);\n"
"    fin += float3(innerStroke * u.edgeHL * 0.55);\n"
"    fin += float3(envRefl);\n"
"    fin = mix(fin, float3(1.0), fres * 0.2);\n"
"\n"
"    // Premultiplied alpha output (blend: ONE / ONE_MINUS_SRC_ALPHA).\n"
"    float coverage = mask * u.alpha;\n"
"    return float4(fin * coverage, coverage);\n"
"}\n"
"\n"
"// -- Blur pass (fullscreen triangle + 9-tap Gaussian, one axis) --\n"
"struct LG26BlitOut {\n"
"    float4 position [[position]];\n"
"    float2 uv;\n"
"};\n"
"vertex LG26BlitOut axs_lg26_blit_vertex(uint vid [[vertex_id]]) {\n"
"    LG26BlitOut out;\n"
"    float2 p;\n"
"    if (vid == 0)      p = float2(-1.0, -1.0);\n"
"    else if (vid == 1) p = float2(3.0, -1.0);\n"
"    else               p = float2(-1.0, 3.0);\n"
"    out.position = float4(p, 0.0, 1.0);\n"
"    out.uv = p * 0.5 + 0.5;\n"
"    return out;\n"
"}\n"
"struct LG26BlurUniforms {\n"
"    float2 dir; // in UV units\n"
"};\n"
"fragment float4 axs_lg26_blur_fragment(LG26BlitOut in [[stage_in]],\n"
"                                       constant LG26BlurUniforms &u [[buffer(0)]],\n"
"                                       texture2d<float> srcTex [[texture(0)]],\n"
"                                       sampler srcSamp [[sampler(0)]]) {\n"
"    float2 uv = in.uv;\n"
"    float4 s  = srcTex.sample(srcSamp, uv) * 0.227027;\n"
"    s += srcTex.sample(srcSamp, uv + u.dir * 1.0) * 0.194594;\n"
"    s += srcTex.sample(srcSamp, uv - u.dir * 1.0) * 0.194594;\n"
"    s += srcTex.sample(srcSamp, uv + u.dir * 2.0) * 0.121622;\n"
"    s += srcTex.sample(srcSamp, uv - u.dir * 2.0) * 0.121622;\n"
"    s += srcTex.sample(srcSamp, uv + u.dir * 3.0) * 0.054054;\n"
"    s += srcTex.sample(srcSamp, uv - u.dir * 3.0) * 0.054054;\n"
"    s += srcTex.sample(srcSamp, uv + u.dir * 4.0) * 0.016216;\n"
"    s += srcTex.sample(srcSamp, uv - u.dir * 4.0) * 0.016216;\n"
"    return s;\n"
"}\n";

static NSString *AxsLG26ShaderSourceString(void) {
    static NSString *source;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        source = [NSString stringWithUTF8String:kAxsLG26ShaderSourceC];
    });
    return source;
}

id<MTLDevice> AxsLiquidGlass26MetalDevice(void) {
    static id<MTLDevice> device;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        device = MTLCreateSystemDefaultDevice();
    });
    return device;
}

NSNotificationName const AxsLiquidGlass26MetalLibraryReadyNotification = @"com.axs.liquidglass26.metalLibraryReady";

// Cached library handle, guarded by the lock below. Written exactly once,
// after the compile finished; read by IfReady from any thread without
// ever waiting for the compile.
static os_unfair_lock axsLG26LibraryLock = OS_UNFAIR_LOCK_INIT;
static id<MTLLibrary> axsLG26LibraryCached;

id<MTLLibrary> AxsLiquidGlass26MetalLibraryIfReady(void) {
    os_unfair_lock_lock(&axsLG26LibraryLock);
    id<MTLLibrary> library = axsLG26LibraryCached;
    os_unfair_lock_unlock(&axsLG26LibraryLock);
    return library;
}

id<MTLLibrary> AxsLiquidGlass26MetalLibrary(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id<MTLDevice> device = AxsLiquidGlass26MetalDevice();
        if (device) {
            MTLCompileOptions *options = [MTLCompileOptions new];
            options.fastMathEnabled = YES;
            NSError *error = nil;
            id<MTLLibrary> library = [device newLibraryWithSource:AxsLG26ShaderSourceString() options:options error:&error];
            if (!library) {
                NSLog(@"[AxsLiquidGlass26] MSL compile failed: %@", error.localizedDescription);
            }
            os_unfair_lock_lock(&axsLG26LibraryLock);
            axsLG26LibraryCached = library;
            os_unfair_lock_unlock(&axsLG26LibraryLock);
        }
        // Wake every layout pass so hosts can upgrade from the CALayer
        // fallback as soon as the compile finished (success or failure).
        // Never post synchronously: callers may be on the utility queue.
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:AxsLiquidGlass26MetalLibraryReadyNotification object:nil];
        });
    });
    return AxsLiquidGlass26MetalLibraryIfReady();
}