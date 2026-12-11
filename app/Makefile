# OriginLiquid Editor — companion application (rootless)
#
# Built as part of the same package as the tweak: Scripts/build.sh stages the
# resulting .app into ../layout/Applications before the tweak package is made.

export ARCHS = arm64
export TARGET = iphone:clang:latest:16.0
export THEOS_PACKAGE_SCHEME = rootless
export DEBUG = 0

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = OriginLiquidEditor

OriginLiquidEditor_FILES = \
	main.m \
	OLAppDelegate.m \
	OLUI.m \
	OLL10n.m \
	OLHomeViewController.m \
	OLThemesViewController.m \
	OLEffectsViewController.m \
	OLSettingsViewController.m \
	OLEditorViewController.m \
	OLMaskEditorViewController.m \
	OLPreviewView.m \
	../Shared/OLConstants.mm \
	../Shared/OLNotifications.mm \
	../Shared/OLProject.mm \
	../Shared/OLProjectStore.mm \
	../Shared/OLZip.mm \
	../Core/OLConfiguration.mm \
	../Core/OLStateMachine.cpp \
	../Core/OLCompatibility.mm \
	../Core/OLSafeMode.mm \
	../Core/OLLogger.mm \
	../Engine/OLGeometry.cpp \
	../Engine/Physics/OLPhysicsEngine.cpp \
	../Engine/Physics/OLSpringSimulation.cpp \
	../Engine/Physics/OLWaveSimulation.cpp \
	../Engine/Input/OLInputFilter.cpp \
	../Engine/Input/OLMotionController.mm \
	../Engine/Mask/OLMaskEngine.mm \
	../Engine/Renderer/OLMetalRenderer.mm \
	../Engine/Renderer/OLMetalView.mm \
	../Engine/Renderer/OLShaderLibrary.mm \
	../Engine/Renderer/OLRenderScheduler.mm \
	../Engine/Performance/OLPerformance.mm

OriginLiquidEditor_CFLAGS = -I. -I.. -I../Shared -I../Core -I../Hooks 	-I../Engine -I../Engine/Physics -I../Engine/Input -I../Engine/Mask 	-I../Engine/Renderer -I../Engine/Performance

OriginLiquidEditor_OBJCFLAGS = -fobjc-arc -Wno-deprecated-declarations
OriginLiquidEditor_OBJCCFLAGS = -fobjc-arc -std=c++17 -Wno-deprecated-declarations
OriginLiquidEditor_CCFLAGS = -std=c++17 -fno-exceptions -fno-rtti

OriginLiquidEditor_FRAMEWORKS = UIKit Foundation QuartzCore Metal MetalKit CoreMotion CoreGraphics ImageIO PhotosUI UniformTypeIdentifiers IOKit
OriginLiquidEditor_LIBRARIES = z
OriginLiquidEditor_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
