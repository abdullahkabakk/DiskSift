PREFIX ?= $(HOME)/.local
PYTHON ?= python3
RUST_CARGO ?= cargo
CC = clang
CFLAGS ?= -O2 -fobjc-arc -Wall -Wextra
UNAME_S := $(shell uname -s 2>/dev/null || echo unknown)
LDLIBS = -framework Foundation
SOURCES = $(wildcard src/*.m)
HEADERS = $(wildcard src/*.h)

.PHONY: all rust-cli python-fallback portable legacy-macos clean install test portable-test rust-test legacy-test platform-check
all: rust-cli

# Primary cross-platform implementation. Python remains available as fallback.
rust-cli:
	$(RUST_CARGO) build --release --manifest-path rust/Cargo.toml

python-fallback:
	@$(PYTHON) --version >/dev/null 2>&1 || { echo "Python 3 is required." >&2; exit 2; }
	@echo "Portable DiskSift is ready: $(PYTHON) portable/disksift.py --help"

portable: python-fallback

# Guard the retained Objective-C build from a confusing Foundation/POSIX error.
platform-check:
	@if [ "$(UNAME_S)" != "Darwin" ]; then \
		echo "The legacy Objective-C build is macOS-only (detected $(UNAME_S))." >&2; \
		echo "Use the Rust CLI; see docs/platform-support.md." >&2; \
		exit 2; \
	fi

legacy-macos: build/disksift

build/disksift: platform-check $(SOURCES) $(HEADERS)
	mkdir -p build
	$(CC) $(CFLAGS) $(SOURCES) $(LDLIBS) -o $@

build/test_core: platform-check tests/test_core.m $(filter-out src/main.m,$(SOURCES)) $(HEADERS)
	mkdir -p build
	$(CC) $(CFLAGS) -Isrc tests/test_core.m $(filter-out src/main.m,$(SOURCES)) $(LDLIBS) -o $@

build/test_safety: platform-check tests/test_safety.m $(filter-out src/main.m,$(SOURCES)) $(HEADERS)
	mkdir -p build
	$(CC) $(CFLAGS) -Isrc tests/test_safety.m $(filter-out src/main.m,$(SOURCES)) $(LDLIBS) -o $@

build/test_features: platform-check tests/test_features.m $(filter-out src/main.m,$(SOURCES)) $(HEADERS)
	mkdir -p build
	$(CC) $(CFLAGS) -Isrc tests/test_features.m $(filter-out src/main.m,$(SOURCES)) $(LDLIBS) -o $@

portable-test:
	$(PYTHON) -m unittest discover -s tests -p 'test_portable*.py' -v

rust-test:
	$(RUST_CARGO) test --manifest-path rust/Cargo.toml

legacy-test: build/test_core build/test_safety build/test_features
	./build/test_core
	./build/test_safety
	./build/test_features

ifeq ($(UNAME_S),Darwin)
test: rust-test portable-test legacy-test
else
test: rust-test portable-test
endif

install: rust-cli
	$(RUST_CARGO) install --path rust --root "$(DESTDIR)$(PREFIX)" --force

clean:
	rm -rf build
	$(RUST_CARGO) clean --manifest-path rust/Cargo.toml
