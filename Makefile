BLOOD ?= blood
PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin

.PHONY: all check test fuzz lint build install clean verify

all: build

check:
	$(BLOOD) check --all-errors

test:
	$(BLOOD) test --show-output

fuzz:
	$(BLOOD) test -k "property fuzz" --seeds 200

lint:
	$(BLOOD) lint

build:
	$(BLOOD) build -o bowie

verify: check test fuzz lint build

install: build
	mkdir -p "$(BINDIR)"
	install -m 755 bowie "$(BINDIR)/bowie"

clean:
	rm -f bowie
