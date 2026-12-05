TARGET := iphone:clang:latest:16.0
ARCHS := arm64
INSTALL_TARGET_PROCESSES = SpringBoard VideoPlayer Camera Photos

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := FreeCam

FreeCam_FILES := Tweak.xm FCSources.m
FreeCam_CFLAGS := -fobjc-arc
FreeCam_FRAMEWORKS := AVFoundation UIKit CoreMedia
FreeCam_PRIVATE_FRAMEWORKS :=

include $(THEOS_MAKE_PATH)/tweak.mk