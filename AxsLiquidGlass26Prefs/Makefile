include ../AxsLiquidGlass26Build.mk
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = AxsLiquidGlass26Prefs
AxsLiquidGlass26Prefs_FILES = $(wildcard *.m)
AxsLiquidGlass26Prefs_CFLAGS = -fobjc-arc -I../Sources
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
AxsLiquidGlass26Prefs_CFLAGS += -DTHEOS_PACKAGE_SCHEME_ROOTHIDE
endif
AxsLiquidGlass26Prefs_FRAMEWORKS = UIKit Foundation CoreFoundation
AxsLiquidGlass26Prefs_PRIVATE_FRAMEWORKS = Preferences
AxsLiquidGlass26Prefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
