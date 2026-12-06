ARCHS = arm64e
TARGET = iphone:clang:latest:17.0
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = SpringBoard
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = AODNotify
AODNotify_FILES = Tweak.m
AODNotify_CFLAGS = -fobjc-arc
AODNotify_FRAMEWORKS = UIKit Foundation
include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += preferences
include $(THEOS_MAKE_PATH)/aggregate.mk
