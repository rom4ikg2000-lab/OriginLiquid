# OriginLiquid — rootless Theos tweak
#
# Build:
#   make clean
#   make package THEOS_PACKAGE_SCHEME=rootless ARCHS=arm64
#
# See Docs/BUILD.md for the full environment description.

export ARCHS = arm64
export TARGET = iphone:clang:latest:16.0
export THEOS_PACKAGE_SCHEME = rootless
export DEBUG = 0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OriginLiquid

OriginLiquid_FILES = \
	Hooks/SpringBoard.xm \
	Hooks/OLWallpaperAdapter.mm \
	Core/OLController.mm \
	Core/OLConfiguration.mm \
	Core/OLStateMachine.cpp \
	Core/OLCompatibility.mm \
	Core/OLSafeMode.mm \
	Core/OLLifecycle.mm \
	Core/OLLogger.mm \
	Shared/OLConstants.mm \
	Shared/OLNotifications.mm \
	Shared/OLProject.mm \
	Shared/OLProjectStore.mm \
	Shared/OLZip.mm \
	Engine/OLGeometry.cpp \
	Engine/Physics/OLPhysicsEngine.cpp \
	Engine/Physics/OLSpringSimulation.cpp \
	Engine/Physics/OLWaveSimulation.cpp \
	Engine/Input/OLInputFilter.cpp \
	Engine/Input/OLMotionController.mm \
	Engine/Mask/OLMaskEngine.mm \
	Engine/Renderer/OLMetalRenderer.mm \
	Engine/Renderer/OLMetalView.mm \
	Engine/Renderer/OLShaderLibrary.mm \
	Engine/Renderer/OLRenderScheduler.mm \
	Engine/Performance/OLPerformance.mm

OriginLiquid_CFLAGS = -I. -IShared -ICore -IHooks 	-IEngine -IEngine/Physics -IEngine/Input -IEngine/Mask 	-IEngine/Renderer -IEngine/Performance

OriginLiquid_OBJCFLAGS = -fobjc-arc -Wno-deprecated-declarations
OriginLiquid_OBJCCFLAGS = -fobjc-arc -std=c++17 -Wno-deprecated-declarations
OriginLiquid_CCFLAGS = -std=c++17 -fno-exceptions -fno-rtti

OriginLiquid_FRAMEWORKS = UIKit Foundation QuartzCore Metal MetalKit CoreMotion CoreGraphics ImageIO IOKit
OriginLiquid_LIBRARIES = z
OriginLiquid_LDFLAGS = -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
