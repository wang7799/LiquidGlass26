#import "AxsLiquidGlass26GlassView.h"

@interface AxsLiquidGlass26GlassView ()
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIView *specularView;
@property (nonatomic, strong) CAGradientLayer *specularGradient;
@end

@implementation AxsLiquidGlass26GlassView

- (instancetype)init {
    self = [super init];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;

        _blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
        _blurView.userInteractionEnabled = NO;
        [self addSubview:_blurView];

        // Specular highlight: bright top edge fading down, like iOS 26 glass.
        _specularView = [[UIView alloc] initWithFrame:self.bounds];
        _specularView.userInteractionEnabled = NO;
        _specularView.backgroundColor = [UIColor clearColor];
        _specularGradient = [CAGradientLayer layer];
        _specularGradient.colors = @[
            (id)[UIColor colorWithRed:1.0 green:1.0 blue:1.0 alpha:0.45],
            (id)[UIColor colorWithRed:1.0 green:1.0 blue:1.0 alpha:0.12],
            (id)[UIColor colorWithRed:1.0 green:1.0 blue:1.0 alpha:0.0],
        ];
        _specularGradient.locations = @[@0.0, @0.45, @1.0];
        _specularGradient.startPoint = CGPointMake(0.5, 0.0);
        _specularGradient.endPoint = CGPointMake(0.5, 1.0);
        [_specularView.layer addSublayer:_specularGradient];
        [self addSubview:_specularView];

        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.18;
        self.layer.shadowRadius = 6.0;
        self.layer.shadowOffset = CGSizeMake(0, 3);
        _axs_liquidglass26_intensity = 1.0;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _blurView.frame = self.bounds;
    _specularView.frame = self.bounds;
    _specularGradient.frame = self.bounds;
    [self axs_liquidglass26_updateWithIntensity:_axs_liquidglass26_intensity
                                  cornerRadius:self.layer.cornerRadius];
}

- (void)axs_liquidglass26_updateWithIntensity:(CGFloat)intensity cornerRadius:(CGFloat)cornerRadius {
    intensity = fmax(0.0, fmin(2.0, intensity));
    _axs_liquidglass26_intensity = intensity;
    if (intensity <= 0.01) {
        self.alpha = 0.0;
        return;
    }
    self.alpha = 1.0;
    CGFloat radius = fmax(0.0, cornerRadius * (0.6 + 0.4 * intensity));
    self.layer.cornerRadius = radius;
    _blurView.layer.cornerRadius = radius;
    _blurView.layer.masksToBounds = YES;
    self.layer.masksToBounds = NO; // keep shadow visible
    _blurView.layer.masksToBounds = YES;
    self.layer.borderWidth = 0.75;
    self.layer.borderColor = [UIColor colorWithRed:1.0 green:1.0 blue:1.0
                                            alpha:0.25 + 0.25 * intensity].CGColor;
    _blurView.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10 * intensity];
    self.layer.shadowOpacity = 0.12 + 0.08 * intensity;
    self.layer.shadowRadius = 4.0 + 2.0 * intensity;
}

- (void)axs_liquidglass26_setPressed:(BOOL)pressed animated:(BOOL)animated {
    CGFloat scale = pressed ? 0.93 : 1.0;
    if (!animated) {
        self.transform = CGAffineTransformMakeScale(scale, scale);
        return;
    }
    // Liquid spring: under-damped, overshoots slightly then settles.
    [UIView animateWithDuration:0.45 delay:0.0 usingSpringWithDamping:0.55
     initialSpringVelocity:0.0 options:UIViewAnimationOptionCurveLinear
     animations:^{
        self.transform = CGAffineTransformMakeScale(scale, scale);
     } completion:nil];
}

@end
