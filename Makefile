# Erebine RPM packaging Makefile

TAG ?=
ARCH ?=

.PHONY: build
build: ## Download the latest stable binaries and build RPMs
	TAG="$(TAG)" ARCH="$(ARCH)" ./build.sh

.PHONY: clean
clean: ## Remove build artifacts
	rm -rf build

.DEFAULT_GOAL := build
