ANNOTATE = xargs -r reuse annotate --copyright=1hue --license=MIT --template=compact --copyright-prefix=spdx-symbol
SHADERS = '*.gdshader' '*.gdshaderinc' '*.glsl' '*.glsl.inc'
REPO := $(basename $(notdir $(shell git remote get-url origin)))
BRANCH := $(shell git branch --show-current)
VERSION := $(shell sed -n 's/^version="\(.*\)"/\1/p' addons/blanket/plugin.cfg)

.PHONY: copyright repo-zip store-zip

# Add missing SPDX headers, extend year range in files changed since last commit
copyright:
	git ls-files -co --exclude-standard '*.gd' | $(ANNOTATE) --skip-existing --style=python
	git ls-files -co --exclude-standard $(SHADERS) | $(ANNOTATE) --skip-existing --style=cppsingle
	git diff --name-only --diff-filter=d HEAD -- '*.gd' | $(ANNOTATE) --merge-copyrights --style=python
	git diff --name-only --diff-filter=d HEAD -- $(SHADERS) | $(ANNOTATE) --merge-copyrights --style=cppsingle
	reuse lint

zip:
	git archive --format=zip --prefix=$(REPO)-$(BRANCH)/ -o $(REPO)-$(BRANCH).zip HEAD

zip-release:
	git archive --format=zip -o $(REPO)-v$(VERSION)-store.zip HEAD -- addons
