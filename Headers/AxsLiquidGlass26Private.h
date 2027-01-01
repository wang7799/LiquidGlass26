#pragma once
#import <UIKit/UIKit.h>

// Private SpringBoard / ControlCenter classes used by the hooks.
// Only method signatures actually hooked are declared here; if a class is
// absent on a target iOS version, Logos leaves that hook inert.
//
// Target selection follows the reference project (LiquidGlass27, iya.banana
// strings): glass lives on CONTAINER views — dock platters, folder
// backgrounds, CC module containers — plus per-icon sheets on the home grid.
@interface SBIconView : UIView
@end
@interface SBIconGridView : UIView
@end
@interface SBDockView : UIView
@end
@interface SBFloatingDockPlatterView : UIView
@end
@interface SBFolderBackgroundView : UIView
@end
@interface CCUIControlCenterModuleView : UIView
@end
@interface CCUIContentModuleContainerView : UIView
@end