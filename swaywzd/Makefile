# swaywzd build driver.
#
#   make             optimized build -> build/release/swaywzd
#   make run         build and run; program arguments: ARGS=...
#   make debug       with leak report at exit -> build/debug/swaywzd
#   make asan        debug + AddressSanitizer -> build/asan/swaywzd
#   make test        run the tests (leaks and bad frees fail them)
#   make check       type-check with -vet -strict-style
#   make fmt         format with odinfmt
#   make lines80     list lines over 80 columns
#   make install     copy the release build to $(PREFIX)/bin
#
# Needs the ovisiotui library in ../../ovisiotui.

ODIN    ?= odin
ODINFMT ?= odinfmt
PREFIX  ?= $(HOME)/.local
BUILD   := build

VET   := -vet -strict-style
DEBUG := -debug -define:OVISIOTUI_TRACK_MEMORY=true

.PHONY: all debug asan run test check fmt lines80 install clean help

all:
	@mkdir -p $(BUILD)/release
	$(ODIN) build . $(VET) -o:speed -out:$(BUILD)/release/swaywzd

debug:
	@mkdir -p $(BUILD)/debug
	$(ODIN) build . $(VET) $(DEBUG) -out:$(BUILD)/debug/swaywzd

asan:
	@mkdir -p $(BUILD)/asan
	$(ODIN) build . $(VET) $(DEBUG) -sanitize:address \
		-out:$(BUILD)/asan/swaywzd

run: all
	$(BUILD)/release/swaywzd $(ARGS)

test:
	@mkdir -p $(BUILD)/test
	$(ODIN) test . $(VET) -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true \
		-out:$(BUILD)/test/swaywzd

check:
	$(ODIN) check . $(VET)

fmt:
	$(ODINFMT) -w -path:.

lines80:
	@for f in *.odin; do \
		expand -t4 "$$f" | grep -n '.\{81,\}' | sed "s|^|$$f:|"; \
	done; true

install: all
	install -D $(BUILD)/release/swaywzd $(PREFIX)/bin/swaywzd

clean:
	rm -rf $(BUILD)

help:
	@sed -n '1,13p' Makefile
