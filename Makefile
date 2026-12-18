DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64e
TARGET = iphone:clang:16.5:15.0
THEOS ?= /home/user/theos

include $(THEOS)/makefiles/common.mk

# 打包后端用 dpkg-deb，control/data 两个 tar 都走 xz（dm.pl 默认 control 用 gzip）
_THEOS_PLATFORM_DPKG_DEB = $(THEOS_PROJECT_DIR)/scripts/dpkg-deb-root
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = xz

TWEAK_NAME = SafariX_CN
SafariX_CN_FILES = Sources/SafariX_CN.m
SafariX_CN_CFLAGS = -fno-objc-arc -fno-stack-protector -Wno-deprecated-declarations -Os
SafariX_CN_FRAMEWORKS = UIKit Foundation
SafariX_CN_LDFLAGS = -install_name @loader_path/.jbroot/Library/MobileSubstrate/DynamicLibraries/SafariX_CN.dylib -dead_strip

include $(THEOS)/makefiles/tweak.mk
