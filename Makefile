ARCHS = arm64 arm64e
TARGET = iphone:clang:latest:15.0
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AMapNoAds
AMapNoAds_FILES = Tweak.xm Sources/AMRuleRuntime.m Sources/AMLifecycleGate.m Sources/AMScanMetrics.m Sources/AMMutationPolicy.m Sources/AMCollectionCollapse.m Sources/AMMutationPlan.m Sources/AMModelFilter.m Sources/AMPageConvergence.m Sources/AMRuleHealth.m Sources/AMConvergenceController.m Sources/AMLightScan.m Sources/AMSafetyController.m Sources/AMPreflight.m Sources/AMReleaseGate.m
AMapNoAds_CFLAGS = -fobjc-arc -Wall -Wno-unused-function -Wno-unused-variable
AMapNoAds_FRAMEWORKS = Foundation UIKit CoreGraphics ImageIO QuartzCore WebKit Security SceneKit
AMapNoAds_LIBRARIES += sqlite3 z c++
AM_FLEX_DIR := $(THEOS_PROJECT_DIR)/.theos/amap-flex
AMapNoAds_LDFLAGS += -Wl,-force_load,$(AM_FLEX_DIR)/libFLEX.a

include $(THEOS_MAKE_PATH)/tweak.mk

before-all::
	@bash "$(THEOS_PROJECT_DIR)/scripts/build-flex-cn.sh" "$(AM_FLEX_DIR)"
