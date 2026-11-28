.PHONY: all clean fmt fmtcheck lint fix docs spec version tag build install uninstall

PREFIX ?= /usr/local
DESTDIR ?=
BINDIR = $(PREFIX)/bin
MANDIR = $(PREFIX)/share/man/man1

all: clean fmt lint docs spec

build:
	shards build --release --no-debug

# Built on demand so `make install` works on its own; to avoid compiling as
# root, run `make build && sudo make install` (or doas) instead.
bin/tkx:
	shards build --release --no-debug

fmt:
	crystal tool format

fmtcheck:
	crystal tool format --check

spec:
	crystal spec -v

lib/ameba/bin/ameba:
	shards install
	cd lib/ameba && shards build ameba

lint: lib/ameba/bin/ameba
	lib/ameba/bin/ameba

fix: lib/ameba/bin/ameba
	lib/ameba/bin/ameba --fix

docs:
	crystal docs

clean:
	rm -rf docs/

# Sync the VERSION constant in src/ to match shard.yml's version field.
# Bump shard.yml's version first, then run `make version`.
version:
	@V=$$(grep '^version:' shard.yml | sed -E 's/^version:[[:space:]]*//'); \
	for f in $$(grep -rl '^[[:space:]]*VERSION[[:space:]]*=[[:space:]]*"[^"]*"' src/ 2>/dev/null); do \
		sed -E "s/^([[:space:]]*VERSION[[:space:]]*=[[:space:]]*)\"[^\"]*\"/\\1\"$$V\"/" "$$f" > "$$f.tmp" && mv "$$f.tmp" "$$f"; \
		echo "updated $$f to $$V"; \
	done

# Create an annotated git tag "vX.Y.Z" from shard.yml's version field.
tag:
	@V=$$(grep '^version:' shard.yml | sed -E 's/^version:[[:space:]]*//'); \
	git tag -a "v$$V" -m "Release v$$V"; \
	echo "tagged v$$V"

# Install the tkx binary and man page into $(PREFIX) (default /usr/local:
# bin/tkx and share/man/man1/tkx.1). Override PREFIX to install elsewhere,
# or set DESTDIR to stage into a package root. Needs write access to the
# target, so typically: make build && sudo make install
install: bin/tkx
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(MANDIR)
	install -m 0555 bin/tkx $(DESTDIR)$(BINDIR)/tkx
	install -m 0444 man/tkx.1 $(DESTDIR)$(MANDIR)/tkx.1

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/tkx $(DESTDIR)$(MANDIR)/tkx.1
