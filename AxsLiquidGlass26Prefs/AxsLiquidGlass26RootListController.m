#import "AxsLiquidGlass26RootListController.h"
#import "AxsLiquidGlass26Preferences.h"
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>
#import "AxsLiquidGlass26SliderCell.h"

@interface AxsLiquidGlass26RootListController () <AxsLiquidGlass26SliderCellHandler>
@end

@implementation AxsLiquidGlass26RootListController

- (NSMutableArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *items = [[self loadSpecifiersFromPlistName:@"AxsLiquidGlass26Root"
                                                           target:self] mutableCopy];
        PSSpecifier *aboutGroup = [PSSpecifier preferenceSpecifierNamed:@"关于我们" target:self
                     set:nil get:nil detail:nil cell:PSGroupCell edit:nil];
        // Show the loaded bundle version so users can tell which build is running.
        NSString *version = [[NSBundle bundleForClass:[self class]] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"unknown";
        [aboutGroup setProperty:[@"v" stringByAppendingString:version] forKey:@"footerText"];
        [items addObject:aboutGroup];
        [self axs_liquidglass26_addButton:@"恢复默认外观" action:@selector(axs_liquidglass26_resetAppearance:) to:items];
        [self axs_liquidglass26_addButton:@"Sileo 越狱源" action:@selector(axs_liquidglass26_openRepository:) to:items];
        [self axs_liquidglass26_addButton:@"TG分享频道" action:@selector(axs_liquidglass26_openTelegram:) to:items];
        [self axs_liquidglass26_addButton:@"QQ交流群组" action:@selector(axs_liquidglass26_openQQ:) to:items];
        _specifiers = items;
    }
    return _specifiers;
}

- (void)axs_liquidglass26_addButton:(NSString *)title action:(SEL)action to:(NSMutableArray *)items {
    PSSpecifier *item = [PSSpecifier preferenceSpecifierNamed:title target:self
                          set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
    item.buttonAction = action;
    [items addObject:item];
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length == 0) return nil;
    return axs_liquidglass26_readPreferences()[key] ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (key.length == 0) return;
    NSError *error = nil;
    if (!axs_liquidglass26_writePreference(key, value, &error)) {
        // cfprefsd has no recoverable in-process error path; resync the UI
        // from persisted state silently instead of showing a misleading alert.
        [self reloadSpecifiers];
    }
}

- (void)axs_liquidglass26_openURL:(NSURL *)url fallback:(NSURL *)fallback {
    if (!url) return;
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
        if (success) return;
        if (fallback) {
            [self axs_liquidglass26_openURL:fallback fallback:nil];
        } else {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法打开链接"
                message:@"请确认已安装对应应用。" preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
        }
    }];
}

// One-tap reset of the four appearance sliders back to defaults; the tweak
// picks this up live via the preferences-changed notification.
- (void)axs_liquidglass26_resetAppearance:(id)sender {
    NSError *error = nil;
    // Plain C call expressions, NOT [func(...)] statement forms: clang's
    // ObjC parser misreads a bracketed C function call as a message send
    // ("expected identifier" at the closing bracket) in statement position.
    (void)axs_liquidglass26_writePreference(@"intensity", @(1.0), &error);
    (void)axs_liquidglass26_writePreference(@"tintStrength", @(1.0), &error);
    (void)axs_liquidglass26_writePreference(@"specularStrength", @(1.0), &error);
    (void)axs_liquidglass26_writePreference(@"iconTranslucency", @(0.6), &error);
    (void)axs_liquidglass26_writePreference(@"refractionStrength", @(1.0), &error);
    (void)axs_liquidglass26_writePreference(@"blurAmount", @(0.0), &error);
    (void)axs_liquidglass26_writePreference(@"glassOnTop", @(YES), &error);
    [self reloadSpecifiers];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已恢复默认外观"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)axs_liquidglass26_openRepository:(id)sender {
    NSString *source = @"https://axs66.github.io/pro";
    // Encode the entire URL as a path component, including its own delimiters.
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:
                              @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    NSString *encoded = [source stringByAddingPercentEncodingWithAllowedCharacters:allowed];
    NSURL *primary = [NSURL URLWithString:[@"sileo://source/" stringByAppendingString:encoded]];
    [self axs_liquidglass26_openURL:primary fallback:[NSURL URLWithString:source]];
}

- (void)axs_liquidglass26_openTelegram:(id)sender {
    [self axs_liquidglass26_openURL:[NSURL URLWithString:@"tg://resolve?domain=wxfx8"]
                   fallback:[NSURL URLWithString:@"https://t.me/wxfx8"]];
}

- (void)axs_liquidglass26_openQQ:(id)sender {
    [self axs_liquidglass26_openURL:[NSURL URLWithString:@"mqqapi://card/show_pslcard?src_type=internal&version=1&uin=678055716&card_type=group&source=qrcode"] fallback:nil];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell
    forRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([PSListController instancesRespondToSelector:_cmd]) {
        [super tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
    }
    if ([cell isKindOfClass:[AxsLiquidGlass26SliderCell class]]) {
        AxsLiquidGlass26SliderCell *sliderCell = (AxsLiquidGlass26SliderCell *)cell;
        sliderCell.handler = self;
        [sliderCell axs_liquidglass26_reloadState];
    }
}

- (double)axs_liquidglass26_sliderValueForSpecifier:(PSSpecifier *)specifier {
    id value = [self readPreferenceValue:specifier];
    return [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : 0.0;
}

- (void)axs_liquidglass26_setSliderValue:(double)value specifier:(PSSpecifier *)specifier {
    double minimum = [[specifier propertyForKey:@"min"] doubleValue];
    double maximum = [[specifier propertyForKey:@"max"] doubleValue];
    if (!isfinite(minimum)) minimum = 0.0;
    if (!isfinite(maximum) || maximum <= minimum) maximum = minimum + 1.0;
    if (!isfinite(value)) value = minimum;
    [self setPreferenceValue:@(fmax(minimum, fmin(maximum, value))) specifier:specifier];
}

@end
