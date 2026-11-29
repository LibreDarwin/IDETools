# Copyright (C) 2026, LibreDarwin
# SPDX-License-Identifier: BSD-3-Clause
# Open-source reimplementation of Apple's xcodebuild utility, matching the scope
# of Apple's IDETools project (PROJECT:IDETools-24902), which builds the real
# tool at <Xcode>/Contents/Developer/usr/bin/xcodebuild.  Apple's XCBuild
# project (PROJECT:xcbuild-24900.0.3) is a different thing and is not built
# here.
#
# The tool locates its own Developer directory from its own path and does its
# own SDK/toolchain discovery via the common/ sources.  That is deliberate:
# Apple splits the two roles, because /usr/bin/xcodebuild is only a ~500 byte
# xcselect shim (com.apple.dt.xcode_select.xtool-shim-public) that resolves the
# Developer dir and execs the real tool.  With no shim in this tree, the tool
# has to do that work itself.
#
# Build layout: every artifact lives under build/; the final tool goes to
# build/release/ or build/debug/ per CONFIG.
#
# Portable to both GNU make and BSD make (bmake): no pattern rules, no
# ifeq/ifdef/.if conditionals and no $(if)/$(shell) functions.  Per-config
# flags come from make/<CONFIG>.mk so both make variants behave identically.
#
# xcodebuild is also built by IDETools.xcodeproj; the two build systems agree
# on where objects and products land, so either one can be used from a clean
# tree without the other having run.

CONFIG ?= release
SDK    ?= /Users/sunneva/xnuports-root/devel/xcode-tools/build/release/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.Internal.sdk
CC     := /Users/sunneva/xnuports-root/devel/xcode-tools/build/release/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang

-include make/$(CONFIG).mk

BUILD_DIR := build/$(CONFIG)
OBJDIR    := $(BUILD_DIR)/obj

# PREFIX names an *absolute* Developer directory, so the tool lands at
# $(PREFIX)/usr/bin/xcodebuild.  That path is load-bearing, not cosmetic:
# devpath.c derives the Developer directory by stripping three path components
# from its own location, so a tool installed as $(PREFIX)/bin/xcodebuild would
# resolve the Developer directory to $(PREFIX)/.. and find no SDK or toolchain
# at all.  Install into usr/bin, never bin.
#
# PREFIX must be absolute so that DESTDIR staging composes correctly; there is
# no portable "current directory" variable (GNU make has CURDIR, bmake has
# .CURDIR) and conditionals are avoided in this Makefile, so the default is
# spelled out.  For in-tree staging without staging, use:
#     make install PREFIX=build/release/Developer
PREFIX  ?= /usr/local/Developer
DESTDIR ?=

# DESTDIR is concatenated verbatim, so it must carry its own trailing slash.
STAGEDIR = $(DESTDIR)$(PREFIX)

# The loader does not live inside the Developer directory.  Apple's layout is
# Contents/Frameworks/libxcodebuildLoader.dylib, a sibling of
# Contents/Developer, because the tool under Contents/Developer/usr/bin reaches
# it as ../../../Frameworks -- which is exactly the third run path Apple's
# xcodebuild carries.  Installing it as $(PREFIX)/Frameworks would instead give
# Contents/Developer/Frameworks, off that path, where nothing can load it.
# PREFIX names Developer, so Contents is its parent; override CONTENTS_DIR
# directly when staging under a real Xcode.app bundle.
CONTENTS_DIR     ?= $(PREFIX)/..
STAGED_CONTENTS  = $(DESTDIR)$(CONTENTS_DIR)

# IDETools can fill its loader's DVT/Xcode3 entry points either from the
# sibling open-source frameworks or from Apple's frameworks.  USE_FRAMEWORKS
# selects the C substitutes (0) or the frameworks (1); FRAMEWORKS selects
# which dylibs -framework resolves to.  Both choices are plain variables so
# they work under GNU make and bmake without conditionals or $(shell).
USE_FRAMEWORKS ?= 0
FRAMEWORKS     ?= libre

FRAMEWORKS_APPLE_apple := 1
FRAMEWORKS_APPLE_libre := 0
FRAMEWORKS_APPLE = $(FRAMEWORKS_APPLE_$(FRAMEWORKS))

FRAMEWORK_PATHS_libre := -F../DVTFrameworks/build -F../Xcode3Core/build/release
FRAMEWORK_PATHS_apple := -F/Applications/Xcode.app/Contents/SharedFrameworks \
			 -F/Applications/Xcode.app/Contents/Frameworks
FRAMEWORK_PATHS = $(FRAMEWORK_PATHS_$(FRAMEWORKS))

FRAMEWORK_INCLUDES := -I../DVTFrameworks/include \
		      -I../DVTFrameworks/src/DVTFoundation/include \
		      -I../Xcode3Core/Headers

FRAMEWORK_RPATH_libre := -Wl,-rpath,@loader_path/../../../DVTFrameworks/build \
			 -Wl,-rpath,@loader_path/../../../Xcode3Core/build/release
FRAMEWORK_RPATH_apple := -Wl,-rpath,/Applications/Xcode.app/Contents/SharedFrameworks \
			 -Wl,-rpath,/Applications/Xcode.app/Contents/Frameworks
FRAMEWORK_RPATH_0 :=
FRAMEWORK_RPATH_1 := $(FRAMEWORK_RPATH_$(FRAMEWORKS))
FRAMEWORK_RPATH = $(FRAMEWORK_RPATH_$(USE_FRAMEWORKS))

FRAMEWORK_LIBS_0 :=
FRAMEWORK_LIBS_1 := -framework DVTFoundation -framework Xcode3Core
FRAMEWORK_LIBS = $(FRAMEWORK_LIBS_$(USE_FRAMEWORKS))

LOADER_OBJC_LINK_0 :=
LOADER_OBJC_LINK_1 := -fobjc-arc
LOADER_OBJC_LINK = $(LOADER_OBJC_LINK_$(USE_FRAMEWORKS))

LOADER_CC_0 := $(CC)
LOADER_CC_1 := $(CC) -x objective-c

FRAMEWORK_SEARCH_0 :=
FRAMEWORK_SEARCH_1 := $(FRAMEWORK_PATHS)
FRAMEWORK_SEARCH = $(FRAMEWORK_SEARCH_$(USE_FRAMEWORKS))

LOADER_FRAMEWORK_CFLAGS_1 := -fobjc-arc $(FRAMEWORK_INCLUDES) $(FRAMEWORK_PATHS)

CFLAGS := $(OPT) -std=c11 -DUSE_FRAMEWORKS=$(USE_FRAMEWORKS) -DFRAMEWORKS_APPLE=$(FRAMEWORKS_APPLE) -D_DARWIN_C_SOURCE -isysroot "$(SDK)" -Wall -Wextra \
	  -Wno-unused-parameter -I src/common -I src/xcodebuild

# The plist, settings and SDK code all talk to CoreFoundation; nothing else is
# linked.  xcodebuild resolves its Developer directory at runtime through
# devpath.c rather than a compiled-in prefix, so the build tree stays
# relocatable and needs no compiled-in prefix run path.
LFLAGS := -framework CoreFoundation

# The one run path the tool does carry is for the loader, which it dlopen()s as
# @rpath/libxcodebuildLoader.dylib rather than linking -- Apple's xcodebuild does
# the same and carries @executable_path/../../../Frameworks for it.  @loader_path
# comes first so the in-tree build finds the loader as a sibling, and the
# ../../../Frameworks entry covers a staged Contents/Developer/usr/bin layout.
XCODEBUILD_RPATH := -Wl,-rpath,@loader_path -Wl,-rpath,@executable_path/../../../Frameworks

XCODEBUILD_FRAMEWORK_LIBS_0 :=
XCODEBUILD_FRAMEWORK_LIBS_1 := -framework DVTSystemPrerequisites -framework Xcode3Core
XCODEBUILD_FRAMEWORK_LIBS = $(XCODEBUILD_FRAMEWORK_LIBS_$(USE_FRAMEWORKS))

XCODEBUILD_FRAMEWORK_RPATH_libre := -Wl,-rpath,@loader_path/../../../DVTFrameworks/build \
			 -Wl,-rpath,@loader_path/../../../Xcode3Core/build/release
XCODEBUILD_FRAMEWORK_RPATH_apple := -Wl,-rpath,/Applications/Xcode.app/Contents/SharedFrameworks \
			 -Wl,-rpath,/Applications/Xcode.app/Contents/Frameworks
XCODEBUILD_FRAMEWORK_RPATH_0 :=
XCODEBUILD_FRAMEWORK_RPATH_1 := $(XCODEBUILD_FRAMEWORK_RPATH_$(FRAMEWORKS))
XCODEBUILD_FRAMEWORK_RPATH = $(XCODEBUILD_FRAMEWORK_RPATH_$(USE_FRAMEWORKS))

XCODEBUILD_OBJC_LINK_0 :=
XCODEBUILD_OBJC_LINK_1 := -fobjc-arc -framework Foundation
XCODEBUILD_OBJC_LINK = $(XCODEBUILD_OBJC_LINK_$(USE_FRAMEWORKS))

# The loader additionally links Foundation, matching Apple's, which declares
# the same NSString-typed entry points.  Its version is pinned to 1.0.0 for the
# same reason: Apple's install name carries compatibility/current version 1.0.0
# and consumers check it.
LOADER_LFLAGS := $(LFLAGS) -framework Foundation $(FRAMEWORK_SEARCH) $(FRAMEWORK_LIBS) $(FRAMEWORK_RPATH) -Wl,-rpath,@loader_path
LOADER_VERSION := -compatibility_version 1.0.0 -current_version 1.0.0

XCODEBUILD := $(BUILD_DIR)/xcodebuild

# xcindex-test is the third IDETools product: the driver that exercises the
# build system APIs the index service talks to.  It shares the project model
# with xcodebuild (project.c) and the same path helpers, but does not link
# the loader and needs no Developer-directory discovery, so it carries only
# the objects it actually reaches.
XCINDEXTEST := $(BUILD_DIR)/xcindex-test

XCINDEXTEST_OBJS := $(OBJDIR)/xcindex-test.o $(OBJDIR)/project.o \
		    $(OBJDIR)/cfplist.o $(OBJDIR)/devpath.o $(OBJDIR)/sdkpath.o \
		    $(OBJDIR)/xcpath.o

# The loader is the second IDETools product: a dylib that owns the entry point
# so a tool can re-exec itself with DYLD_IMAGE_SUFFIX=_asan and have dyld bind
# the _asan twins of its own dylibs.  It is C with a CoreFoundation surface, and
# NSString arguments are CFStringRef by toll-free bridging, so the ABI is the
# one Apple's Objective-C entry points expose.
#
# The tool deliberately does not link it.  Apple's xcodebuild neither links nor
# imports the loader -- it is dlopen'd, and its run paths exist for
# DVTSystemPrerequisites -- so linking it here would make the tool refuse to
# start whenever the loader was not installed alongside it.
LOADER := $(BUILD_DIR)/libxcodebuildLoader.dylib

LOADER_OBJ_0 := $(OBJDIR)/xcodebuildLoader.o
LOADER_OBJ_1 := $(OBJDIR)/xcodebuildLoader_frameworks.o
LOADER_OBJS := $(LOADER_OBJ_$(USE_FRAMEWORKS))

# Every object below is reached: the six xcodebuild/ files are the tool
# itself, and the four common/ files are the SDK/toolchain locator, the
# Developer-dir resolver, the property-list reader both of them consult, and
# a path helper.
# Reading a plist goes through CoreFoundation, which the tool already links,
# so there is no parser here.
XCODEBUILD_OBJS := $(OBJDIR)/xcodebuild.o $(OBJDIR)/build.o $(OBJDIR)/project.o \
		   $(OBJDIR)/settings.o $(OBJDIR)/ini.o $(OBJDIR)/index.o
COMMON_OBJS     := $(OBJDIR)/cfplist.o $(OBJDIR)/devpath.o $(OBJDIR)/sdkpath.o \
		   $(OBJDIR)/xcpath.o

SYSTEMPREREQ_OBJ_0 :=
SYSTEMPREREQ_OBJ_1 := $(OBJDIR)/systemPrerequisites.o
SYSTEMPREREQ_OBJ = $(SYSTEMPREREQ_OBJ_$(USE_FRAMEWORKS))

XCODEBUILD_MAIN_OBJ_0 :=
XCODEBUILD_MAIN_OBJ_1_apple :=
XCODEBUILD_MAIN_OBJ_1_libre := $(OBJDIR)/xcodebuildMain.o
XCODEBUILD_MAIN_OBJ_1 = $(XCODEBUILD_MAIN_OBJ_1_$(FRAMEWORKS))
XCODEBUILD_MAIN_OBJ = $(XCODEBUILD_MAIN_OBJ_$(USE_FRAMEWORKS))

XCODEBUILD_ALL_OBJS := $(XCODEBUILD_OBJS) $(COMMON_OBJS) $(SYSTEMPREREQ_OBJ) \
		       $(XCODEBUILD_MAIN_OBJ)

all: $(XCODEBUILD) $(LOADER) $(XCINDEXTEST)

$(XCODEBUILD): $(XCODEBUILD_ALL_OBJS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(XCODEBUILD_OBJC_LINK) -o $@ $(XCODEBUILD_ALL_OBJS) \
	  $(LFLAGS) $(FRAMEWORK_SEARCH) $(XCODEBUILD_FRAMEWORK_LIBS) \
	  $(XCODEBUILD_RPATH) $(XCODEBUILD_FRAMEWORK_RPATH)

$(XCINDEXTEST): $(XCINDEXTEST_OBJS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) -o $@ $(XCINDEXTEST_OBJS) $(LFLAGS)

$(LOADER): $(LOADER_OBJS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(LOADER_OBJC_LINK) -dynamiclib -install_name @rpath/Frameworks/libxcodebuildLoader.dylib \
	  $(LOADER_VERSION) -o $@ $(LOADER_OBJS) $(LOADER_LFLAGS)

$(OBJDIR)/xcodebuildLoader.o: src/loader/xcodebuildLoader.c src/loader/xcodebuildLoader.h
	@mkdir -p $(OBJDIR)
	$(LOADER_CC_0) $(CFLAGS) -I src/loader -c -o $@ src/loader/xcodebuildLoader.c

$(OBJDIR)/xcodebuildLoader_frameworks.o: src/loader/xcodebuildLoader.c src/loader/xcodebuildLoader.h
	@mkdir -p $(OBJDIR)
	$(LOADER_CC_1) $(CFLAGS) -I src/loader $(LOADER_FRAMEWORK_CFLAGS_1) -c -o $@ src/loader/xcodebuildLoader.c

$(OBJDIR)/xcodebuild.o: src/xcodebuild/xcodebuild.c src/xcodebuild/xcodebuild.h \
                        src/common/cfplist.h src/common/devpath.h src/common/xcpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/xcodebuild.c

$(OBJDIR)/systemPrerequisites.o: src/xcodebuild/systemPrerequisites.m
	@mkdir -p $(OBJDIR)
	$(CC) -x objective-c $(CFLAGS) -fobjc-arc \
	  -I../DVTFrameworks/src/DVTSystemPrerequisites/include $(FRAMEWORK_PATHS) \
	  -c -o $@ src/xcodebuild/systemPrerequisites.m

$(OBJDIR)/xcodebuildMain.o: src/xcodebuild/xcodebuildMain.m src/loader/xcodebuildLoader.h
	@mkdir -p $(OBJDIR)
	$(CC) -x objective-c $(CFLAGS) -fobjc-arc $(FRAMEWORK_INCLUDES) \
	  $(FRAMEWORK_PATHS) -I src/loader -c -o $@ src/xcodebuild/xcodebuildMain.m

$(OBJDIR)/build.o: src/xcodebuild/build.c src/xcodebuild/xcodebuild.h \
                   src/xcodebuild/project.h src/common/xcpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/build.c

$(OBJDIR)/project.o: src/xcodebuild/project.c src/xcodebuild/project.h \
                     src/xcodebuild/xcodebuild.h src/common/sdkpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/project.c

$(OBJDIR)/settings.o: src/xcodebuild/settings.c src/xcodebuild/xcodebuild.h \
                      src/xcodebuild/ini.h src/common/sdkpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/settings.c

$(OBJDIR)/ini.o: src/xcodebuild/ini.c src/xcodebuild/ini.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/ini.c

$(OBJDIR)/index.o: src/xcodebuild/index.c src/xcodebuild/xcodebuild.h \
                    src/xcodebuild/project.h src/common/cfplist.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcodebuild/index.c

$(OBJDIR)/xcindex-test.o: src/xcindex-test/xcindex-test.c src/xcindex-test/xcindex-help.h \
                           src/xcodebuild/project.h src/common/xcpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/xcindex-test/xcindex-test.c

$(OBJDIR)/xcpath.o: src/common/xcpath.c src/common/xcpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/common/xcpath.c

$(OBJDIR)/cfplist.o: src/common/cfplist.c src/common/cfplist.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/common/cfplist.c

$(OBJDIR)/devpath.o: src/common/devpath.c src/common/devpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/common/devpath.c

$(OBJDIR)/sdkpath.o: src/common/sdkpath.c src/common/cfplist.h src/common/sdkpath.h
	@mkdir -p $(OBJDIR)
	$(CC) $(CFLAGS) -c -o $@ src/common/sdkpath.c

install: all
	@case "$(DESTDIR)" in ""|*/) ;; *) \
	  echo "install: DESTDIR must end with '/', got '$(DESTDIR)'" >&2; exit 1 ;; \
	esac
	install -d $(STAGEDIR)/usr/bin
	install -d $(STAGED_CONTENTS)/Frameworks
	install -m 0755 $(XCODEBUILD) $(STAGEDIR)/usr/bin/xcodebuild
	install -m 0755 $(LOADER) $(STAGED_CONTENTS)/Frameworks/libxcodebuildLoader.dylib

# The tests drive the built tool and check it against the project's own pbxproj
# and the SDKs' own SDKSettings.plist, never against Apple's xcodebuild, so
# they need no Xcode.  TOOL is passed rather than assumed because the tool's
# path follows CONFIG.
test: all
	@TOOL=$(XCODEBUILD) IDETOOLS_FRAMEWORKS=$(FRAMEWORKS) sh tests/run.sh

framework-swap:
	@sh tools/framework-swap.sh

# The parity tests are the opposite: they diff the reimplementation against
# Apple's own xcindex-test, so they need Xcode, and they are not part of
# `test`.  They are byte-for-byte, with only timings normalised away.
parity: all
	@MINE=$(XCINDEXTEST) sh tests/xcindex-parity.sh

# Likewise for -showBuildSettingsForIndex, which has a different oracle: Apple's
# xcodebuild rather than its xcindex-test, and whose settings the reimplementation
# reads itself rather than being handed.
forindex-parity: all
	@MINE=$(XCODEBUILD) sh tests/forindex-parity.sh

clean:
	rm -rf build

.PHONY: all install clean test framework-swap parity
