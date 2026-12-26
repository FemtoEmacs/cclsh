.DEFAULT_GOAL := all
SBCL ?= sbcl
SBCL_FLAGS ?= --dynamic-space-size 2048
UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
PREFIX ?= /usr/local
APPSDIR ?= $(if $(strip $(DESTDIR)),/Applications,$(shell sh scripts/macos-app-location))
else
PREFIX ?= $(HOME)/.local
APPSDIR ?= $(HOME)/Applications
endif
BINDIR ?= $(PREFIX)/bin
LIBDIR = $(BINDIR)/../lib/cclsh
DATADIR = $(BINDIR)/../share/cclsh
DESTDIR ?=
# Lean checks the theorems in Lean/. make records the folder of the
# lean program (from PATH, else ~/.elan/bin) and cclsh adds it to PATH.
LEAN_DIR := $(shell p=$$(command -v lean 2>/dev/null) || p="$$HOME/.elan/bin/lean"; test -x "$$p" && dirname "$$p")
# Keep the builder's Lean directory when sudo installs an existing build.
ifeq ($(UNAME_S),Darwin)
ifneq ($(strip $(SUDO_USER)),)
ifneq ($(wildcard build/lean-dir),)
LEAN_DIR := $(shell cat build/lean-dir)
endif
endif
endif
SOURCES := $(shell find source vendor scripts -type f \( -name '*.lisp' -o -name '*.asd' -o -name '*.c' -o -name '*.h' \)) cclsh.asd VERSION
GUI_SOURCES := $(shell find terminal -type f) scripts/sign-macos-app
.PHONY: all build check sbcl-check install uninstall uninstall-app clean package-linux app check-app install-app configure FORCE
ifeq ($(UNAME_S),Darwin)
all: build/apps.noindex/CCLSH.app.stamp
else
all: build/cclsh-terminal
endif
all: build/cclsh configure
configure: build/cclsh
	@if test -z "$(DESTDIR)" && test "$$(id -u)" != 0; then \
	  build/cclsh --configure "$$SHELL"; \
	fi
build: all
build/lean-dir: FORCE
	@mkdir -p build
	@printf '%s\n' '$(LEAN_DIR)' > build/lean-dir.new
	@if cmp -s build/lean-dir.new build/lean-dir; then rm -f build/lean-dir.new; else mv build/lean-dir.new build/lean-dir; fi
	@test -n '$(LEAN_DIR)' || printf '%s\n' \
	  'warning: Lean was not found, so the theorems in Lean/ cannot be checked.' \
	  'cclsh works without it. Install Lean with elan (https://lean-lang.org/install),' \
	  'then run make again: cclsh will put Lean in its PATH.'
FORCE:
build/cclsh: $(SOURCES) build/libcolorlisp-tree-sitter.so build/lean-dir
	mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script scripts/build-sbcl.lisp
	mv build/cclsh.new build/cclsh
build/libcolorlisp-tree-sitter.so: $(shell find vendor/colorlisp -type f \( -name '*.c' -o -name '*.h' \)) scripts/build-native-sbcl.lisp
	mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script scripts/build-native-sbcl.lisp
build/apps.noindex/CCLSH.app.stamp: build/cclsh build/libcolorlisp-tree-sitter.so $(GUI_SOURCES) scripts/build-macos-app examples/macos/local.session-path.plist
	sh scripts/build-macos-app
build/cclsh-terminal: terminal/linux/main.c
	mkdir -p build
	$(CC) -O2 -Wall -Wextra -Werror $< -o $@ $$(pkg-config --cflags --libs gtk+-3.0 vte-2.91)
app: all
check-app: all
ifeq ($(UNAME_S),Darwin)
	sh tests/macos-abort-hint.sh
	CCLSH_SAFE=1 sh scripts/check-macos-app build/apps.noindex/CCLSH.app
	sh tests/macos-packaging.sh build/apps.noindex/CCLSH.app
	sh tests/macos-app-location.sh
	sh tests/configured-macos-startup.sh build/apps.noindex/CCLSH.app
else
	CCLSH_SAFE=1 xvfb-run -a build/cclsh-terminal --self-test
endif
install-app: all
ifeq ($(UNAME_S),Darwin)
	sh scripts/macos-app-location --check "$(APPSDIR)" "$(DESTDIR)"
	install -d "$(DESTDIR)$(APPSDIR)"
	ditto build/apps.noindex/CCLSH.app "$(DESTDIR)$(APPSDIR)/CCLSH.app"
	sh scripts/macos-app-location --reconcile "$(APPSDIR)" "$(DESTDIR)"
else
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(BINDIR)/../share/applications" "$(DESTDIR)$(BINDIR)/../share/icons/hicolor/scalable/apps"
	install -m 755 build/cclsh-terminal "$(DESTDIR)$(BINDIR)/cclsh-terminal"
	sh scripts/write-linux-desktop "$(BINDIR)/cclsh-terminal" "$(BINDIR)/../share/icons/hicolor/scalable/apps/org.femtoemacs.cclsh.svg" "$(DESTDIR)$(BINDIR)/../share/applications/org.femtoemacs.cclsh.desktop"
	install -m 644 terminal/linux/org.femtoemacs.cclsh.svg "$(DESTDIR)$(BINDIR)/../share/icons/hicolor/scalable/apps/org.femtoemacs.cclsh.svg"
endif
build/standalone-pty: tests/standalone-pty.c
	mkdir -p build
	$(CC) -std=c99 -Wall -Wextra -Werror $< -o $@ $(if $(filter Linux,$(shell uname -s)),-lutil,)
build/job-control-child: tests/job-control-child.c
	mkdir -p build
	$(CC) -std=c99 -Wall -Wextra -Werror $< -o $@
build/pty-path: tests/pty-path.c terminal/pty.c terminal/pty.h
	mkdir -p build
	$(CC) -std=c99 -Wall -Wextra -Werror tests/pty-path.c terminal/pty.c -o $@ $(if $(filter Linux,$(UNAME_S)),-lutil,)
check: all build/standalone-pty build/job-control-child build/pty-path check-app
	sh .github/tests/traffic.sh
	sh tests/standalone.sh "$(CURDIR)/build/cclsh"
	CCLSH_SAFE=1 build/standalone-pty "$(CURDIR)/build/cclsh"
	CCLSH_SAFE=1 build/standalone-pty "$(CURDIR)/build/cclsh" --configured-startup
	CCLSH_SAFE=1 build/standalone-pty "$(CURDIR)/build/cclsh" --configured-startup /bin/bash
	build/pty-path
	sh tests/desktop-installer.sh
	CCLSH_SAFE=1 build/cclsh tests/lisp-completion.lisp
	CCLSH_SAFE=1 $(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script tests/run-commands.lisp
	$(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script tests/random-walk.lisp 1 200 300
sbcl-check: check
install: all install-app
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(LIBDIR)"
	install -m 755 build/cclsh "$(DESTDIR)$(BINDIR)/cclsh"
	install -m 755 build/libcolorlisp-tree-sitter.so "$(DESTDIR)$(LIBDIR)/libcolorlisp-tree-sitter.so"
	sh scripts/install-sbcl-licenses "$(DESTDIR)$(DATADIR)/licenses"
uninstall-app:
ifeq ($(UNAME_S),Darwin)
	sh scripts/macos-app-location --unregister "$(APPSDIR)" "$(DESTDIR)"
	rm -rf "$(DESTDIR)$(APPSDIR)/CCLSH.app"
else
	rm -f "$(DESTDIR)$(BINDIR)/cclsh-terminal" "$(DESTDIR)$(BINDIR)/../share/applications/org.femtoemacs.cclsh.desktop" "$(DESTDIR)$(BINDIR)/../share/icons/hicolor/scalable/apps/org.femtoemacs.cclsh.svg"
endif
uninstall: uninstall-app
ifeq ($(UNAME_S),Darwin)
	@if test -z "$(DESTDIR)" && test -n "$$SUDO_USER" && \
	    test -d build/apps.noindex/CCLSH.app && \
	    test "$$(stat -f %u build/apps.noindex/CCLSH.app)" = 0; then \
	  rm -rf build/apps.noindex/CCLSH.app; \
	  rm -f build/apps.noindex/CCLSH.app.stamp; \
	fi; \
	if test -z "$(DESTDIR)" && test -n "$$SUDO_USER"; then \
	  for file in build/terminal-pty.o build/make-terminal-icon; do \
	    if test -f "$$file" && test "$$(stat -f %u "$$file")" = 0; then \
	      rm -f "$$file" || exit; \
	    fi; \
	  done; \
	fi
endif
	rm -rf "$(DESTDIR)$(DATADIR)/licenses"
	rm -f "$(DESTDIR)$(BINDIR)/cclsh" "$(DESTDIR)$(LIBDIR)/libcolorlisp-tree-sitter.so"
package-linux: check
	sh scripts/package-linux
clean:
	rm -rf build
