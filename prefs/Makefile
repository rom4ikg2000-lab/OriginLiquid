# OriginLiquid PreferenceBundle — the Settings.app pane.
#
# Installed to <prefix>/Library/PreferenceBundles and loaded by
# PreferenceLoader (present on the target device: preferenceloader 2.2.8).

BUNDLE_NAME = OriginLiquidPrefs
export ARCHS = arm64
export TARGET = iphone:clang:latest:16.0
export THEOS_PACKAGE_SCHEME = rootless
export DEBUG = 0

include $(THEOS)/makefiles/common.mk

OriginLiquidPrefs_INSTALL_PATH = /Library/PreferenceBundles

OriginLiquidPrefs_FILES = \
	OLRootListController.m \
	../Core/OLConfiguration.mm \
	../Core/OLCompatibility.mm \
	../Core/OLLogger.mm \
	../Shared/OLConstants.mm \
	../Shared/OLNotifications.mm

OriginLiquidPrefs_CFLAGS = -I. -I.. -I../Shared -I../Core
OriginLiquidPrefs_OBJCFLAGS = -fobjc-arc -Wno-deprecated-declarations
OriginLiquidPrefs_OBJCCFLAGS = -fobjc-arc -std=c++17 -Wno-deprecated-declarations

OriginLiquidPrefs_FRAMEWORKS = UIKit Foundation IOKit Metal
OriginLiquidPrefs_PRIVATE_FRAMEWORKS = Preferences
OriginLiquidPrefs_LIBRARIES = z

include $(THEOS_MAKE_PATH)/bundle.mk
