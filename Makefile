TARGET := iphone:clang:16.5:16.0
ARCHS := arm64
THEOS ?= $(CURDIR)/.theos
_THEOS_RELATIVE_DATA_DIR := .build/theos
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME := KyoSC
KyoSC_FILES := Tweak.x KyoSCHooks.x KyoSCGlass.m KyoSCGlassTabBar.m KyoSCGlassPlayerViewController.m KyoSCGlassUI.x KyoSCChromaTheme.x KyoSCLyricsTiming.m KyoSCLyricsSources.m KyoSCKaraokeView.m KyoSCSettings.m
KyoSC_CFLAGS := -fobjc-arc
KyoSC_FRAMEWORKS := UIKit Foundation QuartzCore CoreData AVKit CoreText AVFoundation MediaPlayer
KyoSC_INSTALL := 0
KyoSC_INSTALL_PATH := @executable_path/Frameworks
KyoSC_LDFLAGS := -Wl,-install_name,@executable_path/Frameworks/KyoSC.dylib
include $(THEOS_MAKE_PATH)/library.mk

.PHONY: kyosc-library
kyosc-library: all
	@mkdir -p build/theos
	@cp "$(THEOS_OBJ_DIR)/KyoSC.dylib" build/theos/
