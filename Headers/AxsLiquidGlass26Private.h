#pragma once
#import <UIKit/UIKit.h>

// Private SpringBoard / ControlCenter classes used by the hooks.
// Only method signatures actually hooked are declared here; if a class is
// absent on a target iOS version, Logos leaves that hook inert.
@interface SBIconView : UIView
@end
@interface SBIconGridView : UIView
@end
@interface CCUIControlCenterModuleView : UIView
@end
