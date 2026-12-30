TARGET := iphone:clang:16.5:16.0
ARCHS := arm64
THEOS ?= $(CURDIR)/.theos
_THEOS_RELATIVE_DATA_DIR := .build/theos
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME := KyoSC

KyoSC_FILES := \
	Sources/Tweak.x \
	Sources/Core/KyoSCGlassPrimitives.m \
	Sources/Core/KyoSCFlowLayer.m \
	Sources/Core/KyoSCArtworkLoader.m \
	Sources/Core/KyoSCPlaybackBridge.m \
	Sources/Core/KyoSCDownloader.m \
	Sources/Hooks/KyoSCSideloadHooks.x \
	Sources/Hooks/KyoSCAdBlockHooks.x \
	Sources/Hooks/KyoSCUpsellHooks.x \
	Sources/Theme/KyoSCChromaAmoled.x \
	Sources/Theme/KyoSCChromaGlassOverlays.x \
	Sources/UI/KyoSCGlassUI.x \
	Sources/UI/TabBar/KyoSCGlassTabBar.m \
	Sources/UI/Player/KyoSCPlayerControls.m \
	Sources/UI/Player/KyoSCGlassPlayerViewController.m \
	Sources/UI/Settings/KyoSCAppIconManager.m \
	Sources/UI/Settings/KyoSCAppIconPickerViewController.m \
	Sources/UI/Settings/KyoSCSettings.m \
	Sources/Lyrics/KyoSCLyricsTiming.m \
	Sources/Lyrics/KyoSCTTMLParser.m \
	Sources/Lyrics/KyoSCLyricsProviders.m \
	Sources/Lyrics/KyoSCLyricsManager.m \
	Sources/Lyrics/Karaoke/KyoSCKaraokeElements.m \
	Sources/Lyrics/Karaoke/KyoSCKaraokeView.m

KyoSC_CFLAGS := \
	-fobjc-arc \
	-ISources \
	-ISources/Core \
	-ISources/Hooks \
	-ISources/Theme \
	-ISources/UI \
	-ISources/UI/TabBar \
	-ISources/UI/Player \
	-ISources/UI/Settings \
	-ISources/Lyrics \
	-ISources/Lyrics/Karaoke

KyoSC_FRAMEWORKS := UIKit Foundation QuartzCore CoreData AVKit CoreText AVFoundation MediaPlayer
KyoSC_INSTALL := 0
KyoSC_INSTALL_PATH := @executable_path/Frameworks
KyoSC_LDFLAGS := -Wl,-install_name,@executable_path/Frameworks/KyoSC.dylib
include $(THEOS_MAKE_PATH)/library.mk

.PHONY: kyosc-library
kyosc-library: all
	@mkdir -p build/theos
	@cp "$(THEOS_OBJ_DIR)/KyoSC.dylib" build/theos/
