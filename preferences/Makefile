TARGET = iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
include $(THEOS)/makefiles/common.mk
BUNDLE_NAME = AODNotifyPrefs
AODNotifyPrefs_FILES = ANRootListController.m
AODNotifyPrefs_FRAMEWORKS = UIKit Foundation
AODNotifyPrefs_PRIVATE_FRAMEWORKS = Preferences
AODNotifyPrefs_INSTALL_PATH = /Library/PreferenceBundles
AODNotifyPrefs_CFLAGS = -fobjc-arc
AODNotifyPrefs_LDFLAGS += -F$(THEOS)/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks
include $(THEOS_MAKE_PATH)/bundle.mk
