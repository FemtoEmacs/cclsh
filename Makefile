.DEFAULT_GOAL := all
SBCL ?= sbcl
SBCL_FLAGS ?= --dynamic-space-size 2048
PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin
LIBDIR = $(BINDIR)/../lib/cclsh
DATADIR = $(BINDIR)/../share/cclsh
DESTDIR ?=
SOURCES := $(shell find source vendor scripts -type f \( -name '*.lisp' -o -name '*.asd' -o -name '*.c' -o -name '*.h' \)) cclsh.asd VERSION
.PHONY: all build check sbcl-check install uninstall clean package-linux
all: build/cclsh
build: all
build/cclsh: $(SOURCES) build/libcolorlisp-tree-sitter.so
	mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script scripts/build-sbcl.lisp
	mv build/cclsh.new build/cclsh
build/libcolorlisp-tree-sitter.so: $(shell find vendor/colorlisp -type f \( -name '*.c' -o -name '*.h' \)) scripts/build-native-sbcl.lisp
	mkdir -p build
	$(SBCL) $(SBCL_FLAGS) --noinform --no-userinit --no-sysinit --script scripts/build-native-sbcl.lisp
build/standalone-pty: tests/standalone-pty.c
	mkdir -p build
	$(CC) -std=c99 -Wall -Wextra -Werror $< -o $@ $(if $(filter Linux,$(shell uname -s)),-lutil,)
check: all build/standalone-pty
	sh tests/standalone.sh "$(CURDIR)/build/cclsh"
	CCLSH_SAFE=1 build/standalone-pty "$(CURDIR)/build/cclsh"
sbcl-check: check
install: all
	install -d "$(DESTDIR)$(BINDIR)" "$(DESTDIR)$(LIBDIR)"
	install -m 755 build/cclsh "$(DESTDIR)$(BINDIR)/cclsh"
	install -m 755 build/libcolorlisp-tree-sitter.so "$(DESTDIR)$(LIBDIR)/libcolorlisp-tree-sitter.so"
	sh scripts/install-sbcl-licenses "$(DESTDIR)$(DATADIR)/licenses"
uninstall:
	rm -rf "$(DESTDIR)$(DATADIR)/licenses"
	rm -f "$(DESTDIR)$(BINDIR)/cclsh" "$(DESTDIR)$(LIBDIR)/libcolorlisp-tree-sitter.so"
package-linux: check
	sh scripts/package-linux
clean:
	rm -rf build
