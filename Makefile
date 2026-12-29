ARCHS = arm64
TARGET = iphone:clang:latest:14.5

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = LarpTok
LarpTok_FILES = Sources/Entry.m $(wildcard Sources/Menu/*.swift Sources/Modules/*.swift \
                Sources/Feed/*.m Sources/Feed/*.c Sources/Feed/*.swift)
LarpTok_FRAMEWORKS = UIKit SwiftUI
LarpTok_CFLAGS = -fobjc-arc
LarpTok_SWIFTFLAGS = -swift-version 5
LarpTok_INSTALL_PATH = /usr/local/lib

include $(THEOS_MAKE_PATH)/library.mk
