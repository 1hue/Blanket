ADDON = blanket
ANNOTATE = xargs -r reuse annotate --copyright=1hue --license=MIT --template=compact --copyright-prefix=spdx-symbol
SHADERS = '*.gdshader' '*.gdshaderinc' '*.glsl' '*.glsl.inc'
REPO := $(basename $(notdir $(shell git remote get-url origin)))
BRANCH := $(shell git branch --show-current)
PLUGIN_CFG = addons/$(ADDON)/plugin.cfg
VERSION := $(patsubst v%,%,$(shell git describe --tags --abbrev=0))

.PHONY: copyright zip zip-release bump

# Add missing SPDX headers, extend year range in files changed since last commit, check with REUSE
copyright:
	git ls-files -co --exclude-standard '*.gd' | $(ANNOTATE) --skip-existing --style=python
	git ls-files -co --exclude-standard $(SHADERS) | $(ANNOTATE) --skip-existing --style=cppsingle
	git diff --name-only --diff-filter=d HEAD -- '*.gd' | $(ANNOTATE) --merge-copyrights --style=python
	git diff --name-only --diff-filter=d HEAD -- $(SHADERS) | $(ANNOTATE) --merge-copyrights --style=cppsingle
	reuse lint

zip:
	git archive --format=zip --prefix=$(REPO)-$(BRANCH)/ -o $(REPO)-$(BRANCH).zip HEAD

zip-release:
	git archive --format=zip -o $(REPO)-v$(VERSION)-store.zip HEAD -- addons demo

bump: level ?= patch
bump: parts := $(subst ., ,$(VERSION))
bump: major = $(word 1,$(parts))
bump: minor = $(word 2,$(parts))
bump: patch = $(word 3,$(parts))
bump: increment = $(shell echo $$(($(1) + 1)))
bump: bumped_major = $(call increment,$(major)).0.0
bump: bumped_minor = $(major).$(call increment,$(minor)).0
bump: bumped_patch = $(major).$(minor).$(call increment,$(patch))
bump: new_version = $(bumped_$(level))
bump:
	$(if $(new_version),,$(error level must be major, minor or patch))
	@sed -i 's/^version=".*"/version="$(new_version)"/' $(PLUGIN_CFG)
	@echo "$(VERSION) -> $(new_version)"
	git commit -m "Bump to $(new_version)" -- $(PLUGIN_CFG)
	git tag -a v$(new_version) -m "v$(new_version)"
