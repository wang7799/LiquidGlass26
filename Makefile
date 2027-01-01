DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

# Share the SDK and deployment targets with the PreferenceBundle.
include AxsLiquidGlass26Build.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AxsLiquidGlass26
AxsLiquidGlass26_FILES = $(wildcard Hooks/*.xm Sources/*.m)
AxsLiquidGlass26_CFLAGS = -fobjc-arc -I./Headers -I./Sources
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
AxsLiquidGlass26_CFLAGS += -DTHEOS_PACKAGE_SCHEME_ROOTHIDE
endif
AxsLiquidGlass26_FRAMEWORKS = UIKit Foundation CoreFoundation
AxsLiquidGlass26_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += AxsLiquidGlass26Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
