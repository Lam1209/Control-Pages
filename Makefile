# Control Pages - Trung tâm điều khiển nhiều trang cho iOS 16
#
#   Bản RootHide:  make package FINALPACKAGE=1
#   Bản rootless:  make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
#
# iPhone X chỉ cần arm64. Từ iPhone XS trở lên cần thêm ARCHS="arm64 arm64e", và phần arm64e chỉ build
# đúng được trên macOS. GitHub Actions trong repo này lo việc đó.

export THEOS_PACKAGE_SCHEME ?= roothide
export ARCHS ?= arm64
export TARGET = iphone:clang:16.5:16.0
export THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

# Số phiên bản chỉ khai báo ở file control; nhật ký chẩn đoán lấy lại từ đó.
CP_VERSION := $(shell sed -n 's/^Version: *//p' control)

TWEAK_NAME = ControlPages
ControlPages_FILES = $(wildcard Sources/*.m) Sources/CPGrid.c
ControlPages_CFLAGS = -fobjc-arc -Wno-undeclared-selector -Wno-deprecated-declarations -DCP_VERSION='"$(CP_VERSION)"'
ControlPages_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore AVFoundation CydiaSubstrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
