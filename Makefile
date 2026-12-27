CC = clang
CFLAGS ?= -O2 -fobjc-arc -Wall -Wextra
LDLIBS = -framework Foundation
PREFIX ?= $(HOME)/.local
SOURCES = $(wildcard src/*.m)
HEADERS = $(wildcard src/*.h)

.PHONY: all clean install
all: build/disksift

build/disksift: $(SOURCES) $(HEADERS)
	mkdir -p build
	$(CC) $(CFLAGS) $(SOURCES) $(LDLIBS) -o $@

install: build/disksift
	mkdir -p "$(DESTDIR)$(PREFIX)/bin"
	install -m 755 build/disksift "$(DESTDIR)$(PREFIX)/bin/disksift"

clean:
	rm -rf build
