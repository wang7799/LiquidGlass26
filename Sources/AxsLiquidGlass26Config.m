#import "AxsLiquidGlass26Config.h"
#import "AxsLiquidGlass26Preferences.h"

@interface AxsLiquidGlass26Config ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
@end

static void axs_liquidglass26_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                          CFStringRef name, const void *object, CFDictionaryRef info) {
    AxsLiquidGlass26Config *config = (__bridge AxsLiquidGlass26Config *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config axs_liquidglass26_reload];
    });
}

// Written exactly once from %ctor (dylib load, before any hook runs), read
// from the main thread afterwards — no synchronisation needed in practice.
static BOOL axsLiquidGlass26InjectionDisabledFlag = NO;

BOOL axsLiquidGlass26InjectionDisabled(void) {
    return axsLiquidGlass26InjectionDisabledFlag;
}

void axsLiquidGlass26SetInjectionDisabled(BOOL disabled) {
    axsLiquidGlass26InjectionDisabledFlag = disabled;
}

@implementation AxsLiquidGlass26Config

+ (instancetype)axs_liquidglass26_shared {
    static AxsLiquidGlass26Config *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.axs.liquidglass26.preferences", DISPATCH_QUEUE_SERIAL);
        [self axs_liquidglass26_reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, axs_liquidglass26_preferencesDidChange,
            (__bridge CFStringRef)AxsLiquidGlass26PreferencesChanged, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        // Close the window between the first read and observer registration.
        dispatch_async(_reloadQueue, ^{ [self axs_liquidglass26_reload]; });
    }
    return self;
}

- (void)axs_liquidglass26_reload {
    self.snapshot = axs_liquidglass26_readPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:AxsLiquidGlass26PreferencesChanged object:self];
    });
}

- (id)axs_liquidglass26_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    return self.snapshot[key] ?: defaultValue;
}

- (CGFloat)axs_liquidglass26_doubleForKey:(NSString *)key defaultValue:(CGFloat)defaultValue
                                      low:(CGFloat)low high:(CGFloat)high {
    id value = self.snapshot[key];
    if (![value isKindOfClass:[NSNumber class]]) return defaultValue;
    return fmax(low, fmin(high, [value doubleValue]));
}

- (CGFloat)axs_liquidglass26_tintStrength {
    return [self axs_liquidglass26_doubleForKey:@"tintStrength" defaultValue:1.0 low:0.0 high:2.0];
}

- (CGFloat)axs_liquidglass26_specularStrength {
    return [self axs_liquidglass26_doubleForKey:@"specularStrength" defaultValue:1.0 low:0.0 high:2.0];
}

- (CGFloat)axs_liquidglass26_iconTranslucency {
    return [self axs_liquidglass26_doubleForKey:@"iconTranslucency" defaultValue:0.6 low:0.0 high:1.0];
}

- (CGFloat)axs_liquidglass26_refractionStrength {
    return [self axs_liquidglass26_doubleForKey:@"refractionStrength" defaultValue:1.0 low:0.0 high:2.0];
}

- (CGFloat)axs_liquidglass26_blurAmount {
    return [self axs_liquidglass26_doubleForKey:@"blurAmount" defaultValue:0.6 low:0.0 high:1.0];
}

- (BOOL)axs_liquidglass26_glassOnTop {
    return [self axs_liquidglass26_boolForKey:@"glassOnTop" defaultValue:YES];
}

- (BOOL)axs_liquidglass26_isEnabled {
    id value = [self axs_liquidglass26_valueForKey:@"enabled" defaultValue:@(YES)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : NO;
}

- (BOOL)axs_liquidglass26_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue {
    id value = [self axs_liquidglass26_valueForKey:key defaultValue:@(defaultValue)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : defaultValue;
}

- (CGFloat)axs_liquidglass26_intensity {
    id value = [self axs_liquidglass26_valueForKey:@"intensity" defaultValue:@1.0];
    if (![value isKindOfClass:[NSNumber class]]) return 1.0;
    return fmax(0.0, fmin(2.0, [value doubleValue]));
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end
