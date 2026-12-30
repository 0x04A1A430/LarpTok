ARCHS = arm64
TARGET = iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = LarpTok
LarpTok_FILES = Sources/Entry.m $(wildcard Sources/*/*.swift Sources/*/*.m Sources/*/*.c)
LarpTok_FRAMEWORKS = UIKit SwiftUI AVKit AVFoundation Security CoreGraphics CoreText UniformTypeIdentifiers Photos PhotosUI QuickLook LocalAuthentication
LarpTok_CFLAGS = -fobjc-arc
LarpTok_SWIFTFLAGS = -swift-version 5
LarpTok_INSTALL_PATH = /usr/local/lib

include $(THEOS_MAKE_PATH)/library.mk
