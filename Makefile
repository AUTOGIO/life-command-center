.PHONY: help build test app lint-paths clean

help:
	@echo "life-command-center — Apple-native Swift 6.2 targets:"
	@echo "  make build        Compile LifeCommandCenterCore, life-cc CLI, and LifeCommandCenterApp"
	@echo "  make test         Run Swift XCTest suite"
	@echo "  make app          Build release dist/LifeCommandCenter.app and dist/life-cc"
	@echo "  make lint-paths   Fail if hardcoded user paths appear in live code"
	@echo "  make clean        Remove .build/ and dist/"

build:
	swift build

test:
	swift test

app:
	./scripts/build_app.sh

lint-paths:
	! grep -rnE '/Users/[a-zA-Z0-9._-]+/' Sources Tests scripts Package.swift Makefile

clean:
	rm -rf .build dist .swiftpm
