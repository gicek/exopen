SHELL := /bin/zsh
.DEFAULT_GOAL := help
MAKEFLAGS += --no-builtin-rules --no-print-directory

# Xcode, even when xcode-select points at the Command Line Tools (Scripts/release.sh uses the same rule).
# Set DEVELOPER_DIR to pick another Xcode.
ifndef DEVELOPER_DIR
XCODE_SELECTED := $(shell xcode-select -p 2>/dev/null)
DEVELOPER_DIR := $(or $(filter-out %/CommandLineTools,$(XCODE_SELECTED)),/Applications/Xcode.app/Contents/Developer)
endif
export DEVELOPER_DIR

PROJECT := Exopen.xcodeproj
SCHEME := Exopen
DERIVED_DATA := build/DerivedData
DEBUG_APP := build/debug/Exopen.app
KIT := Packages/ExopenKit
# Builds are quiet by default; for full output: make build XCODEBUILD_FLAGS=
XCODEBUILD_FLAGS ?= -quiet
XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Debug \
	-destination 'platform=macOS,arch=$(shell uname -m)' -derivedDataPath $(DERIVED_DATA)

# Only build/debug's Finder extension may exist for the system: two copies with one identifier confuse Finder,
# and the toolbar button disappears from Customize Toolbar. Builds and test runs leave a copy in DerivedData,
# and the system registers it again as long as it is on disk, so it is deleted (the next build restores it).
DERIVED_PLUGINS := $(DERIVED_DATA)/Build/Products/Debug/Exopen.app/Contents/PlugIns
UNREGISTER_DERIVED = pluginkit -r $(DERIVED_PLUGINS)/ExopenFinderExtension.appex 2>/dev/null; \
	rm -rf $(DERIVED_PLUGINS); Scripts/unregister_apps.sh $(DERIVED_DATA)

.PHONY: help project open build run fresh reset onboarding dmg-art test check marks bump release dist publish logs clean

help: ## Show this help
	@awk 'BEGIN { FS = ":.*## " } /^##@/ { printf "\n%s\n", substr($$0, 5) } \
		/^[a-z-]+:.*## / { printf "  %-10s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

##@ Build

project: ## Generate Exopen.xcodeproj from project.yml (needs xcodegen)
	@xcodegen generate --quiet

open: project ## Open the project in Xcode
	open $(PROJECT)

build: project ## Build the Debug app into build/debug
	$(XCODEBUILD) $(XCODEBUILD_FLAGS) build
	@rm -rf $(DEBUG_APP) && mkdir -p $(dir $(DEBUG_APP))
	@ditto $(DERIVED_DATA)/Build/Products/Debug/Exopen.app $(DEBUG_APP)
	@$(UNREGISTER_DERIVED)
	@echo "==> $(DEBUG_APP)"

run: build ## Build and launch the Debug app, quitting a running copy first
	@pkill -x Exopen || true
	@pluginkit -a $(DEBUG_APP)/Contents/PlugIns/ExopenFinderExtension.appex 2>/dev/null || true
	open $(DEBUG_APP)

fresh: build ## Run as on first launch: permissions, extension, shortcuts and settings reset
	@pkill -x Exopen || true
	@tccutil reset All com.gicek.exopen >/dev/null
	@pluginkit -e default -i com.gicek.exopen.FinderExtension 2>/dev/null || true
	@defaults delete com.gicek.exopen 2>/dev/null || true
	@pluginkit -a $(DEBUG_APP)/Contents/PlugIns/ExopenFinderExtension.appex 2>/dev/null || true
	open $(DEBUG_APP) --args -ExopenResetSettings YES

reset: build ## Before installing a release: clear the dev build's settings, permissions, shortcuts and registrations
	@pkill -x Exopen || true
	@# Only Exopen can clear its app group container; the Debug build does it, removes the login item and quits.
	@open -W -g $(DEBUG_APP) --args -ExopenClearSettings YES
	@tccutil reset All com.gicek.exopen >/dev/null
	@defaults delete com.gicek.exopen 2>/dev/null || true
	@# Unregister every copy under build/ (the files stay): opening or building one registers it again.
	@for appex in build/**/ExopenFinderExtension.appex(N); do pluginkit -r $$appex 2>/dev/null || true; done
	@Scripts/unregister_apps.sh build
	@echo "==> Dev build cleared: settings, permissions, shortcuts, login item, Finder extension and app registrations"

onboarding: build ## Render the setup guide pages and toolbar animation frames into build/onboarding
	@rm -rf build/onboarding
	@# A running Exopen would only be activated, without the arguments.
	@pkill -x Exopen || true
	open -W $(DEBUG_APP) --args -ExopenRenderOnboarding $(CURDIR)/build/onboarding
	@echo "==> build/onboarding"

dmg-art: build ## Render the DMG background (drop panel style) and volume icon into design/dmg
	@pkill -x Exopen || true
	open -W $(DEBUG_APP) --args -ExopenRenderDMGArt $(CURDIR)/design/dmg \
		-ExopenDMGLogo $(CURDIR)/design/logo/exopen-appicon-1024.svg
	@test -f design/dmg/background@2x.png -a -f design/dmg/volume.icns && echo "==> design/dmg"

test: project ## Run the ExopenKit unit tests and the app tests
	swift test --package-path $(KIT) --quiet
	@$(XCODEBUILD) test 2>&1 | grep -E "(✔|✘) Test run|error:|\*\* TEST"; rc=$${pipestatus[1]}; \
		$(UNREGISTER_DERIVED); exit $$rc

check: build test ## Tests, a full app build and the string catalog check: what CI runs
	Scripts/check_strings.py

logs: ## Stream Exopen's logs (app, Finder extension, launches)
	/usr/bin/log stream --level info --predicate 'subsystem == "com.gicek.exopen"'

marks: ## Regenerate the logo, menu bar and toolbar images and the app icons (Scripts/make_marks.py)
	Scripts/make_marks.py

##@ Release (Developer ID; see README)

bump: ## Next build number, and VERSION=x.y.z if given; creates release notes templates in every language
	Scripts/bump_version.sh $(VERSION)

release: test ## Signed, not notarized app and zip into build/release
	Scripts/release.sh release

dist: test ## Release, then a notarized DMG and zip and the signed appcast into build/dist
	Scripts/release.sh dist

publish: ## Upload build/dist as the GitHub release, which ships it to every copy through Sparkle
	Scripts/publish.sh

##@ Cleaning

clean: ## Remove build output and unregister the build copies from Launch Services
	@Scripts/unregister_apps.sh build
	rm -rf build $(KIT)/.build
