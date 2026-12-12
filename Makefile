PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
LIBDIR  ?= $(PREFIX)/lib/played
UNITDIR ?= $(PREFIX)/lib/systemd/user
DOCDIR  ?= $(PREFIX)/share/doc/played
# the commit an installed copy was built from: `played version` shows it
BUILD   := $(shell git describe --always --tags --dirty 2>/dev/null || echo release)

.PHONY: all install uninstall lint test user-install user-uninstall

all:
	@echo "make install            # system-wide (PREFIX=$(PREFIX))"
	@echo "make user-install       # ~/.local/bin + ~/.local/lib + ~/.config/systemd/user"
	@echo "make lint               # shellcheck + python compile"
	@echo "make test               # run unit tests"

install:
	install -Dm755 bin/played             $(DESTDIR)$(BINDIR)/played
	sed -i 's/^PLAYED_BUILD=.*/PLAYED_BUILD="$(BUILD)"/' $(DESTDIR)$(BINDIR)/played
	install -Dm755 lib/played-match       $(DESTDIR)$(LIBDIR)/played-match
	install -Dm755 lib/played-cover       $(DESTDIR)$(LIBDIR)/played-cover
	install -Dm644 systemd/played.service $(DESTDIR)$(UNITDIR)/played.service
	install -Dm644 systemd/played-wanted.service $(DESTDIR)$(UNITDIR)/played-wanted.service
	install -Dm644 systemd/played-wanted.path    $(DESTDIR)$(UNITDIR)/played-wanted.path
	install -Dm644 systemd/played-wanted.timer   $(DESTDIR)$(UNITDIR)/played-wanted.timer
	install -Dm644 README.md              $(DESTDIR)$(DOCDIR)/README.md
	install -Dm644 LICENSE                $(DESTDIR)$(DOCDIR)/LICENSE
	install -Dm644 examples/config.example $(DESTDIR)$(DOCDIR)/config.example

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/played
	rm -rf $(DESTDIR)$(LIBDIR)
	rm -f $(DESTDIR)$(UNITDIR)/played.service $(DESTDIR)$(UNITDIR)/played-wanted.service
	rm -f $(DESTDIR)$(UNITDIR)/played-wanted.path $(DESTDIR)$(UNITDIR)/played-wanted.timer
	rm -rf $(DESTDIR)$(DOCDIR)

user-install:
	install -Dm755 bin/played             $(HOME)/.local/bin/played
	sed -i 's/^PLAYED_BUILD=.*/PLAYED_BUILD="$(BUILD)"/' $(HOME)/.local/bin/played
	install -Dm755 lib/played-match       $(HOME)/.local/lib/played/played-match
	install -Dm755 lib/played-cover       $(HOME)/.local/lib/played/played-cover
	install -Dm644 systemd/played.service $(HOME)/.config/systemd/user/played.service
	install -Dm644 systemd/played-wanted.service $(HOME)/.config/systemd/user/played-wanted.service
	install -Dm644 systemd/played-wanted.path    $(HOME)/.config/systemd/user/played-wanted.path
	install -Dm644 systemd/played-wanted.timer   $(HOME)/.config/systemd/user/played-wanted.timer
	@echo "installed. enable with:  systemctl --user enable --now played"

user-uninstall:
	rm -f $(HOME)/.local/bin/played
	rm -rf $(HOME)/.local/lib/played
	rm -f $(HOME)/.config/systemd/user/played.service $(HOME)/.config/systemd/user/played-wanted.service
	rm -f $(HOME)/.config/systemd/user/played-wanted.path $(HOME)/.config/systemd/user/played-wanted.timer

lint:
	shellcheck -x bin/played
	python3 -m py_compile lib/played-match lib/played-cover

test:
	bash tests/test-sanitize.sh
	bash tests/test-match.sh
	bash tests/test-exists-check.sh
	bash tests/test-identity.sh
	bash tests/test-verify.sh
	bash tests/test-cover.sh
	bash tests/test-pipeline.sh
