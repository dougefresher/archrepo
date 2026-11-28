SHELL := /usr/bin/env bash
.DEFAULT_GOAL := help

REPO_DIR ?= repo
DB_NAME  ?= dougefresh
TAG      ?= stable
PACKAGES := $(sort $(patsubst %/PKGBUILD,%,$(wildcard */PKGBUILD)))

.PHONY: help all build $(addprefix build-,$(PACKAGES)) sync verify release release-dry-run

help:
	@printf 'Packages: %s\n\n' '$(PACKAGES)'
	@printf 'Targets:\n'
	@printf '  make build             Build and sign all packages\n'
	@printf '  make build-<pkg>       Build and sign a single package\n'
	@printf '  make sync              Copy current packages into %s/ and update DB\n' '$(REPO_DIR)'
	@printf '  make verify            Verify GPG signatures and DB consistency in %s/\n' '$(REPO_DIR)'
	@printf '  make release-dry-run   Preview GitHub release (%s) asset changes\n' '$(TAG)'
	@printf '  make release           Publish %s/ to GitHub release (%s)\n' '$(REPO_DIR)' '$(TAG)'
	@printf '  make all               Run build, sync, and verify\n'

all: build sync verify

build:
	./rebuild.sh $(PACKAGES)

build-%:
	./rebuild.sh $*

sync:
	REPO_DIR=$(REPO_DIR) DB_NAME=$(DB_NAME) ./sync-repo.sh

verify:
	@set -euo pipefail; \
	db="$(REPO_DIR)/$(DB_NAME).db.tar.gz"; \
	files="$(REPO_DIR)/$(DB_NAME).files.tar.gz"; \
	gpg --verify "$$db.sig" "$$db"; \
	gpg --verify "$$files.sig" "$$files"; \
	mapfile -t db_pkgs < <(bsdtar -xOf "$$db" '*/desc' | awk '/^%FILENAME%$$/{getline; print}' | sort); \
	if (( $${#db_pkgs[@]} == 0 )); then echo "ERROR: no packages in $$db" >&2; exit 1; fi; \
	for f in "$${db_pkgs[@]}"; do \
		test -f "$(REPO_DIR)/$$f" || { echo "MISSING: $(REPO_DIR)/$$f" >&2; exit 1; }; \
		test -f "$(REPO_DIR)/$$f.sig" || { echo "MISSING: $(REPO_DIR)/$$f.sig" >&2; exit 1; }; \
		gpg --verify "$(REPO_DIR)/$$f.sig" "$(REPO_DIR)/$$f"; \
	done; \
	mapfile -t disk_pkgs < <(find "$(REPO_DIR)" -maxdepth 1 -name '*.pkg.tar.zst' -printf '%f\n' | sort); \
	extras=$$(comm -13 <(printf '%s\n' "$${db_pkgs[@]}") <(printf '%s\n' "$${disk_pkgs[@]}")); \
	if [[ -n "$$extras" ]]; then \
		printf 'WARNING: unindexed packages in %s/:\n%s\n' "$(REPO_DIR)" "$$extras" >&2; \
	fi; \
	printf 'OK: verified %d packages and repo DB signatures in %s/\n' "$${#db_pkgs[@]}" "$(REPO_DIR)"

release-dry-run:
	DRY_RUN=1 TAG=$(TAG) REPO_DIR=$(REPO_DIR) DB_NAME=$(DB_NAME) ./release.sh

release:
	TAG=$(TAG) REPO_DIR=$(REPO_DIR) DB_NAME=$(DB_NAME) ./release.sh
