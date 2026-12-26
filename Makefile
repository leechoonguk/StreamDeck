.PHONY: help build run dist release unrelease app-logs swift-check swift-test app-icon snapshots verify clean commit push \
	app-smoke doctor hook-report \
	check-app-duplicate-blocks check-app-macos-project check-app-native-boundary check-code-layout check-makefiles \
	check-omp-hooks check-omp-probes check-omp-rules check-omp-skills check-omp-types check-readme check-tooling check-verify

APP := app
MACOS := $(APP)/macos
SCHEME := StreamDeck-macOS
PROJECT := $(MACOS)/StreamDeck.xcodeproj
APP_NAME := StreamDeck
# The one product, here at the root. Intermediates never enter the project: an
# Xcode build works in a temporary folder removed when it ends, SwiftPM keeps its
# cache in the system's temporary folder (rule://app-macos-project).
BUILT_APP := $(CURDIR)/$(APP_NAME).app
SWIFT_CACHE := $(shell getconf DARWIN_USER_TEMP_DIR)streamdeck-swiftpm
# Sparkle, fetched once; `app-release.ts` signs with the tools inside it.
PACKAGES := $(HOME)/Library/Caches/com.uk.deck.build
SWIFT_PACKAGE := --package-path $(MACOS)/CoreTests --scratch-path $(SWIFT_CACHE)

SWIFT_TARGET := arm64-apple-macos14.0
SDK = $(shell xcrun --show-sdk-path)
SHARED_SWIFT := $(wildcard $(MACOS)/Shared/*.swift)
APP_SWIFT := $(wildcard $(MACOS)/StreamDeck-macOS/*.swift $(MACOS)/StreamDeck-macOS/*/*.swift)
WIDGET_SWIFT := $(wildcard $(MACOS)/StreamDeckWidget/*.swift)

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

build: ## Build and sign StreamDeck.app at the project root (requires Xcode)
	@set -e; work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Release -derivedDataPath "$$work" -clonedSourcePackagesDirPath "$(PACKAGES)" -quiet build; \
	node .omp/hooks/lib/app-launch-services.ts unregister-under "$$work"; \
	rm -rf "$(BUILT_APP)"; ditto "$$work/Build/Products/Release/$(APP_NAME).app" "$(BUILT_APP)"

# A menu bar app keeps running and the widget host caches the extension, so a
# fresh build is seen only after both are replaced.
run: ## Build, quit the running app, drop every other registered copy, re-register the widget and launch the build
	$(MAKE) build
	-pkill -x $(APP_NAME)
	node .omp/hooks/lib/app-launch-services.ts unregister-others
	pluginkit -a "$(BUILT_APP)/Contents/PlugIns/StreamDeckWidget.appex"
	open "$(BUILT_APP)"
	-killall chronod

# Releases (rule://release): what installed copies update themselves from.
dist: build ## Build, package and sign the app for an update without publishing
	node .omp/hooks/lib/app-release.ts dist

release: verify build ## Tag, sign and publish the project's version as a GitHub release (usage: make release [DRY_RUN=1])
	node .omp/hooks/lib/app-release.ts release $(if $(DRY_RUN),--dry-run)

unrelease: ## Delete a GitHub release and its tag (usage: make unrelease v=vX.Y.Z)
	node .omp/hooks/lib/app-release.ts unrelease $(v)

app-logs: ## Stream the log lines of the running app and its widget extension
	log stream --style compact --info --predicate 'process == "$(APP_NAME)" OR process == "$(APP_NAME)Widget"'

swift-check: ## Type-check the app and the widget sources
	swiftc -typecheck -parse-as-library -swift-version 5 -sdk "$(SDK)" -target $(SWIFT_TARGET) $(SHARED_SWIFT) $(APP_SWIFT)
	swiftc -typecheck -parse-as-library -swift-version 5 -sdk "$(SDK)" -target $(SWIFT_TARGET) $(SHARED_SWIFT) $(WIDGET_SWIFT)

swift-test: ## Run the Swift Testing suite over Shared/ and Core/ (SwiftPM)
	swift test $(SWIFT_PACKAGE)

app-icon: ## Render the app icon from its Swift drawing into the asset catalog (CoreTests/Icon)
	swift run $(SWIFT_PACKAGE) streamdeck-icon $(MACOS)/StreamDeck-macOS/Assets.xcassets/AppIcon.appiconset

# The README's pictures (rule://root-readme): drawn from the app's own views.
snapshots: ## Render the widget and the window from their own views into docs/
	swift run $(SWIFT_PACKAGE) streamdeck-snapshots docs

verify: swift-check swift-test check-app-duplicate-blocks check-app-macos-project check-app-native-boundary check-code-layout check-makefiles check-omp-hooks check-omp-probes check-omp-rules check-omp-skills check-omp-types check-readme check-tooling ## Run every gate

clean: ## Remove the SwiftPM cache
	rm -rf "$(SWIFT_CACHE)"

# Publishing stages the tree `verify` read: the `-- .` pathspec, from the repository root.
# The message reaches the shell through the environment, never inside quotes and
# never expanded by make: `m="fix: the hook's $$HOME"` arrives as typed.
commit: export COMMIT_MESSAGE = $(value m)
commit: verify ## Commit this project's verified changes (usage: make commit m="type(scope): subject")
	@test -n "$$COMMIT_MESSAGE" || { echo 'usage: make commit m="type(scope): subject"' >&2; exit 2; }
	@git add -A -- .
	@git commit -q -m "$$COMMIT_MESSAGE" -- .
	@git --no-pager log --oneline -1

push: verify ## Push the current branch after the gate passes
	@git push origin "$$(git rev-parse --abbrev-ref HEAD)"
	@git --no-pager log --oneline -1 "origin/$$(git rev-parse --abbrev-ref HEAD)"

# Needs a logged-in GUI session and Accessibility permission for the terminal, so it is not part of `verify`.
app-smoke: ## Drive the running app's window through Accessibility: open from the menu bar item, close and reopen three times, check the sizes
	node .omp/hooks/lib/app-smoke.ts

doctor: ## Report, read-only, every registered copy, the widget registration, the keypad, the signing chain and the toolchain (exit 1 on a finding)
	node .omp/hooks/lib/app-doctor.ts

hook-report: ## Report what the hooks cost, which warnings were acted on and which pre hooks blocked how often (from .omp/state/hook-metrics.jsonl)
	node .omp/hooks/lib/hook-metrics.ts

# Harness checks — one target per .omp/hooks/post/ hook (rule://root-makefile).
# Every one is a `verify` prerequisite except check-verify, which runs `verify`.
check-app-duplicate-blocks: ## Check app/ sources for duplicated block runs (stale rewrite + partial edits)
	node .omp/hooks/post/check-app-duplicate-blocks.ts

check-app-macos-project: ## Check the Xcode project (target membership, team signing, App Group, names, menu bar residency, build location)
	node .omp/hooks/post/check-app-macos-project.ts

check-app-native-boundary: ## Check the layer boundaries (logic without SwiftUI, keys stored on the keypad, nothing listens to or posts keys)
	node .omp/hooks/post/check-app-native-boundary.ts

check-code-layout: ## Check code layout (comments, TS file layout, member order, whitespace)
	node .omp/hooks/post/check-code-layout.ts

check-makefiles: ## Check Makefile targets against root-makefile.md and the post hooks
	node .omp/hooks/post/check-makefiles.ts

check-omp-hooks: ## Check .omp/hooks/ against omp-hooks.md and the hook contract
	node .omp/hooks/post/check-omp-hooks.ts

check-omp-probes: ## Run the pre hooks' probe table (.omp/hooks/probes.json) and compare every verdict
	node .omp/hooks/post/check-omp-probes.ts

check-omp-rules: ## Check .omp/rules/ frontmatter, naming and TTSR triggers
	node .omp/hooks/post/check-omp-rules.ts

check-omp-skills: ## Check the skills catalog against the discovered SKILL.md files
	node .omp/hooks/post/check-omp-skills.ts

check-omp-types: ## Type-check the harness TypeScript (.omp/**/*.ts)
	node .omp/hooks/post/check-omp-types.ts

check-readme: ## Check the README's links, make targets and docs/ pictures
	node .omp/hooks/post/check-readme.ts

check-tooling: ## Check the tooling language policy (Swift + TypeScript only, no scripts)
	node .omp/hooks/post/check-tooling.ts

check-verify: ## Run the root make verify and quote the failing lines
	node .omp/hooks/post/check-verify.ts
