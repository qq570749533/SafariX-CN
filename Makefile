DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64e
TARGET = iphone:clang:16.5:15.0
THEOS ?= $(HOME)/theos

include $(THEOS)/makefiles/common.mk

# 打包走 scripts/pack-deb.sh（免 brew/dpkg），make 只负责编译
TWEAK_NAME = SafariX_CN
SafariX_CN_FILES = Sources/SafariX_CN.m
SafariX_CN_CFLAGS = -fno-objc-arc -Wno-deprecated-declarations -Os
SafariX_CN_FRAMEWORKS = UIKit Foundation
SafariX_CN_LDFLAGS = -install_name @loader_path/.jbroot/Library/MobileSubstrate/DynamicLibraries/SafariX_CN.dylib -dead_strip

include $(THEOS)/makefiles/tweak.mk
