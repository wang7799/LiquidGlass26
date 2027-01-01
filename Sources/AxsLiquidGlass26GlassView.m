#import "AxsLiquidGlass26GlassView.h"

@interface AxsLiquidGlass26GlassView ()
@property (nonatomic, strong) CAGradientLayer *tintLayer;
@property (nonatomic, strong) CAGradientLayer *specularLayer;
@property (nonatomic, strong) CAShapeLayer *rimLayer;
// Cached inputs; refresh() compares against applied* and early-outs, so
// repeated layoutSubviews calls (icon paging, jiggle, dock shifts) do no
// layer work at all unless something actually changed.
@property (nonatomic, assign) CGFloat lastIntensity;
@property (nonatomic, assign) CGFloat lastTint;
@property (nonatomic, assign) CGFloat lastSpecular;
@property (nonatomic, assign) CGFloat lastCornerRadius;
@property (nonatomic, assign) CGFloat appliedIntensity;
@property (nonatomic, assign) CGFloat appliedTint;
@property (nonatomic, assign) CGFloat appliedSpecular;
@property (nonatomic, assign) CGFloat appliedRadius;
@property (nonatomic, assign) CGRect appliedBounds;
@end

@implementation AxsLiquidGlass26GlassView

- (instancetype)init {
    self = [super init];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        // Clip the three sheets to the rounded rect; no shadow (per-icon
        // shadows were extra offscreen passes for little visual gain).
        self.layer.masksToBounds = YES;

        _tintLayer = [CAGradientLayer layer];
        _tintLayer.startPoint = CGPointMake(0.15, 0.0);
        _tintLayer.endPoint = CGPointMake(0.85, 1.0);
        [self.layer addSublayer:_tintLayer];

        _specularLayer = [CAGradientLayer layer];
        _specularLayer.startPoint = CGPointMake(0.5, 0.0);
        _specularLayer.endPoint = CGPointMake(0.5, 1.0);
        [self.layer addSublayer:_specularLayer];

        _rimLayer = [CAShapeLayer layer];
        _rimLayer.fillColor = [UIColor clearColor].CGColor;
        _rimLayer.lineWidth = 1.0;
        [self.layer addSublayer:_rimLayer];

        _lastIntensity = 1.0;
        _lastTint = 1.0;
        _lastSpecular = 1.0;
        _appliedIntensity = -1.0; // force the first refresh
        _appliedTint = -1.0;
        _appliedSpecular = -1.0;
        _appliedRadius = -1.0;
    }
    return self;
}

- (void)axs_liquidglass26_updateWithIntensity:(CGFloat)intensity
                                         tint:(CGFloat)tintStrength
                                     specular:(CGFloat)specularStrength
                                 cornerRadius:(CGFloat)cornerRadius {
    _lastIntensity = fmax(0.0, fmin(2.0, intensity));
    _lastTint = fmax(0.0, fmin(2.0, tintStrength));
    _lastSpecular = fmax(0.0, fmin(2.0, specularStrength));
    _lastCornerRadius = fmax(0.0, cornerRadius);
    [self axs_liquidglass26_refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self axs_liquidglass26_refresh];
}

- (void)axs_liquidglass26_refresh {
    CGRect bounds = self.bounds;
    CGFloat intensity = _lastIntensity;
    if (intensity <= 0.01 || bounds.size.width < 2.0 || bounds.size.height < 2.0) {
        if (self.alpha != 0.0) self.alpha = 0.0;
        return;
    }
    self.alpha = 1.0;

    CGFloat maxRadius = MIN(bounds.size.width, bounds.size.height) * 0.5;
    CGFloat radius = MIN(maxRadius, _lastCornerRadius * (0.6 + 0.4 * MIN(intensity, 1.5)));

    BOOL geometryChanged = !CGRectEqualToRect(bounds, _appliedBounds)
                        || fabs(radius - _appliedRadius) > 0.25;
    BOOL styleChanged = fabs(intensity - _appliedIntensity) > 0.001
                     || fabs(_lastTint - _appliedTint) > 0.001
                     || fabs(_lastSpecular - _appliedSpecular) > 0.001;
    if (!geometryChanged && !styleChanged) return;

    self.layer.cornerRadius = radius;

    _tintLayer.frame = bounds;
    _tintLayer.cornerRadius = radius;
    _specularLayer.frame = bounds;
    _specularLayer.cornerRadius = radius;

    CGFloat t = MIN(intensity, 2.0);

    // Neutral glass tint: milky white, slightly cooler and weaker at the
    // bottom. Alpha stays readable-over-content at default settings.
    CGFloat tintAlpha = fmin(0.50, (0.10 + 0.08 * t) * _lastTint);
    _tintLayer.colors = @[
        (id)[[UIColor colorWithWhite:1.0 alpha:tintAlpha] CGColor],
        (id)[[UIColor colorWithRed:0.92 green:0.95 blue:1.0 alpha:tintAlpha * 0.55] CGColor],
        (id)[[UIColor colorWithWhite:1.0 alpha:tintAlpha * 0.30] CGColor],
    ];
    _tintLayer.locations = @[@0.0, @0.55, @1.0];

    // Specular: bright top rim fading out by half height — the iOS 26
    // "light catching the glass edge" cue.
    CGFloat specAlpha = fmin(0.85, (0.28 + 0.16 * t) * _lastSpecular);
    _specularLayer.colors = @[
        (id)[[UIColor colorWithWhite:1.0 alpha:specAlpha] CGColor],
        (id)[[UIColor colorWithWhite:1.0 alpha:specAlpha * 0.35] CGColor],
        (id)[[UIColor colorWithWhite:1.0 alpha:0.0] CGColor],
    ];
    _specularLayer.locations = @[@0.0, @0.28, @0.5];

    // Rim light: 1px inner stroke outlining the sheet.
    CGFloat rimAlpha = 0.18 + 0.18 * t; // 0.18 .. 0.54
    _rimLayer.strokeColor = [[UIColor colorWithWhite:1.0 alpha:rimAlpha] CGColor];
    if (geometryChanged) {
        CGFloat inset = 0.75;
        _rimLayer.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(bounds, inset, inset)
                                                    cornerRadius:MAX(0.0, radius - inset)].CGPath;
        _appliedBounds = bounds;
        _appliedRadius = radius;
    }
    _appliedIntensity = intensity;
    _appliedTint = _lastTint;
    _appliedSpecular = _lastSpecular;
}

@end