TARGET := iphone:clang:latest:16.0
ARCHS := arm64
INSTALL_TARGET_PROCESSES = SpringBoard VideoPlayer Camera Photos

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := Pocuoscam

Pocuoscam_FILES := Tweak.xm PSVideoSource.m
Pocuoscam_CFLAGS := -fobjc-arc -Wno-nullability-completeness
Pocuoscam_FRAMEWORKS := AVFoundation UIKit CoreMedia MediaPlayer

include $(THEOS_MAKE_PATH)/tweak.mk